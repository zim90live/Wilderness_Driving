extends "res://ui/ink.gd"
## Local motion viewer. The simulation and its clocks remain paused throughout.
const History=preload("res://vehicle/history.gd")
const Truck=preload("res://physics/truck.gd")
const Sable=preload("res://vehicle/sable.gd")
const Shower=preload("res://world/shower.gd")
const Recovery=preload("res://vehicle/recovery.gd")
const Ground=preload("res://physics/ground.gd")
const Plots=preload("res://ui/plots.gd")
const Log=preload("res://vehicle/recorder.gd")
const Underbody=preload("res://physics/underbody.gd")
const SKID:=5
const GEAR:=6
const FRONT:=7
const BEAM:=8
const RATES:=[.125,.25,.5,1.]
const VIEWS:=["车身","左前轮","右前轮","左后轮","右后轮","底盘","悬架","前悬架","后悬架"]
var game:Node
var history:History
var ghost:Sable
var lens:Camera3D
var rope:Recovery
var blades:Array[Node3D]=[]
var ago:=0.
var view:=0
var playing:=false
var rate:=2
var clean:=false
var course:=0.
var elevation:=0.
var distance:=0.
var _restore_menu:=false
var _hidden:Array[Node]=[]
var _dragging:=false
var _peak:=0
var _wave:=PackedFloat32Array()
var _timeline:=Rect2()
var _cast:=PhysicsRayQueryParameters3D.new()
var _buttons:Dictionary={}
var _hover:=-1
var _last_ago:=-1.

func _ready()->void:
	setup_type()
	process_mode=Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=MOUSE_FILTER_IGNORE
	hide()

func _exit_tree()->void:
	# This data holder is intentionally never added to the SceneTree.
	if is_instance_valid(ghost) and is_instance_valid(ghost.car): ghost.car.free()

func _notification(what:int)->void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT and visible:
		playing=false
		_dragging=false

func _make_rig()->void:
	ghost=Sable.new()
	ghost.car=Truck.new()
	ghost.name="VehiclePreview"
	ghost.process_mode=Node.PROCESS_MODE_DISABLED
	ghost.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	game.add_child(ghost)
	for source in game.shower.blades:
		var arm:Node3D=Shower.Wiper.instantiate()
		ghost.add_child(arm)
		arm.position=source.position
		blades.append(arm)
	rope=Recovery.new()
	rope.process_mode=Node.PROCESS_MODE_DISABLED
	game.add_child(rope)
	lens=Camera3D.new()
	lens.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	lens.near=.035
	lens.set_cull_mask_value(6,false)
	lens.far=2600.
	game.add_child(lens)
	_cast.collision_mask=1

func open()->void:
	if visible or history.count<2: return
	game.driver.quiet()
	_restore_menu=game.menu.visible
	var chart:bool=_restore_menu and game.menu.tab==3
	get_tree().paused=true
	if ghost==null: _make_rig()
	for node in [game.car,game.camera.guide,game.recovery,game.shower,game.effects,game.hud,game.menu]:
		if node.visible:
			_hidden.append(node)
			node.hide()
	ghost.show()
	game.windows.subject=ghost
	lens.make_current()
	show()
	_last_ago=-1.
	_dragging=false
	_hover=-1
	clean=false
	playing=not chart
	ago=history.chart_tick(game.menu.plots.cursor) if chart else mini(History.RATE*9,history.count-1)
	var focus:bool=chart and game.menu.plots.view==Plots.UNDERBODY
	if focus and game.recorder.count>0:
		var sample:PackedFloat32Array=game.recorder.ago(game.menu.plots.cursor)
		ago=minf(history.count-1,ago+sample[Log.PEAK_TICKS])
	_set_view(SKID if focus else 0)
	_measure()
	_update(0.)

func close(chart:=false)->void:
	if not visible: return
	playing=false
	_dragging=false
	ghost.hide()
	game.windows.subject=game.model
	rope.hide()
	hide()
	game.camera.make_current()
	for node in _hidden: node.show()
	_hidden.clear()
	_place_car(game.car.global_transform,game.effects._foam)
	if chart or (_restore_menu and game.menu.tab==3):
		if not _restore_menu: game.menu.open()
		if game.menu.tab!=3: game.menu._switch(3)
		var plots:Plots=game.menu.plots
		if view==SKID:plots.view=Plots.UNDERBODY
		var row:=history.chart_index(ago)
		if plots.view==Plots.UNDERBODY:row=maxi(0,floori((roundf(ago)-history.offset)/History.PER_SAMPLE))
		plots.cursor=mini(row,maxi(0,game.recorder.count-1))
		while plots.cursor>=plots.window_frames() and plots.window<2: plots.window+=1
		game.menu.hover=-1
		game.menu.queue_redraw()
	elif not _restore_menu:
		get_tree().paused=false

func _measure()->void:
	# Max-pooling keeps even a single-tick wheel impact visible at 30 s.
	_peak=0
	var maximum:=-1.
	_wave.resize(mini(600,history.count))
	_wave.fill(0.)
	for tick in history.count:
		var f:=history.frame(tick)
		var force:=0.
		if view>=GEAR:
			var a:=History.WHEELS+History.TRAVEL
			var d:=History.STRIDE
			var front:=absf(f[a]-f[a+d])
			var rear:=absf(f[a+2*d]-f[a+3*d])
			force=front if view==FRONT else (rear if view==BEAM else maxf(front,rear))
		elif view==SKID:
			force=f[History.BODY_N]+f[History.AXLE_N]
		else:
			for i in 4: force=maxf(force,f[History.WHEELS+i*History.STRIDE+History.LOAD])
		if force>maximum:
			maximum=force
			_peak=tick
		var bin:=roundi((1.-float(tick)/(history.count-1))*(_wave.size()-1))
		_wave[bin]=maxf(_wave[bin],force)
	for i in _wave.size(): _wave[i]/=maxf(.085 if view>=GEAR else 12000.,maximum)

func _place_car(pose:Transform3D,wake:float)->void:
	var inverse:=pose.affine_inverse()
	game.sightline(pose.origin)
	game.map.vehicle_shadow(inverse,ghost.car.wheels if visible else game.car.wheels)
	game.map.liquid.set_shader_parameter("underbody",inverse)
	game.map.liquid.set_shader_parameter("wake",wake)
	game.map.update_view(0.)

func _set_view(id:int)->void:
	var old:=view
	view=posmod(id,VIEWS.size())
	if visible and old!=view and (old>=SKID or view>=SKID):_measure()
	ghost.inspect(view>=GEAR,view-FRONT if view>=FRONT else -1)
	for arm in blades:arm.visible=view<GEAR
	rope.visible=view<GEAR and ghost.car.winch.attached
	course=[-.94,-1.87,1.87,-1.26,1.26,-1.4,-2.21,-2.91,-.197][view]
	elevation=.23 if view==0 else .155
	distance=7.35 if view==0 else 2.19
	lens.fov=44. if view==0 else 41.
	if view==SKID:
		elevation=-.034
		distance=6.43
		lens.fov=36.
	elif view>=GEAR:
		elevation=.465 if view==GEAR else .19
		distance=7.02 if view==GEAR else 3.46
		lens.fov=36. if view==GEAR else 34.
	queue_redraw()

func _orbit(delta:Vector2)->void:
	course=wrapf(course-delta.x*.005,-PI,PI)
	elevation=clampf(elevation+delta.y*.004,-.64,1.48)

func _camera()->void:
	var pose:=ghost.global_transform
	var heading:=atan2(pose.basis.z.x,pose.basis.z.z)
	var target:=pose*Vector3(0.,.08,.08)
	if view>=GEAR:
		var z:=0. if view==GEAR else ghost.car.wheels[0 if view==FRONT else 2].mount.z
		target=pose*Vector3(0.,-.18,z)
	elif view==SKID:
		target=pose*Vector3(0.,-.12,.04)
		queue_redraw()
	elif view>0:
		var w:=ghost.car.wheels[view-1]
		target=pose*(w.centre()+Vector3(signf(w.mount.x)*.088,-w.travel*.41,0.))
	var angle:=heading+course
	var direction:=Vector3(sin(angle)*cos(elevation),sin(elevation),cos(angle)*cos(elevation))
	_cast.from=target
	_cast.to=target+direction*distance
	var hit:=ghost.get_world_3d().direct_space_state.intersect_ray(_cast)
	var eye:=_cast.to
	if not hit.is_empty():
		eye=target+direction*maxf(.24,target.distance_to(hit.position)-.14)
	lens.look_at_from_position(eye,target,Vector3.UP)

func seek(ticks:float)->void:
	playing=false
	ago=clampf(ticks,0.,history.count-1.)
	_update(0.)

func _process(dt:float)->void:
	if not visible: return
	if playing:
		ago=maxf(0.,ago-dt*History.RATE*float(RATES[rate]))
		if ago==0.: playing=false
	var stick:=Vector2(game.driver.stick(JOY_AXIS_RIGHT_X),game.driver.stick(JOY_AXIS_RIGHT_Y))
	if stick.length_squared()>.0001: _orbit(stick*dt*470.)
	_update(dt)

func _update(dt:float)->void:
	if _last_ago!=ago:
		var phase:=history.apply(ago,ghost)
		Shower.set_blades(blades,phase)
		rope.draw_cable(ghost.global_transform,ghost.car.winch)
		if view>=GEAR:rope.hide()
		_last_ago=ago
		queue_redraw()
	_camera()
	_place_car(ghost.global_transform,0.)
	if game.map.reflection!=null: game.map.reflection.update_view(dt)

func _scrub(x:float)->void:
	seek((1.-clampf((x-_timeline.position.x)/maxf(1.,_timeline.size.x),0.,1.))*(history.count-1))

func _action(id:int)->void:
	match id:
		KEY_ESCAPE,KEY_P: close()
		KEY_K: close(true)
		KEY_C: _set_view(view+1)
		KEY_SPACE:
			if not playing and ago<=0.: ago=history.count-1.
			playing=not playing
		KEY_UP: rate=(rate+1)%RATES.size()
		KEY_DOWN: rate=posmod(rate-1,RATES.size())
		KEY_LEFT,KEY_RIGHT:
			var step:=30 if Input.is_physical_key_pressed(KEY_SHIFT) else 1
			seek(roundf(ago)+(step if id==KEY_LEFT else -step))
		KEY_HOME: seek(history.count-1.)
		KEY_END: seek(0.)
		KEY_H: clean=not clean
		KEY_I: seek(_peak)
		KEY_1,KEY_2,KEY_3,KEY_4,KEY_5,KEY_6,KEY_7,KEY_8: _set_view(id-KEY_1+1)
		KEY_0: _set_view(0)
	queue_redraw()

func _input(event:InputEvent)->void:
	if not visible: return
	get_viewport().set_input_as_handled()
	if event is InputEventKey and event.pressed:
		if not event.echo or event.physical_keycode in [KEY_LEFT,KEY_RIGHT]:
			_action(event.physical_keycode)
	elif event is InputEventJoypadButton and event.pressed:
		var actions:={JOY_BUTTON_B:KEY_ESCAPE,JOY_BUTTON_START:KEY_ESCAPE,JOY_BUTTON_A:KEY_SPACE,
			JOY_BUTTON_X:KEY_K,JOY_BUTTON_Y:KEY_C,JOY_BUTTON_DPAD_UP:KEY_UP,JOY_BUTTON_DPAD_DOWN:KEY_DOWN,
			JOY_BUTTON_DPAD_LEFT:KEY_LEFT,JOY_BUTTON_DPAD_RIGHT:KEY_RIGHT,JOY_BUTTON_BACK:KEY_I}
		if actions.has(event.button_index): _action(actions[event.button_index])
	elif event is InputEventMouseButton or event is InputEventMouseMotion:
		var pos:=get_local_mouse_position()
		var item:=-1
		if not clean:
			for key in _buttons:
				if _buttons[key].has_point(pos): item=key
		if _hover!=item:
			_hover=item
			queue_redraw()
		if event is InputEventMouseMotion:
			if _dragging: _scrub(pos.x)
			elif Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT): _orbit(event.relative)
		elif event.button_index==MOUSE_BUTTON_LEFT:
			_dragging=event.pressed and not clean and _timeline.has_point(pos)
			if _dragging: _scrub(pos.x)
			elif event.pressed and item>=0: _action(item)
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			distance=clampf(distance*(.89 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.124),.68 if view else 3.35,15.)

func _button(key:int,rect:Rect2,label:String,hot:=false)->void:
	_buttons[key]=rect
	var active:=_hover==key
	draw_rect(rect,PAPER if active else (GOLD if hot else Color("31433fee")))
	write(rect.get_center()+Vector2(0,6),label,17,INK if hot or active else PAPER,null,.5,false)

func _draw()->void:
	if not visible or ghost==null or clean: return
	_buttons.clear()
	var c:=ghost.car
	if view==SKID and c.underbody.region:_marker(c.underbody.point)
	var a:=Vector2(36,32)
	draw_rect(Rect2(a,Vector2(354,104)),GLASS)
	draw_rect(Rect2(a,Vector2(5,104)),GOLD)
	write(a+Vector2(24,40),"慢动作回放",24,PAPER)
	write(a+Vector2(333,40),"%+.3f s"%(-ago/History.RATE),22,GOLD,mono,1.)
	var gear:="R" if c.drive.gear<0 else ("N" if c.drive.gear==0 else str(c.drive.gear)+" 挡")
	write(a+Vector2(24,81),"%.1f km/h"%[absf(c.speed)*3.6],20,PAPER,mono)
	write(a+Vector2(181,80),c.drive.MODES[c.drive.mode]+"   "+gear,17,GRAY)
	write(a+Vector2(333,80),"%+.1f°"%rad_to_deg(ghost.rotation.x),17,GRAY,mono,1.)
	_wheel_table(Vector2(size.x-431.,32.))
	if view==SKID:_diagram(a+Vector2(0.,110.))
	if view>=GEAR:_links(a+Vector2(0.,110.))
	var at:=Vector2(36,size.y-176)
	var width:=size.x-72.
	draw_rect(Rect2(at,Vector2(width,145)),GLASS)
	_button(KEY_SPACE,Rect2(at+Vector2(18,16),Vector2(128,43)),("暂停" if playing else "播放")+"   空格",true)
	_button(KEY_UP,Rect2(at+Vector2(154,16),Vector2(104,43)),["1/8","1/4","1/2","1"][rate]+" ×   ↑↓")
	_button(KEY_C,Rect2(at+Vector2(266,16),Vector2(156,43)),VIEWS[view]+"   C")
	_button(KEY_I,Rect2(at+Vector2(430,16),Vector2(165,43)),"行程差峰值  I" if view>=GEAR else ("接触峰值   I" if view==SKID else "轮荷峰值   I"))
	write(at+Vector2(621,44),"← →   单帧      右键   环视      滚轮   缩放      H   隐藏",16,GRAY)
	_button(KEY_K,Rect2(at+Vector2(width-295,16),Vector2(123,43)),"曲线   K")
	_button(KEY_ESCAPE,Rect2(at+Vector2(width-164,16),Vector2(146,43)),"返回   Esc")
	_timeline=Rect2(at+Vector2(111,72),Vector2(width-199,58))
	var left:=_timeline.position.x
	var end:=_timeline.end.x
	var base:=_timeline.end.y-7.
	var cut:=end-_timeline.size.x*ago/(history.count-1)
	var peak:=end-_timeline.size.x*_peak/(history.count-1)
	for j in _wave.size():
		var x:=lerpf(left,end,float(j)/(_wave.size()-1))
		line(Vector2(x,base),Vector2(x,base-1.-_wave[j]*39.),Color("91b7ac") if x<cut else Color("506465"),1.6)
	line(Vector2(left,base),Vector2(cut,base),GOLD,2.)
	line(Vector2(cut,base),Vector2(end,base),GRAY,1.)
	line(Vector2(cut,base-48),Vector2(cut,base+5),PAPER,2.5)
	draw_circle(Vector2(cut,base),5.5,PAPER)
	draw_colored_polygon(PackedVector2Array([Vector2(peak-6,base-53),Vector2(peak+6,base-53),Vector2(peak,base-44)]),GOLD)
	write(at+Vector2(20,119),"%.1f s"%(-(history.count-1.)/History.RATE),16,GRAY,mono)
	write(at+Vector2(width-19,119),"现在",16,GRAY,null,1.)

func _wheel_table(p:Vector2)->void:
	draw_rect(Rect2(p,Vector2(395,200)),GLASS)
	var cols:=[19,143,227,303,373]
	for i in 5:
		write(p+Vector2(cols[i],29),["车轮","轮荷 kN","行程 mm","滑移 %","路面"][i],15,GRAY,null,0. if i==0 else 1.)
	line(p+Vector2(17,42),p+Vector2(376,42))
	for i in 4:
		var wheel:=ghost.car.wheels[i]
		var a:=p+Vector2(0,69+i*37)
		_buttons[KEY_1+i]=Rect2(a+Vector2(8,-24),Vector2(379,35))
		if view==i+1 or _hover==KEY_1+i: draw_rect(_buttons[KEY_1+i],Color("344b45e1"))
		draw_circle(a+Vector2(22,-6),4.,Plots.PALETTE[i])
		write(a+Vector2(36,0),["左前","右前","左后","右后"][i],16)
		var clear:=wheel.load_n<1.
		write(a+Vector2(cols[1],0),"卸载" if clear else "%.2f"%(wheel.load_n*.001),17,RED if clear else GOLD,null if clear else mono,1.)
		write(a+Vector2(cols[2],0),"%+d"%roundi(wheel.travel*1000.),17,PAPER,mono,1.)
		write(a+Vector2(cols[3],0),"—" if clear else "%+d"%roundi(wheel.slip*100.),17,PAPER,mono,1.)
		write(a+Vector2(cols[4],0),Ground.LABEL[wheel.surface],15,GRAY,null,1.)
	var level:=204.
	if view in [1,2,3,4]:
		level+=83.
		var tire:=ghost.car.wheels[view-1].rubber
		var d:=ghost.car.wheels[view-1].disc
		draw_rect(Rect2(p+Vector2(0,204),Vector2(395,79)),GLASS)
		write(p+Vector2(17,233),"盘面  %.0f °C       %.1f kW       可用力矩  %.0f%%"%[d.surface,d.power_kw,d.capacity*100.],16,RED if d.capacity<.8 else PAPER)
		write(p+Vector2(17,265),"胎面  %.1f °C     %.1f kW       胎压  %.1f kPa"%[tire.tread,tire.power_kw,tire.kpa],16,GOLD if tire.tread>77. else PAPER)
	var q:=p+Vector2(0,level)
	var u:=ghost.car.underbody
	_buttons[KEY_5]=Rect2(q,Vector2(395,47))
	draw_rect(_buttons[KEY_5],Color("344b45e1") if view==SKID or _hover==KEY_5 else GLASS)
	write(q+Vector2(17,30),"5    底盘",16,GOLD)
	write(q+Vector2(142,30),Underbody.LABEL[u.region],16,PAPER)
	write(q+Vector2(373,30),"%.2f kN"%(u.load_n*.001),17,GOLD if u.region else GRAY,mono,1.)

	for i in 3:
		var k:=KEY_6+i
		var rect:=Rect2(q+Vector2(i*133.,51.),Vector2(129.,43.))
		_buttons[k]=rect
		draw_rect(rect,GOLD if view==GEAR+i else (Color("344b45e1") if _hover==k else GLASS))
		write(rect.get_center()+Vector2(0.,6.),["6  悬架","7  前桥","8  后桥"][i],16,INK if view==GEAR+i else PAPER,null,.5,false)

func _links(at:Vector2)->void:
	var w:=ghost.car.wheels
	var show_rear:=view==BEAM
	var index:=2 if show_rear else 0
	var left:=w[index]
	var right:=w[index+1]
	var actual:=absf(right.travel-left.travel)*1e3
	var range_mm:=1.e3*(right.centre().x-left.centre().x)
	draw_rect(Rect2(at,Vector2(354,193)),GLASS)
	var label:="后桥 · 整体桥" if show_rear else "前桥 · 双横臂"
	if view==GEAR:label="左右行程差"
	write(at+Vector2(21,32),label,18,GOLD)
	write(at+Vector2(331,32),"局部坐标",15,GRAY,null,1.)
	line(at+Vector2(18,47),at+Vector2(336,47))
	var first:=absf(w[0].travel-w[1].travel)*1e3
	var last:=absf(w[2].travel-w[3].travel)*1e3
	var names:=["前轮","后轮","后桥倾角"] if view==GEAR else ["左右行程差","水平轮距","后桥倾角" if show_rear else "外倾角  左 / 右"]
	var a:=first if view==GEAR else actual
	var values:=["%.1f mm"%a,"%.1f mm"%(last if view==GEAR else range_mm),"%+.2f°"%rad_to_deg(w[2].link.roll)]
	if view==FRONT:values[2]="%+.2f°  /  %+.2f°"%[rad_to_deg(left.link.roll),-rad_to_deg(right.link.roll)]
	for i in 3:
		var offset:=at+Vector2(0.,77.+34.*i)
		write(offset+Vector2(21,0),names[i],16,PAPER)
		write(offset+Vector2(331,0),values[i],17,PAPER,mono,1.)
	write(at+Vector2(21,175),"右键旋转　滚轮缩放　0 恢复外观",15,GRAY)

func _marker(point:Vector3)->void:
	if lens.is_position_behind(point):return
	var spot:=lens.unproject_position(point)
	if not Rect2(Vector2.ZERO,size).has_point(spot):return
	draw_circle(spot,14.,Color("101a1b9c"))
	draw_arc(spot,13.,0.,TAU,48,GOLD,2.,true)
	for i in 4:
		var n:=Vector2.RIGHT.rotated(i*PI*.5)
		line(spot+n*9.,spot+n*18.,GOLD,2.)
	draw_circle(spot,3.,PAPER)

func _diagram(p:Vector2)->void:
	var c:=ghost.car
	var u:=c.underbody
	draw_rect(Rect2(p,Vector2(354,212)),GLASS)
	write(p+Vector2(20,31),"俯视",16,GRAY)
	write(p+Vector2(89,30),"前",14,PAPER)
	var mid:=p+Vector2(95,120)
	var m:=31.
	var frame:=Color("7b9089")
	draw_rect(Rect2(mid-Vector2(22,71),Vector2(44,142)),Color("30403e"))
	for i:float in [-1.,1.]:
		line(mid+Vector2(i*16,-68),mid+Vector2(i*16,68),frame,3.)
		line(mid+Vector2(-26,i*Truck.BASE*m*.5),mid+Vector2(26,i*Truck.BASE*m*.5),frame,3.)
		line(mid+Vector2(-29,i*72),mid+Vector2(29,i*72),frame,4.)
	draw_circle(mid+Vector2(0,Truck.BASE*m*.5),5.,frame)
	for w in c.wheels:
		var at:=mid+Vector2(w.mount.x,w.mount.z)*m
		draw_rect(Rect2(at-Vector2(6,13),Vector2(12,26)),PAPER if w.load_n>60. else RED)
	if u.region:
		var local:=ghost.to_local(u.point)
		var at:=mid+Vector2(local.x,local.z)*m
		draw_circle(at,9.,Color(GOLD,.24))
		draw_arc(at,9.,0.,TAU,28,GOLD,1.8,true)
		draw_circle(at,3.2,GOLD)
	write(p+Vector2(158,34),Underbody.LABEL[u.region],21,GOLD if u.region else GRAY)
	line(p+Vector2(158,47),p+Vector2(334,47))
	var frame_now:=history.frame(roundi(ago))
	var texts:=[["接地","%d / 4"%c.grounded],["车身","%.1f kN"%(c.chassis.load_n*.001)],["后桥","%.1f kN"%(c.axle.load_n*.001)],
		["刮擦","%.1f kW"%(frame_now[History.CONTACT_W]*.001)],["累计","%.1f kJ"%(u.work_j*.001)]]
	for i in texts.size():
		write(p+Vector2(158,73+i*30),texts[i][0],16,GRAY)
		write(p+Vector2(334,73+i*30),texts[i][1],17,PAPER,mono,1.)

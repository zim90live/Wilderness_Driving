extends "res://ui/ink.gd"
const Ground = preload("res://physics/ground.gd")
const Truck = preload("res://physics/truck.gd")
const Drive = preload("res://physics/powertrain.gd")
const Stage = preload("res://world/stage.gd")
const Terrain = preload("res://world/terrain.gd")
const Route = preload("res://world/route.gd")
const Driver = preload("res://vehicle/driver.gd")
var car: Truck
var stage: Stage
var driver: Driver
var game: Node
var telemetry := false
var clean_view := false
var message := ""
var message_clock := 0.0
var _arrival := 0.0
var _map := ShaderMaterial.new()
var _map_rect: ColorRect
var _fade := 1.0
var _pad := false

func _ready() -> void:
	setup_type()
	mouse_filter=MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_map_rect=ColorRect.new()
	_map_rect.mouse_filter=MOUSE_FILTER_IGNORE
	_map.shader=preload("res://ui/map.gdshader")
	_map.set_shader_parameter("terrain", ImageTexture.create_from_image(Terrain.HEIGHT))
	_map.set_shader_parameter("mini",true)
	_map_rect.material=_map
	_map_rect.show_behind_parent=true
	add_child(_map_rect)
	stage.reached.connect(notice)

func notice(value: String) -> void:
	message_clock=2.2
	message=value

func _process(dt: float) -> void:
	message_clock=maxf(0.,message_clock-dt)
	_fade=move_toward(_fade,1.0 if driver.hold else 0.,dt*.77)
	_pad=driver.device>=0
	if stage.finished:
		_arrival+=dt
	else:
		_arrival=0.0
	_map_rect.visible=not clean_view and Stage.PLACES[stage.location]>=0
	if _map_rect.visible:
		_map_rect.size=Vector2.ONE*206
		_map_rect.position=Vector2(48,size.y-254)
		_map.set_shader_parameter("origin",Vector2(car.position.x,car.position.z))
		_map.set_shader_parameter("yaw",car.rotation.y)
		_map.set_shader_parameter("width_m",_width())
	queue_redraw()

func _width() -> float:
	return 146.+minf(85.,car.linear_velocity.length()*3.1)

func _draw() -> void:
	if clean_view:
		return
	_header()
	if game.camera.aimed and message_clock<=.0:
		var at:=Vector2(size.x*.5,74.)
		var backing:bool=game.camera.reversing
		var direction:="后视   ·   后轮" if backing else "前视   ·   前轮"
		var cue:=direction+"预计轮迹" if game.camera.guide.visible else ("后视相机" if backing else "前视相机")
		draw_rect(Rect2(at-Vector2(105,27),Vector2(210,42)),GLASS)
		write(at,cue,16,GOLD,face,.5,false)
	_instruments()
	if Stage.PLACES[stage.location]>=0:
		_nav()
	else:
		_meter()
	if telemetry:
		_diagnostics()
	else:
		var p := Vector2(size.x-46,57)
		draw_rect(Rect2(p-Vector2(162,26),Vector2(179,70)),Color("111b1da0"))
		write(p,"菜单与地图    ESC" if not _pad else "菜单与地图    START",17,PAPER,null,1.)
		write(p+Vector2(0,29),"车辆数据    TAB" if not _pad else "车辆数据    VIEW",15,PAPER,null,1.)
	if car.water.depth>.045 or car.water.flooded:
		var p := Vector2(45,204)
		var label := "涉水    %.0f cm"%maxf(0.,car.water.depth*100.)
		if car.water.flooded:
			label="进气口浸水   ·   G 绞盘  /  R 复位" if not _pad else "进气口浸水   ·   LB + RB 绞盘  /  B 复位"
		var width:=face.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x+30
		draw_rect(Rect2(p-Vector2(0,28),Vector2(width,43)),GLASS)
		write(p+Vector2(15,0),label,17,RED if car.water.flooded else PAPER)
	_brake_advisory()
	_underbody()
	if car.winch.attached:
		var w:=car.winch
		var at:=Vector2(size.x*.5,size.y-58.)
		draw_rect(Rect2(at-Vector2(202,34),Vector2(404,51)),GLASS)
		write(at,"绞盘    %.1f m      %.1f kN       松开脱钩"%[w.distance,w.pull*.001],18,GOLD,face,.5)
		line(at+Vector2(-202,17),at+Vector2(-202+404*w.pull/w.RATED,17),GOLD,3.)
	if message_clock>0:
		var w := maxf(272.,face.get_string_size(message,HORIZONTAL_ALIGNMENT_LEFT,-1,19).x+61)
		var center := Vector2(size.x*.5,80)
		draw_rect(Rect2(center-Vector2(w*.5,33),Vector2(w,51)),GLASS)
		line(center-Vector2(w*.5,33),center+Vector2(w*.5,-33),GOLD,2)
		write(center,message,19,PAPER,face,.5,false)
	if car.drive.manual.enabled and not car.winch.attached and not car.water.flooded:
		_clutch()
	elif driver.crawl and not car.winch.attached and not car.water.flooded:
		_pace()
	elif _fade>.01 and not car.winch.attached and not car.drive.manual.enabled and not driver.pointer.active:
		var hint := "W  起步      S  刹车 · 停稳再按倒车      C  视角      R  复位"
		if _pad: hint="RT  起步      LT  刹车 · 停稳再按倒车      Y  视角      B  复位"
		var at := Vector2(size.x*.5,size.y-53)
		draw_rect(Rect2(at-Vector2(271,30),Vector2(542,46)),Color(GLASS,.76*_fade))
		write(at,hint,17,Color(PAPER,_fade),face,.5)
	if stage.finished:
		_result()
	elif driver.pointer.active:
		_pointer()

func _pointer()->void:
	var control:=driver.pointer
	var full:=control.mode==Driver.Pointer.BOTH
	var raised:=car.winch.attached or car.drive.manual.enabled or driver.crawl
	var bottom:=143. if raised else 32.
	var p:=Vector2(size.x*.5,size.y-bottom-(60. if full else 25.))
	draw_rect(Rect2(p-Vector2(174.,24.),Vector2(348.,84. if full else 49.)),GLASS)
	var center:=p+Vector2(5,0)
	var v:=control.axes
	for i in (2 if full else 1):
		var axis:=v.x if i==0 else v.y
		var col:=GOLD if not i else (LIME if axis>=0. else RED)
		var label:="转向" if not i else ("上推" if axis>0. else ("下拉" if axis<0. else "踏板"))
		if i and axis!=0.:
			var swapped:=car.drive.gear<0 and not car.drive.manual.enabled
			label="油门" if (axis>0.)!=swapped else "刹车"
			col=LIME if label=="油门" else RED
		write(p+Vector2(-157,6),label,16,PAPER)
		var end:=center+Vector2(101.*axis,0)
		line(center-Vector2(101.,0.),center+Vector2(101.,0.),Color("5b6762"),4.)
		line(center-Vector2(0.,8.),center+Vector2(0.,8.),PAPER,1.6)
		if absf(axis)>.01:line(center,end,col,5.)
		draw_circle(end,5.,col,true,-1.,true)
		write(p+Vector2(160,6),"%d%%"%roundi(absf(axis)*100.),15,col,mono,1.)
		p.y+=34.
		center.y+=34.

func _underbody()->void:
	var u:=car.underbody
	if u.age>.66 or u.last_region==0:return
	if not telemetry and u.recent_n<1200.:return
	var p:=Vector2(45,254 if car.water.depth<=.045 and not car.water.flooded else 304)
	var supported:=u.age<.065 and u.load_n>5500. and car.grounded<=2
	var state:="架空" if supported else ("接触" if u.age<.065 else "刚才")
	var label:String=state+"     "+u.LABEL[u.last_region]+"     %.1f kN"%(u.recent_n*.001)
	if telemetry:label+="       接地  %d/4"%car.grounded
	var width:=face.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x+30
	var opacity:=1.-smoothstep(.47,.66,u.age)
	draw_rect(Rect2(p-Vector2(0,28),Vector2(width,43)),Color(GLASS,opacity*GLASS.a))
	write(p+Vector2(15,0),label,17,Color(RED if supported else GOLD,opacity))

func _brake_advisory()->void:
	var hottest:=0.
	var hot_tire:=0.
	var film:=0.
	var cap:=1.
	for w in car.wheels:
		hottest=maxf(hottest,w.disc.surface)
		hot_tire=maxf(hot_tire,w.rubber.tread)
		film=maxf(film,w.disc.film)
		cap=minf(cap,w.disc.capacity)
	if hottest<300. and (film<.48 or cap>.94) and hot_tire<85.:return
	var p:=Vector2(45,254 if car.water.depth>.045 or car.water.flooded else 204)
	var warning:="制动盘高温    %d °C"%roundi(hottest) if hottest>=300. else "制动盘潮湿"
	var label:=warning+"     ·     可用力矩  %.0f%%"%(cap*100.)
	if hottest<300. and cap>.94 and hot_tire>=85.:label="胎面过热    %d °C     ·     附着力下降"%roundi(hot_tire)
	var width:=face.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x+30
	draw_rect(Rect2(p-Vector2(0,28),Vector2(width,43)),GLASS)
	write(p+Vector2(15,0),label,17,RED if hottest>395. else GOLD)

func _pace()->void:
	var pos:=Vector2(size.x*.5-232.,size.y-85.)
	draw_rect(Rect2(pos,Vector2(464,55)),GLASS)
	var mode:="蠕行" if driver.driving_crawl else "限速"
	write(pos+Vector2(18,35),mode,17,PAPER)
	for i in 5:
		var at:=pos+Vector2(80+i*20,27.)
		line(at,at+Vector2(13,0),GOLD if i<=driver.pace else LINE,7.)
	var speed:=driver.target_speed(car.drive.mode==Drive.LOW)
	write(pos+Vector2(196,36),"%.1f km/h"%speed,20,GOLD,mono)
	write(pos+Vector2(445,35),"LB + ↓ ↑" if _pad else "− / +  调速",16,GRAY,null,1.)

func _clutch()->void:
	var d:=car.drive
	var m:=d.manual
	var origin:=Vector2(size.x*.5-270.,size.y-109.)
	draw_rect(Rect2(origin,Vector2(540,81)),GLASS)
	var heat:=m.temperature
	var tint:=RED if m.stalled or heat>168. else GOLD
	var tip:="Shift 踩下   ·   Q 半联动   ·   [  ] 换挡" if not _pad else "按住 LB 踩下   ·   方向键 ↓ ↑ 换挡"
	if m.starter>0.:tip="起动机运转中     保持离合分离"
	elif m.stalled:
		tip="熄火     按住 Shift，再按 I 启动" if not _pad else "熄火     按住 LB，再按 L3 启动"
	elif heat>168.:tip="离合过热    ·    停车挂空挡，等待冷却"
	elif d.gear==0:
		tip="按住 Shift    ] 一挡    [ 倒挡    T 退出" if not _pad else "按住 LB    ↑ 一挡    ↓ 倒挡    L3 退出"
	elif d.gear<0:tip="倒挡     W 加油    S 制动" if not _pad else "倒挡     RT 加油    LT 制动"
	elif d.gear==1 and absf(car.speed)<.7 and m.pedal>.8:
		tip="按住 Z + W，松开 Shift 缓抬" if not _pad else "轻扣 RT，松开 LB 起步"
	if _pad and driver.profile.uses_lever() and not m.stalled and heat<168. and d.gear>=0:
		var pull:="下拉" if driver.profile.values[Driver.Profile.CLUTCH]==1 else "上推"
		tip="右摇杆"+pull+"踩离合    方向键 ↓ ↑ 换挡"
	write(origin+Vector2(18,28),"手动离合",18,tint)
	write(origin+Vector2(127,28),tip,17,PAPER)
	write(origin+Vector2(18,63),"踏板",16,GRAY)
	var a:=origin+Vector2(71,57)
	line(a,a+Vector2(250,0),Color("485658"),7.)
	if m.pedal>.001:line(a,a+Vector2(250*m.pedal,0),tint,7.)
	line(a+Vector2(135,-7),a+Vector2(135,7),PAPER,2.)
	write(origin+Vector2(384,63),"%d%%"%roundi(m.pedal*100.),16,PAPER,mono,1.)
	write(origin+Vector2(521,63),"离合  %d °C"%roundi(heat),16,tint,null,1.)

func _header() -> void:
	var p := Vector2(45,43)
	var trial: bool = Stage.PLACES[stage.location]<0
	draw_rect(Rect2(p,Vector2(321,95)),GLASS)
	draw_rect(Rect2(p,Vector2(4,95)),GOLD)
	var title: String = "松岭环线" if not trial else Stage.LAB[stage.location]
	write(p+Vector2(21,35),title,24,PAPER,face,0.,false)
	write(p+Vector2(302,34),"试车场" if trial else Stage.clock(stage.elapsed),20,GOLD,mono,1.,false)
	line(p+Vector2(21,47),p+Vector2(301,47))
	if not trial:
		write(p+Vector2(21,77),"%02d / %02d"%[stage.next+1,Stage.GATES.size()],16,GRAY,mono,0,false)
		write(p+Vector2(110,77),Stage.NAMES[stage.next],17,PAPER,face,0,false)
		var txt := "%d m"%roundi(stage.remaining)
		write(p+Vector2(301,77),txt,17,PAPER,mono,1.,false)
		var dist := clampf(stage.distance/Route.LENGTH,0.,1.)
		line(p+Vector2(4,95),p+Vector2(4+317*dist,95),GOLD,3.)
		var reset:="B" if _pad else "R"
		if stage.finished:
			write(p+Vector2(4,124),"已通过全部标杆",16,LIME)
		elif stage.missed:
			write(p+Vector2(4,124),"漏过标杆    调头或按 %s 返回"%reset,17,GOLD)
		elif stage.error>7.:
			write(p+Vector2(4,124),"偏离路线    %s  返回山路"%reset,18,GOLD)
		elif stage.wrong_way:
			write(p+Vector2(4,124),"行驶方向相反    请调头",18,GOLD)
		elif stage.practice:
			write(p+Vector2(5,124),"练习模式   ·   不计个人纪录",15,GRAY)
		elif stage.delta_time>0.:
			write(p+Vector2(5,124),"对比最佳圈    %+.2f s"%stage.last_delta,17,LIME if stage.last_delta<0. else GOLD)
		elif stage.best>0.:
			write(p+Vector2(5,124),"个人最佳    "+Stage.clock(stage.best),16)
	else:
		var course: String = ["平直柏油路   /   280 m","左右交替起伏   /   ±174 mm","连续短波   /   53 mm","最大坡度   /   44.5 %","三级台阶   /   建议 4L 蠕行","左柏油   /   右湿泥   /   38.4 %","湿滑上坡   /   锚桩在右侧","两排标杆之间为浅水区","观察高度牌  ·  选线减轻托底","按住 G 收绳，轻踩油门脱困"][stage.location-5]
		if stage.location==13:
			course="完成   /   摩擦功越低越好" if stage.rescued else "高度牌单位 mm    /    已通过 %d  道"%stage.cleared_ribs
			if stage.missed:course="漏过第 %d 道    /    退回标线重过"%(stage.cleared_ribs+1)
		if stage.location==14:
			if stage.rescued:course="已脱困   /   四轮接地"
			elif car.winch.attached:course="继续收绳    /    轻踩油门"
			elif _pad:course="按住 LB + RB 收绳，轻踩油门"
		write(p+Vector2(21,77),course,17,PAPER,null,0.,false)
		line(p+Vector2(4,95),p+Vector2(4+317*stage.distance/maxf(1.,stage.distance+stage.remaining),95),GOLD,3.)

func _nav() -> void:
	var c := Vector2(151,size.y-151)
	var pos := Vector2(car.position.x,car.position.z)
	var angle := car.rotation.y
	var zoom := 206./_width()
	draw_arc(c,104,0,TAU,96,Color("182322ca"),5,true)
	draw_arc(c,102,0,TAU,96,Color("e9e8df96"),1.2,true)
	var north := Vector2.UP.rotated(angle)
	draw_circle(c+north*100,12,INK)
	write(c+north*100+Vector2(0,5),"N",15,GOLD,mono,.5,false)
	var paths: Array[PackedVector2Array]=[]
	var path := PackedVector2Array()
	for i in range(stage.nearest-100,stage.nearest+101):
		var idx:=posmod(i,Route.POINTS.size())
		var offset: Vector2=(Route.POINTS[idx]-pos).rotated(angle)*zoom
		if offset.length()<98:
			path.append(c+offset)
		else:
			if path.size()>1: paths.append(path)
			path=PackedVector2Array()
	if path.size()>1: paths.append(path)
	for points in paths:
		draw_polyline(points,INK,9,true)
		draw_polyline(points,PAPER,4,true)
	var goal: Vector2=(Route.POINTS[Route.KNOTS[Stage.GATES[stage.next]]]-pos).rotated(angle)*zoom
	var marker := c+goal.limit_length(92)
	draw_circle(marker,7.8,INK)
	draw_circle(marker,5.2,RED if stage.missed else GOLD)
	_arrow(c,0.,GOLD,1.0)
	write(c+Vector2(0,134),"%d m   /   %s"%[roundi(car.position.y+1311),Ground.LABEL[car.wheels[0].surface]],16,PAPER,null,.5)

func _arrow(at: Vector2,angle: float,color: Color,scale_n: float) -> void:
	var shape := PackedVector2Array()
	for point: Vector2 in [Vector2(0,-14),Vector2(10,10),Vector2(0,6),Vector2(-10,10)]:
		shape.append(at+point.rotated(angle)*scale_n)
	draw_colored_polygon(shape,color)
	shape.append(shape[0])
	draw_polyline(shape,INK,2,true)

func _instruments() -> void:
	var c := Vector2(size.x-167,size.y-155)
	var d := car.drive
	var rpm := d.rpm
	var speed := absi(roundi(car.indicated_speed*3.6))
	for i in 11:
		draw_circle(c,124-i*4,Color(.018,.032,.034,.091))
	var a := PI*.76
	var range_a := PI*1.46
	draw_arc(c,108,a,a+range_a,112,Color("1a1e1fbb"),14,true)
	for i in 70:
		var theta := a+range_a*i/70.
		var color := RED if i>=60 else (GOLD if i*100<rpm else Color("d2d7cabb"))
		var radius := 99. if i%10==0 else 104.
		line(c+Vector2.from_angle(theta)*radius,c+Vector2.from_angle(theta)*113.,color,3.5 if i%10==0 else 1.6)
		if i%10==0:
			write(c+Vector2.from_angle(theta)*86.+Vector2(0,5),str(i/10),15,PAPER,mono,.5)
	draw_arc(c,118,a,a+range_a*minf(rpm/7000.,1.),80,RED if rpm>5990 else GOLD,4,true)
	write(c+Vector2(0,21),"%d"%speed,79,PAPER,num,.5)
	write(c+Vector2(0,45),"km/h",15,GRAY,mono,.5)
	var gear := ("D" if d.auto_shift else "M")+str(d.gear) if d.gear>0 else ("R" if d.gear<0 else "N")
	draw_rect(Rect2(c+Vector2(-62,64),Vector2(124,35)),GLASS)
	write(c+Vector2(-31,90),gear,24,GOLD,num,.5,false)
	line(c+Vector2(0,70),c+Vector2(0,94))
	write(c+Vector2(31,90),Drive.MODES[d.mode],24,PAPER,num,.5,false)
	var status := ""
	if d.manual.stalled: status="启动中" if d.manual.starter>0. else "熄火"
	elif car.handbrake: status="手刹"
	elif driver.crawl: status="蠕行"
	elif car.stability.active: status="ESC"
	elif d.tc: status="TCS"
	elif car.abs_active: status="ABS"
	elif driver.gentle: status="轻踩"
	elif not d.aids: status="辅助关"
	elif not d.stability_enabled: status="稳定关" if d.traction_enabled else "仅 ABS"
	if status!="": write(c+Vector2(0,-42),status,16,GOLD,face,.5)
	var locks := ("前锁  " if d.front_locked else "")+("后锁  " if d.rear_locked else "")
	var mean_kpa:=0.
	for w in car.wheels:mean_kpa+=.25*w.rubber.kpa
	write(c+Vector2(0,134),locks+"%d kPa"%roundi(mean_kpa),16,GOLD if locks!="" else PAPER,face,.5)
	var base := c-Vector2(144,4)
	for j in 2:
		var q := base+Vector2(j*10,0)
		var force := car.braking if j==0 else d.pedal
		line(q,q+Vector2.DOWN*68,GLASS,6)
		line(q+Vector2.DOWN*68,q+Vector2.DOWN*68*(1.-force),RED if j==0 else LIME,5)

func _meter() -> void:
	var p:=Vector2(46,size.y-169)
	draw_rect(Rect2(p,Vector2(293,124)),GLASS)
	var i := stage.location-5
	var label: String=["制动距离","最大左右行程差","垂直加速度峰值","最大俯仰角","最大左右行程差","最大左右轮速差","最深车辙","最大浸水深度","车底摩擦功","峰值绞盘拉力"][i]
	var units: String=["%.2f m","%.0f mm","%.2f g","%.1f°","%.0f mm","%.0f rpm","%.0f mm","%.0f cm","%.1f kJ","%.1f kN"][i]
	write(p+Vector2(16,30),label,18)
	write(p+Vector2(273,30),"%.0f km/h"%stage.brake_speed if i==0 else "%.0f m"%stage.distance,16,GRAY,mono,1.)
	write(p+Vector2(15,92),units%(stage.brake_distance if i==0 else stage.peak_measurement),49,GOLD,num)

func _diagnostics() -> void:
	var p := Vector2(size.x-405,44)
	draw_rect(Rect2(p,Vector2(361,376)),GLASS)
	write(p+Vector2(19,30),"车辆遥测",18)
	write(p+Vector2(122,30),"K  曲线    P  回放",14,GOLD)
	write(p+Vector2(342,30),"%d FPS"%int(Engine.get_frames_per_second()),14,GRAY,mono,1.)
	line(p+Vector2(18,44),p+Vector2(342,44))
	write(p+Vector2(17,67),"车轮      轮荷         行程        滑移率       路面",15,GRAY)
	for i in 4:
		var w := car.wheels[i]
		var at := p+Vector2(20,96+i*30)
		var color := PAPER if w.load_n>60 else RED
		write(at,["左前","右前","左后","右后"][i],15,color)
		write(at+Vector2(102,0),"%4.1fkN"%(w.load_n/1000.),14,color,mono,1.)
		write(at+Vector2(183,0),"%+dmm"%roundi(w.travel*1000),14,color,mono,1.)
		write(at+Vector2(259,0),"%+d%%"%roundi(w.slip*100),14,GOLD if absf(w.slip)>.2 else color,mono,1.)
		write(at+Vector2(322,0),Ground.LABEL[w.surface] if w.load_n>60 else "悬空",15,color,face,1.)
	line(p+Vector2(18,202),p+Vector2(342,202))
	write(p+Vector2(19,229),"俯仰  %+.1f°     侧倾  %+.1f°"%[rad_to_deg(car.rotation.x),rad_to_deg(car.rotation.z)],16)
	write(p+Vector2(19,255),"转速  %d rpm     传动扭矩  %d N·m"%[car.drive.rpm,car.drive.driveline_nm],15)
	write(p+Vector2(19,280),"横向  %+.2f g       纵向  %+.2f g"%[car.g_force.x,-car.g_force.z],15)
	write(p+Vector2(19,307),"制动盘 °C",15,GRAY)
	write(p+Vector2(19,332),"胎面 °C",15,GRAY)
	write(p+Vector2(19,357),"胎压 kPa",15,GRAY)
	for i in 4:
		var rubber:=car.wheels[i].rubber
		write(p+Vector2(147+i*63,332),"%.1f"%rubber.tread,15,GOLD if rubber.tread>75. else PAPER,mono,1.)
		write(p+Vector2(147+i*63,357),"%.1f"%rubber.kpa,15,PAPER,mono,1.)
		var temp:=car.wheels[i].disc.surface
		write(p+Vector2(147+i*63,307),"%d"%roundi(temp),15,RED if temp>395. else (GOLD if temp>=300. else PAPER),mono,1.)

func _result() -> void:
	var c := Vector2(size.x*.5,size.y*.23)
	draw_rect(Rect2(c-Vector2(215,94),Vector2(430,189)),GLASS)
	write(c-Vector2(0,50),"松岭环线    /    全部通过",20,GOLD,face,.5)
	write(c+Vector2(0,21),Stage.clock(stage.elapsed),58,PAPER,num,.5)
	var value := "新个人纪录" if stage.record else ("练习完赛" if stage.practice else "完赛")
	if stage.delta_time>0. and not stage.practice:
		value+="  %+.2f s"%stage.last_delta
	write(c+Vector2(0,64),value+("    ·    B  重新开始" if _pad else "    ·    R  重新开始"),17,GRAY,face,.5)

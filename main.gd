extends Node3D
const Terrain = preload("res://world/terrain.gd")
const Recovery = preload("res://vehicle/recovery.gd")
const Feedback = preload("res://world/feedback.gd")
const Forest = preload("res://world/forest.gd")
const Props = preload("res://world/props.gd")
const Stage = preload("res://world/stage.gd")
const Truck = preload("res://physics/truck.gd")
const Sable = preload("res://vehicle/sable.gd")
const Driver = preload("res://vehicle/driver.gd")
const Mirrors = preload("res://vehicle/mirrors.gd")
const Chase = preload("res://vehicle/camera.gd")
const Mix = preload("res://audio/vehicle_mix.gd")
const Hud = preload("res://ui/hud.gd")
const Menu = preload("res://ui/menu.gd")
const Recorder = preload("res://vehicle/recorder.gd")
const History = preload("res://vehicle/history.gd")
const Replay = preload("res://ui/replay.gd")
const Shower = preload("res://world/shower.gd")
const WindowView=preload("res://vehicle/window_view.gd")
const SAVE := "user://sable.cfg"
const DEFAULTS := [100,240,100,100,100,1,1,67,0,1,74,0,1,0,2,68]
const LOW := [50,130,80,65,65,0,0,43,0,0,0,0,0,0,0,50]
const HIGH := [175,280,130,145,145,3,1,118,2,2,100,2,2,2,3,82]
const STEP := [5,10,5,5,5,1,1,3,1,1,5,1,1,1,1,2]
var options: Array = DEFAULTS.duplicate()
var recovery := Recovery.new()
var effects := Feedback.new()
var map := Terrain.new()
var forest:=Forest.new()
var props:=Props.new()
var car := Truck.new()
var model := Sable.new()
var driver := Driver.new()
var camera := Chase.new()
var stage := Stage.new(map,car)
var mixer := Mix.new()
var hud := Hud.new()
var menu := Menu.new()
var recorder := Recorder.new()
var history := History.new()
var replay := Replay.new()
var shower:=Shower.new()
var windows:=WindowView.new()
var testing := false
var _ready_to_pause := false
var _inverted := 0.0

func _ready() -> void:
	add_child(map)
	map.add_child(forest)
	map.add_child(props)
	recovery.car=car
	recovery.anchors=forest.anchors.duplicate()
	recovery.anchors.append_array(props.anchors)
	add_child(recovery)
	add_child(car)
	car.terrain = map.sample
	car.add_child(model)
	effects.car=car
	effects.map=map
	add_child(effects)
	camera.car = car
	camera.driver = driver
	camera.motion=model.pilot.motion
	add_child(camera)
	windows.subject=model
	add_child(windows)
	shower.car=car
	shower.chase=camera
	add_child(shower)
	var mirrors:=Mirrors.new()
	mirrors.player=car
	mirrors.chase=camera
	car.add_child(mirrors)
	mixer.car = car
	add_child(mixer)
	var layer := CanvasLayer.new()
	add_child(layer)
	hud.car = car
	hud.driver = driver
	hud.game = self
	hud.stage = stage
	layer.add_child(hud)
	recovery.alert.connect(hud.notice)
	menu.game = self
	menu.stage = stage
	menu.plots.logbook=recorder
	layer.add_child(menu)
	replay.game=self
	replay.history=history
	layer.add_child(replay)
	stage.complete.connect(save_settings)
	Input.joy_connection_changed.connect(func(_id,_connected): driver.refresh())
	if not testing:
		var cfg := ConfigFile.new()
		if cfg.load(SAVE)==OK:
			stage.read_times(cfg)
			driver.profile.read(cfg)
			driver.pace=clampi(int(cfg.get_value("aids","crawl_step",2)),0,4)
			for i in DEFAULTS.size():
				options[i]=clampi(int(cfg.get_value("options",str(i),DEFAULTS[i])),LOW[i],HIGH[i])
	_apply_settings()
	jump(0)
	_ready_to_pause=true

func _process(_dt:float)->void:
	sightline(car.view_pose().origin)

func sightline(center:Vector3)->void:
	forest.sightline(center)
	props.pennant.set_shader_parameter("vehicle",center)

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_WM_WINDOW_FOCUS_OUT,NOTIFICATION_WM_MOUSE_EXIT] and _ready_to_pause:
		driver.pointer.clear()
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and _ready_to_pause and not testing and is_inside_tree() and not get_tree().paused:
		menu.open()

func save_settings() -> void:
	if testing:
		return
	var cfg := ConfigFile.new()
	stage.write_times(cfg)
	driver.profile.write(cfg)
	cfg.set_value("aids","crawl_step",driver.pace)
	for i in options.size():
		cfg.set_value("options",str(i),options[i])
	if cfg.save(SAVE)!=OK:
		hud.notice("设置未能写入本机")

func _exit_tree()->void:
	driver.quiet()

func get_option(i: int) -> String:
	if i>=options.size():
		return ""
	var v: int=options[i]
	match i:
		1: return "%d kPa"%v
		5: return ["全部关闭","全部开启","仅 ABS","ABS + 牵引力"][v]
		6: return "开启" if v else "关闭"
		7: return "%.1f m"%(v*.1)
		8: return ["白天","日落","夜间"][v]
		9: return ["流畅","均衡","精细"][v]
		11: return ["干燥","小雨","大雨"][v]
		12: return Driver.Pointer.LABELS[v]
		13: return Truck.Rack.MODES[v]
		14: return Chase.HeadRig.LABEL[v]
		15: return "%d°"%v
	return "%d%%"%v

func adjust(i: int,direction: int) -> void:
	if i>=options.size():
		options=DEFAULTS.duplicate()
	else:
		var v: int=options[i]+direction*STEP[i]
		options[i]=wrapi(v,LOW[i],HIGH[i]+1) if i in [5,6,8,9,11,12,13,14] else clampi(v,LOW[i],HIGH[i])
	_apply_settings()

func _apply_settings() -> void:
	driver.pointer.mode=options[12]
	car.column.mode=options[13]
	driver.sensitivity=options[0]*.01
	car.pressure=options[1]/240.
	for wheel in car.wheels:
		wheel.rubber.fill(car.pressure)
		wheel.spring_scale=options[2]*.01
		wheel.compression_scale=options[3]*.01
		wheel.rebound_scale=options[4]*.01
	car.drive.aids=bool(options[5])
	car.drive.traction_enabled=options[5] in [1,3]
	car.drive.stability_enabled=options[5]==1
	driver.vibration=bool(options[6])
	camera.distance=options[7]*.1
	camera.view_mode=options[14]
	camera.cabin_fov=options[15]
	if map.clock_time!=options[8]:
		map.set_light(options[8])
		model.lights=options[8]==2
	var wet:float=[0.,.44,1.][options[11]]
	if car.wetness!=wet:
		car.wetness=wet
		map.set_weather(wet)
		shower.running=true
	shower.light=[1.,.73,.43][options[8]]
	var quality: int=options[9]
	windows.quality=quality
	if map.reflection!=null:map.reflection.quality=quality
	map.sun.directional_shadow_max_distance=[48.,76.,99.][quality]
	map.sun.directional_shadow_mode=DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if quality<2 else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	map.sun.directional_shadow_split_1=[.24,.17,.065][quality]
	get_viewport().msaa_3d=[Viewport.MSAA_DISABLED,Viewport.MSAA_2X,Viewport.MSAA_4X][quality]
	mixer.level=options[10]*.01

func jump(id: int) -> void:
	stage.jump(id)
	effects.clear()
	_reset()
	if id>=5:
		hud.telemetry=true
	hud.message_clock=0.0

func _reset() -> void:
	camera.reset()
	driver.reset()
	model.pilot.reset()
	recorder.clear()
	history.clear()
	_inverted=0.

func _physics_process(dt: float) -> void:
	recovery.command(Input.is_physical_key_pressed(KEY_G) or (driver.button(JOY_BUTTON_LEFT_SHOULDER) and driver.button(JOY_BUTTON_RIGHT_SHOULDER)))
	if car.winch.attached:
		driver.hold=false
	driver.update(car,dt)
	mixer.interior=camera.mode==1
	model.mud=effects.mud
	stage.update(dt)
	recorder.sample(car)
	model.pilot.advance(car.rack,car.g_force,dt)
	model.pilot.motion.advance(dt,car.global_transform,car.linear_velocity,car.angular_velocity,car.rack,Truck.BASE,car.drive.gear>0)
	history.record(car,model,shower.phase)
	if absf(car.position.x)>312 or absf(car.position.z)>312 or car.position.y < -9:
		stage.recover()
		_reset()
		hud.notice("已返回安全路段")
	if car.basis.y.y<0.22:
		_inverted+=dt
		if _inverted>1.6:
			hud.notice("车辆倾覆    按 R 复位")
	else:
		_inverted=0.

func _unhandled_input(event: InputEvent) -> void:
	var pointer:=driver.pointer
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_LEFT:
			if event.pressed and not event.button_mask&MOUSE_BUTTON_MASK_RIGHT:pointer.begin()
			else:pointer.clear()
		elif event.pressed and event.button_index==MOUSE_BUTTON_RIGHT:
			pointer.clear()
	if event is InputEventMouseMotion:
		if event.button_mask&MOUSE_BUTTON_MASK_RIGHT:
			pointer.clear()
			camera.drag(event.relative)
		elif event.button_mask&MOUSE_BUTTON_MASK_LEFT:
			pointer.travel(event.relative)
		else:pointer.clear()
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			adjust(15 if camera.mode==1 else 7,-1)
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			adjust(15 if camera.mode==1 else 7,1)
	if event is InputEventKey and event.pressed and not event.echo:
		action(event.physical_keycode)
	if event is InputEventJoypadButton and event.pressed:
		if event.button_index in [JOY_BUTTON_DPAD_UP,JOY_BUTTON_DPAD_DOWN] and driver.button(JOY_BUTTON_LEFT_SHOULDER) and not car.drive.manual.enabled:
			action(KEY_EQUAL if event.button_index==JOY_BUTTON_DPAD_UP else KEY_MINUS)
			return
		if event.button_index==JOY_BUTTON_LEFT_STICK:
			if driver.button(JOY_BUTTON_LEFT_SHOULDER) and not (car.drive.manual.enabled and car.drive.manual.stalled):
				action(KEY_T)
			elif car.drive.manual.enabled and car.drive.manual.stalled:
				action(KEY_I)
			else:action(KEY_M)
			return
		var keys := {JOY_BUTTON_Y:KEY_C, JOY_BUTTON_B:KEY_R, JOY_BUTTON_X:KEY_X,JOY_BUTTON_RIGHT_STICK:KEY_L,JOY_BUTTON_DPAD_LEFT:KEY_E,JOY_BUTTON_DPAD_RIGHT:KEY_F,JOY_BUTTON_BACK:KEY_TAB,JOY_BUTTON_DPAD_UP:KEY_BRACKETRIGHT,JOY_BUTTON_DPAD_DOWN:KEY_BRACKETLEFT}
		if keys.has(event.button_index):
			action(keys[event.button_index])

func action(key: Key) -> void:
	var d:=car.drive
	match key:
		KEY_U:
			adjust(12,1)
			hud.notice(["鼠标驾驶已关闭","左键拖动转向    ·    W / S 控制踏板","左键拖动     左右转向    上推加速    下拉制动"][options[12]])
		KEY_EQUAL,KEY_MINUS,KEY_KP_ADD,KEY_KP_SUBTRACT:
			if d.manual.enabled:
				hud.notice("手动离合下不启用蠕行辅助")
				return
			var step:=1 if key==KEY_EQUAL or key==KEY_KP_ADD else -1
			driver.pace=clampi(driver.pace+step,0,4)
			hud.notice("蠕行设定    %.1f km/h     ·     第 %d 级"%[driver.target_speed(d.mode==d.LOW),driver.pace+1])
		KEY_C,KEY_N:
			camera.switch(key==KEY_N)
			hud.notice(Chase.VIEWS[camera.mode])
		KEY_R:
			stage.recover()
			_reset()
			hud.notice("车辆已复位")
		KEY_L:
			model.lights=not model.lights
			if not model.lights: model.high_beam=false
			hud.notice("前灯开启" if model.lights else "前灯关闭")
		KEY_J:
			model.high_beam=not model.high_beam
			if model.high_beam: model.lights=true
			hud.notice("车顶辅助灯开启" if model.high_beam else "车顶辅助灯关闭")
		KEY_V:
			shower.running=not shower.running
			hud.notice("自动雨刷开启" if shower.running else "自动雨刷关闭")
		KEY_TAB: hud.telemetry=not hud.telemetry
		KEY_H:
			hud.clean_view=not hud.clean_view
			camera.clean=hud.clean_view
		KEY_F11:
			var full := DisplayServer.window_get_mode()==DisplayServer.WINDOW_MODE_FULLSCREEN
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
		KEY_T:
			if car.linear_velocity.length()>.39:
				hud.notice("停车后再切换离合模式")
				return
			if d.manual.enabled and d.manual.stalled:
				hud.notice("请先启动发动机或复位")
				return
			d.select_clutch(not d.manual.enabled)
			driver.reset()
			hud.notice("手动离合    ·    当前空挡" if d.manual.enabled else "自动换挡    ·    自动离合")
		KEY_I:
			if not d.manual.enabled:return
			if d.flooded:
				hud.notice("进气口仍在水中")
				return
			if driver.clutch_down():d.manual.request=1.
			if d.manual.crank(d.gear==0,d.flooded):
				hud.notice("起动机接通")
			elif d.manual.stalled and d.manual.starter<=0.:
				hud.notice("踩下离合或挂空挡后启动")
		KEY_M:
			if d.manual.enabled:
				action(KEY_T)
				return
			d.auto_shift=not d.auto_shift
			hud.notice("自动换挡" if d.auto_shift else "手动换挡    [ 减挡    ] 升挡")
		KEY_BRACKETLEFT,KEY_BRACKETRIGHT:
			if d.manual.enabled:
				var warning:=d.manual_shift(d.gear+(-1 if key==KEY_BRACKETLEFT else 1),car.speed,driver.clutch_down())
				if warning!="":hud.notice(warning)
				else:hud.message_clock=0.
				return
			if d.gear<1:
				return
			var to := clampi(d.gear+(-1 if key==KEY_BRACKETLEFT else 1),1,6)
			if absf(car.speed)/.414*_predicted_ratio(d,to)>6300:
				hud.notice("转速过高，无法降挡")
				return
			d.auto_shift=false
			d.shift(to)
		KEY_X,KEY_E,KEY_F:
			if car.linear_velocity.length()>2.6:
				hud.notice("请减速至 9 km/h 以下")
				return
			if key==KEY_X:
				if d.manual.enabled and d.gear!=0:
					hud.notice("切换分动箱前请挂空挡")
					return
				d.select_range((d.mode+1)%3,car.speed)
				hud.notice(["2H   后轮驱动","4H   高速四驱","4L   低速四驱"][d.mode])
			elif key==KEY_E:
				d.rear_locked=not d.rear_locked
				hud.notice("后差速器锁止" if d.rear_locked else "后差速器解锁")
			elif d.mode==0:
				hud.notice("请先切换至四驱")
			else:
				d.front_locked=not d.front_locked
				hud.notice("前差速器锁止" if d.front_locked else "前差速器解锁")

func _predicted_ratio(d,gear: int) -> float:
	return d.RATIOS[gear]*d.FINAL*(d.LOW_RATIO if d.mode==2 else 1.0)*d.RPM

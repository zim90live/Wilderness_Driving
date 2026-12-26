extends "res://tests/gamepad.gd"
## Swept transfer functions, transactional calibration, paused preview, and
## a launch using a completely analogue clutch. No physical controller needed.
const Profile=preload("res://vehicle/control_profile.gd")
const Setup=preload("res://vehicle/axis_setup.gd")
const Driver=preload("res://vehicle/driver.gd")
var render:=false

func key(k:Key,state:bool)->void:
	var ev:=InputEventKey.new()
	ev.physical_keycode=k
	ev.keycode=k
	ev.pressed=state
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func frames(n:int)->void:
	for i in n:await process_frame

func snap(id:int)->void:
	if not render:return
	await frames(3)
	RenderingServer.force_draw(false,1./30.)
	root.get_texture().get_image().save_png("/tmp/wd-controls%d.png"%id)

func verify_curves(p:Profile)->void:
	var success:=true
	for bias in [-80,-50,0,55,85,100]:
		for dz in [0,35,105,300]:
			for top in [550,830,1000]:
				var prev:=0.
				for k in 1001:
					var v:=p.curve(k*.001,dz,top,bias)
					success=success and v>=prev-.000001 and v>=0. and v<=1.+.000001
					if k<=dz:success=success and v==0.
					if k>=top:success=success and v>.99999
					prev=v
	check(success,"72,072 monotonic response samples including endpoints")
	check(absf(p.wheel(-.48)+.285103)<.00001 and is_zero_approx(p.wheel(.105)),"standard steering defaults")
	p.values[Profile.CENTRE]=80
	check(p.wheel(.08)==0. and is_equal_approx(p.wheel(.44),-p.wheel(-.28)),"centering trim is symmetric")
	var cfg:=ConfigFile.new()
	p.write(cfg)
	var fresh:=Profile.new()
	fresh.read(cfg)
	check(p.values==fresh.values,"profile roundtrip")
	cfg.set_value("controller","steering_centre",9999)
	cfg.set_value("controller","clutch_axis",1.6)
	cfg.set_value("controller","brake_end",3)
	fresh.read(cfg)
	check(fresh.values[Profile.CENTRE]==180 and not fresh.uses_lever() and fresh.values[Profile.STOP_END]==550,"invalid profile fields")
	p.restore()
	fresh.read(ConfigFile.new())
	check(p.values==fresh.values,"previous save compatibility")

func _run()->void:
	render=DisplayServer.get_name()!="headless"
	game=MAIN.instantiate()
	game.testing=true
	root.add_child(game)
	game.jump(5)
	var d:Driver=game.driver
	var p:=d.profile
	verify_curves(p)
	game.options[6]=0
	game._apply_settings()
	d.device=-1
	await steps(125)
	await tap(JOY_BUTTON_START)
	await tap(JOY_BUTTON_LEFT_SHOULDER)
	var panel=game.menu.controller
	var m:Setup=panel.meter
	check(paused and game.menu.tab==4,"open controller panel")
	await tap(JOY_BUTTON_X)
	check(m.phase==Setup.IDLE and not m.note.is_empty(),"missing device")
	await tap(JOY_BUTTON_DPAD_DOWN)
	await tap(JOY_BUTTON_DPAD_DOWN)
	await tap(JOY_BUTTON_DPAD_RIGHT)
	key(KEY_Z,true)
	key(KEY_W,true)
	await frames(4)
	check(absf(panel.preview.y-.33)<.001 and panel.raw.y==1.,"keyboard preview reads adjusted gentle pedal")
	await snap(0)
	key(KEY_W,false)
	key(KEY_Z,false)
	d.device=SLOT
	axis(JOY_AXIS_LEFT_X,.51)
	await tap(JOY_BUTTON_X)
	await frames(48)
	check(m.phase==Setup.IDLE and not m.note.is_empty(),"reject moving stick during neutral capture")
	axis(JOY_AXIS_LEFT_X,.074)
	axis(JOY_AXIS_TRIGGER_LEFT,.029)
	var before:=p.values.duplicate()
	await tap(JOY_BUTTON_X)
	await frames(45)
	check(m.phase==Setup.TRAVEL and p.values==before,"calibration is tentative")
	axis(JOY_AXIS_LEFT_X,-.846)
	axis(JOY_AXIS_TRIGGER_RIGHT,.91)
	await frames(3)
	await tap(JOY_BUTTON_A)
	check(m.phase==Setup.TRAVEL and not m.note.is_empty(),"reject incomplete range")
	axis(JOY_AXIS_LEFT_X,.951)
	axis(JOY_AXIS_TRIGGER_LEFT,.766)
	await frames(3)
	await snap(1)
	await tap(JOY_BUTTON_A)
	check(m.phase==Setup.CONFIRM and p.values==before,"confirm before applying")
	await snap(2)
	await tap(JOY_BUTTON_B)
	check(paused and game.menu.visible and m.phase==Setup.IDLE and p.values==before,"cancel keeps original settings")
	axis(JOY_AXIS_LEFT_X,.074)
	axis(JOY_AXIS_TRIGGER_LEFT,0.)
	axis(JOY_AXIS_TRIGGER_RIGHT,0.)
	await tap(JOY_BUTTON_X)
	await frames(44)
	axis(JOY_AXIS_LEFT_X,-.846)
	axis(JOY_AXIS_TRIGGER_RIGHT,.91)
	await frames(3)
	axis(JOY_AXIS_LEFT_X,.951)
	axis(JOY_AXIS_TRIGGER_LEFT,.766)
	await frames(3)
	await tap(JOY_BUTTON_A)
	await tap(JOY_BUTTON_A)
	print("new profile ",p.values)
	check(m.phase==Setup.IDLE and abs(p.values[Profile.CENTRE]-74)<2 and p.values[Profile.STEER_END] in [866,867],"apply centre and symmetric end stops")
	check(d.trigger(JOY_AXIS_TRIGGER_RIGHT)>.999 and d.trigger(JOY_AXIS_TRIGGER_LEFT)>.999,"full pedals after calibration")
	check(d.stick(JOY_AXIS_LEFT_X)>.999,"full steering after calibration")
	axis(JOY_AXIS_LEFT_X,-.35)
	axis(JOY_AXIS_TRIGGER_RIGHT,.41)
	axis(JOY_AXIS_TRIGGER_LEFT,0.)
	await frames(5)
	check(absf(panel.preview.x-d.stick(JOY_AXIS_LEFT_X))<.001 and d.stick(JOY_AXIS_LEFT_X)<0.,"steering preview matches active input")
	for j in 8:await tap(JOY_BUTTON_DPAD_UP)
	await snap(3)
	await tap(JOY_BUTTON_X)
	d.device=-1
	await frames(3)
	check(m.phase==Setup.IDLE and not m.note.is_empty(),"unplug during calibration")
	d.device=SLOT
	axis(JOY_AXIS_LEFT_X,0.)
	axis(JOY_AXIS_TRIGGER_RIGHT,0.)
	await tap(JOY_BUTTON_DPAD_DOWN)
	await tap(JOY_BUTTON_A)
	check(p.values!=Profile.DEFAULTS and panel.reset_pending,"do not reset immediately")
	await tap(JOY_BUTTON_A)
	check(p.values==Profile.DEFAULTS and game.options[6]==0,"controller defaults preserve other options")
	for j in 3:await tap(JOY_BUTTON_DPAD_UP)
	await tap(JOY_BUTTON_DPAD_RIGHT)
	check(p.uses_lever() and p.values[Profile.CLUTCH]==1,"choose analogue clutch")
	await tap(JOY_BUTTON_START)
	press(JOY_BUTTON_LEFT_SHOULDER,true)
	await tap(JOY_BUTTON_LEFT_STICK)
	press(JOY_BUTTON_LEFT_SHOULDER,false)
	var c=game.car
	var clutch=c.drive.manual
	axis(JOY_AXIS_RIGHT_Y,1.)
	await steps(22)
	check(clutch.enabled and clutch.pedal>.999 and absf(game.camera.tilt)<.001,"clutch owns vertical axis only in direct mode")
	await tap(JOY_BUTTON_DPAD_UP)
	check(c.drive.gear==1,"select first with axis")
	axis(JOY_AXIS_TRIGGER_RIGHT,.34)
	axis(JOY_AXIS_RIGHT_Y,.545)
	await steps(126)
	check(absf(clutch.pedal-.54)<.002 and c.speed>.5 and not clutch.stalled,"analogue bite")
	var bite_speed:float=c.speed
	var bite_work:float=clutch.energy_j
	await snap(4)
	for j in 50:
		axis(JOY_AXIS_RIGHT_Y,.545*(1-(j+1)*.02))
		await steps(2)
	await steps(200)
	print("analogue launch speed ",c.speed," rpm ",c.drive.rpm," throttle ",c.throttle," pedal ",clutch.pedal," coupled ",c.drive.clutch," stalled ",clutch.stalled)
	check(not clutch.stalled and clutch.pedal<.001 and c.drive.clutch>.95 and c.speed>2.8 and c.speed>bite_speed+1.2,"analogue launch")
	print("locked Δrpm ",clutch.shaft_rpm-c.drive.rpm," kW ",clutch.slip_kw," change in energy ",clutch.energy_j-bite_work)
	check(absf(clutch.shaft_rpm-c.drive.rpm)<25. and clutch.energy_j>=bite_work and clutch.slip_kw<.1,"analogue lockup")
	axis(JOY_AXIS_TRIGGER_RIGHT,0.)
	p.adjust(Profile.CLUTCH,1)
	axis(JOY_AXIS_RIGHT_Y,-1.)
	await steps(21)
	check(clutch.pedal>.98,"inverted clutch")
	axis(JOY_AXIS_RIGHT_Y,0.)
	await tap(JOY_BUTTON_B)
	await steps(100)
	await tap(JOY_BUTTON_LEFT_STICK)
	axis(JOY_AXIS_RIGHT_Y,.63)
	await steps(55)
	check(not clutch.enabled and absf(game.camera.tilt)>.11,"normal camera restored")
	axis(JOY_AXIS_RIGHT_Y,0.)
	await tap(JOY_BUTTON_B)
	await steps(110)
	await tap(JOY_BUTTON_X)
	press(JOY_BUTTON_LEFT_SHOULDER,true)
	for i in 3:await tap(JOY_BUTTON_DPAD_DOWN)
	check(d.pace==0 and c.drive.mode==2 and d.target_speed(true)==2. and c.drive.auto_shift,"LB and direction select legal minimum")
	axis(JOY_AXIS_TRIGGER_RIGHT,1.)
	await steps(735)
	print("low pace ",c.speed*3.6)
	check(d.driving_crawl and absf(c.speed*3.6-2.)<.3,"actual slow crawl")
	await snap(5)
	for i in 5:
		key(KEY_EQUAL,true)
		key(KEY_EQUAL,false)
		await frames(1)
	await steps(554)
	check(d.pace==4 and c.drive.gear==1 and absf(c.speed*3.6-10.)<.39,"increase pace without gear change")
	axis(JOY_AXIS_TRIGGER_RIGHT,0.)
	await steps(10)
	check(not d.driving_crawl and d.crawl and c.throttle==0.,"descent holds no throttle")
	await snap(6)
	press(JOY_BUTTON_LEFT_SHOULDER,false)
	await tap(JOY_BUTTON_B)
	await steps(93)
	key(KEY_MINUS,true)
	key(KEY_MINUS,false)
	await frames(3)
	check(d.pace==3 and d.target_speed(true)==7.5,"number row minus lowers pace")
	game.queue_free()
	await frames(5)
	print("inputs ",count," cases, ",failed," failed")
	quit(1 if failed else 0)

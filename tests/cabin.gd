extends "res://tests/charts.gd"
## Optional first-person modes, real motion on two surfaces, replay isolation.
const Rig=preload("res://vehicle/head_rig.gd")
const Truck=preload("res://physics/truck.gd")
const Film=preload("res://vehicle/history.gd")
const Cam=preload("res://vehicle/camera.gd")
var checks:=0

func check(ok:bool,msg:String)->void:
	checks+=1
	super.check(ok,msg)

func snap(id:int)->void:
	if not render:return
	for i in 5:await process_frame
	await RenderingServer.frame_post_draw
	var t:Transform3D=game.car.view_pose()
	# Sampling before _process can show the seat through the near plane.
	# Only validate after both camera and geometry have been published.
	var shift:Vector3=t.affine_inverse()*game.camera.global_position-Rig.EYE
	print("frame ",id," cabin offset ",shift," speed ",game.car.speed)
	check(shift.abs().x<.043 and shift.abs().y<.042 and shift.abs().z<.052,"rendered eye inside travel")
	root.get_texture().get_image().save_png("/tmp/wd-cab%d.png"%id)

func wheel(up:bool)->void:
	for down in [true,false]:
		var e:=InputEventMouseButton.new()
		e.button_index=MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN
		e.pressed=down
		e.position=Vector2(100.,220.)
		Input.parse_input_event(e)
		Input.flush_buffered_events()

func rough(track:int)->void:
	game.jump(track)
	await wait(119)
	var c:Truck=game.car
	var r:Rig=game.camera.motion
	var original:=c.position
	var high:=Vector3.ZERO
	var rates:=Vector3.ZERO
	var v2:=Vector3.ZERO
	var before:=Vector3.ZERO
	var bank:=Vector3.ZERO
	if track==9:
		await tap(KEY_X)
		await tap(KEY_E)
		await tap(KEY_F)
		key(KEY_SHIFT)
	key(KEY_W)
	var held:=true
	var count:=0
	var finite:=true
	for i in (2330 if track==9 else 1190):
		await physics_frame
		if track==7:
			if c.speed>9.4 and held:
				key(KEY_W,false)
				held=false
			elif c.speed<8.6 and not held:
				key(KEY_W)
				held=true
		var t:=c.global_transform
		for mode in 3:
			var y:float=(t*(Rig.EYE+r.eye(mode,1.))).y
			var a:=r.angles(mode,1.,0.)
			var b:=t.basis*Basis(Vector3.RIGHT,a.x)*Basis(Vector3.BACK,a.z)
			var slope:=atan2(b.x.y,maxf(.1,b.y.y))
			if i>182:
				v2[mode]+=pow((y-before[mode])*120.,2)
				rates[mode]+=pow((slope-bank[mode])*120.,2)
			before[mode]=y
			bank[mode]=slope
			if not (is_finite(y) and a.is_finite()):finite=false
		if i>182:count+=1
		high=high.max(r.offset.abs())
	key(KEY_W,false)
	key(KEY_SHIFT,false)
	for mode in 3:
		v2[mode]=sqrt(v2[mode]/count)
		rates[mode]=rad_to_deg(sqrt(rates[mode]/count))
	print("cabin lab ",track," moved ",snappedf(c.position.distance_to(original),.01),"m. RMS height velocity m/s ",v2,"  roll deg/s ",rates,"  peak travel mm ",high*1000.)
	check(finite and high.x<=Rig.TRAVEL.x and high.y<=Rig.TRAVEL.y and high.z<=Rig.TRAVEL.z,"travel limits")
	check(c.position.distance_to(original)>18.,"crossed the obstacles")
	check(v2[0]>.02 and v2[1]<v2[0]*.97,"stabilised height")
	check(rates[0]>.1 and rates[1]<rates[2] and rates[2]<rates[0],"stabilised bank")
	await snap(4 if track==7 else 5)

func _run()->void:
	render=DisplayServer.get_name()!="headless"
	if render:root.unfocusable=true
	game=MAIN.instantiate()
	game.testing=true
	root.add_child(game)
	game.jump(5)
	await wait(100)
	var cam:Cam=game.camera
	var c:Truck=game.car
	var h:Film=game.history
	var r:Rig=cam.motion
	await tap(KEY_C)
	await wait(8)
	check(cam.mode==1 and not cam.get_cull_mask_value(7) and cam.view_mode==Rig.NATURAL,"helmet hidden in cabin")
	check(cam.cabin_fov==68.,"default angle")
	var length_m:=cam.distance
	wheel(true)
	await wait(8)
	check(cam.fov==66. and cam.distance==length_m,"wheel adjusts cabin FOV alone")
	for i in 12:wheel(true)
	await wait(8)
	check(cam.fov==50.,"telephoto limit")
	await snap(0)
	for i in 19:wheel(false)
	await wait(8)
	check(cam.fov==82.,"wide angle limit")
	await snap(1)
	for i in 7:wheel(true)
	await tap(KEY_ESCAPE)
	await tap(KEY_E)
	for i in game.menu.SETTINGS.size()-14:await tap(KEY_UP)
	await tap(KEY_RIGHT)
	check(paused and game.menu.selection==14 and cam.view_mode==Rig.BEND,"bend select")
	await snap(2)
	await tap(KEY_RIGHT)
	check(cam.view_mode==Rig.FIXED,"fixed mode")
	await tap(KEY_LEFT)
	await tap(KEY_DOWN)
	await tap(KEY_LEFT)
	check(cam.cabin_fov==66. and game.get_option(15)=="66°","menu field of view")
	await tap(KEY_RIGHT)
	await tap(KEY_ESCAPE)
	key(KEY_W)
	await wait(347)
	key(KEY_W,false)
	key(KEY_D)
	await wait(102)
	print("glance ",rad_to_deg(r.rotation.y)," deg / rack ",rad_to_deg(c.rack)," deg")
	check(r.rotation.y<-.04 and c.rack<0.,"looks into bend")
	await snap(3)
	cam.drag(Vector2(-115.,0.))
	await wait(12)
	check(cam.orbit>.38 and r.angles(cam.view_mode,1.,cam.orbit).y==0.,"manual priority")
	key(KEY_D,false)
	key(KEY_B)
	await wait(8)
	check(cam.get_cull_mask_value(7) and cam.fov<62.,"rear check")
	key(KEY_B,false)
	await wait(12)
	check(not cam.get_cull_mask_value(7) and cam.fov==68.,"returns to cabin")
	await wait(91)
	await tap(KEY_P)
	var p=game.replay
	check(p.visible and paused,"replay")
	if p.visible:
		var tick:=0
		var magnitude:=0.
		for i in h.count:
			var f:=h.frame(i)
			if absf(f[Film.GAZE_Y])>magnitude:
				tick=i
				magnitude=absf(f[Film.GAZE_Y])
		var live:=r.rotation
		p.seek(tick)
		var past:=h.frame(tick)
		var other:Rig=p.ghost.pilot.motion
		check(magnitude>.05 and absf(other.rotation.y-past[Film.GAZE_Y])<.00001,"helmet replay")
		check(absf(other.offset.z-past[Film.EYE_Z])<.00001 and other!=r,"eye position")
		p.seek(0.)
		check(r.rotation==live,"independent of live")
		await tap(KEY_P)
	game.options[14]=Rig.STEADY
	game._apply_settings()
	await rough(7)
	await rough(9)
	game.jump(0)
	await wait(125)
	check(absf(r.rotation.y)<.001,"reset clears glance")
	game.queue_free()
	await process_frame
	print("cabin %d cases, %d failed"%[checks,failed])
	quit(1 if failed else 0)


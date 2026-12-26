extends SceneTree
## End-to-end integration test including user actions, pause and recovery.
const MAIN = preload("res://main.tscn")
var game
var failed := 0
var frames := 0
var t0 := 0
var results: Array[float]=[]
var render := false

func _initialize() -> void:
	call_deferred("_start")

func check(ok: bool,what: String) -> void:
	if ok: print("pass ",what)
	else:
		printerr("FAIL ",what)
		failed+=1

func key(code: Key,down:=true) -> void:
	var event:=InputEventKey.new()
	event.pressed=down
	event.physical_keycode=code
	event.keycode=code
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func tap(code: Key) -> void:
	key(code)
	key(code,false)
	await process_frame

func wait_steps(n: int) -> void:
	for i in n: await physics_frame

func check_rolling(direction:float)->void:
	# Follow a specific tread point from bottom dead centre. Test the
	# transform applied to the mesh rather than the sign of the RPM field.
	var local_points:Array[Vector3]=[]
	for hub:Node3D in game.model.hubs:
		local_points.append(hub.basis.inverse()*Vector3.DOWN*.412)
	await physics_frame
	for i in 4:
		var delta:Vector3=game.model.hubs[i].basis*local_points[i]-Vector3.DOWN*.412
		var treads:=delta.z*120.
		check(treads*direction>.25 and absf(treads-game.car.speed)<.35,"rolling wheel %d dir %d"%[i,int(direction)])
		var trailing:Vector3=game.model.carriers[i].basis.z
		check(trailing.normalized().z>.99,"trailing caliper %d"%i)
		check(absf(trailing.length()-(1. if i<2 else .914))<.0001,"caliper scale %d"%i)

func _process(dt: float) -> bool:
	if t0>0: results.append(dt)
	return false

func _start() -> void:
	render=DisplayServer.get_name()!="headless"
	game=MAIN.instantiate()
	game.testing=true
	root.add_child(game)
	await wait_steps(90)
	check(game.car.grounded==4,"stable spawn")
	await tap(KEY_ESCAPE)
	check(paused and game.menu.visible,"pause")
	if not paused:
		quit(1)
		return
	await tap(KEY_E)
	await tap(KEY_DOWN)
	await tap(KEY_LEFT)
	check(game.options[1]==230,"change tyre pressure")
	await tap(KEY_RIGHT)
	await tap(KEY_Q)
	for i in 5: await tap(KEY_DOWN)
	await tap(KEY_ENTER)
	check(not paused and game.stage.location==5,"jump to brake lane")
	if paused:
		quit(1)
		return
	await wait_steps(120)
	var anchor_start: Vector3=game.car.position
	key(KEY_G)
	await wait_steps(60)
	check(game.car.winch.attached and game.car.winch.pull>10.0,"winch lock")
	await wait_steps(360)
	print("recovered ",game.car.position.distance_to(anchor_start)," m / ",game.car.winch.pull," N")
	check(game.car.position.distance_to(anchor_start)>.32,"winch moves vehicle with no throttle")
	key(KEY_G,false)
	await wait_steps(10)
	check(not game.car.winch.attached and game.car.winch.pull==0.,"rope release")
	await tap(KEY_R)
	await wait_steps(80)
	var angles: Array[float]=[]
	for value in [50,100,175]:
		game.options[0]=value
		game._apply_settings()
		key(KEY_D)
		await wait_steps(20)
		angles.append(absf(rad_to_deg(game.car.rack)))
		key(KEY_D,false)
		await wait_steps(3)
		check(absf(rad_to_deg(game.car.rack))<angles[-1],"immediate rack unwind at %d%%"%value)
		await wait_steps(40)
		check(absf(game.car.rack)<.001,"rack self-centres")
	print("keyboard step at 50 / 100 / 175 percent ",angles)
	check(angles[0]>3. and angles[2]>angles[1]*1.6 and angles[1]>angles[0]*1.85,"turn-in response changes at the wheels")
	game.options[0]=100
	game._apply_settings()
	key(KEY_Z)
	key(KEY_W)
	await wait_steps(305)
	print("gentle speed ",game.car.speed*3.6)
	check(game.driver.gentle and is_equal_approx(game.car.throttle,.32) and game.car.speed>.5 and game.car.speed<7.,"gentle forward")
	await check_rolling(1.)
	key(KEY_W,false)
	key(KEY_S)
	await wait_steps(10)
	check(is_equal_approx(game.car.brake,.32),"gentle brake")
	await wait_steps(300)
	check(absf(game.car.speed)<.2 and game.car.drive.gear>0,"gentle stop")
	key(KEY_S,false)
	await wait_steps(24)
	key(KEY_S)
	await wait_steps(260)
	check(game.car.speed<-.4 and game.car.drive.gear<0 and is_equal_approx(game.car.throttle,.32),"gentle reverse")
	await check_rolling(-1.)
	key(KEY_S,false)
	key(KEY_Z,false)
	await tap(KEY_R)
	await wait_steps(80)
	await tap(KEY_X)
	check(game.car.drive.mode==2,"range selector")
	await tap(KEY_E)
	await tap(KEY_F)
	check(game.car.drive.rear_locked and game.car.drive.front_locked,"diff locks")
	await tap(KEY_F)
	await tap(KEY_E)
	await tap(KEY_X)
	await tap(KEY_X)
	await tap(KEY_C)
	check(game.camera.mode==1,"cockpit")
	await tap(KEY_C)
	await tap(KEY_C)
	await tap(KEY_C)
	check(game.camera.mode==4,"spotting camera")
	await tap(KEY_C)
	await tap(KEY_M)
	check(not game.car.drive.auto_shift,"manual")
	await tap(KEY_M)
	key(KEY_W)
	t0=Time.get_ticks_usec()
	await wait_steps(525)
	print("launch ",game.car.position," ",game.car.speed*3.6)
	check(game.car.speed>11 and game.car.position.x> -102,"accelerate")
	await tap(KEY_X)
	check(game.car.drive.mode==1,"range lockout")
	key(KEY_W,false)
	key(KEY_S)
	await wait_steps(420)
	check(absf(game.car.speed)<.15 and game.car.drive.gear>0,"brake stays held")
	check(game.stage.brake_distance>5.,"braking meter")
	key(KEY_S,false)
	await wait_steps(30)
	key(KEY_S)
	await wait_steps(240)
	check(game.car.speed<-.5 and game.car.drive.gear<0,"reverse on second press")
	check(game.model.reverse_mat!=null and game.model.reverse_lamp.visible and not game.model.beam.visible,"reverse lamp isolated")
	key(KEY_S,false)
	key(KEY_W)
	await wait_steps(375)
	check(game.car.speed>1.5 and game.car.drive.gear>0,"forward after reverse")
	check(not game.model.reverse_lamp.visible,"reverse lamp disengages")
	key(KEY_W,false)
	await tap(KEY_R)
	await wait_steps(90)
	check(game.driver.hold and absf(game.car.position.x+122)<.1,"reset")
	if render:
		results.sort()
		print("brake lane frame stats ",results.size()," ",results[results.size()/2]*1000.0,"ms median, p95 ",1000.0*results[floori(results.size()*.95)])
		results.clear()
	for i in game.stage.LAB.size():
		game.jump(i)
		await wait_steps(120)
		print(i," ",game.car.position," ",game.car.grounded," ",game.car.speed)
		if i==14:
			check(game.car.grounded==0 and absf(game.car.speed)<.01,"rescue starts stranded")
			check(game.car.underbody.region==6 and absf(game.car.underbody.load_n-21091.)<500.,"rescue static load")
		else:
			check(game.car.grounded>=3 and absf(game.car.speed)<.23,"start %d"%i)
	await tap(KEY_ESCAPE)
	await tap(KEY_E)
	for i in game.menu.SETTINGS.size()-11:await tap(KEY_UP)
	await tap(KEY_LEFT)
	check(game.options[11]==2 and game.car.wetness==1. and game.map.wetness==1.,"weather menu")
	await tap(KEY_ESCAPE)
	await wait_steps(18)
	check(game.shower.shower.visible and game.shower.phase>0.,"rain and wipers")
	await tap(KEY_V)
	await wait_steps(145)
	check(not game.shower.running and game.shower.phase==0.,"wipers return to park")
	await wait_steps(142)
	check(game.shower.parked>=.9,"rain refills parked sweep")
	await tap(KEY_C)
	await wait_steps(17)
	check(game.shower.pane.visible,"cockpit drops")
	game.adjust(11,1)
	await wait_steps(18)
	check(not game.shower.pane.visible and not game.shower.shower.visible and game.car.wetness==0.,"clear conditions")
	await tap(KEY_J)
	await wait_steps(12)
	check(game.model.beam_mat!=null and game.model.beam.visible and game.model.lamps[0].visible and not game.model.reverse_lamp.visible,"auxiliary lighting")
	await tap(KEY_L)
	await wait_steps(12)
	check(not game.model.beam.visible and not game.model.lamps[0].visible,"lamps off")
	print("failures ",failed)
	game.queue_free()
	await wait_steps(24)
	quit(1 if failed else 0)

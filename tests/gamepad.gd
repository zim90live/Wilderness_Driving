extends SceneTree
## Virtual Godot events cover the mapping before a real device is available.
const MAIN=preload("res://main.tscn")
const SLOT:=7
var game
var failed:=0
var count:=0

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool,description: String) -> void:
	count+=1
	if condition:
		print("pass ",description)
	else:
		failed+=1
		printerr("FAIL ",description)

func axis(id: JoyAxis,value: float) -> void:
	var ev:=InputEventJoypadMotion.new()
	ev.device=SLOT
	ev.axis=id
	ev.axis_value=value
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func press(id: JoyButton,down: bool) -> void:
	var ev:=InputEventJoypadButton.new()
	ev.device=SLOT
	ev.button_index=id
	ev.pressed=down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func tap(id: JoyButton) -> void:
	press(id,true)
	press(id,false)
	await process_frame

func steps(n: int) -> void:
	for i in n: await physics_frame

func _run() -> void:
	game=MAIN.instantiate()
	game.testing=true
	root.add_child(game)
	game.driver.device=SLOT
	game.options[6]=0
	game._apply_settings()
	game.jump(5)
	var car=game.car
	await steps(110)
	axis(JOY_AXIS_LEFT_X,.095)
	axis(JOY_AXIS_TRIGGER_RIGHT,.03)
	await steps(30)
	check(car.steering==0. and car.throttle==0. and game.driver.hold,"stick & trigger dead zone")
	axis(JOY_AXIS_LEFT_X,-.48)
	await steps(20)
	print("left stick at 48% ",car.steering," rack ",car.rack)
	check(car.steering<-.24 and car.steering>-.34 and car.rack>.07,"left turn proportional")
	axis(JOY_AXIS_LEFT_X,.98)
	await steps(90)
	check(car.steering>.95 and car.rack<-.45,"right turn full lock")
	axis(JOY_AXIS_LEFT_X,0.)
	await steps(55)
	check(absf(car.rack)<.001,"self centre")
	axis(JOY_AXIS_TRIGGER_RIGHT,.52)
	await steps(440)
	print("half pedal at 3.67 s ",car.speed*3.6," km/h")
	check(car.throttle>.48 and car.throttle<.52 and car.speed>4.,"analogue half throttle")
	axis(JOY_AXIS_TRIGGER_RIGHT,0.)
	axis(JOY_AXIS_TRIGGER_LEFT,.62)
	await steps(20)
	check(car.brake>.59 and car.brake<.63,"analogue brake")
	await steps(530)
	check(absf(car.speed)<.1 and car.drive.gear==1,"hold brake at stop")
	axis(JOY_AXIS_TRIGGER_LEFT,0.)
	await steps(25)
	axis(JOY_AXIS_TRIGGER_LEFT,.46)
	await steps(280)
	check(car.speed<-.5 and car.drive.gear<0,"reverse on second pull")
	axis(JOY_AXIS_TRIGGER_LEFT,0.)
	axis(JOY_AXIS_TRIGGER_RIGHT,.62)
	await steps(350)
	check(car.speed>.5 and car.drive.gear==1,"resume driving")
	axis(JOY_AXIS_TRIGGER_RIGHT,0.)
	press(JOY_BUTTON_A,true)
	await steps(10)
	check(car.handbrake,"handbrake")
	press(JOY_BUTTON_A,false)
	await tap(JOY_BUTTON_B)
	await steps(110)
	check(game.driver.hold and car.position.x< -121.,"reset to lane")
	await tap(JOY_BUTTON_X)
	await tap(JOY_BUTTON_DPAD_LEFT)
	await tap(JOY_BUTTON_DPAD_RIGHT)
	check(car.drive.mode==2 and car.drive.front_locked and car.drive.rear_locked,"transfer, axle locks")
	await tap(JOY_BUTTON_LEFT_STICK)
	await tap(JOY_BUTTON_DPAD_UP)
	check(not car.drive.auto_shift and car.drive.gear==2,"select second")
	await tap(JOY_BUTTON_DPAD_DOWN)
	await tap(JOY_BUTTON_LEFT_STICK)
	check(car.drive.auto_shift and car.drive.gear==1,"return to automatic")
	await tap(JOY_BUTTON_Y)
	check(game.camera.mode==1,"cockpit")
	await tap(JOY_BUTTON_RIGHT_STICK)
	check(game.model.lights,"headlamps")
	axis(JOY_AXIS_RIGHT_X,.81)
	await steps(80)
	check(absf(game.camera.orbit)>.16,"right stick view")
	axis(JOY_AXIS_RIGHT_X,0.)
	press(JOY_BUTTON_LEFT_SHOULDER,true)
	press(JOY_BUTTON_RIGHT_SHOULDER,true)
	await steps(48)
	check(car.winch.attached and car.winch.pull>0.,"dual shoulder recovery")
	press(JOY_BUTTON_RIGHT_SHOULDER,false)
	await steps(20)
	check(not car.winch.attached and game.driver.crawl,"release recovery")
	press(JOY_BUTTON_LEFT_SHOULDER,false)
	await tap(JOY_BUTTON_START)
	check(paused and game.menu.visible,"pause")
	await tap(JOY_BUTTON_RIGHT_SHOULDER)
	await tap(JOY_BUTTON_DPAD_DOWN)
	await tap(JOY_BUTTON_DPAD_LEFT)
	check(game.options[1]==230 and game.menu.tab==1,"settings")
	await tap(JOY_BUTTON_LEFT_SHOULDER)
	await tap(JOY_BUTTON_DPAD_DOWN)
	await tap(JOY_BUTTON_A)
	check(not paused and game.stage.location==6,"map and start")
	await steps(60)
	print("gamepad ",count," cases, ",failed," failed")
	game.queue_free()
	for i in 12: await process_frame
	quit(1 if failed else 0)

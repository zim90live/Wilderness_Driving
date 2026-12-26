extends SceneTree
## In-engine movie: live approach, last impact at 1/4 speed, charts, then
## the very same live run. Only the real input and replay controls are used.
const MAIN=preload("res://main.tscn")
const Player=preload("res://ui/replay.gd")
var game
var frame:=0

func _initialize()->void:
	call_deferred("_run")

func key(code:Key,down:bool)->void:
	var ev:=InputEventKey.new()
	ev.physical_keycode=code
	ev.keycode=code
	ev.pressed=down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func wait(n:int)->void:
	for i in n:
		await process_frame
		frame+=1

func _run()->void:
	game=MAIN.instantiate()
	game.testing=true
	root.add_child(game)
	game.jump(9)
	game.options[9]=2
	game._apply_settings()
	game.camera.mode=0
	game.camera.orbit=-.954
	game.camera.tilt=.199
	game.camera.distance=7.28
	game.camera._return=100.
	game.hud.clean_view=true
	await wait(26)
	game.action(KEY_X)
	game.action(KEY_E)
	game.action(KEY_F)
	key(KEY_SHIFT,true)
	key(KEY_W,true)
	await wait(201)
	print("start clip ",frame,"  x ",game.car.position.x)
	for i in 203:
		game.camera.orbit-=.0025
		await wait(1)
	var p:Player=game.replay
	var pose:Transform3D=game.car.transform
	print("view contact at ",frame," live ",pose.origin)
	p.open()
	p._action(KEY_I)
	var point:=p.ago
	p._set_view(1)
	p.seek(point+89.)
	p._action(KEY_DOWN)
	p._action(KEY_SPACE)
	print("peak recorded ",point," ticks ago")
	await wait(89)
	p.seek(point)
	print("pause at ",frame," load ",p.ghost.car.wheels[0].load_n)
	await wait(31)
	p._action(KEY_SPACE)
	await wait(104)
	p._set_view(0)
	p.elevation=.079
	p.course=-1.83
	p.distance=6.81
	p.clean=true
	for j in 108:
		p.course+=.0055
		await wait(1)
	p.seek(point)
	p.close(true)
	game.menu.plots.view=1
	game.menu.plots.window=0
	game.menu.queue_redraw()
	print("charts ",frame)
	await wait(92)
	assert(game.car.transform==pose)
	game.camera.orbit=.65
	game.camera.tilt=.147
	game.camera.distance=7.61
	game.hud.clean_view=false
	game.menu.close()
	print("live ",frame)
	await wait(141)
	key(KEY_W,false)
	key(KEY_SHIFT,false)
	print("end clip ",frame," x ",game.car.position.x)
	game.queue_free()
	await wait(3)
	quit()

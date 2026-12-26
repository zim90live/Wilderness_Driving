extends SceneTree
## A single take with engine audio, captured by the Godot Movie Writer.
## Inputs through the game's own key events. Run with --fixed-fps 30.
const Main=preload("res://main.tscn")
var game
var frame:=0
var failed:=0

func _initialize()->void:
	call_deferred("_run")

func key(code:Key,down:=true)->void:
	var event:=InputEventKey.new()
	event.physical_keycode=code
	event.keycode=code
	event.pressed=down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func hit(code:Key)->void:
	key(code)
	key(code,false)

func expect(pass_test:bool,what:String)->void:
	if not pass_test:
		printerr("FAIL ",what)
		failed+=1
	var c=game.car
	var d=c.drive
	print("%.2fs %-16s gear %d  %.2f km/h  %.1f rpm  pedal %.2f  work %.2f kJ  stalled %s"%[frame/30.,what,d.gear,c.speed*3.6,d.rpm,d.manual.pedal,d.manual.energy_j*.001,d.manual.stalled])

func wait(n:int)->void:
	for i in n:
		await process_frame
		frame+=1

func _run()->void:
	game=Main.instantiate()
	game.testing=true
	root.add_child(game)
	game.jump(5)
	game.hud.telemetry=false
	game.options[9]=2
	game._apply_settings()
	var c=game.car
	var d=c.drive
	var m=d.manual
	game.camera.orbit=-.66
	game.camera.tilt=.046
	game.camera.distance=6.4
	game.camera._return=100.
	await wait(22)
	hit(KEY_T)
	key(KEY_S)
	await wait(43)
	key(KEY_SHIFT)
	await wait(11)
	hit(KEY_BRACKETRIGHT)
	await wait(19)
	key(KEY_SHIFT,false)
	await wait(57)
	expect(m.stalled and d.rpm<35.,"stall")
	key(KEY_SHIFT)
	await wait(15)
	hit(KEY_I)
	await wait(43)
	expect(not m.stalled and d.rpm>785.,"start")
	key(KEY_Z)
	key(KEY_Q)
	key(KEY_W)
	key(KEY_S,false)
	key(KEY_SHIFT,false)
	await wait(53)
	expect(m.pedal>.53 and m.pedal<.55 and c.speed>1.,"bite")
	key(KEY_Q,false)
	await wait(55)
	expect(d.clutch>.96 and c.speed>3.,"lock")
	game.camera.reset()
	game.camera.mode=1
	game.hud.clean_view=true
	key(KEY_Z,false)
	await wait(46)
	key(KEY_W,false)
	key(KEY_SHIFT)
	await wait(7)
	hit(KEY_BRACKETRIGHT)
	await wait(9)
	key(KEY_SHIFT,false)
	key(KEY_W)
	await wait(42)
	expect(d.gear==2 and c.speed>9. and not m.stalled,"second")
	await wait(39)
	game.hud.clean_view=false
	game.camera.mode=0
	game.camera.reset()
	game.camera.orbit=.57
	game.camera._return=100.
	game.camera.distance=7.1
	key(KEY_W,false)
	await wait(30)
	key(KEY_S)
	await wait(30)
	key(KEY_SHIFT)
	await wait(6)
	hit(KEY_BRACKETLEFT)
	await wait(7)
	hit(KEY_BRACKETLEFT)
	await wait(40)
	key(KEY_SHIFT,false)
	await wait(25)
	expect(d.gear==0 and not m.stalled and absf(c.speed)<.15,"neutral")
	key(KEY_S,false)
	hit(KEY_K)
	game.menu._trigger(101)
	game.menu.queue_redraw()
	await wait(112)
	expect(paused and game.menu.plots.view==3,"clutch graph")
	game.queue_free()
	print("manual movie ",frame," frames, ",failed," failed")
	quit(1 if failed else 0)

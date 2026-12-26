extends SceneTree
## Deliberately exercise the direct-pedal mapping through Godot events.
const Main=preload("res://main.tscn")
const Drive=preload("res://physics/powertrain.gd")
const Log=preload("res://vehicle/recorder.gd")
const SLOT=5
var game
var failed:=0
var count:=0
var render:=false
func _initialize()->void:call_deferred("_run")
func wait(ticks:int)->void:
	for i in ticks:await physics_frame
func key(code:Key,state:=true)->void:
	var e:=InputEventKey.new()
	e.physical_keycode=code
	e.keycode=code
	e.pressed=state
	Input.parse_input_event(e)
	Input.flush_buffered_events()
func tap(code:Key)->void:
	key(code)
	key(code,false)
	await process_frame
func pad(id:JoyButton,pressed:=true)->void:
	var e:=InputEventJoypadButton.new()
	e.button_index=id
	e.device=SLOT
	e.pressed=pressed
	Input.parse_input_event(e)
	Input.flush_buffered_events()
func press(id:JoyButton)->void:
	pad(id)
	pad(id,false)
	await process_frame
func snap(id:int)->void:
	if not render:return
	for i in 4:await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("/tmp/wd-clutch%d.png"%id)
func check(ok:bool,note:String)->void:
	count+=1
	if not ok:
		failed+=1
		printerr("FAIL ",note)
	else:print("pass ",note)
func _run()->void:
	render=DisplayServer.get_name()!="headless"
	if render:root.unfocusable=true
	game=Main.instantiate()
	game.testing=true
	root.add_child(game)
	game.jump(5)
	game.hud.telemetry=false
	await wait(120)
	var c=game.car
	var d:Drive=c.drive
	var m:=d.manual
	await tap(KEY_T)
	check(m.enabled and d.gear==0 and not d.auto_shift,"enter in neutral")
	await tap(KEY_BRACKETRIGHT)
	check(d.gear==0,"reject shift without pedal")
	game.hud.message_clock=0.
	await snap(0)
	key(KEY_SHIFT)
	await wait(16)
	await tap(KEY_BRACKETRIGHT)
	check(d.gear==1 and m.pedal>.99 and not game.driver.crawl,"clutch shares crawl input only in manual")
	await tap(KEY_X)
	check(d.mode==Drive.FOUR,"range requires neutral")
	key(KEY_S)
	key(KEY_SHIFT,false)
	await wait(153)
	check(m.stalled and d.rpm<50.,"stall against brake")
	game.hud.message_clock=0.
	await snap(1)
	await tap(KEY_I)
	await wait(48)
	check(m.stalled and m.starter<=0.,"starter interlock")
	key(KEY_SHIFT)
	await wait(14)
	await tap(KEY_I)
	await wait(20)
	check(m.starter>0. and d.rpm>30. and d.rpm<700.,"starter spins real flywheel")
	for step in 6:
		await wait(20)
		print("crank %d rpm %.1f load %.2f pedal %.2f brake %.2f starter %.3f stalled %s"%[step,d.rpm,d.pedal,m.pedal,c.brake,m.starter,m.stalled])
	check(not m.stalled and absf(d.rpm-810.)<22.,"restart")
	key(KEY_S,false)
	key(KEY_Q)
	key(KEY_Z)
	key(KEY_W)
	key(KEY_SHIFT,false)
	await wait(123)
	print("bite test ",d.clutch," ",c.speed," ",d.rpm)
	check(absf(m.pedal-.54)<.005 and d.clutch<.35 and m.energy_j>1000. and not m.stalled,"hold bite")
	await snap(2)
	key(KEY_Q,false)
	await wait(289)
	check(c.speed>1.7 and d.clutch>.97 and not m.stalled,"start by easing the pedal")
	await tap(KEY_T)
	check(m.enabled,"mode locked out while moving")
	await tap(KEY_BRACKETRIGHT)
	check(d.gear==1,"stay in gear without clutch")
	key(KEY_W,false)
	key(KEY_Z,false)
	key(KEY_SHIFT)
	await wait(13)
	await tap(KEY_BRACKETRIGHT)
	check(d.gear==2,"upshift")
	await tap(KEY_BRACKETLEFT)
	await tap(KEY_BRACKETLEFT)
	check(d.gear==0,"back to neutral")
	await tap(KEY_BRACKETLEFT)
	check(d.gear==0,"reverse lockout while coasting")
	key(KEY_S)
	await wait(330)
	check(d.gear==0 and absf(c.speed)<.2,"brake does not select reverse")
	await tap(KEY_X)
	check(d.mode==Drive.LOW,"low range")
	await tap(KEY_BRACKETLEFT)
	check(d.gear==-1,"explicit reverse")
	key(KEY_S,false)
	key(KEY_Z)
	key(KEY_W)
	await wait(15)
	key(KEY_SHIFT,false)
	await wait(235)
	check(c.speed<-.72 and d.gear==-1 and not m.stalled,"throttle in reverse")
	key(KEY_Z,false)
	key(KEY_W,false)
	await tap(KEY_K)
	game.menu._trigger(101)
	game.menu.queue_redraw()
	await process_frame
	var last:PackedFloat32Array=game.recorder.ago(0)
	check(game.menu.plots.view==3 and last.size()==Log.COLUMNS.size() and last[Log.MANUAL]==1.,"clutch charts and telemetry")
	check(last[Log.WORK]>0. and last[Log.PLATE_TEMP]>24. and absf(last[Log.FLYWHEEL]-last[Log.INPUT_SHAFT])<120.,"record lockup and heat")
	await snap(3)
	await tap(KEY_ESCAPE)
	await tap(KEY_R)
	await wait(110)
	check(m.enabled and not m.stalled and d.gear==0 and d.mode==Drive.LOW and m.energy_j==0.,"reset direct mode in neutral")
	await tap(KEY_T)
	check(d.gear==1 and d.auto_shift and not m.enabled,"restore defaults")
	game.driver.device=SLOT
	pad(JOY_BUTTON_LEFT_SHOULDER)
	await press(JOY_BUTTON_LEFT_STICK)
	await wait(19)
	check(m.enabled and m.pedal>.99 and d.gear==0,"pad manual")
	await press(JOY_BUTTON_DPAD_UP)
	check(d.gear==1,"pad first gear")
	pad(JOY_BUTTON_LEFT_SHOULDER,false)
	pad(JOY_BUTTON_A)
	await wait(130)
	check(m.stalled,"pad stall")
	pad(JOY_BUTTON_LEFT_SHOULDER)
	await wait(16)
	await press(JOY_BUTTON_LEFT_STICK)
	await wait(133)
	check(not m.stalled and d.rpm>700. and m.enabled,"pad restart")
	await press(JOY_BUTTON_LEFT_STICK)
	pad(JOY_BUTTON_LEFT_SHOULDER,false)
	pad(JOY_BUTTON_A,false)
	check(not m.enabled and d.auto_shift,"pad returns to auto")
	await tap(KEY_R)
	await wait(120)
	await tap(KEY_X)
	await tap(KEY_X)
	check(d.mode==Drive.FOUR,"return to high range")
	await tap(KEY_T)
	key(KEY_SHIFT)
	await wait(15)
	await tap(KEY_BRACKETRIGHT)
	key(KEY_Z)
	key(KEY_W)
	key(KEY_SHIFT,false)
	await wait(315)
	print("high range start %.2f km/h, %.0f rpm"%[c.speed*3.6,d.rpm])
	check(not m.stalled and d.gear==1 and c.speed>1.45 and d.clutch>.97,"simultaneous gentle pedal release in high range")
	key(KEY_W,false)
	key(KEY_Z,false)
	game.queue_free()
	for j in 8:await process_frame
	print("shift %d cases, %d failed"%[count,failed])
	quit(1 if failed else 0)

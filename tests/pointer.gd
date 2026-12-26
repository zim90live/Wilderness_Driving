extends "res://tests/charts.gd"
const Stick=preload("res://vehicle/pointer.gd")
var tests:=0
var pos:=Vector2(540.,420.)

func check(ok:bool,msg:String)->void:
	tests+=1
	super.check(ok,msg)

func snap(id:int)->void:
	if not render:return
	for i in 4:await process_frame
	RenderingServer.force_draw(false,1./30.)
	root.get_texture().get_image().save_png("/tmp/wd-pointer%d.png"%id)

func button(down:bool,idx:=MOUSE_BUTTON_LEFT)->void:
	var ev:=InputEventMouseButton.new()
	ev.pressed=down
	ev.button_index=idx
	ev.position=pos
	ev.global_position=pos
	ev.button_mask=(MOUSE_BUTTON_MASK_LEFT if idx==MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT) if down else 0
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func motion(move:Vector2,left:=true)->void:
	var ev:=InputEventMouseMotion.new()
	# Inject in window coordinates. In headless mode the default surface
	# is only 64 px, and Input applies the inverse stretch before dispatch.
	move=root.get_screen_transform().basis_xform(move)
	pos+=move
	ev.position=pos
	ev.global_position=pos
	ev.relative=move
	ev.screen_relative=move
	ev.button_mask=MOUSE_BUTTON_MASK_LEFT if left else MOUSE_BUTTON_MASK_RIGHT
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func _curve()->void:
	var stick:=Stick.new()
	stick.mode=Stick.BOTH
	stick.begin()
	stick.travel(Stick.NEUTRAL)
	check(stick.axes==Vector2.ZERO,"neutral region")
	stick.begin()
	var previous:=Vector2(-1.,-1.)
	var ok:=true
	for i in 2001:
		stick.begin()
		var t:=-1.+.001*i
		stick.travel(Stick.SWEEP*Vector2(t,-t))
		var a:=stick.axes
		if a.x<previous.x or a.y<previous.y or a.abs().x>1. or a.abs().y>1.:ok=false
		previous=a
	check(ok and previous==Vector2.ONE,"2001 monotone steering and pedal samples")
	stick.travel(Vector2(6400.,-2100.))
	stick.travel(Vector2(-3.,3.))
	check(stick.axes.x<1. and stick.axes.y<1. and stick.axes.x>.95,"immediate unwind after saturation")
	var mixed:=stick.resolve(0.,0.,.52)
	check(mixed.y==0. and mixed.z>.51 and mixed.x>.95,"brake suppresses gas")
	check(stick.resolve(0.,0.,0.).y==0.,"stale pedal cleared")
	stick.resolve(-1.,0.,0.)
	check(stick.resolve(0.,0.,0.)==Vector3.ZERO,"stale turn cleared")
	stick.mode=Stick.OFF
	stick.begin()
	stick.travel(Vector2.ONE)
	check(not stick.active and stick.axes==Vector2.ZERO,"off")

func _run()->void:
	_curve()
	render=DisplayServer.get_name()!="headless"
	if render:root.unfocusable=true
	game=MAIN.instantiate()
	game.testing=true
	root.add_child(game)
	game.jump(5)
	var p:Stick=game.driver.pointer
	var c=game.car
	await wait(105)
	print("window ",root.size," scale ",root.get_screen_transform())
	button(true)
	motion(Vector2(125.,-122.))
	await wait(23)
	print("steering ",p.offset," => ",p.axes," rack ",c.rack)
	check(p.active and p.axes.x>.28 and c.rack<-.1 and p.axes.y==0. and c.throttle==0.,"default only steers")
	await snap(0)
	key(KEY_A)
	await wait(10)
	check(c.key_steering and c.steering==-1.,"key takeover")
	key(KEY_A,false)
	await wait(9)
	check(c.steering==0. and p.axes.x==0.,"clear when A released")
	button(false)
	await tap(KEY_U)
	check(p.mode==Stick.BOTH and not p.active,"opt into pedal travel")
	button(true)
	motion(Vector2(3.,-112.))
	await wait(253)
	print("moving ",p.offset," axes ",p.axes," v ",c.speed)
	check(p.axes.x==0. and c.throttle>.35 and c.throttle<.96 and c.speed>2.2,"partial pedal launch")
	motion(Vector2(-47.,0.))
	await wait(37)
	check(c.rack>.006 and not c.key_steering,"partial left steering")
	await snap(1)
	motion(Vector2(47.,248.))
	await wait(88)
	check(p.axes.y<-.67 and c.brake>.67 and c.throttle==0.,"cross centre into braking")
	await wait(271)
	check(absf(c.speed)<.08 and c.drive.gear==1,"held brake never reverses")
	button(false)
	await wait(34)
	check(not p.active and c.steering==0.,"release returns to centre")
	button(true)
	motion(Vector2(0.,108.))
	await wait(224)
	check(c.drive.gear==-1 and c.speed<-.5,"new backward drag after stop")
	button(false)
	game.jump(5)
	await wait(100)
	button(true)
	motion(Vector2(0.,-127.))
	await wait(28)
	key(KEY_S)
	await wait(16)
	key(KEY_S,false)
	await wait(9)
	check(p.axes.y==0. and c.throttle==0.,"S cancels pending acceleration")
	motion(Vector2(85.,-109.))
	await wait(22)
	button(true,MOUSE_BUTTON_RIGHT)
	motion(Vector2(116.,10.),false)
	await wait(17)
	check(not p.active and absf(game.camera.orbit)>.2 and c.throttle==0.,"right button camera takes priority")
	button(false,MOUSE_BUTTON_RIGHT)
	button(false)
	for shortcut in [KEY_ESCAPE,KEY_P,KEY_K]:
		button(true)
		motion(Vector2(68.,-52.))
		await wait(5)
		check(p.active,"drag active")
		await tap(shortcut)
		check(paused and not p.active,"menus release pointer")
		button(false)
		await tap(shortcut)
		await wait(6)
		check(not paused and not p.active and c.throttle==0. and c.steering==0.,"menus never restore input")
	button(true)
	motion(Vector2(-123.,-82.))
	game.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(not p.active,"focus loss")
	button(false)
	await tap(KEY_U)
	button(true)
	motion(Vector2(60.,-110.))
	check(p.mode==Stick.OFF and not p.active,"U disables")
	button(false)
	await tap(KEY_ESCAPE)
	await tap(KEY_E)
	for i in game.menu.SETTINGS.size()-12:await tap(KEY_UP)
	await tap(KEY_RIGHT)
	check(game.menu.selection==12 and p.mode==Stick.STEER,"menu mode")
	await snap(2)
	await tap(KEY_DOWN)
	await tap(KEY_RIGHT)
	check(c.column.mode==c.Rack.FEEDBACK,"road mode")
	await snap(4)
	await tap(KEY_RIGHT)
	check(c.column.mode==c.Rack.DIRECT,"direct mode")
	await tap(KEY_LEFT)
	await tap(KEY_E)
	await snap(3)
	await tap(KEY_ESCAPE)
	game.jump(5)
	await wait(117)
	key(KEY_W)
	for i in 740:
		await physics_frame
		if c.speed>14.:break
	key(KEY_W,false)
	button(true)
	motion(Vector2(-120.,0.))
	await wait(52)
	motion(Vector2(255.,0.))
	await wait(79)
	button(false)
	await wait(152)
	await tap(KEY_K)
	for i in game.menu.plots.MODES.size()-5:await tap(KEY_DOWN)
	var book:Log=game.recorder
	var index:=0
	var moment:=0.
	var last:=book.ago(0)
	for i in book.count:
		var row:=book.ago(i)
		if absf(row[Log.HAND_TORQUE])>moment:
			moment=absf(row[Log.HAND_TORQUE])
			index=i
	var sample:=book.ago(index)
	print("rack return %.3f peak hand %.3f angle %.2f actual %.2f °"%( [last[Log.RACK],moment,sample[Log.WHEEL_COMMAND],sample[Log.WHEEL_ROTATION]] ))
	check(last.size()==Log.COLUMNS.size() and last[Log.STEER_MODE]==1. and game.menu.plots.view==5,"steering log and graph")
	check(moment>1.1 and absf(last[Log.RACK])<.5,"avoidance and recovery")
	check(absf(sample[Log.RACK]*c.Rack.RATIO-sample[Log.WHEEL_ROTATION])<.01,"steering ratio and signs")
	game.menu.plots.cursor=index
	game.menu.queue_redraw()
	await snap(5)
	await tap(KEY_P)
	check(absf(-rad_to_deg(game.replay.ghost.steering.rotation.z)-sample[Log.WHEEL_ROTATION])<.02,"wheel matches replay")
	await tap(KEY_K)
	await tap(KEY_K)
	game.queue_free()
	await wait(20)
	print("pointer %d cases, %d failed"%[tests,failed])
	quit(1 if failed else 0)

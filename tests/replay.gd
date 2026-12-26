extends SceneTree
const MAIN=preload("res://main.tscn")
const Log=preload("res://vehicle/recorder.gd")
var game
var failed:=0
var render:=false
func _initialize() -> void:
	call_deferred("_run")

func key(code: Key,down:=true) -> void:
	var ev:=InputEventKey.new()
	ev.physical_keycode=code
	ev.keycode=code
	ev.pressed=down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func tap(code: Key) -> void:
	key(code)
	key(code,false)
	await process_frame

func wait(n: int) -> void:
	for i in n: await physics_frame

func check(ok: bool,msg: String) -> void:
	if not ok:
		printerr("FAIL ",msg)
		failed+=1

func snap(id: int) -> void:
	if not render: return
	for i in 6: await process_frame
	RenderingServer.force_draw(false,1./30.)
	root.get_texture().get_image().save_png("/tmp/wd-replay%d.png"%id)

const History=preload("res://vehicle/history.gd")
const Player=preload("res://ui/replay.gd")
const Truck=preload("res://physics/truck.gd")

func _run()->void:
	render=DisplayServer.get_name()!="headless"
	game=MAIN.instantiate()
	game.testing=true
	root.add_child(game)
	game.jump(9)
	var c:Truck=game.car
	var p:Player=game.replay
	var h:History=game.history
	await wait(110)
	await tap(KEY_X)
	await tap(KEY_E)
	await tap(KEY_F)
	key(KEY_SHIFT)
	key(KEY_W)
	await wait(3573)
	key(KEY_W,false)
	key(KEY_SHIFT,false)
	await tap(KEY_P)
	check(paused and p.visible and not c.visible and not game.menu.visible,"pause while viewing")
	if not p.visible:
		quit(1)
		return
	var start:=p.ago
	var live:=c.global_transform
	var v:=c.linear_velocity
	var spin:=c.wheels[2].spin
	var timer:float=game.stage.elapsed
	var logclock:int=game.recorder._tick
	check(root.get_camera_3d()==p.lens,"replay camera")
	check(h.count==History.CAPACITY and h._head>0,"wrap 30 second buffer")
	check(p.playing and p.rate==2 and p.ago>1000.,"play last nine seconds")
	for i in 6: await process_frame
	check(p.ago<start,"advances when playing")
	await tap(KEY_SPACE)
	check(not p.playing,"pause replay")
	await tap(KEY_DOWN)
	check(p.rate==1,"quarter speed")
	await tap(KEY_I)
	check(is_equal_approx(p.ago,p._peak),"peak shortcut")
	var sample:=h.frame(p._peak)
	var most:=0.
	var focus:=0
	for i in 4:
		var slot:=History.WHEELS+History.STRIDE*i
		var wheel:=p.ghost.car.wheels[i]
		check(absf(wheel.load_n-sample[slot+History.LOAD])<.01,"wheel force")
		check(absf(wheel.travel-sample[slot+History.TRAVEL])<.00001,"wheel travel")
		check(absf(angle_difference(wheel.angle,sample[slot+History.ANGLE]))<.00001,"wheel rotation")
		var marker:=wheel.orientation().transposed()*p.ghost.hubs[i].basis*Vector3.DOWN
		check(absf(marker.z-sin(wheel.angle))<.0001,"replayed tread phase")
		check(absf(p.ghost.hubs[i].position.y-wheel.mount.y-wheel.travel)<.0001,"displayed suspension")
		if wheel.load_n>most:
			most=wheel.load_n
			focus=i
	var pos:=Vector3(sample[0],sample[1],sample[2])
	check(p.ghost.global_position.distance_to(pos)<.0001 and most>7500.,"chassis at impact")
	print("peak ",p._peak," ticks ago, wheel ",focus," load ",most," N, pose ",pos)
	await snap(0)
	await tap(KEY_C)
	check(p.view==1,"cycle exterior and wheel views")
	p._set_view(focus+1)
	await snap(1)
	await tap(KEY_H)
	check(p.clean,"hide control overlay")
	await snap(2)
	await tap(KEY_H)
	await tap(KEY_LEFT)
	check(is_equal_approx(p.ago,minf(p._peak+1.,h.count-1.)),"frame step")
	p.seek(444.5)
	var a:=h.frame(444)
	var b:=h.frame(445)
	check(absf(p.ghost.global_position.x-(a[0]+b[0])*.5)<.0001,"subframe position")
	await tap(KEY_HOME)
	check(p.ago==History.CAPACITY-1,"seek start")
	await tap(KEY_END)
	check(p.ago==0.,"seek end")
	p.seek(227.)
	await tap(KEY_K)
	check(paused and game.menu.visible and game.menu.tab==3 and not p.visible,"jump to charts")
	check(game.menu.plots.cursor==h.chart_index(227.),"align samples to physics tick")
	game.menu.plots.cursor=241
	await tap(KEY_P)
	check(p.visible and not p.playing and p.ago==h.chart_tick(241),"return to selected sample")
	var row:PackedFloat32Array=game.recorder.ago(241)
	check(absf(p.ghost.car.speed*3.6-row[Log.V])<.0001,"chart speed")
	for i in 4:
		check(absf(p.ghost.car.wheels[i].load_n*.001-row[Log.LOAD+i])<.0005,"chart wheel")
	await tap(KEY_R)
	await tap(KEY_X)
	await tap(KEY_ESCAPE)
	check(paused and game.menu.visible and game.menu.tab==3,"back to chart on Esc")
	check(c.global_transform==live and c.linear_velocity==v and c.wheels[2].spin==spin,"live vehicle unchanged")
	check(c.drive.mode==2 and game.recorder._tick==logclock and timer==game.stage.elapsed,"no input leak or clock advance")
	check(c.visible and root.get_camera_3d()==game.camera,"live camera restored")
	await tap(KEY_K)
	check(not paused and game.hud.visible,"resume live drive")
	await wait(40)
	check(game.recorder._tick>logclock,"sampling resumed")
	await tap(KEY_P)
	await tap(KEY_P)
	check(not paused and c.visible and not p.visible,"direct hotkey resume")
	game.jump(1)
	check(h.count==0 and h.offset==0,"reset history")
	await wait(180)
	await tap(KEY_P)
	p.seek(67)
	await snap(3)
	await tap(KEY_ESCAPE)
	game.queue_free()
	await wait(20)
	print("replay failures ",failed)
	quit(1 if failed else 0)

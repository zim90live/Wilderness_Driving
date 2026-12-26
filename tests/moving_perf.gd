extends SceneTree
## Wall-clock timings during actual GPU driving. Do not enable --fixed-fps.
const Main=preload("res://main.tscn")
var game
func _initialize() -> void:
	call_deferred("_run")
func control(down: bool) -> void:
	var ev:=InputEventKey.new()
	ev.keycode=KEY_W
	ev.physical_keycode=KEY_W
	ev.pressed=down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()
func _run() -> void:
	game=Main.instantiate()
	game.testing=true
	root.add_child(game)
	var args:=OS.get_cmdline_user_args()
	if not args.is_empty():
		game.options[9]=clampi(int(args[0]),0,2)
		game._apply_settings()
	if args.size()>1:
		game.options[11]=clampi(int(args[1]),0,2)
		game._apply_settings()
	print("motion test ",root.size," quality ",game.options[9]," wet ",game.car.wetness)
	var scenarios:=[[5,0,0.],[11,0,9.],[12,0,22.],[5,1,0.],[11,1,9.],[9,0,10.],[9,3,10.]]
	if args.size()>2 and args[2]=="cabin":
		scenarios.clear()
		for state in [false,true,true,false,false,true]:
			scenarios.append([12,0,22.,state])
	for scenario in scenarios:
		var loc:int=scenario[0]
		game.jump(loc)
		if scenario.size()>3:
			game.model.cabin_lod.configure(scenario[3])
			print("light cabin ",scenario[3])
		game.camera.mode=scenario[1]
		game.camera.reset()
		var lane:Vector3=game.stage.LANES[loc-5]
		if scenario[2]>0.:
			game.car.recover(game.map.spawn(Vector2(lane.x+scenario[2],lane.y),Vector2.RIGHT))
		for i in 60: await RenderingServer.frame_post_draw
		control(true)
		var start:Vector3=game.car.position
		var times:=PackedFloat64Array()
		var t0:=Time.get_ticks_usec()
		var prev:=t0
		var land:={}
		while Time.get_ticks_usec()-t0<4100000:
			await RenderingServer.frame_post_draw
			var now:=Time.get_ticks_usec()
			times.append((now-prev)*.001)
			prev=now
			if times[-1]>35.:
				print("slow frame %.2f ms at %.2f m, %.1f km/h material %d dust %s spray %s rut %.2f mm"%[times[-1],game.car.position.distance_to(start),game.car.speed*3.6,game.car.wheels[0].surface,game.effects._plumes[0].emitting,game.effects._sprays[0].emitting,game.car.soil.deepest*1000.])
			land[game.car.wheels[0].surface]=true
		control(false)
		times.sort()
		var n:=times.size()
		print("lane %d cam %d distance %.1f m fps %.1f p50 %.2f ms p95 %.2f ms p99 %.2f ms peak %.2f ms surface %s"%[loc,scenario[1],game.car.position.distance_to(start),n*1.e6/(prev-t0),times[n/2],times[int(n*.95)],times[int(n*.99)],times[-1],land.keys()])
	game.queue_free()
	for i in 25: await process_frame
	quit()

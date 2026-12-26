extends SceneTree
## Fixed camera stations; use --disable-vsync for a GPU-limited comparison.
const MAIN=preload("res://main.tscn")
func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game:=MAIN.instantiate()
	game.testing=true
	root.add_child(game)
	var args:=OS.get_cmdline_user_args()
	if not args.is_empty():
		game.options[9]=args[0].to_int()
		game._apply_settings()
	print("quality ",game.options[9]," resolution ",root.size)
	for k in [0,4,19,29,51]:
		game.car.recover(game.map.gate_pose(k))
		game.camera.reset()
		game.camera.orbit=.24
		game.camera._return=5.0
		for i in 28:
			await RenderingServer.frame_post_draw
		var times:=PackedFloat64Array()
		var last:=Time.get_ticks_usec()
		var t:=last
		for i in 99:
			await RenderingServer.frame_post_draw
			var now:=Time.get_ticks_usec()
			times.append((now-last)*.001)
			last=now
		times.sort()
		print("station %d mean %.1f fps p50 %.1f ms p95 %.1f ms draws %d triangles %d" % [k,99e6/(last-t),times[49],times[94],RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	game.queue_free()
	for i in 10: await process_frame
	quit()

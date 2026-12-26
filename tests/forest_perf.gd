extends SceneTree
## Identical fixed stations, excluding startup compilation and shader warmup.
## A forced off-screen draw is used only if a window receives no redraws.
const MAIN=preload("res://main.tscn")
var fallback:=false
func _initialize()->void:call_deferred("_run")

func _frame()->void:
	var before:=Engine.get_frames_drawn()
	await process_frame
	if Engine.get_frames_drawn()==before:
		RenderingServer.force_draw(false,1./60.)
		fallback=true

func _run()->void:
	Engine.max_fps=0
	var g=MAIN.instantiate()
	g.testing=true
	root.add_child(g)
	var args:=OS.get_cmdline_user_args()
	var quality:=int(args[0]) if args.size()>0 else 1
	g.options[9]=quality
	g._apply_settings()
	for k in [0,5,9,18,33,48]:
		g.car.recover(g.map.gate_pose(k))
		g.camera.reset()
		g.camera.orbit=.0
		g.camera._return=300.0
		for j in 35:await _frame()
		var times:=PackedFloat64Array()
		fallback=false
		var last:=Time.get_ticks_usec()
		var t:=last
		for j in 128:
			await _frame()
			var now:=Time.get_ticks_usec()
			times.append(.001*(now-last))
			last=now
		times.sort()
		print("trees %d q%d fps %.1f p50 %.2f p95 %.2f draws %d tris %d forced %s"%[k,quality,128e6/(last-t),times[64],times[121],RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),fallback])
	g.queue_free()
	for j in 5:await process_frame
	quit()

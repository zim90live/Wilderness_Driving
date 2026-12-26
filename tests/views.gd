extends SceneTree
## GPU inspection. Pass "knot:camera:lighting:orbit:distance" after --.
const MAIN = preload("res://main.tscn")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game := MAIN.instantiate()
	game.testing = true
	root.add_child(game)
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		args = ["0","8:0:0:0.44","24","29:1","47:0:1"]
	var i := 0
	for arg in args:
		var a := arg.split(":")
		game.hud.telemetry=false
		game.hud.clean_view=false
		if a[0].begins_with("lab"):
			game.jump(a[0].trim_prefix("lab").to_int())
		else:
			var knot:=a[0].to_int()
			game.jump(0)
			game.car.recover(game.map.gate_pose(knot))
			game.stage.nearest=game.stage.Route.KNOTS[knot]
			while game.stage.next<game.stage.GATES.size()-1 and game.stage.GATES[game.stage.next]<=knot:
				game.stage.next+=1
			game.stage.update(0.)
		game.camera.reset()
		game.camera.mode = a[1].to_int() if a.size()>1 else 0
		var light := a[2].to_int() if a.size()>2 else 0
		game.options[11]=a[6].to_int() if a.size()>6 else 0
		game.options[9]=a[8].to_int() if a.size()>8 else 1
		game.model.cabin_lod.configure(a.size()<10 or a[9]!="full")
		game.options[8]=light
		game._apply_settings()
		if game.map.clock_time != light:
			game.map.set_light(light)
		game.model.lights = light>0
		game.model.high_beam=a.size()>7 and a[7]=="beam"
		game.camera.orbit = a[3].to_float() if a.size()>3 else 0.0
		game.camera.distance = a[4].to_float() if a.size()>4 else 6.68
		game.camera._return = 60
		if a.size()>5:
			match a[5]:
				"data": game.hud.telemetry=true
				"bare": game.hud.clean_view=true
				"map","setup","help","controls":
					game.menu.open()
					game.menu._switch(["map","setup","help","review","controls"].find(a[5]))
		for frame in 24:
			await process_frame
			if frame>=20:RenderingServer.force_draw(false,1./30.)
		var img := root.get_texture().get_image()
		img.save_png("/tmp/wd-view%d.png"%i)
		if a.size()>9 and a[9]=="panes":
			for j in 2:
				var pane:Image=game.windows._targets[j].get_texture().get_image()
				pane.save_png("/tmp/wd-pane%d-%d.png"%[i,j])
			print("panes ",game.model.glass.get_shader_parameter("panes"))
		print(arg," tris ",RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)," draws ",RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)," fps ",Engine.get_frames_per_second())
		i+=1
		if game.menu.visible: game.menu.close()
	game.queue_free()
	await process_frame
	await process_frame
	quit()

extends SceneTree
## Render the startup photograph from the real vehicle scene.
const MAIN=preload("res://main.tscn")
func _initialize()->void:
	call_deferred("_shoot")

func _shoot()->void:
	var g=MAIN.instantiate()
	g.testing=true
	root.add_child(g)
	g.camera.set_process(false)
	g.hud.clean_view=true
	g.options[9]=2
	var args:=OS.get_cmdline_user_args()
	if args.is_empty():args=["7:-2.30:7.65:.085:0:39:1.57","7:-2.28:7.65:.125:1:39:1.56","7:-2.39:7.65:.116:2:39:1.55"]
	for i in args.size():
		var a=args[i].split(":")
		var knot:=int(a[0])
		g.jump(0)
		g.car.recover(g.map.gate_pose(knot))
		g.options[8]=int(a[4])
		g._apply_settings()
		g.model.lights=true
		var az:=float(a[1])
		var d:=float(a[2])
		var height:=float(a[3])
		var f:=float(a[5]) if a.size()>5 else 39.
		var pan:=float(a[6]) if a.size()>6 else 1.49
		g.camera.fov=f
		for tick in 31:
			await process_frame
			var b:Transform3D=g.car.global_transform
			var heading:=atan2(b.basis.z.x,b.basis.z.z)+az
			var target:=b.origin+Vector3.UP*.39
			var eye:=target+Vector3(sin(heading),height,cos(heading))*d
			g.camera.look_at_from_position(eye,target,Vector3.UP)
			g.camera.global_position-=g.camera.basis.x*pan
			if tick>=26:RenderingServer.force_draw(false,1./30.)
		var img:=root.get_texture().get_image()
		img.save_png("/tmp/wd-cover%d.png"%i)
		print("shot ",i," ",args[i])
	g.queue_free()
	await process_frame
	quit()

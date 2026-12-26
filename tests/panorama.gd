extends SceneTree
## Free-camera scenery inspection, including the join to the distant mesh.
const Valley=preload("res://world/terrain.gd")
const Forest=preload("res://world/forest.gd")
func _initialize()->void:call_deferred("_run")
func _run()->void:
	var site:=Valley.new()
	root.add_child(site)
	var wood:=Forest.new()
	site.add_child(wood)
	var camera:=Camera3D.new()
	camera.set_cull_mask_value(6,false)
	camera.far=2800.
	camera.near=.34
	root.add_child(camera)
	camera.current=true
	var goals:=[
		[Vector3(-213,8,86),Vector3(40,28,43),41.,0],
		[Vector3(-154,22,214),Vector3(-332,44,980),30.,1],
		[Vector3(-38,85,-241),Vector3(305,106,-461),39.,0],
		[Vector3(235,80,-201),Vector3(-31,54,79),37.,0],
		[Vector3(36,151,-119),Vector3(100,8,-386),69.,0],
		[Vector3(-175,2.,69),Vector3(-226,2.,65),42.,0],
	]
	var args:=OS.get_cmdline_user_args()
	for i in goals.size():
		if args.size()>0 and not args.has(str(i)):continue
		var target:Array=goals[i]
		camera.fov=target[2]
		camera.look_at_from_position(target[0],target[1],Vector3.UP)
		site.set_light(target[3])
		for j in 8:
			await process_frame
			if j>4:RenderingServer.force_draw(false,1./30.)
		root.get_texture().get_image().save_png("/tmp/wd-landscape%d.png"%i)
		print("landscape ",i)
	site.queue_free()
	camera.queue_free()
	for j in 5:await process_frame
	quit()

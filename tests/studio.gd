extends SceneTree
const Truck = preload("res://physics/truck.gd")
const Sable = preload("res://vehicle/sable.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = ProceduralSkyMaterial.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("cecfd6")
	env.ambient_light_energy = 0.6
	world.environment = env
	root.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-37,42,0)
	sun.light_energy = 1.65
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 16
	root.add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(100,100)
	floor_mesh.mesh = plane
	floor_mesh.position.y = -Truck.CG_HEIGHT
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("696762")
	floor_mesh.material_override = mat
	root.add_child(floor_mesh)
	var car := Truck.new()
	car.freeze = true
	root.add_child(car)
	var model := Sable.new()
	car.add_child(model)
	print("materials: ",model.stop_mat, " ",model.lamp_mat)
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.near = 0.035
	var i := 0
	for eye in [Vector3(4.7,1.6,6.6),Vector3(-4,1.45,-6.6),Vector3(-.443,.788,.321),Vector3(.22,1.72,6.9)]:
		camera.position = eye
		camera.set_cull_mask_value(7,i!=2)
		if i != 2:
			camera.look_at(Vector3(0,.25,.17))
			camera.fov = 24.0
		else:
			camera.look_at(eye + Vector3(0,-0.217,-1))
			camera.fov = 69.0
		for frame in 4:
			await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("/tmp/wd-studio%d.png" % i)
		i += 1
	quit()

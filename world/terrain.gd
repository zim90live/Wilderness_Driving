extends Node3D
const Soil = preload("res://physics/soil.gd")
const Ground = preload("res://physics/ground.gd")
const Route = preload("res://world/route.gd")
const Reflection=preload("res://world/lake_view.gd")
const HEIGHT: Image = preload("res://assets/valley/height.res")
const SURFACE = preload("res://assets/valley/surface.png")
const DETAIL = preload("res://assets/valley/detail.png")
const WEAR = preload("res://assets/valley/wear.png")
const EARTH = preload("res://assets/valley/earth.png")
const GRIT = preload("res://assets/valley/grit.png")
const WEATHER = preload("res://assets/valley/weather.png")
var soil: Image
var ruts := Soil.new()
var _deformation: ImageTexture
var _delay := 0.0
var type: Image
var land: Image
var render := true
var sky_env: Environment
var sun: DirectionalLight3D
var clock_time := 0
var wetness := 0.0
var surface_material: ShaderMaterial
var canopy_tex: ImageTexture
var cast_stone:=ShaderMaterial.new()
var liquid: ShaderMaterial
var reflection:Reflection
var _tiles: Array[MeshInstance3D] = []
var _planes: Array[PlaneMesh] = []
var _last := Vector2.INF

func _ready() -> void:
	soil = SURFACE.get_image()
	type = DETAIL.get_image()
	land = WEAR.get_image()
	var body := StaticBody3D.new()
	var shape := HeightMapShape3D.new()
	shape.map_width = 1281
	shape.map_depth = 1281
	var values := HEIGHT.get_data().to_float32_array()
	for i in values.size():
		values[i] *= 2.0
	shape.map_data = values
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	body.scale = Vector3.ONE * 0.5
	add_child(body)
	if render:
		_scene()
		_landscape()

func height(x: float, z: float) -> float:
	var u := clampf(x * 2.0 + 640.0, 0.0, 1279.999)
	var v := clampf(z * 2.0 + 640.0, 0.0, 1279.999)
	var i := int(u)
	var j := int(v)
	return lerpf(lerpf(HEIGHT.get_pixel(i,j).r,HEIGHT.get_pixel(i+1,j).r,u-i),
		lerpf(HEIGHT.get_pixel(i,j+1).r,HEIGHT.get_pixel(i+1,j+1).r,u-i),v-j)

func up(x: float,z: float) -> Vector3:
	return Vector3(height(x-0.5,z) - height(x+0.5,z),1.0,height(x,z-0.5) - height(x,z+0.5)).normalized()

func sample(p: Vector3) -> int:
	if p.y < 0.015:
		return Ground.WATER
	var x := clampi(roundi(p.x * 2.0) + 640,0,1280)
	var z := clampi(roundi(p.z * 2.0) + 640,0,1280)
	if land.get_pixel(x,z).r > 0.52:
		return Ground.ROAD
	var blend := soil.get_pixel(x,z)
	if blend.g > 0.45:
		return Ground.MUD
	var mat := type.get_pixel(x,z)
	if mat.g > 0.54:
		return Ground.ROCK
	if mat.b > 0.56:
		return Ground.SAND
	if blend.r > 0.39:
		return Ground.GRAVEL
	return Ground.GRASS if blend.b > 0.26 else Ground.ROCK

func spawn(p: Vector2, heading: Vector2) -> Transform3D:
	var normal := up(p.x,p.y)
	var ahead := Vector3(heading.x,0,heading.y).slide(normal).normalized()
	var pos := Vector3(p.x,height(p.x,p.y) + 0.825,p.y)
	return Transform3D(Basis.looking_at(ahead,normal),pos)

func gate_pose(k: int) -> Transform3D:
	var index: int = Route.KNOTS[k]
	if k == 0:
		return spawn(Route.POINTS[0], Vector2.UP)
	return spawn(Route.POINTS[index], Route.POINTS[(index+2)%Route.POINTS.size()] - Route.POINTS[index-2])

func _scene() -> void:
	sun = DirectionalLight3D.new()
	sun.name = "Afternoon"
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 98
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_split_1 = 0.065
	sun.directional_shadow_split_2 = 0.19
	sun.directional_shadow_split_3 = 0.48
	sun.shadow_normal_bias = 1.1
	sun.shadow_bias = 0.036
	add_child(sun)
	var world := WorldEnvironment.new()
	sky_env = Environment.new()
	sky_env.background_mode = Environment.BG_SKY
	sky_env.sky = Sky.new()
	var sky := ShaderMaterial.new()
	sky.shader = preload("res://world/sky.gdshader")
	sky.set_shader_parameter("weather",WEATHER)
	sky_env.sky.sky_material = sky
	sky_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	sky_env.ambient_light_sky_contribution = 0.32
	sky_env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	sky_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	sky_env.fog_enabled = true
	sky_env.fog_sky_affect = 0.0
	sky_env.fog_sun_scatter = 0.15
	world.environment = sky_env
	add_child(world)
	set_light(0)

func set_light(index: int) -> void:
	clock_time = index
	if not render:
		return
	sun.rotation_degrees = [Vector3(-26,-68,0),Vector3(-10,-118,0),Vector3(-38,-35,0)][index]
	sun.light_color = [Color("ffe6c4"),Color("ffb172"),Color("aac9fc")][index]
	sun.light_energy = [0.95,0.97,0.215][index]
	sky_env.ambient_light_color = [Color("cdddf7"),Color("c3b9cc"),Color("7488b2")][index]
	sky_env.ambient_light_energy = [0.397,0.42,0.23][index]
	sky_env.fog_density = [0.00165,0.0024,0.0022][index]
	sky_env.fog_light_color = [Color("aec6db"),Color("e5baa7"),Color("273958")][index]
	sky_env.fog_light_energy = [0.70,0.71,0.56][index]
	sky_env.sky.sky_material.set_shader_parameter("day",index)
	if wetness>0.:
		sun.light_energy*=lerpf(1.,.27,wetness)
		sun.light_color=sun.light_color.lerp(Color("d6e8f5"),wetness*.71)
		sky_env.ambient_light_energy*=1.+wetness*.17
		sky_env.ambient_light_color=sky_env.ambient_light_color.lerp(Color("aebfca") if index!=2 else Color("6981a4"),wetness*.75)
		sky_env.fog_density+=wetness*.0042
		sky_env.fog_light_color=sky_env.fog_light_color.lerp(Color("8095a2") if index!=2 else Color("23364c"),wetness*.8)
		sky_env.fog_light_energy*=1.-.19*wetness
	sky_env.sky.sky_material.set_shader_parameter("rain",wetness)

func set_weather(rain: float) -> void:
	wetness=rain
	cast_stone.set_shader_parameter("rain",rain)
	if render:
		set_light(clock_time)
		surface_material.set_shader_parameter("rain",wetness)
		liquid.set_shader_parameter("rain",wetness)

func _plane(size_m: float, divisions: int) -> PlaneMesh:
	var mesh := PlaneMesh.new()
	mesh.size = Vector2.ONE * size_m
	mesh.subdivide_depth = divisions - 1
	mesh.subdivide_width = divisions - 1
	return mesh

func _landscape() -> void:
	var shade:Image=load("res://assets/valley/occlusion.res")
	canopy_tex=ImageTexture.create_from_image(shade)
	surface_material = ShaderMaterial.new()
	surface_material.shader = preload("res://world/ground.gdshader")
	var elevation := ImageTexture.create_from_image(HEIGHT)
	_deformation = ImageTexture.create_from_image(ruts.depth)
	surface_material.set_shader_parameter("rut_depth",_deformation)
	surface_material.set_shader_parameter("canopy",canopy_tex)
	for pair in [["heights",elevation],["soil",SURFACE],["detail",DETAIL],["wear",WEAR],["earth",EARTH],["grit",GRIT]]:
		surface_material.set_shader_parameter(pair[0],pair[1])
	for n in [128,64,32,16]:
		var mesh := _plane(64,n)
		mesh.material = surface_material
		_planes.append(mesh)
	for i in 10:
		for j in 10:
			var tile := MeshInstance3D.new()
			tile.mesh = _planes[3]
			tile.position = Vector3(-288+i*64,0,-288+j*64)
			tile.custom_aabb = AABB(Vector3(-32,-5,-32), Vector3(64,118,64))
			add_child(tile)
			_tiles.append(tile)
	var mountains := MeshInstance3D.new()
	mountains.mesh = _plane(3600,360)
	mountains.layers=33
	var cliffs := ShaderMaterial.new()
	cliffs.shader = preload("res://world/ridge.gdshader")
	cliffs.set_shader_parameter("relief",ImageTexture.create_from_image(load("res://assets/valley/divide_elevation.res")))
	cliffs.set_shader_parameter("slope",ImageTexture.create_from_image(load("res://assets/valley/divide_slope.res")))
	cliffs.set_shader_parameter("noise_tex",EARTH)
	cliffs.set_shader_parameter("stones",GRIT)
	mountains.material_override = cliffs
	mountains.custom_aabb = AABB(Vector3(-1800,-150,-1800),Vector3(3600,1180,3600))
	mountains.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mountains)
	# Window reflections use a lower density copy on layer six. It shares
	# the height field and road mask, without terrain LOD or shadow passes.
	var reflected:=MeshInstance3D.new()
	reflected.layers=32
	reflected.mesh=_plane(640.,144)
	reflected.custom_aabb=AABB(Vector3(-320,-5,-320),Vector3(640,118,640))
	reflected.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var simple:=ShaderMaterial.new()
	simple.shader=preload("res://world/reflection_land.gdshader")
	simple.set_shader_parameter("heights",elevation)
	simple.set_shader_parameter("road",SURFACE)
	simple.set_shader_parameter("albedo",EARTH)
	reflected.material_override=simple
	add_child(reflected)
	var water := MeshInstance3D.new()
	water.mesh = _plane(480,4)
	water.position = Vector3(-85,0.0,60)
	water.layers=1 << (Reflection.WATER_LAYER - 1)
	liquid = ShaderMaterial.new()
	liquid.shader = preload("res://world/water.gdshader")
	liquid.set_shader_parameter("noise_tex",EARTH)
	liquid.set_shader_parameter("heights",elevation)
	water.material_override = liquid
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)
	if DisplayServer.get_name()!="headless":
		reflection=Reflection.new()
		reflection.pond=liquid
		reflection.sample_shore(HEIGHT)
		add_child(reflection)


func _process(_dt: float) -> void:
	update_view(_dt)

func vehicle_shadow(inverse:Transform3D,wheels:Array)->void:
	var centers:=Vector4.ZERO
	for i in 4:centers[i]=wheels[i].mount.y+wheels[i].travel
	surface_material.set_shader_parameter("underbody",inverse)
	surface_material.set_shader_parameter("hubs",centers)
	cast_stone.set_shader_parameter("underbody",inverse)
	cast_stone.set_shader_parameter("hubs",centers)

func update_view(_dt: float) -> void:
	if not render or not get_viewport().get_camera_3d():
		return
	_delay -= _dt
	if ruts.dirty and _delay<=0.:
		_deformation.update(ruts.depth)
		ruts.dirty=false
		_delay=.067
	var eye := get_viewport().get_camera_3d().global_position
	var p := Vector2(eye.x,eye.z)
	if p.distance_squared_to(_last) < 9.0:
		return
	_last = p
	surface_material.set_shader_parameter("eye",p)
	for tile in _tiles:
		var d := p.distance_to(Vector2(tile.position.x,tile.position.z))
		var lod := 0 if d < 113 else (1 if d < 176 else (2 if d < 295 else 3))
		if tile.mesh != _planes[lod]:
			tile.mesh = _planes[lod]

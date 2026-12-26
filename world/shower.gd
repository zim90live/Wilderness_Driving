extends Node3D
## World-space rainfall plus a separate wet windscreen at the cabin hardpoints.
const Truck=preload("res://physics/truck.gd")
const Chase=preload("res://vehicle/camera.gd")
const Wiper=preload("res://assets/sable/wiper.glb")
const DROPS:=3200
var car: Truck
var chase: Chase
var running:=true
var phase:=0.
var parked:=0.
var elapsed:=0.
var light:=1.
var shower:=MultiMeshInstance3D.new()
var rain:=ShaderMaterial.new()
var pane:=MeshInstance3D.new()
var drops:=ShaderMaterial.new()
var blades:Array[Node3D]=[]

func _ready() -> void:
	physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	for x in [-.074,.646]:
		var arm:Node3D=Wiper.instantiate()
		car.add_child(arm)
		arm.position=Vector3(x,.477,-.865)
		arm.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
		blades.append(arm)
	_sweep()
	_glass()
	_volume()

func _glass() -> void:
	var surfaces:=ArrayMesh.new()
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=PackedVector3Array([
		Vector3(-.849,.429,-.88),Vector3(.849,.429,-.88),
		Vector3(.79,1.037,-.506),Vector3(-.79,1.037,-.506)
	])
	arrays[Mesh.ARRAY_INDEX]=PackedInt32Array([0,1,2,2,3,0])
	surfaces.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	drops.shader=preload("res://vehicle/glass.gdshader")
	drops.render_priority=16
	pane.mesh=surfaces
	pane.material_override=drops
	pane.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pane.layers=8
	pane.visible=false
	car.add_child(pane)

func _volume() -> void:
	var batch:=MultiMesh.new()
	batch.use_custom_data=true
	batch.transform_format=MultiMesh.TRANSFORM_3D
	var sheet:=QuadMesh.new()
	sheet.size=Vector2.ONE
	rain.shader=preload("res://world/rain.gdshader")
	sheet.material=rain
	batch.mesh=sheet
	batch.instance_count=DROPS
	var random:=RandomNumberGenerator.new()
	random.seed=8184
	for i in DROPS:
		batch.set_instance_transform(i,Transform3D.IDENTITY)
		batch.set_instance_custom_data(i,Color(random.randf(),random.randf(),random.randf(),random.randf()))
	shower.multimesh=batch
	shower.layers=8
	shower.custom_aabb=AABB(Vector3(-15,-10,-15),Vector3(30,20,30))
	shower.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shower.visible=false
	add_child(shower)

func _sweep() -> void:
	set_blades(blades,phase)

static func set_blades(arms:Array[Node3D],time:float)->void:
	var angle:=.07+.84*(1.-cos(time*TAU))
	for arm in arms:
		arm.basis=Basis(Vector3.RIGHT,.5515)*Basis(Vector3.BACK,-angle)

func _process(dt: float) -> void:
	var intensity:=car.wetness
	var active:=intensity>0.
	shower.visible=active
	pane.visible=active and chase.mode==1
	if active and running or phase!=0.:
		phase+=dt*(.56+.59*intensity)
		if phase>=1.:
			phase=phase-1. if active and running else 0.
		_sweep()
	if active and not running and phase==0.:
		parked=minf(1.,parked+dt*(.4+.43*intensity))
	else:
		parked=0.
	if not active: return
	elapsed+=dt
	var pose:=car.get_global_transform_interpolated()
	var eye:=chase.global_position
	shower.position=eye
	shower.multimesh.visible_instance_count=int(DROPS*intensity)
	rain.set_shader_parameter("eye",eye)
	rain.set_shader_parameter("saturation",intensity)
	rain.set_shader_parameter("cabin",pose.affine_inverse())
	rain.set_shader_parameter("lit",light)
	rain.set_shader_parameter("travel",car.linear_velocity)
	rain.set_shader_parameter("clock_time",elapsed)
	if pane.visible:
		drops.set_shader_parameter("phase",phase)
		drops.set_shader_parameter("parked",parked)
		drops.set_shader_parameter("saturation",intensity)
		drops.set_shader_parameter("lights",light)
		drops.set_shader_parameter("elapsed",elapsed)
		drops.set_shader_parameter("speed",minf(1.,absf(car.speed)/30.))

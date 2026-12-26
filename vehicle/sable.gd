extends Node3D
## Render only. All hardpoints are in the rigid body's centre-of-mass frame.
const Finish = preload("res://vehicle/finish.gdshader")
const Earth = preload("res://assets/valley/earth.png")
const Grit = preload("res://assets/valley/grit.png")
const Truck = preload("res://physics/truck.gd")
const BODY = preload("res://assets/sable/chassis.glb")
const CABIN = preload("res://assets/sable/cabin.glb")
const STEERING = preload("res://assets/sable/steering.glb")
const WHEEL = preload("res://assets/sable/wheel.glb")
const ROTOR = preload("res://assets/sable/rotor.glb")
const TRACK = preload("res://vehicle/rotor.gdshader")
const BACK_DISC := Vector3(1.,.914,.914)
const UPRIGHT = preload("res://assets/sable/upright.glb")
const LOWER = preload("res://assets/sable/lower.glb")
const UPPER = preload("res://assets/sable/upper.glb")
const FRONT_CRADLE=preload("res://assets/sable/frontcradle.glb")
const REAR_CRADLE=preload("res://assets/sable/rearcradle.glb")
const BANJO=preload("res://assets/sable/backcase.glb")
const FRAME=preload("res://assets/sable/rollingframe.glb")
const CV = preload("res://assets/sable/driveshaft.glb")
const Links = preload("res://physics/links.gd")
const COIL = preload("res://assets/sable/coil.glb")
const GLAZING = preload("res://vehicle/glazing.gdshader")
const Pilot=preload("res://vehicle/pilot.gd")
const Upholstery=preload("res://vehicle/upholstery.gd")
const CabinLOD=preload("res://vehicle/cabin_lod.gd")
var cabin_lod:=CabinLOD.new()
var pilot:=Pilot.new()

var car: Truck
var hubs: Array[Node3D] = []
var arms: Array[Node3D] = []
var struts: Array[Node3D] = []
var carriers: Array[Node3D] = []
var coils: Array[Node3D] = []
var upper: Array[Node3D] = []
var shafts: Array[Node3D] = []
var pistons: Array[Node3D] = []
var lamps: Array[SpotLight3D] = []
var dials: Array[Node3D] = []
var steering: Node3D
var housing:Node3D
var prop:Node3D
var ladder:Node3D
var mounts:Array[Node3D]=[]
var rods:Array[Node3D]=[]
var isolate:=-1
var coach:Array[Node3D]=[]
var inspecting:=false
var stop_mat: StandardMaterial3D
var lamp_mat: StandardMaterial3D
var reverse_mat: StandardMaterial3D
var beam_mat: StandardMaterial3D
var tail_mat: StandardMaterial3D
var reverse_lamp:=SpotLight3D.new()
var beam:=SpotLight3D.new()
var high_beam:=false
var lights := false
var mud := 0.0
var _paint: Array[ShaderMaterial] = []
var _rubber: Array[ShaderMaterial] = []
var _tracks: Array[ShaderMaterial] = []
var _last := -1.
var _braking := false
var dark := StandardMaterial3D.new()
var bright := StandardMaterial3D.new()
var pointer := StandardMaterial3D.new()
var glass:=ShaderMaterial.new()
var _last_wet:=-1.

func _ready() -> void:
	if car==null: car = get_parent()
	dark.albedo_color = Color("2a2928")
	bright.albedo_color = Color("cbd2ce")
	bright.metallic = 0.51
	pointer.albedo_color = Color("ff5329")
	pointer.emission_enabled = true
	pointer.emission = Color("ff4510")
	var body := BODY.instantiate()
	add_child(body)
	var cabin:=CABIN.instantiate() as Node3D
	add_child(cabin)
	coach.append(body)
	coach.append(cabin)
	Upholstery.apply(cabin)
	# The glazing cameras must never render the surfaces sampling their
	# own textures. Ordinary, lake and mirror cameras include layer five.
	for mesh:MeshInstance3D in find_children("*","MeshInstance3D",true,false): mesh.layers=16
	glass.shader=GLAZING
	glass.set_shader_parameter("grit",Grit)
	for item in body.find_children("*","MeshInstance3D",true,false):
		var instance := item as MeshInstance3D
		for i in instance.mesh.get_surface_count():
			var src := instance.mesh.surface_get_material(i) as StandardMaterial3D
			if src == null:
				continue
			if src.resource_name in ["Saffron","Composite","Canyon","Graphite"]:
				var finish := _finish(src,false)
				instance.set_surface_override_material(i,finish)
				_paint.append(finish)
				continue
			var mat := src.duplicate() as StandardMaterial3D
			match src.resource_name:
				"Stop": stop_mat = mat
				"Lamp": lamp_mat = mat
				"ReverseLens": reverse_mat=mat
				"ForwardBar": beam_mat=mat
				"Tail": tail_mat=mat
				"Tint":
					instance.set_surface_override_material(i,glass)
					continue
				_: continue
			instance.set_surface_override_material(i,mat)
	var column := Node3D.new()
	add_child(column)
	column.position = Pilot.REFERENCE
	column.rotation.x = Pilot.TILT
	steering = STEERING.instantiate()
	column.add_child(steering)
	add_child(pilot)
	Upholstery.apply(steering,true)
	Upholstery.apply(pilot)
	coach.append(column)
	coach.append(pilot)
	cabin_lod.add(cabin)
	cabin_lod.add(steering)
	cabin_lod.add(pilot)
	for i in 2:
		var dial := Node3D.new()
		add_child(dial)
		coach.append(dial)
		dial.position = Vector3(-0.532 + 0.18 * i,1.18 - Truck.CG_HEIGHT,-0.335)
		var needle := MeshInstance3D.new()
		var bar := BoxMesh.new()
		bar.size = Vector3(0.0035,0.068,0.002)
		needle.mesh = bar
		needle.material_override = pointer
		needle.position.y = 0.021
		dial.add_child(needle)
		dials.append(dial)
		var lamp := SpotLight3D.new()
		add_child(lamp)
		lamp.position = Vector3(-0.712 if i == 0 else 0.712,0.18,-2.24)
		lamp.rotation.x = -0.094
		lamp.light_color = Color("ffedcf")
		lamp.light_energy = 13.5
		lamp.spot_angle = 32.0
		lamp.spot_attenuation=.77
		lamp.spot_angle_attenuation=1.74
		lamp.spot_range = 62.0
		lamp.visible = false
		lamps.append(lamp)
	add_child(beam)
	beam.position=Vector3(0.,1.32,-.58)
	beam.rotation.x=-.044
	beam.light_color=Color("e6f3ff")
	beam.spot_angle=17.
	beam.spot_angle_attenuation=1.22
	beam.spot_attenuation=.61
	beam.spot_range=118.
	beam.light_energy=14.
	beam.visible=false
	add_child(reverse_lamp)
	reverse_lamp.position=Vector3(0.,.13,2.69)
	reverse_lamp.rotation=Vector3(-.191,PI,0.)
	reverse_lamp.spot_angle=43.
	reverse_lamp.spot_range=16.4
	reverse_lamp.light_energy=3.75
	reverse_lamp.light_color=Color("e6f1ff")
	reverse_lamp.visible=false
	for i in 4:
		var hub := Node3D.new()
		add_child(hub)
		var wheel := WHEEL.instantiate()
		hub.add_child(wheel)
		var tyre := wheel.find_children("*","MeshInstance3D",true,false)[0] as MeshInstance3D
		for j in tyre.mesh.get_surface_count():
			var mat := tyre.mesh.surface_get_material(j) as StandardMaterial3D
			if mat.resource_name=="AllTerrain":
				var rubber := _finish(mat,true)
				tyre.set_surface_override_material(j,rubber)
				_rubber.append(rubber)
				_paint.append(rubber)
		var rotor:Node3D=ROTOR.instantiate()
		wheel.add_child(rotor)
		if i>=2:rotor.scale=BACK_DISC
		var ring:=rotor.find_children("*","MeshInstance3D",true,false)[0] as MeshInstance3D
		var track:=ShaderMaterial.new()
		track.shader=TRACK
		for j in ring.mesh.get_surface_count():
			if ring.mesh.surface_get_material(j).resource_name=="BrakeTrack":
				ring.set_surface_override_material(j,track)
		_tracks.append(track)
		if i % 2 == 0:
			wheel.rotation.y = PI
		hubs.append(hub)
		var carrier:Node3D=UPRIGHT.instantiate()
		add_child(carrier)
		carriers.append(carrier)
		var coil:Node3D=COIL.instantiate()
		add_child(coil)
		coils.append(coil)
		arms.append(_assembly(LOWER) if i<2 else _link(0.044,dark))
		struts.append(_link(.036,dark))
		pistons.append(_link(.014,bright))
		if i<2:
			rods.append(_link(.016,bright))
			upper.append(_assembly(UPPER))
			shafts.append(_assembly(CV))
	var spare := WHEEL.instantiate()
	add_child(spare)
	coach.append(spare)
	spare.position = Vector3(-0.19,1.07 - Truck.CG_HEIGHT,2.493)
	spare.rotation.y = -PI * 0.5
	housing=_assembly(BANJO)
	prop=_link(.044,dark)
	sync_pose()

func _finish(source: StandardMaterial3D,wheel: bool) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader=Finish
	material.set_shader_parameter("paint",source.albedo_color)
	material.set_shader_parameter("shine",source.roughness)
	material.set_shader_parameter("metal",source.metallic)
	material.set_shader_parameter("wheel",wheel)
	material.set_shader_parameter("soil",Earth)
	material.set_shader_parameter("grit",Grit)
	return material

func _process(_dt: float) -> void:
	sync_skin()

func sync_skin() -> void:
	if _last_wet!=car.wetness:
		_last_wet=car.wetness
		glass.set_shader_parameter("wet",_last_wet)
		for finish in _paint: finish.set_shader_parameter("wet",_last_wet)
	if absf(mud-_last)>.013:
		_last=mud
		for finish in _paint:
			finish.set_shader_parameter("mud",mud)
	for i in _rubber.size():
		var w := car.wheels[i]
		_tracks[i].set_shader_parameter("surface_c",w.disc.surface)
		_tracks[i].set_shader_parameter("water_film",w.disc.film)
		_rubber[i].set_shader_parameter("plane_n",w.normal)
		_rubber[i].set_shader_parameter("patch",w.contact - Vector3.UP*w.sink)
		_rubber[i].set_shader_parameter("squash",minf(.069,w.tyre_squash))
		_rubber[i].set_shader_parameter("floor_squash",minf(.069,w.floor_squash))
		_rubber[i].set_shader_parameter("side_squash",minf(.063,w.wall.squash))
		if w.wall.squash>.0001:
			_rubber[i].set_shader_parameter("side_normal",w.wall.normal)
			_rubber[i].set_shader_parameter("side_point",w.wall.point)
		if w.floor_squash>.0001:
			_rubber[i].set_shader_parameter("floor_normal",w.tread.floor_normal)
			_rubber[i].set_shader_parameter("footprint",w.tread.floor_point)

func inspect(on:bool,focus:=-1)->void:
	# Focus 0 and 1 isolate one end. The other vehicle keeps its own
	# loaded materials and never instantiates the exposed frame.
	if inspecting==on and isolate==focus:return
	if not ladder:
		ladder=_assembly(FRAME)
		mounts.append(_assembly(FRONT_CRADLE))
		mounts.append(_assembly(REAR_CRADLE))
	inspecting=on
	isolate=focus if on else -1
	ladder.visible=on and isolate<0
	for j in 2:mounts[j].visible=on and (isolate<0 or isolate==j)
	for i in 4:
		var show_end:=isolate<0 or isolate==(i>>1)
		for item:Node3D in [hubs[i],arms[i],struts[i],carriers[i],coils[i],pistons[i]]:
			item.visible=show_end
		if i<2:
			rods[i].visible=show_end
			upper[i].visible=show_end
			shafts[i].visible=show_end
	housing.visible=isolate!=0
	prop.visible=isolate<0
	for item in coach:item.visible=not on
	sync_pose()

func _assembly(packed:PackedScene)->Node3D:
	var item:Node3D=packed.instantiate()
	add_child(item)
	return item

func _bone(item:Node3D,anchor:Vector3,pin:Vector3,side:float,slider:=false)->void:
	# Two real rigid arms and one plunging half-shaft. A mirrored pivot
	# basis keeps the coatings and normals right-handed on both sides.
	var axis:=anchor.direction_to(pin)
	var longitudinal:=Vector3.BACK*side
	var vertical:=longitudinal.cross(axis)
	var frame:=Basis(axis,vertical,longitudinal)
	if slider:frame.x*=anchor.distance_to(pin)
	item.transform=Transform3D(frame,anchor)

func _link(radius: float, mat: Material) -> Node3D:
	var instance := MeshInstance3D.new()
	var tube := CylinderMesh.new()
	tube.height = 1.0
	tube.top_radius = radius
	tube.bottom_radius = radius
	tube.radial_segments = 12
	instance.mesh = tube
	instance.material_override = mat
	add_child(instance)
	return instance

func _place(link: Node3D, a: Vector3, b: Vector3) -> void:
	var axis := b - a
	var rot := Basis(Quaternion(Vector3.UP, axis.normalized()))
	link.transform = Transform3D(rot * Basis.from_scale(Vector3(1.0,axis.length(),1.0)), (a+b)*0.5)

func _physics_process(_dt: float) -> void:
	sync_pose()

func sync_pose() -> void:
	for i in 4:
		var w := car.wheels[i]
		var c:=w.centre()
		var side:=signf(c.x)
		var rot:=w.orientation()
		# Local -Z is forward. A rolling tread point at the bottom moves
		# towards +Z relative to the axle, cancelling chassis velocity.
		hubs[i].transform = Transform3D(rot * Basis(Vector3.RIGHT,-w.angle),c)
		var knuckle:=rot*Basis(Vector3.BACK,PI if side<0. else 0.)
		if i>=2:knuckle*=Basis.from_scale(BACK_DISC)
		carriers[i].transform=Transform3D(knuckle,c)
		var base:Vector3
		if i<2:
			var low:=c+w.link.pin(Links.LOWER,side)
			var high:=c+w.link.pin(Links.UPPER,side)
			var below:=Links.LOWER+Links.IN_LOW
			var above:=Links.UPPER+Links.IN_HIGH
			var a:=w.mount+Vector3(below.x*side,below.y,0.)
			var b:=w.mount+Vector3(above.x*side,above.y,0.)
			_bone(arms[i],a,low,side)
			_bone(upper[i],b,high,side)
			var cv:=c+w.link.pin(Vector2(-.156,0.),side)
			_bone(shafts[i],Vector3(.123*side,-.313,c.z),cv,side,true)
			shafts[i].rotate_object_local(Vector3.RIGHT,-w.angle*side)
			var rack_joint:=Vector3(.38*side+car.rack*.13,.519-Truck.CG_HEIGHT,c.z+.172)
			_place(rods[i],rack_joint,c+rot*Vector3(-.128*side,.045,.144))
			base=arms[i].transform*Vector3(.29,.071,0.)
		else:
			var joint:=c+rot*Vector3(-side*.156,-.112,0.)
			_place(arms[i],Vector3(.51*side,-.26,c.z-.78),joint)
			base=c+rot*Vector3(-side*.328,0.,0.)
		var lower_seat:=base+Vector3.UP*.035
		var perch:=Vector3((.478 if i<2 else .492)*side,.147,c.z)
		_place(coils[i],lower_seat,perch)
		_place(struts[i],base,base+base.direction_to(perch)*.275)
		_place(pistons[i],base,perch)
	var left := hubs[2].position
	var right := hubs[3].position
	housing.transform=Transform3D(car.wheels[2].orientation(),(left+right)*.5)
	_place(prop,Vector3(0.,-.231,.24),housing.transform*Vector3(0.,0.,-.249))
	steering.rotation.z = car.rack * Pilot.STEERING_RATIO
	pilot.pose(car.rack)
	dials[0].rotation.z = 2.18 - 4.36 * minf(absf(car.indicated_speed) * 3.6 / 200.0,1.0)
	dials[1].rotation.z = 2.18 - 4.36 * minf(car.drive.rpm / 8000.0,1.0)
	if stop_mat:
		var braking := car.braking > 0.04 or car.handbrake
		stop_mat.albedo_color = Color("ff2515") if braking else Color("8c0f09")
		stop_mat.emission_energy_multiplier = 3.5 if braking else .075
	if lamp_mat:
		lamp_mat.emission_energy_multiplier = 3.8 if lights else 0.08
	beam.visible=lights and high_beam and not inspecting
	reverse_lamp.visible=car.drive.gear<0 and not inspecting
	if beam_mat: beam_mat.emission_energy_multiplier=4.8 if beam.visible else 0.
	if reverse_mat: reverse_mat.emission_energy_multiplier=3.9 if reverse_lamp.visible else 0.
	if tail_mat: tail_mat.emission_energy_multiplier=.49 if lights else .06
	for lamp in lamps:
		lamp.visible = lights and not inspecting

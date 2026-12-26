extends Node3D
const Truck = preload("res://physics/truck.gd")
const Winch = preload("res://physics/winch.gd")
var car: Truck
var anchors:=PackedVector3Array()
var _held:=false
var _segments: Array[MeshInstance3D]=[]
var _hook: MeshInstance3D
var _wire:=StandardMaterial3D.new()
signal alert(text: String)

func _ready() -> void:
	physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	_wire.albedo_color=Color("ed8d24")
	_wire.metallic=.31
	_wire.roughness=.53
	var rope:=CylinderMesh.new()
	rope.height=1.
	rope.top_radius=.012
	rope.bottom_radius=.012
	rope.radial_segments=6
	rope.rings=1
	rope.material=_wire
	for i in 10:
		var span:=MeshInstance3D.new()
		span.mesh=rope
		add_child(span)
		_segments.append(span)
	_hook=MeshInstance3D.new()
	var wrap:=CylinderMesh.new()
	wrap.top_radius=.205
	wrap.bottom_radius=.205
	wrap.height=.125
	wrap.material=_wire
	_hook.mesh=wrap
	add_child(_hook)
	hide()

func _find() -> bool:
	var pose:=car.global_transform
	var fairlead:=pose*Winch.MOUNT
	var best:=INF
	var target:=Vector3.ZERO
	var ray:=PhysicsRayQueryParameters3D.new()
	ray.collision_mask=1
	ray.from=fairlead
	var space:=get_world_3d().direct_space_state
	for a in anchors:
		var delta:=a-fairlead
		var distance:=delta.length()
		if distance>Winch.MAX_REACH or distance<1.75:
			continue
		var facing:=-pose.basis.z.dot(delta.normalized())
		var score:=distance+(1.-facing)*43.+absf(delta.y)*.2
		if score>best or facing<.38: continue
		ray.to=a
		var hit:=space.intersect_ray(ray)
		if not hit.is_empty() and a.distance_squared_to(hit.position)>.21:
			continue
		best=score
		target=a
	return best<INF and car.winch.attach(pose,target)

func command(held: bool) -> void:
	if held and not _held:
		if car.linear_velocity.length()>1.9:
			alert.emit("请减速至 6 km/h 以下再使用绞盘")
		elif not _find():
			alert.emit("车头前方 30 米内没有可用锚点")
	elif not held and _held:
		car.winch.detach()
	_held=held

func _process(_dt: float) -> void:
	draw_cable(car.view_pose(),car.winch)

func draw_cable(pose: Transform3D,line: Winch) -> void:
	visible=line.attached
	if not line.attached: return
	var start:=pose*Winch.MOUNT
	var slack:=maxf(0.,line.length_m-start.distance_to(line.target))
	var sag:=minf(.65,sqrt(slack)*.9+.16/(1.+line.pull*.001))
	var prev:=start
	for i in _segments.size():
		var t:=(i+1.)/_segments.size()
		var p:=start.lerp(line.target,t)-Vector3.UP*(4.*sag*t*(1.-t))
		var axis:=p-prev
		var rot:=Basis(Quaternion(Vector3.UP,axis.normalized()))
		_segments[i].transform=Transform3D(rot*Basis.from_scale(Vector3(1.,axis.length(),1.)),prev.lerp(p,.5))
		prev=p
	_hook.position=line.target

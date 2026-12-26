extends MeshInstance3D
## Low speed spotting camera. Project both edges of each tyre's expected
## track onto the physical road. A geometric estimate, not a steering aid.
const Truck=preload("res://physics/truck.gd")
const AXLE_Z:=Truck.BASE*Truck.FRONT
const STEPS:=37
const HALF:=.147
const SPACING:=1./6.
const BRIGHT:=Color("ffd580")
const INNER:=Color("d49934")
var _mesh:=ImmediateMesh.new()
var _surface:=StandardMaterial3D.new()
var _cast:=PhysicsRayQueryParameters3D.new()
var _alpha:=.0
var reversing:=false
var pairs:=0

func _ready()->void:
	physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	top_level=true
	global_transform=Transform3D.IDENTITY
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode=GeometryInstance3D.GI_MODE_DISABLED
	_surface.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	_surface.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	_surface.vertex_color_use_as_albedo=true
	_surface.cull_mode=BaseMaterial3D.CULL_DISABLED
	_cast.collision_mask=1
	mesh=_mesh
	hide()

# The reference arc length is measured at the rear axle midpoint. Both
# front contact centres rotate about the same instantaneous turn centre.
# Use the current plate angle, anticipated steering assistance and the
# selected crawl pace while parked. This is independent of the actual
# solver. The correction curves are fitted to tests/turning.gd on dry
# pavement. Rocks, slope, tyre slip and steering inputs can change the line.
static func forecast(car:Truck,pace:float,reverse:bool)->Vector2:
	var d:=car.drive
	var speed:=absf(car.speed)
	var expected:=pace/3.6
	expected*=1.-smoothstep(.26,.61,absf(car.rack))*(.055 if d.mode==Truck.Drive.LOW else .14)
	var v:=maxf(speed,expected)
	var input:=car.rack
	if car.column.mode!=Truck.Rack.DIRECT:
		input*=(1.+.015*speed*speed)/(1.+.015*v*v)
	var k:=tan(input)/Truck.BASE
	var factor:=1.-.032*smoothstep(.15,.59,absf(input))
	var t:=k*v*v*.016*( -1. if reverse else 1.)
	if d.mode!=Truck.Drive.REAR:
		# Front axle centre travels 1/cos(delta) times as far as the rear.
		# A coupled transfer shares that excess between the two footprints.
		factor=2.*cos(input)/(1.+cos(input))-.006
	if d.rear_locked or d.front_locked:
		# A locked axle also resists the left/right path length difference.
		# As the inner tyre starts to slide, part of that moment is released.
		var open:=smoothstep(.28,.595,absf(input))
		if d.rear_locked and d.front_locked:
			factor=.72+.073*open
			t=-signf(input)*.058*minf(1.,absf(input)/.432)
		else:
			factor=.835+(.068 if d.rear_locked else .045)*open
			t=-signf(input)*.024*minf(1.,absf(input)/.291)*(1.-.4*smoothstep(.43,.59,absf(input)))
	return Vector2(atan(k*factor*Truck.BASE),t)

static func path(rack:float,side:float,s:float,drift:=.0)->Vector3:
	var k:=tan(rack)/Truck.BASE
	var x:=side*Truck.TRACK*.5
	var z:=-Truck.BASE if s>=0. else 0.
	if absf(k)<.00001:return Vector3(x,-Truck.CG_HEIGHT,z+AXLE_Z-s)
	var angle:=k*s
	var a:=cos(angle)
	var b:=sin(angle)
	return Vector3((a-1.+drift*b)/k+a*x+b*z,-Truck.CG_HEIGHT,AXLE_Z+(-b+drift*(a-1.))/k-b*x+a*z)

func _strip(a:Vector3,b:Vector3,c:Vector3,d:Vector3,ink:Color)->void:
	_mesh.surface_set_color(ink)
	_mesh.surface_add_vertex(a)
	_mesh.surface_add_vertex(c)
	_mesh.surface_add_vertex(b)
	_mesh.surface_add_vertex(b)
	_mesh.surface_add_vertex(c)
	_mesh.surface_add_vertex(d)

func _segment(a:Vector3,b:Vector3,c:Vector3,d:Vector3,hatch:bool)->void:
	var l:=a.lerp(b,.069)
	var r:=a.lerp(b,.931)
	var p:=c.lerp(d,.069)
	var q:=c.lerp(d,.931)
	_strip(a,l,c,p,Color(BRIGHT,.81*_alpha))
	_strip(r,b,q,d,Color(BRIGHT,.81*_alpha))
	if hatch:
		_strip(l,r,l.lerp(p,.226),r.lerp(q,.226),Color(BRIGHT,.85*_alpha))
		_strip(l.lerp(p,.226),r.lerp(q,.226),p,q,Color(INNER,.113*_alpha))
	else:
		_strip(l,r,p,q,Color(INNER,.113*_alpha))
	pairs+=1

func trace(pose:Transform3D,car:Truck,reverse:bool,pace:float)->void:
	_mesh.clear_surfaces()
	reversing=reverse
	pairs=0
	_alpha=1.-smoothstep(4.2,7.,absf(car.speed))
	if _alpha<.01:
		hide()
		return
	var space:=get_world_3d().direct_space_state
	var up:=pose.basis.y
	var prediction:=forecast(car,pace,reverse)
	var rack:=prediction.x
	var k:=tan(rack)/Truck.BASE
	for side:float in [-1.,1.]:
		var connected:=false
		var a:=Vector3.ZERO
		var b:=Vector3.ZERO
		for i in STEPS:
			var s:=(1.3125+i*SPACING)*(-1. if reverse else 1.)
			var center:=pose*path(rack,side,s,prediction.y)
			var steering:=0. if reverse else car.wheels[0 if side<0. else 1].steer
			var offset:=pose.basis*Vector3.RIGHT.rotated(Vector3.UP,k*s+steering)*HALF
			_cast.from=center+offset+up*1.19
			_cast.to=center+offset-up*1.91
			var hit:=space.intersect_ray(_cast)
			_cast.from-=offset*2.
			_cast.to-=offset*2.
			var left:=space.intersect_ray(_cast)
			if hit.is_empty() or left.is_empty():
				connected=false
				continue
			var c:Vector3=left.position+left.normal*.015
			var d:Vector3=hit.position+hit.normal*.015
			if c.distance_squared_to(d)>.27:
				connected=false
				continue
			if connected and a.distance_squared_to(c)<.265 and b.distance_squared_to(d)<.265:
				if pairs==0:_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES,_surface)
				_segment(a,b,c,d,i%6==4)
			connected=true
			a=c
			b=d
	if pairs>0:_mesh.surface_end()
	visible=pairs>0


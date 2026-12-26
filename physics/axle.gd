extends RefCounted
## The differential and axle tubes follow the rear hubs, not the chassis.
## Three non-spinning contact patches are sampled at scene rate. Their
## vertical loads enter the same unsprung-mass integration as tyre forces.
const Wheel=preload("res://physics/wheel.gd")
const DIFF:=.153
const TUBE:=.061
const HALF_CASE:=.1344
const SPAN:=.664
const K:=1600000.
const LIMIT:=88000.
const N:=24

class Patch:
	var query:=PhysicsShapeQueryParameters3D.new()
	var hits:=PhysicsCollideShapeResult3D.new()
	var arm:=Vector3.ZERO
	var speed:=Vector3.ZERO
	var n:=Vector3.UP
	var blend:=.5
	var derivative:=Vector3.ZERO
	var crush:=.0
	var reaction:=Vector3.ZERO
	var point:=Vector3.ZERO
	func _init(a:float,b:float,r:float,fillet:float)->void:
		var hull:=ConvexPolygonShape3D.new()
		var pts:=PackedVector3Array()
		for ring:Vector2 in [Vector2(a,r-fillet),Vector2(a+fillet,r),Vector2(b-fillet,r),Vector2(b,r-fillet)]:
			for i in N:
				var angle:=TAU*i/N
				pts.append(Vector3(ring.x,ring.y*cos(angle),ring.y*sin(angle)))
		hull.points=pts
		hull.margin=.0015
		query.shape=hull
		query.collision_mask=1
		hits.max_collisions=16

	func locate(state:PhysicsDirectBodyState3D,pose:Transform3D,half_span:float)->bool:
		crush=0.
		reaction=Vector3.ZERO
		query.transform=pose
		if not state.get_space_state().collide_shape_into(query,hits):return false
		for i in hits.get_collision_count():
			var world:=hits.get_point_on_colliding_shape(i)
			var delta:=world-hits.get_point_on_queried_shape(i)
			var depth:=delta.length()
			if depth<=maxf(.00001,crush):continue
			n=delta/depth
			crush=depth
		if crush<=.0:return false
		# Collapse a planar manifold into one support. This prevents a
		# flat-topped stone from multiplying the stiffness by its triangle count.
		var sum:=Vector3.ZERO
		var weight:=0.
		for i in hits.get_collision_count():
			var world:=hits.get_point_on_colliding_shape(i)
			var push:=world-hits.get_point_on_queried_shape(i)
			if push.dot(n)<maxf(.82*crush,.97*push.length()):continue
			var w:=push.length_squared()
			sum+=world*w
			weight+=w
		if weight<=0.:return false
		point=sum/weight
		arm=point-state.transform.origin
		speed=state.linear_velocity+state.angular_velocity.cross(arm)
		blend=clampf(.5+.5*pose.basis.x.dot(point-pose.origin)/half_span,0.,1.)
		return true

var patches:Array[Patch]=[]
var _active:Array[Patch]=[]
var _up:=Vector3.UP
var _grip:=.42
var transform:=Transform3D.IDENTITY
var force:=Vector3.ZERO
var torque:=Vector3.ZERO
var left_n:=0.
var right_n:=0.
var load_n:=0.
var depth:=0.
var scrape_power:=0.
var impact_speed:=.0
var section:=-1
var contact:=Vector3.ZERO

func _init()->void:
	patches.append(Patch.new(-HALF_CASE,HALF_CASE,DIFF,.017))
	patches.append(Patch.new(-SPAN,-HALF_CASE+.006,TUBE,.008))
	patches.append(Patch.new(HALF_CASE-.006,SPAN,TUBE,.008))

func clear()->void:
	_active.clear()
	force=Vector3.ZERO
	torque=Vector3.ZERO
	left_n=.0
	right_n=.0
	load_n=.0
	depth=.0
	scrape_power=.0
	impact_speed=.0
	section=-1
	contact=Vector3.ZERO

func sample(state:PhysicsDirectBodyState3D,left:Wheel,right:Wheel,rain:float)->void:
	clear()
	var middle:=(left.mount+right.mount)*.5+Vector3.UP*((left.travel+right.travel)*.5)
	var span:=right.mount.x-left.mount.x
	var roll:=asin((right.travel-left.travel)/span)
	transform=state.transform*Transform3D(Basis(Vector3.BACK,roll),middle)
	_up=state.transform.basis.y
	_grip=.39-.16*rain
	for i in patches.size():
		var patch:=patches[i]
		if not patch.locate(state,transform,span*.5):continue
		patch.derivative=transform.basis.z.cross(patch.point-transform.origin)/(span*cos(roll))
		_active.append(patch)
		if patch.crush>depth:
			section=i
			contact=patch.point
			depth=patch.crush
		var rate:=.5*(left.travel_speed+right.travel_speed)*_up+patch.derivative*(right.travel_speed-left.travel_speed)
		impact_speed=maxf(impact_speed,-patch.n.dot(patch.speed+rate))

func integrate(h:float,left:float,right:float,weight:float)->void:
	left_n=.0
	right_n=.0
	for patch in _active:
		var v:=patch.speed+_up*(.5*(left+right))+patch.derivative*(right-left)
		var approach:=-v.dot(patch.n)
		var d:=maxf(.0,patch.crush)
		var damper:=approach*(17600. if approach>.0 else 8500.)*smoothstep(.0,.003,d)
		var reaction:=clampf(d*K+damper,.0,LIMIT)
		var slip:=v.slide(patch.n)
		var friction:=-slip*minf(12700.,_grip*reaction/maxf(.01,slip.length()))
		var f:=patch.n*reaction+friction
		var vertical:=_up.dot(f)
		var differential:=patch.derivative.dot(f)
		left_n+=.5*vertical-differential
		right_n+=.5*vertical+differential
		# Count the external reaction once at its actual lever arm. Wheel
		# dynamics subtract the momentum retained by the unsprung masses.
		force+=weight*f
		torque+=weight*patch.arm.cross(f)
		load_n+=weight*reaction
		scrape_power-=weight*friction.dot(slip)
		patch.reaction+=weight*f
		patch.crush+=approach*h

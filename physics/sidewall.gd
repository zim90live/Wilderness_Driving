extends RefCounted
## Band of a tyre around axle height, clipped below the axle to keep the
## ground and low steps in Tread. This is queried, not a solid chassis shape.
## Normals and points are world-space. The queried shape turns with the
## steering but its envelope is invariant to wheel spin.
const BAND:=[Vector2(.154,.338),Vector2(.149,.380),Vector2(.134,.417),Vector2(.075,.424)]
const K:=212000.
var _query:=PhysicsShapeQueryParameters3D.new()
var _hits:=PhysicsCollideShapeResult3D.new()
var _lever:=Vector3.ZERO
var _up:=Vector3.UP
var _axle:=Vector3.RIGHT
var _velocity:=Vector3.ZERO
var _compression:=0.
var _stiffness:=K
var _mu:=.42
var point:=Vector3.ZERO
var normal:=Vector3.ZERO
var squash:=0.
var aligning:=0.
var spin_nm:=0.
var reaction:=Vector3.ZERO

func _init()->void:
	var hull:=ConvexPolygonShape3D.new()
	var points:=PackedVector3Array()
	for sx:float in [-1.,1.]:
		for sz:float in [-1.,1.]:
			for p:Vector2 in BAND:
				for y:float in [-.071,0.,.087,.174]:
					points.append(Vector3(p.x*sx,y,sqrt(p.y*p.y-y*y)*sz))
	hull.margin=.001
	hull.points=points
	_query.shape=hull
	_query.collision_mask=1
	_hits.max_collisions=12

func clear()->void:
	squash=0.
	aligning=0.
	spin_nm=0.
	reaction=Vector3.ZERO

func locate(state:PhysicsDirectBodyState3D,hub:Vector3,yaw:Basis,rate:float,pressure:float,rain:float)->void:
	clear()
	_query.transform=Transform3D(yaw,hub)
	if not state.get_space_state().collide_shape_into(_query,_hits):return
	# Use the deepest patch. Average its neighbouring pairs to avoid a
	# steering impulse as a parallel face transitions between two lugs.
	var sum:=Vector3.ZERO
	var weight:=0.
	for i in _hits.get_collision_count():
		var world:=_hits.get_point_on_colliding_shape(i)
		var delta:=world-_hits.get_point_on_queried_shape(i)
		var depth:=delta.length()
		if depth<.00005 or absf(delta.dot(yaw.y))>.54*depth:continue
		var n:=delta/depth
		if depth>squash:
			if squash<.00005 or n.dot(normal)<.968:
				sum=Vector3.ZERO
				weight=0.
			squash=depth
			normal=n
		if normal.dot(n)>.968:
			var w:=depth*depth
			sum+=w*world
			weight+=w
	if squash==0.:return
	point=sum/weight
	_lever=point-hub
	_up=yaw.y
	_axle=yaw.x
	_velocity=state.linear_velocity+state.angular_velocity.cross(point-state.transform.origin)+rate*_up.cross(_lever)
	_compression=squash
	_stiffness=K*(.62+.38*pressure)
	_mu=.42-.16*rain
	# The steering motor reacts to the elastic load. Using the previous
	# tick's damper torque here causes every other steering tick to reverse.
	aligning=_up.dot(_lever.cross(normal))*_spring(squash)

func _spring(x:float)->float:
	return _stiffness*x+2.42e7*maxf(x-.013,0.)**2

func integrate(dt:float,spin:float,travel_speed:float,mapped:=Vector3.ZERO)->void:
	# Positive wheel speed moves the bottom of the tread towards local +Z.
	# Spin changes scrub but cannot pump up a rotationally symmetric shape.
	var base:=_velocity+_up*travel_speed+mapped
	var closing:=-base.dot(normal)
	var x:=maxf(0.,_compression)
	var elastic:=_spring(x)
	var damping:=closing*(11400. if closing>0. else 5560.)*smoothstep(0.,.004,x)
	var force:=clampf(elastic+damping,0.,57000.)
	var slip:=(base-_axle.cross(_lever)*spin).slide(normal)
	var shear:=-slip*minf(2150.,_mu*force/maxf(.02,slip.length()))
	reaction=normal*force+shear
	spin_nm=-_axle.dot(_lever.cross(shear))
	_compression+=dt*closing

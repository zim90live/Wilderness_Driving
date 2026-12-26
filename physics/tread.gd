extends RefCounted
const Profile=preload("res://physics/side_profile.gd")
## Geometric wheel envelope. Coordinates along the axle are 'band', positive
## 'x' rolls forward. Output is the height of the unloaded hub above its mount.
const RADIUS:=.424
const DROOP:=.186
const REACH:=RADIUS+DROOP+.045
const CROWN_FALLOFF:=.048
const HALF_WIDTH:=.113
const CURVE:=CROWN_FALLOFF/HALF_WIDTH
const PROBES:=[
	Vector2.ZERO,Vector2(.18,0),Vector2(-.18,0),
	Vector2(.333,0),Vector2(-.333,0),Vector2(.409,0),Vector2(-.409,0),
	Vector2(0,.113),Vector2(.409,.113),Vector2(-.409,.113),
	Vector2(0,-.113),Vector2(.409,-.113),Vector2(-.409,-.113),
]
var support:float
var contact:Vector3
var normal:Vector3
var on_rock:bool
var _ray:=PhysicsRayQueryParameters3D.new()
var _hub:Vector3
var _up:Vector3
var _edge_h:float
var _edge_normal:Vector3
var _edge_point:Vector3
var _edge_rock:bool
var _profile:=Profile.new()
var _flank:=0.
var floor_height:=-1.
var floor_normal:=Vector3.UP
var floor_point:=Vector3.ZERO
var secondary:=0.
var _wheel_height:=0.

func _init()->void:
	_ray.collision_mask=1

func _down(space:PhysicsDirectSpaceState3D,p:Vector3)->Dictionary:
	_ray.from=p+_up*.22
	_ray.to=p-_up*REACH
	return space.intersect_ray(_ray)

func _valid(hit:Dictionary,centre:=false)->bool:
	# A face at axle height cannot lift the hub from above through a
	# vertical step. The band around the axle handles the obstacle instead.
	# Never drop the centre ray during a hard landing.
	return not hit.is_empty() and hit.normal.dot(_up)>=.24 and (centre or (hit.position-_hub).dot(_up)<_wheel_height-.045)

func _top_contact(upper:Dictionary,n:Vector3,height:float)->void:
	support=height
	contact=upper.position
	normal=n
	on_rock=upper.collider.get_meta(&"rock",false)

func _lip(top:Dictionary,wall:Dictionary,along:Vector3,tangent:Vector3,band:float,span:float)->void:
	# Intersect the wall with the upper plane to reconstruct the sharp edge.
	# Use the support radius through this point for the contact normal.
	var side:Vector3=wall.normal
	var incidence:=side.dot(tangent)
	if incidence>-.24:return
	var high:Vector3=top.position
	var run:float=(high-wall.position).dot(side)/incidence
	var lip:=high-tangent*clampf(run,0.,span)
	var reach:=clampf((lip-_hub).dot(along),0.,RADIUS)
	var apex:=sqrt(maxf(0.,RADIUS*RADIUS-reach*reach))
	var offered:=(lip-_hub).dot(_up)+apex-absf(band)*CROWN_FALLOFF
	if offered>_edge_h:
		_edge_h=offered
		_flank=0.
		_edge_normal=(_up*apex-along*reach).normalized()
		_edge_point=lip
		_edge_rock=top.collider.get_meta(&"rock",false)

func _shoulder(top:Dictionary,wall:Dictionary,yaw:Basis)->void:
	var n:Vector3=top.normal
	var wall_n:Vector3=wall.normal
	var vertical:=n.dot(_up)
	var face:=wall_n-n*(wall_n.dot(_up)/vertical)
	var extent:=face.length()
	if extent<.4:return
	face/=extent
	var facing:=-face.dot(yaw.z)
	var side:=-face.dot(yaw.x)
	var b:=absf(side)
	if b<.74:return
	var a:=absf(facing)
	var reference:=_hub+_up*(n.dot(top.position-_hub)/vertical)
	var d:=wall_n.dot(reference-wall.position)/extent
	if d<0.:return
	var band:=minf(HALF_WIDTH,d/b)
	_profile.solve(d-b*band,a,b,RADIUS)
	var shift:=yaw.x*(signf(side)*(band+_profile.q))+yaw.z*signf(facing)*_profile.x
	var rise:=n.dot(top.position-_hub-shift)/vertical
	var offered:=rise+RADIUS-_profile.fall-band*band*CURVE
	if offered<_edge_h-.00005:return
	var normal_m:=(n/vertical+face*_profile.gradient).normalized()
	var blend:=smoothstep(.74,.92,b)
	if blend<1. and _edge_h>-.5:
		offered=lerpf(_edge_h,offered,blend)
		normal_m=_edge_normal.lerp(normal_m,blend).normalized()
	_edge_h=offered
	_edge_normal=normal_m
	_edge_point=_hub+shift+_up*rise
	_edge_rock=top.collider.get_meta(&"rock",false)
	_flank=blend

func _flanks(space:PhysicsDirectSpaceState3D,base:Vector3,n:Vector3,yaw:Basis)->void:
	# A curb may be almost parallel to the wheel. Fan out just over the
	# support plane, then reconstruct its crest from the two hit planes.
	for sign_y:float in [-1.,1.]:
		for sign_x:float in [-1.,1.]:
			var ray:=yaw.x*(sign_y*.179)+yaw.z*(sign_x*.419)
			_ray.from=base+_up*.013
			_ray.to=_ray.from+ray-_up*(n.dot(ray)/n.dot(_up))
			var wall:=space.intersect_ray(_ray)
			if wall.is_empty() or wall.normal.dot(yaw.x)*sign_y>-.693:continue
			# Follow the wall, not chassis roll. Otherwise starting 4 mm
			# inside the face can miss the crest entirely as the body leans.
			_ray.to=wall.position-wall.normal*.004
			_ray.from=_ray.to+_up.slide(wall.normal)*.69
			var top:=space.intersect_ray(_ray)
			if not _valid(top) or (top.position-base).dot(n)<.008:continue
			_shoulder(top,wall,yaw)
			break

func _bracket(space:PhysicsDirectSpaceState3D,inner:Vector3,top:Dictionary,along:Vector3,band:float)->void:
	# An upward discontinuity lies between the vertical samples. Look for
	# its side 3 mm below the upper surface, overlapping the near endpoint.
	var n:Vector3=top.normal
	var outer:Vector3=top.position
	var span:=(outer-inner).dot(along)
	var tangent:=along-_up*(n.dot(along)/n.dot(_up))
	_ray.to=outer-_up*.003
	_ray.from=_ray.to-tangent*(span+.006)
	var wall:=space.intersect_ray(_ray)
	if not wall.is_empty():
		_lip(top,wall,along,tangent,band,span)

func _ribs(space:PhysicsDirectSpaceState3D,base:Vector3,n:Vector3,back:Vector3)->void:
	# A narrow cleat can fit entirely between two downward rays. Probe in
	# both directions, parallel to the base plane, then locate its crest.
	for direction:float in [-1.,1.]:
		var along:=back*direction
		var path:=along-_up*n.dot(along)/n.dot(_up)
		_ray.from=base+_up*.014-path*.003
		_ray.to=_ray.from+path*.419
		var wall:=space.intersect_ray(_ray)
		if wall.is_empty() or wall.normal.dot(path)>-.35:continue
		var sample_point:Vector3=_hub+along*(.0025+(wall.position-_hub).dot(along))
		var crest:=_down(space,sample_point)
		if not _valid(crest):continue
		var top_n:Vector3=crest.normal
		var tangent:=along-_up*top_n.dot(along)/top_n.dot(_up)
		_lip(crest,wall,along,tangent,0.,.008)

func _tangent(space:PhysicsDirectSpaceState3D,yaw:Basis,band:float)->void:
	# A round tyre must stay tangent to a flat road as the chassis pitches.
	# Project the local face normal into the wheel's rolling plane. Verify
	# the candidate against the scene so it cannot bridge across an edge.
	var slope:=normal.dot(yaw.z)/normal.dot(_up)
	var x:=RADIUS*slope/sqrt(1.+slope*slope)
	# A rounded shoulder also transfers the centre of pressure progressively
	# as the vehicle rolls, without a jump from the middle to a side ray.
	var y:=clampf(-normal.dot(yaw.x)/(normal.dot(_up)*2.*CURVE),-HALF_WIDTH,HALF_WIDTH)
	var dx:=x+(contact-_hub).dot(yaw.z)
	if absf(dx)<.0007 and absf(y-band)<.0007:return
	var source:=_hub-yaw.z*x+yaw.x*y
	var top:=_down(space,source)
	if not _valid(top):return
	var h:float=(top.position-source).dot(_up)+sqrt(RADIUS*RADIUS-x*x)-y*y*CURVE
	if h>=support-.000001:
		_top_contact(top,top.normal,h)

func locate(space:PhysicsDirectSpaceState3D,hub:Vector3,yaw:Basis,travel:=0.)->void:
	_wheel_height=travel
	_hub=hub
	_up=yaw.y
	_edge_h=-1.
	_flank=0.
	secondary=0.
	support=-1.
	normal=_up
	contact=hub-_up*REACH
	on_rock=false
	var base_h:=-1.
	var base_hit:=contact
	var base_n:=_up
	var front_hit:=contact
	var back_hit:=contact
	var shoulder_hit:=contact
	var band:=0.
	var total:=0.
	var averaged:=Vector3.ZERO
	for probe:Vector2 in PROBES:
		var source:=hub-yaw.z*probe.x+yaw.x*probe.y
		if probe.x==0. and probe.y!=0.:
			shoulder_hit=source-_up*REACH
		var hit:=_down(space,source)
		# A ray precisely between two slabs may return their side or miss.
		if probe==Vector2.ZERO and not _valid(hit,true):
			for sign_x:float in [-1.,1.]:
				var near_hit:=_down(space,source+yaw.z*(.0015*sign_x))
				if _valid(near_hit,true) and (not _valid(hit,true) or near_hit.position.dot(_up)>hit.position.dot(_up)):
					hit=near_hit
		if not _valid(hit,probe==Vector2.ZERO):continue
		var n:Vector3=hit.normal
		var point:Vector3=hit.position
		var crown:=sqrt(RADIUS*RADIUS-probe.x*probe.x)
		var h:float=(point-source).dot(_up)+crown-absf(probe.y)*CROWN_FALLOFF
		if probe==Vector2.ZERO:
			base_hit=point
			front_hit=point
			back_hit=point
			base_h=h
			base_n=n
		elif probe.x==0.:
			shoulder_hit=point
		else:
			var inner:=front_hit if probe.x>0. else back_hit
			if probe.y!=0.:inner=shoulder_hit
			elif probe.x>0.:front_hit=point
			else:back_hit=point
			if (point-inner).dot(n)>.009:
				_bracket(space,inner,hit,-yaw.z*signf(probe.x),probe.y)
		# Soft weighting is used for normal averaging only. The strongest
		# support always determines the spring displacement.
		var weight:=exp(65.*clampf(h-support,-1.,0.))
		if h>support:
			var decay:=exp(65.*(support-h))
			total*=decay
			averaged*=decay
			band=probe.y
			_top_contact(hit,n,h)
		total+=weight
		averaged+=n*weight
	if support<-.5:return
	if base_h>-.5 and base_n.dot(_up)>.5 and _edge_h<base_h-.024:
		_ribs(space,base_hit,base_n,yaw.z)
	if base_h>-.5 and base_n.dot(_up)>.5:
		_flanks(space,base_hit,base_n,yaw)
	_tangent(space,yaw,band)
	if total>.001:normal=(averaged/total).normalized()
	if _edge_h>-.5 and _edge_h>base_h-.024 and _edge_h>=support-.024:
		# Transfer the patch from the floor to the lip over the compliance
		# of the tread. Preserve the geometric support height throughout.
		var transfer:=smoothstep(-.024,.024,_edge_h-base_h)
		if _flank>0.:transfer=lerpf(transfer,smoothstep(-.040,.052,_edge_h-base_h),_flank)
		if support>base_h+.012: transfer*=smoothstep(-.016,-.0001,_edge_h-support)
		normal=normal.lerp(_edge_normal,transfer).normalized()
		if _edge_h>=support-.0001:
			contact=base_hit.lerp(_edge_point,transfer)
			on_rock=_edge_rock
			support=maxf(support,_edge_h)
		if _flank>0.:
			floor_height=base_h
			floor_point=base_hit
			floor_normal=base_n
			secondary=_flank*(1.-smoothstep(.22,.84,normal.dot(_up)))

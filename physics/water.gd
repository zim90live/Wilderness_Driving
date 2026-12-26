extends RefCounted
## A quasi-static displacement model sampled at four hull stations. Water
## forces act on their own lever arms and never rewrite wheel friction or pose.
const Wheel = preload("res://physics/wheel.gd")
const RHO := 1000.0
# Right-side snorkel openings in tools/sable.py, expressed relative to the CG.
const INTAKE := Vector3(.91,1.90-.746,-.579)
var level := -INF # Enabled only by a map containing a horizontal water plane.
var force := Vector3.ZERO
var torque := Vector3.ZERO
var depth := 0.0
var lift := 0.0
var flooded := false
var fill := 0.0
var _wet := 0.0
var _dry := 0.0

func reset() -> void:
	depth=0.
	fill=0.
	lift=0.
	force=Vector3.ZERO
	torque=Vector3.ZERO
	_wet=0.
	_dry=0.
	flooded=false

func update(dt: float, pose: Transform3D, velocity: Vector3, angular: Vector3, wheels: Array[Wheel]) -> void:
	force=Vector3.ZERO
	torque=Vector3.ZERO
	depth=0.
	lift=0.
	if pose.origin.y>level+3. and not flooded and fill<=0. and _wet<=0.:
		return
	var rotation:=pose.basis
	var inv:=rotation.transposed()
	var wet_sill:=0.
	for w in wheels:
		var hub:=rotation*w.centre()
		var tyre_water:=level-pose.origin.y-hub.y+Wheel.RADIUS
		var hull:=rotation*Vector3(w.mount.x*.80,-.355,w.mount.z*.94)
		var rise:=clampf(level-pose.origin.y-hull.y,0.,1.26)
		if tyre_water<=0. and rise<=0.: continue
		depth=maxf(depth,tyre_water)
		wet_sill+=.25*smoothstep(.16,.49,rise)
		# The tyre is sealed. Air in the underbody and cabin escapes as the
		# sills remain immersed, so deep water unloads the wheels progressively.
		var immersion:=clampf(tyre_water,0.,Wheel.RADIUS*2.)
		var sealed:=.112*smoothstep(0.,Wheel.RADIUS*2.,immersion)
		var displaced:=sealed + rise*lerpf(1.12,.24,fill)
		var buoyancy:=RHO*9.81*displaced
		lift+=buoyancy
		var arm:=hub-Vector3.UP*(Wheel.RADIUS-.5*immersion)
		if rise>0.:
			arm=arm.lerp(hull+Vector3.UP*rise*.5,clampf(1.-sealed/maxf(.00001,displaced),0.,1.))
		var local:=inv*(velocity+angular.cross(arm))
		# Cd times projected area. Each axle shares a partially screened tyre
		# silhouette longitudinally. Lateral area is larger at the rocker panel.
		var areas:=Vector3(.34*immersion+.97*rise,.19*immersion+1.16*smoothstep(0.,.35,rise),.153*immersion+.398*rise)
		var drag:=(-.5*RHO*areas*local.abs()*local).limit_length(34000.)
		var load:=rotation*drag+Vector3.UP*buoyancy
		force+=load
		torque+=arm.cross(load)
	# Drain only when the floor is above water. An uncovered corner of the
	# sill cannot empty a cabin whose drain holes are still submerged.
	var draining:=1.-smoothstep(.12,.41,depth)
	fill=clampf(fill+dt*(wet_sill*.115-draining*.31),0.,1.)
	var clearance: float=(pose*INTAKE).y-level
	if clearance<0.:
		_wet+=dt
		_dry=0.
		if _wet>.48: flooded=true
	else:
		_wet=maxf(0.,_wet-2.*dt)
		if clearance>.09:
			_dry+=dt
			if _dry>1.25: flooded=false
		else:
			_dry=0.

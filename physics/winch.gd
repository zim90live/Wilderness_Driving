extends RefCounted
## Compliant single-line recovery. Pull is applied at the fairlead, not the CG.
const MOUNT:=Vector3(0.,-.19,-2.405)
const RATED:=42000.
const MAX_REACH:=30.
const FREE_SPEED:=.204
var attached:=false
var target:=Vector3.ZERO
var length_m:=0.
var pull:=0.
var speed:=0.
var distance:=0.

func attach(pose: Transform3D,anchor: Vector3) -> bool:
	var start:=pose*MOUNT
	var gap:=anchor-start
	if gap.length()>MAX_REACH or gap.length()<1.75 or -pose.basis.z.dot(gap.normalized())<.38:
		return false
	target=anchor
	length_m=gap.length()
	distance=length_m
	pull=0.
	speed=0.
	attached=true
	return true

func detach() -> void:
	attached=false
	pull=0.
	speed=0.

func tension(dt: float,pose: Transform3D,velocity: Vector3,angular: Vector3) -> Vector3:
	if not attached:
		return Vector3.ZERO
	var arm:=pose.basis*MOUNT
	var cable:=target-pose.origin-arm
	distance=cable.length()
	var direction:=cable.normalized()
	if distance<1.3 or distance>MAX_REACH+.4 or direction.dot(pose.basis.z)>-.08 or velocity.length()>3.4:
		detach()
		return Vector3.ZERO
	# Load-dependent drum speed and synthetic rope strain. Release slack
	# when the tyres outrun the drum. The line can never exert a push.
	speed=FREE_SPEED*clampf(1.-pull/RATED,.0,1.)**1.5
	length_m=maxf(1.15,length_m-speed*dt)
	var stretch:=distance-length_m
	var rate:=-direction.dot(velocity+angular.cross(arm))
	var stiffness:=minf(115000.,1450000./maxf(1.,length_m))
	var tension_n:=stiffness*stretch+rate*12600.
	if stretch<0.: tension_n=0.
	pull=clampf(tension_n,0.,RATED)
	if tension_n>RATED*1.28:
		length_m=maxf(length_m,distance-RATED/stiffness)
	return direction*pull

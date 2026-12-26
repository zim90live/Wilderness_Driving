extends RefCounted
## A relative virtual stick. A fresh drag has a fresh centre. Both axes
## unwind immediately at travel limits, independently of the OS cursor.
enum {OFF, STEER, BOTH}
const LABELS:=["关闭","仅转向","转向和踏板"]
const SWEEP:=Vector2(228.,156.)
const NEUTRAL:=Vector2(5.,19.)
var mode:=STEER:
	set(value):
		if mode!=value:clear()
		mode=clampi(value,OFF,BOTH)
var active:=false
var offset:=Vector2.ZERO
var axes:=Vector2.ZERO # right, throttle (negative is brake)

func clear()->void:
	active=false
	offset=Vector2.ZERO
	axes=Vector2.ZERO

func begin()->void:
	clear()
	active=mode!=OFF

func travel(delta:Vector2)->void:
	if not active or not delta.is_finite():return
	offset=(offset+delta).clamp(-SWEEP,SWEEP)
	if mode==STEER:offset.y=0.
	var u:=((offset.abs()-NEUTRAL)/(SWEEP-NEUTRAL)).clamp(Vector2.ZERO,Vector2.ONE)
	axes.x=signf(offset.x)*lerpf(u.x,u.x*u.x,.49)
	axes.y=-signf(offset.y)*lerpf(u.y,u.y*u.y,.42 if offset.y<0. else .16)

func resolve(steer:float,gas:float,stop:float)->Vector3:
	# Using a key or trigger cancels the held axis, so releasing it does
	# not uncover stale throttle or an earlier steering position.
	if active:
		if steer!=0.:
			offset.x=0.
			axes.x=0.
		else:steer=axes.x
		if gas>0. or stop>0.:
			offset.y=0.
			axes.y=0.
		else:
			gas=maxf(0.,axes.y)
			stop=maxf(0.,-axes.y)
	return Vector3(steer,gas,stop)

extends RefCounted
## Timing line between the rendered marker posts. An oriented segment
## crossing is interpolated within the current physics tick.
const REGULAR:=3.77
const FINISH:=4.73
var center:Vector2
var along:Vector2
var across:Vector2
var half_span:float

func _init(pose:Transform3D,finish:=false) -> void:
	center=Vector2(pose.origin.x,pose.origin.z)
	var rot:=Basis(Vector3.UP,pose.basis.get_euler().y)
	along=Vector2(-rot.z.x,-rot.z.z)
	across=Vector2(rot.x.x,rot.x.z)
	half_span=FINISH if finish else REGULAR

func fraction(start:Vector2,end:Vector2) -> float:
	var a:=(start-center).dot(along)
	var b:=(end-center).dot(along)
	if a>0. or b<0. or b-a<.000001:return -1.
	var t:=-a/(b-a)
	if absf((start.lerp(end,t)-center).dot(across))>half_span:return -1.
	return t

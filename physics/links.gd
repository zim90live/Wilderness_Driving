extends RefCounted
## Transverse suspension geometry. All pins specified relative to the
## wheel centre at static ride height, looking from behind the vehicle.
## Sign + is outwards on the right. Angles in radians, distances in m.
# Lower and upper outboard ball-joint offsets (out, up).
const LOWER:=Vector2(-.133,-.119)
const UPPER:=Vector2(-.148,.157)
# Inboard pivot relative to its own outboard joint.
const IN_LOW:=Vector2(-.493,.029)
const IN_HIGH:=Vector2(-.474,.014)
const LOW_SQ:=.493*.493+.029*.029
const HIGH_SQ:=.474*.474+.014*.014
var shift:=.0
var roll:=.0
# Derivatives wrt same-side bump on front or right-minus-left
# bump on the beam. roll_rate has units rad/m.
var shift_rate:=.0
var roll_rate:=.0

func front(q:float,side:float)->void:
	# For each angle, find the hub x from each fixed arm length
	# independently. At the actual angle both x positions coincide.
	var angle:=q*(.1048+q*.12)
	var x:=0.
	for i in 2:
		var s:=sin(angle)
		var c:=cos(angle)
		var ax:=LOWER.x*c-LOWER.y*s
		var ay:=LOWER.x*s+LOWER.y*c
		var bx:=UPPER.x*c-UPPER.y*s
		var by:=UPPER.x*s+UPPER.y*c
		var dy:=q+(ay-LOWER.y)-IN_LOW.y
		var ey:=q+(by-UPPER.y)-IN_HIGH.y
		var dx:=sqrt(LOW_SQ-dy*dy)
		var ex:=sqrt(HIGH_SQ-ey*ey)
		x=dx+IN_LOW.x+(LOWER.x-ax)
		var upper_x:=ex+IN_HIGH.x+(UPPER.x-bx)
		var lower_slope:=-dy/dx
		var upper_slope:=-ey/ex
		var lower_d:=lower_slope*ax+ay
		var upper_d:=upper_slope*bx+by
		angle-=(x-upper_x)/(lower_d-upper_d)
		if i==1:
			roll_rate=(upper_slope-lower_slope)/(lower_d-upper_d)
			shift_rate=side*(lower_slope+lower_d*roll_rate)
			roll_rate*=side
	roll=angle*side
	shift=x*side

func rear(delta:float,track:float,side:float)->void:
	# Fixed beam length. On a cross-axle obstacle the projected track
	# narrows and both wheel planes roll through the same angle.
	var span:=sqrt(track*track-delta*delta)
	roll=asin(delta/track)
	shift=.5*side*(span-track)
	roll_rate=1./span
	shift_rate=-.5*side*delta/span

func centre(mount:Vector3,travel:float)->Vector3:
	return mount+Vector3(shift,travel,0.)

func basis(steer:float)->Basis:
	return Basis(Vector3.BACK,roll)*Basis(Vector3.UP,steer)

func pin(offset:Vector2,side:float)->Vector3:
	return Basis(Vector3.BACK,roll)*Vector3(side*offset.x,offset.y,0.)

func velocity_map(frame:Basis,lever:Vector3)->Vector3:
	# Add to vertical wheel motion. Its dot product with contact force
	# gives the matching contribution to generalised suspension load.
	return frame.x*shift_rate+frame.z.cross(lever)*roll_rate


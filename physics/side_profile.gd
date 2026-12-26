extends RefCounted
## Shoulder fitted to the cross-section of our mesh. Local x rolls forwards,
## q lies outside the nominal tread band. The crown and shoulder meet with
## zero slope change. Beyond the rounded region the sidewall is near vertical.
const WIDTH:=.034
const SLOPE:=7.25
var x:=0.
var q:=0.
var fall:=0.
var gradient:=0.

func _drop(y:float)->float:
	if y>=WIDTH:return SLOPE*(y-WIDTH*.5)
	var t:=y/WIDTH
	# Integral of smoothstep: a continuous slope at both ends.
	return SLOPE*WIDTH*t*t*t*(1.-t*.5)

func solve(d:float,a:float,b:float,radius:float)->void:
	# The contact point on a straight edge minimises the height loss
	# R-sqrt(R²-x²)+drop(q) subject to d=a*x+b*q. The two projected
	# gradients are equal at that minimum. Only called for side contacts.
	if d<=0.:
		x=0.
		q=0.
		fall=0.
		gradient=0.
		return
	if a<.0001:
		x=0.
		q=d/b
	else:
		var maximum:=a*SLOPE
		var edge_x:=radius*maximum/sqrt(b*b+maximum*maximum)
		if d>=a*edge_x+b*WIDTH:
			x=edge_x
			q=(d-a*x)/b
		else:
			# x(slope) is monotone. Bisect in shoulder width, which
			# remains well conditioned for a curb parallel to the wheel.
			var low:=0.
			var high:=minf(WIDTH,d/b)
			for i in 12:
				q=.5*(low+high)
				var slope:=maximum*smoothstep(0.,WIDTH,q)
				x=radius*slope/sqrt(b*b+slope*slope)
				if a*x+b*q<d:low=q
				else:high=q
	fall=radius-sqrt(maxf(0.,radius*radius-x*x))+_drop(q)
	gradient=SLOPE*smoothstep(0.,WIDTH,q)/b

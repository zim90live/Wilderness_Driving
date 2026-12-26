extends RefCounted
## Plastic settlement under the contact patch. Same half-metre grid as the heightfield.
## Ruts persist for a run, and are cleared only by choosing a new start / new run.
const Ground = preload("res://physics/ground.gd")
const LIMIT := .134
const N := 1281
var depth := Image.create(N,N,false,Image.FORMAT_RF)
var dirty := true
var deepest := 0.0

func reset() -> void:
	depth.fill(Color.BLACK)
	deepest=0.0
	dirty=true

func sample(p: Vector3) -> Vector3:
	# (d depth/dx, depth, d depth/dz). Positive gradients point downhill.
	var x := clampf(p.x*2+640.,1.,1278.999)
	var z := clampf(p.z*2+640.,1.,1278.999)
	var i := int(x)
	var j := int(z)
	x-=i
	z-=j
	var a := depth.get_pixel(i,j).r
	var b := depth.get_pixel(i+1,j).r
	var c := depth.get_pixel(i,j+1).r
	var d := depth.get_pixel(i+1,j+1).r
	if a+b+c+d<.000001:
		return Vector3.ZERO
	# Centre differences interpolate continuously across cell boundaries.
	# A wheel resting on the symmetric bottom of a rut must not steer itself.
	var left := lerpf(depth.get_pixel(i-1,j).r,depth.get_pixel(i-1,j+1).r,z)
	var right := lerpf(depth.get_pixel(i+2,j).r,depth.get_pixel(i+2,j+1).r,z)
	var back := lerpf(depth.get_pixel(i,j-1).r,depth.get_pixel(i+1,j-1).r,x)
	var front := lerpf(depth.get_pixel(i,j+2).r,depth.get_pixel(i+1,j+2).r,x)
	var dx := lerpf(lerpf(b,d,z)-left,right-lerpf(a,c,z),x)
	var dz := lerpf(lerpf(c,d,x)-back,front-lerpf(a,b,x),z)
	return Vector3(dx,lerpf(lerpf(a,b,x),lerpf(c,d,x),z),dz)

func deform(p: Vector3,material: int,pressure: float,load_n: float,advance: float,sliding: float,dt: float) -> void:
	if material!=Ground.MUD and material!=Ground.SAND: return
	if load_n<300.: return
	var x := p.x*2+640.
	var z := p.z*2+640.
	var a := roundi(x)
	var b := roundi(z)
	if a<=0 or a>=N-1 or b<=0 or b>=N-1: return
	var softness := 1.0 if material==Ground.MUD else .69
	var stress := clampf(load_n/5300.,0.,1.88)*pressure
	# Compaction is proportional to load and distance. A spinning tyre excavates
	# faster than a wheel rolling freely, even if the body isn't moving.
	var rate := (.026 + minf(advance,16.)*.196 + minf(sliding,15.)*.69)*dt*stress
	var limit := LIMIT*softness*clampf(.24+sliding*.122+stress*.085,.21,1.)
	for j in range(b-1,b+2):
		for i in range(a-1,a+2):
			var old := depth.get_pixel(i,j).r
			if old>=limit: continue
			var weight := exp(-2.68*((x-i)*(x-i)+(z-j)*(z-j)))
			var value := lerpf(old,limit,minf(1.,weight*rate))
			if value-old<.0000001: continue
			depth.set_pixel(i,j,Color(value,0.,0.))
			deepest=maxf(deepest,value)
			dirty=true

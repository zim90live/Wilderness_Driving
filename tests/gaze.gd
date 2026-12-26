extends SceneTree
## Deterministic cab bench. A fixed steering input, lateral acceleration,
## angular response and a moving seat rig use the same physics-step input
## as the driver. No engine window or user input needed.
const Rig=preload("res://vehicle/head_rig.gd")
const STEP:=1./120.
var rig:=Rig.new()
var tests:=0
var failed:=0

func check(ok:bool,label:String)->void:
	tests+=1
	if not ok:
		failed+=1
		printerr("FAIL ",label)

func _initialize()->void:
	var neutral:=Transform3D.IDENTITY
	for j in 300:rig.advance(STEP,neutral,Vector3.ZERO,Vector3.ZERO,.53,2.82,true)
	check(rig.offset.length()==0. and rig.rotation.length()==0.,"no synthetic motion at rest")
	for i in 360:rig.advance(STEP,neutral,Vector3(.0,0.,-5.*STEP*i),Vector3.ZERO,0.,2.82,true)
	check(rig.offset.z>.015 and rig.offset.z<.020 and rig.rotation.x>.003,"acceleration loads seat")
	for i in 240:rig.advance(STEP,neutral,Vector3(.0,0.,-15.+6.*STEP*i),Vector3.ZERO,0.,2.82,true)
	check(rig.offset.z<-.019 and rig.offset.z>-.023 and rig.rotation.x<-.004,"braking unloads seat")
	check(rig.eye(Rig.FIXED,1.)==Vector3.ZERO and rig.angles(Rig.FIXED,1.,0.)==Vector3.ZERO,"fixed mount")
	var ideal:=-6./(Rig.RATE.z*Rig.RATE.z)
	print("braking deflection %.3f mm theoretical %.3f mm"%[rig.offset.z*1000.,ideal*1000.])
	check(absf(rig.offset.z-ideal)<.00001,"static solution")
	rig.advance(STEP,Transform3D(Basis.IDENTITY,Vector3(100,40,0)),Vector3.ZERO,Vector3.ZERO,0.,2.82,true)
	check(rig.offset==Vector3.ZERO and rig.rotation==Vector3.ZERO,"discontinuous respawn")
	for direction in [-1.,1.]:
		rig.reset()
		for i in 300:
			rig.advance(STEP,neutral,Vector3(0.,0.,-4.),Vector3.UP*.5*direction,.38*direction,2.82,true)
		var natural:=rig.angles(Rig.NATURAL,1.,0.).y
		var bend:=rig.angles(Rig.BEND,1.,0.).y
		print("gaze %.2f° natural, %.2f° bend"%[rad_to_deg(natural),rad_to_deg(bend)])
		check(direction*natural>.075 and direction*bend>.18 and absf(bend)<.25,"look into turn")
		check(rig.angles(Rig.BEND,.6,.5).y==0. and rig.angles(Rig.STEADY,1.,0.).y==0.,"manual orbit priority")
		for i in 210:
			rig.advance(STEP,neutral,Vector3(4.*direction,0.,-9.),Vector3.ZERO,.35*direction,2.82,true)
		check(rig.rotation.y*direction<-.12,"respect actual velocity in slide")
		for i in 180:rig.advance(STEP,neutral,Vector3(0.,0.,2.8),Vector3.ZERO,.35*direction,2.82,false)
		check(absf(rig.rotation.y)<.0001,"no forced reverse gaze")
	for k in [1.,3.,6.,9.,13.]:
		var y:=shaker(k,Rig.NATURAL)
		var smooth:=shaker(k,Rig.STEADY)
		print("vertical rig %2d Hz, RMS natural %.3f stable %.3f"%[k,y,smooth])
		check(smooth<1.04 and smooth<y,"steady mode avoids mid-band peak")
		check(y<1.26,"bounded motion")
		if k>=9.:check(y<.82,"attenuate short bumps")
	for speed in [1.,6.,12.]:
		var r:=bank(speed)
		print("bank %2d Hz steady RMS %.3f"%[speed,r])
		check(r<.81,"limit high frequency roll")
	for signum in [-1.,1.]:
		rig.reset()
		for i in 300:
			rig.advance(STEP,Transform3D(Basis(Vector3.RIGHT,.35*signum),Vector3.ZERO),Vector3.ZERO,Vector3.ZERO,0.,2.82,true)
		check(absf(rig.rotation.x)<.025,"keep sustained climb visible")
		for i in 180:
			var pose:=Transform3D(Basis(Vector3.BACK,signum*i*.019),Vector3.ZERO)
			rig.advance(STEP,pose,Vector3(-12.,7.,-28.)*float(i%3),Vector3(.61,.34,2.4),.45,2.82,true)
			if not rig.rotation.is_finite() or not rig.offset.is_finite():check(false,"inversion overflow")
			if absf(rig.offset.y)>.0361 or absf(rig.offset.z)>.0511 or absf(rig.offset.x)>.0421:check(false,"travel range")
		rig.reset()
		check(rig.offset==Vector3.ZERO and rig.angles(Rig.NATURAL,.34,0.)==Vector3.ZERO,"clear previous frame")
	print("gaze %d cases, %d failed"%[tests,failed])
	quit(1 if failed else 0)

func shaker(freq:float,mode:int)->float:
	rig.reset()
	var base:=0.
	var actual:=0.
	for i in 600:
		var w:=freq*TAU
		var phase:=w*STEP*i
		var y:=.004*sin(phase)
		var pose:=Transform3D(Basis.IDENTITY,Vector3.UP*y)
		var v:=Vector3.UP*(.004*w*cos(phase))
		rig.advance(STEP,pose,v,Vector3.ZERO,0.,2.82,true)
		if i>=240:
			actual+=(y+rig.eye(mode,1.).y)**2
			base+=y*y
	return sqrt(actual/base)

func bank(freq:float)->float:
	rig.reset()
	var base:=0.
	var actual:=0.
	for i in 600:
		var w:=freq*TAU
		var phase:=w*STEP*i
		var angle:=.012*sin(phase)
		var pose:=Transform3D(Basis(Vector3.BACK,angle),Vector3.ZERO)
		rig.advance(STEP,pose,Vector3.ZERO,Vector3.BACK*.012*w*cos(phase),0.,2.82,true)
		if i>=240:
			actual+=(angle+rig.angles(Rig.STEADY,1.,0.).z)**2
			base+=angle*angle
	return sqrt(actual/base)


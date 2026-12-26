extends SceneTree
## Central support and offset tests. Only the narrow rock lies under the
## housing. Tyres run on a separate flat surface. Gravity is always enabled.
const Truck=preload("res://physics/truck.gd")
const Ground=preload("res://physics/ground.gd")
const CASES:=[
	[.0,.16],[.0,.24],[.0,.25],[.0,.26],[.0,.27],[.0,.28],[.0,.31],[.0,.37],
	[-.447,.33],[.447,.33],[-.447,.356],[.447,.356],[-.447,.399],[.447,.399],
	[-.447,.49],[.447,.49],[.0,.51],[.0,.25]
]
var car:=Truck.new()
var block:=StaticBody3D.new()
var index:=-1
var tick:=0
var sump:=0.
var pmin:=0.
var pmax:=0.
var rear:=0.
var weight:=0.
var offset:=0.
var depth:=0.
var peak:=0.
var jitter:=0.
var y1:=0.
var y2:=0.
var errors:=0
var checks:=0
var samples:=0
var records:=PackedFloat32Array()
var t_start:=0
var awake:=false

func box(body:StaticBody3D,extent:Vector3,pos:Vector3)->void:
	var node:=CollisionShape3D.new()
	var shape:=BoxShape3D.new()
	shape.size=extent
	node.shape=shape
	node.position=pos
	body.add_child(node)

func _initialize()->void:
	var floor_body:=StaticBody3D.new()
	box(floor_body,Vector3(18,1,35),Vector3.DOWN*.5)
	root.add_child(floor_body)
	box(block,Vector3(.143,.61,.197),Vector3.DOWN*.305)
	root.add_child(block)
	car.terrain=func(_p:Vector3)->int:return Ground.ROAD
	root.add_child(car)
	call_deferred("next")

func check(ok:bool,caption:String)->void:
	checks+=1
	if not ok:
		printerr("FAIL ",index," ",caption)
		errors+=1

func next()->void:
	index+=1
	if index>=CASES.size():
		check(records[3]>records[2]+600. and records[4]>records[3]+600.,"progressive transfer")
		check(absf(records[5]-records[7])<100.,"rear mass fully on rock")
		for i in [8,10,12,14]:
			check(absf(records[i]-records[i+1])<35.,"mirror load")
		check(records[-1]<1.,"recover clears contact")
		print("axle %d cases, %d failed"%[checks,errors])
		quit(1 if errors else 0)
		return
	var x:float=CASES[index][0]
	var h:float=CASES[index][1]
	block.position=Vector3(x,h,car.wheels[2].mount.z)
	var lift:=maxf(.048,h-.235)
	car.recover(Transform3D(Basis.IDENTITY,Vector3.UP*(Truck.CG_HEIGHT+lift)))
	car.handbrake=true
	tick=0
	samples=0
	depth=0.
	sump=0.
	rear=0.
	weight=0.
	offset=0.
	pmin=INF
	pmax=-INF
	peak=0.
	jitter=0.
	y1=0.
	y2=0.
	awake=true

func _physics_process(_dt:float)->bool:
	if not awake:return false
	tick+=1
	var axle:=car.axle
	peak=maxf(peak,axle.load_n)
	if tick>319:
		depth=maxf(depth,axle.depth)
		samples+=1
		jitter=maxf(jitter,maxf(absf(car.wheels[2].travel_speed),absf(car.wheels[3].travel_speed)))
		weight+=axle.force.y
		for wheel in car.wheels:weight+=wheel.force.y
		sump+=axle.force.y
		pmin=minf(pmin,axle.force.y)
		pmax=maxf(pmax,axle.force.y)
		offset+=car.wheels[2].load_n-car.wheels[3].load_n
		rear+=car.wheels[2].load_n+car.wheels[3].load_n
		y1+=(car.transform*(car.wheels[2].mount+Vector3.UP*car.wheels[2].travel)).y
		y2+=(car.transform*(car.wheels[3].mount+Vector3.UP*car.wheels[3].travel)).y
	if tick<440:return false
	awake=false
	var x:float=CASES[index][0]
	var h:float=CASES[index][1]
	var load_n:=sump/samples
	records.append(load_n)
	var clearance:=Truck.Wheel.RADIUS-car.wheels[2].preload_n/Truck.Wheel.TYRE_K-Truck.Wheel.UNSPRUNG*9.81/Truck.Wheel.TYRE_K
	clearance-=Truck.Axle.DIFF if x==0. else Truck.Axle.TUBE
	var error:=weight/samples-Truck.MASS*9.81
	print("rock %02d x%+.3f h%.3f contact %d peak %.0f N settled %.0f span %.0f rear %.0f L-R %+.0f net %+.1f N gap %.1f mm speed %.3f hubs %.3f %.3f"%[index,x,h,axle.section,peak,load_n,pmax-pmin,rear/samples,offset/samples,error,depth*1e3,jitter,y1/samples,y2/samples])
	check(absf(error)<135.,"static balance")
	check(jitter<.045,"settles")
	check(pmax-pmin<365.,"support is not oscillating")
	check(depth<.011,"metal deflection")
	if h<clearance-.0005:check(load_n<2.,"no contact below clearance")
	if h>clearance+.004:
		check(load_n>600.,"positive support")
		check(axle.section==(0 if x==0. else (1 if x<0. else 2)),"correct housing")
		if absf(x)>.1:
			check((y2-y1)*signf(x)>.003*samples,"near hub lift")
			check(signf(x)*offset>200.*samples,"near tyre unloads")
	if x==0.:
		check(absf(offset/samples)<52.,"centred load")
		if h>=.28:check(rear/samples<15. and car.grounded==2,"both rear tyres lift clear")
	if index==5:check(load_n>9000.,"rear axle carries the rear weight")
	call_deferred("next")
	return false

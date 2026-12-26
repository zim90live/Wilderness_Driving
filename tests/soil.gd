extends SceneTree
const Truck=preload("res://physics/truck.gd")
const Ground=preload("res://physics/ground.gd")
const Soil=preload("res://physics/soil.gd")
var car := Truck.new()
var bank := StaticBody3D.new()
var current := -1
var tick := 0
var failures := 0
var progress: Array[float]=[]
var depths: Array[float]=[]
const PRESSURES := [240.,155.,240.,155.]

func check(ok: bool,value: String) -> void:
	if not ok:
		printerr("FAIL ",value)
		failures+=1

func _initialize() -> void:
	var soil:=Soil.new()
	var p:=Vector3(0,0,-14)
	for i in 120:
		soil.deform(p,Ground.ROAD,1.,5300,0,9.,1./120.)
	check(soil.deepest==0.,"road remains rigid")
	for i in 120:
		soil.deform(p,Ground.MUD,1.,5300,0,9.,1./120.)
	var rut:=soil.sample(p)
	print("one second stationary spin ",rut)
	check(absf(rut.x)+absf(rut.z)<0.0001,"no lateral force at symmetric centre")
	check(rut.y>.11 and rut.y<=.1341,"mud yields")
	check(soil.sample(p+Vector3.RIGHT*.4).x<0.,"rut gradient")
	soil.reset()
	check(soil.sample(p).y==0.,"new run clears ruts")
	bank.rotation.x=deg_to_rad(10.)
	var col:=CollisionShape3D.new()
	var shape:=BoxShape3D.new()
	shape.size=Vector3(200,1,300)
	col.shape=shape
	col.position.y=-.5
	bank.add_child(col)
	root.add_child(bank)
	root.add_child(car)
	car.soil=soil
	car.terrain=func(_p: Vector3) -> int: return Ground.MUD
	call_deferred("_setup")

func _setup() -> void:
	current+=1
	if current==PRESSURES.size():
		check(progress[1]>progress[0]+.5,"reduced pressure improves assisted muddy climb")
		check(depths[3]<depths[2],"lower stress reduces rut depth")
		print("soil failures ",failures)
		quit(1 if failures else 0)
		return
	car.recover(Transform3D(bank.basis,bank.basis.y*.833))
	car.soil.reset()
	car.drive.mode=2
	car.drive.auto_shift=false
	car.drive.aids=current<2
	car.pressure=PRESSURES[current]/240.
	car.brake=1.
	tick=0

func _physics_process(_dt: float) -> bool:
	if current<0: return false
	tick+=1
	if tick>120:
		car.brake=0.0
		car.throttle=.75 if current<2 else 1.0
	if tick>=900:
		progress.append(-car.position.dot(bank.basis.z))
		depths.append(car.soil.deepest)
		print("mud 10° %d kPa TC=%s distance %.2f m  deepest %.1f mm  speed %.2f km/h"%[PRESSURES[current],car.drive.aids,progress[-1],depths[-1]*1000,car.speed*3.6])
		_setup()
	return false

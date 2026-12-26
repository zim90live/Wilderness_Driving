extends SceneTree
## Check immersion forces and power interruption independently of map geometry.
const Truck=preload("res://physics/truck.gd")
const Ground=preload("res://physics/ground.gd")
var car:=Truck.new()
var failures:=0

func check(value: bool,label: String) -> void:
	if not value:
		failures+=1
		printerr("FAIL ",label)
	else: print("pass ",label)

func _initialize() -> void:
	var floor_body:=StaticBody3D.new()
	var shape:=BoxShape3D.new()
	shape.size=Vector3(80,2,240)
	var col:=CollisionShape3D.new()
	col.shape=shape
	col.position.y=-1.0
	floor_body.add_child(col)
	root.add_child(floor_body)
	root.add_child(car)
	car.terrain=func(_p: Vector3) -> int: return Ground.WATER
	call_deferred("_start")

func wait(n: int) -> void:
	for i in n: await physics_frame

func _start() -> void:
	var p:=Transform3D(Basis.IDENTITY,Vector3.UP*Truck.CG_HEIGHT)
	var w:=car.water
	var resists: Array[float]=[]
	var lifts: Array[float]=[]
	for level in [-.05,.12,.36,.65]:
		w.level=level
		w.update(1./120.,p,Vector3.FORWARD*4.,Vector3.ZERO,car.wheels)
		resists.append(w.force.z)
		lifts.append(w.lift)
	print("water levels -.05 / .12 / .36 / .65 m, drag ",resists," N, lift ",lifts," N")
	check(resists[0]==0. and lifts[0]==0.,"dry")
	check(resists[1]>0. and resists[2]>resists[1] and resists[3]>resists[2],"drag increases with immersion")
	check(lifts[3]>lifts[2] and lifts[2]>lifts[1] and lifts[1]>0.,"buoyancy increases")
	w.level=.36
	w.update(1./120.,p,Vector3.FORWARD*8.,Vector3.ZERO,car.wheels)
	check(absf(w.force.z/resists[2]-4.)<.01 and absf(w.torque.y)<.1,"speed squared, straight entry")
	w.update(1./120.,p,Vector3.RIGHT*4.,Vector3.ZERO,car.wheels)
	check(-w.force.x>resists[2],"broadside resistance")
	p.basis=Basis(Vector3.FORWARD,.18)
	w.update(1./120.,p,Vector3.FORWARD*4.,Vector3.ZERO,car.wheels)
	var yaw:=w.torque.y
	p.basis=Basis(Vector3.FORWARD,-.18)
	w.update(1./120.,p,Vector3.FORWARD*4.,Vector3.ZERO,car.wheels)
	check(yaw*w.torque.y<0. and absf(yaw)>80.,"uneven entry yaws towards deeper side")
	p.basis=Basis.IDENTITY
	car.recover(p)
	car.brake=1.
	await wait(360)
	var load:=0.
	for wheel in car.wheels: load+=wheel.load_n
	check(absf(load+w.lift-Truck.MASS*9.81)<110. and load<Truck.MASS*9.81-.8e3,"wheel loads reflect buoyancy")
	car.brake=0.
	car.throttle=1.
	await wait(480)
	print("shallow %.1f km/h lift %.2f kN"%[car.speed*3.6,w.lift*.001])
	check(car.speed>4.0 and not w.flooded and car.grounded==4,"powered ford")
	# Static water plane at the intake. Ignore splashes, but prolonged
	# immersion of the actual snorkel inlet stops the engine.
	w.level=1.48
	for i in 120: w.update(1./120.,p,Vector3.ZERO,Vector3.ZERO,car.wheels)
	check(not w.flooded,"roof-height snorkel remains clear above bonnet height")
	w.level=2.03
	for i in 20: w.update(1./120.,p,Vector3.ZERO,Vector3.ZERO,car.wheels)
	check(not w.flooded,"short splash does not cut the engine")
	car.recover(p)
	w.level=2.23
	car.throttle=.65
	var afloat:=false
	for i in 2400:
		await physics_frame
		if car.grounded==0 and w.lift>12000.: afloat=true
	print("deep %.1f km/h lift %.2f kN fill %.2f height %.2f rpm %.1f"%[car.speed*3.6,w.lift*.001,w.fill,car.position.y,car.drive.rpm])
	check(afloat,"deep immersion briefly unloads all four wheels")
	check(w.flooded and w.fill>.96 and car.drive.rpm<20. and absf(car.drive.driveline_nm)<1.,"prolonged intake immersion cuts drive")
	car.throttle=0.
	w.level=-.15
	await wait(60)
	check(w.flooded,"restart is delayed")
	await wait(480)
	check(not w.flooded and car.drive.rpm>750. and w.fill==0.,"drain and restart")
	car.recover(p)
	check(w.force==Vector3.ZERO and w.lift==0. and not w.flooded,"reset")
	print("ford failures ",failures)
	quit(1 if failures else 0)

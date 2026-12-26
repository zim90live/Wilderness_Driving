extends SceneTree
## Reproduce controlled grade starts, descents and obstacle clearances with no
## body position or velocity changes after spawn. All inputs go through Driver.
const Truck=preload("res://physics/truck.gd")
const Ground=preload("res://physics/ground.gd")
const Driver=preload("res://vehicle/driver.gd")
var bank:=StaticBody3D.new()
var step: StaticBody3D
var car:=Truck.new()
var driver:=Driver.new()
var cases:=["up4l","up4h","restart","down4l","down4h","downcoast","downrev","ledge","kerb","stair","stagger","backstep","diagonal","dropoff","loose","tuck"]
var test: String
var index:=-1
var ticks:=0
var lo:=99.
var hi:=-99.
var setback:=0.
var max_load:=0.
var max_roll:=0.
var error:=0.
var max_jerk:=0.
var fails:=0
var mat:=Ground.GRAVEL
var heights:=0.
var verbose:=false
var _reference:=0.
var _max_diff:=0.
var axle_gap:=Vector2.ZERO
var contact_step:=Vector2.ZERO
var rim_height:=Vector2.ZERO
var shock:=0.

func box(body: StaticBody3D, at: Vector3, size_m: Vector3) -> void:
	var col:=CollisionShape3D.new()
	var shape:=BoxShape3D.new()
	shape.size=size_m
	col.shape=shape
	col.position=at
	body.add_child(col)

func _initialize() -> void:
	box(bank,Vector3(0,-1,0),Vector3(600,2,600))
	root.add_child(bank)
	root.add_child(car)
	car.terrain=func(_p: Vector3) -> int: return mat
	if not OS.get_cmdline_user_args().is_empty():
		cases.assign(OS.get_cmdline_user_args())
		verbose=true
	call_deferred("_next")

func _next() -> void:
	if step:
		step.queue_free()
		step=null
	index+=1
	if index==cases.size():
		print("technical %d cases, %d failed"%[index,fails])
		quit(1 if fails else 0)
		return
	test=cases[index]
	ticks=0
	lo=99.
	hi=-99.
	setback=0.
	max_load=0.
	max_roll=0.
	error=0.
	max_jerk=0.
	heights=0.
	_reference=0.
	_max_diff=0.
	axle_gap=Vector2.ZERO
	contact_step=Vector2.ZERO
	rim_height=Vector2.ZERO
	shock=0.
	bank.rotation=Vector3.ZERO
	mat=Ground.GRAVEL
	driver.reset()
	car.drive.mode=1 if test in ["up4h","down4h","downcoast"] else 2
	driver.crawl=not test in ["downcoast","up4h","tuck","restart"]
	car.drive.front_locked=test in ["stair","stagger","ledge","backstep","diagonal","dropoff"]
	car.drive.rear_locked=car.drive.front_locked
	car.drive.auto_shift=false
	if test.begins_with("up") or test in ["restart","downrev"]:
		bank.rotation.x=deg_to_rad(22.)
	elif test.begins_with("down"):
		bank.rotation.x=deg_to_rad(-22.)
	elif test in ["ledge","kerb","stair","stagger","backstep","diagonal","dropoff"]:
		step=StaticBody3D.new()
		step.set_meta(&"rock",true)
		var h:=.12 if test=="kerb" else .205
		for i in (3 if test=="stair" else 1):
			for side in [-1.,1.]:
				var z: float=-15.-i*3.4+(.7*side if test=="stagger" else 0.)
				box(step,Vector3(side*1.55,h*(.5+i),z),Vector3(3.1,h,20.))
		if test=="backstep": step.rotation.y=PI
		if test=="diagonal":
			step.rotation.y=deg_to_rad(29.)
			step.position=Vector3(0,0,-5.)-step.basis*Vector3(0,0,-5.)
			for child in step.get_children():
				child.position.x*=6.
				child.shape.size.x*=6.
		if test=="dropoff": step.position.z=20.
		root.add_child(step)
	elif test=="loose":
		mat=Ground.MUD
		bank.rotation.x=deg_to_rad(8.)
	elif test=="tuck":
		mat=Ground.ROAD
	car.recover(Transform3D(bank.basis,bank.basis.y*(.995 if test=="dropoff" else .79)))

func check(ok: bool,what: String) -> void:
	if not ok:
		printerr("FAIL ",test," ",what)
		fails+=1

func _physics_process(dt: float) -> bool:
	if index<0 or index>=cases.size(): return false
	ticks+=1
	var t:=ticks/120.-1.0
	var point:=bank.basis.inverse()*car.position
	var backwards:=test in ["downrev","backstep"]
	var v:=car.speed*3.6*(-1. if backwards else 1.)
	var dist:=point.z if backwards else -point.z
	var gas:=1.
	var brake:=0.
	var duration:=8.5
	if t<0:
		driver.apply_pedals(car,dt,0.,0.)
		_reference=dist
		return false
	if test.begins_with("down"):
		if backwards:
			gas=0.
			brake=1. if t<1.5 else 0.
		else:
			gas=1. if t<1. else 0.
		if t<.15: brake=0.
	elif test=="restart":
		if t>=2. and t<4.2:
			gas=0.
			brake=1. if t<3.87 else 0.
			if t<3.8: _reference=dist
	elif test in ["kerb","ledge","stagger","stair","backstep","diagonal","dropoff"]:
		duration=13.
		if test=="backstep":
			gas=0.
			brake=1.
	elif test=="tuck":
		gas=.3
		car.steering=1. if t>=.8 else 0.
	driver.apply_pedals(car,dt,gas,brake)
	if t>=5.:
		lo=minf(lo,v)
		hi=maxf(hi,v)
	if test!="tuck": setback=maxf(setback,_reference-dist)
	for w in car.wheels: max_load=maxf(max_load,w.load_n)
	error=maxf(error,absf(point.x))
	max_roll=maxf(max_roll,absf(rad_to_deg(car.rotation.z)))
	heights=maxf(heights,point.y)
	max_jerk=maxf(max_jerk,absf(car.g_force.y))
	for i in 2:
		var left:=car.wheels[2*i]
		var right:=car.wheels[2*i+1]
		axle_gap[i]=maxf(axle_gap[i],absf(left.travel-right.travel))
		rim_height[i]=maxf(rim_height[i],absf((car.basis*(left.mount-right.mount+Vector3.UP*(left.travel-right.travel))).y))
		if left.load_n>400. and right.load_n>400.:
			contact_step[i]=maxf(contact_step[i],absf(left.contact.y-right.contact.y))
	_max_diff=axle_gap.x
	shock=maxf(shock,car.max_travel_speed)
	if verbose and ticks%30==0:
		print("%.2f %.2fkm/h %.2fm y%.2f grip %d rpm %d load %.2f brake %.2f slip %.2f travel %.2f force %.2f"%[t,v,dist,point.y,car.grounded,car.drive.rpm,car.drive.engine_load,car.brake,car.wheels[0].slip,car.wheels[0].travel,car.wheels[0].load_n*.001])
	if t>=duration:
		print("%-10s %.2f..%.2f km/h progress %.2fm roll %.1f deg off %.2fm rollback %.3fm g %.2f height %.2fm load %.1f kN articulation %.3fm"%[test,lo,hi,dist,max_roll,error,setback,max_jerk,heights,max_load*.001,_max_diff])
		check(point.is_finite() and car.basis.y.y>.45,"stable")
		match test:
			"up4l","up4h","restart","loose":
				check(setback<.07 and dist>4,"hill start")
				if test in ["up4l","loose"]:
					check(lo>5. and hi<5.9 and hi-lo<.6,"smooth uphill crawl")
			"down4h","down4l","downrev":
				var target:=9. if test=="down4h" else 5.4
				check(lo>target-.62 and hi<target+.62 and hi-lo<.5,"descent speed")
			"ledge","kerb","stair","stagger","backstep","diagonal","dropoff":
				check(dist>15.5 and max_jerk<1.5 and max_load<44000,"clear step under power")
				if test=="stagger": print("axle travel ",axle_gap," contact ",contact_step," hub displacement ",rim_height," shock ",shock)
				if test=="stagger":
					# Wheel contact, wheel centre, and travel relative to the
					# rolling chassis are three different height measurements.
					for axis in 2:
						check(absf(contact_step[axis]-.205)<.004,"both axles track full step")
						check(rim_height[axis]>.18 and rim_height[axis]<.219,"hub follows lip")
						check(axle_gap[axis]>.095 and axle_gap[axis]<.161,"independent articulation")
					check(max_roll>3. and max_roll<6. and error<.5 and shock<2.3,"staggered body response")
				if test in ["ledge","stair","stagger","kerb"]:
					check(max_load<19200. and max_jerk<.42,"continuous round tyre on lip")
				if test in ["backstep","diagonal"]:
					check(heights>.935 and error<.48 and max_load<20000.,"reverse and oblique steps")
				if test=="dropoff": check(point.y<.80 and max_load<20000.,"controlled drop")
				if test=="stair": check(heights>1.32,"climb three risers")
			"tuck":
				check(error>5. and max_roll<7.,"tight circle")
			"downcoast":
				check(hi>13.,"coast")
			_:check(false,"unknown")
		_next()
	return false

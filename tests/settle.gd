extends SceneTree
## Tyre footprint plastic return and static scrub after a landing.
const Truck=preload("res://physics/truck.gd")
var c:=Truck.new()
var failed:=0
var cases:=0

func check(ok:bool,what:String)->void:
	cases+=1
	if not ok:
		printerr("FAIL ",what)
		failed+=1

func _initialize()->void:call_deferred("start")

func start()->void:
	var floor_body:=StaticBody3D.new()
	var shape:=BoxShape3D.new()
	var block:=CollisionShape3D.new()
	shape.size=Vector3(70.,2.,70.)
	block.shape=shape
	block.position.y=-1.
	floor_body.add_child(block)
	root.add_child(floor_body)
	root.add_child(c)
	await physics_frame
	for h:float in [.025,.065,.12,.22,.3,.45,.5,.725,.98,1.18,1.325,1.39]:
		c.recover(Transform3D(Basis.IDENTITY,Vector3.UP*(Truck.CG_HEIGHT+h)))
		c.brake=1.
		var worst:=0.
		var offset:=0.
		var weight:=0.
		var shear:=0.
		var delta:=0.
		for i in 600:
			await physics_frame
			if i>=480:
				worst=maxf(worst,absf(c.position.y-Truck.CG_HEIGHT))
				offset=maxf(offset,absf(c.position.x))
				weight+=c.wheels[0].load_n+c.wheels[1].load_n+c.wheels[2].load_n+c.wheels[3].load_n
				shear=maxf(shear,absf(c.wheels[0].lateral_shear))
				delta=maxf(delta,absf(c.wheels[0].lateral_shear+c.wheels[1].lateral_shear))
		print("fall %.1f cm  height %.3f mm x %.4f mm preload %.1f N paired %.2f N load %.2f N"%[h*100.,worst*1000.,offset*1000.,shear,delta,weight/120.])
		check(worst<.005 and absf(c.wheels[0].travel_speed)<.007,"settled height and speed")
		check(offset<.00065 and delta<6.,"no unbalanced scrub")
		check(absf(weight/120.-Truck.MASS*9.81)<15.,"load balance")
	c.brake=0.
	c.throttle=.28
	await process_frame
	for i in 452:await physics_frame
	print("release %.2f m, %.3f N residual"%[-c.position.z,c.wheels[0].lateral_shear])
	check(-c.position.z>2. and absf(c.wheels[0].lateral_shear)<50.,"rolling refreshes contact deflection")
	c.queue_free()
	floor_body.queue_free()
	await process_frame
	print("settle %d cases, %d failed"%[cases,failed])
	quit(1 if failed else 0)


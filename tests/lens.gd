extends SceneTree
## Chase camera near-plane and clearance tests. Real static Jolt colliders.
const Car=preload("res://physics/truck.gd")
const Chase=preload("res://vehicle/camera.gd")
const Driver=preload("res://vehicle/driver.gd")
var car:=Car.new()
var chase:=Chase.new()
var failed:=0
var cases:=0
var solid:=StaticBody3D.new()
var probe:=PhysicsShapeQueryParameters3D.new()

func _initialize()->void:call_deferred("_start")
func test(ok:bool,what:String)->void:
	cases+=1
	if not ok:
		failed+=1
		printerr("FAIL ",what)

func block(size:Vector3,p:Vector3)->void:
	var b:=BoxShape3D.new()
	b.size=size
	var col:=CollisionShape3D.new()
	col.shape=b
	col.position=p
	solid.add_child(col)

func run(yaw:float,dist:=6.68)->Vector3:
	chase.reset()
	chase._return=40.
	chase.distance=dist
	chase.orbit=yaw
	chase._process(1./60.)
	return chase.global_position

func safe()->bool:
	probe.transform=Transform3D(Basis.IDENTITY,chase.global_position)
	return root.world_3d.direct_space_state.intersect_shape(probe,1).is_empty()

func _start()->void:
	car.freeze=true
	car.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(car)
	chase.car=car
	chase.driver=Driver.new()
	chase.driver.device=-1
	root.add_child(chase)
	chase.set_process(false)
	root.add_child(solid)
	var lens:=SphereShape3D.new()
	lens.radius=.089
	probe.shape=lens
	probe.collision_mask=1
	var centre:=Vector3.UP*.69
	var target:=run(0.)
	block(Vector3(.015,1.,.11),target+Vector3(.039,.0,-.034))
	block(Vector3(.17,7.,4.),Vector3(1.24,0.,0.))
	block(Vector3(7.,9.,.2),Vector3(0.,0.,-2.76))
	block(Vector3(.14,1.93,6.),Vector3(-2.31,.32,0.))
	await physics_frame
	await physics_frame
	var lens_pos:=run(0.)
	print("lens post target ",target," adjusted ",lens_pos)
	test(safe() and lens_pos.z<target.z-.12,"post just off optical axis")
	var side:=run(PI*.5)
	var rear:=run(PI)
	var edge:=run(-PI*.5)
	print("side ",side," rear ",rear," edge ",edge)
	test(side.x<1.06 and side.y>1.9,"close side wall")
	test(rear.z>-2.56 and rear.y>1.39,"wall against bumper")
	test(edge.x>-2.88 and edge.y>1.47,"low ledge")
	var seen:=0
	var closest:=999.
	var intrusions:=0
	var start:=Time.get_ticks_usec()
	for m in [4.3,6.68,11.8]:
		for j in 720:
			var p:=run(j*TAU/720.,m)
			if not safe():seen+=1
			closest=minf(closest,p.distance_to(centre))
			if absf(p.x)<1.13 and absf(p.z)<2.76 and p.y<1.56:
				intrusions+=1
	print("orbit min ",closest," through car ",intrusions," through solid ",seen," mean us ",(Time.get_ticks_usec()-start)/2160.)
	test(seen==0,"near plane clearance")
	test(intrusions==0 and closest>2.20,"outside body")
	# Move away from a barrier. The lens must not bounce out on a single
	# frame. Check real distances, including the vertical transition.
	run(PI)
	solid.position=Vector3(0.,-150.,0.)
	await physics_frame
	await physics_frame
	var step:=0.
	var prev:=chase.position
	for i in 150:
		chase._process(1./60.)
		step=maxf(step,prev.distance_to(chase.position))
		prev=chase.position
	print("release peak %.3f m at 60 fps residual %.3f"%[step,chase._shorten])
	test(step<.21 and absf(chase._shorten)<.001,"smooth release")
	car.queue_free()
	chase.queue_free()
	solid.queue_free()
	await process_frame
	print("lens %d cases, %d failed"%[cases,failed])
	quit(1 if failed else 0)

extends SceneTree
## Sweep a tyre envelope, including the rounded shoulders, from full droop to
## full bump and from lock to lock. Compare both GLB and Jolt hard surfaces.
const Truck=preload("res://physics/truck.gd")
const Body=preload("res://assets/sable/chassis.glb")
const Cabin=preload("res://assets/sable/cabin.glb")
const W=Truck.Wheel
const BANDS:=[Vector2(0.,.424),Vector2(.065,.424),Vector2(.113,.421),Vector2(.143,.401),Vector2(.152,.345)]
var car:=Truck.new()
var query:=PhysicsRayQueryParameters3D.new()
var shots:=0
var failed:=0
var checks:=0
func _initialize()->void:call_deferred("_start")
func _start()->void:
	var model:=StaticBody3D.new()
	model.collision_layer=8
	model.collision_mask=0
	root.add_child(model)
	var mesh:=Body.instantiate()
	model.add_child(mesh)
	model.add_child(Cabin.instantiate())
	for node:MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		var col:=CollisionShape3D.new()
		col.shape=node.mesh.create_trimesh_shape()
		col.transform=node.global_transform
		model.add_child(col)
	car.freeze=true
	root.add_child(car)
	await physics_frame
	await physics_frame
	for mask in [8,2]:
		query.collision_mask=mask
		for i in [0,1,2,3]:
			for bump:float in [-W.DROOP,-.111,-.052,.0,.048,.095,.126,.151,W.BUMP]:
				if i<2:_test(i,bump,bump)
				else:
					for other:float in [-W.DROOP,-.111,-.052,.0,.048,.095,.126,.151,W.BUMP]:
						_test(i,bump,other)
	print("well %d cases, %d failed (%d probes)"%[checks,failed,shots])
	car.queue_free()
	model.queue_free()
	await process_frame
	quit(1 if failed else 0)

func _test(i:int,bump:float,other:float)->void:
	var w:=car.wheels[i]
	w.travel=bump
	car.wheels[i^1].travel=other
	car.alignment()
	var hub:=w.centre()
	var worst:=.085
	var where:=Vector3.ZERO
	var steer:=0.
	var nearest:=""
	var errors:=0
	var space:=root.world_3d.direct_space_state
	var rear:=i>=2
	for angle in range(-12,13) if not rear else [0]:
		var t:=tan(Truck.Rack.LOCK*float(angle)/12.)
		var lock:=atan2(Truck.BASE*t,Truck.BASE+w.mount.x*t)
		var yaw:=w.link.basis(lock)
		for c:Vector2 in BANDS:
			for s:float in [-1.,1.]:
				if s<0. and c.x==0.:continue
				var origin:=hub+ yaw.x*(s*c.x)
				for j in 144:
					var dir:=yaw.z*cos(TAU*j/144.)+yaw.y*sin(TAU*j/144.)
					query.from=origin
					query.to=origin+dir*(c.y+.085)
					shots+=1
					var hit:=space.intersect_ray(query)
					if not hit:continue
					var gap:=origin.distance_to(hit.position)-c.y
					if gap<0:errors+=1
					if gap<worst:
						worst=gap
						where=hit.position+Vector3.UP*Truck.CG_HEIGHT
						steer=lock
						var body:CollisionObject3D=hit.collider
						nearest=body.shape_owner_get_owner(body.shape_find_owner(hit.shape)).name
	checks+=1
	if worst<.004:failed+=1
	print("well %d #%d %+.0f mm other %+.0f roll %+.1f angle %+.1f min %+.1f mm at %s %s errors %d"%[query.collision_mask,i,bump*1000.,other*1000.,rad_to_deg(w.link.roll),rad_to_deg(steer),1000.*worst,where,nearest,errors])

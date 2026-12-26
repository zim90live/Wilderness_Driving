extends SceneTree
## Sweep the route and a full orbit in the actual Jolt space. A near hit
## that shoves the eye into the passenger compartment hides the trail.
const Terrain=preload("res://world/terrain.gd")
const Props=preload("res://world/props.gd")
const Forest=preload("res://world/forest.gd")
const Car=preload("res://physics/truck.gd")
const Chase=preload("res://vehicle/camera.gd")
const Driver=preload("res://vehicle/driver.gd")
const Route=preload("res://world/route.gd")
var map:=Terrain.new()
var woods:=Forest.new()
var car:=Car.new()
var chase:=Chase.new()
var failed:=0
var cases:=0

func _initialize()->void:call_deferred("_start")
func test(ok:bool,what:String)->void:
	cases+=1
	if not ok:
		failed+=1
		printerr("FAIL ",what)
func _start()->void:
	map.render=false
	woods.render=false
	root.add_child(map)
	map.add_child(woods)
	map.add_child(Props.new())
	car.freeze=true
	car.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(car)
	chase.car=car
	chase.driver=Driver.new()
	chase.driver.device=-1
	root.add_child(chase)
	chase.set_process(false)
	await physics_frame
	await physics_frame
	print("forest ",woods.counts," deciduous ",woods.deciduous)
	test(woods.counts==Vector3i(5151,5609,255363),"placement seed")
	test(woods.anchors.size()==woods.counts.x and woods.deciduous>420,"one winch point per trunk")
	test(woods.trunk.get_faces().size()>12,"trunk mesh")
	var normals:=woods.trunk.get_faces()
	var inside:=0
	for i in range(0,normals.size(),3):
		var a:=normals[i]
		var n:=(normals[i+2]-a).cross(normals[i+1]-a)
		if n.x*a.x+n.z*a.z<=0.:inside+=1
	test(inside==0,"outward bark winding")
	for mode in 3:
		scan(mode)
	# Real reset calls between render frames. The camera must consume a
	# fresh pose even when no new physics integration has taken place.
	car.freeze=false
	car.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_INHERIT
	car.terrain=map.sample
	car.soil=map.ruts
	chase.distance=7.
	chase.set_process(true)
	var short:=0.
	var error:=0.
	for k in [9,12,30,6,25,7,18,0,49,62,12,31,5]:
		var pose:=map.gate_pose(k)
		car.recover(pose)
		chase.reset()
		for i in 6:
			await process_frame
			if i==0:continue
			error=maxf(error,(chase._anchor-Vector3.UP*.69).distance_to(car.position))
			short=maxf(short,chase._shorten)
	print("relocations max zoom %.3f m anchor error %.3f m"%[short,error])
	test(error<.45,"relocation clears distant interpolation sample")
	test(short<.42,"no spurious terrain strike on relocation")
	car.queue_free()
	map.queue_free()
	chase.queue_free()
	for i in 3:await process_frame
	print("sightline %d cases, %d failed"%[cases,failed])
	quit(1 if failed else 0)

func scan(mode:int)->void:
	var worst:=999.
	var close:=0
	var partial:=0
	var samples:=0
	var obstruction:={}
	var pos:=0
	var hit_labels:=[]
	var worst_at:=""
	var query:=PhysicsRayQueryParameters3D.new()
	query.collision_mask=1
	for i in Route.POINTS.size():
		if mode==2 and not Route.KNOTS.has(i): continue
		var p:Vector2=Route.POINTS[i]
		var ahead:Vector2=Route.POINTS[(i+2)%Route.POINTS.size()]-Route.POINTS[i-2]
		car.global_transform=map.spawn(p,ahead)
		car.reset_physics_interpolation()
		for j in (24 if mode==2 else 1):
			samples+=1
			chase.reset()
			chase._return=12.
			chase.orbit=(TAU*j/24.) if mode==2 else 0.
			chase.distance=6.68 if mode!=1 else 10.4
			chase._process(1./60.)
			var d:=chase.global_position.distance_to(chase._anchor)
			if d<chase.distance-.08:partial+=1
			if d<worst:
				worst=d
				pos=i
				worst_at=str(i,"-",j)
			if d<4.65:
				close+=1
				query.from=chase._anchor
				query.to=chase.global_position+(chase.global_position-chase._anchor).normalized()*chase._shorten
				var hit:=root.world_3d.direct_space_state.intersect_ray(query)
				if hit.is_empty():continue
				var collider:CollisionObject3D=hit.collider
				var col:CollisionShape3D=collider.shape_owner_get_owner(collider.shape_find_owner(hit.shape))
				var label:=col.shape.get_class()
				obstruction[label]=obstruction.get(label,0)+1
				if hit_labels.size()<5:hit_labels.append([i,j,label,snappedf(d,.01)])
	print("mode %d samples %d shortened %d close %d minimum %.3f at %s pos %s cause %s hits %s"%[mode,samples,partial,close,worst,worst_at,Route.POINTS[pos],obstruction,hit_labels])
	test(samples>=1500,"route covered")
	test(worst>=(3.05 if mode==2 else 4.64),"eye stays outside the body")


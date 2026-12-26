extends SceneTree
## Compare the chassis collider directly against the triangles in the Blender
## export. Coordinates here are metres above the nominal road, +Z rearwards.
const Truck=preload("res://physics/truck.gd")
const Body=preload("res://assets/sable/chassis.glb")
const Spare=preload("res://assets/sable/wheel.glb")
var model:=StaticBody3D.new()
var car:=Truck.new()
var query:=PhysicsRayQueryParameters3D.new()
var failed:=0
var checked:=0
var sizes:={}
var max_error:=0.
var measured:=0

func _initialize()->void:call_deferred("_start")
func check(ok:bool,caption:String)->void:
	checked+=1
	if not ok:
		failed+=1
		printerr("FAIL ",caption)

func use(scene:PackedScene,pose:Transform3D)->void:
	var mesh:Node3D=scene.instantiate()
	mesh.transform=pose
	model.add_child(mesh)
	for node:MeshInstance3D in mesh.find_children("*","MeshInstance3D",true,false):
		var col:=CollisionShape3D.new()
		col.shape=node.mesh.create_trimesh_shape()
		col.transform=model.global_transform.affine_inverse()*node.global_transform
		model.add_child(col)

func at(start:Vector3,direction:Vector3,layer:int)->float:
	query.from=start
	query.to=start+direction*7.
	query.collision_mask=layer
	var hit:=root.world_3d.direct_space_state.intersect_ray(query)
	if hit.is_empty():return INF
	return hit.position.dot(direction)

func sample(label:String,start:Vector3,axis:Vector3,tolerance:=.032)->void:
	var ref:=at(start,axis,8)
	var actual:=at(start,axis,2)
	var dev:=actual-ref
	measured+=1
	if is_finite(dev):max_error=maxf(max_error,absf(dev))
	print("%-22s GLB %.3f m body %.3f m  %+.0f mm"%[label,ref,actual,dev*1e3])
	check(is_finite(dev) and absf(dev)<=tolerance,label)
	sizes[label]=actual

func below(x:float,z:float,title:String,tol:=.032)->void:
	sample(title,Vector3(x,-1.,z),Vector3.UP,tol)
func nose(x:float,y:float,title:String,tol:=.035)->void:
	sample(title,Vector3(x,y,-4.),Vector3.BACK,tol)
func tail(x:float,y:float,title:String,tol:=.035)->void:
	sample(title,Vector3(x,y,4.),Vector3.FORWARD,tol)
func _start()->void:
	model.collision_layer=8
	model.collision_mask=0
	model.position.y=Truck.CG_HEIGHT
	root.add_child(model)
	use(Body,Transform3D.IDENTITY)
	use(Spare,Transform3D(Basis(Vector3.UP,-PI*.5),Vector3(-.19,1.07-Truck.CG_HEIGHT,2.493)))
	car.freeze=true
	car.position.y=Truck.CG_HEIGHT
	root.add_child(car)
	await physics_frame
	await physics_frame
	below(.0,-1.58,"engine skid")
	below(.0,-.44,"gearbox skid")
	below(.0,.81,"transfer skid")
	below(.0,1.63,"axle tunnel")
	below(.0,1.996,"fuel tank")
	below(.49,1.56,"raised rail")
	below(.562,-1.15,"inner arch")
	below(.395,-1.15,"outer plate")
	below(.479,1.94,"rear rail")
	below(.487,-1.95,"front rail")
	below(.0,-1.89,"approach ramp")
	below(.256,-2.09,"inclined guard")
	below(.0,-2.233,"front guard")
	below(.525,-2.213,"front bar")
	below(.831,-2.15,"front outer")
	below(.038,2.426,"tow receiver")
	below(.31,2.342,"rear beam")
	below(.862,2.338,"rear outer")
	below(.918,.18,"passenger slider")
	below(-.92,.34,"driver slider")
	below(.702,.381,"inner sill")
	nose(.02,.554,"winch")
	nose(.51,.569,"bumper")
	nose(.755,.611,"bumper end")
	nose(.0,.918,"grille")
	tail(.0,.461,"hitch")
	tail(.34,.559,"rear bar")
	tail(.814,.587,"rear corner")
	tail(-.25,1.141,"spare face")
	tail(.646,1.202,"tailgate",.055)
	for sign_x in [-1.,1.]:
		var side:=signf(sign_x)
		var inside:=Vector3.LEFT*side
		sample("step "+str(side),Vector3(side*2.,.478,.088),inside)
		sample("door "+str(side),Vector3(side*2.,.749,-.172),inside)
		sample("tower "+str(side),Vector3(side*2.,1.003,-1.31),inside,.032)
		sample("arch "+str(side),Vector3(side*2.,1.071,-1.31),inside,.032)
		sample("roof "+str(side),Vector3(side*2.,1.861,.611),inside)
		for z in [-1.3113,1.5087]:
			var foot:=Vector3(side*.84,-.2,z)
			var y:=at(foot,Vector3.UP,2)
			check(y>1.006,"clear wheel well at %s, found %.3f"%[foot,y])
	sample("bonnet",Vector3(.128,3.,-1.451),Vector3.DOWN)
	sample("roof case",Vector3(-.388,3.,.718),Vector3.DOWN)
	sample("roof roll",Vector3(.357,3.,.894),Vector3.DOWN)
	sample("roof front",Vector3(.147,3.,-.287),Vector3.DOWN,.068)
	print("max deviation %.1f mm on %d solid samples"%[max_error*1e3,measured])
	print("envelope %d cases, %d failed"%[checked,failed])
	car.queue_free()
	model.queue_free()
	for i in 3:await process_frame
	quit(1 if failed else 0)

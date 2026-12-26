extends SceneTree
const MAIN:=preload("res://main.tscn")
const Pilot:=preload("res://vehicle/pilot.gd")
const History:=preload("res://vehicle/history.gd")
const Truck:=preload("res://physics/truck.gd")
const Sable:=preload("res://vehicle/sable.gd")
var failed:=0
var count:=0
var previous:=[Vector3.ZERO,Vector3.ZERO]
var max_gap:=0.
var max_speed:=0.
var min_clearance:=INF
var max_stretch:=0.
var last:=0.
var max_roll:=0.
var steps:=0
var held:=0
var changes:=0
var last_holding:=-1

func check(ok:bool,what:String)->void:
	if not ok:
		if failed<8:printerr("FAIL ",what)
		failed+=1

func _initialize()->void:
	call_deferred("_run")

func _inspect(p:Pilot,rack:float)->void:
	var tilt:=Basis(Vector3.RIGHT,Pilot.TILT)
	var free:=maxf(p.grips.z,p.grips.w)
	check(minf(p.grips.z,p.grips.w)<.8,"both hands off rim")
	if free>.95:
		var holding:=0 if p.grips.w>.95 else 1
		if last_holding!=holding:changes+=1
		last_holding=holding
	for i in 2:
		var side:float=-1. if i==0 else 1.
		var aim:=p.gloves[i].position
		var local:=tilt.inverse()*(aim-Pilot.REFERENCE)
		var wrist:=p.gloves[i].transform*p.wrist(side)
		var shoulder:=p.shoulder(side)
		var elbow:=p.forearms[i].position
		var proximal:=p.sleeves[i].transform*(Vector3.UP*Pilot.UPPER_ARM)
		var distal:=p.forearms[i].transform*(Vector3.UP*Pilot.FOREARM)
		var error:=maxf(elbow.distance_to(proximal),wrist.distance_to(distal))
		var gap:=Vector2(Vector2(local.x,local.y).length()-Pilot.RIM,local.z).length()
		max_gap=maxf(max_gap,gap)
		max_stretch=maxf(max_stretch,error)
		min_clearance=minf(min_clearance,.813-absf(elbow.x)-.065)
		check(side*local.x>.109,"hand crosses side")
		check(gap<.012 and (gap<.0011 or p.grips[i+2]>.1),"grip left the rim")
		check(error<.0001 and elbow.y<shoulder.y,"arm proportions")
		if steps>0:max_speed=maxf(max_speed,aim.distance_to(previous[i])*120.)
		max_roll=maxf(max_roll,absf(p.grips[i]))
		previous[i]=aim
	if absf(rack)<.009 and absf(last-rack)<.002 and absf(rack)>.001:
		if absf(p.grips.x-rack*Pilot.STEERING_RATIO)<.01:held+=1
	last=rack
	steps+=1

func _sweep()->void:
	var car:=Truck.new()
	root.add_child(car)
	car.freeze=true
	var model:=Sable.new()
	car.add_child(model)
	var p:=model.pilot
	# Use the actual imported trouser vertices in the wheel frame. Checking
	# knee joint centres alone misses a trouser leg intersecting the rim.
	var legs:=p.get_child(0)
	var clearance:=INF
	for child:MeshInstance3D in legs.find_children("*","MeshInstance3D",true,false):
		var into_wheel:=model.steering.global_transform.affine_inverse()*child.global_transform
		for j in child.mesh.get_surface_count():
			var vertices:PackedVector3Array=child.mesh.surface_get_arrays(j)[Mesh.ARRAY_VERTEX]
			for point in vertices:
				var v:=into_wheel*point
				clearance=minf(clearance,Vector2(Vector2(v.x,v.y).length()-Pilot.RIM,v.z).length()-.020)
	print("trousers to rim %.1f mm"%(clearance*1000.))
	check(clearance>.009 and clearance<.18,"trouser clearance")
	# Hub positions and angular range match the stepped marks in tools/sable.py.
	for i in range(21):
		car.indicated_speed=i*10./3.6
		car.drive.rpm=i*400.
		model.sync_pose()
		var top:=Vector3(sin(i*.218-2.18),cos(i*.218-2.18),0.)
		for j in 2:
			var dial:=model.dials[j]
			check(absf(dial.position.x-(-.532+.18*j))<1.e-6 and dial.basis.y.distance_to(top)<.00001,"align tick %d gauge %d"%[i,j])
	var h:=History.new()
	var second:=Truck.new()
	second.freeze=true
	root.add_child(second)
	var viewer:=Sable.new()
	second.add_child(viewer)
	for rate:float in [.079,.32,1.02,1.77]:
		for target:float in [.593,0.,-.593,.593,-.593,0.]:
			while absf(target-car.rack)>.0001:
				car.rack=move_toward(car.rack,target,rate/120.)
				p.advance(car.rack,Vector3(.02,.32,-.17),1./120.)
				p.pose(car.rack)
				_inspect(p,car.rack)
				h.record(car,model,0.)
				if steps%16==0:
					h.apply(0.,viewer)
					for i in 2:
						check(viewer.pilot.gloves[i].position.distance_to(p.gloves[i].position)<1.e-5,"playback grip")
					check(viewer.pilot.head.position.distance_to(p.head.position)<1.e-5,"playback lean")
			count+=1
		for j in 58:
			p.advance(0.,Vector3.ZERO,1./120.)
			p.pose(0.)
			_inspect(p,0.)
		check(p.grips.length()<.0001,"centered grip")
	print("%d poses / swaps %d / centre held %d / error %.4f mm / gap %.1f mm / elbow clearance %.1f mm / max speed %.2f m/s / max hand angle %.2f deg"%[steps,changes,held,max_stretch*1000.,max_gap*1000.,min_clearance*1000.,max_speed,rad_to_deg(max_roll)])
	check(max_speed<2.2 and min_clearance>.015 and changes>50 and held>30,"bounds")
	car.free()
	second.free()

func _pictures()->void:
	var game:=MAIN.instantiate()
	game.testing=true
	root.add_child(game)
	game.jump(0)
	game.hud.clean_view=true
	game.camera.mode=1
	game.options[9]=2
	game._apply_settings()
	for i in 30:await RenderingServer.frame_post_draw
	check(not game.camera.get_cull_mask_value(7),"cabin mask")
	paused=true
	game.model.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	var view:=game.camera as Camera3D
	var p:=game.model.pilot as Pilot
	var i:=0
	for degrees:float in [0.,24.,43.,89.,170.,-42.,-80.,0.,-42.,0.,0.,0.,0.,0.,0.]:
		var a:=deg_to_rad(degrees)
		game.car.rack=a/Pilot.STEERING_RATIO
		p.grips=p._feed(a)
		game.model.sync_pose()
		if i in [7,8]:
			view.look_at_from_position(game.car.transform*Vector3(-.442,.746,.277),game.car.transform*(Pilot.REFERENCE+Vector3.UP*.022),game.car.basis.y)
			view.fov=43.
		if i==9:
			view.set_cull_mask_value(7,true)
			view.look_at_from_position(game.car.transform*Vector3(.32,.695,-.272),game.car.transform*Vector3(-.423,.669,.229),game.car.basis.y)
			view.fov=44.
		if i==10 or i==11:
			view.set_cull_mask_value(7,true)
			view.look_at_from_position(game.car.transform*Vector3(-1.91,.796,-.62 if i==10 else -1.5),game.car.transform*Vector3(-.44,.711,.15),game.car.basis.y)
			view.fov=31.
		if i>=12:
			view.set_cull_mask_value(7,false)
			var yaw:float=[1.38,-1.43,0.][i-12]
			var pitch:float=-.349 if i<14 else -.752
			view.global_transform=game.car.global_transform*Transform3D(Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,pitch),Vector3(-.443,.788,.321))
			view.fov=68.
		for j in 5:await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("/tmp/wd-pilot%d.png"%i)
		i+=1
	paused=false
	game.queue_free()
	await process_frame

func _run()->void:
	if DisplayServer.get_name()=="headless":_sweep()
	else:await _pictures()
	print("pilot %d cases, %d failed"%[count,failed])
	quit(1 if failed else 0)

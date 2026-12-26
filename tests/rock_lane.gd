extends SceneTree
## Test actual posts, convex ribs and course scoring with production controls.
const Map=preload("res://world/terrain.gd")
const Stage=preload("res://world/stage.gd")
const Truck=preload("res://physics/truck.gd")
const Props=preload("res://world/props.gd")
const Driver=preload("res://vehicle/driver.gd")
const Line=preload("res://vehicle/recovery.gd")
const Rig=Stage.RockLane
const Drive=Truck.Drive
var site:=Map.new()
var body:=Truck.new()
var props:=Props.new()
var driver:=Driver.new()
var line:=Line.new()
var stage:Stage
var tick:=0
var active:=false
var seq:=-1
var peak:=.0
var axle:=.0
var loss:=.0
var maximum:=.0
var stuck:=false
var target:=.0
var failed:=0
var count:=0
var label:=""
const TRIALS:=["lift","line","centre","bypass"]

func check(ok:bool,caption:String)->void:
	count+=1
	if not ok:
		failed+=1
		printerr("FAIL ",label," ",caption)
func _initialize()->void:call_deferred("_ready")
func _ready()->void:
	site.render=false
	root.add_child(site)
	site.add_child(props)
	body.terrain=site.sample
	root.add_child(body)
	stage=Stage.new(site,body)
	line.car=body
	line.anchors=props.anchors.duplicate()
	root.add_child(line)
	await physics_frame
	await physics_frame
	var ray:=PhysicsRayQueryParameters3D.new()
	ray.collision_mask=1
	for point:Vector4 in Rig.STONES:
		for zoff:float in [.0,1.47]:
			ray.from=Vector3(point.x,12.,Rig.Z+zoff)
			ray.to=ray.from+Vector3.DOWN*4.
			var hit:=root.world_3d.direct_space_state.intersect_ray(ray)
			var h:=Rig.DECK+(point.y if zoff==0. else .0)
			check(not hit.is_empty() and absf(hit.position.y-h)<.001,"deck and crest")
	# Scan the heightfield under and immediately beside every slab cell.
	# Even an off-centre mound can lift the axle between calibrated ribs.
	var hi:=-INF
	for ix in range(roundi(Rig.START*2.),roundi(Rig.END*2.)+1):
		for j in range(-7,8):
			hi=maxf(hi,site.height(ix*.5,Rig.Z+j*.5))
	print("subgrade high ",hi," margin ",Rig.DECK-hi)
	check(hi<Rig.DECK-.045,"backing terrain below deck including edges")
	next()

func next()->void:
	line.command(false)
	seq+=1
	if seq>=TRIALS.size():
		stage.recover()
		check(stage.penalty==0. and not stage.rescued and stage.cleared_ribs==0,"reset clears run")
		print("rock_lane %d cases, %d failed"%[count,failed])
		quit(1 if failed else 0)
		return
	label=TRIALS[seq]
	stage.jump(14 if seq<2 else 13)
	driver.reset()
	body.drive.mode=Drive.LOW
	body.drive.rear_locked=true
	driver.crawl=true
	tick=0
	peak=.0
	axle=.0
	maximum=.0
	target=1.72 if seq==3 else 0.
	active=true
	check(stage.peak_measurement==0. and not body.winch.attached,"fresh sample")

func _physics_process(dt:float)->bool:
	if not active:return false
	tick+=1
	var t:=tick*dt
	var rescue:=seq<2
	if tick==199 and rescue:
		check(body.grounded==0 and body.chassis.load_n>19700.,"supported on tray")
		print(label," start ",body.position," tyres ",body.grounded," guard ",body.chassis.load_n)
	stage.update(dt)
	driver.apply_pedals(body,dt,1. if t>=1.8 else 0.,0.)
	if not rescue:
		# Small proportional line correction, no pose edits or traction override.
		var path:=-body.basis.z
		var err:=(Rig.Z+target)-body.position.z
		body.steering=clampf(err*.40-path.z*1.86,-.72,.72)
	if label=="centre" and t>62.:
		if stage.cleared_ribs==4 and absf(body.speed)<.3:stuck=true
		line.command(stuck and body.position.x< -37.)
	if label=="line":
		line.command(t>3. and stage.distance<3.)
		if tick==385:
			check(body.winch.attached,"automatic target")
			print("anchor ",body.winch.target)
	peak=maxf(peak,body.winch.pull)
	axle=maxf(axle,body.axle.load_n)
	maximum=maxf(maximum,absf(body.rotation.z))
	if tick%600==0:
		print(label," t %.2f at %.2f z %.3f tyres %d peak %.2f N energy %.2f kJ passed %d"%[t,body.position.x,body.position.z,body.grounded,peak,stage.penalty,stage.cleared_ribs])
	if t<(6. if seq==0 else (25. if rescue else 92.)) and (not stage.rescued or (rescue and stage.distance<7.)):return false
	print("trial %s %.2f s at %.2f z %.3f tyres %d load %.1f kN bell %.1f kN energy %.3f kJ passed %d roll %.2f"%[label,t,body.position.x,body.position.z,body.grounded,peak*.001,axle*.001,stage.penalty,stage.cleared_ribs,rad_to_deg(maximum)])
	active=false
	check(maximum<.42,"body stable")
	match seq:
		0:
			check(stage.distance<.1 and not stage.rescued,"cannot drive out suspended")
		1:
			check(stage.rescued and peak>7000. and body.grounded==4,"winch recovery")
			check(absf(peak*.001-stage.peak_measurement)<.1,"peak meter")
		2:
			loss=stage.penalty
			check(axle>6500. and loss>6.,"centre hang-up")
			check(stage.cleared_ribs>=4,"reach high step")
			check(stage.rescued,"finish centre line with recovery")
		3:
			check(stage.rescued and stage.cleared_ribs==5,"all five clear")
			check(stage.penalty<loss*.12 and axle<600.,"line bypass reduces energy")
	call_deferred("next")
	return false

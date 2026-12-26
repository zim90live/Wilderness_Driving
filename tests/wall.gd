extends SceneTree
## The wall is tall enough to cover the complete wheel and both sides are
## mirrored. Evaluate overlap directly from the tyre dimensions, independently
## of its collision queries. Body box and sidewall have different clearances.
const Truck=preload("res://physics/truck.gd")
const Driver=preload("res://vehicle/driver.gd")
const Ground=preload("res://physics/ground.gd")
const Drive=preload("res://physics/powertrain.gd")
const BAND:=[Vector2(.154,.338),Vector2(.149,.38),Vector2(.134,.417),Vector2(.075,.424)]
const RUNS:=["stop_in","stop_out","stop_free","push","push_low","push_back","scrape","slide"]
var body:=StaticBody3D.new()
var car:=Truck.new()
var driver:=Driver.new()
var failed:=0
var count:=0
var tick:=0
var label:=""
var side:=1.
var center:=0.
var initial:=Vector3.ZERO
var depth:=0.
var peak_roll:=0.
var peak_vel:=0.
var peak_yaw:=0.
var speed_max:=0.
var max_load:=0.
var min_wheels:=4
var maximum_angle:=0.
var held_angle:=0.
var held_pos:=0.
var tick50:=0.
var wall_height:=2.
var trace:=""
var turn_noise:=0.
var last_angle:=0.

func box(position:Vector3,size_m:Vector3)->void:
	var shape:=BoxShape3D.new()
	shape.size=size_m
	var block:=CollisionShape3D.new()
	block.position=position
	block.shape=shape
	body.add_child(block)

func _initialize()->void:
	box(Vector3(0.,-1.,0.),Vector3(80.,2.,100.))
	var args:=OS.get_cmdline_user_args()
	if args.size():wall_height=float(args[0])
	if args.size()>1:trace=args[1]
	box(Vector3(0.,wall_height*.5,0.),Vector3(4.,wall_height,100.))
	root.add_child(body)
	root.add_child(car)
	car.terrain=func(_p:Vector3)->int:return Ground.ROAD
	call_deferred("next_run")

func next_run()->void:
	if count>=RUNS.size()*2:
		print("wall %d cases, %d failed"%[count,failed])
		quit(1 if failed else 0)
		return
	label=RUNS[count/2]
	side=1. if count%2==0 else -1.
	center=-2.*side
	var gap:=1.019
	if label=="stop_free":gap=1.36
	if label.begins_with("push"):gap=1.254
	if label=="scrape":gap=1.56
	if label=="slide":gap=1.09
	var facing:=deg_to_rad(-side*5.) if label=="scrape" else 0.
	initial=Vector3(center-side*gap,.796,0.)
	car.recover(Transform3D(Basis(Vector3.UP,facing),initial))
	driver.reset()
	driver.crawl=true
	car.drive.mode=Drive.LOW
	car.drive.rear_locked=false
	car.drive.front_locked=false
	car.pressure=2./3. if label=="push_low" else 1.
	tick=0
	peak_roll=0.
	peak_vel=0.
	peak_yaw=0.
	speed_max=0.
	max_load=0.
	min_wheels=4
	maximum_angle=0.
	held_angle=0.
	held_pos=0.
	tick50=0.
	depth=0.
	turn_noise=0.
	last_angle=0.
	count+=1

func _intrusion()->float:
	var out:=-INF
	for i in 4:
		var w:=car.wheels[i]
		var hub:=car.transform*w.centre()
		var axial:=absf((car.basis*w.orientation()).x.x)
		var radial:=sqrt(maxf(0.,1.-axial*axial))
		for p:Vector2 in BAND:
			out=maxf(out,side*(hub.x-center)+p.x*axial+p.y*radial)
	return out

func _physics_process(dt:float)->bool:
	if count==0 or count>RUNS.size()*2:return false
	tick+=1
	var parked:=label.begins_with("stop")
	var push:=label.begins_with("push")
	var throttle:=1. if tick>=110 and (push or label=="scrape") else 0.
	var reverse:=label=="push_back"
	driver.apply_pedals(car,dt,0. if reverse else throttle,throttle if reverse else 0.)
	if parked:car.handbrake=true
	if tick==124 and label=="slide":car.linear_velocity=Vector3(side*1.86,0.,0.)
	car.steering=0.
	if tick>=134 and tick<422:
		if parked:car.steering=side*(-1. if label=="stop_out" else 1.)
		if push:car.steering=side
	if tick<117:return false
	var overlap:=_intrusion()
	depth=maxf(depth,overlap)
	peak_roll=maxf(peak_roll,absf(rad_to_deg(car.rotation.z)))
	peak_vel=maxf(peak_vel,absf(car.linear_velocity.y))
	peak_yaw=maxf(peak_yaw,absf(rad_to_deg(car.rotation.y)))
	speed_max=maxf(speed_max,absf(car.speed))
	for w in car.wheels:max_load=maxf(max_load,w.load_n)
	min_wheels=mini(min_wheels,car.grounded)
	maximum_angle=maxf(maximum_angle,absf(car.rack))
	if tick==411:
		held_angle=car.rack
		held_pos=side*(car.position.x-initial.x)
	if tick==489:tick50=car.rack
	if tick>300 and tick<420:
		turn_noise+=absf(car.rack-last_angle)
	last_angle=car.rack
	if side>0. and trace==label and tick>=130 and tick<462:
		var w:=car.wheels[1]
		print("%d lock %+.2f overlap %.2f mm crush %.2f mm torque %+.0f Nm Fx %+.1f kN speed %.2f yaw%+.2f"%[tick,rad_to_deg(car.rack),overlap*1000.,w.wall.squash*1000.,w.wall.aligning,w.wall.reaction.x*.001,car.speed,rad_to_deg(car.rotation.y)])
	if tick<654:return false
	print("%-10s %2d overlap %6.1f mm  held %+5.1f deg dx %+5.1f mm  max %.1f deg  v%.2f vy%.2f d%.2f roll%.2f yaw%.2f n%d F%.1f kN"%[label,int(side),depth*1000.,rad_to_deg(held_angle),held_pos*1000.,rad_to_deg(maximum_angle),speed_max,peak_vel,-car.position.z,peak_roll,peak_yaw,min_wheels,max_load*.001])
	var bad:=depth>(.057 if label=="slide" else .034) or peak_roll>8. or peak_vel>.43 or min_wheels<3
	if parked:
		bad=bad or absf(tick50)>.012 or absf(held_pos)>.045 or turn_noise>.012
		bad=bad or (maximum_angle<.58 if label=="stop_free" else maximum_angle>.25)
	if push or label=="scrape":bad=bad or absf(car.position.z)<1.
	if side>0.:print("turn noise %.2f deg/s"%rad_to_deg(turn_noise))
	if bad:
		printerr("FAIL wall ",label,side)
		failed+=1
	next_run()
	return false

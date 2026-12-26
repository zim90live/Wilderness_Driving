extends SceneTree
## One-sided step, split friction, road-wheel self-centring and handwheel
## response. No pose/velocity injection after placing the parked vehicle.
const Truck=preload("res://physics/truck.gd")
const Wheel=preload("res://physics/wheel.gd")
const Rack=preload("res://physics/rack.gd")
const Ground=preload("res://physics/ground.gd")
var car:=Truck.new()
var ledge:=StaticBody3D.new()
var cases:=["park","assisted","roll","reverse","dirt","fast","direct","edge_left","edge_right","pair","split_left","split_right","raw_left","raw_right"]
var results:={}
var which:=-1
var name:=""
var tick:=0
var trigger:=-1
var checks:=0
var failed:=0
var peak:=0.
var angle:=0.
var torque:=0.
var kick:=0.
var sign_at_kick:=0.
var nearest:=0.
var high:=0.
var at_release:=0.
var first:=0.
var late:=0.
var rate_max:=0.
var peak_yaw:=0.
var speed0:=0.
var drift:=0.
var edge:=false
var split:=false
var verbose:=false

func check(ok:bool,note:String)->void:
	checks+=1
	if not ok:
		failed+=1
		printerr("FAIL ",name," ",note)

func _box(body:StaticBody3D,size:Vector3)->void:
	var box:=BoxShape3D.new()
	box.size=size
	var col:=CollisionShape3D.new()
	col.shape=box
	body.add_child(col)
	root.add_child(body)

func _initialize()->void:
	var pad:=StaticBody3D.new()
	pad.position.y=-.5
	_box(pad,Vector3(900.,1.,980.))
	_box(ledge,Vector3(16.,.118,78.))
	root.add_child(car)
	car.terrain=_terrain
	var args:=OS.get_cmdline_user_args()
	if not args.is_empty():
		cases.assign(args)
		verbose=true
	call_deferred("_next")

func _terrain(p:Vector3)->int:
	if split and trigger>=0 and ((p.x<0.)==(name.ends_with("_left"))):return Ground.MUD
	return Ground.GRAVEL if name=="dirt" else Ground.ROAD

func _static_test()->void:
	var l:=car.wheels[0]
	var r:=car.wheels[1]
	l.load_n=5550.
	r.load_n=5550.
	var full:=Rack.trail_m(l,1.)
	l.slip_angle=.062
	var mid:=Rack.trail_m(l,1.)
	l.slip_angle=.25
	check(full>mid and mid>0. and Rack.trail_m(l,1.)<.001,"trail dies on saturation")
	l.slip_angle=0.
	check(Rack.trail_m(l,.65)>full,"longer patch at reduced pressure")
	l.force=Vector3(0.,0.,3650.)
	r.force=l.force
	var a:=Rack.kingpin_nm(l,Basis.IDENTITY,12.,1.)
	var b:=Rack.kingpin_nm(r,Basis.IDENTITY,12.,1.)
	check(a>60. and b< -60. and absf(a+b)<.001,"balanced scrub")
	l.force=Vector3(-2200.,0.,0.)
	l.lateral_shear=-2200.
	var response:=Rack.kingpin_nm(l,Basis.IDENTITY,16.,1.)
	check(response< -120.,"positive caster opposes turn")
	l.load_n=0.
	check(Rack.kingpin_nm(l,Basis.IDENTITY,16.,1.)==0.,"unloaded wheel")
	print("pneumatic trail mm ",full*1000.," ",mid*1000.," brake moments ",a," ",b)

func _next()->void:
	if which<0:_static_test()
	which+=1
	if which>=cases.size():
		for q in ["split","edge","raw"]:
			if results.has(q+"_left") and results.has(q+"_right"):
				var l:Vector3=results[q+"_left"]
				var r:Vector3=results[q+"_right"]
				check(l.x*r.x<0. and absf(l.x+r.x)<.8,q+" mirrored response")
		print("steering %d cases, %d failed"%[checks,failed])
		quit(1 if failed else 0)
		return
	name=cases[which]
	edge=name.begins_with("edge") or name=="pair"
	split=name.begins_with("split") or name.begins_with("raw")
	var side:=-8. if name=="edge_left" else (8. if name=="edge_right" else 0.)
	ledge.position=Vector3(side,.059,-48. if edge else -320.)
	car.column.mode=Rack.ASSISTED if name=="assisted" else (Rack.DIRECT if name=="direct" else Rack.FEEDBACK)
	car.recover(Transform3D(Basis.IDENTITY,Vector3.UP*.78))
	car.drive.mode=1
	car.drive.aids=not name.begins_with("raw")
	car.drive.traction_enabled=true
	if name=="reverse":car.drive.shift(-1)
	tick=0
	trigger=-1
	peak=0.
	angle=0.
	torque=0.
	kick=0.
	sign_at_kick=0.
	nearest=0.
	high=0.
	at_release=0.
	first=0.
	late=0.
	rate_max=0.
	peak_yaw=0.
	speed0=0.
	drift=0.

func _physics_process(dt:float)->bool:
	if which<0 or which>=cases.size():return false
	tick+=1
	var time:=tick*dt-1.
	var col:=car.column
	var speed:=absf(car.speed)
	car.throttle=0.
	car.steering=0.
	car.brake=1.
	if time<0.:return false
	if time>22.:
		check(false,"timeout")
		_next()
		return false
	var goal:=0. if name in ["park","assisted"] else (18. if split else (22.3 if name in ["fast","direct"] else (2.95 if name=="reverse" or edge else 8.5)))
	if name=="reverse":goal=3.7
	if trigger<0:
		if (edge and -car.position.z>6.8) or (not edge and speed>=goal):
			trigger=tick
			speed0=speed
		else:
			car.brake=0.
			car.throttle=1. if goal>9. else clampf(.16+(goal-speed)*.45,.0,1.)
			if speed>goal+.6:car.brake=minf(.3,(speed-goal)*.13)
			return false
	var t:=(tick-trigger)*dt
	var stationary:=goal==0.
	var steer_duration:=.72 if stationary else .51
	if edge:
		car.brake=0.
		car.throttle=.27
	elif split:
		car.brake=.79
	else:
		if not stationary:
			car.brake=0.
			car.throttle=clampf(.12+(goal-speed)*.06,.025,.36)
		if t<steer_duration:car.steering=-.50 if name!="direct" else -.22
	var deg:=rad_to_deg(car.rack)
	if t<=steer_duration+.001:at_release=deg
	if t>steer_duration and t<steer_duration+1.:nearest=minf(nearest,deg)
	if t>steer_duration+.93:late=maxf(late,absf(deg))
	if t>=steer_duration+.42 and first==0.:first=absf(deg)
	rate_max=maxf(rate_max,absf(col.rate))
	peak=maxf(peak,absf(deg))
	if absf(deg)>absf(angle):angle=deg
	torque=maxf(torque,absf(col.hand_nm))
	if absf(col.raw_nm)>kick:
		kick=absf(col.raw_nm)
		sign_at_kick=signf(col.raw_nm)
	high=maxf(high,absf(col.road_nm))
	drift=maxf(drift,absf(car.position.x))
	peak_yaw=maxf(peak_yaw,absf(rad_to_deg(car.angular_velocity.y)))
	if verbose and (tick-trigger)%18==0:
		print("t %.2f v %.1f x %.3f z %.2f target %.2f angle %.3f rate %.2f L/R %.1f/%.1f Nm hand %.2f"%[t,speed,car.position.x,car.position.z,rad_to_deg(col.target),deg,col.rate,col.left_nm,col.right_nm,col.hand_nm])
	if t<(2.8 if split else (3.1 if edge else 2.25)):return false
	print("%12s v %4.1f peak %+6.2f° release %6.2f at.42 %6.2f late %6.2f min %6.2f  road raw %+6.1f filtered %6.1f hand %4.2fNm rate %4.2f yaw %4.1f x %.3f"%[name,speed0,angle,at_release,first,late,nearest,sign_at_kick*kick,high,torque,rate_max,peak_yaw,drift])
	results[name]=Vector3(angle,kick,torque)
	check(is_finite(angle) and peak<35. and torque<14. and rate_max<3.21,"bounded")
	if name=="park":check(at_release>14. and deg>at_release*.75,"parked tyres stay turned")
	elif name=="assisted":check(at_release>14. and absf(deg)<.01,"guided recentre")
	elif name=="pair":check(peak<.10 and drift<.04,"symmetric ledge")
	elif edge:
		check(peak>.05 and peak<5. and late<1.3 and absf(deg)<.55,"short single-side kick")
		check(at_release*(-1. if name.ends_with("right") else 1.)>.2,"first wheel pulls towards obstacle")
		check(kick>120. and torque>1.2,"loaded scrub arm")
	elif split:
		if car.drive.aids:
			check(torque>.45 and peak<2. and peak_yaw<4.,"split with ABS")
		else:
			check(torque>.65 and peak<18. and peak_yaw>4.,"split without ABS")
	else:
		check(at_release>1.2 and first<at_release*.6 and late<1.2,"rolling return")
		check(nearest> -at_release*.31,"damped return")
		if name=="direct":check(at_release>6.3,"direct retains lock")
		if name=="fast":check(at_release<3.1,"speed assisted steering")
	_next()
	return false

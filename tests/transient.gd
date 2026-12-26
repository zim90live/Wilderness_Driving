extends SceneTree
## Open-loop steering and braking exercise for input feel and stability.
## The steering command goes through the same physical rack as real gameplay,
## so the steering-wheel waveform is limited by the rack's rate and travel.
const Truck=preload("res://physics/truck.gd")
const Driver=preload("res://vehicle/driver.gd")
const Drive=preload("res://physics/powertrain.gd")
const Ground=preload("res://physics/ground.gd")
const HZ:=.7
const DWELL:=.50
const END:=1./HZ+DWELL
const ENTRY:=80./3.6
var car:=Truck.new()
var driver:=Driver.new()
var cases:=["sine","sine_left","sine_wet","sine_gravel","lift","trail","trail_wet","trail_gravel",
	"power_2h","power_gravel","split","split_left","split_wet","gentle","bend","full_brake",
	"keys","keys_wet","keys_gravel","abs_split","abs_sine_wet","off_split","off_power","off_trail"]
var id:=-1
var tag:=""
var failures:=0
var ticks:=0
var start:=-1
var peak_beta:=0.
var peak_yaw:=0.
var second_peak:=0.
var residual1:=0.
var residual2:=0.
var lateral:=0.
var max_roll:=0.
var max_angle:=0.
var max_lateral:=0.
var active:=0.
var heading:=0.
var origin:=Vector3.ZERO
var prev:=0.
var side:=1.
var verbose:=false
var results:={}
var start_kph:=0.
var peak_steer_pos:=0.
var stop_distance:=0.

func _initialize()->void:
	var pad:=StaticBody3D.new()
	var body:=CollisionShape3D.new()
	var slab:=BoxShape3D.new()
	slab.size=Vector3(600,2,950)
	body.shape=slab
	body.position.y=-1.
	pad.add_child(body)
	root.add_child(pad)
	root.add_child(car)
	car.terrain=surface
	if not OS.get_cmdline_user_args().is_empty():
		cases.assign(OS.get_cmdline_user_args())
		verbose=true
	call_deferred("_next")

func check(ok:bool,label:String)->void:
	if not ok:
		printerr("FAIL ",tag," ",label)
		failures+=1

func surface(p:Vector3)->int:
	if start<0:return Ground.ROAD
	if tag.contains("split"):
		return Ground.MUD if p.x*side>0. else Ground.ROAD
	if tag.contains("gravel") or tag=="off_power":return Ground.GRAVEL
	return Ground.ROAD

func _next()->void:
	id+=1
	if id>=cases.size():
		if results.has("sine") and results.has("sine_left"):
			check(absf(results.sine.yaw-results.sine_left.yaw)<1.,"left and right yaw peak")
			check(absf(results.sine.lateral+results.sine_left.lateral)<.16,"left and right symmetry")
		if results.has("split") and results.has("split_left"):
			check(absf(results.split.x+results.split_left.x)<.08,"split braking symmetry")
		if results.has("split") and results.has("abs_split"):
			check(absf(results.split.end)+12.<absf(results.abs_split.end),"split yaw control benefit")
		if results.has("sine_wet") and results.has("abs_sine_wet"):
			check(results.sine_wet.beta+3.<results.abs_sine_wet.beta,"wet stability benefit")
		print("transient %d cases, %d failed"%[id,failures])
		quit(1 if failures else 0)
		return
	tag=cases[id]
	ticks=0
	start=-1
	stop_distance=0.
	peak_steer_pos=0.
	peak_beta=0.
	peak_yaw=0.
	second_peak=0.
	residual1=0.
	residual2=0.
	lateral=0.
	max_roll=0.
	max_angle=0.
	max_lateral=0.
	active=0.
	heading=0.
	prev=-1.
	side=-1. if tag.ends_with("left") else 1.
	car.wetness=1. if tag.ends_with("wet") else 0.
	driver.reset()
	car.drive.mode=Drive.REAR if "2h" in tag or "power" in tag else Drive.FOUR
	car.drive.aids=not tag.begins_with("off_")
	car.drive.traction_enabled=not tag.begins_with("abs_")
	car.drive.stability_enabled=not tag.begins_with("abs_")
	car.drive.auto_shift=true
	car.recover(Transform3D(Basis.IDENTITY,Vector3(0.,.76,0.)))

func _physics_process(dt:float)->bool:
	if id<0 or id>=cases.size():return false
	ticks+=1
	if start<0:
		if ticks<90:
			driver.apply_pedals(car,dt,0.,0.)
			return false
		if car.speed<ENTRY:
			driver.apply_pedals(car,dt,1.,0.)
			if ticks>1500:
				check(false,"entry speed")
				_next()
			return false
		start=ticks
		origin=car.position
		start_kph=3.6*car.speed
	var t:=(ticks-start)/120.
	var gas:=0.
	var brake:=0.
	var turn:=0.
	if "sine" in tag:
		var phase:=t-clampf(t-.75/HZ,0.,DWELL)
		if t<END: turn=side*sin(TAU*HZ*phase)
	elif "keys" in tag:
		turn=1. if t<.56 else (-1. if t>.66 and t<1.28 else 0.)
		car.key_steering=true
	elif "split" in tag:
		brake=1. if t>.025 else 0.
	elif tag in ["gentle","bend"]:
		turn=(.18 if tag=="gentle" else .33)*sin(TAU*.35*t) if t<1./.35 else 0.
		gas=.16
	elif tag=="full_brake":
		brake=1.
	elif tag.begins_with("power") or tag=="off_power":
		turn=1. if t<1.82 else 0.
		gas=1. if t<1.86 else 0.
	else:
		turn=.96 if t<1.53 else 0.
		gas=.24 if t<.78 else 0.
		if tag!="lift" and t>.78 and t<1.57: brake=.82
	car.steering=turn
	driver.apply_pedals(car,dt,gas,brake)
	var velocity:=car.linear_velocity
	var yaw:float=-rad_to_deg(car.angular_velocity.y)
	var beta:float=rad_to_deg(atan2(velocity.dot(car.basis.x),maxf(2.,car.speed)))
	var roll:=rad_to_deg(car.rotation.z)
	heading+=yaw*dt
	if car.stability.active:active+=dt
	peak_yaw=maxf(peak_yaw,absf(yaw))
	max_roll=maxf(max_roll,absf(roll))
	max_lateral=maxf(max_lateral,absf(car.g_force.x))
	if velocity.length()>3.: peak_beta=maxf(peak_beta,absf(beta))
	max_angle=maxf(max_angle,absf(rad_to_deg(car.rack)))
	peak_steer_pos=maxf(peak_steer_pos,absf(car.position.x-origin.x))
	if car.speed<.1 and stop_distance==0.:stop_distance=origin.z-car.position.z
	if t>.5/HZ and t<END+.34: second_peak=maxf(second_peak,maxf(0.,-yaw*side))
	if t>=1.07 and prev<1.07: lateral=car.position.x-origin.x
	if t>=END+1. and prev<END+1.:residual1=absf(yaw)
	if t>=END+1.75 and prev<END+1.75:residual2=absf(yaw)
	prev=t
	if verbose and (ticks-start)%12==0:
		print("%4.2f v%.1f steer%.1f yaw%+.1f beta%+.1f head%+.1f roll%.1f lat%.2f brake%.2f"%( [t,3.6*car.speed,-rad_to_deg(car.rack),yaw,beta,heading,roll,car.g_force.x,car.braking]))
	if t>=(7.7 if tag.begins_with("split") else 4.8) or car.basis.y.y<.4:
		var r:=maxf(.001,second_peak) if tag.begins_with("sine") else maxf(.001,peak_yaw)
		print("%-15s %.1f km/h steer %.1f° lat %.2f g roll %.2f° beta %.2f° yaw %.1f°/s end %+.1f° x1 %.2f m x_end %.2f m z %.1f m r1 %.2f r2 %.2f act %.2f"%[
			tag,start_kph,max_angle,max_lateral,max_roll,peak_beta,peak_yaw,heading,lateral,car.position.x-origin.x,origin.z-car.position.z,residual1/r,residual2/r,active])
		results[tag]={"yaw":peak_yaw,"beta":peak_beta,"lateral":lateral,"end":heading,"x":car.position.x-origin.x}
		check(car.basis.y.y>.64 and car.position.is_finite(),"roll limit")
		check(absf(start_kph-80.)<.18,"entry speed")
		if not car.drive.aids or not car.drive.stability_enabled:
			check(active==0.,"disabled controller remains inactive")
		else:
			check(peak_beta<10.5,"excess sideslip")
			if tag in ["gentle","bend","full_brake"]:check(active==0.,"unwanted ESC intervention")
			if tag in ["split","split_left","split_wet"]:
				check(peak_steer_pos<.85 and absf(heading)<3.,"split braking drift")
				check(stop_distance>52. and stop_distance<(75. if car.wetness else 68.),"split braking distance")
			if tag.begins_with("keys"):
				check(absf(heading)<13. and absf(yaw)<1. and peak_steer_pos>1.,"keyboard response")
		if tag.begins_with("sine"):
			check(residual1/r<.35 and residual2/r<.2,"yaw recovery")
			check(absf(lateral)>(1.83 if tag in ["sine","sine_left"] else 1.45),"steering authority")
		_next()
	return false

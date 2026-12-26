extends SceneTree
## Testing ground, scripted pedal profiles through the player input controller.
const Terrain = preload("res://world/terrain.gd")
const Truck = preload("res://physics/truck.gd")
const Driver = preload("res://vehicle/driver.gd")
const Stage = preload("res://world/stage.gd")
var map := Terrain.new()
var car := Truck.new()
var driver := Driver.new()
var stage := Stage.new(map,car)
var tick := -1
var index := 0
var current := ""
var cases := ["low","crawl","ramp","twist","ripple","slow","swerve","park","ascent","brake","coast_out","quick_reverse","manual","lab"]
var peak := 0.0
var gap := 0.0
var travel := 0.0
var top := 0.0
var max_roll := 0.0
var max_pitch := 0.0
var airborne := 0
var last_x := 0.
var released_at:=0.
var recoil:=0.
var tread_velocity:=0.
var held_wheel:=0.
var release := 0.
var failed := 0
var verbose := false
var min_speed := 99.
var max_steady := 0.
var max_spin := 0.
var v_delta := 0.
var p0 := Vector3.ZERO
var done := false

func _initialize() -> void:
	map.render=false
	root.add_child(map)
	root.add_child(car)
	car.terrain=map.sample
	var args := OS.get_cmdline_user_args()
	if args.size()>0:
		cases.assign(args)
		verbose=true
	call_deferred("_setup")

func check(ok: bool,description: String) -> void:
	if not ok:
		printerr("FAIL ",current," ",description)
		failed+=1

func _setup() -> void:
	if index>=cases.size():
		print("handling %d cases, %d failed"%[index,failed])
		quit(1 if failed else 0)
		return
	current=cases[index]
	var id: int={"ramp":8,"ascent":8,"twist":6,"ripple":7,"lab":0}.get(current,5)
	stage.jump(id)
	car.drive.mode=2 if current in ["low","twist","ramp","ascent"] else 1
	car.drive.auto_shift=not current in ["manual","ascent"]
	driver.reset()
	driver.crawl=current in ["low","crawl","twist","ramp"]
	done=false
	tick=0
	min_speed=99.
	max_steady=0.
	peak=0.
	gap=0.
	travel=0.
	top=0.
	max_roll=0.
	max_pitch=0.
	airborne=0
	release=0
	released_at=0.
	recoil=0.
	held_wheel=0.
	tread_velocity=0.
	max_spin=0
	v_delta=0.
	p0=car.position

func _physics_process(dt: float) -> bool:
	if tick<0: return false
	tick+=1
	var t:=tick/120.-1.
	var v:=car.speed*3.6
	var p:=car.position
	var gas:=1.0
	var brake:=0.0
	var finish:=8.0
	if t<0:
		driver.apply_pedals(car,dt,0.,0.)
		return false
	match current:
		"slow":
			gas=.15
		"ramp","ascent":
			if current=="ramp" and p.x < -106:
				driver.crawl=false
				gas=.47
			else:
				driver.crawl=current=="ramp"
			finish=27. if current=="ramp" else 15.
			done=p.x > -14.
		"twist":
			if p.x< -109:
				driver.crawl=false
				gas=.54
			else:
				driver.crawl=true
			finish=17.
		"ripple":
			gas=.0 if v>34 else .78
			finish=11.
		"swerve":
			gas=1. if t<4 else .27
			car.steering=1. if t>4.0 and t<4.65 else (-1. if t>4.75 and t<5.4 else 0.)
		"park","brake","coast_out","quick_reverse":
			if t>4.5:
				gas=0.0
				if current=="park":
					car.handbrake=true
				else:
					brake=1.
			if current=="brake":
				# Release after the measured stop, independent of tyre tune.
				finish=10.
				if release==0. and t>4.8 and absf(v)<.1:
					release=t
					last_x=p.x
				if release>0. and t>release+.28:
					brake=0.
					if released_at==0. and car.braking<.03:
						released_at=t
						last_x=p.x
					if released_at!=0.:
						v_delta=maxf(v_delta,absf(v))
					else:
						recoil=maxf(recoil,absf(p.x-last_x))
						for w in car.wheels:held_wheel=maxf(held_wheel,absf(w.spin))
						var bottom:=car.linear_velocity+car.angular_velocity.cross(-car.basis.y*car.CG_HEIGHT)
						tread_velocity=maxf(tread_velocity,absf(bottom.dot(car.basis.z))*3.6)
			if current=="quick_reverse":
				finish=9.
				if release==0. and t>5. and absf(v)<.1:
					release=t
				if release>0. and t>release+.11 and t<release+.24:
					brake=0.
			if current=="coast_out":
				# Lift at a reproducible walking speed. A fixed duration is
				# sensitive to gearbox shifts and initial launch acceleration.
				finish=11.
				if release>0. or t>4.8 and v<=3.32:
					if release==0.:
						release=v
						last_x=p.x
					if t>=8. and t<8.01:v_delta=v
					brake=0.
		"lab":
			finish=4.
		"manual":
			finish=7.0
	driver.apply_pedals(car,dt,gas,brake)
	stage.update(dt)
	if t>4.0:
		min_speed=minf(v,min_speed)
		max_steady=maxf(v,max_steady)
	max_spin=maxf(max_spin,absf(car.angular_velocity.y))
	max_roll=maxf(max_roll,absf(rad_to_deg(car.rotation.z)))
	max_pitch=maxf(max_pitch,absf(rad_to_deg(car.rotation.x)))
	top=maxf(p.y,top)
	peak=maxf(v,peak)
	if car.grounded<4: airborne+=1
	travel=maxf(travel,absf(car.wheels[0].travel-car.wheels[1].travel))
	gap=maxf(gap,absf(car.g_force.y))
	if verbose and tick%12==0:
		print("%.1f v=%.2f base=%.2f p=(%.1f,%.1f,%.1f) gas=%.2f brake=%.2f rpm=%d clutch=%.2f grounded %d g=%.3f"%( [t,v,-car.basis.z.dot(car.linear_velocity+car.angular_velocity.cross(-car.basis.y*car.CG_HEIGHT))*3.6,p.x,p.y,p.z,car.throttle,car.brake,car.drive.rpm,car.drive.clutch,car.grounded,car.g_force.y]))
	if t>=finish or done:
		print("%-7s peak %.1f last %.1f steady %.1f..%.1f offset x %.1f z %.1f roll %.1f pitch %.1f Ymax %.1f g %.2f twist %.2f lift %.2f yaw %.2f"%[current,peak,v,min_speed,max_steady,p.x-p0.x,p.z-p0.z,max_roll,max_pitch,top,gap,travel,airborne/120.,max_spin])
		check(car.basis.y.y>.52 and p.is_finite(),"pose")
		match current:
			"low","crawl":check(min_speed>2.0 and max_steady<12.0 and max_steady-min_speed<2.0,"speed control")
			"ascent","ramp":check(top>18.0,"reach summit")
			"twist":check(travel>.19,"articulate")
			"ripple":check(gap<1.8,"absorb corrugations")
			"manual":check(car.drive.gear==1 and peak>35. and peak<58.,"first gear limiter")
			"swerve":check(max_roll<13. and absf(car.angular_velocity.y)<.16,"settle after lane change")
			"brake":
				print("stop %.3f s, brakes off %.3f s, CG recoil %.3f m, footprint %.2f km/h, wheel %.2f rad/s after-release drift %.4f m vmax %.3f"%[release,released_at,recoil,tread_velocity,held_wheel,p.x-last_x,v_delta])
				check(release>6. and release<7.35 and stage.brake_distance>12.,"measured stop before release")
				check(released_at>release and released_at<8.4 and recoil<.13 and held_wheel<.2,"body settles with brakes still held")
				check(absf(v)<.12 and car.brake<.01 and v_delta<.16 and absf(p.x-last_x)<.035,"settled after release")
			"quick_reverse":
				check(release>6. and car.drive.gear==-1 and v< -2.,"release and reverse during pitch recovery")
			"coast_out":
				print("brake release %.2f km/h, speed %.2f at 8s, %.3f m travelled"%[release,v_delta,p.x-last_x])
				check(release>1. and v_delta>0. and v_delta<release,"coast retains momentum")
				check(absf(v)<.1 and p.x-last_x>.15 and p.x-last_x<1.2,"rolling resistance brings car to rest")
			"lab":check(absf(p.x-p0.x)<3.5,"straight launch")
		index+=1
		_setup()
	return false

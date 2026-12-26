extends SceneTree
## Forward/reverse interlock at a walking pace and transfer case hand-off
## while rolling. Drive a real chassis with the same pedal processor as play.
const Truck=preload("res://physics/truck.gd")
const Driver=preload("res://vehicle/driver.gd")
const Drive=preload("res://physics/powertrain.gd")
var car:=Truck.new()
var driver:=Driver.new()
var situations:=["brake_inch","brake_slow","brake_tap","brake_walk","brake_roll","engage_low","leave_low","reverse_low","coast_low","light_low","manual_low"]
var idx:=-1
var ticks:=0
var speed_goal:=0.
var t0:=-1.
var peak:=0.
var high_slip:=0.
var max_rpm:=0.
var change_speed:=0.
var failed:=0
var wrong_direction:=false
var mode:=""
var previous_g:=0.
var max_jump:=0.
var verbose:=false

func _initialize()->void:
	var floor_body:=StaticBody3D.new()
	var col:=CollisionShape3D.new()
	var shape:=BoxShape3D.new()
	shape.size=Vector3(80,2,350)
	col.shape=shape
	col.position.y=-1.
	floor_body.add_child(col)
	root.add_child(floor_body)
	root.add_child(car)
	if not OS.get_cmdline_user_args().is_empty():
		situations.assign(OS.get_cmdline_user_args())
		verbose=true
	call_deferred("_next")

func _next()->void:
	idx+=1
	if idx>=situations.size():
		print("changeover %d cases, %d failed"%[idx,failed])
		quit(1 if failed else 0)
		return
	mode=situations[idx]
	speed_goal={"brake_inch":.03,"brake_slow":.11,"brake_tap":.21,"brake_walk":.32,"brake_roll":.53,"light_low":.88}.get(mode,2.2)
	ticks=0
	t0=-1.
	peak=0.
	high_slip=0.
	change_speed=0.
	max_jump=0.
	max_rpm=0.
	previous_g=0.
	wrong_direction=false
	driver.reset()
	car.drive.mode=Drive.LOW if mode=="leave_low" else Drive.FOUR
	car.recover(Transform3D(Basis.IDENTITY,Vector3.UP*.79))

func check(ok:bool,what:String)->void:
	if not ok:
		printerr("FAIL ",mode," ",what)
		failed+=1

func _physics_process(dt:float)->bool:
	if idx<0 or idx>=situations.size():return false
	ticks+=1
	var t:=ticks/120.-1.25
	if t<0.:
		driver.apply_pedals(car,dt,0.,0.)
		return false
	var reverse:=mode=="reverse_low"
	var v:=car.speed*(-1. if reverse else 1.)
	var stopping:=mode.begins_with("brake")
	var effort:=.32 if stopping else .39
	var gas:=0. if reverse else effort
	var stop:=effort if reverse else 0.
	if t0<0. and v>=speed_goal:
		t0=t
		change_speed=v
		if not stopping:
			if mode=="manual_low":
				car.drive.auto_shift=false
				car.drive.shift(2)
			car.drive.select_range(Drive.REAR if mode=="leave_low" else Drive.LOW,car.speed)
	if t0>=0.:
		var elapsed:=t-t0
		if stopping:
			gas=0.
			stop=1. if elapsed<1.8 or elapsed>2.08 else 0.
			if elapsed<1.8 and car.drive.gear<0:wrong_direction=true
		if mode=="coast_low":gas=0.
		if elapsed<.85:
			peak=maxf(peak,absf(car.g_force.z))
			high_slip=maxf(high_slip,absf(car.wheels[0].slip))
			max_rpm=maxf(max_rpm,car.drive.rpm)
			max_jump=maxf(max_jump,absf(previous_g-car.g_force.z))
		if verbose and ticks%6==0 and elapsed<1.:
			print("%.3f s  v%.2f rpm%.0f clutch%.2f torque%.0f slip%.2f g%.3f gear%d"%[elapsed,v,car.drive.rpm,car.drive.clutch,car.drive.driveline_nm,car.wheels[0].slip,car.g_force.z,car.drive.gear])
		if elapsed>=3.5:
			print("%-13s at %.2f m/s peak %.2fg delta %.3fg slip %.2f rpm %d early reverse %s speed %.2f"%[mode,change_speed,peak,max_jump,high_slip,max_rpm,wrong_direction,v])
			if stopping:
				check(not wrong_direction,"held brake must not cause reverse")
				check(car.drive.gear<0 and v<-.15,"second press must reverse")
			else:
				check(peak<.55 and max_jump<.07 and high_slip<.27,"controlled range change")
				check(v>-.05 if mode=="coast_low" else v>.85,"retain direction")
			_next()
			return false
	previous_g=car.g_force.z
	driver.apply_pedals(car,dt,gas,stop)
	if t>12.:
		check(false,"timeout")
		_next()
	return false

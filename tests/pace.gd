extends SceneTree
## Closed-loop response with a real grade, tyre slip and brake torque.
const Truck=preload("res://physics/truck.gd")
const Driver=preload("res://vehicle/driver.gd")
const Ground=preload("res://physics/ground.gd")
var car:=Truck.new()
var driver:=Driver.new()
var bank:=StaticBody3D.new()
var mat:=Ground.GRAVEL
var cases:Array[String]=[]
var index:=-1
var ticks:=0
var test:=""
var grade:=0.
var backwards:=false
var descent:=false
var low:=true
var target:=0.
var stable:=0.
var top:=0.
var bottom:=0.
var overshoot:=0.
var peak_g:=0.
var stall:=0.
var rollback:=0.
var changeover:=false
var count:=0
var failed:=0
var verbose:=false
var axle:=0.
var speed_min:=0.
var speed_max:=0.
var peak_brake:=0.
var previous:=0.
var coasting_gas:=0.
var decel:=0.

func _initialize()->void:
	var col:=CollisionShape3D.new()
	var shape:=BoxShape3D.new()
	shape.size=Vector3(140.,2.,340.)
	col.shape=shape
	col.position=Vector3(0,-1.,0)
	bank.add_child(col)
	root.add_child(bank)
	root.add_child(car)
	car.terrain=func(_p:Vector3)->int:return mat
	for scenario in ["flat","up","down","mud","back","return","pushed","rise","drop","high","highup","highdown"]:
		for i in (1 if scenario in ["rise","drop"] else 5):cases.append(scenario+str(i))
	if not OS.get_cmdline_user_args().is_empty():
		cases.assign(OS.get_cmdline_user_args())
		verbose=true
	call_deferred("_next")

func _next()->void:
	index+=1
	if index>=cases.size():
		print("pace %d cases, %d failed"%[cases.size(),failed])
		quit(1 if failed else 0)
		return
	test=cases[index]
	var scenario:=test.left(-1)
	ticks=0
	grade=0.
	mat=Ground.GRAVEL
	match scenario:
		"up","return","pushed":grade=22.
		"down","back":grade=-22.
		"mud":grade=8.;mat=Ground.MUD
		"highup":grade=12.
		"highdown":grade=-18.
		"flat","high","rise","drop":mat=Ground.ROAD
	backwards=scenario in ["back","return","pushed"]
	descent=scenario in ["down","return","highdown"]
	changeover=scenario in ["rise","drop"]
	bank.rotation.x=deg_to_rad(grade)
	car.drive.auto_shift=true
	low=not scenario.begins_with("high")
	car.drive.mode=car.drive.LOW if low else car.drive.FOUR
	car.recover(Transform3D(bank.basis,bank.basis.y*.79))
	driver.reset()
	driver.crawl=true
	driver.pace=4 if scenario=="drop" else test.right(1).to_int()
	target=driver.target_speed(low)
	stable=0.
	count=0
	top=-30.
	bottom=100.
	peak_g=0.
	overshoot=0.
	rollback=0.
	peak_brake=0.
	coasting_gas=0.
	decel=0.
	stall=0.
	axle=0.
	speed_max=0.
	speed_min=100.

func _physics_process(dt:float)->bool:
	if index<0 or index>=cases.size():return false
	ticks+=1
	var t:=(ticks-120)*dt
	var direction:=-1. if backwards else 1.
	var v:=car.speed*3.6*direction
	var forward:=-car.position.dot(bank.basis.z)*direction
	var opening:=0. if (descent and t>1.5) or t<0. else 1.
	if changeover and ticks==720:
		driver.pace=4-driver.pace
		target=driver.target_speed(low)
	driver.apply_pedals(car,dt,0. if backwards else opening,opening if backwards else 0.)
	if t<0.:
		previous=forward
		return false
	if descent and t>1.6:coasting_gas=maxf(coasting_gas,car.throttle)
	if t>5.:decel=maxf(decel,absf(car.g_force.z))
	rollback=maxf(rollback,previous-forward)
	if v<target*.30:stall+=dt
	if not changeover:overshoot=maxf(overshoot,v-target)
	if t>1.2:peak_g=maxf(peak_g,absf(car.g_force.z))
	if t>=(8.5 if changeover else 5.0):
		bottom=minf(bottom,v)
		top=maxf(top,v)
		peak_brake=maxf(peak_brake,car.braking)
		stable+=v
		count+=1
	if t>=1.8 and t<=4.9:
		speed_min=minf(speed_min,v)
		speed_max=maxf(speed_max,v)
	if verbose and ticks%18==0:
		print("%5.2f v%5.2f rpm%4d gear%d gas%.2f clutch%.2f brake%.2f trim%+.2f traction%.2f slip%.2f g%+.3f"%[t,v,car.drive.rpm,car.drive.gear,car.throttle,car.drive.clutch,car.braking,driver._crawl_trim,car.drive.engine_load,car.wheels[0].slip,car.g_force.z])
	if t<(11. if changeover else 8.):return false
	var mean:=stable/maxi(count,1)
	var error:=absf(mean-target)
	var span:=top-bottom
	# With no throttle the requested speed is an upper bound. In reverse
	# engine drag can balance gravity before the brake has to intervene.
	# Repeat the same slope with power in 'pushed' to test actual tracking.
	var tracked:=error<.30
	if descent:
		tracked=(tracked or (mean>target*.85 and peak_brake<.001)) and top<target+.18 and coasting_gas==0.
	var ok:=tracked and span<.48 and rollback<.04 and stall<1.9 and is_finite(mean)
	if changeover:
		print("changeover g %.3f"%decel)
		ok=ok and decel<.29
	print("%-10s target%5.1f actual%5.2f range%5.2f..%5.2f delta%4.2f peak%4.2f early%5.2f..%5.2f maxg%.2f stop%.2f rollback%.3f slip%5.1fkJ brake%.2f %s"%[test,target,mean,bottom,top,span,overshoot,speed_min,speed_max,peak_g,stall,rollback,car.drive.manual.energy_j/1000.,peak_brake,"OK" if ok else "FAIL"])
	if not ok:failed+=1
	_next()
	return false

extends SceneTree
## Steady low-speed steering circles. Use the same pedal control loop as
## the game. Hold forward steering input and measure yaw and scrub directly.
const Terrain=preload("res://world/terrain.gd")
const Truck=preload("res://physics/truck.gd")
const Driver=preload("res://vehicle/driver.gd")
const Stage=preload("res://world/stage.gd")
const Sight=preload("res://vehicle/sight.gd")
var map:=Terrain.new()
var car:=Truck.new()
var driver:=Driver.new()
var stage:=Stage.new(map,car)
var tick:=-1
var preview:=Vector2.ZERO
var seq:=0
var matrix:=[]
var count:=0
var sum:=Vector4.ZERO
var load:=Vector2.ZERO
var slip:=Vector3.ZERO
var failed:=0
var samples:=0

func _initialize()->void:
	map.render=false
	root.add_child(map)
	root.add_child(car)
	car.terrain=map.sample
	for state:Vector3i in [Vector3i(0,0,0),Vector3i(1,0,0),Vector3i(2,0,0),Vector3i(2,1,0),Vector3i(2,0,1),Vector3i(2,1,1)]:
		for angle:float in [.25,.5,.75,1.]:
			for pace in ([0,2,4] if state.x==2 and state.y+state.z==0 else [2]):
				matrix.append([state,angle,pace])
	call_deferred("_setup")

func check(ok:bool,caption:String)->void:
	count+=1
	if not ok:
		printerr("FAIL ",caption," ",matrix[seq])
		failed+=1

func _setup()->void:
	if seq>=matrix.size():
		print("turning %d cases, %d failed"%[count,failed])
		quit(1 if failed else 0)
		return
	stage.jump(5)
	var d:=car.drive
	var state:Vector3i=matrix[seq][0]
	d.mode=state.x
	d.rear_locked=bool(state.y)
	d.front_locked=bool(state.z)
	driver.reset()
	driver.crawl=true
	driver.pace=matrix[seq][2]
	tick=0
	sum=Vector4.ZERO
	load=Vector2.ZERO
	slip=Vector3.ZERO
	samples=0

func _physics_process(dt:float)->bool:
	if tick<0:return false
	tick+=1
	car.steering=matrix[seq][1]
	driver.apply_pedals(car,dt,1. if tick>114 else .0,.0)
	if tick==110:preview=Sight.forecast(car,driver.target_speed(car.drive.mode==Truck.Drive.LOW),false)
	if tick<313:return false
	if absf(car.speed)>.2:
		var k:=car.angular_velocity.dot(car.global_basis.y)/car.speed
		var beta:=car.global_basis.x.dot(car.linear_velocity)/car.speed+Sight.AXLE_Z*k
		sum+=Vector4(car.speed,car.rack,k,beta)
		slip+=Vector3(car.wheels[0].slip,car.wheels[2].slip,car.throttle)
		load+=Vector2(car.drive.shaft.front.torque,car.drive.shaft.rear.torque)
		samples+=1
	if tick<373:return false
	sum/=maxi(1,samples)
	slip/=maxi(1,samples)
	load/=maxi(1,samples)
	var ratio:=sum.z*Truck.BASE/tan(sum.y)
	print("s ",seq," ",matrix[seq]," v %.2f steer %.2f k %.4f factor %.3f beta %.4f slip %.2f %.2f gas %.2f"%[sum.x,sum.y,sum.z,ratio,sum.w,slip.x,slip.y,slip.z])
	check(samples>50 and sum.x>.36,"moving")
	check(absf(sum.w)<.3 and ratio>.26 and ratio<1.1,"same turn direction")
	var error:=absf(tan(preview.x)/Truck.BASE-sum.z)
	var drift:=absf(preview.y-sum.w)
	if car.drive.mode==Truck.Drive.REAR:check(load.x==0. and load.y>100.,"front uncoupled")
	if matrix[seq][1]==1. and car.drive.mode!=Truck.Drive.REAR and not car.drive.rear_locked and not car.drive.front_locked:
		check(load.x< -900. and load.y>1800. and load.x+load.y>140.,"front axle backdrives locked transfer")
	print("wind ",seq," ",load)
	print("preview ",seq," ",snappedf(error,.0001)," ",snappedf(drift,.0001))
	check(error<.012 and drift<.02,"static preview")
	seq+=1
	tick=-1
	call_deferred("_setup")
	return false


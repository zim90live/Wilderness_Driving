extends SceneTree
## Powered approaches to an edge. A shallow path tests sidewall support,
## while a steep path tests articulation as a single wheel climbs first.
const Truck=preload("res://physics/truck.gd")
const Driver=preload("res://vehicle/driver.gd")
const Drive=preload("res://physics/powertrain.gd")
const Ground=preload("res://physics/ground.gd")
const ANGLES:=[3.,6.,9.,14.,21.,32.,48.]
const LEVELS:=[.075,.135,.205]
var car:=Truck.new()
var pad:=StaticBody3D.new()
var driver:=Driver.new()
var cases:Array[Vector3]=[]
var id:=-1
var ticks:=0
var height:=0.
var angle:=0.
var lane:=0.
var direction:=1.
var max_g:=0.
var maximum:=0.
var lateral:=0.
var roll:=0.
var min_load:=INF
var holes:=0
var supported:=0
var peak_dv:=0.
var min_travel:=0.
var max_travel:=0.
var highest:=0.
var lowest:=INF
var overlap:=0
var failed:=0
var climbed:=false
var verbose:=false
var last_speed:=0.
var max_speed:=0.

func _block(at:Vector3,size_m:Vector3)->void:
	var collider:=CollisionShape3D.new()
	var shape:=BoxShape3D.new()
	shape.size=size_m
	collider.shape=shape
	collider.position=at
	pad.add_child(collider)

func _initialize()->void:
	_block(Vector3(0.,-1.,0.),Vector3(350.,2.,120.))
	for i in LEVELS.size():
		var h:float=LEVELS[i]
		_block(Vector3(i*62.+14.,h*.5,0.),Vector3(28.,h,110.))
		for a in ANGLES:cases.append(Vector3(i,a,1.))
		cases.append(Vector3(i,6.,-1.))
		cases.append(Vector3(i,21.,-1.))
	var args:=OS.get_cmdline_user_args()
	if not args.is_empty():
		cases.clear()
		verbose=true
		for a in args:cases.append(Vector3(2,a.to_float(),1.))
	root.add_child(pad)
	root.add_child(car)
	car.terrain=func(_p:Vector3)->int:return Ground.ROCK
	call_deferred("_next")

func _next()->void:
	id+=1
	if id>=cases.size():
		print("curb %d cases, %d failed"%[cases.size(),failed])
		quit(1 if failed else 0)
		return
	var test:=cases[id]
	angle=test.y
	direction=test.z
	height=LEVELS[int(test.x)]
	lane=test.x*62.+(28. if direction<0. else 0.)
	var base:=Basis(Vector3.UP,-deg_to_rad(angle)*direction)
	# Fixed approach time, independent of yaw and mirror direction.
	var x:float=lane-direction*(.84*cos(deg_to_rad(angle))+.165+4.75*sin(deg_to_rad(angle)))
	car.recover(Transform3D(base,Vector3(x,.81,0.)))
	driver.reset()
	driver.crawl=true
	car.drive.mode=Drive.LOW
	car.drive.front_locked=false
	car.drive.rear_locked=true
	max_g=0.
	maximum=0.
	lateral=0.
	roll=0.
	min_load=INF
	holes=0
	supported=0
	peak_dv=0.
	min_travel=0.
	max_travel=0.
	highest=0.
	lowest=INF
	overlap=0
	climbed=false
	last_speed=0.
	max_speed=0.
	ticks=0

func _physics_process(dt:float)->bool:
	if id<0 or id>=cases.size():return false
	ticks+=1
	driver.apply_pedals(car,dt,1. if ticks>=102 else 0.,0.)
	if ticks<140:return false
	var w:=car.wheels[1 if direction>0. else 0]
	var mid:=car.transform*(w.mount+Vector3.UP*w.travel)
	var x:float=(mid.x-lane)*direction
	max_speed=maxf(max_speed,car.speed)
	if mid.y>.375+height and x>-.094: climbed=true
	highest=maxf(highest,mid.y)
	lowest=minf(lowest,mid.y)
	if w.floor_load>85.:overlap+=1
	max_g=maxf(max_g,absf(car.g_force.y))
	peak_dv=maxf(peak_dv,absf(car.linear_velocity.y-last_speed))
	last_speed=car.linear_velocity.y
	roll=maxf(roll,absf(rad_to_deg(car.rotation.z)))
	maximum=maxf(maximum,w.load_n)
	min_load=minf(min_load,w.load_n)
	min_travel=minf(min_travel,w.travel)
	max_travel=maxf(max_travel,w.travel)
	lateral=maxf(lateral,absf(w.force.x))
	if w.load_n<2.:holes+=1
	if w.tread.secondary>.08:supported+=1
	if verbose and ticks%3==0 and absf(x+.125)<.125:
		print("t%.3f x%+.4f hub%.3f travel %+.3f side%.2f normal x%.2f load %.1f kN lat%+.1f kN g%+.2f speed%.2f"%[ticks*dt,x,mid.y,w.travel,w.tread.secondary,w.normal.x,w.load_n*.001,w.force.x*.001,car.g_force.y,car.speed])
	if ticks>948 or x>.87 or car.basis.y.y<.5:
		print("h%3d %3d°  climb %-5s maxH %.3f x%+.2f m v%.2f  load %.2f..%.2f kN lat%.2f kN  stroke %+.0f..%.0f mm g%.2f dv%.2f roll %.1f° air %d side %d"%[
			roundi(height*1000.),roundi(angle*direction),climbed,highest,x,max_speed,min_load*.001,maximum*.001,lateral*.001,min_travel*1000.,max_travel*1000.,max_g,peak_dv,roll,holes,supported])
		if verbose:print("lowest ",lowest," overlapping contacts ",overlap)
		var edge_failure:bool=height>.18 and angle in [6.,9.,14.] and (overlap<2 or lowest<.36 or maximum>18000.)
		var expected_climb:bool=angle>=21. or (height<.1 and angle>=14.)
		if edge_failure or maximum>28000. or max_g>1.6 or roll>18. or peak_dv>.31 or (expected_climb and not climbed):
			printerr("FAIL curb ",cases[id])
			failed+=1
		_next()
	return false

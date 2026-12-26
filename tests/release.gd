extends "res://tests/handling.gd"
## Reproduce the 2.2 s hard-stop release and sweep across both sides of
## that timing. Keep the human pedal distinct from hydraulic response.
var effort:=1.
var duration:=0.
var residual_speed:=0.
var line:=-1.
var contact_start:=.0
var drift:=.0
var pressure:=.0
var crossed:=false
var stopped:=false
var monotone:=true
var reapply:=0.
var start_time:=0.
var rolling_brake:=0.
var last_p:=1.e9

func _initialize()->void:
	map.render=false
	root.add_child(map)
	root.add_child(car)
	car.terrain=map.sample
	call_deferred("_setup")

func _setup()->void:
	if index>=19:
		print("release %d cases, %d failed"%[index,failed])
		quit(1 if failed else 0)
		return
	stage.jump(5)
	car.drive.mode=1
	car.drive.auto_shift=true
	driver.reset()
	tick=0
	peak=0.
	line=-1.
	drift=0.
	stopped=false
	monotone=true
	crossed=false
	reapply=0.
	rolling_brake=0.
	duration=(257.+float(index))/120.
	effort=1.
	start_time=4.5
	if index>=15:
		effort=[.23,.38,.56,.82][index-15]
		start_time=1.9
		duration=4.
	current="hold%.2f"%effort if index>=15 else "lift%.4f"%duration

func _physics_process(dt:float)->bool:
	if tick<0 or index>=19:return false
	tick+=1
	var t:=tick/120.-1.
	var v:=car.speed*3.6
	var p:=car.position.x
	var centre:=p-car.basis.y.x*Truck.CG_HEIGHT
	var gas:=1. if t>=0. and t<=start_time else 0.
	var lifted:=tick>120+roundi(120.*(start_time+duration))
	var user:=effort if t>start_time and not lifted else .0
	if lifted:
		if line<0.:
			line=t
			started(centre,p,v)
		drift=minf(drift,centre-contact_start)
		monotone=monotone and car.braking<=pressure+.0001
		pressure=car.braking
		if car.braked_to_rest:crossed=true
	driver.apply_pedals(car,dt,gas,user)
	stage.update(dt)
	if line<0.:return false
	reapply=maxf(reapply,car.brake)
	if not crossed:rolling_brake=maxf(rolling_brake,car.brake)
	var s:=t-line
	if absf(s-.38)<.004:residual_speed=v
	if absf(s-1.3)<.004:v_delta=v
	if s<5.4:return false
	var distance:=centre-contact_start
	print("%s v%.2f -> %.2f -> %.3f km/h length %.4f m ground %.4f m drift %.4f m brake %.3f stopped %s first_hold %s"%[current,release,v_delta,v,p-last_x,distance,drift,reapply,stopped,crossed])
	check(monotone,"no pressure added after release")
	check(car.drive.gear==1 and car.brake<.01,"no false reverse or permanent hold")
	if index<15:
		check(not stopped and rolling_brake<.0001,"never clamp a rolling release")
		check(release>0. and distance>-.02 and drift>-.022,"contact plane advances")
		check(distance<=last_p+.035,"release distance decreases with later lift")
		last_p=distance
		# At fixed brake duration the release velocity depends on engine,
		# tyres and ABS. Check coast distance against the actual velocity.
		if release>2.28:
			var remaining:=maxf(0.,release/3.6-.50)
			var expected:=.025+remaining*remaining/(2.*.14)
			check(residual_speed>0. and residual_speed<release and v_delta>-.08,"preserve rolling release")
			check(distance>expected*.56 and distance<expected*1.46+.06,"coast distance versus release speed")
		if index==7:
			print("timed lift %.3f km/h after 380 ms"%residual_speed)
			check(release>2.28 and reapply<.0001,"2.2 second lift retains momentum")
	else:
		check(stopped and reapply>.15 and reapply<=effort+.0001,"retain actual stop pressure only")
		check(absf(distance)<.025 and absf(v)<.09,"stay parked")
	index+=1
	_setup()
	return false

func started(centre:float,p:float,v:float)->void:
	contact_start=centre
	last_x=p
	release=v
	v_delta=0.
	residual_speed=0.
	pressure=car.braking
	stopped=car.braked_to_rest


extends SceneTree
## Road dynamics test pad. Feedback acts solely through steering and pedals.
## Procedures are comparable in scale to published tests, not reproductions
## of any manufacturer's measurement protocol or electronic aids.
const Truck=preload("res://physics/truck.gd")
const Driver=preload("res://vehicle/driver.gd")
const Drive=preload("res://physics/powertrain.gd")
const Ground=preload("res://physics/ground.gd")
const PAD:=45.72
const MPH:=.44704
var car:=Truck.new()
var driver:=Driver.new()
var cases:=["sprint","u_2h","u_4l","u_left","u_lock","pad_dry","pad_ccw","pad_wet","pad_gravel"]
var results:={}
var idx:=-1
var mode:=""
var failed:=0
var ticks:=0
var verbose:=false
var d:=1.
var grip:=Ground.ROAD
var spun:=0.
var widest:=-1e6
var narrowest:=1e6
var last_speed:=0.
var brake_at:=INF
var launch:=0.
var peak:=0.
var peak_roll:=0.
var target:=0.
var max_drift:=0.
var duration:=0.
var history:Array[Vector3]=[]
var sums:=Vector3.ZERO
var peak_radial:=0.
var history_index:=0
const WINDOW:=240
var ramp:=0.
var high:=0.
var integ:=0.
var slow:=0.
var off_time:=0.

func _initialize()->void:
	var floor_body:=StaticBody3D.new()
	var col:=CollisionShape3D.new()
	var box:=BoxShape3D.new()
	box.size=Vector3(500,2,1200)
	col.shape=box
	col.position.y=-1.
	floor_body.add_child(col)
	root.add_child(floor_body)
	root.add_child(car)
	car.terrain=func(_p:Vector3)->int:return grip
	if not OS.get_cmdline_user_args().is_empty():
		cases.assign(OS.get_cmdline_user_args())
		verbose=true
	call_deferred("_next")

func check(ok:bool,what:String)->void:
	if not ok:
		failed+=1
		printerr("FAIL ",mode," ",what)

func _next()->void:
	idx+=1
	if idx>=cases.size():
		if results.has("u_left") and results.has("u_4l"):check(absf(results.u_left-results.u_4l)<.12,"steering symmetry")
		if results.has("pad_dry") and results.has("pad_ccw"):check(absf(results.pad_dry-results.pad_ccw)<.045,"lateral symmetry")
		if results.has("pad_dry") and results.has("pad_wet"):check(results.pad_wet+.06<results.pad_dry,"wet cornering loss")
		print("road %d cases, %d failed"%[idx,failed])
		quit(1 if failed else 0)
		return
	mode=cases[idx]
	ticks=0
	driver.reset()
	spun=0.
	peak_roll=0.
	narrowest=1e6
	widest=-1e6
	last_speed=0.
	brake_at=INF
	launch=0.
	peak=0.
	history.clear()
	sums=Vector3.ZERO
	history_index=0
	peak_radial=0.
	duration=0.
	ramp=0.
	high=0.
	integ=0.
	slow=0.
	off_time=0.
	max_drift=0.
	d=-1. if mode in ["u_left","pad_ccw"] else 1.
	grip=Ground.GRAVEL if mode=="pad_gravel" else Ground.ROAD
	car.drive.mode=Drive.REAR if mode=="u_2h" else (Drive.LOW if mode.begins_with("u_") else Drive.FOUR)
	car.drive.auto_shift=true
	car.drive.front_locked=mode=="u_lock"
	car.drive.rear_locked=mode=="u_lock"
	car.wetness=1. if mode=="pad_wet" else 0.
	car.recover(Transform3D(Basis.IDENTITY,Vector3(-PAD*d if mode.begins_with("pad") else 0.,.78,0.)))

func _physics_process(dt:float)->bool:
	if idx<0 or idx>=cases.size():return false
	ticks+=1
	var t:=ticks/120.-1.15
	if t<0.:
		driver.apply_pedals(car,dt,0.,0.)
		if mode.begins_with("u_"):car.steering=d
		return false
	var v:=car.speed
	var roll:=absf(rad_to_deg(car.rotation.z))
	peak_roll=maxf(peak_roll,roll)
	if t>65. or car.basis.y.y<.5:
		check(false,"timeout / rollover")
		_next()
		return false
	if mode=="sprint":
		if v>=MPH*60. and launch==0.:
			launch=t-dt*(v-MPH*60.)/maxf(.001,v-last_speed)
		if v>=MPH*70. and brake_at==INF:
			brake_at=-car.position.z
		driver.apply_pedals(car,dt,1. if brake_at==INF else 0.,0. if brake_at==INF else 1.)
		if brake_at!=INF and v<.035:
			var dist:float=-car.position.z-brake_at
			print("sprint 0–60mph %.2fs brake 70–0 %.2fm (%.1f ft)"%[launch,dist,dist/.3048])
			check(launch>6. and launch<9.3 and dist>51. and dist<68.,"longitudinal baseline")
			_next()
	elif mode.begins_with("u_"):
		car.steering=d
		var error:=1.5-v
		integ=clampf(integ+error*dt*.24,-.14,.22)
		var pedal:=(.21 if car.drive.mode==Drive.REAR else .095)+integ+error*.38
		driver.apply_pedals(car,dt,clampf(pedal,0.,.42),clampf(-pedal,0.,.36))
		if t>5.:
			var wheel:=car.wheels[0 if d>0. else 1]
			var spot:=car.transform*wheel.mount
			spun+=absf(car.angular_velocity.dot(car.basis.y))*dt
			narrowest=minf(narrowest,spot.x)
			widest=maxf(widest,spot.x)
			high+=v*dt
			duration+=dt
		if spun>TAU+.25:
			# Outside front tyre swept diameter, including its half-width.
			var curb:float=widest-narrowest+.284
			print("%-12s %.2fm v%.2fkm/h lock %.1f° outer %.1f° inner %.1f°"%[mode,curb,high/duration*3.6,absf(rad_to_deg(car.rack)),absf(rad_to_deg(car.wheels[0 if d>0. else 1].steer)),absf(rad_to_deg(car.wheels[1 if d>0. else 0].steer))])
			results[mode]=curb
			check(curb>10.8 and curb<(18. if mode=="u_lock" else 13.6),"low-speed turning circle")
			_next()
	else:
		_pad(dt,t)
	last_speed=v
	return false

func _pad(dt:float,t:float)->void:
	var p:=Vector2(car.position.x,car.position.z)
	var velocity:=Vector2(car.linear_velocity.x,car.linear_velocity.z)
	var speed:=velocity.length()
	var radial:=p.normalized()
	var dist:=p.length()-PAD
	var look:=clampf(speed*.78+3.,6.,18.)
	var goal:=radial.rotated(d*look/PAD)*PAD
	var gap:=goal-p
	var local:=car.basis.inverse()*Vector3(gap.x,0.,gap.y)
	var angle:=atan(2.*Truck.BASE*local.x/gap.length_squared())
	# A little integral feedback takes out steady understeer. The controller
	# cannot change the maximum steering angle or force the car onto the path.
	if speed>3.:
		integ=clampf(integ+dist*dt*.009,-.08,.11)
	car.steering=clampf((angle+integ*d)*(1.+.015*car.speed*car.speed)/.593,-1.,1.)
	target=minf(23.,6.+maxf(0.,t-4.)*.48)
	var error:=target-speed
	slow=clampf(slow+error*dt*.15,-.27,.58)
	var pedal:=.22+slow+.24*error
	driver.apply_pedals(car,dt,clampf(pedal,0.,.85),clampf(-pedal,0.,.36))
	var lat:=speed*speed/(PAD*9.81)
	if absf(dist)<1.05 and t>5.:
		# Two continuous seconds inside the 2.1 m wide lane. Retain
		# both speed-derived lateral demand and acceleration from wheel forces.
		var point:=Vector3(speed,lat,absf(car.g_force.x))
		if history.size()<WINDOW:
			history.append(point)
		else:
			sums-=history[history_index]
			history[history_index]=point
			history_index=(history_index+1)%WINDOW
		sums+=point
		if history.size()==WINDOW:
			if sums.y/WINDOW>peak:
				peak=sums.y/WINDOW
				peak_radial=sums.z/WINDOW
				high=sums.x/WINDOW
			max_drift=maxf(max_drift,absf(rad_to_deg(atan2(car.linear_velocity.dot(car.basis.x),maxf(.1,car.speed)))))
	else:
		history.clear()
		sums=Vector3.ZERO
		history_index=0
	if absf(dist)>1.5 and t>5.:off_time+=dt
	else:off_time=0.
	if verbose and ticks%120==0:
		print("%5.1f s km/h %4.1f radial %+5.2f m steering %+5.1f° demand %.2f g actual %.2f g beta %.2f° roll %.2f°"%[t,speed*3.6,dist,-rad_to_deg(car.rack),lat,absf(car.g_force.x),rad_to_deg(atan2(car.linear_velocity.dot(car.basis.x),maxf(.1,car.speed))),rad_to_deg(car.rotation.z)])
	if off_time>.7 or t>48. or absf(dist)>4.5 or absf(rad_to_deg(car.rotation.z))>21.:
		results[mode]=peak
		print("%-12s 300ft pad highest sustained %.3f g (sensed %.3f g), %.1f km/h, sideslip %.1f° roll %.1f°"%[mode,peak,peak_radial,high*3.6,max_drift,peak_roll])
		var bounds:=Vector2(.685,.82) if mode in ["pad_dry","pad_ccw"] else Vector2(.45,.79)
		check(peak>bounds.x and peak<bounds.y and max_drift<15.,"steady cornering limit")
		_next()

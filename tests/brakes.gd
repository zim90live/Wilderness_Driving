extends SceneTree
## Disc dynamometer work checks and complete vehicle tests. Release the
## vehicle at the top of a real slope and use the service brake alone.
const Truck=preload("res://physics/truck.gd")
const Disc=preload("res://physics/disc.gd")
const Ground=preload("res://physics/ground.gd")
const Drive=preload("res://physics/powertrain.gd")
const Wheel=preload("res://physics/wheel.gd")
var car:=Truck.new()
var floor_body:=StaticBody3D.new()
var failed:=0
var count:=0
var tick:=0
var idx:=-1
var cases:=["rest","service","high","low","repeat"]
var test:=""
var bias:=0.
var high_work:=0.
var entry:=0.
var first:=0.
var highest:=0.
var shortest:=0.
var slow:=false
var v_min:=99.
var v_max:=0.
var energy:=0.
var cycle:=0
var degradation:=1.
var time:=0.
var console:=false
var peak_watts:=0.

func check(ok:bool,note:String)->void:
	count+=1
	if not ok:
		failed+=1
		printerr("FAIL ",test," ",note)
	else:print("pass ",note)

func soak(disc:Disc,seconds:float,moment:float,velocity:float,immersion:=-10.,rain:=0.)->void:
	var dt:=1./120.
	for i in roundi(seconds*120.):
		var s:=velocity/.41
		for j in 6:disc.friction(dt/6.,moment,s,s)
		disc.update(dt,s,velocity,rain,immersion)

func _bench()->void:
	var rotor:=Disc.new(true)
	var twin:=Disc.new(true)
	soak(rotor,2.,720.,16.4)
	soak(twin,2.,720.,-16.4)
	check(absf(rotor.heat_j-57600.)<.01 and absf(rotor.power_kw-28.8)<.005,"constant power")
	check(absf(twin.heat_j-rotor.heat_j)<.01,"symmetry in reverse")
	check(rotor.surface>rotor.core and absf(rotor.heat_j-rotor.stored_energy()-rotor.removed_j)<.01,"heat balance")
	soak(rotor,40.,0.,21.)
	soak(twin,40.,1500.,0.)
	check(twin.heat_j-rotor.heat_j<.001 and twin.surface>rotor.surface+1.,"no stationary work and speed dependent cooling")
	rotor.reset()
	soak(rotor,8.,1850.,24.6)
	print("dyno hot ",rotor.surface," core ",rotor.core," work ",rotor.heat_j," factor ",rotor.capacity)
	check(rotor.surface>500. and rotor.capacity<.59,"fade")
	soak(rotor,110.,0.,21.)
	check(rotor.surface<270. and rotor.fade>.99,"recovery when cooled")
	rotor.reset()
	soak(rotor,3.,0.,6.,.15)
	print("submerged film ",rotor.film," factor ",rotor.capacity)
	check(rotor.film>.91 and rotor.capacity<.65,"deep ford")
	soak(rotor,.8,590.,11.)
	check(rotor.film<.025 and rotor.capacity>.98,"wiping and recovery")
	rotor.reset()
	soak(rotor,20.,0.,13.,-1.,1.)
	print("heavy rain ",rotor.film," factor ",rotor.capacity)
	check(rotor.capacity>.81 and rotor.capacity<.98,"rain film")
	rotor.reset()
	rotor.friction(.02,230.,10.,-10.)
	rotor.update(.02,-10.,4.,0.,-1.)
	check(absf(rotor.heat_j-23.)<.001,"reverse crossing integrates absolute speed")
	rotor.reset()
	check(rotor.capacity==1. and rotor.heat_j==0. and rotor.core==24. and rotor.film==0.,"cold reset")

func _initialize()->void:
	_bench()
	var col:=CollisionShape3D.new()
	var shape:=BoxShape3D.new()
	shape.size=Vector3(600.,3.,9000.)
	col.shape=shape
	col.position=Vector3(0.,-1.5,0.)
	floor_body.add_child(col)
	root.add_child(floor_body)
	root.add_child(car)
	car.terrain=func(_p:Vector3)->int:return Ground.ROAD
	var args:=OS.get_cmdline_user_args()
	if not args.is_empty():cases.assign(args);console=true
	call_deferred("_next")

func _next()->void:
	idx+=1
	if idx>=cases.size():
		print("brakes %d cases, %d failed"%[count,failed])
		quit(1 if failed else 0)
		return
	test=cases[idx]
	var descent:=test in ["low","high"]
	floor_body.rotation.x=deg_to_rad(-12.) if descent else 0.
	car.drive.mode=Drive.LOW if test=="low" else Drive.FOUR
	car.drive.auto_shift=not descent
	car.recover(Transform3D(floor_body.basis,floor_body.basis.y*.79))
	if descent:car.drive.shift(3)
	tick=0
	bias=0.
	v_min=99.
	v_max=0.
	first=0.
	shortest=1.e6
	entry=0.
	energy=0.
	highest=0.
	degradation=1.
	peak_watts=0.
	slow=false
	cycle=0
	time=0.

func _physics_process(dt:float)->bool:
	if idx<0 or idx>=cases.size():return false
	tick+=1
	time=tick*dt-1.
	var speed:=car.speed
	var x:=-car.position.dot(floor_body.basis.z)
	car.throttle=0.
	car.brake=1.
	if time<0.:return false
	var heat:=0.
	var error:=0.
	var power:=0.
	for w in car.wheels:
		heat+=w.disc.heat_j
		error+=absf(w.disc.heat_j-w.disc.stored_energy()-w.disc.removed_j)
		highest=maxf(highest,w.disc.surface)
		degradation=minf(degradation,w.disc.capacity)
		power+=w.disc.power_kw
	peak_watts=maxf(peak_watts,power)
	if console and tick%240==0:
		print("%5.1fs %.0fm %.2fm/s rpm%d t%.1f/%.1f %.0fkW bias%.3f total%.0fkJ"%[time,x,speed,car.drive.rpm,car.wheels[0].disc.surface,car.wheels[0].disc.core,power,bias,heat/1000.])
	match test:
		"rest":
			if time<4.:return false
			check(absf(x)<.03 and heat<.1,"no heat in park")
		"high","low":
			var e:=speed-12.
			if absf(e)<2.5:bias=clampf(bias+e*.25*dt,0.,.45)
			car.brake=clampf(bias+e*.19,0.,1.)
			if x>180.:
				v_min=minf(v_min,speed)
				v_max=maxf(v_max,speed)
			if time<110. and x<780.:return false
			print("grade ",test," x %.1f v %.3f..%.3f m/s work %.1f kJ peak %.1f C rpm %d"%[x,v_min,v_max,heat*.001,highest,car.drive.rpm])
			check(x>=780. and v_min>11.86 and v_max<12.14,"controlled descent")
			if test=="high":high_work=heat
			if test=="low" and high_work>0.:check(heat<.78*high_work and heat>150000.,"low range engine braking saves heat")
		"service","repeat":
			var end:=false
			var target:=80. if test=="service" else 110.
			if not slow and speed*3.6<target:
				car.throttle=1.
				car.brake=0.
			elif not slow:
				slow=true
				entry=x
				energy=.5*car.mass*speed*speed+.5*Drive.INERTIA*(car.drive.rpm/Drive.RPM)**2
				for w in car.wheels:energy+=.5*w.spin*w.spin*Wheel.INERTIA
			if slow and speed<.08:
				cycle+=1
				var distance:=x-entry
				if cycle==1:first=distance
				shortest=minf(shortest,distance)
				print("%s %d stop %.2fm temp %.1f/%.1f C core %.1f C capacity %.2f total %.2f kJ"%[test,cycle,distance,car.wheels[0].disc.surface,car.wheels[2].disc.surface,car.wheels[0].disc.core,degradation,heat/1000.])
				if test=="service":
					check(heat<energy and heat>energy*.58,"road energy bound")
					check(highest<290. and degradation>.99 and distance>29. and distance<32.,"single cold stop")
					check(car.wheels[0].disc.heat_j>car.wheels[2].disc.heat_j and absf(car.wheels[1].disc.heat_j-car.wheels[0].disc.heat_j)<1000.,"front share and symmetry")
					end=true
				elif cycle>=9:
					check(degradation<.80 and highest>380. and shortest>48.,"repeated hot stops")
					check(distance>first+.2 and distance<first+8.,"late stop grows with fade")
					end=true
				slow=false
			if not end and time<175.:return false
			if not end:check(false,"timeout")
		_:check(false,"unknown")
	print(test," peak kW %.2f energy error %.8f J"%[peak_watts,error])
	check(error<.05 and is_finite(heat),"thermal balance")
	_next()
	return false

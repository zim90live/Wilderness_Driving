extends SceneTree
## Bench tests for clutch work, stalls, starts and engine braking. All runs
## use the same vehicle, with no forced engine or wheel speed on launch.
const Truck=preload("res://physics/truck.gd")
const Driver=preload("res://vehicle/driver.gd")
const Drive=preload("res://physics/powertrain.gd")
const Ground=preload("res://physics/ground.gd")
var car:=Truck.new()
var driver:=Driver.new()
var cases:=["neutral","stop","dump","gentle","launch","low","reverse","shift","bite","restart","clutchstop","brakestall","grade","hot","hold","pushstart"]
var idx:=-1
var test:=""
var ticks:=0
var grade:=0.
var maximum:=0.
var minimum:=1.e4
var peak_rpm:=0.
var peak_heat:=0.
var peak_work:=0.
var max_temp:=0.
var min_fade:=1.
var drift:=0.
var start_time:=0.
var lit_time:=0.
var max_g:=0.
var max_slip:=0.
var stall_time:=0.
var last_energy:=0.
var failed:=0
var bad:=false
var verbose:=false
var slope:=StaticBody3D.new()

func _initialize()->void:
	var col:=CollisionShape3D.new()
	var box:=BoxShape3D.new()
	box.size=Vector3(460.,3.,2500.)
	col.shape=box
	col.position=Vector3(0.,-1.5,0.)
	slope.add_child(col)
	root.add_child(slope)
	root.add_child(car)
	car.terrain=func(_p:Vector3)->int:return Ground.ROAD
	var args:=OS.get_cmdline_user_args()
	if args.size():
		cases.assign(args)
		verbose=true
	call_deferred("_begin")

func verify(ok:bool,reason:String)->void:
	if ok or bad:return
	printerr("FAIL clutch ",test," ",reason," tick ",ticks)
	bad=true
	failed+=1

func _begin()->void:
	idx+=1
	if idx>=cases.size():
		print("clutch %d cases, %d failed"%[cases.size(),failed])
		quit(1 if failed else 0)
		return
	test=cases[idx]
	grade=deg_to_rad(15. if test=="grade" else 0.)
	slope.rotation.x=grade
	car.drive.select_clutch(true)
	car.recover(Transform3D(slope.basis,slope.basis.y*.782))
	car.drive.mode=Drive.LOW if test in ["low","grade"] else Drive.FOUR
	driver.reset()
	driver.hold=false
	ticks=0
	maximum=0.
	minimum=1.e4
	peak_rpm=0.
	peak_heat=0.
	peak_work=0.
	max_temp=0.
	min_fade=1.
	start_time=0.
	lit_time=0.
	max_g=0.
	max_slip=0.
	drift=0.
	stall_time=0.
	last_energy=0.
	bad=false

func _physics_process(dt:float)->bool:
	if idx<0 or idx>=cases.size():return false
	var d:=car.drive
	var m:=d.manual
	ticks+=1
	# Full pedal depression during selection, then choose a release profile.
	var t:=(ticks-120)*dt
	var time_limit:=4.2
	var gas:=0.
	var stop:=1. if t<-.13 else 0.
	m.request=1. if t<0. else 0.
	m.careful=false
	car.handbrake=false
	if ticks==70 and test!="neutral":
		var gear:=-1 if test=="reverse" else (3 if test=="dump" else 1)
		var result:=d.manual_shift(gear,0.,false)
		verify(result.is_empty() and d.gear==gear,"gear selection")
	match test:
		"neutral":
			gas=.7 if t>=0. and t<1.25 else 0.
		"stop","restart","pushstart":
			stop=1.
			if t>1.3 and test=="restart":
				m.request=1.
				if start_time==0. and t>1.66:
					start_time=t
					verify(m.crank(false,d.flooded),"starter rejected with clutch open")
				if not m.stalled and lit_time==0.:lit_time=t
			if test=="pushstart" and t>1.55:
				stop=0.
				if ticks==322:
					# External tow on the body. Wheels must spin up the flywheel.
					car.apply_central_impulse(Vector3.FORWARD*car.mass*6.)
				if not m.stalled and lit_time==0.:lit_time=t
		"dump":pass
		"launch","gentle","reverse","low","grade","shift","brakestall","clutchstop":
			m.careful=test!="launch"
			gas=(.7 if test in ["grade","launch"] else .32) if t>=-.13 else 0.
			if test=="grade":car.handbrake=t<.5
			if test=="shift":
				if t>=-.13:gas=.62
				time_limit=6.1
				if ticks>=480 and ticks<544:
					gas=0.
					m.request=1.
				if ticks==508:verify(d.manual_shift(2,car.speed,false).is_empty(),"declutch for second")
			if test in ["brakestall","clutchstop"] and t>3.40:
				gas=0.
				if test=="clutchstop":m.request=1.
				stop=1.
				time_limit=5.
		"bite":
			stop=1.
			if t>=0.:m.request=.54
			gas=.21 if t>=0. else 0.
			time_limit=2.25
		"hot","hold":
			stop=1.
			time_limit=37.5
			if t>0. and t<26.:
				m.request=.436 if test=="hold" else (1. if t<.55 else .489)
				gas=.88
			else:m.request=1.
		_:
			verify(false,"unknown case")
	driver.apply_pedals(car,dt,gas,stop)
	if t<-.1:return false
	var v:=car.speed*3.6
	var offset:=-slope.basis.z.dot(car.position)
	drift=maxf(drift,absf(offset))
	maximum=maxf(maximum,v)
	minimum=minf(minimum,v)
	peak_rpm=maxf(peak_rpm,d.rpm)
	peak_heat=maxf(peak_heat,m.slip_kw)
	max_temp=maxf(max_temp,m.temperature)
	min_fade=minf(min_fade,m.fade)
	peak_work=maxf(peak_work,m.energy_j)
	max_g=maxf(max_g,absf(car.g_force.z))
	max_slip=maxf(max_slip,absf(m.slip_rpm))
	if m.stalled and stall_time==0.:stall_time=t
	verify(m.energy_j>=last_energy and is_finite(m.energy_j) and d.rpm>=0. and d.clutch<=1.,"bounds")
	last_energy=m.energy_j
	if verbose and ticks%(120 if test=="hot" else 24)==0:
		print("%.2f v%.2f z%.2f rpm%4d throttle%.2f gear%d pedal%.2f clamp%.2f gearNm%.0f slip%.0f power%.1f kW work%.1f kJ temp%.1f stalled%s"%[t,v,offset,roundi(d.rpm),gas,d.gear,m.pedal,d.clutch,d.driveline_nm,m.slip_rpm,m.slip_kw,m.energy_j*.001,m.temperature,m.stalled])
	if t<time_limit:return false
	print("%-11s gear%2d z%6.2f m v%+.2f min%.1f max%.1f rpm%4d peak%.0f g%.2f stall%.2f crank%.2f slip%.1f kW energy%.1f kJ T%.1f max%.1f fade%.2f"%[test,d.gear,offset,v,minimum,maximum,roundi(d.rpm),peak_rpm,max_g,stall_time,lit_time-start_time,peak_heat,peak_work*.001,m.temperature,max_temp,min_fade])
	match test:
		"neutral":verify(d.gear==0 and absf(offset)<.025 and peak_rpm>5000. and peak_work==0.,"neutral torque")
		"stop","dump":verify(m.stalled and stall_time<1.5 and d.rpm<30. and absf(offset)<1.,"load stall")
		"restart":verify(not m.stalled and stall_time>0. and lit_time-start_time>.18 and absf(d.rpm-810.)<10.,"starter")
		"pushstart":verify(stall_time>0. and lit_time>1.55 and peak_rpm>1200.,"wheel-driven start")
		"bite":verify(not m.stalled and absf(offset)<.08 and peak_heat>3. and peak_work>7200.,"partial engagement")
		"gentle","launch","low","grade","shift":
			verify(stall_time==0. and offset>3. and v>6. and d.clutch>.97 and peak_work>430.,"launch and lock")
			if test=="shift":verify(d.gear==2 and v>20.,"upshift")
		"clutchstop","brakestall":
			verify(maximum>10. and absf(v)<.15 and m.stalled==(test=="brakestall"),"stop in gear")
		"reverse":verify(v< -7. and offset< -3. and stall_time==0.,"reverse")
		"hot","hold":
			print("brake drift %.3f mm"%(drift*1000.))
			verify(drift<.005 and m.slip_kw<.01,"static brake")
			if test=="hot":
				verify(max_temp>176. and m.temperature<max_temp-4. and min_fade<.98,"heat and cool")
				var before:=m.temperature
				d.select_clutch(false)
				d.select_clutch(true)
				verify(m.fade<.98 and m.temperature==before and m.energy_j==last_energy,"changing controls preserves heat")
	_begin()
	return false

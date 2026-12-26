extends SceneTree
## Controlled comparison at identical pedal travel. Pad conditions are
## established on the discs at a defined test line, before brake application.
const Truck=preload("res://physics/truck.gd")
const Ground=preload("res://physics/ground.gd")
var car:=Truck.new()
var cases:=["cold","wet","hot","cooled","park","noaid","loaded","traction","wading"]
var index:=-1
var name:=""
var tick:=0
var entry:=0.
var speed:=0.
var heat:=0.
var first_force:=0.
var elapsed:=0.
var ramp:=0.
var cold:=0.
var warm:=0.
var cold_torque:=0.
var failed:=0
var count:=0
var work0:=0.
var init_film:=0.
var measured:=false
var peak_force:=0.
var film_time:=0.

func check(ok:bool,why:String)->void:
	count+=1
	if not ok:
		failed+=1
		printerr("FAIL ",name," ",why)
	else:print("pass ",why)

func _initialize()->void:
	var body:=StaticBody3D.new()
	var col:=CollisionShape3D.new()
	var box:=BoxShape3D.new()
	box.size=Vector3(200.,1.,1400.)
	col.position.y=-.5
	col.shape=box
	body.add_child(col)
	root.add_child(body)
	root.add_child(car)
	car.terrain=func(p:Vector3)->int:return Ground.MUD if name=="traction" and p.x<0. else Ground.ROAD
	if not OS.get_cmdline_user_args().is_empty():cases.assign(OS.get_cmdline_user_args())
	call_deferred("_begin")

func _begin()->void:
	index+=1
	if index>=cases.size():
		print("brake_response %d cases, %d failed"%[count,failed])
		quit(1 if failed else 0)
		return
	name=cases[index]
	tick=0
	car.drive.select_clutch(name=="loaded")
	car.water.level=.36 if name=="wading" else -INF
	car.recover(Transform3D(Basis.IDENTITY,Vector3.UP*.78))
	car.drive.mode=1
	car.drive.aids=name!="noaid"
	entry=0.
	first_force=0.
	elapsed=0.
	heat=0.
	ramp=0.
	measured=false
	peak_force=0.
	work0=0.
	film_time=0.

func _physics_process(dt:float)->bool:
	if index<0 or index>=cases.size():return false
	tick+=1
	var t:=tick*dt-1.
	car.throttle=0.
	car.brake=1.
	car.handbrake=false
	var d:=car.drive
	var m:=d.manual
	if t<0.:
		m.request=1.
		return false
	heat=0.
	var moment:=0.
	for w in car.wheels:
		heat+=w.disc.heat_j
		moment+=w.brake_torque
	var fl:=car.wheels[0].disc
	peak_force=maxf(peak_force,moment) if measured else 0.
	match name:
		"cold","wet","hot","cooled":
			if not measured and car.speed*3.6<80.:
				car.throttle=1.
				car.brake=0.
			else:
				if not measured:
					measured=true
					entry=-car.position.z
					work0=heat
					speed=car.speed
					for w in car.wheels:
						if name=="wet":w.disc.film=.99
						if name in ["hot","cooled"]:
							w.disc.surface=465.
							w.disc.core=390.
							if name=="cooled":
								for j in 3600:w.disc.update(.05,52.,20.,0.,-1.)
					init_film=fl.film
				elapsed+=dt
				car.brake=.39
				if elapsed<.135:first_force=maxf(first_force,moment)
				if fl.film>.05:film_time=elapsed
				if car.speed<.06:
					var dist:=-car.position.z-entry
					print("test %s v%.2f m/s stop %.2f m surface %.2f C brake torque %.0f..%.0f Nm heat %.1f kJ film time %.2f s"%[name,speed,dist,fl.surface,first_force,peak_force,(heat-work0)*.001,film_time])
					check(absf(speed-80./3.6)<.07 and heat>work0+180000.,"matched speed and positive work")
					match name:
						"cold":cold=dist;cold_torque=first_force
						"wet":
							check(first_force<.94*cold_torque and dist>cold+.25,"water reduces first application")
							check(film_time>.1 and film_time<.85 and fl.film<.0001,"water exits during stop")
						"hot":
							warm=dist
							check(dist>cold*1.23 and dist<cold*2.45,"hot test at same pedal")
						"cooled":check(absf(dist-cold)<.5 and dist<warm-5.,"cold torque returns")
					_begin()
					return false
		"park","noaid":
			car.throttle=1. if t<2. else 0.
			car.brake=0.
			if t>2. and not measured:
				work0=heat
				measured=true
			car.handbrake=t>2.
			if t>6.:
				print(name," service work before handbrake ",work0," after ",heat," delta ",heat-work0)
				check(absf(car.speed)<.1 and measured and heat-work0<.05,"mechanical handbrake isolated")
				_begin()
				return false
		"loaded":
			if tick==122:d.manual_shift(1,0.,true)
			car.throttle=.88
			m.request=1. if t<.5 else .489
			if t>6.:
				print("heat in clutch ",m.energy_j," service ",heat," distance ",car.position.z)
				check(m.energy_j>1.e5 and heat<20. and absf(car.position.z)<.01,"standing clutch slip does not heat brakes")
				_begin()
				return false
		"traction":
			car.brake=0.
			car.throttle=1.
			if t>4.:
				print("split traction work ",car.wheels[0].disc.heat_j," ",car.wheels[1].disc.heat_j," ",car.wheels[2].disc.heat_j," ",car.wheels[3].disc.heat_j)
				check(heat>20. and car.wheels[0].disc.heat_j+car.wheels[2].disc.heat_j>car.wheels[1].disc.heat_j+car.wheels[3].disc.heat_j,"traction control heats slipping side")
				_begin()
				return false
		"wading":
			if t>2.:
				print("water ",fl.water," film ",fl.film," capacity ",fl.capacity)
				check(fl.water>.07 and fl.film>.29 and fl.capacity>.99,"standing in water retains holding brake")
				_begin()
				return false
	if t>16.:
		check(false,"timeout")
		_begin()
	return false

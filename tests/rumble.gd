extends SceneTree
## Measure vibration envelopes without sending anything to a physical pad.
const Truck=preload("res://physics/truck.gd")
const Rumble=preload("res://vehicle/rumble.gd")
const Driver=preload("res://vehicle/driver.gd")
const Map=preload("res://world/terrain.gd")
const Stage=preload("res://world/stage.gd")
const Props=preload("res://world/props.gd")
var car:=Truck.new()
var map:=Map.new()
var stage:=Stage.new(map,car)
var driver:=Driver.new()
var rumble:=Rumble.new()
var failed:=0
var checked:=0
var step:=1./120.

func _initialize()->void:
	map.render=false
	root.add_child(map)
	root.add_child(car)
	car.terrain=map.sample
	call_deferred("_run")

func verify(pass_test:bool,name:String)->void:
	checked+=1
	if not pass_test:
		failed+=1
		printerr("FAIL ",name)
	else:print("pass ",name)

func _run()->void:
	# Feed one short event between 25 Hz output packets and check retention.
	rumble._settle=0.
	for w in car.wheels:w.load_n=5200.
	rumble.sample(car,step,1.)
	car.wheels[0].travel_speed=2.4
	var pulse:=rumble.sample(car,step,1.)
	car.wheels[0].travel_speed=0.
	for j in 5:pulse=pulse.max(rumble.sample(car,step,1.))
	verify(pulse.y>.5 and pulse.x==0.,"one-tick impact")
	for i in 90:rumble.sample(car,step,1.)
	verify(rumble.level.length()<.001,"returns to quiet")
	car.column.impulse_nm=186.
	rumble.sample(car,step,1.)
	verify(rumble.level.y<.001,"standard steering isolates rack pulse")
	car.column.mode=Truck.Rack.FEEDBACK
	rumble.sample(car,step,1.)
	verify(rumble.level.y>.38 and rumble.level.x==0.,"road mode sends rack kick to low motor")
	car.column.mode=Truck.Rack.ASSISTED
	car.column.clear()
	for i in 90:rumble.sample(car,step,1.)
	car.abs_active=true
	rumble.sample(car,step,.75)
	verify(rumble.level.x>.085 and rumble.level.y<.01,"separate anti-lock motor")
	car.abs_active=false
	car.wheels[0].spin=15.
	car.wheels[0].slide=.85
	rumble.sample(car,step,1.5)
	verify(rumble.level.x>.34,"spin when stuck")
	rumble.reset()
	car.wheels[0].load_n=0.
	rumble._settle=0.
	rumble.sample(car,step,1.)
	verify(rumble.level==Vector2.ZERO,"free wheel ignores slide")
	car.drive.manual.enabled=true
	car.drive.manual.stalled=true
	rumble.sample(car,step,1.)
	verify(rumble.level.y>.3 and rumble.level.x==0.,"engine stall")
	car.drive.select_clutch(false)
	rumble.reset()
	rumble._settle=0.
	car.underbody.knock=.85
	rumble.sample(car,step,1.)
	verify(rumble.level.y>.76 and rumble.level.x==0.,"housing impact low motor")
	rumble.reset()
	rumble._settle=0.
	car.underbody.knock=.0
	car.underbody.noise=.72
	rumble.sample(car,step,1.)
	verify(rumble.level.y>.12 and rumble.level.x>.31,"scraping spreads across motors")
	rumble.reset()
	rumble._settle=0.
	rumble.sample(car,step,.0)
	verify(rumble.level==Vector2.ZERO,"disabled metal contact")
	car.underbody.clear()
	car.drive.shaft.rear.kick=1.24
	rumble.sample(car,step,1.)
	verify(rumble.level.y>.18 and rumble.level.x==0.,"shaft take up")
	car.drive.shaft.clear()
	map.add_child(Props.new())
	for id in [5,7,9]:
		stage.jump(id)
		driver.reset()
		rumble.reset()
		if id==9:car.drive.mode=car.drive.LOW
		var peak:=Vector2.ZERO
		var avg:=Vector2.ZERO
		var shots:=0
		var idle:=0.
		var braking:=0.
		var packets:=0
		var interval_ok:=true
		for tick in 1320:
			await physics_frame
			driver.crawl=id==9
			var gas:=1. if tick>=160 and (tick<900 or id==9) else 0.
			var brake:=1. if tick>=900 and id!=9 else 0.
			driver.apply_pedals(car,step,gas,brake)
			var h:=rumble.sample(car,step,1.)
			if rumble.ready:packets+=1
			interval_ok=interval_ok and h.is_finite() and h.x>=0. and h.x<=1. and h.y>=0. and h.y<=1.
			if tick<158:idle=maxf(idle,h.length())
			elif brake>0.:braking=maxf(braking,h.x)
			elif rumble.ready:
				peak=peak.max(h)
				avg+=h
				shots+=1
		print("course ",id," idle ",idle," peak ",peak," avg ",avg/maxi(1,shots)," braking ",braking," packets ",packets," distance ",car.position.x)
		verify(interval_ok and abs(packets-275)<=1 and idle<.007,"bounded and quiet %d"%id)
		if id==5:verify(peak.y<.12 and braking>.22,"brake strip")
		if id==7:verify(peak.y>.17 and avg.y/maxi(1,shots)>.03,"washboard")
		if id==9:verify(peak.y>.24,"staggered blocks")
	print("rumble %d cases, %d failed"%[checked,failed])
	quit(1 if failed else 0)

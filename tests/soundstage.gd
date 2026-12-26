extends SceneTree
## Real audio thread test. A frozen rig lets each side spin in place, in isolation.
const Truck=preload("res://physics/truck.gd")
const Mix=preload("res://audio/vehicle_mix.gd")
const Ground=preload("res://physics/ground.gd")
var capture:=AudioEffectCapture.new()
var car:=Truck.new()
var mixer:=Mix.new()
var camera:=Camera3D.new()
var failed:=0
var peak:=0.

func _initialize() -> void:
	call_deferred("_start")

func check(condition: bool,title: String) -> void:
	if not condition:
		failed+=1
		printerr("FAIL ",title)

func sample(settle:=.26) -> Vector2:
	if settle>0.:await create_timer(settle).timeout
	capture.clear_buffer()
	await create_timer(.43).timeout
	var levels:=Vector2.ZERO
	var data:=capture.get_buffer(capture.get_frames_available())
	check(data.size()>1000,"audio thread running")
	for v in data:
		levels+=v*v
		peak=maxf(peak,maxf(absf(v.x),absf(v.y)))
	levels/=maxi(1,data.size())
	return Vector2(sqrt(levels.x),sqrt(levels.y))

func _start() -> void:
	var count:=AudioServer.bus_count
	capture.buffer_length=1.
	AudioServer.add_bus_effect(0,capture)
	root.add_child(camera)
	car.freeze=true
	root.add_child(car)
	mixer.car=car
	root.add_child(mixer)
	mixer.level=1.
	car.drive.rpm=0.
	car.drive.engine_load=0.
	for i in 3:
		var want:=i%2 if i!=2 else 1
		camera.rotation.y=PI if i==2 else 0.
		for j in 4:
			var w:=car.wheels[j]
			w.load_n=5300.
			w.surface=Ground.WATER if j%2==want else Ground.ROAD
			w.spin=31.
		var level:=await sample()
		print("water ",i," | RMS ",level)
		check(level[i%2]>level[1-i%2]*1.45 and level[i%2]>.025,"camera relative tyre noise")
	mixer.interior=true
	var inside:=await sample()
	print("cabin ",inside)
	check(inside.x<.065 and inside.x>.005,"cabin isolation")
	for w in car.wheels: w.load_n=0.
	mixer.interior=false
	car.winch.attached=true
	car.winch.speed=car.winch.FREE_SPEED
	var free:=await sample()
	var pitch:=mixer.reel.pitch_scale
	car.winch.pull=39000.
	car.winch.speed=.011
	var loaded:=await sample()
	print("winch free ",free," loaded ",loaded)
	check(free.x>.013 and loaded.x>.013 and mixer.reel.pitch_scale<pitch*.72,"winch responds to load")
	car.winch.detach()
	var quiet:=await sample()
	print("detached ",quiet," peak ",peak)
	check(quiet.length()<.002 and peak<.985,"recovery stops cleanly")
	var u:=car.underbody
	u.noise=.91
	var scraping:=await sample()
	u.noise=.0
	var silent:=await sample(.48)
	u.event_id+=1
	u.magnitude=.94
	var plate:=await sample(.0)
	var no_loop:=await sample(.0)
	u.event_id+=1
	u.knock_on_axle=true
	var axle:=await sample(.0)
	print("scrape ",scraping," still ",silent," plate ",plate," muted ",no_loop," axle ",axle)
	check(scraping.x>.035 and silent.x<.002,"scrape proportional to motion")
	check(plate.x>.035 and no_loop.x<.002 and axle.x>.035,"plate and axle single impacts")
	u.clear()
	var gears:=car.drive.shaft
	gears.speed=12.
	gears.front.torque=1600.
	gears.rear.torque=2500.
	var high:=await sample()
	var first:=mixer._mesh_hz
	car.drive.mode=car.drive.LOW
	var low:=await sample()
	var second:=mixer._mesh_hz
	gears.clear()
	var stationary:=await sample(.39)
	gears.rear.kick=1.2
	gears.rear.hit_count=1
	var backlash:=await sample(.0)
	var after:=await sample(.0)
	print("mesh %.1f Hz %.1f Hz "%[first,second],high," ",low," tooth ",backlash," rest ",stationary," ",after)
	check(high.x>.003 and low.x>.003 and absf(second/first-2.72)<.015,"transfer pitch ratio")
	check(stationary.length()<.002 and backlash.x>.012 and after.length()<.002,"one backlash hit")
	car.drive.mode=car.drive.FOUR
	gears.clear()
	car.drive.manual.enabled=true
	car.drive.manual.stalled=true
	var died:=await sample(0.)
	car.drive.rpm=662.
	var coasting:=await sample()
	car.drive.manual.starter=.3
	var whirr:=await sample(0.)
	var once:=await sample()
	car.drive.manual.starter=0.
	car.drive.manual.stalled=false
	var resumed:=await sample()
	print("stall ",died," rolling ",coasting," starter ",whirr," once ",once," running ",resumed)
	check(died.x>.023 and coasting.x<.002,"no combustion during stall")
	check(whirr.x>.028 and once.x<.002 and resumed.x>.025 and peak<.985,"single crank and restart")
	mixer.queue_free()
	await process_frame
	await process_frame
	check(AudioServer.bus_count==count,"mix buses removed")
	AudioServer.remove_bus_effect(0,0)
	await create_timer(.20).timeout
	print("soundstage failures ",failed)
	quit(1 if failed else 0)

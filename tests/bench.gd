extends SceneTree
## Deterministic rigid-body integration tests using the same truck as the game.
## Supply space-separated case names after -- to print a trace at 5 Hz.
const Truck = preload("res://physics/truck.gd")
const Ground = preload("res://physics/ground.gd")
const HZ := 120.0
var car: Truck
var floor_body: StaticBody3D
var surface := Ground.ROAD
var tick := 0
var stage := 0
var verbose := false
var cases := ["rest", "launch", "gravel", "mud", "low", "turn", "slope", "drop", "hold", "reverse",
	"coast", "axle", "split_open", "split_lock", "side", "landing", "stop", "pulse", "swerve",
	"damp_road","wet_road","wet_gravel","rock","wet_rock"]
var brakes: Dictionary={}
var run := ""
var start := Vector3.ZERO
var stopping := false
var max_kph := 0.0
var max_y := 0.0
var min_y := 1.0
var max_roll := 0.0
var max_load := 0.0
var airborne := 0
var start_time := 0.0
var drift := 0.0
var min_travel := 0.0
var max_travel := 0.0
var max_diff := 0.0
var stop_distance := 0.0
var extra: StaticBody3D
var failed := 0
var results := {}
var rolling_kph := 0.0

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		cases.assign(args)
		verbose = true
	floor_body = StaticBody3D.new()
	box(floor_body, Vector3(1600, 2, 1600), Vector3(0, -1, 0))
	root.add_child(floor_body)
	car = Truck.new()
	car.terrain = func(p: Vector3) -> int:
		if run.begins_with("split"):
			return Ground.MUD if p.x < 0.0 else Ground.ROAD
		return surface
	root.add_child(car)
	call_deferred("_setup")

func box(body: StaticBody3D, size: Vector3, at: Vector3) -> void:
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	collision.position = at
	body.add_child(collision)

func check(ok: bool, issue: String) -> void:
	if not ok:
		printerr("FAIL ", run, " ", issue)
		failed += 1

func _setup() -> void:
	if extra:
		extra.queue_free()
		extra = null
	if stage >= cases.size():
		if results.has("split_open") and results.has("split_lock"):
			run = "split_open vs split_lock"
			check(results.split_lock > results.split_open + 0.8, "diff lock must improve split-grip climb")
		for pair in [["launch","damp_road"],["damp_road","wet_road"],["gravel","wet_gravel"],["rock","wet_rock"]]:
			if brakes.has(pair[0]) and brakes.has(pair[1]):
				check(brakes[pair[1]]>brakes[pair[0]]+1.75,"wet braking distance "+pair[1])
		print("%d cases • %d failed" % [stage,failed])
		quit(1 if failed else 0)
		return
	run = cases[stage]
	var slope := 22.0 if run in ["slope","hold"] else 0.0
	if run.begins_with("split"):
		slope = 21.0
	floor_body.rotation = Vector3(deg_to_rad(slope), 0, deg_to_rad(18) if run == "side" else 0.0)
	surface = Ground.ROAD
	car.wetness=1. if run.begins_with("wet_") else (.44 if run.begins_with("damp_") else 0.)
	if run.ends_with("gravel"):
		surface = Ground.GRAVEL
	elif run.ends_with("rock"):
		surface = Ground.ROCK
	elif run == "mud":
		surface = Ground.MUD
	if run == "axle":
		extra = StaticBody3D.new()
		for i in 2:
			box(extra, Vector3(1.2, 0.37, 1.6), Vector3(-0.84 if i == 0 else 0.84, 0.185, car.wheels[i * 3].mount.z))
		root.add_child(extra)
	var height := Truck.CG_HEIGHT + (0.5 if run == "drop" else 0.025)
	if run == "axle":
		height += 0.35
	if run == "landing":
		height += 1.3
	car.recover(Transform3D(floor_body.basis, floor_body.basis.y * height))
	car.drive.mode = 2 if run in ["low","slope","axle"] or run.begins_with("split") else 1
	car.drive.aids = not run.begins_with("split")
	car.drive.rear_locked = run == "split_lock"
	car.drive.front_locked = car.drive.rear_locked
	car.brake = 1.0
	tick = 0
	stopping = false
	max_kph = 0.0
	max_y = 0.0
	min_y = 2.0
	max_roll = 0.0
	max_load = 0.0
	airborne = 0
	drift = 0.0
	max_travel = 0.0
	min_travel = 0.0
	max_diff = 0.0
	stop_distance = 0.0
	start_time = 0.0
	rolling_kph = 0.0
	start = Vector3.ZERO

func _physics_process(_dt: float) -> bool:
	if run.is_empty():
		return false
	tick += 1
	var t := tick / HZ
	var kph := car.speed * 3.6
	var d := car.drive
	var w := car.wheels[0]
	var rear := car.wheels[2]
	var p := floor_body.basis.inverse() * car.position
	max_kph = maxf(max_kph, absf(kph))
	max_y = maxf(max_y, p.y)
	min_y = minf(min_y, p.y)
	max_load = maxf(max_load, w.load_n)
	max_roll = maxf(max_roll, absf(rad_to_deg(car.rotation.z)))
	if car.grounded < 4:
		airborne += 1
	for wh in car.wheels:
		max_travel = maxf(max_travel, wh.travel)
		min_travel = minf(min_travel, wh.travel)
	if t > 1.0:
		max_diff = maxf(max_diff, absf(w.spin - car.wheels[1].spin))
		drift = maxf(drift, Vector2(p.x,p.z).length())
	if verbose and tick % 24 == 0:
		print("%05.2f %6.2fkm/h z=%6.2f y=%.3f g%d %4drpm cl%.2f gas%.2f F%.0f/%.0f s%+.2f/%+.2f rot%+.2f/%+.2f V%.3f" % [t,kph,p.z,p.y,d.gear,d.rpm,d.clutch,d.engine_load,w.load_n,rear.load_n,w.slip,rear.slip,rad_to_deg(car.rotation.x),rad_to_deg(car.rotation.z),w.travel_speed])
	var done := t >= 16.0
	if run in ["rest","drop","side","hold","axle","landing"]:
		done = t >= 4.0
	elif t >= 1.5:
		car.throttle = 1.0
		car.brake = 0.0
		match run:
			"turn":
				car.throttle = 0.57 if t < 4.5 else 0.22
				if t > 3:
					car.steering = 0.7
				done = t >= 8.0
			"swerve":
				if t > 6:
					car.throttle = 0.15
					car.steering = sin((t - 6.0) * PI * 0.65) * 0.72
				done = t >= 11.0
			"low":
				car.throttle = 0.18
				done = t >= 4.5
			"reverse":
				if tick == 180:
					d.shift(-1)
				car.throttle = 0.4
				done = t >= 5.0
			"split_lock","split_open":
				car.throttle = 0.72
				done = t >= 5.0
			"slope":
				done = t >= 5.0
			"pulse":
				car.throttle = 1.0 if t < 1.75 else 0.0
				done = t >= 5.0
			"coast":
				if t >= 5.0:
					car.throttle = 0.0
				if tick == 660:
					rolling_kph = kph
				done = t >= 9.5
			_:
				if (kph >= (35.0 if run == "stop" else 80.0) or t >= 12.0) and not stopping:
					stopping = true
					start_time = t
					start = p
				if stopping:
					car.throttle = 0.0
					car.brake = 1.0
					stop_distance = maxf(stop_distance, start.distance_to(p))
					if run == "stop":
						done = t >= start_time + 4.0
					elif absf(kph) < 0.1:
						done = true
	if done:
		check(p.is_finite() and min_y > 0.31 and max_load <= 78001, "finite vertical dynamics")
		check(min_travel >= -0.187 and max_travel < 0.169, "suspension hard stops")
		results[run] = -p.z
		var info := ""
		match run:
			"rest":
				check(absf(w.load_n + rear.load_n - Truck.MASS * 4.905) < 60.0, "static load balance")
				check(absf(p.y - Truck.CG_HEIGHT) < 0.002 and drift < 0.005, "ride height")
			"hold","side":
				check(drift < 0.12 and absf(kph) < 0.04, "brakes resist gravity")
			"drop","landing":
				check(airborne > 12 and absf(p.y - Truck.CG_HEIGHT) < 0.005 and absf(w.travel_speed) < 0.04, "settle after drop")
			"launch","gravel","mud","damp_road","wet_road","wet_gravel","rock","wet_rock":
				brakes[run]=stop_distance
				var limits: Vector2 = {"launch":Vector2(25,34),"gravel":Vector2(34,45),"mud":Vector2(50,87),
					"damp_road":Vector2(28,37),"wet_road":Vector2(34,50),"wet_gravel":Vector2(39,53),
					"rock":Vector2(27,38),"wet_rock":Vector2(38,65)}[run]
				check(max_kph >= 80.0 and absf(kph) < 0.11, "reach 80 then stop")
				check(stop_distance > limits.x and stop_distance < limits.y and absf(p.x) < 0.2, "brake distance and tracking")
				info = " 0–80 %.2f s  stop %.2f m" % [start_time - 1.5,stop_distance]
			"coast":
				check(kph < rolling_kph - 3.0 and kph > rolling_kph * 0.5, "coast-down")
			"reverse":
				check(kph < -6.0 and p.z > 5.0, "reverse gear")
			"turn","swerve":
				check(max_roll > 1.2 and max_roll < 12.0 and absf(p.x) > 2.0 and airborne < 8, "roll and lateral response")
			"slope":
				check(p.z < -6.0 and kph > 12.0, "hill start")
			"low":
				check(kph >= 2.0 and kph <= 13.0, "controlled crawl")
			"axle":
				check(w.travel > 0.09 and rear.travel < -0.09, "axle articulation")
			"split_open","split_lock":
				info = " diff %.1f rad/s" % max_diff
				check(max_diff < 1.2 if run == "split_lock" else max_diff > 2.0, "axle speed difference")
			"stop":
				check(absf(kph) < 0.05 and absf(p.y - Truck.CG_HEIGHT) < 0.003, "no brake chatter")
			"pulse":
				check(max_kph < 7.0, "no idle surge")
			_:
				check(false, "unknown test")
		print("%-11s peak %5.1f km/h  x %6.2f  z %7.2f  roll %4.1f°  stroke %4d..%3d mm%s" % [run,max_kph,p.x,p.z,max_roll,min_travel*1000,max_travel*1000,info])
		stage += 1
		_setup()
	return false

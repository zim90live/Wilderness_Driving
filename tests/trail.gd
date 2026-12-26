extends SceneTree
## Pure-pursuit test driver uses only the pedals and steering rack. No pose corrections.
const Terrain = preload("res://world/terrain.gd")
const Forest = preload("res://world/forest.gd")
const Stage = preload("res://world/stage.gd")
const Props = preload("res://world/props.gd")
const Truck = preload("res://physics/truck.gd")
const Route = preload("res://world/route.gd")
const Ground = preload("res://physics/ground.gd")
const Driver = preload("res://vehicle/driver.gd")
var keys:=false
var pointer:=false
var full:=true
var driver:=Driver.new()
var events: Dictionary={}
var taps:=0
var stage: Stage
var car: Truck
var map: Terrain
var tick := 0
var nearest := 0
var max_error := 0.0
var max_roll := 0.0
var last_tick := 0
var last_progress := 0
var materials := {}
var max_gap := 0.0
var speed_limit := 11.5
var wheels_up := 0
var lost_time := 0
var longest := 0
var corners := [0,0,0,0,0]
var peaks := PackedFloat32Array()

func _initialize() -> void:
	map = Terrain.new()
	map.render = false
	root.add_child(map)
	car = Truck.new()
	root.add_child(car)
	car.terrain = map.sample
	call_deferred("_start")

func _start() -> void:
	var trees := Forest.new()
	trees.render = false
	map.add_child(trees)
	print("Forest ",trees.counts)
	assert(trees.counts.x>1000)
	map.add_child(Props.new())
	stage = Stage.new(map,car)
	stage.jump(0)
	stage.reached.connect(func(x): print(x))
	var args := OS.get_cmdline_user_args()
	for mode in ["feedback","direct","pointer"]:
		if args.has(mode):
			args.remove_at(args.find(mode))
			if mode=="feedback":car.column.mode=Truck.Rack.FEEDBACK
			if mode=="direct":car.column.mode=Truck.Rack.DIRECT
			if mode=="pointer":
				pointer=true
				driver.device=-1
				driver.pointer.mode=Driver.Pointer.BOTH
				driver.pointer.begin()
	if args.size()>0 and args[0]=="keys":
		keys=true
		driver.device=-1
		args.remove_at(0)
	if args.size()>0 and args[0]=="rain":
		car.wetness=1.
		args.remove_at(0)
	if args.size() > 0:
		full=false
		nearest = Route.KNOTS[int(args[0])]
	if args.size() > 1:
		speed_limit = float(args[1])
	car.recover(map.gate_pose(0 if args.is_empty() else int(args[0])))
	print("spawn ",car.position," y ",map.height(car.position.x,car.position.z))
	tick = 1

func _key(key: Key, pressed: bool) -> void:
	if events.get(key,false)==pressed: return
	events[key]=pressed
	var ev:=InputEventKey.new()
	ev.keycode=key
	ev.physical_keycode=key
	ev.pressed=pressed
	Input.parse_input_event(ev)
	if pressed: taps+=1

func _keyboard(dt: float, steer: float, pedal: float, speed: float) -> void:
	# Discrete 100 ms key holds using actual Godot input events. No direct
	# access to gas, steering, brakes or motion in this variant of the test.
	if tick%12==0:
		var threshold:=.041/(1.+.012*speed*speed)
		var want:=steer*(.593/(1.+.015*speed*speed))
		var delta:=want+car.rack
		_key(KEY_D,want>threshold and delta>-.5*threshold)
		_key(KEY_A,want< -threshold and delta<.5*threshold)
		_key(KEY_W,pedal>.08)
		_key(KEY_S,pedal<-.19)
		_key(KEY_Z,pedal<.59 and pedal>-.97)
		Input.flush_buffered_events()
	driver.update(car,dt)

func _offset(value:float,dead:float,scale:float,shape:float)->float:
	# Inverse of the fixed pointer curve. Take the short route back to the
	# centre for a zero request. Never force position, velocity or pose.
	var c:=1.-shape
	var n:=(sqrt(c*c+4.*shape*absf(value))-c)/(2.*shape)
	return signf(value)*lerpf(dead,scale,n)

func _drag(dt:float,turn:float,pedal:float)->void:
	var stick:=driver.pointer
	if tick%8==0:
		var x:=_offset(turn,stick.NEUTRAL.x,stick.SWEEP.x,.49)
		var effort:=clampf(pedal*(.62 if pedal<0. else 1.),-1.,1.)
		var y:=_offset(-effort,stick.NEUTRAL.y,stick.SWEEP.y,.42 if pedal>0. else .16)
		stick.travel((Vector2(x,y)-stick.offset).limit_length(74.))
		taps+=1
	driver.update(car,dt)

func _physics_process(_dt: float) -> bool:
	if tick == 0:
		return false
	tick += 1
	if tick < 150:
		car.brake = 1.0
		return false
	stage.update(_dt)
	var p := Vector2(car.position.x,car.position.z)
	var count := Route.POINTS.size()
	var error := 1.0e5
	var idx := nearest
	for j in range(maxi(0,nearest-3),nearest+8):
		var distance := p.distance_to(Route.POINTS[j%count])
		if distance < error:
			error = distance
			idx = j
	nearest = idx
	max_error = maxf(max_error,error)
	max_roll = maxf(max_roll,absf(rad_to_deg(car.rotation.z)))
	var gap := car.position.y - map.height(p.x,p.y)
	max_gap = maxf(max_gap,absf(gap - 0.746))
	if car.grounded < 4:
		wheels_up += 1
		lost_time += 1
		longest = maxi(longest,lost_time)
	else:
		lost_time = 0
	corners[car.grounded] += 1
	peaks.append(absf(car.g_force.y))
	for wheel in car.wheels:
		materials[Ground.LABEL[wheel.surface]] = true
	if nearest > last_progress:
		last_tick = tick
		last_progress = nearest
	var speed := absf(car.speed)
	var goal := Route.POINTS[(nearest+int(3.0+speed*0.41))%count]
	var delta := goal-p
	var local := car.basis.inverse() * Vector3(delta.x,0,delta.y)
	var angle := atan(2.0 * Truck.BASE * local.x / maxf(1.0,delta.length_squared()))
	var steering := clampf(angle * (1.0+0.015*speed*speed)/0.593,-1.0,1.0)
	if car.column.mode==Truck.Rack.DIRECT:steering=clampf(angle/Truck.Rack.LOCK,-1.,1.)
	var a := Route.POINTS[(nearest+9)%count]
	var b := Route.POINTS[(nearest+17)%count]
	var bend := absf((a-p).angle_to(b-a))
	var target := clampf(speed_limit - bend*8.0,4.25,speed_limit)
	var distance := Route.DISTANCES[nearest%count]
	if distance > 435.0 and distance < 689.0:
		target = minf(target,5.35)
	if car.wheels[0].surface in [Ground.MUD,Ground.WATER]:
		target = minf(target,6.55)
	var command := (target - car.speed)*0.39 + 0.22 + 1.2*car.basis.z.y*-1.0
	if pointer:
		_drag(_dt,steering,command)
	elif keys:
		_keyboard(_dt,steering,command,speed)
	else:
		car.steering = steering
		car.throttle = clampf(command,0.0,1.0)
		car.brake = clampf(-command*0.62,0.0,1.0)
	if tick % 600 == 0 or tick == 150:
		print("%.2fs s=%.1f v=%.1f err=%.2f roll=%.1f height=%.3f %s" % [tick/120.0,distance,car.speed*3.6,error,rad_to_deg(car.rotation.z),gap,Ground.LABEL[car.wheels[0].surface]])
	if tick-last_tick > 1200 or error > 6 or car.basis.y.y < 0.55 or (nearest>=count and stage.finished) or nearest >= count+4 or tick > 120000:
		var ok := nearest >= count and max_error < 3.5 and max_gap < 0.7
		if full:
			print("gates=",stage.next+int(stage.finished)," record=",stage.record," time=",stage.elapsed," key presses=",taps)
			ok = ok and stage.finished and stage.record and stage.splits.size()==Stage.GATES.size()
		peaks.sort()
		print("contact frames ",corners," max duration ",longest," vertical acceleration g p95/p99/max ",peaks[roundi(peaks.size()*.95)]," ",peaks[roundi(peaks.size()*.99)]," ",peaks[-1])
		print("TRAIL ", "PASS" if ok else "FAIL", " t=",tick/120.0," idx=",nearest," error=",max_error," roll=",max_roll," ride_delta=",max_gap," up_s=",wheels_up/120.0," pos=",car.position," surfaces=",materials.keys())
		quit(0 if ok else 1)
	return false

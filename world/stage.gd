extends RefCounted
## Shared between physical markers, cockpit navigation and the rally timer.
const RockLane=preload("res://world/rock_lane.gd")
const Gate = preload("res://world/split_gate.gd")
const Route = preload("res://world/route.gd")
const Terrain = preload("res://world/terrain.gd")
const Truck = preload("res://physics/truck.gd")
const GATES := [4,9,13,17,21,24,28,31,35,39,43,47,51,55,58,61,0]
const NAMES := ["落松坡","白石浅滩","泥湾","折返林道","乱石谷","交叉轴坡","风口山脊","鹰嘴弯","碎石陡降","北杉林","岩壁弯","林间沼地","湖东浅坡","砂砾弯","防火道","南岭直道","林场营地"]
const LAB := ["松岭环线","浅滩入口","碎石急坡","高山下坡","泥地与沙地","制动直道","交叉轴","搓板路","爬坡道","连续错台","分离附着坡","泥潭脱困","涉水通道","托底与选线","绞盘救援"]
const PLACES := [0,5,18,30,46,-1,-2,-3,-4,-5,-6,-7,-8,-9,-10]
# Eastbound straight courses, stored as (start x, z, end x).
const LANES := [
	Vector3(-122,207,158),Vector3(-122,189,-17),Vector3(-122,179,-17),Vector3(-122,159,-17),
	Vector3(16,189,99),Vector3(16,172,118),Vector3(16,155,143),Vector3(-130,99,-7),
	Vector3(-122,RockLane.Z,-33),Vector3(RockLane.RESCUE,RockLane.Z,2.)
]
var map: Terrain
var car: Truck
var location := 0
var active := false
var finished := false
var practice := false
var elapsed := 0.0
var best := 0.0
var best_splits:=PackedFloat64Array()
var splits:=PackedFloat64Array()
var last_delta:=0.
var delta_time:=0.
var missed:=false
var wrong_way:=false
var _opposite_time:=0.
var record := false
var next := 0
var nearest := 0
var distance := 0.0
var remaining := 0.0
var error := 0.0
var resets := 0
var brake_distance := 0.0
var brake_speed := 0.0
var peak_measurement := 0.0
var cleared_ribs:=0
var penalty:=0.
var rescued:=false
var _measuring := false
var _previous := Vector2.ZERO
var _last_gate := 0
var _gates: Array[Gate] = []
var _checkpoint := 0
var _max_progress := 0
signal reached(title: String)
signal complete

func _init(terrain: Terrain,vehicle: Truck) -> void:
	map = terrain
	car = vehicle
	car.soil = terrain.ruts
	car.water.level=0.
	for k in GATES:
		_gates.append(Gate.new(map.gate_pose(k),k==0))

func read_times(cfg:ConfigFile)->void:
	var stored:Variant=cfg.get_value("trail","best",0.)
	if stored is float or stored is int:
		best=float(stored) if is_finite(float(stored)) and float(stored)>0. else 0.
	best_splits.clear()
	var values:Variant=cfg.get_value("trail","splits",null)
	if not values is PackedFloat64Array or values.size()!=GATES.size():return
	var previous:=0.
	for v:float in values:
		if not is_finite(v) or v<=previous:return
		previous=v
	if absf(previous-best)<.001:best_splits=values.duplicate()

func write_times(cfg:ConfigFile)->void:
	cfg.set_value("trail","best",best)
	if best_splits.size()==GATES.size():cfg.set_value("trail","splits",best_splits)

func jump(id: int) -> void:
	location = id
	map.ruts.reset()
	var k: int = PLACES[id]
	active = false
	finished = false
	record = false
	practice = id!=0
	elapsed = 0.0
	splits.clear()
	_last_gate = maxi(0,k)
	nearest = Route.KNOTS[_last_gate]
	_checkpoint = nearest
	_max_progress = nearest
	next = 0
	resets = 0
	if k>=0:
		while next<GATES.size()-1 and GATES[next]<=k:
			next+=1
		car.recover(map.gate_pose(k))
	else:
		var lane: Vector3=LANES[-k-1]
		var pose:=map.spawn(Vector2(lane.x,lane.y),Vector2.RIGHT)
		if id==14:
			# Centre the belly over the platform with all four tyres free.
			pose=Transform3D(Basis.looking_at(Vector3.RIGHT),Vector3(lane.x,RockLane.DECK+RockLane.RESCUE_HEIGHT-.325+Truck.CG_HEIGHT,lane.y))
		car.recover(pose)
	_reset_meter()
	update(0.0)

func _reset_meter() -> void:
	missed=false
	wrong_way=false
	_opposite_time=0.
	last_delta=0.
	delta_time=0.
	_measuring = false
	brake_distance = 0.0
	brake_speed = 0.0
	peak_measurement = 0.0
	cleared_ribs=0
	penalty=0.
	rescued=false
	_previous = Vector2(car.position.x,car.position.z)

func recover() -> void:
	if PLACES[location]<0 or finished or not active:
		jump(location)
		return
	resets += 1
	practice = true
	nearest = _checkpoint
	var p := Route.POINTS[nearest]
	car.recover(map.spawn(p, Route.POINTS[(nearest+2)%Route.POINTS.size()]-p))
	_reset_meter()

func _nearest_index(p: Vector2) -> int:
	var best := 1e9
	var index := nearest
	for i in range(maxi(nearest-10,0),mini(nearest+11,Route.POINTS.size())):
		var d := p.distance_squared_to(Route.POINTS[i])
		if d<best:
			best=d
			index=i
	if best>64.0:
		for i in Route.POINTS.size():
			var d := p.distance_squared_to(Route.POINTS[i])
			if d<best:
				best=d
				index=i
	error = sqrt(best)
	return index

func _station(p:Vector2)->float:
	# Project onto the local road tangent to avoid 1.5 m counter jumps.
	var route_count:=Route.POINTS.size()
	var origin:=Route.POINTS[nearest]
	var behind:=Route.POINTS[posmod(nearest-1,route_count)]
	var ahead:=Route.POINTS[(nearest+1)%route_count]
	var longitudinal:=(p-origin).dot((ahead-behind).normalized())
	var s:=Route.DISTANCES[nearest]+longitudinal
	if next==GATES.size()-1 and nearest==0 and longitudinal<=0.:
		return Route.LENGTH+longitudinal
	return clampf(s,0.,Route.LENGTH)

func _navigation(p:Vector2,prior:Vector2,dt:float,goal:float)->void:
	# Use displacement rather than facing so reversing to line up with
	# an obstacle does not immediately trigger a direction warning.
	var count:=Route.POINTS.size()
	var path:=(Route.POINTS[(nearest+2)%count]-Route.POINTS[posmod(nearest-2,count)]).normalized()
	var reversing:=(p-prior).dot(path)< -1.1*dt
	if reversing and error<8.:
		_opposite_time=minf(1.,_opposite_time+dt)
	else:
		_opposite_time=maxf(0.,_opposite_time-2.*dt)
	wrong_way=_opposite_time>.75
	var gate:=_gates[next]
	var delta:=p-gate.center
	var behind_gate:=delta.dot(gate.along)
	if missed:
		if distance<goal-3. and behind_gate< -1.:missed=false
	elif distance>goal+2. and distance-goal<Route.LENGTH*.5:
		missed=true
	elif absf(distance-goal)<32. and delta.length()<24. and behind_gate>1.:
		missed=true
	remaining=delta.length() if missed else maxf(0.,goal-distance)
	if remaining<.5 and not finished:remaining=delta.length()

func update(dt: float) -> void:
	var p := Vector2(car.position.x,car.position.z)
	if PLACES[location]<0:
		if not _measuring and car.brake>.15 and absf(car.speed)>3.0:
			_measuring=true
			brake_speed=absf(car.speed)*3.6
			brake_distance=0.0
		elif _measuring:
			brake_distance+=p.distance_to(_previous)
			if absf(car.speed)<.15 or car.brake<.08:
				_measuring=false
		var prior_x:=_previous.x
		_previous=p
		var lane: Vector3=LANES[-PLACES[location]-1]
		distance=clampf(p.x-lane.x,0,lane.z-lane.x)
		remaining=lane.z-lane.x-distance
		if dt<=0.: return
		var measured:=0.
		var wheels:=car.wheels
		match location:
			6,9:
				for i in [0,2]:
					measured=maxf(measured,absf(wheels[i].travel-wheels[i+1].travel)*1000.)
			7: measured=absf(car.g_force.y)
			8: measured=absf(rad_to_deg(car.rotation.x))
			10:
				for i in [0,2]:
					measured=maxf(measured,absf(wheels[i].spin-wheels[i+1].spin)*60./TAU)
			11: measured=map.ruts.deepest*1000.
			12: measured=car.water.depth*100.
			13:
				if not rescued:
					penalty=car.underbody.work_j*.001
					# Count a clean lateral bypass inside the marked deck.
					if cleared_ribs<5:
						var end_x:float=RockLane.STONES[cleared_ribs].x+3.10
						if prior_x<=end_x and p.x>end_x and absf(p.y-lane.y)<2.29:
							cleared_ribs+=1
							missed=false
						else:missed=p.x>end_x
					if distance>=lane.z-lane.x-.08 and cleared_ribs==5 and absf(p.y-lane.y)<2.12:rescued=true
				measured=penalty
			14:
				if distance>5.4 and car.grounded==4 and peak_measurement>1.:rescued=true
				measured=car.winch.pull*.001
		peak_measurement=maxf(peak_measurement,measured)
		return
	if finished:
		return
	var prior:=_previous
	_previous=p
	nearest=_nearest_index(p)
	distance=_station(p)
	if not active and absf(car.speed)>.38:
		active=true
	var gate_index: int = Route.KNOTS[GATES[next]]
	var gate_dist := Route.LENGTH if gate_index==0 else Route.DISTANCES[gate_index]
	_navigation(p,prior,dt,gate_dist)
	if not active or dt<=0.:return
	elapsed+=dt
	delta_time=maxf(0.,delta_time-dt)
	if error>11. or nearest>_max_progress+24:
		practice=true
	_max_progress=maxi(nearest,_max_progress)
	if error<1.8 and car.grounded==4 and car.basis.y.y>.89 and nearest>_checkpoint+14 and distance<gate_dist-8:
		_checkpoint=nearest-4
	var hit:=_gates[next].fraction(prior,p)
	if hit<0.:return
	missed=false
	wrong_way=false
	_opposite_time=0.
	var stamp:=elapsed-dt*(1.-hit)
	splits.append(stamp)
	if not practice and best_splits.size()==GATES.size():
		last_delta=stamp-best_splits[next]
		delta_time=5.
	_last_gate=GATES[next]
	_checkpoint=Route.KNOTS[_last_gate]
	if next+1>=GATES.size():
		elapsed=stamp
		finished=true
		active=false
		remaining=0.
		distance=Route.LENGTH
		record=not practice and (best<=0. or elapsed<best)
		if record:
			best=elapsed
			best_splits=splits.duplicate()
		complete.emit()
	else:
		next+=1
		remaining=Route.DISTANCES[Route.KNOTS[GATES[next]]]-distance if GATES[next]!=0 else Route.LENGTH-distance
		reached.emit("通过  %02d   %s"%[next,NAMES[next-1]])

static func clock(seconds: float) -> String:
	var cs := floori(seconds*100.)
	return "%02d:%02d.%02d" % [cs/6000,(cs/100)%60,cs%100]

extends RefCounted
## Petrol turbo four, dry clutch and a two-speed transfer.
## Wheel order FL FR RL RR. Couplings below conserve angular momentum.
const Wheel = preload("res://physics/wheel.gd")
const Ground = preload("res://physics/ground.gd")
const Shaft=preload("res://physics/shaft.gd")
var shaft:=Shaft.new()
var torque_trim:=.0
var crank_nm:=.0
var _filtered_rate:=.0
var _protect:=false
var _releasing:=.0
var damp_gain:=2.65
const Pedal=preload("res://physics/clutch.gd")
var manual:=Pedal.new()
enum { REAR, FOUR, LOW }
const MODES := ["2H", "4H", "4L"]
const RATIOS := [0.0, 4.283, 2.365, 1.453, 1.0, 0.776, 0.646]
const FINAL := 4.46
const LOW_RATIO := 2.72
const IDLE := 810.0
const INERTIA := 0.29
const RPM := 60.0 / TAU
const TORQUE := [120.0, 180.0, 292.0, 385.0, 407.0, 415.0, 415.0, 403.0, 389.0, 373.0, 344.0, 300.0, 246.0, 165.0]
var mode := FOUR
var gear := 1
var auto_shift := true
var rear_locked := false
var front_locked := false
var aids := true
var traction_enabled:=true
var stability_enabled:=true
var rpm := IDLE
var shift_time := 0.0
var pedal := 0.0
var engine_load := 0.0
var clutch := 0.0
var driveline_nm := 0.0
var obstacle_load:=0.
var cutting := false
var flooded := false
var tc := false
var _shift_wait := 0.0
var _tc_cap := 1.0
var _filtered_load := 0.0

func ratio() -> float:
	var box: float = -4.885 if gear == -1 else RATIOS[gear]
	return box * FINAL * (LOW_RATIO if mode == LOW else 1.0)

func reset() -> void:
	manual.reset()
	shaft.clear()
	crank_nm=.0
	torque_trim=.0
	_filtered_rate=.0
	_protect=false
	_releasing=.0
	gear = 0 if manual.enabled else 1
	rpm = IDLE
	shift_time = 0
	_shift_wait = 0
	_tc_cap = 1
	_filtered_load = 0
	pedal = 0
	clutch = 0
	engine_load = 0
	driveline_nm = 0
	obstacle_load=0.
	cutting = false
	flooded = false
	tc = false

func shift(to: int) -> void:
	to = clampi(to, -1, RATIOS.size() - 1)
	if gear == to:
		return
	gear = to
	_unload(.094 if manual.enabled else (.32 if to>0 else .22))

func select_clutch(enabled:bool)->void:
	if enabled==manual.enabled:return
	manual.enabled=enabled
	manual.reset(false)
	auto_shift=not enabled
	gear=0 if enabled else 1
	_unload(.19)
	if not enabled and not flooded:rpm=maxf(rpm,IDLE)

func manual_shift(to:int,speed:float,pressed:bool)->String:
	# Once in direct mode the pedals never trade roles in reverse.
	if not manual.enabled or to==gear:return ""
	if to< -1 or to>6:return "已到挡位尽头"
	if not pressed and not manual.released():return "请先踩下离合"
	if (to<0 and speed>.38) or (to>0 and speed<-.38):
		return "停稳后再换向"
	if to<0 and absf(speed)>1.75:return "请停稳后挂倒挡"
	if to>0 and absf(speed)/.414*RATIOS[to]*FINAL*(LOW_RATIO if mode==LOW else 1.)*RPM>6270.:
		return "转速过高，无法降挡"
	if pressed:manual.request=1.
	shift(to)
	return ""

func select_range(to:int,speed:float) -> void:
	if to==mode or to<REAR or to>LOW:return
	var reduction_change:=(mode==LOW)!=(to==LOW)
	mode=to
	if mode==REAR:front_locked=false
	if gear>1:shift(1)
	# The 2.72:1 ratio change otherwise reflects a near-instantaneous
	# engine speed step through whatever clutch torque was present.
	if reduction_change and absf(speed)>.10:_unload(.42)

func _unload(duration:float) -> void:
	# Unload the input shaft before selecting a different ratio. Retaining
	# the old clutch torque for even one tick spun the tyres during a 4L shift.
	clutch=0.
	driveline_nm=0.
	shift_time=duration
	_shift_wait=duration+.49

func update(dt: float, wheels: Array[Wheel], speed: float, gas: float, brake: float, hand: bool) -> void:
	shift_time = maxf(shift_time - dt, 0.0)
	_shift_wait = maxf(_shift_wait - dt, 0.0)
	if flooded: gas=0.
	_protect=brake>.02 or hand or manual.enabled or not aids or flooded or _shift_wait>.0 or obstacle_load>.02
	_releasing=move_toward(_releasing,gas,dt*(9. if gas>_releasing else 2.3))
	pedal = move_toward(pedal, gas, dt * (2.35 if gas > pedal else 5.8))
	var wheel_rpm := absf(speed) * RPM / 0.414
	if auto_shift and gear > 1 and absf(speed) < 0.65:
		shift(1)
	if auto_shift and gear > 0 and _shift_wait <= 0.0:
		var predicted := wheel_rpm * ratio()
		var up := lerpf(2490.0, 5600.0, pedal)
		if mode == LOW:
			up = maxf(up, 4150.0)
		if predicted > up and gear < RATIOS.size() - 1 and pedal > 0.06:
			shift(gear + 1)
		elif gear > 1 and predicted < lerpf(1130.0, 2090.0, pedal) and predicted * RATIOS[gear - 1] / RATIOS[gear] < up - 120.0:
			shift(gear - 1)
	# Brake a spinning wheel on an open axle; meter engine torque on all-wheel slip.
	var worst := 0.0
	var rolling := 0
	var assist:=aids and traction_enabled
	for i in 4:
		var w := wheels[i]
		var excess := 0.0
		if assist and pedal > 0.02 and not hand and (i >= 2 or mode != REAR):
			var wheel_speed := absf(w.spin) * 0.414
			var overspeed := maxf(0.0, wheel_speed - absf(speed))
			var desired: float = Ground.PEAK_SLIP[w.surface] * (1.25 if mode == LOW else 0.97)
			excess = minf(maxf(0.0, w.slip * signf(ratio()) - desired), overspeed * 0.35)
			if w.load_n > 500.0 and excess > 0.01:
				worst = maxf(worst, excess)
				rolling += 1
		var locked := front_locked if i < 2 else rear_locked
		var torque := 0.0 if locked else minf(1500.0, excess * 2350.0)
		w.traction_brake = move_toward(w.traction_brake, torque, dt * 7500.0) if assist else 0.
	if rolling >= (1 if mode == REAR else 2):
		_tc_cap = maxf(0.09, minf(_tc_cap, pedal) - dt * (0.8 + worst * 3.2))
	else:
		_tc_cap = minf(1.0, _tc_cap + dt * 0.85)
	if not assist: _tc_cap=1.
	tc = assist and pedal > 0.02 and (_tc_cap < pedal - 0.015 or worst > 0.025)
	engine_load = minf(pedal, _tc_cap) if assist else pedal
	if manual.enabled:
		clutch=manual.tick(dt,gear==0,flooded,rpm,speed)
		if shift_time>0.:clutch=0.
		if manual.stalled:engine_load=0.
		return
	manual.thermal(dt,gear==0,rpm,speed)
	if shift_time > 0.1:
		engine_load *= 0.08
		# Brief throttle blip on a moving downshift. Let the engine inertia
		# and torque curve bring the input shaft towards the target speed.
		if speed*ratio()>0. and absf(speed)>1.:
			var target:=minf(6100.,wheel_rpm*absf(ratio()))
			engine_load=maxf(engine_load,clampf((target-rpm-125.)*.001,0.,.89))
	# Launch clutch locks progressively. Braking to a stop disengages it.
	var launch := 770.0 + 770.0 * pow(engine_load, 1.35)
	if mode == LOW:
		launch = 740.0 + engine_load * 270.0
	var coupled_rpm := wheel_rpm * absf(ratio())
	var opening := smoothstep(launch - 120.0, launch + 360.0, rpm)
	if coupled_rpm > 1190.0 and speed * ratio() > 0.0:
		opening = 1.0
	elif coupled_rpm < 1190.0:
		# Meter clutch capacity in the slip zone. Otherwise at 10% pedal
		# the idle governor can push harder than the engine at 30%.
		var cap:=engine_load*(.176+.04*engine_load+.80*engine_load**3)
		# The high-range box needs a little more torque to overcome static
		# rolling resistance. Feed in capacity progressively if revs flare.
		if mode!=LOW: cap+=engine_load*.127*(1.-smoothstep(.10,.25,engine_load))
		cap+=maxf(0.,rpm-launch-65.)*.00053
		var closing:=smoothstep(735.,1190.,coupled_rpm)*smoothstep(-235.,-27.,coupled_rpm-rpm)
		opening=minf(opening,lerpf(cap,1.,closing))
	if coupled_rpm < 840.0 and pedal < 0.01:
		opening = 0.0
	# When crawling below idle-equivalent speed the obstacle can load the
	# tread faster than the throttle opens. Transfer flywheel torque now,
	# easing off if the available idle reserve has been consumed.
	if mode==LOW and obstacle_load>.003 and brake<.20:
		opening=maxf(opening,obstacle_load*.66*smoothstep(615.,790.,rpm))
	if flooded or hand or gear == 0 or shift_time > 0.13 or (brake > 0.25 and rpm < 1100.0):
		opening = 0.0
	clutch = move_toward(clutch, opening, dt * (4.8 if opening > clutch else 19.0))

func available_torque()->float:
	var idx := clampf((rpm - 500.0) * 0.002, 0.0, TORQUE.size() - 1.001)
	return lerpf(TORQUE[int(idx)], TORQUE[int(idx) + 1], idx - floorf(idx))

func integrate(dt: float, wheels: Array[Wheel]) -> void:
	var peak:=available_torque()
	cutting = rpm >= 6350.0 or (cutting and rpm > 6010.0)
	_filtered_load = move_toward(_filtered_load, engine_load, dt * (4.0 if engine_load > _filtered_load else 12.0))
	var delivered := 0.0 if cutting or flooded else peak * _filtered_load
	var drag := (16.0 + rpm * 0.0095) * (1.0 - _filtered_load)
	var idle := 0. if flooded else clampf(24.0 + (IDLE - rpm) * 1.45, 0.0, 160.0)
	if manual.enabled and manual.stalled:
		# Starter accelerates the same flywheel. Fuel and idle control
		# cannot conceal a failed launch or deliver torque under water.
		delivered=0.
		drag=24.+rpm*.011
		idle=58. if manual.starter>0. and not flooded else 0.
	# As the transfer crosses zero torque, use the remaining crank/road
	# relative rate as a small damping signal. Trim only the engine torque.
	var g:=ratio()
	var front := (wheels[0].spin + wheels[1].spin) * 0.5
	var rear := (wheels[2].spin + wheels[3].spin) * 0.5
	shaft.sync(front,rear,mode!=REAR)
	# Read both ends at the end of the SAME shaft solve. Sampling the
	# tyre speed after ground forces would make steady load look like windup.
	var rate:=(shaft.rear.rate if mode==REAR else (shaft.rear.rate+shaft.front.rate)*.5)*signf(g)
	_filtered_rate=lerpf(_filtered_rate,rate,1.-exp(-dt*112.))
	torque_trim=0.
	if not _protect and not cutting and not tc and engine_load+.00001>=pedal and clutch>.83 and absf(g)>.0 and rpm>970.:
		var gain:=minf(3.3*absf(g),2400./absf(g))*damp_gain*lerpf(1.3,.74,smoothstep(.2,.45,_filtered_load))
		var take_up:=clampf(-gain*_filtered_rate,-minf(68.,delivered),maxf(.0,minf(peak-delivered,minf(29.,peak*_releasing*.44))))
		torque_trim=take_up*smoothstep(.83,.99,clutch)*smoothstep(970.,1390.,rpm)
		delivered+=torque_trim
	crank_nm=delivered-drag+idle
	var omega:=rpm/RPM+crank_nm*dt/INERTIA
	if manual.enabled:omega=maxf(0.,omega)
	var slip_start:=rpm/RPM-shaft.speed*g
	var diff:=omega-shaft.speed*g
	var capacity := clutch * 540.0 * dt
	if manual.enabled:
		capacity*=manual.fade
	elif _shift_wait>.19 and absf(diff)>9. and absf(g)>1.:
		# Modulate engagement while synchronising, especially in low range.
		# Limit wheel-side shock until both sides of the clutch nearly match.
		var blend:=smoothstep(9.,42.,absf(diff))*smoothstep(.19,.36,_shift_wait)
		var limit:=lerpf(540.,minf(540.,4150./absf(g)),blend)
		capacity=minf(capacity,limit*dt)
	shaft.step(dt,front,rear,mode!=REAR,omega,INERTIA,g,capacity)
	if gear!=0:
		manual.shaft_rpm=shaft.speed*g*RPM
		var slip_end:=omega-shaft.input_impulse/INERTIA-shaft.speed*g
		manual.heat(slip_start,slip_end,shaft.input_impulse)
	omega-=shaft.input_impulse/INERTIA
	rpm=clampf(omega*RPM,0. if flooded or manual.enabled else 510.,8200.)
	driveline_nm=shaft.shaft_nm
	for i in 2:
		wheels[i].spin+=shaft.front_dw
		wheels[i+2].spin+=shaft.rear_dw
	if front_locked:
		_lock(wheels[0], wheels[1], dt)
	if rear_locked:
		_lock(wheels[2], wheels[3], dt)

func _lock(left: Wheel, right: Wheel, dt: float) -> void:
	var transfer := clampf(0.5 * (right.spin - left.spin), -dt * 1750.0, dt * 1750.0)
	left.spin += transfer
	right.spin -= transfer

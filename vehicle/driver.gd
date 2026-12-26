extends RefCounted
## Human controls. Key releases gate direction changes so a held brake stays a brake.
const Truck = preload("res://physics/truck.gd")
const Drive = preload("res://physics/powertrain.gd")
const Profile=preload("res://vehicle/control_profile.gd")
const Rumble=preload("res://vehicle/rumble.gd")
const Pointer=preload("res://vehicle/pointer.gd")
var pointer:=Pointer.new()
var profile:=Profile.new()
var rumble:=Rumble.new()
var device := -1
var crawl := false
var driving_crawl:=false
const LOW_STEPS:=[2.,3.5,5.4,7.5,10.]
const HIGH_STEPS:=[5.,7.,9.,12.,15.]
var pace:=2
var _pace_mps:=-1.
var gentle := false
var hold := true
var sensitivity := 1.0
var vibration := true
var _blocked := false
var _reverse_ready := true
var _reverse_time := 0.0
var _hill_hold := 0.0
var _hold_level := 0.0
var _foot_brake:=false
var _pedal_down := false
var _crawl_trim := 0.0
var step_load:=0.

func _init() -> void:
	refresh()

func refresh() -> void:
	var pads := Input.get_connected_joypads()
	if pads.has(device):return
	rumble.reset()
	device = -1 if pads.is_empty() else pads[0]

func quiet()->void:
	pointer.clear()
	if device>=0 and Input.get_connected_joypads().has(device):Input.stop_joy_vibration(device)
	rumble.reset()

func reset() -> void:
	quiet()
	hold = true
	_blocked = false
	_reverse_ready = true
	_reverse_time = 0.0
	_hill_hold = 0.0
	_hold_level = 0.0
	_foot_brake=false
	_pedal_down = false
	_crawl_trim = 0.0
	step_load=0.
	_pace_mps=-1.
	crawl = false
	driving_crawl=false
	gentle = false

func button(id: JoyButton) -> bool:
	return device >= 0 and Input.is_joy_button_pressed(device,id)

func stick(id: JoyAxis) -> float:
	if device < 0:
		return 0.0
	var raw := Input.get_joy_axis(device,id)
	if id==JOY_AXIS_LEFT_X:return profile.wheel(raw)
	var v := maxf(0.0,(absf(raw)-0.105)/0.895)
	return signf(raw) * lerpf(v*v,v,0.45)

func trigger(id: JoyAxis) -> float:
	if device < 0:
		return 0.0
	return profile.pedal(Input.get_joy_axis(device,id),id==JOY_AXIS_TRIGGER_RIGHT)

func raw_axes()->Vector3:
	if device<0:return Vector3.ZERO
	return Vector3(Input.get_joy_axis(device,JOY_AXIS_LEFT_X),Input.get_joy_axis(device,JOY_AXIS_TRIGGER_RIGHT),Input.get_joy_axis(device,JOY_AXIS_TRIGGER_LEFT))

func lever()->float:
	return profile.lever(Input.get_joy_axis(device,JOY_AXIS_RIGHT_Y)) if device>=0 else 0.

func _key(a: Key,b: Key) -> float:
	return 1.0 if Input.is_physical_key_pressed(a) or Input.is_physical_key_pressed(b) else 0.0

func clutch_down()->bool:
	return Input.is_physical_key_pressed(KEY_SHIFT) or button(JOY_BUTTON_LEFT_SHOULDER) or lever()>.92

func target_speed(low:bool)->float:
	return LOW_STEPS[pace] if low else HIGH_STEPS[pace]

func update(car: Truck,dt: float) -> void:
	var clutch:=car.drive.manual
	var down:=Input.is_physical_key_pressed(KEY_SHIFT) or button(JOY_BUTTON_LEFT_SHOULDER)
	crawl=down and not clutch.enabled
	gentle = Input.is_physical_key_pressed(KEY_Z) and not crawl
	if clutch.enabled:
		clutch.request=1. if down else (.54 if Input.is_physical_key_pressed(KEY_Q) else lever())
		clutch.careful=gentle
	# Feather either pedal at reduced effort, including reverse. Analogue
	# triggers retain their full range even when the modifier is held.
	var effort := profile.gentle() if gentle else 1.0
	var gas := maxf(_key(KEY_W,KEY_UP)*effort,trigger(JOY_AXIS_TRIGGER_RIGHT))
	var stop := maxf(_key(KEY_S,KEY_DOWN)*effort,trigger(JOY_AXIS_TRIGGER_LEFT))
	var keyboard := _key(KEY_D,KEY_RIGHT)-_key(KEY_A,KEY_LEFT)
	var analog := stick(JOY_AXIS_LEFT_X)
	# Only the physical rack filters the key. A second filter here kept adding
	# lock for several ticks *after* a short tap had been released.
	var digital := keyboard!=0.0
	car.key_steering=digital
	car.steering = keyboard if digital else analog
	if pointer.active:
		var mixed:=pointer.resolve(car.steering,gas,stop)
		car.steering=mixed.x
		gas=mixed.y
		stop=mixed.z
	car.steering_response = sensitivity if digital else 1.0
	car.handbrake = Input.is_physical_key_pressed(KEY_SPACE) or button(JOY_BUTTON_A)
	apply_pedals(car,dt,gas,stop)
	if device>=0 and vibration and profile.values[Profile.RUMBLE]>0:
		var result:=rumble.sample(car,dt,profile.values[Profile.RUMBLE]*.01)
		if rumble.ready and result.length_squared()>.00055:
			Input.start_joy_vibration(device,result.x,result.y,.055)

func apply_pedals(car: Truck,dt: float,gas: float,stop: float) -> void:
	var speed := car.speed
	var drive := car.drive
	drive.obstacle_load=0.
	driving_crawl=false
	if drive.manual.enabled:
		# Only the spawn brake remains. No automatic reverse, hill-hold
		# or anti-stall clutch pressure when the driver owns this pedal.
		if gas>.035 or stop>.06:hold=false
		car.throttle=gas
		car.brake=1. if hold else stop
		_hill_hold=0.
		_hold_level=0.
		_foot_brake=false
		return
	if stop < 0.04:
		_blocked = false
		_reverse_time = 0.0
		# Re-arm only with a released pedal after reaching rest. A brake
		# applied even during an inching manoeuvre must stay a brake until
		# released. A newly spawned, auto-held vehicle is ready to back up.
		_reverse_ready = gas<.035 and (hold or car.braked_to_rest or absf(speed)<.065)
	elif not _reverse_ready or absf(speed)>.37 or gas > 0.05:
		_blocked = true
	if drive.gear >= 0 and stop > 0.14 and not _blocked and absf(speed) < 0.40:
		_reverse_time += dt
		if _reverse_time > 0.24:
			drive.shift(-1)
	if gas > 0.05 and drive.gear < 0 and absf(speed) < 0.36:
		drive.shift(1)
	if drive.gear < 0:
		var forward := gas
		gas = stop
		stop = forward
	var direction := -1.0 if drive.gear < 0 else 1.0
	var grade := -car.basis.z.y * direction
	# On an uphill launch retain brake pressure only while the clutch takes up.
	# Trigger once on the pedal edge. A stalled climb cannot re-arm itself.
	if not _pedal_down and gas > 0.035 and absf(speed)<0.34 and grade>.06 and (hold or _hill_hold>0.):
		var release := .44 if drive.mode==Drive.LOW else 1.06
		_hill_hold=maxf(_hill_hold,release+drive.shift_time*2.65)
		_hold_level=1.
	_pedal_down = gas > 0.035
	if _pedal_down:
		hold = false
	# Detect a real stop, not a speed threshold during rollout. If the
	# wheels stop as the driver lifts, retain only remaining line pressure.
	# Never raise pressure after lift, or feed this hold back into itself.
	if stop>.18 and gas<.03:_foot_brake=true
	elif car.braking<.1 or gas>.03 or hold:_foot_brake=false
	if _foot_brake and car.braked_to_rest:
		_hold_level=car.braking
		_hill_hold=.67
		if stop<=.18:_foot_brake=false
	if absf(speed) > 0.5:
		_hill_hold = 0.0
	_hill_hold = maxf(0,_hill_hold-dt*(2.65 if gas>0.02 else 1.0))
	if hold or _hill_hold > 0.0:
		stop = maxf(stop,1.0 if hold else _hold_level*smoothstep(0,0.23,_hill_hold))
	if crawl:
		driving_crawl=gas>.03
		var v := speed * direction
		var low := drive.mode==Drive.LOW
		var requested:=target_speed(low)/3.6
		# Ramp a change in set point to avoid an abrupt brake application,
		# including engagement above the selected descent speed.
		if _pace_mps<0.:_pace_mps=maxf(requested,v)
		_pace_mps=move_toward(_pace_mps,requested,dt*(1.65 if _pace_mps<requested else 1.38))
		var desired:=_pace_mps
		var error := desired-v
		# Estimate crank torque to hold a given grade at this gear ratio.
		# The torque curve climbs steeply near idle. A fixed throttle bias
		# there would magnify small speed errors as the clutch locks.
		var resistance:=0.
		var weight:=car.mass*9.81
		var edge_force:=0.
		# Only a loaded, climbable face in the rolling plane calls for
		# extra torque. Axle-height sidewall contacts do not qualify.
		for wheel in car.wheels:
			resistance+=wheel.rolling_drag()
			var slope:=wheel.normal.dot(car.basis.z)*direction
			if slope>.16 and wheel.normal.dot(car.basis.y)>.27 and wheel.wall.squash<.006:
				edge_force+=wheel.load_n*(slope-.08)
		var assist:=clampf(edge_force/weight,0.,.51)*smoothstep(.015,.28,error) if gas>.15 and stop<.12 else 0.
		# The elastic shafts need time to wind up against a stone edge.
		# Respond as the measured load builds and ease off over the lip.
		step_load=lerpf(step_load,assist,1.-exp(-dt*(56. if assist>step_load else 11.)))
		if gas>.10:drive.obstacle_load=step_load*gas
		var ratio:=maxf(1.,absf(drive.ratio()))
		var load:=grade+clampf(resistance/weight,0.,.165)
		var torque:=(load+step_load)*weight*.41/(.9*ratio)
		var drag:=16.+drive.rpm*.0095
		var base:=(torque+drag)/(drive.available_torque()+drag)
		# A lightly loaded engine near idle already receives governor
		# torque. Reduce the bias while feathering the launch clutch.
		var idle_help:=1.-smoothstep(685.,980.,desired*ratio*drive.RPM/.414)
		base*=1.-.58*idle_help*(1.-smoothstep(.025,.20,load+step_load))
		# Integrate only the small remaining error while in contact. Do
		# not store an acceleration request behind a rock or a held brake.
		if gas>.30 and stop<.12 and car.grounded>=2 and absf(error)<.64 and is_equal_approx(requested,desired):
			_crawl_trim=clampf(_crawl_trim+error*dt*.225,-.115,.16)
		else:
			_crawl_trim=move_toward(_crawl_trim,0.,dt*.20)
		var effort:=base+_crawl_trim+error*(.36 if low else .55)
		var ceiling:=(.34 if low else .52)+maxf(grade,0.)*1.55+step_load*1.45
		gas *= clampf(effort,0.,minf(1.,ceiling))
		if desired>requested and v>requested+.12:gas=0.
		# Keep the road brakes out of the throttle loop on a climb. When
		# coasting downhill, gravity compensation works in reverse as well.
		if gas<.018 or error<-.42:
			gas=0.
			# At walking speed the launch clutch opens. Do not count on
			# engine drag below idle. With no gas this is a speed cap.
			var coupled:=smoothstep(850.,1185.,v*ratio*drive.RPM/.414)
			var engine_brake:=drag*ratio/(.9*.41*weight)*coupled
			var descent:=maxf(0.,-load-engine_brake)
			var limit:=descent*.86*smoothstep(-.27,.03,-error)-error*.52
			stop = maxf(stop,clampf(limit,0.,.96))
	else:
		_crawl_trim=0.
		_pace_mps=-1.
		step_load=0.
	car.throttle = gas if stop < 0.2 or _hill_hold>0.0 else 0.0
	car.brake = stop

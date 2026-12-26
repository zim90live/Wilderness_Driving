extends RigidBody3D
## Mechanical simulation. No rendering or input dependencies, also run by tests/.
const Chassis=preload("res://physics/chassis.gd")
var chassis:=Chassis.new()
const Axle=preload("res://physics/axle.gd")
var axle:=Axle.new()
const Underbody=preload("res://physics/underbody.gd")
var underbody:=Underbody.new()
const Winch = preload("res://physics/winch.gd")
const Soil = preload("res://physics/soil.gd")
const Wheel = preload("res://physics/wheel.gd")
const Drive = preload("res://physics/powertrain.gd")
const Water = preload("res://physics/water.gd")
const Stability=preload("res://physics/stability.gd")
const Rack=preload("res://physics/rack.gd")
var column:=Rack.new()
const MASS := 2150.0
const CG_HEIGHT := 0.746
const TRACK := 1.68
const BASE := 2.82
const FRONT := 0.535
const SUBSTEPS := 6
var wheels: Array[Wheel] = []
var drive := Drive.new()
var winch := Winch.new()
var water := Water.new()
var stability:=Stability.new()
var terrain := Callable()
var soil: Soil
var throttle := 0.0
var brake := 0.0
var handbrake := false
var steering := 0.0 # Positive right.
var steering_response := 1.0 # Only digital turn-in. Rack travel and return speed stay mechanical.
var key_steering:=false
var pressure := 1.0 # 1.0 = 240 kPa
var wetness := 0.0
var rack := 0.0
var speed := 0.0
var braked_to_rest := false
var indicated_speed := 0.0
var braking := 0.0
var grounded := 0
var g_force := Vector3.ZERO
var abs_active := false
var max_travel_speed := 0.0
var _last_velocity := Vector3.ZERO
var _resetting := true
var _spawn := Transform3D.IDENTITY

func _init() -> void:
	name = "Sable"
	mass = MASS
	center_of_mass_mode = CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3.ZERO
	inertia = Vector3(3510.0, 4100.0, 1050.0)
	linear_damp_mode = DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp_mode = DAMP_MODE_REPLACE
	angular_damp = 0.0
	collision_layer = 2
	collision_mask = 1
	can_sleep = false
	continuous_cd = true
	for i in 4:
		var x := TRACK * (-0.5 if i % 2 == 0 else 0.5)
		var z := BASE * (FRONT - 1.0 if i < 2 else FRONT)
		var weight := MASS * 9.81 * 0.5 * (FRONT if i < 2 else 1.0 - FRONT)
		wheels.append(Wheel.new(x, z, weight, CG_HEIGHT))
	chassis.install(self,CG_HEIGHT)
	alignment()

func recover(pose: Transform3D) -> void:
	winch.detach()
	axle.clear()
	chassis.clear()
	underbody.clear()
	water.reset()
	stability.reset()
	column.clear()
	_spawn = pose
	_resetting = true
	global_transform = pose
	reset_physics_interpolation()
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	speed = 0.0
	indicated_speed=0.
	braked_to_rest=false
	steering = 0.0
	steering_response = 1.0
	key_steering=false
	rack = 0.0
	throttle = 0.0
	brake = 0.0
	braking = 0.0
	handbrake = false
	grounded = 0
	g_force = Vector3.ZERO
	_last_velocity = Vector3.ZERO
	for wheel in wheels:
		wheel.reset()
		wheel.rubber.fill(pressure)
	alignment()
	drive.reset()

func alignment()->void:
	wheels[0].link.front(wheels[0].travel,-1.)
	wheels[1].link.front(wheels[1].travel,1.)
	var delta:=wheels[3].travel-wheels[2].travel
	wheels[2].link.rear(delta,TRACK,-1.)
	wheels[3].link.rear(delta,TRACK,1.)

func _beam_step(dt:float,bar:float)->void:
	var left:=wheels[2]
	var right:=wheels[3]
	var u:=left.travel_speed
	var v:=right.travel_speed
	var diff:=v-u
	for i in range(2,4):
		var torque:=4700. if handbrake else stability.torque[i]
		wheels[i].contact_step(dt,torque,drive.aids and not handbrake,handbrake,diff)
	# The work of the track and roll terms belongs to delta=qR-qL.
	var general:=left.geometry_n+right.geometry_n
	var a:=left.suspension(bar,axle.left_n-general)
	var b:=right.suspension(-bar,axle.right_n+general)
	var coupled:=left.link.shift_rate**2+right.link.shift_rate**2
	var exchange:=(b-a)*coupled/(1.+2.*coupled)
	left.advance(dt,a+exchange)
	right.advance(dt,b-exchange)
	var rate:=right.travel_speed-left.travel_speed
	left.finish(dt,u,rate,rate-diff)
	right.finish(dt,v,rate,rate-diff)

func view_pose()->Transform3D:
	# On a reset during an idle frame the previous interpolation sample can
	# still refer to the old spawn. Never cast a camera or a cable across
	# the map. Ordinary suspension and steering retain subframe smoothing.
	var pose:=get_global_transform_interpolated()
	var live:=global_transform
	if _resetting or live.origin.distance_squared_to(pose.origin)>.64 or live.basis.z.dot(pose.basis.z)<.90:
		return live
	return pose

func _steer(dt: float) -> void:
	var v := absf(speed)
	var lock := Rack.LOCK / (1.0 + 0.015 * v * v)
	var at_speed:=smoothstep(11.,22.,v)
	var reserve:=smoothstep(.4,1.,absf(steering))
	lock*=1.+at_speed*reserve*(.21 if key_steering else .6)
	var command:=-clampf(steering,-1.,1.)
	var target := command * (Rack.LOCK if column.mode==Rack.DIRECT else lock)
	var returning := absf(target) < absf(rack) or rack * target < 0.0
	var rate := (1.77 if returning else 1.02 * steering_response) / (1.0 + 0.012 * v * v)
	# At speed the available steering travel is already small. A second
	# proportional reduction in rate delayed a correction after a lane change.
	rate*=1.+at_speed*(.36 if key_steering and not returning else 2.14)
	# Finite steering assist. A tyre blocked by a wall limits further
	# steering travel, but turning away from contact remains possible.
	var reaction:=wheels[0].wall.aligning+wheels[1].wall.aligning
	var drive_dir:=signf(target-rack)
	var opposing:=-drive_dir*reaction
	var assist:=1.-smoothstep(240.,720.,opposing)
	if column.mode==Rack.ASSISTED:
		column.target=target
		var prior:=rack
		rack=move_toward(rack,target,rate*assist*dt)
		column.rate=(rack-prior)/dt
	else:rack=column.advance(dt,rack,command,lock,rate,speed,assist)
	if reaction*rack<0. and opposing>800.:
		rack=move_toward(rack,0.,dt*smoothstep(800.,2350.,opposing)*1.44)
	# Parallel rear axle; inside front follows the tighter Ackermann circle.
	for i in 2:
		wheels[i].steer = atan2(BASE * tan(rack), BASE + wheels[i].mount.x * tan(rack))

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if not _resetting:chassis.observe(state)
	if _resetting:
		state.transform = _spawn
		state.linear_velocity = Vector3.ZERO
		state.angular_velocity = Vector3.ZERO
		_resetting = false
	var dt := state.step
	var pose := state.transform
	var v := state.linear_velocity
	speed = -pose.basis.z.dot(v)
	g_force = g_force.lerp(pose.basis.inverse() * (v - _last_velocity) / (dt * 9.81), 1.0 - exp(-dt * 10.0))
	_last_velocity = v
	_steer(dt)
	braking = move_toward(braking, brake, dt * (5.5 if brake > braking else 9.5))
	water.update(dt,pose,v,state.angular_velocity,wheels)
	drive.flooded=water.flooded
	drive.update(dt, wheels, speed, throttle, braking, handbrake)
	for w in wheels:
		w.sample(state, terrain, pressure, soil,wetness)
	axle.sample(state,wheels[2],wheels[3],wetness)
	stability.update(dt,wheels,speed,v.dot(pose.basis.x),-state.angular_velocity.dot(pose.basis.y),rack,BASE,braking,drive.aids and drive.stability_enabled and not handbrake)
	drive.engine_load=minf(drive.engine_load,stability.engine_limit)
	var h := dt / SUBSTEPS
	for j in SUBSTEPS:
		for w in wheels:w.before_spin=w.spin
		drive.integrate(h, wheels)
		axle.integrate(h,wheels[2].travel_speed,wheels[3].travel_speed,1./SUBSTEPS)
		var front_bar := (wheels[0].travel - wheels[1].travel) * 12400.0
		var rear_bar := (wheels[2].travel - wheels[3].travel) * 7100.0
		if drive.mode == Drive.LOW:
			front_bar *= 0.12
		wheels[0].integrate(h,front_bar,stability.torque[0],drive.aids)
		wheels[1].integrate(h,-front_bar,stability.torque[1],drive.aids)
		_beam_step(h,rear_bar)
	alignment()
	grounded = 0
	abs_active = false
	max_travel_speed = 0.0
	var total := -v * (0.655 * v.length()) + water.force + axle.force
	var torque_world := water.torque + axle.torque
	var fastest:=0.
	for w in wheels:
		var hub:=pose*w.centre()
		w.disc.update(dt,w.spin,speed,wetness,water.level-hub.y)
		w.rubber.update(dt,w.spin,speed,wetness,water.level-hub.y,w.disc)
		if w.load_n > 60:
			grounded += 1
			fastest=maxf(fastest,absf(w.spin))
		if w.brake_factor < 0.93:
			abs_active = true
		max_travel_speed = maxf(max_travel_speed, absf(w.travel_speed))
		w.force /= SUBSTEPS
		w.lateral_shear/=SUBSTEPS
		total += w.force
		torque_world += (w.contact - pose.origin).cross(w.force)
		torque_world += w.moment_correction / SUBSTEPS
	underbody.sample(dt,axle,chassis)
	column.sense(dt,pose.basis,wheels,speed,pressure)
	# Pitch rebound moves the CG after all four wheels stop. Confirm that
	# the loaded wheels are stationary and the body is not sliding. Keep
	# raw CG velocity for the tyre forces and the engineering data logger.
	var footprint:=v+state.angular_velocity.cross(-pose.basis.y*CG_HEIGHT)
	braked_to_rest=(braking>.1 or handbrake) and grounded>=3 and fastest<.14 and absf(speed)<.37 and footprint.length()<.23
	indicated_speed=0. if braked_to_rest else lerpf(indicated_speed,speed,1.-exp(-dt*14.))
	if winch.attached:
		var pull := winch.tension(dt,pose,v,state.angular_velocity)
		total += pull
		torque_world += (pose.basis*Winch.MOUNT).cross(pull)
	state.apply_central_force(total)
	state.apply_torque(torque_world)

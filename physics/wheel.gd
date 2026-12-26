extends RefCounted
## One quarter-car. Local +Y is bump travel, -Z is forward.
## All distances in m, angular velocities in rad/s and loads in N.
const Heat=preload("res://physics/tyre_heat.gd")
const Disc=preload("res://physics/disc.gd")
const Soil = preload("res://physics/soil.gd")
const Ground = preload("res://physics/ground.gd")
const Tread = preload("res://physics/tread.gd")
const Sidewall=preload("res://physics/sidewall.gd")
const Links=preload("res://physics/links.gd")
var link:=Links.new()
var geometry_n:=.0
var vertical_n:=.0
var _tire_map:=Vector3.ZERO
var _wall_map:=Vector3.ZERO
var _lower_map:=Vector3.ZERO
var _side_map:=Vector3.ZERO
var _hub:=Vector3.ZERO
var _body_up:=.0
var _geometry_up:=.0
const RADIUS := Tread.RADIUS
const INERTIA := 3.15
const UNSPRUNG := 55.0
const BUMP := 0.168
const DROOP := Tread.DROOP
const TYRE_K := 242000.0
var mount: Vector3
var is_front: bool
var preload_n: float
var spring_rate: float
var spring_scale := 1.0
var compression_scale := 1.0
var rebound_scale := 1.0
var steer := 0.0
var spin := 0.0
var angle := 0.0
var travel := 0.0
var travel_speed := 0.0
var tyre_squash := 0.0
var load_n := 0.0
var slip := 0.0
var slip_angle := 0.0
var slide := 0.0
var surface := Ground.ROAD
var contact := Vector3.ZERO
var normal := Vector3.UP
var force := Vector3.ZERO
var lateral_shear:=0.
var moment_correction:=Vector3.ZERO
var floor_squash:=0.
var floor_load:=0.
var brake_factor := 1.0
var traction_brake := 0.0
var brake_torque:=0.
var disc:Disc
var rubber:=Heat.new()
var before_spin:=0.
var sink := 0.0
var rut := 0.0

var _gap := 1.0
var _up: Vector3
var _ahead: Vector3
var _right: Vector3
var _vx: float
var _vy: float
var _vz: float
var _footprint:=0.
var _deflection := Vector2.ZERO
var tread := Tread.new()
var wall:=Sidewall.new()
var _prev_steer:=0.
var _brake_held:=false
var _prev_hub_speed := 0.0
var _hub_speed := 0.0
var _initialized := false
var _stiffness := TYRE_K
var _pressure := 1.0
var _friction := 1.0
var _roll := 0.0
var _floor_gap:=0.
var _floor_velocity:=Vector3.ZERO
var _contact_velocity:=Vector3.ZERO
var _axle:=Vector3.RIGHT

func _init(x: float, z: float, weight: float, height: float) -> void:
	mount = Vector3(x, RADIUS - weight / TYRE_K - height, z)
	is_front = z < 0.0
	disc=Disc.new(is_front)
	preload_n = weight - UNSPRUNG * 9.81
	spring_rate = 35400.0 if is_front else 31500.0

func reset() -> void:
	wall.clear()
	disc.reset()
	rubber.reset()
	before_spin=0.
	_brake_held=false
	_prev_steer=0.
	steer = 0.0
	spin = 0.0
	angle = 0.0
	travel = 0.0
	travel_speed = 0.0
	load_n = 0.0
	floor_squash=0.
	floor_load=0.
	moment_correction=Vector3.ZERO
	tyre_squash = 0.0
	slip = 0.0
	slip_angle = 0.0
	slide = 0.0
	brake_factor = 1.0
	traction_brake = 0.0
	brake_torque=0.
	sink = 0.0
	rut = 0.0
	_footprint=0.
	_deflection = Vector2.ZERO
	_initialized = false

func centre()->Vector3:
	return link.centre(mount,travel)

func orientation()->Basis:
	return link.basis(steer)

func sample(state: PhysicsDirectBodyState3D, terrain: Callable, pressure: float, soil: Soil, wetness:=0.) -> void:
	var pose := state.transform
	_up = pose.basis.y
	var yaw:=pose.basis*orientation()
	_hub=pose*centre()
	# Keep the envelope's ray grid centred on the tilted wheel rather
	# than letting the wheel plane rotate about its static ride height.
	var hub:=_hub-yaw.y*travel
	pressure=rubber.fill(pressure)
	wall.locate(state,_hub,yaw,(steer-_prev_steer)/state.step,pressure,wetness)
	if wall.squash>0.:
		_wall_map=link.velocity_map(pose.basis,wall.point-_hub)
	_side_map=pose.basis.x*link.shift_rate
	_prev_steer=steer
	tread.locate(state.get_space_state(),hub,yaw,travel)
	var best:=tread.support
	contact=tread.contact
	normal=tread.normal
	if best < -0.5:
		contact = _hub - yaw.y*RADIUS
	elif tread.on_rock:
		surface = Ground.ROCK
	elif terrain.is_valid():
		surface = terrain.call(contact)
	else:
		surface = Ground.ROAD
	_pressure = pressure
	_stiffness = TYRE_K * (0.33 + pressure * 0.67)
	var loose := surface == Ground.MUD or surface == Ground.SAND
	var soft := loose or surface == Ground.GRASS or surface == Ground.GRAVEL
	_friction = Ground.GRIP[surface] * (1.0 + (1.0 - pressure) * (0.34 if soft else -0.08))
	_friction*=rubber.grip()
	_roll = Ground.ROLL[surface] * (1.0 + (1.0 - pressure) * (-0.42 if loose else 0.6))
	rut = 0.0
	if soil != null and best > -0.5:
		var patch := soil.sample(contact)
		rut = patch.y
		# The broad-phase surface stays rigid; suspension and tyre forces see
		# the compacted support, including the cross-slope of the furrow.
		if rut > .00001:
			contact.y -= rut
			normal = (normal + Vector3(patch.x,0.,patch.z)*normal.y).normalized()
			_roll += rut*.41
			_friction *= maxf(.74,1.-rut*1.54)
	var target_sink := (0.016 + 0.064 * slide) * pressure if loose and load_n > 300.0 else 0.0
	sink = move_toward(sink, target_sink, state.step * (0.105 if target_sink > sink else 0.28))
	_gap = (best - travel - sink) * normal.dot(yaw.y) - rut * normal.y
	_tire_map=link.velocity_map(pose.basis,contact-_hub)
	_ahead = normal.cross(yaw.x).normalized()
	_right = _ahead.cross(normal)
	var arm := contact - pose.origin
	var v := state.linear_velocity + state.angular_velocity.cross(arm)
	_floor_gap=0.
	moment_correction=Vector3.ZERO
	if tread.secondary>0.:
		_axle=yaw.x
		_floor_gap=(tread.floor_height-travel-sink)*tread.floor_normal.dot(yaw.y)-rut*tread.floor_normal.y
		_lower_map=link.velocity_map(pose.basis,tread.floor_point-_hub)
		_floor_velocity=state.linear_velocity+state.angular_velocity.cross(tread.floor_point-pose.origin)
		_contact_velocity=v
	_vx = v.dot(_ahead)
	_vy = v.dot(normal)
	_vz = v.dot(_right)
	if wetness>0.:
		_friction*=Ground.wet_grip(surface,wetness,_vx)
		_roll+=Ground.WET_ROLL[surface]*wetness
	if soil != null and loose and best > -0.5:
		soil.deform(contact,surface,pressure,load_n,absf(_vx),absf(spin*.414-_vx)+absf(_vz)*.5,state.step)
	_hub_speed = _up.dot(state.linear_velocity + state.angular_velocity.cross(_hub - pose.origin))
	if _initialized:
		travel_speed += _prev_hub_speed - _hub_speed
	else:
		_initialized = true
	_prev_hub_speed = _hub_speed
	force = Vector3.ZERO
	lateral_shear=0.

func friction()->float:
	return _friction*clampf(1.-.085*(load_n/5300.-1.),.73,1.085)

func rolling_drag()->float:
	return load_n*(_roll+sink*.84)

func integrate(dt:float,antiroll:float,brake_nm:float,use_abs:bool,hand:=false,housing_n:=.0)->void:
	contact_step(dt,brake_nm,use_abs,hand,travel_speed)
	var net:=suspension(antiroll,housing_n+geometry_n)
	var old:=travel_speed
	advance(dt,net/(1.+link.shift_rate*link.shift_rate))
	finish(dt,old,travel_speed,travel_speed-old)

func contact_step(dt:float,brake_nm:float,use_abs:bool,hand:bool,geometry_speed:float)->void:
	if not hand:brake_nm*=disc.capacity
	var anti_spin:=traction_brake*disc.capacity
	_body_up=_up.dot(normal)
	_geometry_up=_tire_map.dot(normal)
	var normal_speed:=_vy+travel_speed*_body_up+geometry_speed*_geometry_up
	tyre_squash = maxf(0.0, _gap)
	load_n = clampf(tyre_squash * _stiffness - normal_speed * 1550.0, 0.0, 78000.0) if _gap > 0.0 else 0.0
	var contact_reaction:=normal*load_n
	var forward:=_ahead
	var transverse:=_right
	var lower_share:=0.
	floor_squash=0.
	floor_load=0.
	var mapped:=travel_speed*_up+_tire_map*geometry_speed
	var vx := _vx + mapped.dot(_ahead)
	var vz := _vz + mapped.dot(_right)
	if tread.secondary>0.:
		# Keep the footprint on the lower plane when a distinct upper edge
		# is pushing the shoulder. Both contacts have their own spring and
		# damping. Their resultant sets the tangent frame and shear budget.
		var n:=tread.floor_normal
		var bottom:=_floor_velocity+_up*travel_speed+_lower_map*geometry_speed
		var vertical:=n.dot(bottom)
		floor_squash=maxf(0.,_floor_gap)
		if _floor_gap>0.:
			floor_load=tread.secondary*clampf(_floor_gap*_stiffness-vertical*1550.,0.,78000.)
			lower_share=floor_load/maxf(1.,load_n+floor_load)
			contact_reaction+=n*floor_load
			load_n=contact_reaction.length()
			var axis:=contact_reaction.normalized()
			forward=axis.cross(_axle).normalized()
			transverse=forward.cross(axis)
			var v:=(_contact_velocity+mapped).lerp(bottom,lower_share)
			vx=v.dot(forward)
			vz=v.dot(transverse)
		_floor_gap-=dt*vertical
	var radius := RADIUS - minf(lerpf(tyre_squash,floor_squash,lower_share), 0.075) * 0.48
	# The provisional speed already contains the shaft impulse but not
	# its opposite road reaction. During sticking contact use the complete
	# previous step instead, or a loaded stationary tyre will creep.
	var sticking:=1.-smoothstep(.025,.16,maxf(absf(vx),absf(before_spin*radius)))
	var rolling_speed:=lerpf(spin,before_spin,sticking)*radius
	# A static brake can react against shaft torque before any tyre motion.
	# Keep the original spin for the final impulse balance, including shear.
	# Otherwise a slipping clutch advances the footprint for one substep
	# before the brake cancels spin, even with the brake pedal fully down.
	if _brake_held and absf(vx)<1.9 and absf(spin)*INERTIA<=(brake_nm*brake_factor+anti_spin)*dt:
		rolling_speed=0.
	var relative := Vector2(rolling_speed - vx, -vz)
	var speed := maxf(absf(vx), absf(rolling_speed))
	slip = relative.x / maxf(1.0, speed)
	slip_angle = atan2(vz, maxf(absf(vx), 0.45))
	var shear := Vector2.ZERO
	var stored:=.0
	var peak: float = Ground.PEAK_SLIP[surface]
	if load_n > 1.0:
		# A transient elastic patch at rest, relaxing towards slip * length at speed.
		# The two shear components share ONE load-sensitive friction budget.
		# On re-contact, newly supported tread starts free of lateral
		# preload. Do not multiply strain from a narrow residual patch
		# by the complete landing load.
		var area:=minf(1.,load_n/(preload_n+UNSPRUNG*9.81))
		if area>_footprint and speed<2.:
			_deflection.y*=lerpf(_footprint/area,1.,smoothstep(.55,2.,speed))
		_footprint=area
		var initial:=_deflection.length_squared()
		var length := 0.32 + 0.12 * (1.0 - _pressure)
		_deflection = (_deflection + relative * dt) / (1.0 + speed * dt / length)
		var limit := length * peak
		_deflection = _deflection.limit_length(limit)
		var mu := friction()
		var norm_slip := relative.length() / maxf(1.0, speed)
		slide = smoothstep(peak * 0.84, peak * 3.5, norm_slip)
		var cap := mu * load_n * lerpf(1.0, Ground.SLIDE[surface], slide)
		var elastic := _deflection / limit
		elastic.y *= 0.89 if surface==Ground.ROAD else 0.94
		var viscosity := 1.0 / (1.0 + speed * 0.65)
		var damping := Vector2(2250, 4600) * viscosity
		# At parking speed brake torque constrains rotation. Damp body motion
		# through the contact patch, otherwise elastic energy causes rollback.
		var parking := 1.0-smoothstep(0.07, 1.4, maxf(speed,absf(vz)))
		damping.x += parking*smoothstep(35.0,530.0,brake_nm)*13800.0
		damping.y += parking*6600.0
		var lateral:float=Ground.LATERAL[surface]
		shear=elastic*mu*load_n + relative*damping
		# Blend the parking brush into a progressively saturating cornering
		# curve. Keep longitudinal demand in the same combined-slip budget.
		# Front steering compliance and rear axle stiffness give a modest
		# understeer gradient before the rear tyres approach breakaway.
		if speed>1.8:
			var stiffness:float=(1.41 if is_front else 1.70)
			stiffness*=clampf(1.-.128*(load_n/5300.-1.),.78,1.14)
			var demand:=_deflection.y/limit*stiffness
			var shaped:=demand/sqrt(sqrt(1.+demand**4))
			var moving:=shaped*lateral*mu*load_n+relative.y*damping.y*.066
			shear.y=lerpf(shear.y,moving,smoothstep(1.8,8.,speed))
		# Scale the demand into friction-ellipse coordinates. Do not cut
		# longitudinal grip twice while braking and steering together.
		shear.y/=lateral
		shear=shear.limit_length(cap)
		shear.y*=lateral
		# Plastic return at walking speed. The viscous and elastic parts
		# share a friction cap. Only retain strain supported by the part
		# of each reaction left over after viscous damping. The lateral
		# bound matters when landing with significant track change.
		if parking>0. and _deflection.x*relative.x>0.:
			var room:=maxf(0.,absf(shear.x)-absf(relative.x)*damping.x)
			var allowed:=room*limit/maxf(1.,mu*load_n)
			_deflection.x=signf(_deflection.x)*lerpf(absf(_deflection.x),minf(absf(_deflection.x),allowed),parking)
		if parking>0. and _deflection.y*relative.y>0.:
			var room:=maxf(0.,absf(shear.y)-absf(relative.y)*damping.y)
			var allowed:=room*limit/maxf(1.,mu*load_n*(.89 if surface==Ground.ROAD else .94))
			_deflection.y=signf(_deflection.y)*lerpf(absf(_deflection.y),minf(absf(_deflection.y),allowed),parking)
		# Do not count recoverable footprint loading as slip heat.
		stored=maxf(0.,_deflection.length_squared()-initial)*.5*mu*load_n/limit
	else:
		_footprint=0.
		_deflection *= maxf(0.0, 1.0 - dt * 80.0)
		slide = 0.0

	# A brake may stop the wheel but never drive it backwards.
	if use_abs and absf(vx) > 2.1 and brake_nm > 10.0:
		var locked := -slip * signf(vx) > peak * 1.15
		brake_factor = move_toward(brake_factor, 0.04 if locked else 1.0, dt * (13.0 if locked else 3.9))
	else:
		brake_factor = 1.0
	var resistance := radius * rolling_drag()
	if wall.squash>0.:
		wall.integrate(dt,spin,0.,_up*travel_speed+_wall_map*geometry_speed)
		spin+=dt*wall.spin_nm/INERTIA
	spin -= dt * shear.x * radius / INERTIA
	brake_torque=brake_nm*brake_factor+anti_spin
	var service_nm:=0. if hand else minf(brake_torque,absf(spin)*INERTIA/dt)
	spin = move_toward(spin, 0.0, dt * (brake_torque + resistance + 0.12 * absf(spin)) / INERTIA)
	if service_nm>0.:disc.friction(dt,service_nm,before_spin,spin)
	if load_n>1.:
		# Both endpoints include the brake and shaft reactions. Slip work
		# belongs to the contact, not the rotor, even for a locked wheel.
		var rate:=.5*(before_spin+spin)
		var work:=(shear.x*(rate*radius-vx)-shear.y*vz)*dt
		var rubber_loss:=minf(resistance,load_n*radius*.0116*clampf(1.82-.82*_pressure,.53,1.7))
		var radial_loss:=minf(load_n,1550.*absf(normal_speed))*absf(normal_speed)
		rubber.contact(maxf(0.,work-stored)*float(Heat.HEAT_SHARE[surface]),(rubber_loss*absf(rate)+radial_loss)*dt)
	_brake_held=spin==0. and brake_torque>1.
	angle = wrapf(angle + spin * dt, -PI, PI)

	var shear_force:=forward*shear.x+transverse*shear.y
	lateral_shear+=shear.y
	var tyre_force := contact_reaction+shear_force
	geometry_n=_tire_map.dot(tyre_force)
	if wall.squash>0.:
		tyre_force+=wall.reaction
		geometry_n+=_wall_map.dot(wall.reaction)
		moment_correction+=(wall.point-contact).cross(wall.reaction)
	if lower_share>0.:
		var lower_force:=tread.floor_normal*floor_load+shear_force*lower_share
		moment_correction+=(tread.floor_point-contact).cross(lower_force)
		geometry_n+=(_lower_map-_tire_map).dot(lower_force)
	vertical_n=tyre_force.dot(_up)
	force+=tyre_force

func suspension(antiroll:float,housing_n:float)->float:
	# Digressive damper with greater resistance on rebound, plus progressive end stops.
	var damping := 3400.0 if travel_speed > 0 else 4850.0
	var damper := travel_speed * (1100.0 + (damping - 1100.0) / (1.0 + absf(travel_speed) * 1.35))
	damper *= compression_scale if travel_speed > 0 else rebound_scale
	var spring := preload_n + travel * spring_rate * spring_scale + damper + antiroll
	spring += pow(maxf(0, travel - 0.104), 2) * 2600000.0
	spring -= pow(maxf(0, -travel - 0.149), 2) * 2100000.0
	var unsprung_gravity := _up.y * UNSPRUNG * 9.81
	return vertical_n+housing_n-spring-unsprung_gravity

func advance(dt:float,net:float)->void:
	travel_speed = clampf(travel_speed + net * dt / UNSPRUNG, (-DROOP - travel) / dt, (BUMP - travel) / dt)
	travel += travel_speed * dt

func finish(dt:float,old_speed:float,geometry_speed:float,change:float)->void:
	_gap-=(_vy+travel_speed*_body_up+geometry_speed*_geometry_up)*dt
	# Subtract momentum at the wheel centre, not at the footprint.
	var stored:=(_up*(travel_speed-old_speed)+_side_map*change)*(UNSPRUNG/dt)
	force-=stored
	moment_correction-=(_hub-contact).cross(stored)

extends RefCounted
## One steering degree of freedom at the equivalent centre road wheel.
## +angle and +torque turn left around the chassis Y axis. Driver commands
## are already in this convention. All distances SI, torques in N m.
const Wheel=preload("res://physics/wheel.gd")
const Ground=preload("res://physics/ground.gd")
enum {ASSISTED,FEEDBACK,DIRECT}
const MODES:=["标准","路面反馈","直接转向"]
const RATIO:=15.7
const LOCK:=.593
const INERTIA:=7.15 # inertia of the wheels about both uprights plus reflected column
const SCRUB:=.026
const CASTER:=.092 # rad
const KINGPIN:=.19
var mode:=ASSISTED:
	set(value):
		if value!=mode:
			rate=0.
			servo=0.
			_held=false
		mode=clampi(value,ASSISTED,DIRECT)
var rate:=0.
var servo:=0.
var _held:=false
var raw_nm:=0.
var road_nm:=0.
var impulse_nm:=0.
var hand_nm:=0.
var left_nm:=0.
var right_nm:=0.
var return_nm:=0.
var target:=0.
var _last:=0.
var _rolling:=0.
var _grounded:=0.

func clear()->void:
	rate=0.
	servo=0.
	_held=false
	raw_nm=0.
	road_nm=0.
	impulse_nm=0.
	hand_nm=0.
	left_nm=0.
	right_nm=0.
	return_nm=0.
	target=0.
	_last=0.
	_rolling=0.
	_grounded=0.

static func trail_m(w:Wheel,pressure:float)->float:
	# Pneumatic trail shortens at combined-slip saturation. The mechanical
	# trail produced by caster is independent of this shift in shear centre.
	if w.load_n<=1.:return 0.
	var peak:float=Ground.PEAK_SLIP[w.surface]
	var norm:=Vector2(w.slip*.64,w.slip_angle*1.33).length()/peak
	var load_scale:=clampf(sqrt(w.load_n/(5550.*maxf(.43,w.rubber.ratio(pressure)))),.48,1.46)
	return .046*load_scale*(1.-smoothstep(.08,1.44,norm))

static func kingpin_nm(w:Wheel,basis:Basis,speed:float,pressure:float)->float:
	if w.load_n<=1.:return 0.
	var side:=signf(w.mount.x)
	var yaw:=basis*w.orientation()
	var lateral:=w.force.dot(yaw.x)
	var forward:=-w.force.dot(yaw.z)
	var mech:=(Wheel.RADIUS-minf(.075,w.tyre_squash))*tan(CASTER)
	# Only the sheared footprint contributes to pneumatic trail. On an
	# articulated axle the normal force can project sideways in body axes.
	var pneumatic:=w.lateral_shear*trail_m(w,pressure)*clampf(speed*1.45,-1.,1.)
	# Equal brake or drive forces cancel on a symmetric front axle. A
	# one-sided obstacle loads one scrub arm and supplies a steering pulse.
	var pull:=side*SCRUB*forward
	var jack:=w.load_n*SCRUB*(side*sin(CASTER)*cos(w.steer)-sin(KINGPIN)*sin(w.steer))
	return (lateral*mech+pneumatic+pull)*cos(CASTER)+jack

func sense(dt:float,basis:Basis,wheels:Array[Wheel],speed:float,pressure:float)->void:
	left_nm=kingpin_nm(wheels[0],basis,speed,pressure)
	right_nm=kingpin_nm(wheels[1],basis,speed,pressure)
	raw_nm=left_nm+right_nm
	# Separate rack shock (rumble) from the torque passed to the hands.
	var limited:=clampf(raw_nm,-1480.,1480.)
	road_nm=lerpf(road_nm,limited,1.-exp(-dt*41.))
	impulse_nm=lerpf(impulse_nm,absf(limited-_last),1.-exp(-dt*76.))
	_last=limited
	_rolling=smoothstep(.015,1.6,absf(speed))
	_grounded=clampf((wheels[0].load_n+wheels[1].load_n)/7500.,0.,1.)
	var attenuation:=lerpf(.137,.265,smoothstep(1.,19.,absf(speed)))
	hand_nm=clampf(road_nm*attenuation/RATIO,-13.8,13.8)

func advance(dt:float,angle:float,command:float,limit:float,turn_rate:float,speed:float,authority:float)->float:
	var v:=absf(speed)
	var direct:=mode==DIRECT
	target=command*LOCK if direct else command*limit
	var holding:=absf(command)>.0005
	var fast:=smoothstep(6.,25.,v)
	var steering_cap:=turn_rate if not direct else minf(2.5,turn_rate*LOCK/maxf(limit,.028))
	var lead:=0.
	var damping:=0.
	var dry:=0.
	var road:=hand_nm*RATIO
	if holding:
		# The hands seek a road-wheel angle at a finite rate. Closing a
		# turn is easier than winding on additional steering lock.
		if not _held:servo=angle
		servo=move_toward(servo,target,steering_cap*authority*dt)
		var stiffness:=lerpf(7200.,13200.,fast)
		lead=(servo-angle)*stiffness
		damping=1.86*sqrt(stiffness*INERTIA)
		dry=.18
		return_nm=0.
	else:
		servo=0.
		# Released column. Static contact holds a parked rack. Once rolling,
		# caster and the contact patch assist return, with extra centring
		# from the power unit. Little return when the axle is in the air.
		var support:=_rolling*_grounded
		var centre:=1.-smoothstep(.008,.059,absf(angle))
		return_nm=-angle*lerpf(612.+188.*centre,2340.+2080.*centre,fast)*support
		lead=return_nm
		damping=lerpf(148.,480.,fast)
		dry=lerpf(8.4,.58,support)
		steering_cap=1.84
	_held=holding
	var drive:=clampf(road+lead,-680.,680.)
	# Semi-implicit viscous damper and Coulomb friction. Respect the
	# existing wall stop even while the hand target is still catching up.
	var next:=move_toward(rate+drive*dt/INERTIA,0.,dry*dt/INERTIA)/(1.+dt*damping/INERTIA)
	var cap:=maxf(.2,1.26*steering_cap)
	rate=clampf(next,-cap,cap)
	if authority<1. and (target-angle)*rate>0.:
		rate*=authority
		servo=angle if holding else 0.
	var result:=clampf(angle+rate*dt,-LOCK,LOCK)
	if absf(result)>=LOCK:rate=0.
	if not holding and absf(result)<.0014 and absf(rate)<.013 and absf(road)<1.9:
		rate=0.
		return 0.
	return result

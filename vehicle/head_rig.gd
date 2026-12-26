extends RefCounted
## Cabin-relative eye motion. Driven solely by measured chassis motion
## and steering at the physics clock. Velocities m/s, angles radians.
const EYE:=Vector3(-.443,.788,.321)
const TRAVEL:=Vector3(.042,.036,.051)
const RATE:=Vector3(18.7,23.4,16.9)
const LABEL:=["固定视点","平稳","自然","弯道跟随"]
enum {FIXED, STEADY, NATURAL, BEND}
var offset:=Vector3.ZERO
var rotation:=Vector3.ZERO
var _past:=Vector3.ZERO
var _past_angle:=Vector3.ZERO
var _velocity:=Vector3.ZERO
var _last_eye:=Vector3.ZERO
var _origin:=Vector3.ZERO
var _lever:=EYE
var _seat_up:=Vector3.UP
var _grade:=Vector2.ZERO
var _heave:=.0
var _past_heave:=.0
var _vertical_drift:=.0
var _init_done:=false
var _look:=.0
var _look_rate:=.0

func reset()->void:
	offset=Vector3.ZERO
	rotation=Vector3.ZERO
	_velocity=Vector3.ZERO
	_past=Vector3.ZERO
	_past_angle=Vector3.ZERO
	_init_done=false
	_heave=0.
	_past_heave=0.
	_vertical_drift=0.
	_look=0.
	_look_rate=0.

func advance(dt:float,pose:Transform3D,velocity:Vector3,angular:Vector3,rack:float,base:float,forward_gear:bool)->void:
	if dt<=0.:return
	var b:=pose.basis
	var up:=b.transposed().y
	var pitch:=asin(clampf(-up.z,-1.,1.))
	var roll:=atan2(up.x,maxf(.16,up.y))
	var incline:=Vector2(pitch,roll)
	# Angular velocity at the driver's seat matters on single-wheel
	# impacts as well as at the entry and exit of a pitch manoeuvre.
	var lever:=b*EYE
	var eye_speed:=velocity+angular.cross(lever)
	if not _init_done or _origin.distance_squared_to(pose.origin)>4. or dt>.125:
		reset()
		_grade=incline
		_lever=lever
		_origin=pose.origin
		_seat_up=b.y
		_last_eye=eye_speed
		_init_done=true
	_past=offset
	_past_angle=rotation
	# Separate stabilised heave from the natural seat model. The
	# long filter rejects sustained climb velocity. The short leaky
	# integral cancels rough-road motion without a mid-band seat peak.
	_past_heave=_heave
	# Measure the actual step so support impulses and projection from
	# a contact solver are stabilised on the same tick as the picture.
	var vertical:=.5*(_seat_up+b.y).dot((pose.origin-_origin)+(lever-_lever))/dt
	_origin=pose.origin
	_seat_up=b.y
	_lever=lever
	_vertical_drift=lerpf(_vertical_drift,vertical,1.-exp(-dt*.79))
	var target_heave:=(_vertical_drift-vertical)/10.4
	_heave=clampf(lerpf(_heave,target_heave,1.-exp(-dt*10.4)),-.041,.041)
	var a:=b.transposed()*((eye_speed-_last_eye)/dt)
	_last_eye=eye_speed
	# Exact critically damped step with constant acceleration input.
	# No screen-space shake. Limit both travel and impulse at a landing.
	for i in 3:
		var omega:=RATE[i]
		var decay:=exp(-omega*dt)
		var target:=-clampf(a[i],-68.,68.)/(omega*omega)
		var delta:=offset[i]-target
		var initial:=_velocity[i]+delta*omega
		var next:=target+(delta+initial*dt)*decay
		_velocity[i]=(_velocity[i]-initial*omega*dt)*decay
		offset[i]=clampf(next,-TRAVEL[i],TRAVEL[i])
		if absf(next)>TRAVEL[i] and _velocity[i]*next>0.:_velocity[i]=0.
	# Chassis attitude is separated into sustained bank and short bumps.
	# A held uphill grade must remain visible, even with the stable view.
	_grade=_grade.lerp(incline,1.-exp(-dt*4.45))
	var fast:=incline-_grade
	var local:=b.transposed()*velocity
	var rolling:=-local.z
	var yaw:=angular.dot(b.y)
	var look:=0.
	if forward_gear and rolling>.14 and up.y>.33:
		var preview:=clampf(3.3+.65*rolling,3.5,14.)
		var steering_angle:=atan(.5*preview*tan(rack)/base)
		var velocity_angle:=-atan2(local.x,maxf(1.4,rolling))
		var turning:=lerpf(steering_angle,yaw*.34,smoothstep(2.,12.,rolling)*.68)
		# As sideslip increases, favour the actual direction of travel
		# over a steering wheel that may now be countersteering.
		var slip:=smoothstep(.03,.19,absf(velocity_angle))
		look=lerpf(turning,velocity_angle,slip*.84)
		look=clampf(look,-.248,.248)*smoothstep(.14,1.12,rolling)
	var error:=_look-look
	var k:=_look_rate+error*12.6
	var lag:=exp(-12.6*dt)
	_look=look+(error+dt*k)*lag
	_look_rate=(_look_rate-dt*k*12.6)*lag
	rotation=Vector3(
		clampf(-.62*fast.x-.048*_grade.x+offset.z*.72,-.079,.079),
		_look,
		clampf(-.70*fast.y-.20*_grade.y-offset.x*.89,-.122,.122))

func eye(mode:int,fraction:float)->Vector3:
	if mode==FIXED:return Vector3.ZERO
	var v:=_past.lerp(offset,clampf(fraction,0.,1.))
	if mode==STEADY:
		return Vector3(v.x*.58,lerpf(_past_heave,_heave,clampf(fraction,0.,1.)),v.z*.51)
	return v

func angles(mode:int,fraction:float,manual_yaw:float)->Vector3:
	if mode==FIXED:return Vector3.ZERO
	var a:=_past_angle.lerp(rotation,clampf(fraction,0.,1.))
	if mode==STEADY:return Vector3(a.x*1.16,0.,a.z*1.22)
	a.y*=.43 if mode==NATURAL else 1.
	a.y*=1.-smoothstep(.03,.32,absf(manual_yaw))
	return a


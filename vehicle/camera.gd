extends Camera3D
const Truck = preload("res://physics/truck.gd")
const Driver = preload("res://vehicle/driver.gd")
const Sight=preload("res://vehicle/sight.gd")
const HeadRig=preload("res://vehicle/head_rig.gd")
const SPOT:=4
const VIEWS := ["跟车", "驾驶位", "引擎盖", "轮边", "探路相机"]
var motion:=HeadRig.new()
var view_mode:=HeadRig.NATURAL
var cabin_fov:=68.
var guide:=Sight.new()
var previous:=0
var clean:=false
var aimed:=false
var _swivel:=.0
var reversing:=false
var car: Truck
var driver: Driver
var mode := 0
var distance := 6.68
var orbit := 0.0
var tilt := 0.0
var _return := 0.0
var _heading := 0.0
var _pitch := 0.0
var _roll := 0.0
var _anchor := Vector3.ZERO
var _snap := true
var _shorten := 0.0
var _spotter := 0.0
var _lens:=PhysicsShapeQueryParameters3D.new()
const LENS_RADIUS:=.153

func _ready() -> void:
	add_child(guide)
	near = 0.045
	far = 2600
	var guard:=SphereShape3D.new()
	guard.radius=LENS_RADIUS
	_lens.shape=guard
	_lens.collision_mask=1
	set_cull_mask_value(6,false)
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	current = true

func reset() -> void:
	_snap = true
	orbit = 0.0
	tilt = 0.0
	_return = 0.0
	_shorten = 0.0

func switch(spot:bool)->void:
	if spot:
		if mode==SPOT:mode=previous
		else:
			previous=mode
			mode=SPOT
	else:
		mode=(mode+1)%VIEWS.size()
		previous=0
	reset()

func drag(delta: Vector2) -> void:
	orbit = wrapf(orbit-delta.x*.005,-PI,PI)
	tilt = clampf(tilt-delta.y*.004,-.79,.42)
	_return = 2.6

func _clear(aspect:Vector3)->float:
	# A sphere centred at the eye conservatively includes the corners
	# of the near plane even at a 32:9 viewport and maximum chase FOV.
	_lens.transform=Transform3D(Basis.IDENTITY,_anchor)
	_lens.motion=aspect
	var limits:=get_world_3d().direct_space_state.cast_motion(_lens)
	if limits.size()<2 or limits[0]>=1.:return 1.
	return maxf(.0,limits[0]-.033/maxf(.001,aspect.length()))

func _follow(direction:Vector3,length_m:float,dt:float)->Vector3:
	var intended:=direction*length_m
	var cut:=length_m*(1.-_clear(intended))
	_shorten=maxf(cut,move_toward(_shorten,0.,dt*4.8))
	var free:=maxf(0.,length_m-_shorten)
	var reach:=direction*free
	# At close quarters, slide upwards before reaching the tailgate.
	# Probe again on the raised path in case of an eave or overhang.
	var lift:=1.-smoothstep(1.15,4.47,free)
	if lift>.00001:
		reach.y+=lift*(2.53+maxf(0.,-reach.y))
		reach*=_clear(reach)
	return _anchor+reach

func _process(dt: float) -> void:
	if car == null:
		return
	var pose := car.global_transform if _snap else car.view_pose()
	var right := driver.stick(JOY_AXIS_RIGHT_X)
	var up := driver.stick(JOY_AXIS_RIGHT_Y)
	if car.drive.manual.enabled and driver.profile.uses_lever():
		up=0.
		if driver.lever()>.05:right=0.
	if right or up:
		drag(Vector2(right,up)*dt*485.0)
	_return -= dt
	if _return <= 0 and not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		orbit = lerp_angle(orbit,0,1.0-exp(-dt*4.0))
		tilt *= exp(-dt*4.0)
	var back := Input.is_physical_key_pressed(KEY_B) or (driver.button(JOY_BUTTON_RIGHT_SHOULDER) and not driver.button(JOY_BUTTON_LEFT_SHOULDER))
	var gaze := PI if back else orbit
	# Keep the gloves and sleeves in view without placing the eye inside
	# the helmet. Looking back uses the normal exterior camera.
	set_cull_mask_value(7,mode!=1 or back)
	var k := 1.0 if _snap else 1.0-exp(-dt*7.6)
	_heading = lerp_angle(_heading,atan2(pose.basis.z.x,pose.basis.z.z),k)
	var pitch := asin(clampf(-pose.basis.z.y,-1,1))
	_pitch = lerpf(_pitch,clampf(pitch,-.69,.69),k*.85 if not _snap else 1.0)
	_roll = lerpf(_roll,clampf(pose.basis.x.y,-.45,.45),k)
	# Raise the sight line in low range to expose the approach to a step.
	# Ease out as speed builds. Manual orbit and the other views stay available.
	var raised := 1.-smoothstep(3.,11.,absf(car.speed)) if car.drive.mode==2 or driver.crawl else 0.
	_spotter=lerpf(_spotter,raised,1. if _snap else 1.-exp(-dt*2.9))
	var centre := pose.origin+Vector3.UP*.69
	_anchor = _anchor.lerp(centre,1.0 if _snap else 1.0-exp(-dt*23.0))
	_anchor.x = centre.x
	_anchor.z = centre.z
	guide.hide()
	aimed=mode==SPOT and not back
	if aimed:
		reversing=car.drive.gear<0
		var offset:=Vector3(0.,.824,2.692) if reversing else Vector3(0.,.321,-2.397)
		# Follow a tight turn far enough to keep the inner tyre visible.
		# A rear-facing image has the opposite apparent direction.
		var follow:=car.rack*(-.71 if reversing else 1.21)*(1.-smoothstep(3.,7.,absf(car.speed)))
		_swivel=lerpf(_swivel,follow,1. if _snap else 1.-exp(-dt*8.))
		var yaw:=(PI if reversing else 0.)+clampf(orbit+_swivel,-1.29,1.29)
		var pitch_cam:=(-.479 if reversing else -.367)+clampf(tilt,-.45,.36)
		fov=78.
		global_transform=Transform3D(pose.basis*Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,pitch_cam),pose*offset)
		if not clean:guide.trace(pose,car,reversing,driver.target_speed(car.drive.mode==Truck.Drive.LOW))
	elif mode == 0 or back:
		var view := Basis(Vector3.UP,_heading+gaze)
		var rise := .152+minf(.11,absf(car.speed)*.008)+_spotter*.219 - _pitch*.77*cos(gaze) - tilt
		rise=clampf(rise,-.43,1.28)
		var direction := view.z*cos(rise) + Vector3.UP*sin(rise)
		var length_m := distance+minf(0.67,absf(car.speed)*.034)
		var eye:=_follow(direction,length_m,dt)
		var aim := _anchor + Vector3.UP*.05 - view.z*(1.45+.57*_spotter)
		look_at_from_position(eye,aim,Vector3.UP)
		rotate_object_local(Vector3.BACK,_roll*.105)
		fov = 54.0+minf(7.0,absf(car.speed)*.315)
	else:
		var offset:=HeadRig.EYE
		var angle:=-.178
		var rotation_cue:=Vector3.ZERO
		var displacement:=Vector3.ZERO
		fov=cabin_fov
		if mode==1:
			var f:=1. if _snap else Engine.get_physics_interpolation_fraction()
			displacement=motion.eye(view_mode,f)
			rotation_cue=motion.angles(view_mode,f,orbit)
		if mode == 2:
			offset = Vector3(0,.727,-.932)
			angle = -.14
			fov = 61.0
		elif mode == 3:
			offset = Vector3(-1.291,.284,1.086)
			angle = -.253
			fov = 66.0
		var eyes:=pose.basis*Basis(Vector3.UP,clampf(gaze+rotation_cue.y,-1.65,1.65))
		eyes*=Basis(Vector3.RIGHT,angle+tilt+rotation_cue.x)*Basis(Vector3.BACK,rotation_cue.z)
		global_transform=Transform3D(eyes,pose*(offset+displacement))
	_snap = false

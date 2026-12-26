extends RefCounted
## Motion capture at every chassis tick. Unlike the CSV sampler this retains
## actual world-space contact patches and angular phases, including during ABS.
## Only the most recent 30 seconds exist, in RAM. No keys or input events.
const Truck=preload("res://physics/truck.gd")
const Sable=preload("res://vehicle/sable.gd")
const Log=preload("res://vehicle/recorder.gd")
const RATE:=120
const PER_SAMPLE:=int(RATE/Log.RATE)
# Preserve the start of the oldest four-tick window until the next
# chart row is committed, including the three ticks before the cursor.
const CAPACITY:=RATE*30+PER_SAMPLE-1
enum { X,Y,Z,QX,QY,QZ,QW,SPEED,DIAL,RACK,BRAKE,HAND,GEAR,MODE,RPM,
	LIGHTS,BEAM,MUD,WIPER,WINCH,TX,TY,TZ,PULL,LENGTH,FRONT,REAR,WET,PEDAL,
	LEFT_GRIP,RIGHT_GRIP,LEFT_RELEASE,RIGHT_RELEASE,HEAD_X,HEAD_Y,HEAD_Z,EYE_X,EYE_Y,EYE_Z,GAZE_X,GAZE_Y,GAZE_Z,
	REGION,BODY_N,AXLE_N,CONTACT_X,CONTACT_Y,CONTACT_Z,WORK_J,CONTACT_W,ON_GROUND,WHEELS }
enum { TRAVEL,STEER,ANGLE,LOAD,SLIP,NX,NY,NZ,CX,CY,CZ,SQUASH,SINK,SPIN,SURFACE,
	FLOOR_SQUASH,FX,FY,FZ,PX,PY,PZ,SIDE_SQUASH,SX,SY,SZ,AX,AY,AZ,
	TEMP,FILM,POWER,GRIP,SURFACE_TEMP,INNER_TEMP,LINER_TEMP,HOT_KPA,SLIDING,FLEX,STRIDE }
var count:=0
var offset:=0
var _head:=0
var _frames:Array[PackedFloat32Array]=[]

func _init()->void:
	_frames.resize(CAPACITY)

func clear()->void:
	count=0
	offset=0
	_head=0

func record(c:Truck,model:Sable,phase:float)->void:
	var p:=c.global_position
	var q:=c.global_basis.get_rotation_quaternion()
	var d:=c.drive
	var line:=c.winch
	var g:=model.pilot.grips
	var lean:=model.pilot.lean
	var eye:=model.pilot.motion.offset
	var gaze:=model.pilot.motion.rotation
	var u:=c.underbody
	var f:=PackedFloat32Array([
		p.x,p.y,p.z,q.x,q.y,q.z,q.w,c.speed,c.indicated_speed,c.rack,c.braking,int(c.handbrake),
		d.gear,d.mode,d.rpm,int(model.lights),int(model.high_beam),model.mud,phase,
		int(line.attached),line.target.x,line.target.y,line.target.z,line.pull,line.length_m,
		int(d.front_locked),int(d.rear_locked),c.wetness,d.pedal,
		g.x,g.y,g.z,g.w,lean.x,lean.y,lean.z,eye.x,eye.y,eye.z,gaze.x,gaze.y,gaze.z,
		u.region,c.chassis.load_n,c.axle.load_n,u.point.x,u.point.y,u.point.z,
		u.work_j,c.chassis.scrape_power+c.axle.scrape_power,c.grounded
	])
	f.resize(WHEELS+STRIDE*4)
	for i in 4:
		var w:=c.wheels[i]
		var j:=WHEELS+STRIDE*i
		f[j+TRAVEL]=w.travel
		f[j+STEER]=w.steer
		f[j+ANGLE]=w.angle
		f[j+LOAD]=w.load_n
		f[j+SLIP]=w.slip
		f[j+NX]=w.normal.x
		f[j+NY]=w.normal.y
		f[j+NZ]=w.normal.z
		f[j+CX]=w.contact.x
		f[j+CY]=w.contact.y
		f[j+CZ]=w.contact.z
		f[j+SQUASH]=w.tyre_squash
		f[j+SINK]=w.sink
		f[j+SPIN]=w.spin
		f[j+SURFACE]=w.surface
		f[j+TEMP]=w.disc.surface
		f[j+FILM]=w.disc.film
		f[j+POWER]=w.disc.power_kw
		f[j+GRIP]=w.disc.capacity
		f[j+SURFACE_TEMP]=w.rubber.tread
		f[j+INNER_TEMP]=w.rubber.body
		f[j+LINER_TEMP]=w.rubber.liner
		f[j+HOT_KPA]=w.rubber.kpa
		f[j+SLIDING]=w.rubber.sliding_kw
		f[j+FLEX]=w.rubber.rolling_kw
		f[j+FLOOR_SQUASH]=w.floor_squash
		if w.floor_squash>.0:
			f[j+FX]=w.tread.floor_normal.x
			f[j+FY]=w.tread.floor_normal.y
			f[j+FZ]=w.tread.floor_normal.z
			f[j+PX]=w.tread.floor_point.x
			f[j+PY]=w.tread.floor_point.y
			f[j+PZ]=w.tread.floor_point.z
		f[j+SIDE_SQUASH]=w.wall.squash
		if w.wall.squash>0.:
			f[j+SX]=w.wall.normal.x
			f[j+SY]=w.wall.normal.y
			f[j+SZ]=w.wall.normal.z
			f[j+AX]=w.wall.point.x
			f[j+AY]=w.wall.point.y
			f[j+AZ]=w.wall.point.z
	_frames[_head]=f
	_head=(_head+1)%CAPACITY
	count=mini(count+1,CAPACITY)
	# Number of physics ticks elapsed since the last 30 Hz plot sample.
	offset=(offset+1)%PER_SAMPLE

func frame(ago:int)->PackedFloat32Array:
	if count==0: return PackedFloat32Array()
	return _frames[posmod(_head-1-clampi(ago,0,count-1),CAPACITY)]

func chart_tick(cursor:int)->int:
	return clampi(cursor*PER_SAMPLE+offset,0,maxi(0,count-1))

func chart_index(ago:float)->int:
	return maxi(0,roundi((ago-offset)/PER_SAMPLE))

func _vec(f:PackedFloat32Array,i:int)->Vector3:
	return Vector3(f[i],f[i+1],f[i+2])

func _quat(f:PackedFloat32Array)->Quaternion:
	return Quaternion(f[QX],f[QY],f[QZ],f[QW]).normalized()

## Populate the disconnected display model. No rigid body in the running
## physics world is moved, thawed or created by replay playback.
func apply(ago:float,model:Sable)->float:
	if count==0: return 0.
	var index:=clampf(ago,0.,count-1.)
	var a:=frame(floori(index))
	var b:=frame(ceili(index))
	var k:=index-floorf(index)
	var flags:=a if k<.5 else b
	var c:=model.car
	var d:=c.drive
	model.global_transform=Transform3D(Basis(_quat(a).slerp(_quat(b),k)),_vec(a,X).lerp(_vec(b,X),k))
	# Never interpolate between two unrelated points on the vehicle.
	c.underbody.region=int(flags[REGION])
	c.underbody.point=_vec(flags,CONTACT_X)
	c.underbody.work_j=flags[WORK_J]
	c.chassis.load_n=flags[BODY_N]
	c.axle.load_n=flags[AXLE_N]
	c.underbody.load_n=flags[BODY_N]+flags[AXLE_N]
	c.grounded=int(flags[ON_GROUND])
	c.speed=lerpf(a[SPEED],b[SPEED],k)
	c.indicated_speed=lerpf(a[DIAL],b[DIAL],k)
	c.rack=lerpf(a[RACK],b[RACK],k)
	for i in 4:
		model.pilot.grips[i]=lerpf(a[LEFT_GRIP+i],b[LEFT_GRIP+i],k)
	model.pilot.lean=_vec(a,HEAD_X).lerp(_vec(b,HEAD_X),k)
	model.pilot.motion.offset=_vec(a,EYE_X).lerp(_vec(b,EYE_X),k)
	model.pilot.motion.rotation=_vec(a,GAZE_X).lerp(_vec(b,GAZE_X),k)
	c.braking=lerpf(a[BRAKE],b[BRAKE],k)
	c.wetness=flags[WET]
	c.handbrake=bool(flags[HAND])
	d.mode=int(flags[MODE])
	d.gear=int(flags[GEAR])
	d.rpm=lerpf(a[RPM],b[RPM],k)
	d.pedal=lerpf(a[PEDAL],b[PEDAL],k)
	d.front_locked=bool(flags[FRONT])
	d.rear_locked=bool(flags[REAR])
	model.lights=bool(flags[LIGHTS])
	model.high_beam=bool(flags[BEAM])
	model.mud=lerpf(a[MUD],b[MUD],k)
	var line:=c.winch
	line.attached=bool(flags[WINCH])
	line.target=_vec(flags,TX)
	line.pull=lerpf(a[PULL],b[PULL],k)
	line.length_m=flags[LENGTH]
	for i in 4:
		var w:=c.wheels[i]
		var j:=WHEELS+i*STRIDE
		w.travel=lerpf(a[j+TRAVEL],b[j+TRAVEL],k)
		w.steer=lerpf(a[j+STEER],b[j+STEER],k)
		w.angle=lerp_angle(a[j+ANGLE],b[j+ANGLE],k)
		w.load_n=lerpf(a[j+LOAD],b[j+LOAD],k)
		w.slip=lerpf(a[j+SLIP],b[j+SLIP],k)
		w.normal=_vec(a,j+NX).lerp(_vec(b,j+NX),k).normalized()
		w.contact=_vec(a,j+CX).lerp(_vec(b,j+CX),k)
		w.tyre_squash=lerpf(a[j+SQUASH],b[j+SQUASH],k)
		w.sink=lerpf(a[j+SINK],b[j+SINK],k)
		w.spin=lerpf(a[j+SPIN],b[j+SPIN],k)
		w.surface=int(flags[j+SURFACE])
		w.disc.surface=lerpf(a[j+TEMP],b[j+TEMP],k)
		w.disc.film=lerpf(a[j+FILM],b[j+FILM],k)
		w.disc.power_kw=lerpf(a[j+POWER],b[j+POWER],k)
		w.disc.capacity=lerpf(a[j+GRIP],b[j+GRIP],k)
		w.rubber.tread=lerpf(a[j+SURFACE_TEMP],b[j+SURFACE_TEMP],k)
		w.rubber.body=lerpf(a[j+INNER_TEMP],b[j+INNER_TEMP],k)
		w.rubber.liner=lerpf(a[j+LINER_TEMP],b[j+LINER_TEMP],k)
		w.rubber.kpa=lerpf(a[j+HOT_KPA],b[j+HOT_KPA],k)
		w.rubber.sliding_kw=lerpf(a[j+SLIDING],b[j+SLIDING],k)
		w.rubber.rolling_kw=lerpf(a[j+FLEX],b[j+FLEX],k)
		w.rubber.power_kw=w.rubber.sliding_kw+w.rubber.rolling_kw
		w.floor_squash=lerpf(a[j+FLOOR_SQUASH],b[j+FLOOR_SQUASH],k)
		if w.floor_squash>.0:
			var linked:=a if a[j+FLOOR_SQUASH]>0. else b
			if a[j+FLOOR_SQUASH]>0. and b[j+FLOOR_SQUASH]>0.:
				w.tread.floor_normal=_vec(a,j+FX).lerp(_vec(b,j+FX),k).normalized()
				w.tread.floor_point=_vec(a,j+PX).lerp(_vec(b,j+PX),k)
			else:
				w.tread.floor_normal=_vec(linked,j+FX)
				w.tread.floor_point=_vec(linked,j+PX)
		w.wall.squash=lerpf(a[j+SIDE_SQUASH],b[j+SIDE_SQUASH],k)
		if w.wall.squash>.0:
			if a[j+SIDE_SQUASH]>.0 and b[j+SIDE_SQUASH]>.0:
				w.wall.normal=_vec(a,j+SX).lerp(_vec(b,j+SX),k).normalized()
				w.wall.point=_vec(a,j+AX).lerp(_vec(b,j+AX),k)
			else:
				var touching:=a if a[j+SIDE_SQUASH]>.0 else b
				w.wall.normal=_vec(touching,j+SX)
				w.wall.point=_vec(touching,j+AX)
	c.alignment()
	model.sync_pose()
	model.sync_skin()
	return lerp_angle(a[WIPER]*TAU,b[WIPER]*TAU,k)/TAU

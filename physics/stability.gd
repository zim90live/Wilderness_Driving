extends RefCounted
## Stability and split-adhesion braking. The only actuators are pressure at
## individual brake calipers and an engine demand limit. No lateral forces
## or rotations are injected into the body. Slip and yaw use right-positive.
const Wheel=preload("res://physics/wheel.gd")
const Ground=preload("res://physics/ground.gd")
const LIMIT:=[3300.,3300.,1780.,1780.]
var torque:=PackedFloat32Array([0.,0.,0.,0.])
var _bias:=PackedFloat32Array([0.,0.,0.,0.])
var _pressure:=PackedFloat32Array([0.,0.,0.,0.])
var _split:=PackedFloat32Array([0.,0.])
var yaw_ref:=0.
var yaw_rate:=0.
var sideslip:=0.
var engine_limit:=1.
var active:=false
var _hold:=0.

func reset()->void:
	torque.fill(0.)
	_bias.fill(0.)
	_pressure.fill(0.)
	_split.fill(0.)
	yaw_ref=0.
	yaw_rate=0.
	sideslip=0.
	engine_limit=1.
	active=false
	_hold=0.

func update(dt:float,wheels:Array[Wheel],speed:float,side:float,yaw:float,rack:float,base:float,brake:float,enabled:bool)->void:
	for i in 4: torque[i]=brake*LIMIT[i]
	yaw_rate=yaw
	sideslip=atan2(side,maxf(1.,absf(speed)))
	if not enabled or speed<.38:
		_bias.fill(0.)
		_split.fill(0.)
		active=false
		_hold=0.
		engine_limit=1.
		yaw_ref=yaw
		return
	var adhesion:=0.
	var normal:=0.
	for w in wheels:
		normal+=w.load_n
		adhesion+=w.load_n*w.friction()*float(Ground.LATERAL[w.surface])
	var fraction:=smoothstep(2.4,7.,speed)*smoothstep(4500.,13600.,normal)
	# Bicycle-model yaw request with an understeer gradient. Filter it on
	# the build-up time of the chassis and bound it by the loaded tyres.
	var cap:=.94*9.81*adhesion/maxf(1.,normal*speed)
	var request:=-speed*tan(rack)/(base+.0025*speed*speed)
	yaw_ref=lerpf(yaw_ref,clampf(request,-cap,cap),1.-exp(-dt*6.9))
	var error:=maxf(0.,absf(yaw)-maxf(0.,yaw_ref*signf(yaw))-.047)
	var beta_limit:=lerpf(.065,.045,smoothstep(11.,23.,speed))
	var beta_error:=maxf(0.,absf(sideslip)-beta_limit)
	var command:=-signf(yaw)*error*6950.+signf(sideslip)*beta_error*14900.
	command=clampf(command,-2260.,2260.)*fraction
	engine_limit=move_toward(engine_limit,1.-.94*smoothstep(230.,1530.,absf(command)),dt*4.8)
	_pressure.fill(0.)
	if absf(command)>1.:
		# Slowing the outside front counters a developing spin. Under heavy
		# braking, restore rear cornering force by relieving the inside rear.
		var outside:=1 if command>0. else 0
		_pressure[outside]=absf(command)
		_pressure[3-outside]=-absf(command)*1.29
		_pressure[1-outside]=-absf(command)*.87
	# Split-mu braking. Ramp the two sides toward a common *road force*,
	# accounting for rolling drag. This intentionally trades stopping
	# distance for directional stability. ABS remains independent per wheel.
	for axle in 2:
		var l:=wheels[axle*2]
		var r:=wheels[axle*2+1]
		var difference:=absf(l.friction()-r.friction())
		var blend:=smoothstep(.10,.24,difference)*smoothstep(.075,.24,brake)
		if l.surface==r.surface or minf(l.load_n,r.load_n)<500.:blend=0.
		_split[axle]=move_toward(_split[axle],blend,dt*(20. if blend>0. else 5.))
		if _split[axle]<=0.:continue
		var avail:=minf(l.friction()*l.load_n,r.friction()*r.load_n)*1.008
		var correct:=clampf((yaw-yaw_ref)*23200.,-avail*.68,avail*.68)
		for j in 2:
			var i:=axle*2+j
			var w:=wheels[i]
			var force:=avail+correct*(1. if j==0 else -1.)
			var bound:=maxf(0.,(force-w.rolling_drag())*.414)
			torque[i]=lerpf(torque[i],minf(torque[i],bound),smoothstep(.38,1.48,speed)*_split[axle])
	for i in 4:
		_bias[i]=move_toward(_bias[i],_pressure[i],dt*12300.)
		torque[i]=clampf(torque[i]+_bias[i],0.,LIMIT[i])
		if absf(torque[i]-brake*LIMIT[i])>36.:_hold=.18
	_hold=maxf(0.,_hold-dt)
	active=_hold>0.

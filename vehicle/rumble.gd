extends RefCounted
## Standard dual-motor gamepad. Accumulate every physics tick so that a
## single impact between vibration packets survives until the next send.
const Truck=preload("res://physics/truck.gd")
var level:=Vector2.ZERO # x angular slip/ABS, y suspension and driveline
var packet:=Vector2.ZERO
var remaining:=0.
var clock:=0.
var ready:=false
var _running:=true
var _settle:=.5

func reset()->void:
	level=Vector2.ZERO
	packet=Vector2.ZERO
	remaining=0.
	clock=0.
	ready=false
	_running=true
	_settle=.5

func sample(car:Truck,dt:float,intensity:float)->Vector2:
	clock+=dt
	remaining-=dt
	_settle=maxf(0.,_settle-dt)
	var m:=car.drive.manual
	var stopped:=car.drive.flooded or (m.enabled and m.stalled)
	var skid:=0.
	var bump:=0.
	for w in car.wheels:
		if w.load_n<135.:continue
		var motion:=maxf(absf(car.speed),absf(w.spin)*w.RADIUS)
		skid=maxf(skid,w.slide*smoothstep(.41,3.8,motion))
		var travel:=smoothstep(.23,2.6,absf(w.travel_speed))
		var impact:=smoothstep(9200.,24500.,w.load_n)
		bump=maxf(bump,travel*.67+impact*.36)
	var buzz:=skid*.29
	if car.abs_active:buzz=maxf(buzz,.27+.15*cos(clock*TAU*9.))
	if car.drive.tc:buzz=maxf(buzz,.145)
	var thump:=maxf(bump,car.underbody.knock*.94)
	buzz=maxf(buzz,car.underbody.noise*.44)
	thump=maxf(thump,car.underbody.noise*.18)
	var shaft:=car.drive.shaft
	var take_up:=maxf(shaft.front.kick,shaft.rear.kick)
	thump=maxf(thump,.028*smoothstep(.47,.85,take_up)+.20*smoothstep(.875,1.40,take_up))
	if car.column.mode!=Truck.Rack.ASSISTED:
		var kick:=smoothstep(27.,224.,car.column.impulse_nm)
		var pull:=smoothstep(2.,10.,absf(car.column.hand_nm))
		thump=maxf(thump,kick*.52+pull*.091)
	if m.enabled and m.starter>0.:thump=maxf(thump,.12+.054*sin(clock*TAU*7.))
	if car.winch.attached:
		buzz=maxf(buzz,.048+car.winch.pull/car.winch.RATED*.12)
	if _running and stopped:thump=maxf(thump,.37)
	_running=not stopped
	if _settle>0.:thump=0.;buzz=0.
	level.x=maxf(level.x*exp(-dt*18.),minf(1.,intensity*buzz))
	level.y=maxf(level.y*exp(-dt*13.),minf(1.,intensity*thump))
	packet=packet.max(level)
	ready=remaining<=0.
	if not ready:return Vector2.ZERO
	remaining+=.04
	var result:=packet
	packet=Vector2.ZERO
	return result

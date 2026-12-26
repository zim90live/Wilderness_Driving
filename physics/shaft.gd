extends RefCounted
## Transfer output inertia and compliant axle branches. Every velocity,
## inertia, clearance and torque on the downstream side is referred to
## road-wheel speed. No extra forces are injected into the chassis.
const Wheel=preload("res://physics/wheel.gd")
const AXLE_J:=2.*Wheel.INERTIA
const HUB_J:=1.55
const RATE:=49500.
const LOSS:=370.
const GAP:=.0048

class Branch:
	var displacement:=0.
	var rate:=.0
	var torque:=0.
	var twist:=0.
	var heat:=0.
	var face:=0
	var min_rate:=0.
	var max_rate:=0.
	var start_rate:=0.
	var kick:=0.
	var hit_count:=0
	var q:=0.
	var h:=0.
	func reset()->void:
		displacement=0.
		rate=.0
		torque=0.
		twist=0.
		face=0
		heat=0.
		kick=0.
		hit_count=0

	func prepare(dt:float,velocity:float)->void:
		start_rate=velocity
		# T = K*x_new + D*(x_new-x_old)/dt. A flank can push but
		# cannot pull. Eliminate the wheel speed after the same impulse:
		# lambda = q * (u - clamp(u,min_rate,max_rate)).
		h=dt
		var b:=LOSS+RATE*dt
		q=dt*b/(1.+dt*b/AXLE_J)
		min_rate=velocity+(-GAP-displacement+minf(twist,0.)*LOSS/b)/dt
		max_rate=velocity+(GAP-displacement+maxf(twist,0.)*LOSS/b)/dt

	func state(speed:float)->int:
		return 1 if speed>max_rate else (-1 if speed<min_rate else 0)

	func origin(flank:int)->float:
		return min_rate if flank<0 else max_rate

	func advance(speed:float)->float:
		var side:=state(speed)
		var impulse:=q*(speed-clampf(speed,min_rate,max_rate))
		var dw:=impulse/AXLE_J
		var rel:=speed-start_rate-dw
		rate=rel
		var prev:=twist
		displacement+=h*rel
		twist=displacement-clampf(displacement,-GAP,GAP)
		# External loss is the work done minus the stored energy change.
		heat+=maxf(0.,impulse*rel-.5*RATE*(twist*twist-prev*prev))
		torque=impulse/h
		kick*=exp(-h*24.)
		if side!=0:
			if face!=side:
				hit_count+=1
				kick=maxf(kick,absf(rel))
			face=side
		return dw

var front:=Branch.new()
var rear:=Branch.new()
var speed:=0.
var input_impulse:=0.
var shaft_nm:=0.
var clutch_inv:=0.
var slip:=0.
var front_dw:=0.
var rear_dw:=0.
var _live:=false
var _engaged:=false
var iterations:=0
var residual:=0.
var discarded_j:=0.
var released_count:=0

func elastic_j()->float:
	return .5*RATE*(front.twist*front.twist+rear.twist*rear.twist)

func work_j()->float:
	return discarded_j+front.heat+rear.heat

func contacts()->int:
	return released_count+front.hit_count+rear.hit_count

func clear()->void:
	front.reset()
	rear.reset()
	speed=0.
	input_impulse=0.
	shaft_nm=0.
	front_dw=0.
	rear_dw=0.
	clutch_inv=0.
	slip=0.
	_live=false
	_engaged=false
	iterations=0
	residual=0.
	discarded_j=0.
	released_count=0

func sync(wf:float,wr:float,four:bool)->void:
	if not _live:
		speed=(wf+wr)*.5 if four else wr
		_live=true
	if four!=_engaged:
		# On unloading a branch, include its stored energy in the release.
		# A subsequent selection must never start with the old shaft wound up.
		discarded_j+=front.heat+.5*RATE*front.twist*front.twist
		released_count+=front.hit_count
		front.reset()
		_engaged=four

func step(dt:float,wf:float,wr:float,four:bool,free:float,engine_j:float,g:float,capacity:float,loss:=.9)->void:
	sync(wf,wr,four)
	var previous:=speed
	rear.prepare(dt,wr)
	if four:front.prepare(dt,wf)
	# Scalar active set. Each side has two compressive flanks and a
	# no-load interval. The monotone load line includes the clutch
	# capacity, so flywheel lock-up and a flank change can coincide.
	var r:=rear.state(speed)
	var f:=front.state(speed) if four else 0
	var eff:=1.
	iterations=0
	for it in 7:
		var a:=HUB_J
		var b:=HUB_J*previous
		if r:
			a+=rear.q
			b+=rear.q*rear.origin(r)
		if f:
			a+=front.q
			b+=front.q*front.origin(f)
		var open:=b/a
		slip=free-open*g
		eff=loss if slip>=0. else 1./loss
		clutch_inv=1./engine_j+g*g*eff/a
		input_impulse=clampf(slip/clutch_inv,-capacity,capacity) if g!=0. else 0.
		speed=open+input_impulse*g*eff/a
		var nr:=rear.state(speed)
		var nf:=front.state(speed) if four else 0
		iterations=it+1
		if nr==r and nf==f:break
		r=nr
		f=nf
	shaft_nm=input_impulse*g*eff/dt
	front_dw=front.advance(speed) if four else 0.
	rear_dw=rear.advance(speed)
	residual=HUB_J*(speed-previous)+(front_dw+rear_dw)*AXLE_J-shaft_nm*dt


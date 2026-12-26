extends SceneTree
## A prescribed wheel-speed rig can load a locked clutch with no slip.
## The dry friction impulse solves at 720 Hz, plate cooling at 120 Hz.
const Drive=preload("res://physics/powertrain.gd")
const Wheel=preload("res://physics/wheel.gd")
const Pedal=preload("res://physics/clutch.gd")
const H:=1./720.
var checks:=0
var failed:=0
var wheels:Array[Wheel]=[]

func check(ok:bool,what:String)->void:
	checks+=1
	if not ok:
		failed+=1
		printerr("FAIL ",what)

func _initialize()->void:
	for i in 4:
		wheels.append(Wheel.new(.84 if i%2 else -.84,-1.37 if i<2 else 1.45,5200.,.77))
	for speed in [-180.,-32.,24.,220.]:
		# Two free masses, no external torque. Check the analytical
		# energy drop of a completely inelastic clutch engagement.
		var m:=Pedal.new()
		var inertia_a:=.29
		var inertia_b:=.73
		var j:float=speed/(1./inertia_a+1./inertia_b)
		var expected:float=.5*inertia_a*speed*speed-.5*(inertia_a+inertia_b)*pow(j/inertia_b,2.)
		m.heat(speed,0.,j)
		check(absf(m.energy_j-expected)<1.e-7,"inelastic loss at %.0f rad/s"%speed)
		m.heat(speed,speed,0.)
		check(absf(m.energy_j-expected)<1.e-7,"no loss with free plates")
	for mode in 3:
		for gear in [-1,1,3]:steady(mode,gear)
	print("plate_work %d cases, %d failed"%[checks,failed])
	quit(1 if failed else 0)

func steady(mode:int,gear:int)->void:
	var d:=Drive.new()
	var m:=d.manual
	d.mode=mode
	d.gear=gear
	m.enabled=true
	d.clutch=1.
	d.rpm=2300.
	d.auto_shift=false
	d._protect=true
	var target:=d.rpm/(d.RPM*d.ratio())
	var ref:=0.
	var peak:=.0
	var force:=0.
	var rpm_diff:=0.
	for tick in 7200:
		if tick==720:ref=m.energy_j
		d.engine_load=.30+.16*sin(tick*H*1.4)
		if tick%6==0:m.thermal(6.*H,false,d.rpm,target*.414)
		for w in wheels:w.spin=target
		d.integrate(H,wheels)
		if tick>=720:
			peak=maxf(peak,m.slip_kw)
			force=maxf(force,absf(d.shaft.input_impulse/H))
			rpm_diff=maxf(rpm_diff,absf(d.rpm-m.shaft_rpm))
	var work:=m.energy_j-ref
	print("%s %d, peak %.1f Nm, ∆rpm %.7f, energy %.8f J, peak %.7f kW"%[Drive.MODES[mode],gear,force,rpm_diff,work,peak])
	check(force>50. and force<540.,"transmit without overload")
	check(rpm_diff<.0001,"lock under varying load")
	check(work<.001 and peak<.0001,"zero locked plate heat")


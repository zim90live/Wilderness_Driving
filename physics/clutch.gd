extends RefCounted
## Optional manual clutch pedal and starter. Pedal position is 1 when
## fully depressed. Clamp is the fraction of available plate torque.
## Thermal state is a single effective mass, only for this game's tuning.
const AMBIENT:=24.
const HEAT_CAPACITY:=5100.0 # J/K
const CRANK_DURATION:=.67
const STALL_SPEED:=410.
var enabled:=false
var pedal:=0.
var request:=0.
var careful:=false
var stalled:=false
var starter:=0.
var temperature:=AMBIENT
var slip_rpm:=0.
var shaft_rpm:=0.
var slip_kw:=0.
var energy_j:=0.
var fade:=1.
var _stall_time:=0.
var _rolling_start:=0.
var _substep_heat:=0.

func reset(cold:=true)->void:
	pedal=0.
	request=0.
	careful=false
	stalled=false
	starter=0.
	if cold:
		temperature=AMBIENT
		energy_j=0.
		fade=1.
		_substep_heat=0.
	slip_rpm=0.
	shaft_rpm=0.
	slip_kw=0.
	_stall_time=0.
	_rolling_start=0.

func released()->bool:
	return pedal>.90 or request>.92

func crank(neutral:bool,flooded:bool)->bool:
	if not enabled or not stalled or flooded or starter>0. or (not neutral and not released()):return false
	starter=CRANK_DURATION
	return true

func tick(dt:float,neutral:bool,flooded:bool,rpm:float,speed:float)->float:
	# The driver can stop at the bite or feather the whole engagement.
	var rate:=10.8 if request>pedal else (1.03 if careful else 2.15)
	if careful and request<pedal:
		rate*=1.-.36*smoothstep(.22,.39,pedal)*(1.-smoothstep(.54,.64,pedal))
	pedal=move_toward(pedal,clampf(request,0.,1.),dt*rate)
	if flooded:
		stalled=true
		starter=0.
		_rolling_start=0.
	if not stalled:
		_stall_time=_stall_time+dt if rpm<STALL_SPEED else 0.
		if _stall_time>.074:
			stalled=true
			_stall_time=0.
	elif starter>0.:
		starter=maxf(0.,starter-dt)
		if not neutral and pedal<.80 and request<.8:
			starter=0.
		elif rpm>282. and starter<CRANK_DURATION-.31:
			starter=0.
			stalled=false
	elif not flooded:
		# With a gear selected the road wheels can spin the engine up.
		_rolling_start=_rolling_start+dt if not neutral and pedal<.63 and rpm>610. else 0.
		if _rolling_start>.096:
			stalled=false
			_rolling_start=0.
	thermal(dt,neutral,rpm,speed)
	return 0. if neutral or flooded else pow(smoothstep(.1,.92,1.-pedal),1.85)

func thermal(dt:float,neutral:bool,rpm:float,speed:float)->void:
	# Integrate heat made in the previous six substeps and cool the plate.
	slip_kw=_substep_heat/(dt*1000.)
	var convection:=12.+minf(32.,absf(speed))*1.37+minf(7000.,rpm)*.0031
	var cooling:=convection*(temperature-AMBIENT)*dt
	temperature=maxf(AMBIENT,temperature+(_substep_heat-cooling)/HEAT_CAPACITY)
	_substep_heat=0.
	fade=1.-.53*smoothstep(168.,335.,temperature)
	if neutral:
		slip_rpm=0.
		shaft_rpm=0.

func heat(before:float,after:float,impulse:float)->void:
	# Use the real relative velocities at both substep boundaries. The
	# hypothetical open-clutch velocity used to solve the constraint can
	# differ under load even when the two shafts are locked throughout.
	var mean_slip:=.5*(before+after)
	slip_rpm=mean_slip*60./TAU
	var loss:=maxf(0.,mean_slip*impulse)
	_substep_heat+=loss
	energy_j+=loss

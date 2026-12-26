extends RefCounted
## Per-wheel brake rotor. A hot contact track exchanges heat with a cooler
## bulk disc and hub. Only sliding friction heats it. No heat is generated
## by a stationary caliper reaction, a locked tyre sliding on soil, or an
## independent mechanical parking brake.
const AMBIENT:=24.
const SIGMA_AREA:=6.34e-9 # effective emissivity times radiating area times sigma
var surface:=AMBIENT
var core:=AMBIENT
var capacity:=1.
var fade:=1.
var film:=0.
var water:=0.
var power_kw:=0.
var heat_j:=0.
var removed_j:=0.
var track_capacity:=910.
var hub_capacity:=4620.
var conductivity:=172.
var radius:=.172
var _work:=0.
var _pad:=0.

func _init(front:=true)->void:
	if not front:
		track_capacity=630.
		hub_capacity=3500.
		conductivity=138.
		radius=.1572

func reset()->void:
	surface=AMBIENT
	core=AMBIENT
	fade=1.
	capacity=1.
	film=0.
	water=0.
	power_kw=0.
	heat_j=0.
	removed_j=0.
	_work=0.
	_pad=0.

func friction(dt:float,moment:float,begin:float,end:float)->void:
	if moment<=0.:return
	_pad=maxf(_pad,moment)
	var speed:=.5*(absf(begin)+absf(end))
	# Average the magnitude piecewise if rotation crossed zero this step.
	if begin*end<0.:speed=.5*(begin*begin+end*end)/(absf(begin)+absf(end))
	_work+=moment*speed*dt

func update(dt:float,spin:float,velocity:float,rain:float,level:float)->void:
	var rotation:=absf(spin)
	var wind:=minf(68.,absf(velocity))
	# 'level' is water surface relative to this wheel centre.
	water=smoothstep(-radius*.95,radius*.55,level)
	power_kw=_work/(1000.*dt)
	heat_j+=_work
	if _work>0. or surface>AMBIENT or core>AMBIENT:
		surface+=_work/track_capacity
		var exchange:=conductivity*(surface-core)*dt
		var radiation:=SIGMA_AREA*((surface+273.15)**4-(AMBIENT+273.15)**4)
		var airflow:=4.6+.68*wind+.069*rotation
		var spray:=rain*6.*smoothstep(.5,8.,wind)+water*465.
		var off_track:=minf((surface-AMBIENT)*track_capacity,((surface-AMBIENT)*(airflow+spray)+radiation)*dt)
		var off_hub:=minf((core-AMBIENT)*hub_capacity,(core-AMBIENT)*(6.6+.9*wind+146.*water)*dt)
		exchange=clampf(exchange,-((core-AMBIENT)*hub_capacity-off_hub),(surface-AMBIENT)*track_capacity-off_track)
		surface-=(exchange+off_track)/track_capacity
		core+=(exchange-off_hub)/hub_capacity
		removed_j+=off_track+off_hub
	_work=0.
	# A transient water film on the rotor, separate from tyre grip.
	# Rotation under pad pressure wipes it, high temperature dries it.
	var wet:=water*5.5+rain*rain*.067*smoothstep(1.5,10.,wind)
	var wipe:=smoothstep(5.,420.,_pad)
	var dry:=.081+.0035*rotation+wipe*(.67+.18*rotation)+smoothstep(51.,160.,surface)*3.6
	film=clampf(film+dt*(wet*(1.-film)-film*dry),0.,1.)
	_pad=0.
	fade=1.-.54*smoothstep(312.,516.,surface)
	capacity=fade*(1.-.45*film*smoothstep(.8,6.3,maxf(wind,rotation*.41)))

func stored_energy()->float:
	return (surface-AMBIENT)*track_capacity+(core-AMBIENT)*hub_capacity

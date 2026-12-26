extends RefCounted
## Per tyre, lumped thermal network. Energy J, power W, temperatures C.
## Gas and the adjacent liner/bead share the third state. Pressure is
## gauge pressure in kPa. The input setting is the reference cold fill.
const Disc=preload("res://physics/disc.gd")
const AMBIENT:=24.
const KELVIN:=273.15
const ATM:=101.325
const TREAD_C:=4650.
const BODY_C:=28100.
const LINER_C:=2970.
const REF_KPA:=240.
const HOT_LIMIT:=195.
# Share of contact dissipation reaching the rubber. Loose soil also
# absorbs work in displacing and shearing the ground itself.
const HEAT_SHARE:=[.72,.51,.67,.27,.37,.16,.34]
var tread:=AMBIENT
var body:=AMBIENT
var liner:=AMBIENT
var kpa:=REF_KPA
var power_kw:=.0
var sliding_kw:=.0
var rolling_kw:=.0
var input_j:=.0
var hub_j:=.0
var removed_j:=.0
var bath:=.0
var _slip_j:=.0
var _flex_j:=.0
var _cold:=1.

func reset(cold_ratio:=1.)->void:
	tread=AMBIENT
	body=AMBIENT
	liner=AMBIENT
	_cold=cold_ratio
	kpa=REF_KPA*cold_ratio
	power_kw=0.
	sliding_kw=0.
	rolling_kw=0.
	input_j=0.
	hub_j=0.
	removed_j=0.
	bath=0.
	_slip_j=0.
	_flex_j=0.

func stored_j()->float:
	return (tread-AMBIENT)*TREAD_C+(body-AMBIENT)*BODY_C+(liner-AMBIENT)*LINER_C

func ratio(cold_ratio:float)->float:
	# Sealed tyre at constant effective volume. Both absolute pressure
	# and absolute temperature are required in the gas law.
	return cold_ratio+(cold_ratio+ATM/REF_KPA)*(liner-AMBIENT)/(AMBIENT+KELVIN)

func fill(cold_ratio:float)->float:
	_cold=cold_ratio
	var p:=ratio(cold_ratio)
	kpa=p*REF_KPA
	return p

func grip()->float:
	return 1.+.019*smoothstep(27.,51.,tread)-.236*smoothstep(68.,137.,tread)

func contact(slip_j:float,flex_j:float)->void:
	_slip_j+=maxf(0.,slip_j)
	_flex_j+=maxf(0.,flex_j)

func update(dt:float,spin:float,speed:float,rain:float,water_level:float,disc:Disc=null)->void:
	# water_level is the height of the water relative to the wheel centre.
	bath=smoothstep(-.421,.18,water_level)
	sliding_kw=_slip_j/(dt*1000.)
	rolling_kw=_flex_j/(dt*1000.)
	power_kw=sliding_kw+rolling_kw
	if _slip_j+_flex_j==0. and tread==AMBIENT and body==AMBIENT and liner==AMBIENT and (not disc or disc.core==AMBIENT):return
	input_j+=_slip_j+_flex_j
	tread+=(_slip_j+.12*_flex_j)/TREAD_C
	body+=.88*_flex_j/BODY_C
	_slip_j=0.
	_flex_j=0.
	var wind:=sqrt(minf(70.,absf(speed)))
	var running:=sqrt(minf(90.,absf(spin)*.414))
	var spray:=rain*(8.+6.8*wind)
	var hot:=tread-AMBIENT
	var core:=body-AMBIENT
	var air:=liner-AMBIENT
	# Conduction is internal. The same signed energy is debited from the
	# brake hub, independent of friction heat production at the pads.
	var rim:=0.
	if disc:
		rim=clampf(2.75*(disc.core-liner)*dt,-air*LINER_C*.24,(disc.core-AMBIENT)*disc.hub_capacity*.24)
		disc.core-=rim/disc.hub_capacity
		disc.removed_j+=rim
		hub_j+=rim
	var crown:=103.*(tread-body)*dt
	var inner:=53.*(body-liner)*dt
	var radiation:=5.1e-8*((tread+KELVIN)**4-(AMBIENT+KELVIN)**4)
	var skin_off:=(hot*(8.2+3.9*wind+1.53*running+spray+bath*(488.+69.*running))+radiation)*dt
	var side_off:=core*(6.6+2.*wind+.7*running+spray*.28+103.*bath)*dt
	var rim_off:=air*(3.1+.76*wind+48.*bath)*dt
	tread-=(crown+skin_off)/TREAD_C
	body+=(crown-inner-side_off)/BODY_C
	liner+=(rim+inner-rim_off)/LINER_C
	removed_j+=skin_off+side_off+rim_off
	# Out of model at destructive temperatures. Report the surplus as
	# discarded heat rather than simulating tyre failure.
	if tread>HOT_LIMIT:
		removed_j+=(tread-HOT_LIMIT)*TREAD_C
		tread=HOT_LIMIT
	kpa=ratio(_cold)*REF_KPA


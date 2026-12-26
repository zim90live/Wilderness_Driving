extends RefCounted
## Maps raw device travel to the driver's request, before the steering rack,
## engine or brake dynamics. The same functions back the live pause screen.
enum {STEER_DEAD, STEER_END, STEER_SHAPE, PEDAL_DEAD, GAS_END, STOP_END, GAS_SHAPE,
	STOP_SHAPE, CLUTCH, GENTLE, RUMBLE, CENTRE}
const KEYS:=["steering_dead","steering_end","steering_progression","pedal_dead",
	"throttle_end","brake_end","throttle_progression","brake_progression",
	"clutch_axis","gentle_pedal","motor_level","steering_centre"]
# Axis values and centre in thousandths, curve and gain values in percent.
const DEFAULTS:=[105,1000,55,35,1000,1000,0,0,0,32,100,0]
const LOW:=[0,550,-80,0,550,550,-80,-80,0,10,0,-180]
const HIGH:=[300,1000,100,250,1000,1000,100,100,2,65,150,180]
const STEP:=[5,10,5,5,10,10,5,5,1,1,5,5]
const SECTION:="controller"
var values:=DEFAULTS.duplicate()

func restore()->void:
	values=DEFAULTS.duplicate()

func read(cfg:ConfigFile)->void:
	for i in KEYS.size():
		var v=cfg.get_value(SECTION,KEYS[i],DEFAULTS[i])
		values[i]=clampi(v,LOW[i],HIGH[i]) if v is int else DEFAULTS[i]

func write(cfg:ConfigFile)->void:
	for i in KEYS.size():cfg.set_value(SECTION,KEYS[i],values[i])

func adjust(i:int,dir:int)->void:
	if i<0 or i>=KEYS.size():return
	var amount:int=values[i]+dir*STEP[i]
	values[i]=posmod(amount,HIGH[i]+1) if i==CLUTCH else clampi(amount,LOW[i],HIGH[i])

func format_value(i:int)->String:
	var v:int=values[i]
	match i:
		CLUTCH:return ["仅按键","右摇杆下拉","右摇杆上推"][v]
		STEER_DEAD,STEER_END,PEDAL_DEAD,GAS_END,STOP_END,CENTRE:return "%.1f%%"%(v*.1)
		STEER_SHAPE,GAS_SHAPE,STOP_SHAPE:return "线性" if v==0 else "%+d%%"%v
	return "%d%%"%v

# Interpolate from linear to quadratic. Values below 0 are a deliberately
# quicker response. Endpoint slope stays non-negative across the full range.
func curve(axis:float,dead:int,full:int,shape:int)->float:
	var v:=clampf((axis-dead*.001)/((full-dead)*.001),0.,1.)
	return lerpf(v,v*v,shape*.01)

func wheel(raw:float)->float:
	var axis:float=raw-values[CENTRE]*.001
	return signf(axis)*curve(absf(axis),values[STEER_DEAD],values[STEER_END],values[STEER_SHAPE])

func pedal(raw:float,gas:bool)->float:
	return curve(raw,values[PEDAL_DEAD],values[GAS_END if gas else STOP_END],values[GAS_SHAPE if gas else STOP_SHAPE])

func lever(raw:float)->float:
	if values[CLUTCH]==0:return 0.
	return curve(raw if values[CLUTCH]==1 else -raw,75,945,0)

func gentle()->float:
	return values[GENTLE]*.01

func uses_lever()->bool:
	return values[CLUTCH]!=0

extends RefCounted
## A single read-only instrument for the two independent collision models.
## Region IDs are file-format values. Keep them stable across hull changes.
const Chassis=preload("res://physics/chassis.gd")
const Axle=preload("res://physics/axle.gd")
const LABEL:=["无接触","差速器壳","左桥管","右桥管","前护板","发动机底","中护板","后底板","油箱护板",
	"左纵梁","右纵梁","左侧杠","右侧杠","前保险杠","绞盘座","后保险杠","拖车钩","备胎","车身","车顶架"]
const BODY:={
	"BashPlate":4,"Engine":5,"Belly":6,"RearFloor":7,"AxleTunnel":7,"Tank":8,
	"LSlider":11,"RSlider":12,"FrontWings":13,"Fairlead":14,"WinchTray":14,
	"RearBeam":15,"Hitch":16,"Spare":17,"Rack":19,"LampBar":19,"Luggage":19
}
var region:=0
var point:=Vector3.ZERO
var work_j:=0.
var load_n:=0.
var last_region:=0
var recent_n:=0.
var age:=10.
var noise:=0.
var knock:=0.
var knock_on_axle:=false
var event_id:=0
var magnitude:=.0
var _gap:=0.

func clear()->void:
	region=0
	point=Vector3.ZERO
	load_n=0.
	last_region=0
	work_j=0.
	recent_n=0.
	age=10.
	noise=0.
	knock=0.
	knock_on_axle=false
	magnitude=.0
	_gap=0.

static func body_id(part:String)->int:
	if BODY.has(part):return BODY[part]
	if part.contains("Rail") or part.ends_with("Tower"):return 9 if part.begins_with("L") else 10
	return 18

func sample(dt:float,axle:Axle,body:Chassis)->void:
	var power:=axle.scrape_power+body.scrape_power
	work_j+=dt*power
	var delta:=axle.load_n+body.load_n-load_n
	load_n=axle.load_n+body.load_n
	region=0
	point=Vector3.ZERO
	if axle.load_n>body.load_n and axle.section>=0:
		region=1+axle.section
		point=axle.contact
	elif body.load_n>.0 and body.section>=0 and body.section<body.parts.size():
		region=body_id(body.parts[body.section])
		point=body.contact
	age+=dt
	if region and load_n>150.:
		if age>.16 or region!=last_region:recent_n=load_n
		recent_n=maxf(recent_n*exp(-dt*6.),load_n)
		age=0.
		last_region=region
	# For sound and rumble use fast attack, slower release and a refractory
	# period. Resting contact on the rigid chassis includes one gravity step.
	var target:=sqrt(clampf((power-28.)/11000.,0.,1.))
	noise=lerpf(noise,target,1.-exp(-dt*(44. if target>noise else 10.)))
	knock*=exp(-dt*18.)
	_gap-=dt
	var approach:=maxf(axle.impact_speed,body.impact_speed)
	var strength:=sqrt(smoothstep(.13,1.15,approach)*smoothstep(900.,27000.,delta))
	if strength>maxf(knock,.045) and (_gap<=.0 or strength>knock+.48):
		knock=strength
		magnitude=strength
		event_id+=1
		knock_on_axle=axle.impact_speed>body.impact_speed
		_gap=.12


extends Node3D
## A seated adult driver built in tools/pilot.py. Upper arms and forearms
## keep their physical length. Solve in chassis space, including on replay.
const Truck=preload("res://physics/truck.gd")
const SUIT=preload("res://assets/sable/pilot.glb")
const TROUSERS=preload("res://assets/sable/trousers.glb")
const HELMET=preload("res://assets/sable/helmet.glb")
const SLEEVE=preload("res://assets/sable/sleeve.glb")
const LOWER=preload("res://assets/sable/forearm.glb")
const HANDS:=[preload("res://assets/sable/leftgrip.glb"),preload("res://assets/sable/rightgrip.glb")]
const REFERENCE:=Vector3(-.442,1.15-Truck.CG_HEIGHT,-.213)
const TILT:=-.36
const RIM:=.181
const UPPER_ARM:=.303
const FOREARM:=.263
const STEERING_RATIO:=Truck.Rack.RATIO
const HeadRig=preload("res://vehicle/head_rig.gd")
const HEAD_LAYER:=7
const STROKE:=1.37
const LIMIT:=.775
const CORNER:=.13

var motion:=HeadRig.new()
var head:Node3D
var sleeves:Array[Node3D]=[]
var forearms:Array[Node3D]=[]
var gloves:Array[Node3D]=[]
var grips:=Vector4.ZERO # Angles then grip release, left and right.
var lean:=Vector3.ZERO
var _phase:=0.
var _last_angle:=0.

func _ready()->void:
	name="Pilot"
	_add(TROUSERS,5)
	_add(SUIT,HEAD_LAYER)
	head=_add(HELMET,HEAD_LAYER)
	for i in 2:
		sleeves.append(_add(SLEEVE,5))
		forearms.append(_add(LOWER,5))
		gloves.append(_add(HANDS[i],5))
	pose(0.)

func _add(asset:PackedScene,layer:int)->Node3D:
	var node:=asset.instantiate() as Node3D
	add_child(node)
	for child:MeshInstance3D in node.find_children("*","MeshInstance3D",true,false):
		child.layers=1<<(layer-1)
	return node

func reset()->void:
	motion.reset()
	_phase=0.
	_last_angle=0.
	grips=Vector4.ZERO
	lean=Vector3.ZERO

func _round_end(d:float)->float:
	return .5*(d*d/CORNER+CORNER) if d<CORNER else d

func _feed(a:float)->Vector4:
	# Start at nine and three. Small corrections use both hands. On longer
	# turns one pushes as the other slides back up to take the next pull.
	var u:=absf(a)
	var pull:=0.
	var push:=0.
	var release:=0.
	var slide:=0.
	if u<LIMIT:
		pull=LIMIT-_round_end(LIMIT-u)
		var k:=smoothstep(.091,LIMIT,u)
		push=lerpf(u,LIMIT-STROKE+.5*CORNER,k)
		slide=smoothstep(.072,.257,u)*(1.-smoothstep(.55,LIMIT,u))
	else:
		var p:=fposmod(u-LIMIT,2.*STROKE)
		var t:=minf(p,2.*STROKE-p)
		pull=LIMIT-_round_end(t)
		if t>STROKE-CORNER:pull=LIMIT-STROKE+_round_end(STROKE-t)
		push=2.*LIMIT-STROKE-pull
		var free:=smoothstep(0.,.193,minf(t,STROKE-t))
		release=free if p<STROKE else 0.
		slide=free if p>STROKE else 0.
	return Vector4(pull,push,release,slide) if a>=0. else Vector4(-push,-pull,slide,release)

func advance(rack:float,acceleration:Vector3,dt:float)->void:
	var angle:=rack*STEERING_RATIO
	# Cap hand speed separately from rack speed. A quick keyboard release
	# lets the wheel feed through the gloves without driving the elbows at
	# the full recentering rate. Real steering and tyre slip are unaffected.
	var delta:=angle-_last_angle
	if angle*_last_angle<0. or absf(angle)<.00001:
		_phase=angle
	elif absf(angle)<absf(_last_angle):
		_phase*=(angle/_last_angle)
	else:
		_phase+=clampf(delta,-dt*8.6,dt*8.6)
	_last_angle=angle
	var target:=_feed(_phase)
	for i in 2:
		grips[i]=move_toward(grips[i],target[i],dt*9.8)
		grips[i+2]=move_toward(grips[i+2],target[i+2],dt*12.)
	lean=lean.lerp(acceleration.limit_length(1.25),1.-exp(-dt*13.))

func shoulder(s:float)->Vector3:
	return Vector3(-.443+.188*s,1.354-Truck.CG_HEIGHT,.302)

func wrist(s:float)->Vector3:
	return Vector3(.026*s,-.028,.085)

func _align(node:Node3D,from:Vector3,to:Vector3)->void:
	var along:=from.direction_to(to)
	var seam:=Vector3.RIGHT.cross(along).normalized()
	node.transform=Transform3D(Basis(along.cross(seam),along,seam),from)

func pose(rack:float)->void:
	var head_pos:=Vector3(-.443,1.548-Truck.CG_HEIGHT,.292)+motion.offset*.77-lean*Vector3(.004,.003,.005)
	var orientation:=Vector3(-.045+lean.z*.018,rack*.09,lean.x*.016)+motion.rotation
	head.transform=Transform3D(Basis.from_euler(orientation),head_pos)
	for i in 2:
		var side:float=-1. if i==0 else 1.
		var frame:=Basis(Vector3.RIGHT,TILT)*Basis(Vector3.BACK,grips[i])
		var loose:=grips[i+2]
		var aim:=REFERENCE+frame*Vector3(side*(RIM+loose*.006),0.,.009*loose)
		gloves[i].transform=Transform3D(frame*Basis(Vector3.UP,-side*.12*loose),aim)
		var end:=gloves[i].transform*wrist(side)
		var start:=shoulder(side)
		var axis:=start.direction_to(end)
		var pole:=Vector3(side*.39,-1.,.34).slide(axis).normalized()
		var dist:=start.distance_to(end)
		var along:=(UPPER_ARM*UPPER_ARM-FOREARM*FOREARM+dist*dist)/(2.*dist)
		var elbow:=start+axis*along+pole*sqrt(maxf(0.,UPPER_ARM*UPPER_ARM-along*along))
		_align(sleeves[i],start,elbow)
		_align(forearms[i],elbow,end)

extends SceneTree
## Geometry fixtures for the marshal. The independent tests/trail.gd drives
## the entire route with the production physics, colliders and real controls.
const Map=preload("res://world/terrain.gd")
const Stage=preload("res://world/stage.gd")
const Truck=preload("res://physics/truck.gd")
const Route=Stage.Route
var map:=Map.new()
var car:=Truck.new()
var stage:=Stage.new(map,car)
var cases:=0
var failures:=0

func _initialize()->void:
	call_deferred("_start")

func check(ok:bool,label:String)->void:
	cases+=1
	if not ok:
		printerr("FAIL ",label)
		failures+=1

func frame(p:Vector2,dt:=.10)->void:
	car.position=Vector3(p.x,0.,p.y)
	car.speed=6.
	car.grounded=4
	stage.update(dt)

func lap(dt:float)->void:
	stage.jump(0)
	for i in range(1,Route.POINTS.size()):
		frame(Route.POINTS[i],dt)
	frame(Route.POINTS[0]+Vector2.UP*.25,dt)

func _start()->void:
	map.render=false
	root.add_child(map)
	car.freeze=true
	root.add_child(car)
	for gate in stage._gates:
		var p:Vector2=gate.center
		var a:Vector2=p-gate.along*1.5
		var b:Vector2=p+gate.along*.5
		var outside:Vector2=gate.across*(gate.half_span+.04)
		var inside:Vector2=gate.across*(gate.half_span-.04)
		check(absf(gate.fraction(a,b)-.75)<.001,"interpolated crossing")
		check(gate.fraction(a+outside,b+outside)<0.,"outside right post")
		check(gate.fraction(a-outside,b-outside)<0.,"outside left post")
		check(gate.fraction(a-inside,b-inside)>.74,"inside left post")
		check(gate.fraction(b,a)<0. and gate.fraction(a,a)<0.,"reverse / stationary")
	stage.jump(0)
	stage.recover()
	check(not stage.practice,"pre-start reset remains eligible")
	var target:=stage._gates[0]
	var wide:=target.center+target.across*4.25
	frame(wide-target.along*2.)
	frame(wide+target.along*6.)
	check(stage.next==0 and stage.missed and stage.remaining>5.,"outside pass shows missed gate")
	stage.recover()
	check(stage.practice and not stage.missed and stage.next==0,"safe reset before missed gate")
	frame(target.center-target.along*3.)
	frame(target.center+target.along*1.)
	check(stage.next==1 and stage.splits.size()==1,"legitimate recrossing")
	stage.jump(0)
	for i in range(1,51):frame(Route.POINTS[i])
	for i in range(49,33,-1):frame(Route.POINTS[i])
	check(stage.wrong_way and not stage.missed,"warning on sustained wrong direction")
	for i in range(35,49):frame(Route.POINTS[i])
	check(not stage.wrong_way,"wrong-way warning clears")
	lap(.15)
	var best:=stage.best
	var original:=stage.best_splits.duplicate()
	check(stage.finished and stage.record and not stage.practice,"legitimate finish")
	check(original.size()==Stage.GATES.size() and absf(original[-1]-best)<.001,"17 cumulative times")
	var cfg:=ConfigFile.new()
	stage.write_times(cfg)
	var copy:=ConfigFile.new()
	check(copy.parse(cfg.encode_to_text())==OK,"encode timing data")
	stage.best=0.
	stage.best_splits.clear()
	stage.read_times(copy)
	check(absf(stage.best-best)<.001 and stage.best_splits.size()==17,"best survives reload")
	lap(.18)
	check(not stage.record and stage.last_delta>0. and absf(stage.best-best)<.001,"slower attempt keeps best")
	lap(.12)
	check(stage.record and stage.last_delta<0. and stage.best<best,"faster attempt replaces best")
	original=stage.best_splits.duplicate()
	stage.jump(1)
	for i in range(stage.nearest+1,Route.POINTS.size()):frame(Route.POINTS[i],.055)
	frame(Route.POINTS[0]+Vector2.UP*.2)
	check(stage.finished and stage.practice and not stage.record and stage.best_splits==original,"practice cannot overwrite a timed lap")
	copy.set_value("trail","splits",PackedFloat64Array([1.,2.]))
	stage.read_times(copy)
	check(stage.best_splits.is_empty() and absf(stage.best-best)<.001,"legacy or incomplete best still loads")
	print("gates %d cases, %d failed"%[cases,failures])
	quit(1 if failures else 0)

extends SceneTree
## End-to-end drives on the actual east proving ground and lake causeway.
const Truck=preload("res://physics/truck.gd")
const Driver=preload("res://vehicle/driver.gd")
const Ground=preload("res://physics/ground.gd")
const Map=preload("res://world/terrain.gd")
const Stage=preload("res://world/stage.gd")
const Props=preload("res://world/props.gd")
const Forest=preload("res://world/forest.gd")
var map:=Map.new()
var car:=Truck.new()
var driver:=Driver.new()
var stage:=Stage.new(map,car)
var tests:=["blocks","grip","pits","soft","lake"]
var stock_depth:=0.
var test: String
var idx:=-1
var ticks:=0
var failed:=0
var z:=0.
var finish:=0.
var max_error:=0.
var max_roll:=0.
var top:=0.
var max_depth:=0.
var lowest_load:=1e5
var wet:=false
var split:=false
var verbose:=false
var last_time:=0
var last_x:=0.
var unloaded:=0
var mud:=false

func _initialize() -> void:
	map.render=false
	root.add_child(map)
	root.add_child(car)
	car.terrain=map.sample
	if not OS.get_cmdline_user_args().is_empty():
		tests.assign(OS.get_cmdline_user_args())
		verbose=true
	call_deferred("_world")

func _world() -> void:
	var trees:=Forest.new()
	trees.render=false
	map.add_child(trees)
	map.add_child(Props.new())
	_next()

func _next() -> void:
	idx+=1
	if idx>=tests.size():
		print("range %d cases, %d failed"%[idx,failed])
		quit(1 if failed else 0)
		return
	test=tests[idx]
	var loc: int={"blocks":9,"grip":10,"pits":11,"soft":11,"lake":12}[test]
	stage.jump(loc)
	car.drive.mode=2
	car.drive.rear_locked=test in ["grip","blocks"]
	car.drive.front_locked=car.drive.rear_locked
	car.drive.aids=true
	car.pressure=160./240. if test=="soft" else 1.
	driver.reset()
	driver.crawl=true
	var lane: Vector3=Stage.LANES[loc-5]
	z=lane.y
	finish=lane.z
	last_x=lane.x
	last_time=0
	ticks=0
	max_error=0.
	max_roll=0.
	top=0.
	max_depth=0.
	lowest_load=1e5
	unloaded=0
	wet=false
	split=false
	mud=false

func check(ok:bool,msg: String) -> void:
	if not ok:
		failed+=1
		printerr("FAIL ",test," ",msg)

func _physics_process(dt: float) -> bool:
	if idx<0 or idx>=tests.size(): return false
	ticks+=1
	stage.update(dt)
	if ticks<120:
		driver.apply_pedals(car,dt,0.,0.)
		return false
	var p:=car.position
	driver.apply_pedals(car,dt,1.,0.)
	var local:=car.basis.inverse()*Vector3(5.,0.,z-p.z)
	car.steering=clampf(local.x*.39,-1.,1.)
	if p.x-last_x>.1:
		last_time=ticks
		last_x=p.x
	max_error=maxf(max_error,absf(p.z-z))
	max_roll=maxf(max_roll,absf(rad_to_deg(car.rotation.z)))
	top=maxf(top,p.y)
	max_depth=maxf(max_depth,car.water.depth)
	if car.grounded<4: unloaded+=1
	if car.wheels[0].surface==Ground.ROAD and car.wheels[1].surface==Ground.MUD:
		split=true
	if car.wheels[0].surface==Ground.MUD: mud=true
	if car.wheels[0].surface==Ground.WATER: wet=true
	var axle_load:=0.
	for w in car.wheels: axle_load+=w.load_n
	lowest_load=minf(lowest_load,axle_load)
	if verbose and ticks%240==0:
		print("%s %.1fs x=%.1fm z=%.2fm v=%.1fkm/h roll %.1f slip %.2f/%.2f lift %.1f kN %s/%s"%[test,ticks/120.,p.x,p.z,car.speed*3.6,rad_to_deg(car.rotation.z),car.wheels[0].slip,car.wheels[1].slip,car.water.lift/1000.,Ground.LABEL[car.wheels[0].surface],Ground.LABEL[car.wheels[1].surface]])
	if p.x>=finish or max_error>3.2 or ticks-last_time>780 or ticks>16000:
		print("%-7s x %.1f off %.2f m max roll %.2f° peak %.2f m depth %.2f m min load %.1f kN instrument %.1f unloaded %.2f s"%[test,p.x,max_error,max_roll,top,max_depth,lowest_load*.001,stage.peak_measurement,unloaded/120.])
		check(p.x>=finish and max_error<1.1 and max_roll<17.,"finish on course")
		match test:
			"blocks":check(stage.peak_measurement>90. and top>10.2,"climb concrete steps")
			"grip":check(split and top>17.6,"asymmetric grip and summit")
			"pits":
				stock_depth=stage.peak_measurement
				check(mud and stock_depth>8. and top>13.3,"two deformable bogs")
			"soft":
				check(mud and stage.peak_measurement>3. and top>13.3,"lower pressure on both bogs")
				if stock_depth>0: check(stage.peak_measurement<.9*stock_depth,"less settlement at 160 kPa")
			"lake":check(wet and max_depth>.48 and max_depth<.72 and lowest_load<16000. and not car.water.flooded,"wade between poles")
		_next()
	return false

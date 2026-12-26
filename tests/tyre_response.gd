extends SceneTree
## Thermally controlled comparisons in the actual Jolt vehicle. Pressures,
## tread temperatures and pedal histories are independent factors.
const Truck=preload("res://physics/truck.gd")
const Ground=preload("res://physics/ground.gd")
const Heat=preload("res://physics/tyre_heat.gd")
var car:=Truck.new()
var names:=["cold","warm","hot","soft","soft_hot","hold","rear_spin","open","locked"]
var name:=""
var idx:=-1
var tick:=-1
var count:=0
var failures:=0
var surface:=Ground.ROAD
var distance:={}
var shape:={}
var imbalance:={}
var first:=-1.
var start:=0.
var peak:=0.
var highest:=0.
var energy:=0.
var offsets:=PackedFloat64Array([0.,0.,0.,0.])
var worst_error:=0.

func _initialize()->void:
	var floor_body:=StaticBody3D.new()
	var col:=CollisionShape3D.new()
	var box:=BoxShape3D.new()
	box.size=Vector3(500.,1.,1500.)
	col.shape=box
	col.position.y=-.5
	floor_body.add_child(col)
	root.add_child(floor_body)
	root.add_child(car)
	car.terrain=sample
	call_deferred("_begin")

func sample(p:Vector3)->int:
	if name=="open" or name=="locked":
		return Ground.MUD if p.x<0. else Ground.ROAD
	return surface

func check(ok:bool,reason:String)->void:
	count+=1
	if not ok:
		failures+=1
		printerr("FAIL ",name," ",reason)

func _begin()->void:
	idx+=1
	if idx==names.size():
		check(distance.hot>distance.cold*1.11 and distance.warm<distance.cold,"thermal grip")
		check(shape.soft>shape.soft_hot and shape.soft_hot>shape.cold,"pressure affects vertical stiffness")
		check(imbalance.open>imbalance.locked,"open diff thermal imbalance")
		check(worst_error<.001,"energy balance")
		print("max tyre energy error %.8f J"%worst_error)
		print("tyre_response %d cases, %d failed"%[count,failures])
		quit(1 if failures else 0)
		return
	name=names[idx]
	tick=0
	car.pressure=150./240. if name.begins_with("soft") else 1.
	car.drive.mode=0 if name=="rear_spin" else 1
	car.drive.front_locked=name=="locked"
	car.drive.rear_locked=name=="locked"
	car.drive.aids=idx<6
	surface=Ground.MUD if name=="rear_spin" else Ground.ROAD
	car.recover(Transform3D(Basis.IDENTITY,Vector3.UP*.79))
	offsets.fill(0.)
	for i in 4:
		var w:=car.wheels[i]
		check(w.rubber.kpa==car.pressure*240. and w.rubber.input_j==0. and w.rubber.power_kw==0.,"reset")
		if name=="soft_hot":
			# Preheat carcass/inner liner only. No artificial tread grip.
			w.rubber.liner=56.
			w.rubber.body=56.
			offsets[i]=w.rubber.stored_j()
	first=-1.
	start=0.
	peak=0.
	highest=0.
	energy=0.

func _physics_process(dt:float)->bool:
	if idx<0 or idx>=names.size():return false
	tick+=1
	var t:=tick/120.-1.5
	var v:=car.speed
	var w:=car.wheels[0]
	var rr:=car.wheels[3]
	car.brake=1.
	car.throttle=0.
	if t<0.:return false
	var total:=0.
	var left:=0.
	var right:=0.
	for i in 4:
		var q:=car.wheels[i].rubber
		highest=maxf(highest,q.tread)
		if i%2==0:left+=q.input_j
		else:right+=q.input_j
		total+=q.input_j
		worst_error=maxf(worst_error,absf(offsets[i]+q.input_j+q.hub_j-q.removed_j-q.stored_j()))
	if name in ["cold","warm","hot"]:
		if first<0. and v<80./3.6:
			car.throttle=1.
			car.brake=0.
		elif first<0.:
			start=-car.position.z
			first=t
			check(absf(v-80./3.6)<.06,"same entry speed")
			for i in 4:
				var j:=car.wheels[i]
				offsets[i]-=j.rubber.stored_j()
				j.rubber.tread={"cold":24.,"warm":49.,"hot":119.}[name]
				j.rubber.body=24.
				j.rubber.liner=24.
				offsets[i]+=j.rubber.stored_j()
			energy=total
		elif v<.03:
			distance[name]=-car.position.z-start
			print("brake %s %.3f m. end %.1f C, Δheat %.2f kJ, front %.2f kPa, rotor %.1f C"%[name,distance[name],w.rubber.tread,(total-energy)*.001,w.rubber.kpa,w.disc.surface])
			check(total>energy+2900. and w.rubber.kpa>240. and w.disc.surface>45.,"tyre + disc work")
			_begin()
			return false
	if name in ["soft","soft_hot","cold"] and tick==180:
		shape[name]=w.tyre_squash
		print("load %s %.1f N %.3f mm %.1f kPa"%[name,w.load_n,w.tyre_squash*1000.,w.rubber.kpa])
		if name!="cold":
			_begin()
			return false
	if name=="hold":
		if t<.5:energy=total
		if t>6.:
			print("parked residual %.5f J"%[total-energy])
			check(total-energy<.5 and w.rubber.kpa<240.1,"negligible heating at rest")
			_begin()
			return false
	if name in ["rear_spin","open","locked"]:
		car.throttle=1.
		car.brake=0.
		peak=maxf(peak,rr.rubber.power_kw)
		var end_time:=25. if name=="rear_spin" else 3.
		if t>=end_time:
			var front:=w.rubber.input_j+car.wheels[1].rubber.input_j
			imbalance[name]=absf(left-right)
			print("%s %.1f km/h peak %.1f kW %.1f C rear %.3f kPa F/R %.1f/%.1f L/R %.1f/%.1f kJ"%[name,v*3.6,peak,highest,rr.rubber.kpa,front*.001,(total-front)*.001,left*.001,right*.001])
			if name=="rear_spin":
				check(total-front>front*2. and rr.rubber.kpa>w.rubber.kpa and highest>35.,"drive pair heats")
			_begin()
			return false
	if t>28.:
		check(false,"timeout")
		_begin()
	return false


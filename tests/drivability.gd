extends SceneTree
## Low-speed drivability. Compare steady pedal steps and long parking holds.
const Truck=preload("res://physics/truck.gd")
const Ground=preload("res://physics/ground.gd")
const Driver=preload("res://vehicle/driver.gd")
var car:=Truck.new()
var driver:=Driver.new()
var floor_body:=StaticBody3D.new()
var cases:=["hold","park","park_2h","park_4l","crossfall","reverse_hold","balance","d1","d2","d3","d4","d5","d6","d7","d8","d9","d10",
	"l1","l2","l3","l4","l5","l6","l7","l8","l9","l10"]
var index:=-1
var case:=""
var tick:=0
var origin:=Vector3.ZERO
var fails:=0
var verbose:=false
var samples: Array[float]=[]
var top:=0.
var low:=INF
var onset:=0.
var drift:=0.
var peak_slip:=0.
var curves:Dictionary={}
func _initialize() -> void:
	var box:=BoxShape3D.new()
	box.size=Vector3(500,1,1000)
	var col:=CollisionShape3D.new()
	col.shape=box
	col.position.y=-.5
	floor_body.add_child(col)
	root.add_child(floor_body)
	root.add_child(car)
	car.terrain=func(_p:Vector3)->int: return Ground.ROAD
	if OS.get_cmdline_user_args().size()>0:
		verbose=true
		cases.assign(OS.get_cmdline_user_args())
	call_deferred("_start")

func check(ok:bool,label:String) -> void:
	if not ok:
		printerr("FAIL ",case," ",label)
		fails+=1
func _start() -> void:
	index+=1
	if index>=cases.size():
		print("drivability %d cases, %d failed"%[index,fails])
		quit(1 if fails else 0)
		return
	case=cases[index]
	car.drive.mode=2 if case.begins_with("l") or case=="park_4l" else (0 if case=="park_2h" else 1)
	driver.reset()
	floor_body.rotation=Vector3.ZERO
	if case=="crossfall": floor_body.rotation.z=deg_to_rad(18.)
	elif case=="hold": floor_body.rotation.x=deg_to_rad(22.)
	elif case=="reverse_hold": floor_body.rotation.x=deg_to_rad(-22.)
	elif case.begins_with("park"): floor_body.rotation.x=deg_to_rad(14.)
	car.recover(Transform3D(floor_body.basis,floor_body.basis.y*.806))
	origin=Vector3.ZERO
	samples=[]
	onset=0.
	tick=0
	top=0.
	low=INF
	drift=0.
	peak_slip=0.

func _physics_process(dt:float) -> bool:
	if index<0 or index>=cases.size(): return false
	tick+=1
	var t:=tick/120.-1.5
	var p:=floor_body.basis.inverse()*car.position
	var v:=car.speed*3.6
	if t<0.:
		driver.apply_pedals(car,dt,0.,0.)
		origin=p
		return false
	var parking:=case in ["hold","crossfall","reverse_hold","balance"] or case.begins_with("park")
	var duration:=40. if parking else 7.
	if parking:
		if case.begins_with("park"):
			driver.hold=false
			car.handbrake=true
		driver.apply_pedals(car,dt,0.,0.)
		drift=maxf(drift,origin.distance_to(p))
	else:
		var effort:=float(case.substr(1))*.1
		driver.apply_pedals(car,dt,effort,0.)
		if v>.5 and onset==0.: onset=t
		if t>4.:
			low=minf(low,v)
			top=maxf(top,v)
		if absf(t-1.)<.002 or absf(t-2.)<.002 or absf(t-3.)<.002 or absf(t-5.)<.002 or absf(t-7.)<.002:
			samples.append(snappedf(v,.1))
		peak_slip=maxf(peak_slip,absf(car.wheels[0].slip))
	if verbose and (tick%(240 if parking else 24)==0 or (not parking and absf(car.wheels[0].slip)>.28)):
		if parking:
			var f:=car.wheels[0]
			var r:=car.wheels[2]
			print("spin %.3f/%.3f loads %.1f/%.1f longitudinal %.1f/%.1f shear %.3f/%.3f slip %.3f/%.3f"%[f.spin,r.spin,f.load_n,r.load_n,f.force.dot(-car.basis.z),r.force.dot(-car.basis.z),f._deflection.x,r._deflection.x,f.slip,r.slip])
		print("t=%.2f v=%.3fkm/h x=%.4f z=%.4f pedal=%.2f rpm=%d load=%.2f clutch=%.2f slip=%.3f"%[t,v,p.x,p.z,car.drive.pedal,car.drive.rpm,car.drive.engine_load,car.drive.clutch,car.wheels[0].slip])
	if t>=duration:
		if parking:
			print("%s 40s drift %.4f m speed %.5fkm/h"%[case,drift,v])
			check(drift<.08,"rest on incline")
		else:
			print("%-4s onset %.2fs peak slip %.2f rpm %4d gear %d speeds %s"%[case,onset,peak_slip,car.drive.rpm,car.drive.gear,samples])
			check(samples.size()==5 and low>-.2 and car.grounded==4,"forward")
			curves[case]=samples
			var previous:=case.left(1)+str(case.substr(1).to_int()-1)
			if curves.has(previous):
				for n in [0,1,2]:
					check(samples[n]+.05>=curves[previous][n],"increasing pedal effort at %d seconds"%(n+1))
			check(onset>0. and onset<1.5,"progressive take-up")
			if case in ["d1","d2","d3","d4","l1","l2","l3","l4"]:
				check(peak_slip<.23,"no clutch kick at part throttle")
		_start()
	return false

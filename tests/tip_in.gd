extends SceneTree
## Identical pedal profiles on a smooth, level lane. One coarse run uses
## the standard 120 Hz clock and the same script also runs in the rigid rig.
const Truck=preload("res://physics/truck.gd")
const Drive=Truck.Drive
var car:=Truck.new()
const CASES:=[["first",1,1,5.12,.46],["second",1,2,8.33,.68],["feather",1,2,8.33,.23],
	["rear",0,2,8.33,.68],["low",2,1,2.57,.18],["reverse",1,-1,-4.63,.32]]
var tick:=-1
var index:=-1
var failed:=0
var checked:=0
var dir:=1.
var prior:=0.
var max_jerk:=.0
var trough:=0.
var max_slip:=.0
var min_rpm:=9000.
var pull:=.0
var coast:=.0
var balance:=0.
var wheel_nm:=0.
var max_change:=0.
var zero:=-1.
var rise:=-1.
var cutoff:=0
var hits:=0
var shaft
var rows:=PackedStringArray()
var name:=""
var last_w:=0.
var first_peak:=0.
var steady:=0.
var avg_n:=0
var off:=false
var reference:={}
var original:=0.

func _initialize()->void:
	var floor_body:=StaticBody3D.new()
	var col:=CollisionShape3D.new()
	var shape:=BoxShape3D.new()
	shape.size=Vector3(80,2,780)
	col.shape=shape
	col.position.y=-1.
	floor_body.add_child(col)
	root.add_child(floor_body)
	root.add_child(car)
	shaft=car.drive.get("shaft")
	if shaft!=null and not OS.get_cmdline_user_args().is_empty():car.drive.damp_gain=OS.get_cmdline_user_args()[0].to_float()
	if shaft!=null:original=car.drive.damp_gain
	rows.append("case,t_s,v_ms,rpm,pedal,g_raw,g_filtered,jerk,driver_nm,tf,tr,ff,rf,df,dr,sf,sr,wear")
	call_deferred("_next")

func _next()->void:
	index+=1
	if index>=CASES.size():
		var variant:="raw" if off else ("flex" if shaft!=null else "base")
		var out:=FileAccess.open("/tmp/wd-tip-in-"+variant+".csv",FileAccess.WRITE)
		if out:out.store_string("\n".join(rows)+"\n")
		if not off and shaft!=null and OS.get_cmdline_user_args().is_empty():
			off=true
			index=-1
			rows.resize(1)
			car.drive.damp_gain=0.
			call_deferred("_next")
			return
		if shaft!=null:car.drive.damp_gain=original
		print("tip_in %d cases, %d failed"%[checked,failed])
		quit(1 if failed else 0)
		return
	var test:Array=CASES[index]
	name=test[0]
	var d:=car.drive
	d.mode=test[1]
	d.auto_shift=false
	car.recover(Transform3D(Basis.IDENTITY,Vector3.UP*.78))
	dir=signf(test[3])
	tick=0
	max_jerk=.0
	trough=.0
	min_rpm=9000.
	max_slip=.0
	pull=.0
	coast=.0
	balance=.0
	wheel_nm=0.
	max_change=.0
	zero=-1.
	rise=-1.
	cutoff=0
	hits=0
	steady=0.
	avg_n=0
	first_peak=0.

func check(pass_test:bool,title:String)->void:
	checked+=1
	if not pass_test:
		failed+=1
		printerr("FAIL ",name," ",title)

func _physics_process(dt:float)->bool:
	if tick<0:return false
	tick+=1
	var d:=car.drive
	var test:Array=CASES[index]
	if tick<=130:
		car.throttle=0.
		car.brake=.55
		return false
	if tick==131:
		var v:float=test[3]
		d.gear=test[2]
		car.linear_velocity=Vector3.FORWARD*v
		for w in car.wheels:w.spin=v/.414
		d.rpm=v/.414*d.ratio()*Drive.RPM
		d.clutch=1.
		if shaft!=null:shaft.clear()
		car.brake=0.
	var t:=(tick-131)/120.-2.0
	car.throttle=.165 if t< -1. else (.0 if t<.0 or t>=1.35 else test[4])
	var v:=-car.linear_velocity.z*dir
	var raw:=(v-last_w)/dt/9.81
	last_w=v
	var g:=-car.g_force.z*dir
	var jerk:=(g-prior)/dt*9.81
	prior=g
	if t< -1.3:return false
	var a:=.0
	var b:=d.driveline_nm
	var f:=0.
	var r:=0.
	var x:=.0
	var y:=.0
	var wear:=.0
	if shaft!=null:
		a=shaft.front.torque
		b=shaft.rear.torque
		f=shaft.front.displacement
		r=shaft.rear.displacement
		x=shaft.front.twist
		y=shaft.rear.twist
		wear=shaft.front.heat+shaft.rear.heat
		balance=maxf(balance,absf(shaft.residual))
		hits=shaft.rear.hit_count
	elif d.mode!=Drive.REAR:
		a=b*.5
		b*=.5
	rows.append("%s,%.7f,%.6f,%.4f,%.4f,%.7f,%.7f,%.6f,%.4f,%.4f,%.4f,%.7f,%.7f,%.7f,%.7f,%.6f,%.6f,%.4f"%[name,t,v,d.rpm,d.pedal,raw,g,jerk,d.driveline_nm,a,b,f,r,x,y,car.wheels[0].slip,car.wheels[2].slip,wear])
	if t>=-.51:
		max_jerk=maxf(max_jerk,absf(jerk))
		trough=minf(trough,g)
		min_rpm=minf(min_rpm,d.rpm)
		max_slip=maxf(max_slip,maxf(absf(car.wheels[0].slip),absf(car.wheels[2].slip)))
		var n:=(a+b)*dir
		if t>=.0:
			max_change=maxf(max_change,absf(n-wheel_nm))
			if zero<0. and n>1.:zero=t
			if rise<0. and g>.02:rise=t
			if d.cutting:cutoff+=1
		wheel_nm=n
		if t<.0:coast=minf(coast,n)
		else:pull=maxf(pull,g)
	if t>=0. and t<.59:first_peak=maxf(first_peak,raw)
	if t>.7 and t<1.29:
		steady+=raw
		avg_n+=1
	if t<2.57:return false
	steady/=maxi(1,avg_n)
	if not off:
		reference[name]=[first_peak,steady,max_jerk]
	else:
		var ref:Array=reference[name]
		print("compare ",name," first peak %.3f -> %.3f g, plateau %.3f -> %.3f g"%[first_peak,ref[0],steady,ref[1]])
		if name in ["feather","low","reverse"]:check(ref[0]<first_peak*.84,"reduce first surge")
		check(absf(ref[1]-steady)<.006,"preserve steady thrust")
		check(ref[2]<max_jerk*1.025,"jerk bound")
	print("%-9s min %.0f rpm ∆g %.3f..%.3f jerk %.2f m/s³ slip %.2f coast %.0fNm step %.0fNm crossing %.3f rise %.3f hits %d cut %d"%[name,min_rpm,trough,pull,max_jerk,max_slip,coast,max_change,zero,rise,hits,cutoff])
	check(balance<1.e-6,"torque residual")
	check(trough<-.01 and coast< -65. and pull>.012,"coast then drive")
	check(zero>=0. and zero<.25 and rise>.0 and rise<.55,"pedal response")
	check(max_jerk<38. and max_slip<.36,"no prolonged wheel hop")
	if shaft!=null:check(hits>=2 and hits<18,"flank changes")
	tick=-1
	call_deferred("_next")
	return false


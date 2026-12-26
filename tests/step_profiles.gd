extends "res://tests/technical.gd"
## Continuous approach from level gravel. Two cold fills, opposite
## directions, unfavourable contact phase, and a diagonal rock face.
var heights_m:=[.12,.16,.185,.205,.225,.24]
var programs:=[]
var cold:=0.
var tall:=0.
var direction:=1.
var cut:=0.
var head:=0.
var highest_torque:=0.
var assisted:=0.
var peak_rpm:=0.
var slow:=0.
var over:=0.
var records:=0
var max_g:=0.

func _initialize()->void:
	box(bank,Vector3(0,-1,0),Vector3(80,2,100))
	root.add_child(bank)
	root.add_child(car)
	car.terrain=func(_p:Vector3)->int:return Ground.GRAVEL
	for filling in [160.,240.]:
		for angle in [0.,19.]:
			for reverse in [false,true]:
				for h in heights_m:
					programs.append([filling,angle,reverse,h])
	call_deferred("_next")

func _next()->void:
	if step:step.queue_free()
	index+=1
	if index>=programs.size():
		print("step_profiles %d cases, %d failed"%[records,fails])
		quit(1 if fails else 0)
		return
	var p:Array=programs[index]
	tall=p[3]
	cold=p[0]
	cut=p[1]
	direction=-1. if p[2] else 1.
	step=StaticBody3D.new()
	step.set_meta(&"rock",true)
	var offset:=3.55+.101*sin(1.7*index)
	var normal:=Vector3.BACK*direction
	step.position=-normal*offset
	step.rotation.y=(PI if p[2] else 0.)+deg_to_rad(cut)
	box(step,Vector3(0,tall*.5,-13.),Vector3(26.,tall,26.))
	root.add_child(step)
	car.drive.mode=2
	car.drive.front_locked=true
	car.drive.rear_locked=true
	car.drive.auto_shift=false
	car.pressure=cold/240.
	car.recover(Transform3D(Basis.IDENTITY,Vector3.UP*.79))
	driver.reset()
	driver.crawl=true
	driver.pace=0
	ticks=0
	setback=0.
	head=0.
	peak_rpm=0.
	highest_torque=0.
	assisted=0.
	over=0.
	slow=0.
	max_g=0.

func verify(ok:bool,reason:String)->void:
	records+=1
	if not ok:
		fails+=1
		printerr("FAIL ",index," ",reason)

func _physics_process(dt:float)->bool:
	if index<0 or index>=programs.size():return false
	ticks+=1
	var t:=ticks*dt-1.
	if t<0.:
		driver.apply_pedals(car,dt,0.,0.)
		return false
	driver.apply_pedals(car,dt,1. if direction>0. else 0.,1. if direction<0. else 0.)
	var s:=-car.position.z*direction
	head=maxf(s,head)
	var v:=car.speed*direction*3.6
	if head>1.:
		setback=maxf(setback,head-s)
		over=maxf(over,v)
		max_g=maxf(max_g,absf(car.g_force.z))
		highest_torque=maxf(highest_torque,absf(car.drive.driveline_nm))
		assisted=maxf(assisted,car.drive.obstacle_load)
		if v<.25:slow+=dt
		peak_rpm=maxf(car.drive.rpm,peak_rpm)
	if s<6.3 and t<18. and slow<4.:return false
	print("profile %02d p%.0f angle%.0f dir%.0f step%.0f travel%.2f m recoil %.2f mm slow %.2f s peak %.2f km/h %.2fg %.2fkNm %.2f load %.0frpm"%[index,cold,cut,direction,1000.*tall,s,setback*1000.,slow,over,max_g,highest_torque*.001,assisted,peak_rpm])
	verify(is_finite(s) and car.basis.y.y>.9 and peak_rpm<2800.,"controlled attitude")
	verify(over<4.2 and max_g<.74,"bounded reaction")
	verify(s>=6.29 and car.position.y>.73+tall and setback<.036,"climb ledge")
	if tall<=.205 and cut==0. and cold==240.:
		verify(setback<.012,"small rebound dry reference")
	_next()
	return false


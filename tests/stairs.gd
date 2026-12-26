extends "res://tests/technical.gd"
## Approach a sharp edge at each preset and restart after braking against it.
var states:Array[String]=[]
var id:=""
var backward:=false
var restart:=false
var height:=0.
var peak_rpm:=0.
var peak_slip:=0.
var stuck:=0.
var stopped:=0.
var began_stop:=false
var low_speed:=0.
var top_speed:=0.
var peak_after:=0.
var edge:=0.
var gap:=0.
var max_g:=0.
var farthest:=0.
var recoil:=0.
var total_reverse:=0.
var most_help:=0.

func _initialize()->void:
	box(bank,Vector3(0,-1,0),Vector3(80,2,100))
	root.add_child(bank)
	root.add_child(car)
	car.terrain=func(p: Vector3) -> int:return Ground.GRAVEL
	for scenario in ["lip","step","risers","resume","back","stagger","rear","open","wall"]:
		for i in (2 if scenario in ["wall","open","rear","stagger"] else 5):states.append(scenario+str(i))
	if not OS.get_cmdline_user_args().is_empty():
		states.assign(OS.get_cmdline_user_args())
		verbose=true
	call_deferred("_next")

func _next()->void:
	if step:step.queue_free()
	index+=1
	if index>=states.size():
		print("stairs %d cases, %d failed"%[index,fails])
		quit(1 if fails else 0)
		return
	test=states[index]
	id=test.left(-1)
	height=.135 if id=="lip" else (.645 if id=="wall" else .205)
	ticks=0
	driver.reset()
	driver.pace=test.right(1).to_int()
	driver.crawl=true
	backward=id=="back"
	restart=id=="resume"
	car.drive.mode=2
	car.drive.front_locked=id not in ["open","rear"]
	car.drive.rear_locked=id!="open"
	car.drive.auto_shift=false
	step=StaticBody3D.new()
	step.set_meta(&"rock",true)
	edge=3.38
	if id in ["stagger","rear","open"]:
		for side in [-1.,1.]:
			box(step,Vector3(side*2.25,height*.5,-edge-.47*side-13.),Vector3(4.5,height,26.))
	else:
		for i in (3 if id=="risers" else 1):
			box(step,Vector3(0,height*(.5+i),-edge-i*3.45-13.),Vector3(9.,height,26.))
	if backward:step.rotation.y=PI
	root.add_child(step)
	car.recover(Transform3D(Basis.IDENTITY,Vector3.UP*.79))
	max_load=0.
	stopped=0.
	peak_rpm=0.
	stuck=0.
	peak_slip=0.
	began_stop=false
	low_speed=999.
	top_speed=0.
	peak_after=0.
	max_g=0.
	farthest=0.
	recoil=0.
	total_reverse=0.
	most_help=0.
	heights=0.
	gap=0.

func _physics_process(dt:float)->bool:
	if index<0 or index>=states.size():return false
	var dir:=-1. if backward else 1.
	var v:=car.speed*dir*3.6
	var dist:=-car.position.z*dir
	var target:=driver.target_speed(true)
	var t:=(ticks-110)*dt
	ticks+=1
	if t<0.:
		driver.apply_pedals(car,dt,0.,0.)
		return false
	var gas:=1.
	if restart and not began_stop and dist>1.58-.042*v:
		began_stop=true
		stopped=1.25
	if stopped>0.:
		stopped-=dt
		gas=0.
		if stopped>.1:gap=dist
		driver.apply_pedals(car,dt,0.,1.)
	elif id=="wall" and t>7.:
		driver.apply_pedals(car,dt,0.,1.)
	else:
		driver.apply_pedals(car,dt,0. if backward else gas,gas if backward else 0.)
	if v<.25 and gas>.5 and t>1.2:stuck+=dt
	farthest=maxf(farthest,dist)
	recoil=maxf(recoil,farthest-dist)
	if v<0.:total_reverse+=dt*-v/3.6
	most_help=maxf(most_help,driver.step_load)
	peak_rpm=maxf(peak_rpm,car.drive.rpm)
	heights=maxf(heights,car.position.y)
	max_g=maxf(max_g,absf(car.g_force.z))
	if dist>.7 and stopped<=0.:low_speed=minf(v,low_speed)
	top_speed=maxf(top_speed,v)
	if dist>2.3:peak_after=maxf(v,peak_after)
	for w in car.wheels:
		max_load=maxf(max_load,w.load_n)
		peak_slip=maxf(peak_slip,w.slide)
	if verbose and ticks%6==0 and driver.step_load>.002:
		print("%4.2f x%.3f h%.2f v%.2f rpm%d gas %.2f cl %.2f kN %.1f slip%.2f brake%.2f g%.2f help%.2f"%[t,dist,car.position.y,v,car.drive.rpm,car.throttle,car.drive.clutch,car.wheels[0].load_n*.001,car.wheels[0].slip,car.braking,car.g_force.z,driver.step_load])
	var required:=12.9 if id=="risers" else 6.05
	# Let both axles finish the stroke before testing final ride height.
	if t<minf(33.,required*3.6/target+7.5) and dist<required+target/3.6 and stuck<4. and (id!="wall" or t<8.):return false
	var ok:=dist>required and car.position.y>.74+height*(3. if id=="risers" else 1.) and stuck<2.5
	if restart:ok=ok and began_stop and gap>1.0
	if id=="wall":ok=dist<2.4 and peak_rpm<1600. and max_load<35000. and most_help<.003
	if test in ["risers0","step0","back0"]:ok=ok and recoil<.010 and max_g<.48 and top_speed<3.1
	print("%-10s x%5.2f h%.2f v%5.2f..%5.2f over %.2f stuck%4.2fs xstop%5.2f kN%5.1f g%.2f rpm%d heat %.1fkJ max/total reverse %.1f/%.1f mm help%.2f %s"%[test,dist,heights,low_speed,top_speed,peak_after-target,stuck,gap,max_load*.001,max_g,peak_rpm,car.drive.manual.energy_j*.001,recoil*1000.,total_reverse*1000.,most_help,"OK" if ok else "FAIL"])
	if not ok:fails+=1
	_next()
	return false

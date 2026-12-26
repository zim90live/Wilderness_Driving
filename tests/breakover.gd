extends SceneTree
## Differential hang-up, four-wheel pull, chassis grounding and winch rescue.
## All movement after the initial drop is supplied by pedals or the cable.
const Truck=preload("res://physics/truck.gd")
const Ground=preload("res://physics/ground.gd")
const Controls=preload("res://vehicle/driver.gd")
const Power=Truck.Drive
const TRIALS:=[
	["hang_2h",.321,.58,-1.5087,Power.REAR,7.],
	["hang_4h",.321,.58,-1.5087,Power.FOUR,7.],
	["hang_4l",.321,.58,-1.5087,Power.LOW,7.],
	["span",.422,.587,.0,Power.LOW,6.],
	["turtle",.548,.70,.0,Power.LOW,6.],
	["cable",.548,.70,.0,Power.LOW,29.],
	["clear",.224,.13,4.,Power.LOW,9.],
	["brush",.268,.22,4.,Power.LOW,9.],
	["scrape",.308,.47,4.,Power.LOW,9.],
	["skid",.361,.39,4.,Power.LOW,10.],
	["turn",.308,.47,4.,Power.LOW,9.]
]
var car:=Truck.new()
var driver:=Controls.new()
var floor_body:=StaticBody3D.new()
var stone:=StaticBody3D.new()
var obstacle:=CollisionShape3D.new()
var tick:=0
var index:=-1
var label:=""
var errors:=0
var checks:=0
var initial:=Vector3.ZERO
var begin:=0.
var wake:=false
var duration:=0.
var max_impact:=0.
var max_crush:=0.
var max_tension:=0.
var max_support:=0.
var max_guard:=0.
var energy:=0.
var slider:=0.
var vh:=0.
var top_speed:=0.
var peak_spin:=0.
var hanging:=0.
var bell:=0.
var load1:=0.
var load2:=0.
var body_load:=0.
var still_wheels:=4
var parts:={}
var debug:=""
func _initialize()->void:
	if OS.get_cmdline_user_args().size()>0:debug=OS.get_cmdline_user_args()[0]
	var base:=BoxShape3D.new()
	base.size=Vector3(42,1.,144)
	var node:=CollisionShape3D.new()
	node.position=Vector3.DOWN*.5
	node.shape=base
	floor_body.add_child(node)
	root.add_child(floor_body)
	stone.add_child(obstacle)
	stone.set_meta("rock",true)
	root.add_child(stone)
	car.terrain=func(_p:Vector3)->int:return Ground.ROAD
	root.add_child(car)
	call_deferred("begin_run")

func check(ok:bool,title:String)->void:
	checks+=1
	if not ok:
		errors+=1
		printerr("FAIL ",label," ",title)

func begin_run()->void:
	index+=1
	if index==TRIALS.size():
		print("breakover %d cases, %d failed"%[checks,errors])
		quit(1 if errors else 0)
		return
	var trial:Array=TRIALS[index]
	label=trial[0]
	var height:float=trial[1]
	var lip:float=trial[2]
	var z:float=trial[3]
	var mode:int=trial[4]
	duration=trial[5]
	var hull:=ConvexPolygonShape3D.new()
	var pts:=PackedVector3Array()
	for s:float in [-1.,1.]:
		for sign_z:float in [-1.,1.]:
			var x:=s*(.591 if label in ["span","turtle","cable"] else .148)
			var slope:=.287 if label in ["turtle","cable","span"] else .679
			pts.append(Vector3(x,height,sign_z*lip))
			pts.append(Vector3(x,height-.031,sign_z*(lip+slope*.26)))
			pts.append(Vector3(x,height*.51,sign_z*(lip+slope*.64)))
			pts.append(Vector3(x,-.15,sign_z*(lip+slope)))
	hull.points=pts
	hull.margin=.009
	obstacle.shape=hull
	var x0:=.382 if label=="turn" else .0
	initial=Vector3(x0,Truck.CG_HEIGHT+.088+(.0 if z>0 else height-(.25 if z<0 else .325)),z)
	car.recover(Transform3D(Basis.IDENTITY,initial))
	car.drive.mode=mode
	car.drive.rear_locked=mode==Power.LOW
	driver.reset()
	driver.crawl=true
	driver.pace=0 if mode!=Power.LOW else 2
	tick=0
	parts.clear()
	for key in ["max_impact","max_crush","max_tension","max_support","max_guard","energy","slider","vh","top_speed","peak_spin","hanging","bell","load1","load2","body_load"]:
		set(key,.0)
	still_wheels=4
	wake=true

func _physics_process(dt:float)->bool:
	if not wake:return false
	tick+=1
	var time:=tick*dt
	var roll:=time>=2.
	if tick==239:
		begin=car.position.z
		load1=car.axle.force.y
		load2=car.wheels[2].load_n+car.wheels[3].load_n
		body_load=car.chassis.force.y
		still_wheels=car.grounded
	if label=="cable" and tick==360:
		check(car.winch.attach(car.transform,Vector3(0.,.91,-18.)),"winch accepts tree")
	car.handbrake=not roll
	driver.apply_pedals(car,dt,1. if roll else 0.,0.)
	var a:=car.axle
	var b:=car.chassis
	if roll:
		max_support=maxf(max_support,a.load_n)
		max_crush=maxf(max_crush,a.depth)
		max_guard=maxf(max_guard,b.load_n)
		max_tension=maxf(max_tension,car.winch.pull)
		max_impact=maxf(max_impact,maxf(b.impact_speed,a.impact_speed))
		top_speed=maxf(top_speed,absf(car.speed))
		peak_spin=maxf(peak_spin,absf(car.wheels[2].spin))
		vh=maxf(vh,absf(car.linear_velocity.y))
		if b.section>=0:parts[car.chassis.parts[b.section]]=true
		energy+=a.scrape_power*dt
		slider+=b.scrape_power*dt
		if car.grounded<=2:hanging+=dt
		if a.load_n>=120.:bell+=dt
	if label==debug and tick%24==0:
		print("trace %.2f s %.3f m speed %.3f g%d bell %.0f guard %.0f rear %.1f pull %.0f pitch %.2f"%[time,begin-car.position.z,car.speed,car.grounded,a.load_n,b.load_n,car.wheels[3].spin,car.winch.pull,rad_to_deg(car.rotation.x)])
	if time<duration and begin-car.position.z<12.:return false
	wake=false
	var distance:=begin-car.position.z
	print("%-8s s%5.2f v%.2f vy%.2f tyres %d rear%.0f case%.0f body%.0f peak case%.0f guard%.0f drag %.1f/%.1f J hang%.2f scrape%.2f impact%.2f deflect%.1f mm spin%.1f pull%.0f %s"%[label,distance,top_speed,vh,still_wheels,load2,load1,body_load,max_support,max_guard,energy,slider,hanging,bell,max_impact,max_crush*1000.,peak_spin,max_tension,parts.keys()])
	check(car.position.is_finite() and car.basis.y.y>.91,"stable")
	check(vh<2.7 and max_crush<.029,"no launch or deep overlap")
	if label.begins_with("hang"):
		check(still_wheels==2 and load2<30. and load1>9200. and body_load<10.,"both rear tyres clear")
		check(max_support>9400. and max_guard<1500.,"axle support")
	match label:
		"hang_2h":
			check(distance<.035 and peak_spin>3.,"rear spins without progress")
			check(energy<10.,"static housing no work")
		"hang_4h","hang_4l":
			check(distance>3.8 and car.grounded==4,"front pulls free")
			check(energy>1600. and bell>1.5 and bell<3.1,"housing slides over lip")
		"span":
			check(still_wheels==4 and body_load>10000. and load2<6000.,"partial unloading")
			check(parts.has("Belly") and slider>300.,"tray drag")
		"turtle","cable":
			check(still_wheels==0 and absf(body_load-Truck.MASS*9.81)<135.,"chassis carries whole truck")
			if label=="turtle":
				check(distance<.04 and peak_spin>3. and slider<12.,"grounded without recovery")
			else:
				check(distance>8. and car.grounded==4,"line frees vehicle")
				check(max_tension>8000. and max_tension<=car.winch.RATED,"bounded rope tension")
				check(max_impact>.5 and max_guard>40000. and energy>1000.,"rocker and rear impacts")
		"clear":
			check(distance>8. and max_support<1. and max_guard<1.,"low ridge passes under vehicle")
		"brush":
			check(distance>8. and max_support>4200. and max_guard<100. and energy>500.,"only differential grazes")
		"scrape","skid":
			check(distance>8. and max_support>9500. and parts.has("BashPlate"),"lift and skirt support")
			check(energy>2700. and slider>400. and hanging>.6,"work and lift")
		"turn":
			check(distance>8. and max_support<100. and slider>450.,"placing rock off centre avoids differential")
	call_deferred("begin_run")
	return false

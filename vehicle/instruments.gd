extends "res://ui/ink.gd"
## A small, cockpit-only 2D viewport drawn on the dashboard display.
const Truck=preload("res://physics/truck.gd")
const Drive=preload("res://physics/powertrain.gd")
var car: Truck

func _ready() -> void:
	setup_type()
	size=Vector2(516,218)

func _draw() -> void:
	if car==null: return
	draw_rect(Rect2(Vector2.ZERO,size),Color("0a1317"))
	var d:=car.drive
	var gear:=("D" if d.auto_shift else "M")+str(d.gear) if d.gear>0 else ("R" if d.gear<0 else "N")
	write(Vector2(80,113),str(roundi(absf(car.indicated_speed)*3.6)),82,PAPER,num,.5,false)
	write(Vector2(80,155),"km/h",30,GRAY,num,.5,false)
	line(Vector2(163,17),Vector2(163,201),Color("536260"),3.)
	write(Vector2(228,65),gear,49,GOLD,num,.5,false)
	write(Vector2(228,122),Drive.MODES[d.mode],50,PAPER,num,.5,false)
	for j in 2:
		var active:=d.front_locked if j==0 else d.rear_locked
		var r:=Rect2(176+j*54,147,50,46)
		draw_rect(r,GOLD if active else Color("2c3a3f"))
		write(r.get_center()+Vector2(0,12),"F" if j==0 else "R",32,INK if active else GRAY,num,.5,false)
	line(Vector2(294,17),Vector2(294,201),Color("536260"),3.)
	var center:=Vector2(407,95)
	var roll:=clampf(car.rotation.z,-PI*.5,PI*.5)
	var climb:=car.rotation.x
	var radius:=74.
	draw_circle(center,radius,Color("5d4430"))
	var sky:=PackedVector2Array()
	var offset:=clampf(climb*1.83,-1.3,1.3)
	for i in 41:
		var theta:=lerpf(-PI-offset,offset,i/40.)+roll
		sky.append(center+Vector2.from_angle(theta)*radius)
	draw_colored_polygon(sky,Color("286479"))
	line(sky[0],sky[-1],PAPER,4.)
	draw_arc(center,radius,0,TAU,60,Color("627675"),4.,true)
	for side in [-1.,1.]:
		line(center+Vector2(side*18.,0.),center+Vector2(side*53.,0.),GOLD,6.)
	draw_circle(center,7.,GOLD)
	write(Vector2(405,208),"P%+02d°  R%+02d°"%[roundi(rad_to_deg(climb)),roundi(rad_to_deg(roll))],29,PAPER,num,.5,false)
	if car.water.flooded or d.manual.stalled:
		draw_rect(Rect2(6,156,150,46),RED)
		write(Vector2(81,189),"START" if d.manual.starter>0. else "STOP",34,INK,num,.5,false)

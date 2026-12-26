extends SceneTree
## Real-time simulation rendered through Godot MovieWriter; driver uses pedals only.
## Cameras change along the route. No externally animated transforms or music.
const MAIN=preload("res://main.tscn")
const Route=preload("res://world/route.gd")
const Ground=preload("res://physics/ground.gd")
var game
var pilot: Node
var time:=0.
var station:=0
var shot:=-1
var finished:=false

class Pilot extends Node:
	var step: Callable
	func _physics_process(dt: float) -> void:
		step.call(dt)

func _initialize() -> void:
	game=MAIN.instantiate()
	game.testing=true
	root.add_child(game)
	pilot=Pilot.new()
	pilot.step=_drive
	pilot.process_physics_priority=10
	root.add_child(pilot)

func _camera(id: int,mode: int,orbit: float,dist: float,show_ui: bool,tilt:=0.) -> void:
	if id==shot: return
	shot=id
	game.camera.mode=mode
	game.camera.reset()
	game.camera.orbit=orbit
	game.camera.tilt=tilt
	game.camera.distance=dist
	game.camera._return=300.
	game.hud.clean_view=not show_ui

func _drive(dt: float) -> void:
	time+=dt
	if finished: return
	var car=game.car
	var j: int=game.stage.nearest
	var speed: float=absf(car.speed)
	var distance: float=game.stage.distance
	if time<.87:
		_camera(0,0,0.,7.27,true)
		return
	game.driver.hold=false
	var p:=Vector2(car.position.x,car.position.z)
	var goal:=Route.POINTS[(j+int(3.0+speed*0.41))%Route.POINTS.size()]
	var delta:=goal-p
	var local:Vector3=car.basis.inverse()*Vector3(delta.x,0,delta.y)
	var angle:=atan(5.64*local.x/maxf(1.,delta.length_squared()))
	car.steering=clampf(angle*(1.+.015*speed*speed)/.593,-1.,1.)
	var a:=Route.POINTS[(j+9)%Route.POINTS.size()]
	var b:=Route.POINTS[(j+17)%Route.POINTS.size()]
	var bend:=absf((a-p).angle_to(b-a))
	var target:=clampf(12.7-bend*8.,4.6,12.7)
	if distance>140. and distance<205.:target=minf(target,8.35)
	if car.wheels[0].surface==Ground.MUD:target=minf(target,6.2)
	var command:float=(target-car.speed)*.42+.22-1.15*car.basis.z.y
	car.throttle=clampf(command,0.,1.)
	car.brake=clampf(-command*.62,0.,1.)
	if distance<42.:
		_camera(0,0,0.,7.27,true)
	elif distance<98.:
		_camera(1,1,0.,7.,false)
	elif distance<150.:
		_camera(2,0,-.27,7.61,true)
	elif distance<198.:
		_camera(3,0,.63,7.58,false,-.064)
		game.camera.orbit-=dt*.046
	elif distance<225.:
		_camera(4,3,0.,7.,false)
	elif distance<264.:
		_camera(5,0,-.45,6.90,true,-.091)
		game.hud.telemetry=true
	else:
		_camera(6,0,.47,7.26,false,-.05)
		game.camera.orbit+=dt*.05
		game.mixer.level=clampf((282.-distance)*.062,0.,.74)
		if distance>=282.:
			print("showcase complete %.2f s %.1f m"%[time,distance])
			finished=true
			pilot.queue_free()
			game.queue_free()
			quit()
	if int(time)%2==0 and int(time)!=station:
		station=int(time)
		print("t=%.1f station=%.1f kph=%.1f error=%.2f"%[time,distance,speed*3.6,game.stage.error])

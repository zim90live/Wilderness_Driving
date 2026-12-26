extends "res://tests/showcase.gd"
## One continuous driver's-eye descent. All shading and audio from the game.
const Rig=preload("res://vehicle/head_rig.gd")
var error:=.0
var slip:=.0
var outset:=0.
var displacement:=.0

func _initialize()->void:
	call_deferred("begin_descent")

func begin_descent()->void:
	super._initialize()
	game.jump(3)
	game.options[9]=2
	game.options[14]=Rig.NATURAL
	game.options[15]=65
	game._apply_settings()
	game.camera.mode=1
	game.camera.reset()
	game.hud.telemetry=false
	game.hud.clean_view=true
	game.camera.clean=true
	outset=Route.DISTANCES[game.stage.nearest]
	root.unfocusable=true
	if DisplayServer.get_name()!="headless":
		RenderingServer.frame_post_draw.connect(observe)

func observe()->void:
	if finished or time<.12:return
	var eye:Vector3=game.car.view_pose().affine_inverse()*game.camera.global_position
	displacement=maxf(displacement,(eye-Rig.EYE).length())

func _drive(dt:float)->void:
	if finished:return
	time+=dt
	var c=game.car
	var stage=game.stage
	var travel:float=stage.distance-outset
	var j:int=stage.nearest
	var speed:float=absf(c.speed)
	if time<.7:return
	game.driver.hold=false
	var p:=Vector2(c.position.x,c.position.z)
	var goal:=Route.POINTS[j+int(3.0+speed*.41)]
	var delta:=goal-p
	var local:Vector3=c.basis.inverse()*Vector3(delta.x,0,delta.y)
	var angle:=atan(5.64*local.x/maxf(1.,delta.length_squared()))
	c.steering=clampf(angle*(1.+.015*speed*speed)/.593,-1.,1.)
	var a:=Route.POINTS[j+9]
	var b:=Route.POINTS[j+17]
	var bend:=absf((a-p).angle_to(b-a))
	var target:=clampf(12.0-bend*7.8,5.2,12.0)
	target*=1.-smoothstep(29.2,32.5,time)
	var command:float=(target-c.speed)*.43+.18-1.15*c.basis.z.y
	c.throttle=clampf(command,0.,.83)
	c.brake=clampf(-command*.62,0.,1.)
	if time>32.5:
		c.throttle=0.
		c.brake=.48
	error=maxf(absf(stage.error),error)
	slip=maxf(absf(game.camera.motion.rotation.y),slip)
	if int(time)!=station and int(time)%3==0:
		station=int(time)
		print("t=%.1f km/h %.1f delta %.2f m offset %.2f steer %.3f"%( [time,c.speed*3.6,travel,stage.error,c.rack] ))
	if time>34.:
		print("cabin descent %.2f m error %.2f m peak gaze %.2f° travel %.2f mm"%[travel,error,rad_to_deg(slip)*.43,displacement*1000.])
		finished=true
		pilot.queue_free()
		game.queue_free()
		quit(0 if travel>162. and error<2.35 and displacement<.08 else 1)


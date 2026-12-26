extends SceneTree
## Capture the player vehicle moving under normal throttle from several locations.
const MAIN=preload("res://main.tscn")
const Route=preload("res://world/route.gd")
var game
var running:=false
var pilot:=false
class DriverStep extends Node:
	var callback:Callable
	func _physics_process(_dt:float) -> void:
		callback.call()
func _initialize() -> void:
	call_deferred("_start")

func _start() -> void:
	game=MAIN.instantiate()
	game.testing=true
	root.add_child(game)
	var steering:=DriverStep.new()
	steering.callback=_steer
	steering.process_physics_priority=10
	game.add_child(steering)
	var i:=0
	for k in [0,5,10,19,50]:
		game.jump(0 if k==0 else (1 if k<19 else (2 if k<50 else 4)))
		game.car.recover(game.map.gate_pose(k))
		game.camera.reset()
		if k==5:
			game.camera.orbit=.65
		if k==10:
			game.camera.orbit=-.55
		if k==50:
			game.camera.orbit=2.38
		if k==19:
			game.camera.mode=3
		else:
			game.camera.mode=0
		game.camera._return=20.
		running=false
		pilot=false
		for j in 30: await RenderingServer.frame_post_draw
		if k==0:
			root.get_texture().get_image().save_png("/tmp/wd-camp.png")
		var ev:=InputEventKey.new()
		ev.keycode=KEY_W
		ev.physical_keycode=KEY_W
		ev.pressed=true
		Input.parse_input_event(ev)
		running=true
		pilot=k!=0
		game.hud.clean_view=k!=0
		var start:Vector3 = game.car.position
		for j in 127:
			await RenderingServer.frame_post_draw
			if start.distance_to(game.car.position)>(24.0 if k==5 else 18.0): break
		ev.pressed=false
		Input.parse_input_event(ev)
		running=false
		root.get_texture().get_image().save_png("/tmp/wd-run%d.png"%i)
		print(k," ",game.car.position," ",game.car.speed," rpm ",game.car.drive.rpm)
		i+=1
	game.queue_free()
	for j in 10:await process_frame
	quit()

func _steer() -> void:
	if running and pilot:
		var p:=Vector2(game.car.position.x,game.car.position.z)
		var best:=1e9
		var index:=0
		for i in Route.POINTS.size():
			var d:=Route.POINTS[i].distance_squared_to(p)
			if d<best:
				index=i
				best=d
		var delta:=Route.POINTS[(index+5)%Route.POINTS.size()]-p
		var local:Vector3=game.car.basis.inverse()*Vector3(delta.x,0,delta.y)
		var angle := atan(2.0 * 2.82 * local.x / maxf(1.0,delta.length_squared()))
		game.car.steering = clampf(angle * (1.0+0.015*game.car.speed*game.car.speed)/0.593,-1.0,1.0)

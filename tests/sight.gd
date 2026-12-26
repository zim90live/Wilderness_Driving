extends "res://tests/charts.gd"
const Sight=preload("res://vehicle/sight.gd")
const Truck=preload("res://physics/truck.gd")
var checked:=0

func snap(id:int)->void:
	if not render:return
	for i in 5:await process_frame
	RenderingServer.force_draw(false,1./30.)
	root.get_texture().get_image().save_png("/tmp/wd-guide%d.png"%id)

func check(ok:bool,msg:String)->void:
	checked+=1
	super.check(ok,msg)

func _run()->void:
	render=DisplayServer.get_name()!="headless"
	if render:root.unfocusable=true
	game=MAIN.instantiate()
	game.testing=true
	root.add_child(game)
	var car:Truck=game.car
	var guide:Sight=game.camera.guide
	game.jump(5)
	await wait(75)
	check(not guide.visible,"guide hidden initially")
	await tap(KEY_C)
	await tap(KEY_N)
	await wait(12)
	check(game.camera.mode==4 and guide.visible and guide.pairs>60,"enter from cabin")
	await tap(KEY_N)
	await wait(12)
	check(game.camera.mode==1 and not guide.visible,"return to cabin")
	await tap(KEY_N)
	await tap(KEY_H)
	await wait(10)
	check(not guide.visible,"clean view")
	await tap(KEY_H)
	key(KEY_B)
	await wait(12)
	check(not guide.visible and not game.camera.aimed,"rear glance")
	key(KEY_B,false)
	for steer:float in [-.593,-.1,-.00001,.0,.21,.585]:
		for side:float in [-1.,1.]:
			for direction:float in [-1.,1.]:
				var k:=tan(steer)/Truck.BASE
				var turn:=atan2(Truck.BASE*k,1.+side*Truck.TRACK*k*.5) if direction>0. else 0.
				for s:float in [1.7,4.,6.9]:
					var delta:=(Sight.path(steer,side,s*direction+.05)-Sight.path(steer,side,s*direction-.05)).normalized()
					check(delta.angle_to(Vector3.FORWARD.rotated(Vector3.UP,turn+s*direction*k))<.0002,"Ackermann tangent")
	await tap(KEY_X)
	for reverse in [false,true]:
		game.jump(5)
		car.drive.mode=Truck.Drive.LOW
		await wait(68)
		var steering:=KEY_A if reverse else KEY_D
		var gas:=KEY_S if reverse else KEY_W
		key(steering)
		await wait(132)
		var inv:=car.global_transform.affine_inverse()
		var angle:=car.rack
		var forecast:=Sight.forecast(car,game.driver.target_speed(true),reverse)
		check(absf(angle)>.52,"large steering input")
		key(KEY_SHIFT)
		key(gas)
		await wait(84)
		check(guide.visible and guide.reversing==reverse and guide.pairs>45,"active tracks in gear")
		await snap(1 if reverse else 0)
		var highest:=.0
		var travel:=.0
		var n:=0
		for tick in 480:
			await physics_frame
			travel=absf(car.position.distance_to(inv.affine_inverse().origin))
			if travel>4.85:break
			if travel<1. or tick%10:continue
			for i in 2:
				var j:=i+2 if reverse else i
				var actual:=inv*(car.global_transform*car.wheels[j].mount)
				var best:=INF
				for x in range(0,620):
					var guide_p:=Sight.path(forecast.x,-1. if i==0 else 1.,(.001+.01*x)*(-1. if reverse else 1.),forecast.y)
					best=minf(best,Vector2(guide_p.x-actual.x,guide_p.z-actual.z).length())
				highest=maxf(highest,best)
				n+=1
		print("reverse ",reverse," distance %.2f m points %d turn %.3f error %.3f m"%[travel,n,angle,highest])
		check(n>=20 and highest<.15,"geometric corridor over 4.8m")
		key(steering,false)
		key(KEY_SHIFT,false)
		key(gas,false)
	game.jump(13)
	await wait(85)
	await snap(2)
	await tap(KEY_P)
	check(paused and game.replay.visible and not guide.visible,"hidden during replay")
	await tap(KEY_P)
	await wait(33)
	check(guide.visible and not paused,"restored after replay")
	await tap(KEY_C)
	await wait(16)
	check(game.camera.mode==0 and not guide.visible,"cycle back to exterior")
	game.queue_free()
	await wait(24)
	print("sight %d cases, %d failed"%[checked,failed])
	quit(1 if failed else 0)


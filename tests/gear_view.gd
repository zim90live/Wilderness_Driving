extends "res://tests/charts.gd"
const Truck=preload("res://physics/truck.gd")
const Film=preload("res://vehicle/history.gd")
const Links=preload("res://physics/links.gd")
const Player=preload("res://ui/replay.gd")
var checks:=0

func check(ok:bool,msg:String)->void:
	checks+=1
	super.check(ok,msg)

func snap(id:int)->void:
	if not render:return
	for i in 5:await process_frame
	RenderingServer.force_draw(false,1./30.)
	root.get_texture().get_image().save_png("/tmp/wd-mech%d.png"%id)

func _run()->void:
	render=DisplayServer.get_name()!="headless"
	if render:root.unfocusable=true
	game=MAIN.instantiate()
	game.testing=true
	root.add_child(game)
	game.jump(9)
	await wait(120)
	await tap(KEY_X)
	await tap(KEY_E)
	await tap(KEY_F)
	key(KEY_SHIFT)
	key(KEY_W)
	await wait(2314)
	key(KEY_W,false)
	key(KEY_SHIFT,false)
	var p:Player=game.replay
	var history:Film=game.history
	var c:Truck=game.car
	await tap(KEY_P)
	if p.playing:await tap(KEY_SPACE)
	var live:=c.global_transform
	var model:=p.ghost
	check(p.visible and paused and not p.playing,"opened inspection")
	var front:=0.
	var rear:=0.
	var at:=Film.WHEELS+Film.TRAVEL
	var d:=Film.STRIDE
	for i in history.count:
		var f:=history.frame(i)
		front=maxf(front,absf(f[at]-f[at+d]))
		rear=maxf(rear,absf(f[at+d*2]-f[at+d*3]))
	print("gear_view travel %.1f/%.1f mm"%[front*1000.,rear*1000.])
	check(minf(front,rear)>.11,"front and rear articulate")
	for id in [6,7,8]:
		await tap(KEY_6+id-6)
		await tap(KEY_I)
		var peak:=p.ago
		var w:=model.car.wheels
		var fq:=absf(w[0].travel-w[1].travel)
		var rq:=absf(w[2].travel-w[3].travel)
		var wanted:=maxf(front,rear) if id==6 else (front if id==7 else rear)
		var actual:=maxf(fq,rq) if id==6 else (fq if id==7 else rq)
		check(absf(wanted-actual)<.00002 and peak==p._peak,"peak for selected axle")
		check(p.view==id and model.inspecting and not model.coach[0].visible and model.ladder.visible==(id==6),"cutaway")
		check(model.housing.visible==(id!=7) and model.mounts[0].visible==(id!=8) and model.hubs[0].visible==(id!=8) and model.hubs[3].visible==(id!=7),"axle selection")
		check(not p.blades[0].visible and not p.rope.visible,"accessories hidden")
		await snap(id-6)
		if id==6:
			await tap(KEY_H)
			p.course=-1.27
			p.distance=5.57
			p.elevation=.69
			await snap(3)
			await tap(KEY_H)
		var worst:=0.
		for i in range(0,history.count,17):
			p.seek(float(i)+.387)
			var a:=model.hubs[2].position
			var b:=model.hubs[3].position
			worst=maxf(worst,absf(a.distance_to(b)-Truck.TRACK))
			worst=maxf(worst,model.housing.basis.x.distance_to((b-a).normalized()))
			for j in 2:
				var side:=float(j*2-1)
				var wheel:=w[j]
				var hub:=model.hubs[j].position
				var lower:=model.arms[j].transform*(Vector3.RIGHT*Links.IN_LOW.length())
				var upper:=model.upper[j].transform*(Vector3.RIGHT*Links.IN_HIGH.length())
				worst=maxf(worst,lower.distance_to(hub+wheel.link.pin(Links.LOWER,side)))
				worst=maxf(worst,upper.distance_to(hub+wheel.link.pin(Links.UPPER,side)))
				worst=maxf(worst,model.hubs[j].basis.x.distance_to(wheel.orientation().x))
		print("suspension ",id," peak ",peak," ticks ago max closure ",worst*1e6," μm")
		check(worst<.00002,"suspension interpolation")
	await tap(KEY_C)
	check(p.view==0 and not model.inspecting and not model.ladder.visible and model.coach[0].visible,"normal viewing")
	check(p.blades[0].visible and not p.rope.visible,"restore accessories")
	await snap(4)
	check(c.global_transform==live and not game.model.inspecting and game.model.ladder==null,"does not change live geometry")
	await tap(KEY_P)
	await wait(12)
	check(not paused and game.car.visible,"resumed")
	game.queue_free()
	await process_frame
	print("gear_view %d cases, %d failed"%[checks,failed])
	quit(1 if failed else 0)

extends "res://tests/launch_movie.gd"
## One continuous extraction. 4H, standard controls, captured at 30 fps.
const Log=preload("res://vehicle/recorder.gd")
const Replay=preload("res://ui/replay.gd")
const Truck=preload("res://physics/truck.gd")
func shot(angle:float,tilt:float,distance:float)->void:
	var cam=game.camera
	cam.reset()
	cam.mode=0
	cam.orbit=angle
	cam.tilt=tilt
	cam.distance=distance
	cam._return=100.

func _run()->void:
	game=Main.instantiate()
	game.testing=true
	root.add_child(game)
	game.jump(14)
	game.options[9]=2
	game._apply_settings()
	var c:Truck=game.car
	var p:Replay=game.replay
	var logbook:Log=game.recorder
	game.hud.telemetry=true
	shot(1.53,.148,6.71)
	await wait(42)
	key(KEY_W)
	await wait(36)
	key(KEY_W,false)
	expect(c.grounded==0 and c.underbody.region==6 and absf(c.speed)<.02,"no traction")
	await wait(23)
	game.hud.telemetry=false
	shot(2.55,.021,7.41)
	key(KEY_G)
	await wait(75)
	expect(c.winch.attached,"line out")
	for i in 76:
		game.camera.orbit=2.55-.92*smoothstep(0.,75.,i)
		await wait(1)
	key(KEY_W)
	var peak:=0.
	for i in 278:
		await wait(1)
		peak=maxf(peak,c.winch.pull)
		if game.stage.rescued:break
	key(KEY_W,false)
	key(KEY_G,false)
	key(KEY_S)
	await wait(52)
	key(KEY_S,false)
	expect(game.stage.rescued and c.grounded==4 and peak>8000.,"grounded")
	await wait(29)
	hit(KEY_K)
	# Keep desktop pointer motion from scrubbing the selected instant.
	game.menu.set_process_input(false)
	game.menu._trigger(104)
	var n:=0.
	var index:=0
	for i in logbook.count:
		var r:=logbook.ago(i)
		if r[Log.AXLE_KN]>n:
			n=r[Log.AXLE_KN]
			index=i
	game.menu.plots.cursor=index
	game.menu.queue_redraw()
	await wait(79)
	expect(paused and game.menu.plots.view==6 and n>2.,"axle plot")
	game.menu._trigger(88)
	p.set_process_input(false)
	p.course=1.545
	p.distance=6.95
	await wait(42)
	expect(p.visible and p.view==5 and absf(p.ghost.car.axle.load_n-n*1000.)<.5,"axle contact")
	var start:=p.ago
	p.seek(start+142.)
	p.rate=1
	p.playing=true
	await wait(271)
	p.playing=false
	expect(p.visible and p.ago<start,"slow motion")
	print("winch movie ",frame," frames, ",failed," failed")
	game.queue_free()
	quit(1 if failed else 0)


extends "res://tests/slow_motion.gd"
## A continuous crossing with playback controls. Movie Writer at 30 fps.
## Use -ss 8.0 on the exported AVI to begin at the approach.
var ok:=true
func photo(id:int)->void:
	if DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("/tmp/wd-linkage%d.png"%id)

func _run()->void:
	game=MAIN.instantiate()
	game.testing=true
	root.unfocusable=true
	root.add_child(game)
	game.jump(9)
	game.options[9]=2
	game._apply_settings()
	var cam=game.camera
	cam.mode=0
	cam.orbit=-1.08
	cam.tilt=.174
	cam.distance=7.01
	cam._return=100.
	game.hud.clean_view=true
	await wait(30)
	game.action(KEY_X)
	game.action(KEY_E)
	game.action(KEY_F)
	key(KEY_SHIFT,true)
	key(KEY_W,true)
	await wait(210)
	for i in 357:
		if i==0:print("start ",frame," on approach")
		cam.orbit=-1.08-.979*smoothstep(0.,350.,i)
		cam.tilt=.171-.21*smoothstep(0.,350.,i)
		if i==241:await photo(4)
		await wait(1)
	key(KEY_W,false)
	key(KEY_SHIFT,false)
	var p:Player=game.replay
	var live:Transform3D=game.car.global_transform
	p.open()
	print("replay ",frame," x ",live.origin.x)
	p.rate=1
	for view in [Player.GEAR,Player.FRONT,Player.BEAM]:
		p._action(KEY_6+view-Player.GEAR)
		p._action(KEY_I)
		var peak:=p.ago
		var origin:=p.course
		print("camera ",view," peak ",p.ago," at ",frame)
		p.seek(peak+96)
		p._action(KEY_SPACE)
		for i in 189:
			var delta:float=(smoothstep(0.,188.,i)-.5)*[.53,.25,.34][view-Player.GEAR]
			p.course=origin+delta
			if i==96:
				await photo(view-Player.GEAR)
				var w:=p.ghost.car.wheels
				var difference:=maxf(absf(w[0].travel-w[1].travel),absf(w[2].travel-w[3].travel))
				if view==Player.BEAM:difference=absf(w[2].travel-w[3].travel)
				print("travel %.1f mm at %d"%( [difference*1000,frame] ))
				if difference<.095:ok=false
			await wait(1)
	p._action(KEY_6)
	p._action(KEY_I)
	p._action(KEY_H)
	p.elevation=.62
	p.distance=5.85
	p.course=-.885
	p.rate=2
	p.seek(p.ago+181.)
	p._action(KEY_SPACE)
	for j in 184:
		var course:=-.885-.946*smoothstep(0.,184.,j)
		var elev:=.62-.34*smoothstep(85.,181.,j)
		if j==93:
			p._action(KEY_0)
			p.distance=6.49
			p.lens.fov=36.
		p.course=course
		p.elevation=elev
		if j==82:await photo(3)
		await wait(1)
	if not p.visible or live!=game.car.global_transform:ok=false
	p.close()
	print("live ",frame," x ",game.car.position.x)
	cam.orbit=-1.23
	cam.tilt=.126
	cam._return=10.
	key(KEY_SHIFT,true)
	key(KEY_W,true)
	await wait(111)
	key(KEY_W,false)
	key(KEY_SHIFT,false)
	print("suspension movie ",frame," frames ",ok)
	game.queue_free()
	quit(0 if ok else 1)


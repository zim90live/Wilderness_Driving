extends "res://tests/charts.gd"
## User path from the map through a live recovery and into a single
## contact tick selected from a four-tick telemetry window.
const Truck=preload("res://physics/truck.gd")
const Film=preload("res://vehicle/history.gd")
const Plots=preload("res://ui/plots.gd")
const Replay=preload("res://ui/replay.gd")
var count:=0

func check(ok:bool,msg:String)->void:
	count+=1
	super.check(ok,msg)

func snap(id:int)->void:
	if not render:return
	for i in 5:await process_frame
	RenderingServer.force_draw(false,1./30.)
	root.get_texture().get_image().save_png("/tmp/wd-skid%d.png"%id)

func _run()->void:
	render=DisplayServer.get_name()!="headless"
	if render:root.unfocusable=true
	game=MAIN.instantiate()
	game.testing=true
	root.add_child(game)
	var c:Truck=game.car
	var p:Replay=game.replay
	var h:Film=game.history
	var logbook:Log=game.recorder
	var plots:Plots=game.menu.plots
	await wait(36)
	await tap(KEY_ESCAPE)
	await tap(KEY_UP)
	await snap(0)
	check(game.menu.tab==0 and game.menu.selection==14,"last course")
	await tap(KEY_ENTER)
	await wait(185)
	check(not paused and game.stage.location==14 and game.hud.telemetry,"select rescue")
	check(c.grounded==0 and absf(c.underbody.load_n-21091.)<300. and c.underbody.region==6,"balanced on belly")
	check(c.underbody.noise<.01 and c.underbody.knock<.01,"no static scrape")
	await snap(1)
	await tap(KEY_TAB)
	check(not game.hud.telemetry,"hide telemetry")
	key(KEY_G)
	await wait(603)
	check(c.winch.attached and c.winch.pull>6800.,"winch holds tension in default mode")
	await snap(2)
	key(KEY_W)
	var peak:=0.
	var strongest:=0.
	var scrape:=0.
	var knock:=0.
	for i in 1300:
		await physics_frame
		peak=maxf(peak,c.winch.pull)
		strongest=maxf(strongest,c.axle.load_n)
		scrape=maxf(scrape,c.underbody.noise)
		knock=maxf(knock,c.underbody.knock)
		if game.stage.rescued:break
	key(KEY_W,false)
	key(KEY_G,false)
	key(KEY_S)
	await wait(79)
	key(KEY_S,false)
	check(game.stage.rescued and c.grounded==4 and not c.winch.attached,"4H recovery")
	print("x %.2f peak %.1fkN axle %.1fkN dissipated %.2fkJ scrape %.2f knock %.3f"%[c.position.x,peak*.001,strongest*.001,c.underbody.work_j*.001,scrape,knock])
	check(c.underbody.work_j>1000. and scrape>.22,"work and sound")
	await snap(3)
	await tap(KEY_K)
	for i in Plots.MODES.size()-Plots.UNDERBODY:await tap(KEY_DOWN)
	check(paused and plots.view==Plots.UNDERBODY,"7th strip chart")
	game.menu._trigger(81)
	game.menu._trigger(104)
	check(plots.view==Plots.UNDERBODY and game.menu.tab==3,"contact button")
	check(Log.COLUMNS.size()>=144 and Log.PEAK_TICKS==127,"CSV schema")
	var offbeat:=0.
	var index:=-1
	var largest:=0.
	var region:=0
	for i in logbook.count:
		var row:=logbook.ago(i)
		var tick:=h.chart_tick(i)
		var best:=0.
		for j in 4:
			var f:=h.frame(tick+j)
			best=maxf(best,f[Film.BODY_N]+f[Film.AXLE_N])
		var f:=h.frame(tick+int(row[Log.PEAK_TICKS]))
		var n:=(row[Log.BODY_KN]+row[Log.AXLE_KN])*1000.
		check(absf(n-best)<.12,"force peak sample %d"%i)
		check(absf(f[Film.BODY_N]+f[Film.AXLE_N]-best)<.12 and int(f[Film.REGION])==int(row[Log.REGION]),"synchronous channels")
		check(absf(f[Film.WORK_J]-row[Log.SCRAPE_WORK]*1000.)<.06 and row[Log.GROUNDED]==f[Film.ON_GROUND],"work & wheels")
		check(absf(f[Film.CONTACT_W]-(row[Log.BODY_POWER]+row[Log.AXLE_POWER])*1000.)<.13,"instantaneous work rate")
		check(row[Log.CONTACT_X]==f[Film.CONTACT_X] and row[Log.CONTACT_Y]==f[Film.CONTACT_Y] and row[Log.CONTACT_Z]==f[Film.CONTACT_Z],"world position")
		if n>offbeat and row[Log.PEAK_TICKS]>0.:
			offbeat=n
			index=i
			region=int(row[Log.REGION])
		largest=maxf(largest,best)
	print("charts ",logbook.count," maxima ",largest," N, non-edge ",offbeat," N from region ",region," at ",index)
	check(offbeat>18000. and index>=0,"subsample peak")
	plots.cursor=maxi(0,index)
	game.menu.queue_redraw()
	await snap(4)
	var row:=logbook.ago(plots.cursor)
	var live:=c.global_transform
	await tap(KEY_P)
	check(p.visible and not p.playing and p.view==Replay.SKID,"open underbody")
	if not p.visible:
		quit(1)
		return
	check(p.ago==h.chart_tick(index)+row[Log.PEAK_TICKS],"peak offset preserved")
	check(absf(p.ghost.car.underbody.load_n-offbeat)<.12,"ghost peak")
	await snap(5)
	await tap(KEY_K)
	check(game.menu.tab==3 and plots.cursor==index,"round trip")
	await tap(KEY_P)
	await tap(KEY_I)
	check(absf(p.ghost.car.underbody.load_n-largest)<.12,"contact peak key")
	await snap(6)
	for mode in [Replay.GEAR,Replay.FRONT,Replay.BEAM,0]:
		await tap(KEY_C)
		check(p.view==mode and p.ghost.inspecting==(mode!=0),"cycle through suspension to full")
	await tap(KEY_3)
	check(p.view==3,"rear wheel")
	await tap(KEY_5)
	check(p.view==5,"underbody shortcut")
	await tap(KEY_END)
	check(p.ghost.car.underbody.region==0,"unloaded")
	await snap(7)
	await tap(KEY_P)
	await tap(KEY_K)
	check(not paused and live.origin.distance_to(c.position)<.35,"live body not moved by playback")
	await tap(KEY_R)
	await wait(120)
	check(c.underbody.work_j<2. and c.underbody.region==6 and not game.stage.rescued,"recovery clears energy")
	game.queue_free()
	await wait(25)
	print("skid_view %d cases, %d failed"%[count,failed])
	quit(1 if failed else 0)


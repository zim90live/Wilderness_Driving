extends "res://tests/charts.gd"
## Drive both sides of the gap with the actual pedal processor, then
## disconnect the front prop shaft. CSV channels and plots are from play.
const Truck=preload("res://physics/truck.gd")
const Plots=preload("res://ui/plots.gd")
var checks:=0

func snap(id:int)->void:
	if not render:return
	for i in 5:await process_frame
	RenderingServer.force_draw(false,1./30.)
	root.get_texture().get_image().save_png("/tmp/wd-trim%d.png"%id)

func check(ok:bool,msg:String)->void:
	checks+=1
	super.check(ok,msg)

func _run()->void:
	render=DisplayServer.get_name()!="headless"
	if render:root.unfocusable=true
	game=MAIN.instantiate()
	game.testing=true
	root.add_child(game)
	game.jump(5)
	await wait(95)
	var c:Truck=game.car
	var plots:Plots=game.menu.plots
	var logbook:Log=game.recorder
	await tap(KEY_M)
	key(KEY_W)
	for i in 590:
		await physics_frame
		if c.speed>7.:break
	check(c.speed>6.9 and c.drive.gear==1 and c.drive.mode==1,"cruise in high first")
	key(KEY_W,false)
	await wait(169)
	key(KEY_Z)
	key(KEY_W)
	await wait(145)
	key(KEY_W,false)
	await wait(103)
	key(KEY_W)
	await wait(102)
	key(KEY_Z,false)
	key(KEY_W,false)
	await wait(66)
	await tap(KEY_K)
	for i in Plots.MODES.size()-Plots.SHAFT:await tap(KEY_DOWN)
	check(paused and plots.view==Plots.SHAFT,"transmission page")
	game.menu._trigger(81)
	game.menu._trigger(105)
	check(plots.view==Plots.SHAFT and game.menu.tab==3,"page click")
	check(logbook.ago(0).size()==Log.COLUMNS.size() and Log.TEETH+1==144,"column count")
	var positive:=0
	var negative:=0
	var gap:=0
	var at:=0
	var largest:=0.
	var trim:=0.
	var prev:=0.
	var next:=0.
	for i in range(logbook.count-1,-1,-1):
		var r:=logbook.ago(i)
		var f:=r[Log.FRONT_NM]
		var b:=r[Log.REAR_NM]
		if f>100. and b>100.:positive+=1
		if f< -50. and b< -50.:negative+=1
		if r[Log.V]>10. and (f==0. or b==0.):gap+=1
		if absf(r[Log.ENGINE_TRIM])>trim:
			trim=absf(r[Log.ENGINE_TRIM])
			at=i
		var stored:=.5*Truck.Drive.Shaft.RATE*(deg_to_rad(r[Log.FRONT_WIND])**2+deg_to_rad(r[Log.REAR_WIND])**2)
		check(absf(r[Log.STORED]-stored)<.002 and r[Log.STORED]>=0.,"strain energy")
		check(r[Log.SHAFT_LOSS]>=prev and r[Log.TEETH]>=next,"monotone heat & events")
		check(r[Log.FRONT_TOOTH]==signf(f) and r[Log.REAR_TOOTH]==signf(b),"face vs torque")
		check(absf(r[Log.FRONT_PACE]-.5*(r[Log.SPIN]+r[Log.SPIN+1]))<.001,"carrier RPM")
		prev=r[Log.SHAFT_LOSS]
		next=r[Log.TEETH]
		largest=maxf(largest,stored)
	print("4H drive ",positive," coast ",negative," gaps ",gap," peak energy ",largest," J trim ",trim," Nm flanks ",next)
	check(positive>55 and negative>30 and gap>0,"torque signs")
	check(peak_ok(largest) and trim>5. and next>=8.,"wind-up and torque shaping")
	plots.cursor=at
	game.menu.queue_redraw()
	await snap(0)
	await tap(KEY_P)
	check(game.replay.visible and game.replay.ago==game.history.chart_tick(at),"drive sample tick")
	await tap(KEY_K)
	await tap(KEY_K)
	check(not paused,"return to driving")
	game.jump(5)
	await wait(80)
	await tap(KEY_X)
	await tap(KEY_X)
	await wait(50)
	check(c.drive.mode==0,"2H")
	key(KEY_W)
	await wait(341)
	key(KEY_W,false)
	await wait(35)
	await tap(KEY_K)
	var free:=logbook.ago(0)
	var rear:=.0
	for i in mini(logbook.count,71):
		var r:=logbook.ago(i)
		check(r[Log.FRONT_NM]==0. and r[Log.FRONT_ANGLE]==0. and r[Log.FRONT_WIND]==0.,"2H no front power")
		rear=maxf(rear,r[Log.REAR_NM])
	print("2H speed ",free[Log.V]," front rpm ",free[Log.FRONT_PACE]," rear peak Nm ",rear)
	check(free[Log.FRONT_PACE]>48. and rear>1200.,"front wheels still rolling")
	plots.cursor=24
	game.menu.queue_redraw()
	await snap(1)
	await tap(KEY_K)
	key(KEY_S)
	await wait(80)
	check(absf(c.drive.torque_trim)<.01,"foot brake overrides trim")
	key(KEY_S,false)
	game.queue_free()
	await wait(24)
	print("shaft_view %d cases, %d failed"%[checks,failed])
	quit(1 if failed else 0)

func peak_ok(n:float)->bool:return n>8. and is_finite(n)


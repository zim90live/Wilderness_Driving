extends "res://tests/charts.gd"
## Reproduce induction, in-game measurement, cursor review and cold reset.
const Truck=preload("res://physics/truck.gd")
const Film=preload("res://vehicle/history.gd")
const Plots=preload("res://ui/plots.gd")
var checks:=0

func check(ok:bool,msg:String)->void:
	checks+=1
	super.check(ok,msg)

func snap(id:int)->void:
	if not render:return
	for i in 6:await process_frame
	RenderingServer.force_draw(false,1./30.)
	root.get_texture().get_image().save_png("/tmp/wd-rubber%d.png"%id)

func _run()->void:
	render=DisplayServer.get_name()!="headless"
	if render:root.unfocusable=true
	game=MAIN.instantiate()
	game.testing=true
	root.add_child(game)
	game.jump(5)
	var c:Truck=game.car
	var plots:Plots=game.menu.plots
	var logbook:Log=game.recorder
	var history:Film=game.history
	await wait(100)
	await tap(KEY_X)
	await tap(KEY_X)
	check(c.drive.mode==0,"rear drive")
	game.options[5]=0
	game._apply_settings()
	game.hud.telemetry=true
	key(KEY_W)
	for i in 1180:
		await physics_frame
		if c.speed>21.5:break
	check(c.speed>21.,"straight launch")
	key(KEY_W,false)
	key(KEY_S)
	for i in 620:
		await physics_frame
		if c.speed<.3:break
	key(KEY_S,false)
	await wait(180)
	check(absf(c.speed)<.25 and c.wheels[2].rubber.tread>24.5,"stop and tread heating")
	await snap(0)
	await tap(KEY_K)
	await tap(KEY_DOWN)
	check(paused and game.menu.tab==3 and plots.view==Plots.TYRES,"keyboard review")
	game.menu._trigger(81)
	game.menu._trigger(106)
	check(plots.view==Plots.TYRES and Plots.PAGES[plots.view]==106,"mouse review")
	var best:=.0
	var selected:=0
	var last:=logbook.ago(0)
	check(last.size()==176 and Log.TYRE_WORK+4==Log.COLUMNS.size(),"all tyre channels")
	var largest:=0.
	var error:=0.
	var wheel:=0
	var prev:PackedFloat32Array
	for i in range(logbook.count-1,-1,-1):
		var r:=logbook.ago(i)
		var f:=history.frame(history.chart_tick(i))
		for j in 4:
			var at:=Film.WHEELS+Film.STRIDE*j
			error=maxf(error,absf(f[at+Film.SURFACE_TEMP]-r[Log.TREAD+j]))
			error=maxf(error,absf(f[at+Film.HOT_KPA]-r[Log.RUNNING_KPA+j]))
			if r[Log.SLIDING_HEAT+j]>best:
				best=r[Log.SLIDING_HEAT+j]
				selected=i
				wheel=j
			largest=maxf(largest,r[Log.TREAD+j])
			if not prev.is_empty() and prev[Log.TYRE_WORK+j]>r[Log.TYRE_WORK+j]:check(false,"monotone heat")
			var p:float=(r[Log.KPA]+101.325)*(r[Log.LINER+j]+273.15)/297.15-101.325
			error=maxf(error,absf(r[Log.RUNNING_KPA+j]-p))
		prev=r
	print("tyre_view %.3fs heat %.2f kW peak %.3f C kPa %.3f/%.3f history error %.7f"%[last[Log.T],best,largest,last[Log.RUNNING_KPA],last[Log.RUNNING_KPA+2],error])
	check(best>8. and selected>35 and largest>26.,"slide retained")
	check(error<.001,"sample alignment and pressure")
	plots.cursor=selected
	game.menu.queue_redraw()
	await snap(1)
	var now:=logbook.ago(selected)
	var live:=c.wheels[wheel].rubber.tread
	await tap(KEY_P)
	await tap(KEY_1+wheel)
	var p=game.replay
	check(p.visible and not p.playing and p.view==wheel+1 and p.ago==history.chart_tick(selected),"tyre replay opening")
	if p.visible:
		for i in 4:
			var h=p.ghost.car.wheels[i].rubber
			check(absf(h.tread-now[Log.TREAD+i])<.01,"tread")
			check(absf(h.body-now[Log.CARCASS+i])<.01,"carcass")
			check(absf(h.liner-now[Log.LINER+i])<.01,"liner")
			check(absf(h.kpa-now[Log.RUNNING_KPA+i])<.01,"actual pressure")
			check(absf(h.sliding_kw-now[Log.SLIDING_HEAT+i])<.01,"slip heat")
			check(absf(h.rolling_kw-now[Log.FLEX_HEAT+i])<.01,"flex heat")
		p.distance=1.34
		p.course=-1.81 if wheel%2==0 else 1.81
		await snap(2)
		p.seek(0.)
		check(c.wheels[wheel].rubber.tread==live,"live isolated")
		await tap(KEY_K)
	await tap(KEY_K)
	game.options[1]=160
	game._apply_settings()
	check(c.wheels[wheel].rubber.kpa>=160. and c.wheels[wheel].rubber.tread>24.1,"fill preserves heat")
	game.jump(5)
	await wait(15)
	var h=c.wheels[wheel].rubber
	check(absf(h.kpa-160.)<.01 and h.tread<24.1,"reset preserves cold pressure")
	game.queue_free()
	await process_frame
	print("tyre_view %d cases, %d failed"%[checks,failed])
	quit(1 if failed else 0)


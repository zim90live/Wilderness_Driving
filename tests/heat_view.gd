extends "res://tests/charts.gd"
## Trigger a real stop on the instrumented lane. Check the 30 Hz chart
## against the 120 Hz disconnected replay, including individual materials.
const Truck=preload("res://physics/truck.gd")
const Film=preload("res://vehicle/history.gd")
const Sable=preload("res://vehicle/sable.gd")
var checks:=0

func check(ok:bool,msg:String)->void:
	checks+=1
	super.check(ok,msg)

func snap(id:int)->void:
	if not render:return
	for i in 5:await process_frame
	RenderingServer.force_draw(false,1./30.)
	root.get_texture().get_image().save_png("/tmp/wd-heat%d.png"%id)

func _run()->void:
	render=DisplayServer.get_name()!="headless"
	if render:root.unfocusable=true
	game=MAIN.instantiate()
	game.testing=true
	root.add_child(game)
	game.jump(5)
	var c:Truck=game.car
	var model:Sable=game.model
	var logbook:Log=game.recorder
	var h:Film=game.history
	await wait(108)
	var tracks:=[]
	for i in 4:
		var rotor:=model.hubs[i].get_child(0).get_child(-1) as Node3D
		var m:=rotor.find_children("*","MeshInstance3D",true,false)[0] as MeshInstance3D
		for j in m.mesh.get_surface_count():
			if m.mesh.surface_get_material(j).resource_name=="BrakeTrack":
				tracks.append(m.get_active_material(j))
				check(tracks[-1]==model._tracks[i],"machined face override")
		check(absf(rotor.scale.y*c.wheels[0].disc.radius-c.wheels[i].disc.radius)<.0001,"rendered radius")
		check(absf(model.carriers[i].basis.y.length()-rotor.scale.y)<.0001,"caliper matches")
	check(tracks.size()==4 and tracks[0]!=tracks[1],"separate per wheel state")
	game.options[11]=2
	game._apply_settings()
	key(KEY_W)
	for i in 1180:
		await physics_frame
		if c.speed>=22.25:break
	check(c.speed>22.,"reached dry benchmark speed in rain")
	key(KEY_W,false)
	key(KEY_S)
	for i in 600:
		await physics_frame
		if c.speed<.15:break
	key(KEY_S,false)
	await wait(110)
	check(c.speed<.25,"stopped")
	await tap(KEY_K)
	check(paused and game.menu.tab==3,"K review")
	if not paused:
		quit(1)
		return
	for i in game.menu.plots.MODES.size()-4:await tap(KEY_DOWN)
	check(game.menu.plots.view==4,"wrap from driving to brakes")
	game.menu._trigger(81)
	game.menu._trigger(102)
	check(game.menu.tab==3 and game.menu.plots.view==4,"brakes button")
	var peak:=0.
	var index:=0
	var wet:=0.
	for i in logbook.count:
		var row:=logbook.ago(i)
		wet=maxf(wet,row[Log.FILM])
		if row[Log.HEAT]>peak:
			peak=row[Log.HEAT]
			index=i
	var last:=logbook.ago(0)
	check(last.size()==Log.COLUMNS.size() and Log.BRAKE_WORK+4==104,"column count")
	check(last[Log.ROTOR]>80. and last[Log.CORE]>26. and last[Log.BRAKE_WORK]>80.,"thermal channels")
	check(wet>8. and last[Log.FILM]<1.5,"rain and wiping")
	check(peak>50. and index>30,"front left heating power")
	print("chart t %.2fs wet %.2f%% peak %.2fkW final %.2f°C work %.2fkJ"%[last[Log.T],wet,peak,last[Log.ROTOR],last[Log.BRAKE_WORK]])
	game.menu.plots.cursor=index
	game.menu.queue_redraw()
	await snap(0)
	var row:=logbook.ago(index)
	var live:=c.wheels[0].disc.surface
	await tap(KEY_P)
	await tap(KEY_1)
	var p=game.replay
	check(p.visible and not p.playing and p.view==1 and p.ago==h.chart_tick(index),"cursor sync")
	if not p.visible:
		quit(1)
		return
	for j in 4:
		var d=p.ghost.car.wheels[j].disc
		check(absf(d.surface-row[Log.ROTOR+j])<.02,"temperature")
		check(absf(d.film*100.-row[Log.FILM+j])<.01,"surface water")
		check(absf(d.capacity*100.-row[Log.BRAKE_CAP+j])<.01,"braking capacity")
		check(absf(d.power_kw-row[Log.HEAT+j])<.01,"power")
		check(absf(p.ghost._tracks[j].get_shader_parameter("surface_c")-d.surface)<.001,"shader temperature")
	p.distance=1.27
	p.course=-1.81
	await snap(1)
	# Camber changes with travel, including a single sub-frame of braking.
	# Compare the caliper and disc in the non-spinning wheel plane.
	var mount:Basis=p.ghost.car.wheels[0].orientation().transposed()
	var upright:Basis=mount*p.ghost.carriers[0].basis
	var rotor_basis:Basis=mount*p.ghost.hubs[0].basis
	await tap(KEY_LEFT)
	mount=p.ghost.car.wheels[0].orientation().transposed()
	var carrier:Basis=mount*p.ghost.carriers[0].basis
	var changed:Basis=mount*p.ghost.hubs[0].basis
	check((upright.y+Vector3.UP).length()<.0001 and (carrier.y-upright.y).length()<.0001 and (changed.y-rotor_basis.y).length()>.03,"caliper fixed to the upright while the disc rotates")
	p.seek(0.)
	var newest:=h.frame(0)[Film.WHEELS+Film.TEMP]
	print("track °C replay %.6f last sample %.6f physics %.6f"%( [p.ghost.car.wheels[0].disc.surface,newest,live] ))
	check(absf(p.ghost.car.wheels[0].disc.surface-newest)<.001,"seek to latest sample")
	check(c.wheels[0].disc.surface==live,"live state unchanged")
	await tap(KEY_K)
	await tap(KEY_K)
	check(not paused,"resumed")
	for w in c.wheels:w.disc.surface=406.
	await snap(2)
	game.jump(0)
	await wait(12)
	check(c.wheels[0].disc.surface<25. and c.wheels[0].disc.film<.01,"reset")
	game.queue_free()
	await wait(30)
	print("heat_view %d cases, %d failed"%[checks,failed])
	quit(1 if failed else 0)

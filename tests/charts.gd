extends SceneTree
const MAIN=preload("res://main.tscn")
const Log=preload("res://vehicle/recorder.gd")
var game
var failed:=0
var render:=false
func _initialize() -> void:
	call_deferred("_run")

func key(code: Key,down:=true) -> void:
	var ev:=InputEventKey.new()
	ev.physical_keycode=code
	ev.keycode=code
	ev.pressed=down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func tap(code: Key) -> void:
	key(code)
	key(code,false)
	await process_frame

func wait(n: int) -> void:
	for i in n: await physics_frame

func check(ok: bool,msg: String) -> void:
	if not ok:
		printerr("FAIL ",msg)
		failed+=1

func snap(id: int) -> void:
	if not render: return
	for i in 6: await process_frame
	RenderingServer.force_draw(false,1./30.)
	root.get_texture().get_image().save_png("/tmp/wd-chart%d.png"%id)

func _run() -> void:
	render=DisplayServer.get_name()!="headless"
	game=MAIN.instantiate()
	game.testing=true
	root.add_child(game)
	game.jump(9)
	await wait(100)
	await tap(KEY_X)
	await tap(KEY_E)
	await tap(KEY_F)
	key(KEY_SHIFT)
	key(KEY_W)
	await wait(2510)
	key(KEY_W,false)
	key(KEY_SHIFT,false)
	var logbook:Log=game.recorder
	var value:int=logbook.count
	await tap(KEY_K)
	check(paused and game.menu.tab==3,"review shortcut")
	if not paused:
		quit(1)
		return
	var now:=logbook.ago(0)
	check(now.size()==Log.COLUMNS.size() and now[Log.MODE]==2. and now[Log.REAR_LOCK]==1.,"channel indices")
	check(value==logbook.count,"pause stops samples")
	game.menu.plots.cursor=93
	await snap(0)
	await tap(KEY_UP)
	check(game.menu.plots.view==1,"wheel charts")
	await snap(1)
	await tap(KEY_ENTER)
	check(game.menu.plots.window==0,"time range")
	await tap(KEY_RIGHT)
	check(game.menu.plots.cursor==90,"move cursor")
	await tap(KEY_K)
	check(not paused,"resume")
	await wait(1250)
	check(logbook.count==Log.CAPACITY,"ring capacity")
	var first:=logbook.ago(Log.CAPACITY-1)
	var last:=logbook.ago(0)
	check(absf(last[Log.T]-first[Log.T]-899./30.)<.0001,"clock and wraparound")
	var filename:="/tmp/wd-telemetry.csv"
	check(logbook.export_csv(filename)==OK,"CSV write")
	var f:=FileAccess.open(filename,FileAccess.READ)
	var header:=f.get_csv_line()
	check(header==PackedStringArray(Log.COLUMNS),"CSV header")
	for i in Log.CAPACITY:
		var row:=f.get_csv_line()
		var recorded:=logbook.ago(Log.CAPACITY-1-i)
		check(row.size()==Log.COLUMNS.size(),"CSV width")
		for index in [Log.T,Log.V,Log.RPM,Log.LOAD,Log.TRAVEL+2,Log.SLIP+3,Log.VERT,Log.YAW,Log.BETA,Log.ESC_ON,Log.BRAKING+1,Log.ROTOR,Log.CORE+1,Log.BRAKE_CAP+2,Log.FILM,Log.HEAT+1,Log.BRAKE_WORK+3]:
			check(absf(recorded[index]-row[index].to_float())<.0001,"CSV sample")
		for index in range(Log.WHEEL_COMMAND,Log.TRAIL_R+1):
			check(absf(recorded[index]-row[index].to_float())<.0001,"steering CSV")
		check(row[Log.MODE]=="4L","CSV transfer mode")
	print("CSV ",Log.CAPACITY," rows x ",header.size()," fields, ",first[Log.T]," to ",last[Log.T]," s")
	f.close()
	game.jump(0)
	check(logbook.count==0,"new run clears previous history")
	await _stability()
	game.queue_free()
	await wait(30)
	print("charts failures ",failed)
	quit(1 if failed else 0)

func _stability()->void:
	var d=game.car.drive
	for mode in [2,3,0,1]:
		game.adjust(5,1)
		check(game.options[5]==mode and d.aids==(mode>0) and d.traction_enabled==(mode in [1,3]) and d.stability_enabled==(mode==1),"assist bundle")
	game.jump(5)
	d.mode=d.FOUR
	d.front_locked=false
	d.rear_locked=false
	game.options[11]=2
	game._apply_settings()
	await wait(94)
	key(KEY_W)
	for i in 1200:
		await physics_frame
		if game.car.speed>22.2: break
	key(KEY_W,false)
	key(KEY_D)
	await wait(67)
	key(KEY_D,false)
	await wait(12)
	key(KEY_A)
	await wait(74)
	key(KEY_A,false)
	await wait(182)
	await tap(KEY_K)
	await tap(KEY_UP)
	check(game.menu.plots.view==2,"stability charts")
	var logbook:Log=game.recorder
	var max_torque:=0.
	var index:=0
	for i in mini(150,logbook.count):
		var row:=logbook.ago(i)
		if row[Log.ESC_ON]<.5: continue
		for j in 4:
			if row[Log.BRAKING+j]>max_torque:
				index=i
				max_torque=row[Log.BRAKING+j]
	check(max_torque>120.,"individual brake command captured")
	var selected:=logbook.ago(index)
	check(selected[Log.ESC_ENABLED] and selected[Log.MODE]==1 and not selected[Log.REAR_LOCK] and not selected[Log.FRONT_LOCK],"stock stability exercise")
	game.menu.plots.cursor=index
	game.menu.queue_redraw()
	print("ESC peak commanded brake ",max_torque," Nm ",index," samples ago")
	await snap(2)
	await tap(KEY_K)

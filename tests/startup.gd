extends SceneTree
## Exercise the release entry point, from the first canvas to throttle.
## Avoid preloading main.tscn, so timings include resource reads.
var failed:=0
var steps:=0
var phases:=[]
var capture:=false

func check(ok:bool,note:String)->void:
	steps+=1
	if not ok:
		failed+=1
		printerr("FAIL ",note)

func _initialize()->void:
	call_deferred("_test")

func _key(key:Key,down:bool)->void:
	var e:=InputEventKey.new()
	e.keycode=key
	e.physical_keycode=key
	e.pressed=down
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func _test()->void:
	var layer=load("res://boot.tscn").instantiate()
	var page=layer.get_node("Screen")
	var args:=OS.get_cmdline_user_args()
	var day:=int(args[0]) if args.size()>0 else 0
	page.testing=true
	page.tone=day
	capture=DisplayServer.get_name()!="headless"
	if capture:root.unfocusable=true
	check(ProjectSettings.get_setting("application/run/main_scene")=="res://boot.tscn","release entry")
	page.advanced.connect(func(n:int):phases.append(n))
	root.add_child(layer)
	current_scene=layer
	var previous:=-1
	var clock:=0
	for i in 180:
		await process_frame
		if not is_instance_valid(layer):break
		if page.stage!=previous:
			previous=page.stage
			clock=0
		clock+=1
		if clock==1:
			check(not page.failed and page.photo!=null,"valid cover")
			if previous==2:
				check(paused,"world paused for first GPU draw")
				_key(KEY_K,true)
				_key(KEY_K,false)
				check(not page.car_scene.menu.visible,"skip commands under cover")
			if capture:
				RenderingServer.force_draw(false,1./30.)
				root.get_texture().get_image().save_png("/tmp/wd-launch%d_%d.png"%[day,previous])
	check(phases==[0,1,2,3],"load order")
	check(not is_instance_valid(layer),"overlay released")
	if not is_instance_valid(current_scene) or current_scene==layer:
		quit(1)
		return
	var g=current_scene
	check(not paused and g.driver.hold and g.camera==root.get_camera_3d(),"ready")
	check(g.testing and g.car.grounded>2,"loaded and settled")
	_key(KEY_ESCAPE,true)
	_key(KEY_ESCAPE,false)
	check(paused and g.menu.visible,"can open menu")
	_key(KEY_ESCAPE,true)
	_key(KEY_ESCAPE,false)
	check(not paused and g.hud.visible,"can resume")
	_key(KEY_W,true)
	for i in 264:await physics_frame
	_key(KEY_W,false)
	check(g.car.speed>2. and not g.driver.hold,"drive after loading")
	print("start speed ",g.car.speed," m/s")
	current_scene=null
	g.queue_free()
	for j in 16:await process_frame
	print("startup %d cases, %d failed"%[steps,failed])
	quit(1 if failed else 0)

extends "res://ui/ink.gd"
## A light first scene keeps the driver informed during blocking scene-tree
## construction and GPU shader creation. No timer or input needed to start.
const WORLD:="res://main.tscn"
const LABELS:=["读取车辆与地形","布置松岭林区","准备光照与阴影","准备就绪"]
var stage:=0
var car_scene:Node
var testing:=false
var photo:Texture2D
var failed:=false
var requested:=false
var tone:=-1
signal advanced(to:int)

func _ready()->void:
	setup_type()
	if tone<0:
		tone=0
		var cfg:=ConfigFile.new()
		if not testing and cfg.load("user://sable.cfg")==OK:
			var option=cfg.get_value("options","8",0)
			if option is int:tone=clampi(option,0,2)
	photo=load("res://assets/launch/light%d.png"%tone)
	_start.call_deferred()

func _mark(index:int)->void:
	stage=index
	advanced.emit(index)
	queue_redraw()
	print("Wilderness  ",LABELS[stage],"  ",Time.get_ticks_msec()," ms")

func _failure()->void:
	failed=true
	requested=false
	queue_redraw()
	push_error("无法载入 "+WORLD)

func _start()->void:
	if requested:return
	failed=false
	requested=true
	_mark(0)
	var tree:=get_tree()
	await tree.process_frame
	# In this project the threaded GDScript/GLB preload path kept refs
	# alive after exit. Present the cover, then load between frames.
	await tree.process_frame
	var scene:=ResourceLoader.load(WORLD,"PackedScene") as PackedScene
	if not scene:
		_failure()
		return
	_mark(1)
	# Let the renderer present each label before the expensive operation.
	await tree.process_frame
	await tree.process_frame
	var game=scene.instantiate()
	if not game:
		_failure()
		return
	car_scene=game
	game.testing=testing
	tree.paused=true
	tree.root.add_child(game)
	game.menu.set_process_input(false)
	game.replay.set_process_input(false)
	tree.current_scene=game
	game.camera._process(0.)
	_mark(2)
	for i in 4:await tree.process_frame
	_mark(3)
	game.menu.set_process_input(true)
	game.replay.set_process_input(true)
	tree.paused=false
	if not testing and DisplayServer.get_name()!="headless" and not get_window().has_focus():
		game.menu.open()
	var layer:=get_parent()
	var reveal:=create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	reveal.tween_property(self,"modulate:a",0.,.30).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	await reveal.finished
	layer.queue_free()

func _input(event:InputEvent)->void:
	if stage==3:return
	if event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton:
		get_viewport().set_input_as_handled()
		if not failed or not event.is_pressed():return
		if event is InputEventKey and event.physical_keycode==KEY_ESCAPE:
			get_tree().quit()
		else:_start()

func _draw()->void:
	draw_rect(Rect2(Vector2.ZERO,size),INK)
	if photo:
		var ratio:=minf(photo.get_width()/size.x,photo.get_height()/size.y)
		var region:=Rect2((photo.get_size()-size*ratio)*.5,size*ratio)
		draw_texture_rect_region(photo,Rect2(Vector2.ZERO,size),region)
	# Use canvas geometry so the same photograph can serve wide and tall
	# windows without baking any text into the image.
	var w:=size.x
	var h:=size.y
	var tint:=Color("081412")
	var points:=PackedVector2Array([Vector2.ZERO,Vector2(w*.70,0),Vector2(w*.54,h),Vector2(0,h)])
	draw_polygon(points,PackedColorArray([Color(tint,.86),Color(tint,.0),Color(tint,0.),Color(tint,.91)]))
	draw_polygon(PackedVector2Array([Vector2(0,h*.58),Vector2(w,h*.58),size,Vector2(0,h)]),
		PackedColorArray([Color(tint,0.),Color(tint,0.),Color(tint,.79),Color(tint,.77)]))
	var left:=roundf(w*.068)
	var top:=roundf(h*.095)
	var main:=Vector2(left,roundf(h*.47))
	var accent:=Color("ffbb62")
	var c:=Color("faf5e9")
	var base:=Vector2(left,top)
	var crest:=PackedVector2Array([base+Vector2(0,32),base+Vector2(20,0),base+Vector2(39,32)])
	draw_polyline(crest,c,5.,true)
	draw_polyline(PackedVector2Array([base+Vector2(35,24),base+Vector2(45,9),base+Vector2(59,32)]),c,5.,true)
	draw_circle(base+Vector2(34,4),5.,accent)
	write(base+Vector2(81,27),"S A B L E     /     4 × 4",21,c,num,0.,false)
	write(Vector2(w-left,top+27),"松岭林区     /     "+["白天","日落","夜间"][tone],18,c,face,1.)
	line(main-Vector2(0,126),main+Vector2(64,-126),accent,5.)
	write(main,"荒野驾驶",94,c,face,0.,false)
	write(main+Vector2(4,54),"W I L D E R N E S S      D R I V I N G",24,c,num,0.,false)
	var foot:=Vector2(left,h-top-12)
	if failed:
		write(foot,"装载失败    ·    按回车重试，Esc 退出",21,RED)
		return
	write(foot,LABELS[stage],21,PAPER)
	var length:=w-left*2.
	var loaded:=[.17,.46,.73,1.][stage] as float
	line(foot+Vector2(0,31),foot+Vector2(length,31),Color(PAPER,.29),3.)
	line(foot+Vector2(0,31),foot+Vector2(length*loaded,31),accent,4.)
	write(foot+Vector2(length,0),"%02d    /    04"%(stage+1),18,c,mono,1.,false)

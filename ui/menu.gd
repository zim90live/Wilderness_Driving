extends "res://ui/ink.gd"
const Stage = preload("res://world/stage.gd")
const Terrain = preload("res://world/terrain.gd")
const Route = preload("res://world/route.gd")
const Plots=preload("res://ui/plots.gd")
const PadPanel=preload("res://ui/pad_panel.gd")
const TABS := ["路线地图","调校与设置","操作说明","试车回看","操控校准"]
var controller:=PadPanel.new()
var plots:=Plots.new()
const SUB := ["2.28 km  ·  17 个检查点","通过浅滩，进入林间泥路","攀越乱石与交叉轴路段","从鹰嘴弯沿碎石山路下行","湿泥过渡至砂砾长弯","直线加速与制动测距","测试左右悬架的独立行程","测试连续起伏与回弹","挑战 44.5% 坡度","低速攀越三级交错台阶","左侧柏油、右侧湿泥，比较差速锁","比较高低胎压，练习绞盘脱困","沿标杆穿越湖面，注意两侧深水","看高度牌选线，尽量减少车底刮擦","从四轮悬空开始，练习用绞盘脱困"]
const SETTINGS := ["键盘转向响应","冷态胎压","弹簧刚度","压缩阻尼","回弹阻尼","电子辅助","手柄振动","跟车距离","时间","画面质量","音量","天气与路况","鼠标左键驾驶","转向模式","驾驶位视线","驾驶位垂直视角","恢复默认调校"]
const NOTE := ["改变按下转向键后方向盘转动的速度。","24 °C 时的胎压。行驶升温后，四轮胎压会变化。","刚度提高会减小车身俯仰和侧倾。","压缩阻尼影响车轮遇到凸起时的冲击。","回弹太慢会让车轮来不及落回地面。","全开包括 ABS 防抱死、牵引力和车身稳定辅助。","感受打滑、悬架冲击和托底刮擦。","在车外用滚轮调跟车距离，车内用滚轮调视角。","夜间自动打开前灯，按 L 可单独开关。","低档降低阴影精度并关闭多重采样。","调整发动机、传动和地面反馈的总音量。","湿地制动距离更长，驾驶位可按 V 切换雨刷。","按 U 切换。左键拖动，松开回中。","调整自动回正、路面反馈和高速转角限制。","选择驾驶员头部的缓冲和转弯时的视线方向。","改变能看到的上下范围。车内可直接滚动鼠标滚轮。","重置本页选项，保留个人最佳成绩。"]
const CONTROLS := [
	["加速 / 前进","W  /  ↑","RT"],["刹车 / 停稳松开再按倒车","S  /  ↓","LT"],["转向","A   D  /  ←   →","左摇杆"],
	["手刹","空格","A"],["低速辅助 / 下坡限速","按住 Shift","LB"],["切换 2H / 4H / 4L","X","X"],
	["后轴锁 / 前轴锁","E  /  F","十字键 ← / →"],["自动 / 手动","M","L3"],["减挡 / 升挡","[   ]","十字键 ↓ / ↑"],
	["视角 / 向后看","C  /  按住 B","Y  /  RB"],["环视 / 缩放","右键拖动 / 滚轮","右摇杆"],["前灯 / 车顶灯 / 雨刷","L  /  J  /  V","R3  /  —  /  自动"],
	["安全复位","R","B"],["轮荷与滑移遥测","Tab","View"],["隐藏界面 / 全屏","H  /  F11","—"],["暂停 / 地图","Esc","Start"],
	["停车切换手动离合","T","LB + L3"],["踩下离合 / 熄火启动","Shift  /  I","LB  /  L3"]
]
var game: Node
var stage: Stage
var tab := 0
var selection := 0
var hover := -1
var hits := {}
var _map: ColorRect
var _map_origin := Vector2.ZERO
var _map_size := 630.0
var _map_mat := ShaderMaterial.new()

func _ready() -> void:
	setup_type()
	process_mode=Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=MOUSE_FILTER_IGNORE
	_map=ColorRect.new()
	_map.mouse_filter=MOUSE_FILTER_IGNORE
	_map_mat.shader=preload("res://ui/map.gdshader")
	_map_mat.set_shader_parameter("terrain",ImageTexture.create_from_image(Terrain.HEIGHT))
	_map_mat.set_shader_parameter("width_m",608.0)
	_map_mat.set_shader_parameter("mini",false)
	_map.material=_map_mat
	_map.show_behind_parent=true
	add_child(_map)
	hide()

func open() -> void:
	game.driver.quiet()
	tab=0
	selection=stage.location
	hover=-1
	game.hud.hide()
	get_tree().paused=true
	show()
	_layout()

func close() -> void:
	controller.clear()
	hide()
	game.hud.show()
	get_tree().paused=false
	game.save_settings()

func _layout() -> void:
	_map_origin=Vector2(size.x*.5-648,size.y*.5-288)
	_map.position=_map_origin
	_map.size=Vector2.ONE*_map_size
	_map.visible=tab==0
	queue_redraw()

func _notification(what: int) -> void:
	if what==NOTIFICATION_RESIZED and _map!=null:
		_layout()

func _switch(i: int) -> void:
	controller.clear()
	tab=posmod(i,TABS.size())
	if tab==3: plots.review()
	selection=stage.location if tab==0 else 0
	hover=-1
	_layout()

func _process(dt:float)->void:
	if visible and tab==4:
		controller.tick(game.driver,dt)
		queue_redraw()

func _trigger(index: int,dir: int=1) -> void:
	if index==100:
		close()
	elif index in [101,102,103,104,105,106] and tab==3:
		plots.handle(index)
	elif index>=90:
		_switch(index-90)
	elif index==88:
		game.replay.open()
	elif index>80 and tab==3:
		plots.handle(index)
	elif index==80:
		game.save_settings()
		game.get_tree().quit()
	elif index<0:
		return
	elif tab==0:
		game.jump(index)
		close()
	elif tab==1:
		var value: String = game.get_option(index)
		selection=index
		game.adjust(index,dir)
		if value!=game.get_option(index):
			game.hud.notice(SETTINGS[index]+"    "+game.get_option(index))
	elif tab==4:
		selection=index
		controller.select(index,dir,game.driver)
	queue_redraw()

func _input(event: InputEvent) -> void:
	if game.replay.visible: return
	var kb: bool = event is InputEventKey and event.pressed
	var pad: bool = event is InputEventJoypadButton and event.pressed
	var key: int = event.physical_keycode if kb else -1
	var btn: int = event.button_index if pad else -1
	if visible and tab==4 and controller.meter.phase!=PadPanel.Meter.IDLE:
		get_viewport().set_input_as_handled()
		if event.is_echo():return
		if key==KEY_ESCAPE or btn in [JOY_BUTTON_B,JOY_BUTTON_START]:
			_trigger(PadPanel.RESET)
		elif key in [KEY_ENTER,KEY_KP_ENTER] or btn==JOY_BUTTON_A:
			_trigger(PadPanel.CALIBRATE)
		elif event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
			if hits.has(100) and hits[100].has_point(get_local_mouse_position()):
				_trigger(PadPanel.RESET)
				return
			for idx in [PadPanel.CALIBRATE,PadPanel.RESET]:
				if hits.has(idx) and hits[idx].has_point(get_local_mouse_position()):_trigger(idx)
		return
	if (key==KEY_P or (visible and tab==3 and btn==JOY_BUTTON_Y)) and not event.is_echo():
		get_viewport().set_input_as_handled()
		game.replay.open()
		return
	if key==KEY_K and not event.is_echo():
		if visible and tab==3:
			close()
		else:
			if not visible: open()
			_switch(3)
		get_viewport().set_input_as_handled()
		return
	if (key==KEY_ESCAPE or btn==JOY_BUTTON_START) and not event.is_echo():
		if visible: close()
		else: open()
		get_viewport().set_input_as_handled()
		return
	if not visible:
		return
	get_viewport().set_input_as_handled()
	if event is InputEventMouseMotion or event is InputEventMouseButton:
		var point := get_local_mouse_position()
		if tab==3 and plots.scrub(point): queue_redraw()
		var item := -1
		for id in hits:
			if hits[id].has_point(point):
				item=id
		if hover!=item:
			hover=item
			if item>=0 and item<80: selection=item
			queue_redraw()
		if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT and item>=0:
			var dir := -1 if tab in [1,4] and item<80 and point.x<hits[item].get_center().x else 1
			_trigger(item,dir)
		return
	if not (kb or pad):
		return
	if btn==JOY_BUTTON_B:
		close()
	elif key==KEY_TAB or key==KEY_E or btn==JOY_BUTTON_RIGHT_SHOULDER:
		_switch(tab+1)
	elif key==KEY_Q or btn==JOY_BUTTON_LEFT_SHOULDER:
		_switch(tab-1)
	elif tab==4:
		var count:=PadPanel.LABELS.size()
		if key==KEY_X or btn==JOY_BUTTON_X:
			_trigger(PadPanel.CALIBRATE)
		elif key in [KEY_UP,KEY_DOWN] or btn in [JOY_BUTTON_DPAD_UP,JOY_BUTTON_DPAD_DOWN]:
			controller.clear()
			var step:=-1 if key==KEY_UP or btn==JOY_BUTTON_DPAD_UP else 1
			selection=posmod(selection+step,count)
		elif key in [KEY_ENTER,KEY_KP_ENTER] or btn==JOY_BUTTON_A:
			if not event.is_echo():_trigger(selection)
		elif selection<PadPanel.CALIBRATE:
			if key==KEY_LEFT or btn==JOY_BUTTON_DPAD_LEFT:_trigger(selection,-1)
			if key==KEY_RIGHT or btn==JOY_BUTTON_DPAD_RIGHT:_trigger(selection,1)
		hover=-1
		queue_redraw()
	elif tab==3:
		if key in [KEY_UP,KEY_W,KEY_DOWN,KEY_S] or btn in [JOY_BUTTON_DPAD_UP,JOY_BUTTON_DPAD_DOWN]:
			var step:=1 if key in [KEY_UP,KEY_W] or btn==JOY_BUTTON_DPAD_UP else -1
			plots.view=posmod(plots.view+step,Plots.MODES.size())
		elif key in [KEY_ENTER,KEY_KP_ENTER] or btn==JOY_BUTTON_A:
			plots.window=(plots.window+1)%3
		elif key in [KEY_A,KEY_LEFT] or btn==JOY_BUTTON_DPAD_LEFT:
			plots.cursor+=3
		elif key in [KEY_D,KEY_RIGHT] or btn==JOY_BUTTON_DPAD_RIGHT:
			plots.cursor=maxi(0,plots.cursor-3)
		hover=-1
		queue_redraw()
	elif tab!=2:
		var count := Stage.LAB.size() if tab==0 else SETTINGS.size()
		if key in [KEY_UP,KEY_W] or btn==JOY_BUTTON_DPAD_UP:
			selection=posmod(selection-1,count)
		elif key in [KEY_DOWN,KEY_S] or btn==JOY_BUTTON_DPAD_DOWN:
			selection=posmod(selection+1,count)
		elif key in [KEY_ENTER,KEY_KP_ENTER] or btn==JOY_BUTTON_A:
			_trigger(selection)
		elif key in [KEY_LEFT,KEY_A] or btn==JOY_BUTTON_DPAD_LEFT:
			if tab==1: _trigger(selection,-1)
			else: _switch(tab-1)
		elif key in [KEY_RIGHT,KEY_D] or btn==JOY_BUTTON_DPAD_RIGHT:
			if tab==1: _trigger(selection,1)
			else: _switch(tab+1)
		hover=-1
		queue_redraw()

func _point(p: Vector2) -> Vector2:
	return _map_origin+Vector2.ONE*_map_size*.5+p*(_map_size/608.)

func _place(i: int) -> Vector2:
	var k: int = Stage.PLACES[i]
	return Route.POINTS[Route.KNOTS[k]] if k>=0 else Vector2(Stage.LANES[-k-1].x,Stage.LANES[-k-1].y)

func _draw() -> void:
	if not visible:
		return
	hits.clear()
	var o := Vector2(size.x*.5-648,size.y*.5-396)
	# Keep the contour layer behind the route without darkening the map itself.
	if tab==0:
		draw_rect(Rect2(0,0,size.x,_map_origin.y),INK)
		draw_rect(Rect2(0,_map_origin.y,_map_origin.x,_map_size),INK)
		draw_rect(Rect2(_map_origin.x+_map_size,_map_origin.y,size.x-_map_origin.x-_map_size,_map_size),INK)
		draw_rect(Rect2(0,_map_origin.y+_map_size,size.x,size.y-_map_origin.y-_map_size),INK)
	else:
		draw_rect(Rect2(Vector2.ZERO,size),INK)
	write(o+Vector2(0,44),"荒野驾驶",35,PAPER)
	write(o+Vector2(172,41),"WILDERNESS   /   16",17,GOLD,num)
	for j in TABS.size():
		var p:=o+Vector2(363+j*143,0)
		hits[90+j]=Rect2(p,Vector2(142,66))
		write(p+Vector2(71,42),TABS[j],20,GOLD if j==tab or hover==90+j else PAPER,null,.5)
		if tab==j: line(p+Vector2(15,63),p+Vector2(127,63),GOLD,3.)
	hits[100]=Rect2(o+Vector2(1096,2),Vector2(200,58))
	draw_rect(hits[100],GOLD if hover!=100 else PAPER)
	var measuring:=tab==4 and controller.meter.phase!=PadPanel.Meter.IDLE
	write(o+Vector2(1196,39),"取消校准   Esc" if measuring else "继续驾驶   Esc",19,INK,null,.5,false)
	line(o+Vector2(0,66),o+Vector2(1296,66))
	match tab:
		0: _routes(o)
		1: _tuning(o)
		2: _help(o)
		3: plots.draw(self,o)
		4: controller.draw(self,o,game.driver,selection,hits)
	line(o+Vector2(0,764),o+Vector2(1296,764))
	var tip:="Q / E   切换页面        ↑ ↓   选择        ← →   调节        Enter   确认        K   试车回看        P   慢动作回放"
	if tab==3: tip="鼠标或 ← →   查阅时刻        ↑ ↓   切换图表        Enter   时间范围        P / 手柄 Y   回放此刻        K   继续驾驶"
	if tab==4:tip="Q / E   切换页面        ↑ ↓   选择        ← →   调节        X   校准手柄        Enter / A   确认        Esc / B   返回"
	if measuring:tip="Enter / A   确认        Esc / B   放弃本次校准"
	write(o+Vector2(0,797),tip,17,GRAY)
	if measuring:return
	hits[80]=Rect2(o+Vector2(1143,771),Vector2(153,43))
	write(o+Vector2(1294,797),"退出游戏",17,RED if hover==80 else GRAY,null,1.)

func _routes(o: Vector2) -> void:
	var path:=PackedVector2Array()
	for i in range(0,Route.POINTS.size(),2):
		path.append(_point(Route.POINTS[i]))
	path.append(path[0])
	draw_polyline(path,INK,8,true)
	draw_polyline(path,PAPER,3,true)
	for i in Stage.GATES.size():
		var point:=_point(Route.POINTS[Route.KNOTS[Stage.GATES[i]]])
		draw_circle(point,5.4,INK)
		draw_circle(point,3.4,GOLD if i==stage.next else PAPER)
	for lane: Vector3 in Stage.LANES:
		line(_point(Vector2(lane.x,lane.y)),_point(Vector2(lane.z,lane.y)),GOLD if Stage.PLACES[selection]<0 and lane==Stage.LANES[-Stage.PLACES[selection]-1] else GRAY,3)
	var marker:=_point(_place(selection))
	draw_circle(marker,18,Color(GOLD,.25))
	draw_circle(marker,10,INK)
	draw_circle(marker,7,GOLD)
	var car_pos := _point(Vector2(stage.car.position.x,stage.car.position.z))
	var dir := -stage.car.rotation.y
	var points := PackedVector2Array()
	for a: Vector2 in [Vector2(0,-14),Vector2(9,10),Vector2(0,6),Vector2(-9,10)]:
		points.append(car_pos+a.rotated(dir))
	draw_colored_polygon(points,RED)
	points.append(points[0])
	draw_polyline(points,INK,1.6,true)
	write(_map_origin+Vector2(22,35),"N ↑    /    松岭林区",17,PAPER)
	write(_map_origin+Vector2(603,601),"100 m",14,PAPER,mono,1.)
	line(_map_origin+Vector2(499,609),_map_origin+Vector2(603,609),PAPER,2)
	var p := o+Vector2(682,108)
	write(p+Vector2(0,29),"选择出发点",26)
	write(p+Vector2(611,28),"最佳   "+(Stage.clock(stage.best) if stage.best>0 else "--:--.--"),16,GOLD,mono,1.)
	for i in Stage.LAB.size():
		var a := p+Vector2(0,49+i*34)
		hits[i]=Rect2(a,Vector2(612,33))
		if i==selection: draw_rect(hits[i],Color("2b3d39"))
		write(a+Vector2(16,25),"%02d"%(i+1),16,GOLD,mono)
		write(a+Vector2(71,25),Stage.LAB[i],18,PAPER if i!=selection else GOLD)
		write(a+Vector2(229,25),SUB[i],16,GRAY)
		if selection==i: write(a+Vector2(588,26),"→",20,GOLD,null,1.)
		line(a+Vector2(0,33),a+Vector2(612,33),GOLD if i==4 else Color("475652"))
	write(p+Vector2(0,584),"选择出发点会重新开始驾驶。",17,PAPER)
	write(p+Vector2(0,616),"从营地起步，按序通过所有路标且不复位，才能刷新纪录。",16,GRAY)

func _tuning(o: Vector2) -> void:
	for i in SETTINGS.size():
		var a:=o+Vector2(0,91+i*38)
		hits[i]=Rect2(a,Vector2(728,37))
		if selection==i: draw_rect(hits[i],Color("283c38"))
		write(a+Vector2(55,28),SETTINGS[i],19,GOLD if i==selection else PAPER)
		if i<game.options.size():
			write(a+Vector2(530,28),game.get_option(i),18,PAPER,null,.5)
			write(a+Vector2(23,30),"‹",25,GOLD,num)
			write(a+Vector2(699,30),"›",25,GOLD,num)
		line(a+Vector2(0,37),a+Vector2(728,37))
	var q := o+Vector2(796,136)
	write(q,"SABLE    /    4×4",34,GOLD,num)
	write(q+Vector2(0,50),SETTINGS[selection],26)
	write(q+Vector2(0,91),NOTE[selection],17,GRAY)
	line(q+Vector2(0,134),q+Vector2(498,134))
	write(q+Vector2(0,183),"调校建议",21)
	var hints:=["左键按下的位置就是中点。","横向拖动控制方向，向左或向右推满。","选择转向和踏板后，上推加速，下拉制动。","右键仍可环视。按键接管后重新拖动。"] if selection==12 else ["每次只改一项，便于比较。","在搓板路观察轮胎能否及时贴回地面。","在交叉轴路段比较差速锁开关的表现。","按 Tab 可查看每个车轮的实时数据。"]
	if selection==13:hints=["标准模式松手自动回中，适合键盘。","路面反馈模式在停车时保持方向，行驶时回正。","直接转向额外取消高速转角限制，建议用摇杆。","按 K 选转向页，可以查看回正力矩与路面冲击。"]
	if selection==14:hints=["固定视点跟随车身，便于看清实际倾角。","平稳模式减轻短促颠簸，视线保持朝前。","自然模式在弯中稍微看向前进方向。","弯道跟随会看得更远，手动环视优先。"]
	if selection==15:hints=["较小的视角让远处目标显得更大。","较大的视角能同时看到更多路肩和仪表。","默认 68°。驾驶位用滚轮前推缩小视角。","车外跟车距离与此设置分别保存。"]
	for i in 4:write(q+Vector2(0,232+i*43),hints[i],17,GRAY)
	write(q+Vector2(0,548),"点击选项左半边减小，右半边增大。",16,GRAY)
	write(q+Vector2(0,580),"返回驾驶后自动保存。",16,GOLD)

func _help(o: Vector2) -> void:
	for col in 2:
		var p := o+Vector2(col*669,96)
		for j in 3:
			write(p+Vector2([0,287,495][j],22),["操作","键盘与鼠标","手柄"][j],17,GOLD)
		for i in 9:
			var row: Array=CONTROLS[i+col*9]
			var a := p+Vector2(0,43+i*48)
			line(a,a+Vector2(624,0))
			for j in 3:
				write(a+Vector2([0,287,495][j],32),row[j],17,PAPER if j==0 else GRAY)
	write(o+Vector2(0,617),"按住鼠标左键左右拖动转向。U 切换左键模式，可启用上推加速、下拉制动。松开回中，右键环视。     N  探路相机",17,PAPER)
	write(o+Vector2(0,656),"蠕行调速  − / + 或 LB + ↓ ↑     ·     Z + W / S 轻踩     ·     G 或 LB + RB 绞盘     ·     P 慢放    K 曲线     ·     2H 后驱    4H 四驱    4L 低速四驱",16,GOLD)
	write(o+Vector2(0,695),"手动离合模式下，Shift 或 LB 改为离合。按住离合逐级换挡，从低到高为 R、N、1 至 6 挡。Q 保持半联动。",17,PAPER)
	write(o+Vector2(0,732),"倒挡也用 W 或 RT 加速。挂空挡再切换分动箱。熄火后踩住离合按 I 或 L3 启动。停车按 T 可恢复自动换挡。",17,GRAY)

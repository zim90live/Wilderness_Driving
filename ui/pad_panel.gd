extends RefCounted
## Live driver inputs are inspected while physics is paused. They describe
## requests at the hardware boundary, before assists or the steering rack.
const Ink=preload("res://ui/ink.gd")
const Driver=preload("res://vehicle/driver.gd")
const Profile=preload("res://vehicle/control_profile.gd")
const Meter=preload("res://vehicle/axis_setup.gd")
const CALIBRATE:=12
const RESET:=13
const IDS:=[Profile.GENTLE,Profile.STEER_DEAD,Profile.CENTRE,Profile.STEER_END,Profile.STEER_SHAPE,Profile.PEDAL_DEAD,Profile.GAS_END,Profile.GAS_SHAPE,Profile.STOP_END,Profile.STOP_SHAPE,Profile.CLUTCH,Profile.RUMBLE]
const LABELS:=["键盘轻踩力度","转向死区","转向中心修正","转向打满位置","转向渐进度","扳机死区","油门全开位置","油门渐进度","刹车踩满位置","刹车渐进度","手动离合控制","手柄振动强度","校准手柄行程","恢复本页默认值"]
const TIPS:=[
	"按住 Z 试 W 或 S，观察轻踩时的油门和制动请求。",
	"回中时仍有转向输入，可略微增大死区。","手柄放平时，将中心修正调到摇杆的静止读数。",
	"手柄无法打满方向时可以降低此值。","正值让小幅转向更柔和，负值让它更灵敏。",
	"扣动前的空行程。松开扳机后仍有输入时可调高。",
	"扳机扣到底时达不到全油门，可调低此值。","正值方便小油门越障，负值让起步更快给油。",
	"刹车扳机扣到底时不能完全制动，可调低此值。","正值让轻踩制动更细腻，负值让刹车更早介入。",
	"仅在手动离合下占用右摇杆纵轴。LB 仍可踩到底。",
	"小电机反馈打滑和 ABS，大电机反馈越障与熄火。",
	"先放开摇杆和扳机，再按提示测量行程。","只重置本页，保留车辆调校和环线纪录。"]
const MINT:=Color("80d6bd")
const FIELD:=Color("172628")
const BAR:=Color("334646")
var meter:=Meter.new()
var reset_pending:=false
var preview:=Vector4.ZERO
var raw:=Vector4.ZERO

func clear()->void:
	meter.cancel()
	reset_pending=false

func select(row:int,dir:int,d:Driver)->void:
	if meter.phase!=Meter.IDLE:
		if row==CALIBRATE:meter.accept(d.profile)
		elif row==RESET:meter.cancel("已取消，原设置保留。")
		return
	if row==CALIBRATE:
		reset_pending=false
		meter.begin(d.device)
	elif row==RESET:
		if reset_pending:
			d.profile.restore()
			meter.note="已恢复本页默认值。"
			reset_pending=false
		else:
			meter.note="再按一次确认恢复本页默认值。"
			reset_pending=true
	elif row>=0 and row<IDS.size():
		clear()
		d.profile.adjust(IDS[row],dir)

func tick(d:Driver,dt:float)->void:
	var source:=d.raw_axes()
	if meter.phase!=Meter.IDLE:
		if d.device!=meter.slot:meter.cancel("手柄已断开，原设置保留。")
		else:meter.sample(source,dt)
	var p:=d.profile
	var effort:=p.gentle() if Input.is_physical_key_pressed(KEY_Z) else 1.
	var steer:=float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A))
	var gas:=float(Input.is_physical_key_pressed(KEY_W))
	var stop:=float(Input.is_physical_key_pressed(KEY_S))
	var lever:=d.lever()
	var axis:=Input.get_joy_axis(d.device,JOY_AXIS_RIGHT_Y) if d.device>=0 else 0.
	if p.values[Profile.CLUTCH]==2:axis=-axis
	if not p.uses_lever():axis=0.
	if Input.is_physical_key_pressed(KEY_SHIFT) or d.button(JOY_BUTTON_LEFT_SHOULDER):
		lever=1.
		axis=1.
	raw=Vector4(steer if steer!=0. else source.x,maxf(gas,source.y),maxf(stop,source.z),maxf(0.,axis))
	preview=Vector4(steer if steer!=0. else d.stick(JOY_AXIS_LEFT_X),maxf(gas*effort,d.trigger(JOY_AXIS_TRIGGER_RIGHT)),maxf(stop*effort,d.trigger(JOY_AXIS_TRIGGER_LEFT)),lever)

func _row(c:Ink,pos:Vector2,id:int,selected:bool,value:String,label:String,freeze:bool)->Rect2:
	var zone:=Rect2(pos,Vector2(574.,45.))
	if selected:c.draw_rect(zone,Color("293f3b"))
	var col:=Ink.GRAY if freeze else (Ink.GOLD if selected else Ink.PAPER)
	c.write(pos+Vector2(45,29),label,18,col)
	if id<CALIBRATE:
		c.write(pos+Vector2(433,29),value,17,col,null,.5)
		if not freeze:
			c.write(pos+Vector2(17,30),"‹",23,Ink.GOLD,c.num)
			c.write(pos+Vector2(549,30),"›",23,Ink.GOLD,c.num)
	elif not freeze:c.write(pos+Vector2(545,30),"→",19,Ink.GOLD,null,1.)
	c.line(pos+Vector2(0,45),pos+Vector2(573,45),Ink.LINE if id not in [0,4,9,11] else Color("536d66"))
	return zone

func draw(c:Ink,o:Vector2,d:Driver,row:int,hits:Dictionary)->void:
	var measuring:=meter.phase!=Meter.IDLE
	for i in LABELS.size():
		var pos:=o+Vector2(0,93+46*i)
		var name:String=LABELS[i]
		if measuring and i==CALIBRATE:name=["","正在测量中心…","结束采集     Enter / A","应用建议值     Enter / A"][meter.phase]
		if measuring and i==RESET:name="取消校准     Esc / B"
		var val:=d.profile.format_value(IDS[i]) if i<CALIBRATE else ""
		var area:=_row(c,pos,i,i==row,val,name,measuring and i<CALIBRATE)
		if not measuring or i>=CALIBRATE:hits[i]=area
	var a:=o+Vector2(636,96)
	c.write(a+Vector2(0,30),"手柄校准" if measuring else "操控预览",26,Ink.PAPER)
	var device:="未连接手柄" if d.device<0 else Input.get_joy_name(d.device).left(23)
	if device=="":device="模拟手柄 %02d"%(d.device+1)
	c.write(a+Vector2(659,29),device,16,Ink.GRAY,null,1.)
	if measuring:
		_calibration(c,a,d.profile)
		return
	c.write(a+Vector2(0,72),TIPS[row],17,Ink.GRAY)
	var channel:=0
	if row in [0,5,6,7]:channel=1
	elif row in [8,9]:channel=2
	elif row==10:channel=3
	_graph(c,a+Vector2(0,102),d.profile,channel,row)
	c.write(a+Vector2(0,397),"驾驶指令",18,Ink.PAPER)
	c.write(a+Vector2(530,397),"输入",16,Ink.GRAY,null,1.)
	c.write(a+Vector2(658,397),"输出",16,Ink.GOLD,null,1.)
	for i in 4:
		var pos:=a+Vector2(0,433+i*43)
		c.write(pos,["转向","油门","制动","离合"][i],17,Ink.GOLD if channel==i else Ink.GRAY)
		_bar(c,pos+Vector2(87,-7),342.,raw[i],preview[i],i==0)
		c.write(pos+Vector2(530,0),"%5.1f%%"%(raw[i]*100.),16,Ink.GRAY,c.mono,1.)
		c.write(pos+Vector2(658,0),"%5.1f%%"%(preview[i]*100.),16,Ink.GOLD,c.mono,1.)
	var note:=meter.note
	if note=="":note="试用 W、A、S、D、Shift、手柄摇杆或扳机，车辆保持暂停。"
	if row==11 and not d.vibration:note="振动总开关已关闭，可在「调校与设置」中开启。"
	c.write(a+Vector2(0,630),note,16,Ink.GOLD if meter.note!="" else MINT)

func _bar(c:Ink,pos:Vector2,w:float,x:float,y:float,centred:bool)->void:
	var mid:=.5 if centred else 0.
	var start:=pos+Vector2(w*mid,0.)
	var span:=Vector2(w*(1.-mid),0.)
	c.line(pos,pos+Vector2(w,0),BAR,9.)
	if absf(y)>.002:c.line(start,start+span*y,Ink.GOLD,8.)
	if centred:c.line(start-Vector2(0,9),start+Vector2(0,9),MINT,2.)
	var mark:=start+span*x
	c.line(mark-Vector2(0,8),mark+Vector2(0,8),Ink.PAPER,2.)

func _graph(c:Ink,a:Vector2,p:Profile,id:int,row:int)->void:
	var channel:String=["转向","油门","制动","离合"][id]
	c.write(a+Vector2(0,19),channel+"响应",17,Ink.GOLD)
	c.write(a+Vector2(657,19),"横轴为输入    /    纵轴为输出",15,Ink.GRAY,null,1.)
	var low:=-1. if id==0 else 0.
	var zero:=Vector2(0,243)+a
	var size:=Vector2(658,-198)
	c.draw_rect(Rect2(zero+Vector2(0,-198),Vector2(658,198)),FIELD)
	for i in 5:
		var offset:=size*i*.25
		var x:=zero+Vector2(offset.x,0.)
		var y:=zero+Vector2(0.,offset.y)
		c.line(x,x+Vector2(0,size.y))
		c.line(y,y+Vector2(size.x,0))
	c.draw_dashed_line(zero,zero+size,Color("729189"),1.2,6.)
	var points:=PackedVector2Array()
	for k in 101:
		var x:=lerpf(low,1.,k*.01)
		var y:=0.
		match id:
			0:y=p.wheel(x)
			1:y=x*p.gentle() if row==0 else p.pedal(x,true)
			2:y=p.pedal(x,false)
			3:y=p.curve(x,75,945,0) if p.uses_lever() else (1. if x>.5 else 0.)
		points.append(zero+size*Vector2(k*.01,inverse_lerp(low,1.,y)))
	c.draw_polyline(points,Ink.GOLD,2.7,true)
	var dot:=zero+size*Vector2(inverse_lerp(low,1.,raw[id]),inverse_lerp(low,1.,preview[id]))
	c.draw_circle(dot,7.4,Ink.INK)
	c.draw_circle(dot,5.1,MINT)

func _calibration(c:Ink,a:Vector2,p:Profile)->void:
	var phase:=meter.phase
	var line1:String=["","第一步    松开摇杆和扳机","第二步    打满方向，扣到底","第三步    核对并应用"][phase]
	var line2:String=["","保持手柄静止，正在测量中心位置。","左摇杆向左、向右打满，分别扣下 RT 与 LT。","已测得静止偏差与行程。按确认保存，返回键放弃。"][phase]
	c.write(a+Vector2(0,108),line1,24,Ink.GOLD)
	c.write(a+Vector2(0,152),line2,17,Ink.GRAY)
	if phase==Meter.CENTRE:
		_bar(c,a+Vector2(0,216),656.,minf(1.,meter.time/1.25),minf(1.,meter.time/1.25),false)
	elif phase==Meter.TRAVEL:
		var e:=meter.span()
		for i in 4:
			var pos:=a+Vector2(0.,238+i*69)
			c.write(pos,["左打满","右打满","RT 油门","LT 制动"][i],18,Ink.PAPER)
			var val:=clampf(e[i],0.,1.)
			_bar(c,pos+Vector2(112,-6),411.,val,val,false)
			c.write(pos+Vector2(651,0),"%.1f%%"%(e[i]*100.),18,MINT if val>=.6 else Ink.GRAY,c.mono,1.)
		c.write(a+Vector2(0,526),"达到实际行程后按 Enter 或手柄 A 查看建议。",17,MINT)
	else:
		c.write(a+Vector2(411,211),"当前",16,Ink.GRAY,null,1.)
		c.write(a+Vector2(649,211),"建议",16,Ink.GOLD,null,1.)
		var change:=[2,1,3,5,6,8]
		for j in change.size():
			var row:int=change[j]
			var pos:=a+Vector2(0,258+j*51)
			c.write(pos,LABELS[row],18,Ink.PAPER)
			c.write(pos+Vector2(411,0),p.format_value(IDS[row]),17,Ink.GRAY,c.mono,1.)
			c.write(pos+Vector2(649,0),meter.suggested.format_value(IDS[row]),17,Ink.GOLD,c.mono,1.)
	if meter.note!="":c.write(a+Vector2(0,618),meter.note,17,Ink.GOLD)

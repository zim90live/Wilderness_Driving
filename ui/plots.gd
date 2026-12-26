extends RefCounted
## Paused strip charts. All plots share a time cursor and a common sample clock.
const Log = preload("res://vehicle/recorder.gd")
const Ink = preload("res://ui/ink.gd")
const Ground = preload("res://physics/ground.gd")
const Drive = preload("res://physics/powertrain.gd")
const Underbody=preload("res://physics/underbody.gd")
const UNDERBODY:=6
const SHAFT:=7
const TYRES:=8
const Rack=preload("res://physics/rack.gd")
const PALETTE := [Ink.GOLD,Color("74dcca"),Color("86b8fa"),Color("f28082")]
const WINDOWS := [5,15,30]
const MODES := ["驾驶输入","四轮状态","车身稳定","离合器","制动盘","转向","托底","传动","胎温"]
const PAGES:=[81,82,89,101,102,103,104,105,106]
const STRIPS := [
	[["车速", "km/h",Log.V,1,0,10],["油门 / 制动","%",Log.PEDAL,2,0,100],
	["前轮转角","°",Log.RACK,1,-10,10],["横向 / 纵向","g",Log.LAT,2,-.5,.5]],
	[["轮荷","kN",Log.LOAD,4,0,10],["悬架行程","mm",Log.TRAVEL,4,-100,100],
	["滑移率","%",Log.SLIP,4,-30,30],["轮速","rpm",Log.SPIN,4,0,60]],
	[["车身侧偏角","°",Log.BETA,1,-4,4],["横摆角速度","°/s",Log.YAW,1,-20,20],
	["稳定辅助","ESC",Log.ESC_ON,1,0,1],["轮端制动","N·m",Log.BRAKING,4,0,2000]],
	[["飞轮 / 输入轴","rpm",Log.FLYWHEEL,2,0,1500],["压紧 / 踏板","%",Log.CLAMP,2,0,100],
	["摩擦发热","kW",Log.FRICTION,1,0,20],["摩擦片温度","°C",Log.PLATE_TEMP,1,20,30]],
	[["盘面温度","°C",Log.ROTOR,4,20,35],["摩擦发热","kW",Log.HEAT,4,0,10],
	["水膜覆盖","%",Log.FILM,4,0,100],["可用制动力矩","%",Log.BRAKE_CAP,4,0,100]],
	[["目标 / 方向盘","°",Log.WHEEL_COMMAND,2,-25,25],["前轮主销力矩","N·m",Log.KINGPIN_L,2,-55,55],
	["轮胎气动拖距","mm",Log.TRAIL_L,2,0,55],["盘端反馈力矩","N·m",Log.HAND_TORQUE,1,-1,1]],
	[["接触力","kN",Log.BODY_KN,2,0,15],["刮擦功率","kW",Log.BODY_POWER,2,0,6],
	["接近速度","m/s",Log.BODY_MS,2,0,.5],["累计摩擦功","kJ",Log.SCRAPE_WORK,1,0,5]],
	[["车轴扭矩","N·m",Log.FRONT_NM,2,-300,300],["输出端转速","rpm",Log.FRONT_PACE,3,-10,60],
	["轴端角差","°",Log.FRONT_ANGLE,2,-.8,.8],["曲轴 / 修正量","N·m",Log.CRANK,2,-65,70]],
	[["胎面温度","°C",Log.TREAD,4,23.8,26.], ["实时胎压","kPa",Log.RUNNING_KPA,4,0.,1.],
	["滑动发热","kW",Log.SLIDING_HEAT,4,0.,2.], ["滚动与形变","kW",Log.FLEX_HEAT,4,0.,1.]]
]
var view:=0
var window:=2
var cursor:=0
var feedback:=""
var logbook:Log
var plot_area:=Rect2()
var _span:=0
var _export_path:=""

func review() -> void:
	feedback=""
	cursor=0

func handle(id: int) -> void:
	match id:
		81,82: view=id-81
		89: view=2
		101: view=3
		102: view=4
		103: view=5
		104: view=UNDERBODY
		105: view=SHAFT
		106: view=TYRES
		83,84,85: window=id-83
		86:
			if logbook.count==0: return
			_export_path="user://drive-"+Time.get_datetime_string_from_system().replace(":","-")+"-"+str(Time.get_ticks_msec())+".csv"
			var result:=logbook.export_csv(_export_path)
			feedback="已保存到本机    打开文件夹 ↗" if result==OK else "保存失败    "+error_string(result)
		87:
			if not _export_path.is_empty():
				OS.shell_show_in_file_manager(ProjectSettings.globalize_path(_export_path))

func scrub(point: Vector2) -> bool:
	if not plot_area.has_point(point) or _span<=0: return false
	var index:=roundi((plot_area.end.x-point.x)/plot_area.size.x*_span)
	if index==cursor: return false
	cursor=index
	return true

func _button(c, id: int, rect: Rect2, label: String, chosen: bool) -> void:
	c.hits[id]=rect
	c.draw_rect(rect,Color("344944") if chosen else Color("213130"))
	var pos:=rect.get_center()+Vector2(0,6)
	c.write(pos,label,16,Ink.GOLD if c.hover==id or chosen else Ink.GRAY,null,.5,false)

func draw(c, o: Vector2) -> void:
	var x:=0
	for j in MODES.size():
		var w:=77 if j<3 else (60 if j<5 else 50)
		_button(c,PAGES[j],Rect2(o+Vector2(x,99),Vector2(w,45)),MODES[j],view==j)
		x+=w+4
	for j in 3:
		_button(c,83+j,Rect2(o+Vector2(594+j*57,99),Vector2(53,45)),"%d 秒"%WINDOWS[j],window==j)
	_button(c,88,Rect2(o+Vector2(772,99),Vector2(112,45)),"回放此刻   P",false)
	_button(c,86,Rect2(o+Vector2(1144,99),Vector2(152,45)),"导出 CSV",false)
	if feedback!="":
		c.hits[87]=Rect2(o+Vector2(891,99),Vector2(234,45))
		c.write(o+Vector2(1125,128),feedback,16,Ink.PAPER if c.hover==87 else Ink.GOLD,null,1.)
	if logbook==null or logbook.count<2:
		c.write(o+Vector2(647,427),"起步后即可回看车辆数据",21,Ink.GRAY,null,.5)
		return
	_span=mini(window_frames()-1,logbook.count-1)
	cursor=clampi(cursor,0,_span)
	plot_area=Rect2(o+Vector2(146,187),Vector2(744,486))
	var current:=logbook.ago(cursor)
	var cut:=plot_area.end.x-plot_area.size.x*cursor/_span
	for i in 4:
		var strip: Array=STRIPS[view][i]
		var p:=plot_area.position+Vector2(0,i*126)
		var area:=Rect2(p,Vector2(plot_area.size.x,108))
		c.draw_rect(area,Color("162324"))
		for j in 7:
			var mark:=p+Vector2(j*area.size.x/6.,0.)
			c.line(mark,mark+Vector2(0,108),Color("31413f"))
			if i==3:
				c.write(mark+Vector2(0,130),"%.1f"%((_span/30.)*(j/6.-1.)),14,Ink.GRAY,c.mono,.5,false)
		var first:int=strip[2]
		var lines:int=strip[3]
		var low:float=strip[4]
		var high:float=strip[5]
		if view==TYRES and i==1:
			low=current[first]-.07
			high=current[first]+.07
		# Preserve one common scale for every series within the same strip.
		for j in _span+1:
			var sample:=logbook.ago(j)
			for k in lines:
				low=minf(low,sample[first+k])
				high=maxf(high,sample[first+k])
		if low<-.05*high:
			high=maxf(high,-low)
			low=-high
		elif low<0.:
			low=-.055*high
		var zero:=area.end.y+low*area.size.y/(high-low)
		if low<=0. and high>=0.:
			c.line(Vector2(area.position.x,zero),Vector2(area.end.x,zero),Color("61706a"))
		c.write(p+Vector2(-146,25),strip[0],17)
		c.write(p+Vector2(-146,49),strip[1],14,Ink.GRAY,c.mono)
		for k in lines:
			var path:=PackedVector2Array()
			var scale_y:=area.size.y/(high-low)
			for j in _span+1:
				var value:=logbook.ago(j)[first+k]
				var point:=Vector2(area.end.x-area.size.x*j/_span,zero-value*scale_y)
				path.append(point)
				if j>0 and j<_span: path.append(point)
			# Individual line segments prevent acute miter joins from cutting
			# peaks off traces when a tyre hits the edge of a step.
			c.draw_multiline(path,Color(PALETTE[k],.85),1.6,false)
			c.draw_circle(Vector2(cut,zero-current[first+k]*scale_y),3.4,PALETTE[k])
			var digits: String="%.2f" if view in [UNDERBODY,SHAFT] and i==2 or i==3 and view in [0,5] or i==0 and view==1 else "%.1f"
			if view==TYRES and i>0:digits="%.2f"
			var label:=digits%current[first+k]
			c.write(p+Vector2(-146+(k%2)*67,78+floori(k/2.)*21),label,15,PALETTE[k],c.mono,0,false)
		var precision:="%.1f" if high<3. else "%.0f"
		if view==TYRES and i==1:precision="%.2f"
		c.write(p+Vector2(area.size.x+7,14),precision%high,13,Ink.GRAY,c.mono,0.,false)
		c.write(p+Vector2(area.size.x+7,106),precision%low,13,Ink.GRAY,c.mono,0.,false)
	c.line(Vector2(cut,plot_area.position.y-4),Vector2(cut,plot_area.end.y+5),Ink.PAPER,1.3)
	c.write(o+Vector2(0,695),"相对时间  /  s",15,Ink.GRAY)
	if view in [1,2,4,TYRES]:
		for i in 4:
			c.draw_circle(o+Vector2(8+i*104,731),4,PALETTE[i])
			c.write(o+Vector2(22+i*104,736),["左前","右前","左后","右后"][i],15,Ink.PAPER)
		if view==2: c.write(o+Vector2(428,736),"颜色对应四轮制动扭矩    ·    ESC 为 1 时介入",15,Ink.GRAY)
		if view==4:c.write(o+Vector2(428,736),"可用力矩按冷态干盘的百分比显示    ·    不含独立手刹",15,Ink.GRAY)
		if view==TYRES:c.write(o+Vector2(428,736),"胎压按内衬温度计算    ·    滑动发热不含制动盘",15,Ink.GRAY)
	elif view==SHAFT:
		c.write(o+Vector2(0,736),"橙色    前轴与曲轴净扭矩",15,PALETTE[0])
		c.write(o+Vector2(253,736),"青色    后轴与扭矩修正量",15,PALETTE[1])
		c.write(o+Vector2(518,736),"蓝色    分动箱    ·    转速均折算到轮端",15,PALETTE[2])
	elif view==UNDERBODY:
		c.write(o+Vector2(0,736),"橙色    车身及累计功",15,PALETTE[0])
		c.write(o+Vector2(178,736),"青色    后桥",15,PALETTE[1])
		c.write(o+Vector2(314,736),"每四帧保留总接触力最大的一帧    ·    P 定位原始帧",15,Ink.GRAY)
	elif view==5:
		c.write(o+Vector2(0,736),"橙色    转向目标、左前轮、方向盘反馈",15,PALETTE[0])
		c.write(o+Vector2(352,736),"青色    实际方向盘、右前轮     ·     右转为正",15,PALETTE[1])
	elif view==3:
		c.write(o+Vector2(0,736),"橙色    飞轮转速、压紧力、发热与温度",15,PALETTE[0])
		c.write(o+Vector2(350,736),"青色    输入轴转速、离合踏板    ·    自动离合无踏板输入",15,PALETTE[1])
	else:
		c.write(o+Vector2(0,736),"橙色    车速、油门、转角、横向加速度",15,PALETTE[0])
		c.write(o+Vector2(346,736),"青色    制动、纵向加速度",15,PALETTE[1])
	_summary(c,o+Vector2(964,187),current)

func window_frames() -> int:
	return WINDOWS[window]*Log.RATE

func _summary(c,p: Vector2,s: PackedFloat32Array) -> void:
	c.line(p+Vector2(-18,0),p+Vector2(-18,544))
	var age:=cursor/30.+(s[Log.PEAK_TICKS]/120. if view==UNDERBODY else 0.)
	c.write(p+Vector2(10,22),"峰值时刻" if view==UNDERBODY else "采样时刻",17,Ink.GRAY)
	c.write(p+Vector2(330,24),("%.3f s" if view==UNDERBODY else "%.2f s")%(-age),24,Ink.GOLD,c.mono,1.)
	c.line(p+Vector2(10,47),p+Vector2(331,47))
	var gear:="R" if s[Log.GEAR]<0 else ("N" if s[Log.GEAR]==0. else str(int(s[Log.GEAR])))
	var axle:="前后锁止" if s[Log.FRONT_LOCK] and s[Log.REAR_LOCK] else ("前锁" if s[Log.FRONT_LOCK] else ("后锁" if s[Log.REAR_LOCK] else "开放"))
	var assist:="关闭" if not s[Log.AIDS] else ("ABS" if s[Log.ABS_ON] else ("TCS" if s[Log.TC_ON] else "待命"))
	if s[Log.ESC_ON]:assist="ESC + ABS" if s[Log.ABS_ON] else "ESC"
	elif s[Log.AIDS] and not s[Log.ESC_ENABLED] and assist=="待命":assist="稳定关闭" if s[Log.TC_ENABLED] else "仅 ABS"
	var info:=[
		["挡位 / 驱动",gear+"    "+Drive.MODES[int(s[Log.MODE])]],["转速","%.0f rpm"%s[Log.RPM]],
		["传动扭矩","%.0f N·m"%s[Log.TORQUE]],["车身侧倾","%+.1f°"%s[Log.ROLL]],["俯仰","%+.1f°"%s[Log.PITCH]],
		["垂直加速度","%+.2f g"%s[Log.VERT]],["冷态胎压","%.0f kPa"%s[Log.KPA]],["左前路面",Ground.LABEL[int(s[Log.SURFACE])]],
		["差速器",axle],["电子辅助",assist],["浸水深度","%.0f cm"%s[Log.DEPTH]],["绞盘拉力","%.1f kN"%s[Log.PULL]]
	]
	if view==3:
		var state:="启动中" if s[Log.STARTER] else ("熄火" if s[Log.STALLED] else "运转")
		info=[
			["挡位 / 驱动",gear+"    "+Drive.MODES[int(s[Log.MODE])]],
			["操纵方式","手动离合" if s[Log.MANUAL] else "自动离合"],["发动机",state],
			["转速差","%+.0f rpm"%s[Log.SLIP_RPM]],["离合压紧力","%.0f %%"%s[Log.CLAMP]],
			["油门","%.0f %%"%s[Log.PEDAL]],["传动扭矩","%.0f N·m"%s[Log.TORQUE]],
			["发热功率","%.1f kW"%s[Log.FRICTION]],["累计摩擦功","%.1f kJ"%s[Log.WORK]],
			["摩擦片温度","%.1f °C"%s[Log.PLATE_TEMP]],["热衰减后容量","%.0f %%"%s[Log.FADE]],["车速","%.1f km/h"%s[Log.V]]
		]
	if view==4:
		var work:=0.
		var heat:=0.
		var cap:=100.
		for j in 4:
			work+=s[Log.BRAKE_WORK+j]
			heat+=s[Log.HEAT+j]
			cap=minf(cap,s[Log.BRAKE_CAP+j])
		info=[
			["挡位 / 驱动",gear+"    "+Drive.MODES[int(s[Log.MODE])]],
			["车速","%.1f km/h"%s[Log.V]],["转速","%.0f rpm"%s[Log.RPM]],
			["制动输入","%.0f %%"%s[Log.BRAKE]],["电子辅助",assist],
			["四轮发热功率","%.1f kW"%heat],["累计摩擦功","%.1f kJ"%work],
			["最低可用力矩","%.1f %%"%cap],
			["左前盘芯","%.1f °C"%s[Log.CORE]],["右前盘芯","%.1f °C"%s[Log.CORE+1]],
			["左后盘芯","%.1f °C"%s[Log.CORE+2]],["右后盘芯","%.1f °C"%s[Log.CORE+3]]
		]
	if view==5:
		info=[
			["转向模式",Rack.MODES[int(s[Log.STEER_MODE])]],["车速","%.1f km/h"%s[Log.V]],
			["方向请求","%+.1f %%"%(100.*s[Log.INPUT])],["方向盘角度","%+.1f°"%s[Log.WHEEL_ROTATION]],
			["方向盘角速度","%+.1f °/s"%s[Log.WHEEL_RATE]],["等效前轮转角","%+.2f°"%s[Log.RACK]],
			["辅助回正力矩","%+.1f N·m"%s[Log.RETURN_ASSIST]],["盘端反馈力矩","%+.2f N·m"%s[Log.HAND_TORQUE]],
			["横向加速度","%+.2f g"%s[Log.LAT]],["横摆角速度","%+.1f °/s"%s[Log.YAW]],
			["左前轮荷","%.1f kN"%s[Log.LOAD]],["右前轮荷","%.1f kN"%s[Log.LOAD+1]]
		]
	if view==UNDERBODY:
		var touching:=int(s[Log.REGION])!=0
		info=[
			["主要部位",Underbody.LABEL[int(s[Log.REGION])]],
			["接地车轮","%d / 4"%int(s[Log.GROUNDED])],
			["车身接触力","%.2f kN"%s[Log.BODY_KN]],["后桥接触力","%.2f kN"%s[Log.AXLE_KN]],
			["后桥压入量","%.1f mm"%s[Log.AXLE_MM]],["总刮擦功率","%.2f kW"%(s[Log.BODY_POWER]+s[Log.AXLE_POWER])],
			["累计摩擦功","%.2f kJ"%s[Log.SCRAPE_WORK]],
			["接触点 X","%+.2f m"%s[Log.CONTACT_X] if touching else "—"],["接触点 Y","%+.2f m"%s[Log.CONTACT_Y] if touching else "—"],
			["接触点 Z","%+.2f m"%s[Log.CONTACT_Z] if touching else "—"],
			["采样末车速","%.1f km/h"%s[Log.V]],["采样末绞盘","%.1f kN"%s[Log.PULL]]
		]
	if view==SHAFT:
		var code:=int(s[Log.MODE])
		var names:=["反向","空隙","正向"]
		info=[
			["挡位 / 驱动",gear+"    "+Drive.MODES[code]],["车速","%.1f km/h"%s[Log.V]],
			["输入扭矩","%+.0f N·m"%s[Log.TORQUE]],
			["前轴齿面",names[1+int(s[Log.FRONT_TOOTH])] if code else "已断开"],
			["后轴齿面",names[1+int(s[Log.REAR_TOOTH])]],
			["前轴弹性扭角","%+.2f°"%s[Log.FRONT_WIND]],["后轴弹性扭角","%+.2f°"%s[Log.REAR_WIND]],
			["轴系储能","%.1f J"%s[Log.STORED]],["累计耗散","%.1f J"%s[Log.SHAFT_LOSS]],
			["接触计数","%d"%int(s[Log.TEETH])],
			["油门踏板","%.0f %%"%s[Log.PEDAL]],["扭矩修正","%+.1f N·m"%s[Log.ENGINE_TRIM]]
		]
	if view==TYRES:
		var j:=0
		for i in range(1,4):
			if s[Log.TREAD+i]>s[Log.TREAD+j]:j=i
		var surface:=Log.SURFACE if j==0 else Log.OTHER_SURFACES+j-1
		info=[
			["最热轮胎",["左前","右前","左后","右后"][j]],["路面",Ground.LABEL[int(s[surface])]],
			["胎面","%.1f °C"%s[Log.TREAD+j]],["胎体","%.1f °C"%s[Log.CARCASS+j]],["内衬与空气","%.1f °C"%s[Log.LINER+j]],
			["冷态胎压","%.0f kPa"%s[Log.KPA]],["实时胎压","%.2f kPa"%s[Log.RUNNING_KPA+j]],
			["温度附着系数","%.1f %%"%s[Log.THERMAL_GRIP+j]],["累计发热","%.1f kJ"%s[Log.TYRE_WORK+j]],
			["轮荷","%.2f kN"%s[Log.LOAD+j]],["滑移率","%+.1f %%"%s[Log.SLIP+j]],["车速","%.1f km/h"%s[Log.V]]
		]
	for i in info.size():
		var at:=p+Vector2(10,80+39*i)
		c.write(at,info[i][0],16,Ink.GRAY)
		c.write(at+Vector2(320,0),info[i][1],17,Ink.PAPER,null,1.)

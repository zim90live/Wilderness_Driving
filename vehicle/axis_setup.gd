extends RefCounted
## Temporary, transactional measurement of centre, noise and full travel.
## Do not change the live profile until all three channels are recorded.
const Profile=preload("res://vehicle/control_profile.gd")
enum {IDLE, CENTRE, TRAVEL, CONFIRM}
var phase:=IDLE
var time:=0.
var axis_min:=Vector3.ZERO
var axis_max:=Vector3.ZERO
var neutral:=Vector3.ZERO
var count:=0
var suggested:=Profile.new()
var note:=""
var slot:=-1

func begin(device:int)->void:
	cancel()
	if device<0:
		note="请先连接手柄。键盘可直接测试。"
		return
	slot=device
	phase=CENTRE
	axis_min=Vector3.ONE*2.
	axis_max=-axis_min
	neutral=Vector3.ZERO
	time=0.
	count=0

func cancel(message:="")->void:
	phase=IDLE
	note=message
	slot=-1

func sample(data:Vector3,dt:float)->void:
	if phase!=CENTRE and phase!=TRAVEL:return
	if not data.is_finite():return
	axis_min=axis_min.min(data)
	axis_max=axis_max.max(data)
	if phase!=CENTRE:
		var travel:=span()
		if minf(minf(travel.x,travel.y),minf(travel.z,travel.w))>=.6:note=""
		return
	time+=minf(dt,.05)
	count+=1
	neutral+=data
	if time<1.25 or count<20:return
	neutral/=float(count)
	var noise:=axis_max-axis_min
	if absf(neutral.x)>.175 or noise.x>.09 or maxf(axis_max.y,axis_max.z)>.16:
		cancel("回中时检测到输入。松开摇杆和扳机再试。")
		return
	var centre:=roundi(neutral.x*1000.)
	var dead:=ceili(maxf(axis_max.x-neutral.x,neutral.x-axis_min.x)*1000.)+24
	var pedals:=ceili(maxf(axis_max.y,axis_max.z)*1000.)+16
	suggested.values[Profile.CENTRE]=centre
	suggested.values[Profile.STEER_DEAD]=clampi(dead,35,160)
	suggested.values[Profile.PEDAL_DEAD]=clampi(pedals,20,195)
	axis_min=neutral
	axis_max=neutral
	phase=TRAVEL

func span()->Vector4:
	return Vector4(neutral.x-axis_min.x,axis_max.x-neutral.x,axis_max.y,axis_max.z)

func accept(profile:Profile)->bool:
	if phase==TRAVEL:
		var ext:=span()
		if minf(minf(ext.x,ext.y),minf(ext.z,ext.w))<.6:
			note="左右转向、油门、刹车都需达到 60% 行程。"
			return false
		for i in [Profile.STEER_END,Profile.GAS_END,Profile.STOP_END]:
			var v:=minf(ext.x,ext.y) if i==Profile.STEER_END else (ext.z if i==Profile.GAS_END else ext.w)
			suggested.values[i]=clampi(floori((v-.01)*1000.),550,1000)
		phase=CONFIRM
		note=""
		return false
	if phase!=CONFIRM:return false
	for i in [Profile.CENTRE,Profile.STEER_DEAD,Profile.STEER_END,Profile.PEDAL_DEAD,Profile.GAS_END,Profile.STOP_END]:
		profile.values[i]=suggested.values[i]
	cancel("校准已应用。返回驾驶时保存。")
	return true

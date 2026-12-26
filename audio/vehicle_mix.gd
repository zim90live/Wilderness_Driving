extends Node
## Constant-power RPM crossfades. Inlet and exhaust use separate load envelopes.
const Truck = preload("res://physics/truck.gd")
const Ground = preload("res://physics/ground.gd")
const REVS := [810,1530,2400,3540,4800,6180]
const PATH := "res://assets/mechanical/"
# Loose contact energy, granular pitch and displaced fluid per surface.
const GRAIN := [0.,1.,.22,.38,.43,.08,.54]
const TONE := [1.,1.,.86,.68,.89,.69,.75]
const FLUID := [0.,0.,0.,.36,.045,1.,.025]
var exhaust: Array[AudioStreamPlayer] = []
var intake: Array[AudioStreamPlayer] = []
var rolling: AudioStreamPlayer
var gravel: Array[AudioStreamPlayer] = []
var rush: AudioStreamPlayer
var ford: Array[AudioStreamPlayer] = []
var scrub: Array[AudioStreamPlayer] = []
var reel: AudioStreamPlayer
var bump: AudioStreamPlayer
var lever: AudioStreamPlayer
var steel:AudioStreamPlayer
var skid_hit:AudioStreamPlayer
var case_hit:AudioStreamPlayer
var _last_hit:=0
const TEETH:=[96,192,384,768,1536]
var gear_mesh:Array[AudioStreamPlayer]=[]
var lash:AudioStreamPlayer
var _entries:=0
var _metal_delay:=.0
var _mesh_hz:=0.
var starter: AudioStreamPlayer
var shutdown: AudioStreamPlayer
var _cranking:=false
var _stopped:=false
var _filter:=AudioEffectLowPassFilter.new()
var _pan: Array[AudioEffectPanner] = []
var _buses: Array[StringName] = []
var car: Truck
var interior := false
var level := 0.74
var _rpm := 810.0
var _load := 0.0
var _last_gear := 1
var _delay := 0.0
var _cabin := 0.0

func _ready() -> void:
	var master:=_add_bus("Cabin",&"Master")
	_filter.cutoff_hz=18500.
	_filter.resonance=.34
	AudioServer.add_bus_effect(master,_filter)
	for side in 2:
		var idx:=_add_bus("L" if side==0 else "R",_buses[0])
		_pan.append(AudioEffectPanner.new())
		AudioServer.add_bus_effect(idx,_pan[side])
		gravel.append(_source("gravel",true,side+1))
		ford.append(_source("ford",true,side+1))
		scrub.append(_source("scrub",true,side+1))
	for rpm in REVS:
		exhaust.append(_source("motor_%d"%rpm))
		intake.append(_source("inlet_%d"%rpm))
	rolling = _source("rolling")
	rush = _source("rush")
	reel = _source("reel")
	lever = _source("lever",false)
	bump = _source("bump",false)
	for hz in TEETH:gear_mesh.append(_source("teeth_%d"%hz))
	lash=_source("lash",false)
	steel=_source("steel_scrape")
	skid_hit=_source("skid_hit",false)
	case_hit=_source("case_hit",false)
	starter = _source("starter",false)
	shutdown = _source("shutdown",false)

func _add_bus(suffix: String, target: StringName) -> int:
	var idx:=AudioServer.bus_count
	AudioServer.add_bus()
	var label:=StringName("Sable_%d_%s"%[get_instance_id(),suffix])
	_buses.append(label)
	AudioServer.set_bus_name(idx,label)
	AudioServer.set_bus_send(idx,target)
	return idx

func _source(id: String, loop := true, bus_id := 0) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.name = id+str(bus_id)
	p.stream = load(PATH+id+".wav")
	p.bus = _buses[bus_id]
	p.volume_db = -80
	add_child(p)
	if loop:
		p.play(.839 if bus_id==2 else 0.)
	return p

func _mix(p: AudioStreamPlayer, pitch: float, gain: float, k: float) -> void:
	p.pitch_scale = clampf(pitch,0.5,1.95)
	p.volume_linear = lerpf(p.volume_linear,level*gain,k)

func _gears(dt:float)->void:
	var d:=car.drive
	var s:=d.shaft
	var low:=d.mode==d.LOW
	var freq:=absf(s.speed)*d.FINAL*(d.LOW_RATIO if low else 1.)*21./TAU
	var k:=1.-exp(-dt*31.)
	_mesh_hz=lerpf(_mesh_hz,freq,k)
	var turning:=smoothstep(23.,89.,_mesh_hz)
	var load:=sqrt(minf(1.,(absf(s.front.torque)+absf(s.rear.torque))/6200.))
	var gain:=turning*(.009+.029*load)*(1.34 if low else 1.)*(1.+.47*_cabin)
	for i in TEETH.size():
		var ratio:=_mesh_hz/float(TEETH[i])
		var x:=absf(log(maxf(.0001,ratio))/log(2.))
		var level_i:=cos(PI*.5*minf(1.,x))
		_mix(gear_mesh[i],ratio,level_i*gain,k)
	_metal_delay-=dt
	if _entries!=s.contacts():
		_entries=s.contacts()
		var rel:=maxf(s.front.kick,s.rear.kick)
		if _entries>0 and _metal_delay<=0. and rel>.085:
			lash.volume_linear=level*(.025+.105*smoothstep(.08,1.38,rel))*(1.+.36*_cabin)
			lash.pitch_scale=1.09-.18*smoothstep(.0,1.4,rel)
			lash.play()
			_metal_delay=.088

func _process(dt: float) -> void:
	var d := car.drive
	var k := 1.0-exp(-dt*18.0)
	_delay = maxf(0,_delay-dt)
	_rpm = lerpf(_rpm,d.rpm,1.0-exp(-dt*31.0))
	_load = lerpf(_load,0.0 if d.cutting else d.engine_load,k)
	_cabin = lerpf(_cabin,1.0 if interior else 0.0,k)
	_filter.cutoff_hz=18500.*pow(.102,_cabin)
	var quiet:=d.flooded or (d.manual.enabled and d.manual.stalled)
	var cranking:=d.manual.enabled and d.manual.starter>0.
	if quiet and not _stopped:
		shutdown.volume_linear=level*(.227+.044*_cabin)
		shutdown.play()
	if cranking and not _cranking:
		starter.volume_linear=level*(.248-.03*_cabin)
		starter.play()
	if _cranking and not cranking and quiet:starter.stop()
	_stopped=quiet
	_cranking=cranking
	var camera:=get_viewport().get_camera_3d()
	var side_view:=car.global_basis.x.dot(camera.global_basis.x) if camera else 1.
	var v := car.linear_velocity.length()
	var wind := minf(v/35,1.0)
	var floor_gain := 1.0-_cabin*.35
	var weight := smoothstep(0.0,2.1,v)
	var strain := 0.0
	for side in 2:
		_pan[side].pan=side_view*(-.51 if side==0 else .51)
		var loose:=0.
		var splash:=0.
		var slip:=0.
		var tone:=1.
		for axle in 2:
			var w:=car.wheels[side+2*axle]
			if w.load_n < 75: continue
			var spin_speed := maxf(v,absf(w.spin)*w.RADIUS)
			var motion := smoothstep(.18,7.9,spin_speed)*.5*clampf(sqrt(w.load_n/5300.),.35,1.2)
			var s:=w.surface
			loose+=motion*GRAIN[s]
			tone+=.5*(TONE[s]-1.)
			splash+=motion*FLUID[s]
			slip+=motion*w.slide*(1. if s in [Ground.ROCK,Ground.ROAD] else .17)
			strain=maxf(strain,w.load_n)
		var detune:=.991 if side==0 else 1.009
		_mix(gravel[side],(.73+wind*.64)*tone*detune,loose*.144*floor_gain,k)
		_mix(ford[side],(.86+wind*.38)*detune,(splash*.318+car.wetness*(.023+wind*.117))*floor_gain,k)
		_mix(scrub[side],(.93+.17*slip)*detune,.155*slip,k)
	for i in REVS.size():
		var low: float = REVS[maxi(i-1,0)]
		var mid: float = REVS[i]
		var high: float = REVS[mini(i+1,REVS.size()-1)]
		var t := clampf((_rpm-low)/maxf(1.0,mid-low),0,1) if _rpm<=mid else clampf((high-_rpm)/maxf(1.0,high-mid),0,1)
		if (i==0 and _rpm<=mid) or (i==REVS.size()-1 and _rpm>=mid):
			t = 1.0
		var gain := 0. if quiet else sin(t*PI*.5)*smoothstep(80.,510.,_rpm)
		var pitch := _rpm/mid
		var rev := _rpm/6200.
		_mix(exhaust[i],pitch,gain*(.14+.136*rev+.18*_load)*(1.-.31*_cabin),k)
		_mix(intake[i],pitch,gain*(.022+.24*_load)*(.84+.18*_cabin),k)
	_mix(rolling,.62+wind*.83,weight*(.089+wind*.117)*floor_gain,k)
	_gears(dt)
	var u:=car.underbody
	_mix(steel,.72+.35*smoothstep(0.,5.8,v)+.08*u.noise,.257*u.noise*(1.-.1*_cabin),1.-exp(-dt*34.))
	if _last_hit!=u.event_id:
		_last_hit=u.event_id
		if u.magnitude>.0:
			var event:=case_hit if u.knock_on_axle else skid_hit
			event.volume_linear=level*(.031+.342*u.magnitude)
			event.pitch_scale=1.08-.185*u.magnitude+.04*sin(float(u.event_id)*4.7)
			event.play()
	var line:=car.winch
	var pull:=line.pull/line.RATED
	_mix(reel,.53+.65*line.speed/line.FREE_SPEED,(.185+.086*pull)*floor_gain if line.attached else 0.,k)
	_mix(rush,.76+.51*wind,(.25*wind*wind+.042*car.wetness)*floor_gain,k)
	if _delay<=0 and strain > 13200 and v > 1.0:
		bump.pitch_scale = clampf(1.15-strain/82000,.69,1.1)
		bump.volume_linear = level*clampf((strain-10000.)/42200,.06,.33)
		bump.play()
		_delay = .24
	if _last_gear != d.gear:
		lever.volume_linear = level*(.107+.054*_cabin)
		lever.pitch_scale = 1.02 if d.gear>_last_gear else .89
		lever.play()
		_last_gear = d.gear

func _exit_tree() -> void:
	for child in get_children():
		if child is AudioStreamPlayer:
			child.stop()
	for i in range(_buses.size()-1,-1,-1):
		var bus_id:=AudioServer.get_bus_index(_buses[i])
		if bus_id>0:
			AudioServer.remove_bus(bus_id)

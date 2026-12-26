extends Node3D
## Contact-local feedback. A rolling texture preserves detailed prints near the
## vehicle. Permanent soft-ground deformation is simulated separately in Soil.
const Ground=preload("res://physics/ground.gd")
const Truck=preload("res://physics/truck.gd")
const Terrain=preload("res://world/terrain.gd")
const RES:=1024
const SCALE:=16.0
var car: Truck
var map: Terrain
var prints:=Image.create(RES,RES,false,Image.FORMAT_R8)
var texture: ImageTexture
var center:=Vector2.ZERO
var _last: Array[Vector2]=[Vector2.INF,Vector2.INF,Vector2.INF,Vector2.INF]
var _plumes: Array[CPUParticles3D]=[]
var _sprays: Array[CPUParticles3D]=[]
var _countdown:=0.0
var _dirty:=true
var mud:=0.0
var _foam:=0.0

func _ready() -> void:
	texture=ImageTexture.create_from_image(prints)
	map.surface_material.set_shader_parameter("prints",texture)
	for i in 4:
		_plumes.append(_emitter(false))
		_sprays.append(_emitter(true))
	if DisplayServer.get_name()!="headless":
		call_deferred("_prime_materials")

func _prime_materials() -> void:
	# GL drivers compile both particle draw variants lazily. Draw a transparent
	# copy of each at spawn so the first gravel and mud contacts do not hitch.
	var priming: Array[CPUParticles3D]=[]
	for src in [_plumes[0],_sprays[0]]:
		var warm:=CPUParticles3D.new()
		warm.emitting=false
		warm.amount=2
		warm.mesh=src.mesh
		warm.color=Color(0.,0.,0.,0.)
		warm.explosiveness=1.
		warm.preprocess=.05
		warm.speed_scale=.1
		warm.gravity=Vector3.ZERO
		warm.local_coords=true
		warm.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(warm)
		warm.position=car.position+Vector3.UP*1.35
		warm.emitting=true
		priming.append(warm)
	for i in 4: await RenderingServer.frame_post_draw
	for warm in priming: warm.queue_free()

func _emitter(spray: bool) -> CPUParticles3D:
	var emitter:=CPUParticles3D.new()
	emitter.emitting=false
	emitter.amount=86 if spray else 36
	emitter.lifetime=.49 if spray else 1.28
	emitter.local_coords=false
	emitter.spread=47.
	emitter.randomness=.42
	emitter.gravity=Vector3.DOWN*9.81 if spray else Vector3.UP*.58
	emitter.damping_min=.15
	emitter.damping_max=.57
	emitter.scale_amount_min=.42
	emitter.scale_amount_max=1.22
	emitter.scale_amount_curve=Curve.new()
	emitter.scale_amount_curve.add_point(Vector2(0,.52 if spray else .24))
	emitter.scale_amount_curve.add_point(Vector2(.68,.95))
	emitter.scale_amount_curve.add_point(Vector2(1,.4 if spray else 1.))
	emitter.color_ramp=Gradient.new()
	emitter.color_ramp.set_color(0,Color(1.,1.,1.,.85 if spray else .48))
	emitter.color_ramp.set_color(1,Color(1.,1.,1.,0.))
	if spray:
		var bead:=SphereMesh.new()
		bead.radius=.019
		bead.height=.061
		bead.radial_segments=5
		bead.rings=2
		var mat:=StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo=true
		mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.roughness=.73
		bead.material=mat
		emitter.mesh=bead
	else:
		var quad:=QuadMesh.new()
		quad.size=Vector2.ONE*1.79
		var mat:=ShaderMaterial.new()
		mat.shader=preload("res://world/plume.gdshader")
		mat.set_shader_parameter("cloud",Terrain.WEATHER)
		quad.material=mat
		emitter.mesh=quad
	emitter.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	emitter.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(emitter)
	return emitter

func clear() -> void:
	prints.fill(Color.BLACK)
	_dirty=true
	mud=0.
	for i in 4:
		_last[i]=Vector2.INF
		_plumes[i].emitting=false
		_sprays[i].emitting=false

func _roll(p: Vector2) -> void:
	var origin:=p.round()
	var off:=Vector2i((origin-center)*SCALE)
	var next:=Image.create(RES,RES,false,Image.FORMAT_R8)
	var full:=Rect2i(Vector2i.ZERO,Vector2i.ONE*RES)
	var region:=full.intersection(Rect2i(off,full.size))
	if region.has_area():
		next.blit_rect(prints,region,region.position-off)
	prints=next
	center=origin
	_dirty=true
	_countdown=0.

func _stamp(point: Vector2,axis: Vector2,strength: float,phase: float) -> void:
	var uv:=(point-center)*SCALE+Vector2.ONE*RES*.5
	var crossbar:=fmod(absf(phase),.132)<.079
	for k in range(-2,3):
		var at:=(uv+axis*k).round()
		if at.x<0 or at.y<0 or at.x>=RES or at.y>=RES: continue
		var v:=strength*(.6 if abs(k)==2 else 1.)*(1.0 if crossbar or k==0 else .52)
		var old:=prints.get_pixel(int(at.x),int(at.y)).r
		prints.set_pixel(int(at.x),int(at.y),Color(maxf(old,v),0,0))
	_dirty=true

func _physics_process(dt: float) -> void:
	var pos:=Vector2(car.position.x,car.position.z)
	if pos.distance_squared_to(center)>400.0: _roll(pos)
	var speed:=car.linear_velocity.length()
	var wading:=false
	for i in 4:
		var w:=car.wheels[i]
		var p:=Vector2(w.contact.x,w.contact.z)
		var plume:=_plumes[i]
		var spray:=_sprays[i]
		var water:=w.surface==Ground.WATER
		var clay:=w.surface==Ground.MUD
		var loose:=w.surface in [Ground.GRAVEL, Ground.SAND]
		var moving:=maxf(speed,absf(w.spin)*.414)
		var rolling:=w.load_n>65.0 and moving>.25
		var film:=car.wetness>.1 and not water and not clay
		plume.emitting=rolling and (loose or water or film) and moving>2.2
		spray.emitting=rolling and (water or clay or (loose and w.slide>.31) or (film and moving>4.5)) and moving>1.5
		if not rolling:
			_last[i]=Vector2.INF
			continue
		if water:
			wading=true
			mud=maxf(0.,mud-dt*.099)
		if clay:
			mud=minf(1.,mud+dt*(.084+w.slide*.22))
		var axis:=car.basis.rotated(car.basis.y,w.steer)
		var direction:=axis.z*signf(w.spin)
		var anchor:=w.contact+direction*.17+Vector3.UP*.075
		var strength:=clampf(moving*.063+.34*w.slide,0.,1.)
		if water:
			anchor.y=maxf(.015,anchor.y)
		if plume.emitting:
			plume.position=anchor
			plume.color=Color(.57,.66,.68,strength*.91) if water else Color(.59,.47,.33,strength*.75)
			if film: plume.color=Color(.43,.51,.52,strength*.51*car.wetness)
			plume.direction=direction*.7+Vector3.UP*.53
			plume.initial_velocity_min=.25
			plume.initial_velocity_max=1.16+strength*1.2
		if spray.emitting:
			spray.position=anchor
			spray.color=Color(.67,.79,.81,.81) if water else (Color(.193,.122,.069,1.) if clay else Color(.361,.298,.24,1.))
			if film: spray.color=Color(.56,.62,.66,.54*car.wetness)
			spray.direction=(axis.x*signf(w.mount.x)*(.72 if water else .24)+direction*.8+Vector3.UP).normalized()
			spray.initial_velocity_min=.67+strength*.8
			spray.initial_velocity_max=1.29+strength*(5.4 if water else 3.6)
		var leave:=clay or loose or w.surface==Ground.GRASS or (not water and w.slide>.18)
		if not leave:
			_last[i]=Vector2.INF
			continue
		var d:=p.distance_to(_last[i])
		if d<.042: continue
		if d<1.3:
			var steps:=ceili(d*SCALE*1.25)
			var weight:=clampf((.67 if clay else .59)+w.slide*.62+mud*.16,0.,1.)
			var lateral:=Vector2(axis.x.x,axis.x.z)
			for j in steps:
				var t:=(j+1.)/steps
				_stamp(_last[i].lerp(p,t),lateral,weight,w.angle*.424-signf(w.spin)*d*(1.-t))
		_last[i]=p

	_foam=move_toward(_foam,minf(1.,speed*.28) if wading else 0.,dt*2.8)
	map.liquid.set_shader_parameter("wake",_foam)
	map.liquid.set_shader_parameter("direction",-1. if car.speed<-.1 else 1.)
	map.liquid.set_shader_parameter("underbody",car.global_transform.affine_inverse())

func _process(dt: float) -> void:
	map.vehicle_shadow(car.get_global_transform_interpolated().affine_inverse(),car.wheels)
	_countdown-=dt
	if _dirty and _countdown<=0.0:
		_countdown=.042
		_dirty=false
		texture.update(prints)
		map.surface_material.set_shader_parameter("stamp_center",center)

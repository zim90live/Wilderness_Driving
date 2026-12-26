extends Node
## Planar reflection camera. Water is horizontal at world Y = 0. The mirrored
## view has no liquid, rear-view mirrors, rain pane, instruments or HUD.
const WATER_LAYER:=3
var pond:ShaderMaterial
var quality:=1
var _view:=SubViewport.new()
var _mirror:=Camera3D.new()
var _samples:=PackedVector2Array()
var _countdown:=0.
var _next_search:=0.
var _in_frame:=false
var _fade:=0.
var _last_pos:=Vector3.INF
var _last_look:=Vector3.ZERO
var _prev_quality:=-1
var _last_test:=Vector3.INF
var _tested_look:=Vector3.ZERO

func _ready()->void:
	process_priority=20
	_view.name="LakeCamera"
	_view.render_target_update_mode=SubViewport.UPDATE_DISABLED
	_view.positional_shadow_atlas_size=0
	_view.msaa_3d=Viewport.MSAA_DISABLED
	_view.gui_disable_input=true
	_view.mesh_lod_threshold=3.
	_view.size=Vector2i(544,340)
	add_child(_view)
	_mirror.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	_mirror.near=.1
	_mirror.far=710.
	# Ground and treeline on layer 6, vehicle and cabin on layers 5 and 7.
	# Preserve the car's silhouette and moving wheels. A distant tree does
	# not need hundreds of overlapping twig cards for a rippled reflection.
	_mirror.cull_mask=32|16|64|2
	_view.add_child(_mirror)
	_mirror.current=true
	pond.set_shader_parameter("reflected",_view.get_texture())

func sample_shore(heights:Image)->void:
	# The visible surface only covers the inlet and the lake, a fraction
	# of the map. Do not render the extra pass elsewhere.
	for z in range(50,1230,16):
		for x in range(10,950,16):
			if heights.get_pixel(x,z).r<.01:
				_samples.append(Vector2(x*.5-320.,z*.5-320.))

func _visible_water(eye:Vector3,forward:Vector3)->bool:
	if eye.y>.0 and eye.y<61.:
		var at:=Vector2(eye.x,eye.z)
		var look:=Vector2(forward.x,forward.z)
		for p in _samples:
			var r:=p-at
			if r.length_squared()<135.:return true
			if r.length_squared()<10404. and r.dot(look)>r.length()*.25:return true
	return false

func _process(dt:float)->void:
	update_view(dt)

func update_view(dt:float)->void:
	var driver:=get_viewport().get_camera_3d()
	if driver==null:return
	var pose:=driver.global_transform
	var eye:=pose.origin
	var forward:=-pose.basis.z
	_countdown-=dt
	_next_search-=dt
	var needs_test:=eye.distance_squared_to(_last_test)>17. or forward.dot(_tested_look)<.96
	if needs_test or _next_search<=0.:
		_in_frame=quality>0 and _visible_water(eye,forward)
		_next_search=.24
		_last_test=eye
		_tested_look=forward
	_fade=move_toward(_fade,1. if _in_frame else 0.,dt*5.)
	pond.set_shader_parameter("reflection_mix",_fade)
	var refresh:=quality!=_prev_quality or eye.distance_squared_to(_last_pos)>6. or forward.dot(_last_look)<.985
	if _fade<=0. or (_countdown>0. and not refresh):return
	var width:=768 if quality>=2 else 544
	var res:=get_viewport().get_visible_rect().size
	var height:=clampi(roundi(width*res.y/maxf(1.,res.x)),146,864)
	if _view.size!=Vector2i(width,height):_view.size=Vector2i(width,height)
	_prev_quality=quality
	_countdown=1./(52. if quality>=2 else 32.)
	_last_pos=eye
	_last_look=forward
	var flip:=Vector3(1.,-1.,1.)
	var basis:=Basis(pose.basis.x*flip,-pose.basis.y*flip,pose.basis.z*flip)
	_mirror.global_transform=Transform3D(basis,eye*flip)
	# Leave a border outside the game frame for wave distortion and for
	# reprojection during an orbit. The projection below includes this border.
	_mirror.fov=rad_to_deg(2.*atan(tan(deg_to_rad(driver.fov)*.5)*1.21))
	_mirror.keep_aspect=driver.keep_aspect
	# Reproject by world position between updates so the reflected shoreline
	# stays fixed when the main camera pans or the viewport frame rate varies.
	var vp:=_mirror.get_camera_projection()*Projection(_mirror.global_transform.affine_inverse())
	pond.set_shader_parameter("lake_projection",vp)
	_view.render_target_update_mode=SubViewport.UPDATE_ONCE

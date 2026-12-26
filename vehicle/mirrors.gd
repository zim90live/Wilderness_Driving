extends Node3D
## One wide rear camera. Centre and wing mirrors show different crops of its view.
## Updated only while the cabin camera is active.
const Truck=preload("res://physics/truck.gd")
const Chase=preload("res://vehicle/camera.gd")
var player: Truck
var chase: Chase
var viewport:=SubViewport.new()
var instruments:=SubViewport.new()
var face:=preload("res://vehicle/instruments.gd").new()
var rear:=Camera3D.new()
var _timer:=0.
var _visible:=false

func _ready() -> void:
	viewport.size=Vector2i(640,154)
	viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
	viewport.positional_shadow_atlas_size=0
	viewport.msaa_3d=Viewport.MSAA_DISABLED
	viewport.mesh_lod_threshold=3.0
	viewport.gui_disable_input=true
	add_child(viewport)
	rear.fov=36.
	rear.near=.14
	rear.far=313.
	rear.set_cull_mask_value(4,false)
	rear.set_cull_mask_value(6,false)
	rear.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	viewport.add_child(rear)
	rear.current=true
	_make(Vector3(0,1.68-Truck.CG_HEIGHT,-.353),0.,Vector2(.241,.061),.5,.53)
	for side in [-1.,1.]:
		_make(Vector3(side*1.084,1.391-Truck.CG_HEIGHT,-.594),-side*.17,Vector2(.179,.124),.5+.365*side,.253)
	instruments.size=Vector2i(516,218)
	instruments.disable_3d=true
	instruments.gui_disable_input=true
	instruments.render_target_update_mode=SubViewport.UPDATE_DISABLED
	add_child(instruments)
	face.car=player
	instruments.add_child(face)
	var screen:=MeshInstance3D.new()
	var quad:=QuadMesh.new()
	quad.size=Vector2(.279,.118)
	screen.mesh=quad
	var front:=StandardMaterial3D.new()
	front.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	front.albedo_texture=instruments.get_texture()
	front.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR
	screen.material_override=front
	screen.layers=8
	screen.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	screen.basis=Basis(Vector3.UP,-.22)*Basis(Vector3.RIGHT,-.123)
	screen.position=Vector3(0.,1.31-Truck.CG_HEIGHT,-.56)+screen.basis.z*.044
	add_child(screen)
	hide()

func _make(pos: Vector3,angle: float,dimensions: Vector2,center: float,width: float) -> void:
	var pane:=MeshInstance3D.new()
	var mesh:=QuadMesh.new()
	mesh.size=dimensions
	pane.mesh=mesh
	pane.layers=8
	var mat:=StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color=Color(.84,.88,.91)
	mat.albedo_texture=viewport.get_texture()
	mat.uv1_scale=Vector3(-width,width*640./154.*dimensions.y/dimensions.x,1.)
	mat.uv1_offset=Vector3(1.-center+width*.5,(1.-mat.uv1_scale.y)*.5,0.)
	mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR
	pane.material_override=mat
	pane.position=pos
	pane.rotation.y=angle
	pane.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pane)

func _process(dt: float) -> void:
	if chase.mode!=1:
		viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
		instruments.render_target_update_mode=SubViewport.UPDATE_DISABLED
		if visible: hide()
		_timer=0.
		return
	if not visible: show()
	_timer-=dt
	if _timer<=0.:
		_timer=1./26.
		var pose:=player.view_pose()
		rear.global_transform=pose*Transform3D(Basis(Vector3.UP,PI)*Basis(Vector3.RIGHT,-.105),Vector3(0,.81,2.69))
		viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
		face.queue_redraw()
		instruments.render_target_update_mode=SubViewport.UPDATE_ONCE

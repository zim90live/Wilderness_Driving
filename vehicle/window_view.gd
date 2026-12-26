extends Node
## Project the view reflected by a visible window back onto its glazing.
## Each texture is sampled in vehicle coordinates, so stale frames cannot
## smear across the window borders as the body moves. No recursive reflections.
const Sable=preload("res://vehicle/sable.gd")
const REFLECTION_LAYER:=6
var subject:Sable
var quality:=1
var _targets:Array[SubViewport]=[]
var _cameras:Array[Camera3D]=[]
var _counter:=[0.,0.]
var _last:=[Vector3.INF,Vector3.INF]
var _mirror:=[Vector3.INF,Vector3.INF]
var _selector:=[0.,0.]
var _prev:Sable
var _flip:=0

func _ready()->void:
	if DisplayServer.get_name()=="headless":return
	process_mode=Node.PROCESS_MODE_ALWAYS
	process_priority=22
	for i in 2:
		var view:=SubViewport.new()
		view.name=["SideGlass","EndGlass"][i]
		view.render_target_update_mode=SubViewport.UPDATE_DISABLED
		view.size=Vector2i(320,144)
		view.positional_shadow_atlas_size=0
		view.msaa_3d=Viewport.MSAA_DISABLED
		view.mesh_lod_threshold=3.4
		view.gui_disable_input=true
		add_child(view)
		var camera:=Camera3D.new()
		camera.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
		camera.cull_mask=1<<(REFLECTION_LAYER-1)
		camera.far=490.
		view.add_child(camera)
		camera.current=true
		_targets.append(view)
		_cameras.append(camera)

func _process(dt:float)->void:
	if subject==null or _targets.is_empty():return
	var driver:=get_viewport().get_camera_3d()
	if driver==null:return
	if subject!=_prev:
		subject.glass.set_shader_parameter("side_image",_targets[0].get_texture())
		subject.glass.set_shader_parameter("end_image",_targets[1].get_texture())
		_counter=[0.,0.]
		_last=[Vector3.INF,Vector3.INF]
		_selector=[0.,0.]
		_prev=subject
	var pose:=subject.get_global_transform_interpolated()
	if pose.origin.distance_squared_to(subject.global_position)>.64:pose=subject.global_transform
	var eye:=pose.affine_inverse()*driver.global_position
	var relative:=eye-Vector3(0.,.742,.66)
	var size:=relative.length()
	if quality==0 or size<1.65 or size>21. or not subject.is_visible_in_tree():
		subject.glass.set_shader_parameter("panes",Vector2.ZERO)
		return
	var extent:=relative/maxf(.01,size)
	var score_x:=absf(extent.x)*1.48
	var score_z:=absf(extent.z)
	var panes:=Vector2.ZERO
	_flip=1-_flip
	for i in 2:
		_counter[i]-=dt
		var priority:=smoothstep(-.24,.28,(score_x-score_z)*(1. if i==0 else -1.)) if quality==1 else 1.
		if priority<.015:continue
		var s:=signf(relative.x) if i==0 else signf(relative.z)
		var normal:=Vector3(s,.1044,0.).normalized() if i==0 else (Vector3.BACK if s>0. else Vector3(0.,.6151,-1.).normalized())
		var center:=Vector3(.8705*s,.7395,.65) if i==0 else (Vector3(0.,.751,2.278) if s>0. else Vector3(0.,.733,-.697))
		var distance:float=(eye-center).dot(normal)
		var facing:=distance/maxf(.1,eye.distance_to(center))
		if facing<.095:continue
		panes[i]=s*smoothstep(.095,.265,facing)*priority
		var reflected:=eye-normal*(2.*distance)
		var moved:=pose.origin.distance_squared_to(_last[i])>.003 or reflected.distance_squared_to(_mirror[i])>.0007
		var sudden:bool=s!=_selector[i] or pose.origin.distance_squared_to(_last[i])>5. or reflected.distance_squared_to(_mirror[i])>.44
		if not sudden and _flip!=i and _counter[i]>-dt*.9:continue
		if not sudden and (_counter[i]>0. or (not moved and _counter[i]>-.44)):continue
		var cam:=_cameras[i]
		var aim:=pose*center
		var virtual_eye:=pose*reflected
		var up:=pose.basis.y
		if absf(virtual_eye.direction_to(aim).dot(up))>.98: up=pose.basis.z
		cam.look_at_from_position(virtual_eye,aim,up)
		var dist:=virtual_eye.distance_to(aim)
		cam.near=maxf(.045,dist-(1.68 if i==0 else 1.00))
		cam.fov=clampf(rad_to_deg(2.*atan((1.27 if i==0 else .86)/dist)),8.,100.)
		var proj:=cam.get_camera_projection()*Projection(cam.global_transform.affine_inverse()*pose)
		subject.glass.set_shader_parameter("side_projection" if i==0 else "end_projection",proj)
		var res:=Vector2i(432,202) if quality>=2 else Vector2i(288,132)
		var view:=_targets[i]
		if view.size!=res:view.size=res
		view.render_target_update_mode=SubViewport.UPDATE_ONCE
		_last[i]=pose.origin
		_mirror[i]=reflected
		_selector[i]=s
		_counter[i]=1./(32. if quality>=2 else 20.)
	subject.glass.set_shader_parameter("panes",panes)

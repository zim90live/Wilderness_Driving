extends RefCounted
## At chase-camera distances most of the instruments and the driver's gear
## occupy only a few pixels through tinted glass. Group the opaque surfaces
## of each moving assembly into one batch. Keep the original joint poses.
const SWITCH:=2.86
const SHADE=preload("res://vehicle/cabin_lod.gdshader")
static var _cache:Dictionary={}
var detailed:Array[MeshInstance3D]=[]
var simplified:Array[MeshInstance3D]=[]
var enabled:=true

func _collapse(mesh:Mesh)->ArrayMesh:
	var result:=ArrayMesh.new()
	var points:=PackedVector3Array()
	var normals:=PackedVector3Array()
	var tint:=PackedColorArray()
	var indices:=PackedInt32Array()
	for j in mesh.get_surface_count():
		var a:=mesh.surface_get_arrays(j)
		var m:=mesh.surface_get_material(j) as StandardMaterial3D
		if not m:continue
		var pts:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
		var palette:PackedColorArray=a[Mesh.ARRAY_COLOR]
		var order:PackedInt32Array=a[Mesh.ARRAY_INDEX]
		var base:=points.size()
		points.append_array(pts)
		normals.append_array(a[Mesh.ARRAY_NORMAL])
		var color:=m.albedo_color
		for v in palette:
			var light:=.66+.34*v.r
			tint.append(Color(color.r*light,color.g*light,color.b*light,m.roughness))
		for id in order:indices.append(id+base)
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=points
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_COLOR]=tint
	arrays[Mesh.ARRAY_INDEX]=indices
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var mat:=ShaderMaterial.new()
	mat.shader=SHADE
	result.surface_set_material(0,mat)
	result.custom_aabb=mesh.get_aabb()
	return result

func add(part:Node3D)->void:
	if DisplayServer.get_name()=="headless":return
	for child:MeshInstance3D in part.find_children("*","MeshInstance3D",true,false):
		var source:=child.mesh
		if source.get_surface_count()<3:continue
		if not _cache.has(source):_cache[source]=_collapse(source)
		var far:=MeshInstance3D.new()
		far.name="Exterior"
		far.mesh=_cache[source]
		far.layers=child.layers
		far.visibility_range_begin=SWITCH
		far.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		child.visibility_range_end=SWITCH
		child.add_child(far)
		detailed.append(child)
		simplified.append(far)

func configure(active:bool)->void:
	if enabled==active:return
	enabled=active
	for item in detailed:item.visibility_range_end=SWITCH if active else 0.
	for item in simplified:item.visible=active

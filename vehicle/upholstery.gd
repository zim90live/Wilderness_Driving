extends RefCounted
const TEXTILE=preload("res://vehicle/upholstery.gdshader")
const TRIM=preload("res://assets/sable/trim.res")
const CLOTH:=[&"CanvasNavy",&"CanvasYoke",&"CanvasShadow",&"Cordura",&"FieldCloth",&"CopperBand",&"Harness",&"Gaiter"]
const LEATHER:=[&"OiledLeather",&"Suede",&"GripLeather",&"GripPanel"]
const MOULD:=[&"EPDM",&"Composite"]
static func apply(root:Node3D,handwheel:=false)->void:
	for part:MeshInstance3D in root.find_children("*","MeshInstance3D",true,false):
		for i in part.mesh.get_surface_count():
			var source:=part.mesh.surface_get_material(i) as StandardMaterial3D
			if source==null:continue
			var id:=StringName(source.resource_name)
			var cloth:=id in CLOTH
			var leather:=id in LEATHER
			if not (cloth or leather or id in MOULD):continue
			var mat:=ShaderMaterial.new()
			mat.shader=TEXTILE
			mat.set_shader_parameter("trim",TRIM)
			mat.set_shader_parameter("pigment",source.albedo_color)
			mat.set_shader_parameter("gloss",1.-source.roughness)
			mat.set_shader_parameter("weave",1. if cloth else 0.)
			mat.set_shader_parameter("density",8.8 if cloth else (10.8 if leather else (9.7 if handwheel else 8.2)))
			mat.set_shader_parameter("gain",.66 if leather else (.86 if cloth or handwheel else .38))
			part.set_surface_override_material(i,mat)

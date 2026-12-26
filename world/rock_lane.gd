extends StaticBody3D
## Calibrated narrow ribs on a shared level deck. Width allows the player
## to straddle, place a tyre on top, or take a clean line around a rib.
const Z:=197.
const DECK:=9.11
const RESCUE:=-23.
const RESCUE_HEIGHT:=.548
const STONES:=[
	Vector4(-105.,.224,.13,.148),Vector4(-89.,.268,.22,.148),
	Vector4(-73.,.308,.47,.148),Vector4(-57.,.361,.39,.148),
	Vector4(-41.,.422,.587,.286),Vector4(RESCUE,RESCUE_HEIGHT,.70,.591)
]
const POSTS:=[-82.,-62.,-44.,-28.,-6.]
const START:=-115.
const END:=7.
const WIDTH:=6.04
var render:=true
var mat:ShaderMaterial
var _st:SurfaceTool

func _ready()->void:
	set_meta(&"rock",true)
	# Solid foundation. Small entry and exit ramps suit the underlying
	# gravel height. All rib heights are measured from the deck top.
	_box(Vector3((START+END)*.5,DECK-.135,Z),Vector3(END-START,.27,WIDTH),0.)
	for i in [-1.,1.]:
		var s:=float(i)
		var x:=START if s<0. else END
		var tilt:=-s*atan2(.182,2.55)
		var at:=Vector3(x+s*1.255,DECK-.169,Z)
		_box(at,Vector3(2.576,.156,WIDTH),tilt)
	for i in STONES.size():_ridge(STONES[i],i==STONES.size()-1)

func _box(at:Vector3,size_m:Vector3,angle:float)->void:
	var box:=BoxShape3D.new()
	box.size=size_m
	box.margin=.003
	var collision:=CollisionShape3D.new()
	collision.shape=box
	collision.position=at
	collision.rotation.z=angle
	add_child(collision)
	if render:
		var node:=MeshInstance3D.new()
		node.mesh=BoxMesh.new()
		node.material_override=mat
		node.position=at
		node.rotation.z=angle
		node.scale=size_m
		add_child(node)

func _face(a:Vector3,b:Vector3,c:Vector3,normal:Vector3)->void:
	if (c-a).cross(b-a).dot(normal)<0.:
		var tmp:=b
		b=c
		c=tmp
	_st.set_normal(normal)
	_st.add_vertex(a)
	_st.add_vertex(b)
	_st.add_vertex(c)

func _ridge(profile:Vector4,block:bool)->void:
	var origin:=Vector3(profile.x,DECK,Z)
	var h:=profile.y
	var lip:=profile.z
	var w:=profile.w
	var slope:=.287 if block or h>.4 else .679
	var outline:=[Vector2(-.082,lip+slope),Vector2(h*.51,lip+slope*.64),
		Vector2(h-.031,lip+slope*.26),Vector2(h,lip)]
	var pts:=PackedVector3Array()
	var outer:=Vector3((lip+slope)*2.,1.,w*2.)
	var last:=PackedVector3Array()
	if render:
		_st=SurfaceTool.new()
		_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p:Vector2 in outline:
		var a:=p.y
		var corner:=minf(w*.205,a*.18)
		var border:=PackedVector3Array([
			Vector3(a-corner,p.x,-w),Vector3(a,p.x,-w+corner),
			Vector3(a,p.x,w-corner),Vector3(a-corner,p.x,w),
			Vector3(-a+corner,p.x,w),Vector3(-a,p.x,w-corner),
			Vector3(-a,p.x,-w+corner),Vector3(-a+corner,p.x,-w)])
		pts.append_array(border)
		if render and not last.is_empty():
			for i in 8:
				var j:=(i+1)%8
				var a1:=last[i]/outer
				var a2:=last[j]/outer
				var b1:=border[i]/outer
				var b2:=border[j]/outer
				var n:=(b1-a1).cross(a2-a1).normalized()
				if n.dot(a1-Vector3.UP*p.x)<0:n=-n
				_face(a1,a2,b2,n)
				_face(a1,b2,b1,n)
		last=border
	var shape:=ConvexPolygonShape3D.new()
	shape.margin=.004
	shape.points=pts
	var col:=CollisionShape3D.new()
	col.position=origin
	col.shape=shape
	add_child(col)
	if render:
		for i in 8:
			_face(Vector3.UP*h,last[i]/outer,last[(i+1)%8]/outer,Vector3.UP)
		_st.index()
		var node:=MeshInstance3D.new()
		node.mesh=_st.commit()
		node.material_override=mat
		node.position=origin
		node.scale=outer
		add_child(node)
		_st=null


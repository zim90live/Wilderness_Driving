extends RefCounted
## Fractured, slightly chamfered blocks. Each stone is an intersection of
## joint planes. Its exact hull supplies the collision points. The small
## bevel, less than 2 cm on a 1 m block, is the only visual inset.
const EPS:=.00002
var hull:=ConvexPolygonShape3D.new()
var mesh:ArrayMesh
var distant:ArrayMesh
var _plain:=SurfaceTool.new()
var vertices:=PackedVector3Array()
var faces:Array[Plane]=[]
var _creases:=PackedVector3Array()
var _r:=RandomNumberGenerator.new()
var _surface:=SurfaceTool.new()
var bevel:=.014
var _origin:Vector3
var _tangent:Vector3
var _out:Vector3

func _init(variant:int,material:Material,small:=false)->void:
	_r.seed=426931+variant*731
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_surface.set_material(material)
	_plain.begin(Mesh.PRIMITIVE_TRIANGLES)
	_plain.set_material(material)
	var scale:Vector3=[Vector3(1.,.76,.85),Vector3(1.03,.61,.88),Vector3(.86,.95,.91),Vector3(1.,.71,.89)][variant]
	if small:bevel=0.
	var lateral:=6 if small else 8
	for i in lateral:
		var a:=TAU*(float(i)+_r.randf_range(-.23,.23))/lateral
		var angle:=Vector3(cos(a),_r.randf_range(-.30,.31),sin(a))
		_plane(angle,scale,_r.randf_range(.825,1.02))
	var slope:Vector2=[Vector2(.10,-.15),Vector2(.24,.13),Vector2(-.28,.19),Vector2(.13,.10)][variant]
	for s:float in [-1.,1.]:
		_plane(Vector3(slope.x,1.,slope.y)*s,scale,.94)
		var cuts:=2 if small else (5 if s>0. else 4)
		for j in cuts:
			var a:=TAU*(float(j)+_r.randf_range(-.31,.31)+s*.46)/cuts
			var cut:=Vector3(cos(a),s*_r.randf_range(.51,1.33),sin(a))
			_plane(cut,scale,_r.randf_range(.865,1.09))
	if not small:
		for i in 7:
			var n:=Vector3(_r.randfn(),_r.randf_range(.05,.69),_r.randfn()).normalized()
			_plane(n,scale,_r.randf_range(.92,1.05))
	# A joint barely grazing the hull produces sliver triangles and may
	# cut one previous facet down to a speck. Drop that joint first.
	for i in range(faces.size()-1,lateral+1,-1):
		var active:=faces.duplicate()
		active.remove_at(i)
		var penetration:=0.
		for v in Geometry3D.compute_convex_mesh_points(active):
			penetration=maxf(penetration,faces[i].distance_to(v))
		if penetration<.029:faces.remove_at(i)
	# Remove coincident points at high-order intersections before building
	# each perimeter. The visual faces and convex collider share this list.
	for v in Geometry3D.compute_convex_mesh_points(faces):
		var distinct:=true
		for p in vertices:
			if p.distance_squared_to(v)<EPS*EPS:
				distinct=false
				break
		if distinct:vertices.append(v)
	hull.points=vertices
	for v in vertices:
		var n:=Vector3.ZERO
		for plane in faces:
			if absf(plane.distance_to(v))<EPS:n+=plane.normal
		_creases.append(n.normalized())
	for p in faces:_facet(p)
	_surface.index()
	mesh=_surface.commit()
	_plain.index()
	distant=_plain.commit()

func _plane(n:Vector3,scale:Vector3,d:float)->void:
	n=n.normalized()/scale
	faces.append(Plane(n.normalized(),d/n.length()))

func _angle(a:int)->float:
	var direction:=vertices[a]-_origin
	return atan2(_out.dot(direction),_tangent.dot(direction))

func _facet(p:Plane)->void:
	var indices:Array[int]=[]
	_origin=Vector3.ZERO
	for i in vertices.size():
		if absf(p.distance_to(vertices[i]))<EPS:
			_origin+=vertices[i]
			indices.append(i)
	if indices.size()<3:return
	_origin/=indices.size()
	_tangent=(vertices[indices[0]]-_origin).normalized()
	_out=_tangent.cross(p.normal)
	indices.sort_custom(func(a:int,b:int)->bool:return _angle(a)<_angle(b))
	var light:=_r.randf_range(.74,1.)
	# Far triangles reuse the hull. Same silhouette, normals and planes
	# with the sub-pixel edge bevels omitted.
	for j in range(1,indices.size()-1):
		for v:int in [indices[0],indices[j],indices[j+1]]:
			_plain.set_color(Color(light,light,light))
			_plain.set_normal(p.normal.lerp(_creases[v],.18).normalized())
			_plain.add_vertex(vertices[v])
	var rim:=PackedVector3Array()
	var corner:=PackedVector3Array()
	for j in indices:
		var position:=vertices[j]
		var dist:=maxf(.0001,position.distance_to(_origin))
		rim.append(position.lerp(_origin,minf(.52,bevel*2.1/dist)))
		corner.append(position*(1.-bevel*.88))
	for j in indices.size():
		var k:=(j+1)%indices.size()
		var a:=_creases[indices[j]]
		var b:=_creases[indices[k]]
		var n1:=p.normal.lerp(a,.18).normalized()
		var n2:=p.normal.lerp(b,.18).normalized()
		_emit(_origin,p.normal,light)
		_emit(rim[j],n1,light)
		_emit(rim[k],n2,light)
		if bevel<=0.:continue
		_emit(rim[j],n1,light)
		_emit(corner[j],a,1.)
		_emit(corner[k],b,1.)
		_emit(rim[j],n1,light)
		_emit(corner[k],b,1.)
		_emit(rim[k],n2,light)

func _emit(v:Vector3,n:Vector3,tone:float)->void:
	_surface.set_color(Color(tone,tone,tone))
	_surface.set_normal(n)
	_surface.add_vertex(v)

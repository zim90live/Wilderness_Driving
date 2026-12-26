extends Node3D
## Seeded placement, batched by cell. Tree and boulder colliders don't follow LOD.
const Terrain = preload("res://world/terrain.gd")
const LEAF = preload("res://world/foliage.gdshader")
const ROCK = preload("res://world/mineral.gdshader")
const Formation=preload("res://world/formation.gd")
const BARK:Image=preload("res://assets/valley/bark.res")
const GRANITE:Image=preload("res://assets/valley/granite.res")
const MASKS = [preload("res://assets/valley/spray.png"), preload("res://assets/valley/fir.png"), preload("res://assets/valley/tuft.png"), preload("res://assets/valley/scrub.png")]
const ASPEN = [preload("res://assets/valley/leaf.png"),preload("res://assets/valley/aspen.png")]
const CELL := 40
var rng := RandomNumberGenerator.new()
var terrain: Terrain
var trunk: ArrayMesh
var blocks:Array[Formation]=[]
var chip:ArrayMesh
var trees: ArrayMesh
var firs: ArrayMesh
var grass: ArrayMesh
var brush: ArrayMesh
var poplar: ArrayMesh
var crowns: ArrayMesh
var trunks: ArrayMesh
var deciduous:=0
var _riparian:Array[Transform3D]=[]
var trunk_shape := CylinderShape3D.new()
var _minerals:Array[ShaderMaterial]=[]
var _bark_texture:ImageTexture
var _rain:=-1.
var anchors := PackedVector3Array()
var counts := Vector3i.ZERO
var render := true
var _near_materials:Array[ShaderMaterial]=[]
var _green:Array[ShaderMaterial]=[]
var _reflected:Array[Transform3D]=[]
var _reflected_rocks:Array[Transform3D]=[]

func sightline(center:Vector3)->void:
	for material in _near_materials: material.set_shader_parameter("vehicle",center)
	if _rain!=terrain.wetness:
		_rain=terrain.wetness
		for material in _minerals:material.set_shader_parameter("rain",_rain)
		for material in _green:material.set_shader_parameter("rain",_rain)

func _ready() -> void:
	rng.seed = 247015
	terrain = get_parent()
	var bedrock:=_mineral(false)
	for i in 3:blocks.append(Formation.new(i,bedrock))
	chip=Formation.new(3,bedrock,true).distant
	trunk_shape.height = 8.0
	trunk_shape.radius = .166
	_bark_texture=ImageTexture.create_from_image(BARK)
	trunk = _stem()
	trunks=trunk.duplicate()
	var white:=_mineral(true)
	white.set_shader_parameter("hardwood",true)
	trunks.surface_set_material(0,white)
	poplar=_aspen()
	crowns=_cross(1,6.25,14.2,2,true)
	trees = _conifer()
	firs = _cross(1,6.9,14.7,2)
	grass = _cross(2,1.19,.61,3)
	brush = _cross(3,1.64,1.23,4)
	for z in range(-320,320,CELL):
		for x in range(-320,320,CELL):
			_cell(x,z)
	if render and not _reflected.is_empty():
		# Reuse the distant silhouette texture at all distances in glazing.
		# A single draw replaces individual stems, needles and undergrowth.
		var proxy:=firs.duplicate() as ArrayMesh
		var material:=_leaf(1)
		material.set_shader_parameter("kind",4)
		proxy.surface_set_material(0,material)
		_batch(proxy,_reflected,Vector3.ZERO,0.,false,0.,32)
		_reflected.clear()
		var poplars:=crowns.duplicate() as ArrayMesh
		var broad:=_leaf(1,true)
		broad.set_shader_parameter("kind",4)
		poplars.surface_set_material(0,broad)
		_batch(poplars,_riparian,Vector3.ZERO,0.,false,0.,32)
		_riparian.clear()
		# Coarse boulder silhouettes prevent rocks popping out of the windows
		# on the pass. Keep the same offsets and rotations as the full LOD.
		var block:=SphereMesh.new()
		block.radius=.984
		block.height=1.57
		block.radial_segments=6
		block.rings=2
		var shale:=StandardMaterial3D.new()
		shale.albedo_color=Color("716754")
		shale.roughness=1.
		block.material=shale
		_batch(block,_reflected_rocks,Vector3.ZERO,0.,false,0.,32)
		_reflected_rocks.clear()

func _leaf(kind: int,hardwood:=false) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = LEAF
	_green.append(mat)
	mat.set_shader_parameter("leaves",ASPEN[kind] if hardwood else MASKS[kind])
	mat.set_shader_parameter("hardwood",hardwood)
	if terrain.canopy_tex:mat.set_shader_parameter("canopy",terrain.canopy_tex)
	mat.set_shader_parameter("kind",kind)
	if kind!=1: _near_materials.append(mat)
	if kind == 2:
		mat.set_shader_parameter("tint",Vector3(.297,.321,.151))
		mat.set_shader_parameter("highlight",Vector3(.27,.217,.126))
	elif kind == 3:
		mat.set_shader_parameter("tint",Vector3(.198,.248,.072))
		mat.set_shader_parameter("highlight",Vector3(.253,.237,.083))
	else:
		mat.set_shader_parameter("tint",Vector3(.122,.176,.139))
		mat.set_shader_parameter("highlight",Vector3(.145,.153,.071))
	return mat

func _mineral(is_bark: bool) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = ROCK
	mat.set_shader_parameter("rock_data",_bark_texture if is_bark else ImageTexture.create_from_image(GRANITE))
	mat.set_shader_parameter("dirt",Terrain.EARTH)
	mat.set_shader_parameter("grit",Terrain.GRIT)
	mat.set_shader_parameter("bark",is_bark)
	_minerals.append(mat)
	return mat

func _quad(st: SurfaceTool, a: Vector3,b: Vector3,c: Vector3,d: Vector3,normal: Vector3,tint := 1.0) -> void:
	st.set_color(Color(tint,tint,tint))
	st.set_normal(normal)
	var vertices := [a,b,c,d]
	var uv := [Vector2(0,1),Vector2(1,1),Vector2(1,0),Vector2(0,0)]
	for i in [0,1,2,0,2,3]:
		st.set_uv(uv[i])
		st.add_vertex(vertices[i])

func _cross(kind: int,width: float,height: float,n: int,hardwood:=false) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n:
		var side := Vector3.RIGHT.rotated(Vector3.UP,PI*i/n)*width*.5
		var low := Vector3.DOWN*(1.21 if kind==1 else .215)
		var high := Vector3.UP*height
		_quad(st,low-side,low+side,high+side,high-side,Vector3.UP)
	st.index()
	st.set_material(_leaf(kind,hardwood))
	return st.commit()

func _limb(st:SurfaceTool,a:Vector3,b:Vector3,side:Vector3,rise:Vector3,normal:Vector3,shade:float)->void:
	var path:=[a,a.lerp(b,.48)+rise,b]
	var lateral:=[side*.92,side,side*.93]
	for j in 2:
		for index in [0,1,3,0,3,2]:
			var right:int=index%2
			var k:int=j+(index>>1)
			var u:=float(right)*2.-1.
			var n:Vector3=(normal+side.normalized()*u*.39+Vector3.UP*(.23*k-.19)).normalized()
			var ambient:=clampf(shade*(.72+.16*k),.09,1.)
			st.set_color(Color(ambient,ambient,ambient))
			st.set_normal(n)
			st.set_uv(Vector2(right,1.-k*.5))
			st.add_vertex(path[k]+lateral[k]*u)

func _stem()->ArrayMesh:
	# Concentrate the rings around the buttress. The higher part is nearly
	# conical and hidden between the boughs.
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var levels:=[-6.,-5.56,-5.32,-5.06,-4.68,-4.12,-2.,6.]
	const N:=12
	for i in N:
		for j in levels.size()-1:
			for d:int in [0,3,2,0,1,3]:
				var u:=(i+d%2)/float(N)
				var h:float=levels[j+(d>>1)]
				var side:=Vector3(cos(TAU*u),0.,sin(TAU*u))
				st.set_normal((side+Vector3.UP*.0148).normalized())
				st.set_uv(Vector2(u,.5-h/12.))
				st.add_vertex(Vector3.UP*h+side*lerpf(.207,.03,.5+h/12.))
	st.index()
	st.set_material(_mineral(true))
	return st.commit()

func _conifer() -> ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Keep exactly four draws of the placement stream per limb. Tree,
	# stone and grass locations then remain identical across meshing changes.
	for i in 86:
		var k:=i/85.
		var axis:=Vector3.BACK.rotated(Vector3.UP,float(i)*2.4+rng.randf_range(-.22,.22))
		var right:=axis.cross(Vector3.UP)
		var start:=Vector3.UP*(1.84+k*11.78+rng.randf_range(-.27,.27))
		var size:=(2.89*pow(1.-k,.655)+.22)*rng.randf_range(.54,1.21)
		var droop:=rng.randf_range(.06,.49)
		var y:=.058+k*.589+(.106*k-droop*(1.03-k*.68))*size
		var tip:=start+axis*size+Vector3.UP*y
		var dip:=Vector3.DOWN*(.108+.063*absf(sin(17.*i)))*size
		var bow:=right*(.137*size*sin(1.74*i))+dip
		var normal:=(axis*1.08+Vector3.UP*1.14).normalized()
		var tint:=.68+.24*k+.10*sin(i*43.1)
		_limb(st,start,tip,right*(size*.404+.047),bow,normal,tint)
		var sign_v:=1. if i%2 else -1.
		var slant:=(right*.41*sign_v+Vector3.UP*.90)*(.243*size+.264)
		_limb(st,start,tip+right*.14*size,slant,bow,(axis+right*.25+Vector3.UP).normalized(),tint*.86)
		if i%4!=3 and size>.55:
			for side:float in [-1.,1.]:
				var from:=start.lerp(tip,.38)+bow*.82
				var end:=start.lerp(tip,.72)+right*side*size*.41+Vector3.DOWN*size*(.22+.10*sign_v)
				var spread:=(right*.58+axis*(-side*.74)+Vector3.UP*.33)*(.195*size+.071)
				_quad(st,from-spread,from+spread,end+spread,end-spread,(axis+Vector3.UP+right*side*.5).normalized(),tint*.77)
	st.index()
	st.set_material(_leaf(0))
	return st.commit()

func _aspen()->ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var gen:=RandomNumberGenerator.new()
	gen.seed=49503
	for i in 54:
		var k:=i/53.
		var axis:=Vector3.BACK.rotated(Vector3.UP,float(i)*2.40+gen.randf_range(-.28,.28))
		var right:=axis.cross(Vector3.UP)
		var start:=Vector3.UP*(3.65+k*8.32+gen.randf_range(-.25,.25))
		var reach:=(1.98+sin(k*3.6)*.59)*gen.randf_range(.64,1.26)*(1.-.81*k**4)
		var lift:=gen.randf_range(1.29,2.68)+.32*k
		var end:=start+axis*reach+Vector3.UP*lift
		var bow:=Vector3.DOWN*lift*.19+right*gen.randf_range(-.36,.36)
		var span:=gen.randf_range(.58,1.17)*(1.-.46*k**3)
		var n:=(axis*.73+Vector3.UP).normalized()
		var shade:=gen.randf_range(.47,.79)+.17*k
		_limb(st,start,end,right*span,bow,n,shade)
		var diagonal:=(Vector3.UP*reach-axis*lift).normalized()
		_limb(st,start,end+right*.17,diagonal*span*.84,bow,n,shade*.97)
	st.index()
	st.set_material(_leaf(0,true))
	return st.commit()

func _batch(mesh: Mesh, transforms: Array[Transform3D], origin: Vector3, limit: float, shadows: bool, begin := 0.0,layers:=1) -> void:
	if transforms.is_empty() or not render:
		return
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.instance_count = transforms.size()
	for i in transforms.size():
		batch.set_instance_transform(i,transforms[i])
	var node := MultiMeshInstance3D.new()
	node.layers=layers
	node.position = origin
	node.multimesh = batch
	node.visibility_range_end = limit
	node.visibility_range_begin = begin
	node.visibility_range_end_margin = 0.0 if limit==76. else 2.0
	if not shadows:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)

func _collide(body: StaticBody3D, shape: Shape3D, pose: Transform3D) -> void:
	var col := CollisionShape3D.new()
	col.shape = shape
	col.transform = pose
	body.add_child(col)

func _cell(x: int,z: int) -> void:
	var origin := Vector3(x+CELL/2,0,z+CELL/2)
	var needles: Array[Transform3D] = []
	var logs: Array[Transform3D] = []
	var broad:Array[Transform3D]=[]
	var white:Array[Transform3D]=[]
	var rocks: Array[Transform3D] = []
	var ledges: Array[Transform3D] = []
	var crags: Array[Transform3D] = []
	var chips: Array[Transform3D] = []
	var tufts: Array[Transform3D] = []
	var shrubs: Array[Transform3D] = []
	var body := StaticBody3D.new()
	body.position = origin
	body.set_meta(&"rock",true)
	var forest := rng.randf_range(.45,1.42)
	for j in 720:
		var px := x + rng.randf()*CELL
		var pz := z + rng.randf()*CELL
		var ix := roundi(px*2)+640
		var iz := roundi(pz*2)+640
		var mask := terrain.soil.get_pixel(ix,iz)
		var road := terrain.land.get_pixel(ix,iz)
		var h := terrain.height(px,pz)
		if road.r>.02 or h<-.17 or (px>-141 and px<167 and pz>144 and pz<238):
			continue
		var here := Vector3(px,h,pz) - origin
		var rotation_y := rng.randf()*TAU
		var size := rng.randf_range(.54,1.35)
		if j<64:
			if mask.r>.025 or h<.69 or road.b<.371 or rng.randf() > mask.b*forest:
				continue
			if h>53: size *= .66
			var pose := Transform3D(Basis(Vector3.UP,rotation_y).scaled(Vector3.ONE*size),here)
			# Small groves in the wetter lowlands. No extra random calls so
			# trunks, winch targets and later rocks keep their exact locations.
			var grove:=sin(px*.093+.46*cos(pz*.16))+.75*sin(pz*.116+px*.019)+.27*sin(px*.34+pz*.35)
			var is_poplar:=h<33. and grove>.53+h*.018
			if is_poplar:
				broad.append(pose)
				white.append(pose.translated(Vector3.UP*size*5.48))
				deciduous+=1
				if render:_riparian.append(pose.translated(origin))
			else:
				needles.append(pose)
				logs.append(pose.translated(Vector3.UP*size*5.48))
				if render:_reflected.append(pose.translated(origin))
			anchors.append(origin+here+Vector3.UP*.85)
			_collide(body,trunk_shape,pose.translated(Vector3.UP*size*3.35))
		elif j<90:
			if mask.r>.16 or road.b<.315:
				continue
			size = pow(rng.randf(),2.7)*2.26+.24
			if road.b<.45: size = minf(size,.72)
			var pose := Transform3D(Basis(Vector3.UP,rotation_y).scaled(Vector3.ONE*size),here-Vector3.UP*.235*size)
			var type:=posmod(j+x-z,3)
			match type:
				0:rocks.append(pose)
				1:ledges.append(pose)
				2:crags.append(pose)
			if render and size>.59:_reflected_rocks.append(pose.translated(origin))
			_collide(body,blocks[type].hull,pose)
		elif j<195:
			if mask.r>.19 or mask.b<.29 or road.b<.253 or h<.24:
				continue
			size *= rng.randf_range(.45,1.32)
			shrubs.append(Transform3D(Basis(Vector3.UP,rotation_y).scaled(Vector3.ONE*size),here))
		else:
			var road_edge := road.b<.34
			if mask.r>.91 and rng.randf()>.12:
				continue
			if road_edge or mask.b<.27:
				var r := rng.randf_range(.026,.146)*(1.-mask.r*.64)
				chips.append(Transform3D(Basis(Vector3.UP,rotation_y).scaled(Vector3(r,r*.59,r*.85)),here))
			if h<.095 or mask.r>.76 or (mask.b<.25 and not road_edge):
				continue
			var patches := 6 if road_edge else 3
			for k in patches:
				var pos := here+Vector3(rng.randf_range(-.53,.53),0,rng.randf_range(-.53,.53))
				pos.y = terrain.height(pos.x+origin.x,pos.z+origin.z)
				var r := size*(.31+mask.b)*rng.randf_range(.53,1.25)
				tufts.append(Transform3D(Basis(Vector3.UP,rotation_y+k*.7).scaled(Vector3.ONE*r),pos))
	if body.get_child_count()>0:
		add_child(body)
	else:
		body.free()
	_batch(trunk,logs,origin,99,true)
	_batch(trees,needles,origin,98,true)
	_batch(firs,needles,origin,498,false,13)
	_batch(trunks,white,origin,99.,true)
	_batch(poplar,broad,origin,98.,true)
	_batch(crowns,broad,origin,498.,false,13.)
	for j in 3:
		var group:Array[Transform3D]=[rocks,ledges,crags][j]
		_batch(blocks[j].mesh,group,origin,76.,true)
		_batch(blocks[j].distant,group,origin,204.,false,76.)
	_batch(chip,chips,origin,58,false)
	_batch(grass,tufts,origin,78,false)
	_batch(brush,shrubs,origin,124,true)
	counts += Vector3i(needles.size()+broad.size(),rocks.size()+ledges.size()+crags.size(),tufts.size())

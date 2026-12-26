extends Node3D
## Trail signs, survey poles, ranger station and test equipment. Geometry is batched.
const Terrain = preload("res://world/terrain.gd")
const Route = preload("res://world/route.gd")
const Stage = preload("res://world/stage.gd")
const RED := Color("dd4a1c")
const YELLOW := Color("ec9b34")
const WHITE := Color("ded7bf")
const WOOD := Color("614332")
const STEEL := Color("282d2c")
const INK := Color("162322")
const SILVER := Color("858881")
var anchors:=PackedVector3Array()
var map: Terrain
var _batches := {}
var _cube := BoxMesh.new()
var _pole := CylinderMesh.new()
var _solids := StaticBody3D.new()
var _font := SystemFont.new()
var pennant:=ShaderMaterial.new()
var flags:=MultiMesh.new()
var staffs:=MultiMesh.new()
var _index:=0

func _ready() -> void:
	map=get_parent()
	_font.font_names=PackedStringArray(["Avenir Next Condensed","Arial","Noto Sans"])
	_font.font_weight=800
	for mesh: Mesh in [_cube,_pole]:
		var material := StandardMaterial3D.new()
		material.vertex_color_use_as_albedo=true
		material.roughness=.81
		mesh.material=material
	_pole.height=1.0
	_pole.bottom_radius=.5
	_pole.top_radius=.5
	_pole.radial_segments=12
	_pole.rings=1
	add_child(_solids)
	_recovery_posts()
	_gates()
	_base()
	_range()
	for key in _batches:
		var items: Array = _batches[key]
		var batch := MultiMesh.new()
		batch.transform_format=MultiMesh.TRANSFORM_3D
		batch.use_colors=true
		batch.mesh=_pole if key.z==1 else _cube
		batch.instance_count=items.size()
		for i in items.size():
			batch.set_instance_transform(i,items[i][0])
			batch.set_instance_color(i,items[i][1])
		var inst := MultiMeshInstance3D.new()
		inst.layers=33
		inst.multimesh=batch
		inst.visibility_range_end=228
		add_child(inst)
	_batches.clear()

func _part(p: Vector3,size: Vector3,color: Color,basis := Basis.IDENTITY,tube := false) -> void:
	var key := Vector3i(floori(p.x/92),floori(p.z/92),int(tube))
	if not _batches.has(key):
		_batches[key]=[]
	_batches[key].append([Transform3D(basis*Basis.from_scale(size),p),color])

func _box(p: Vector3,size: Vector3,basis := Basis.IDENTITY) -> void:
	var shape := BoxShape3D.new()
	shape.size=size
	var col := CollisionShape3D.new()
	col.shape=shape
	col.transform=Transform3D(basis,p)
	_solids.add_child(col)

func _text(at: Vector3,rot: Basis,value: String,h: float,ink := WHITE) -> void:
	var label := Label3D.new()
	label.text=value
	label.font=_font
	label.font_size=96
	label.pixel_size=h/96.0
	label.outline_size=0
	label.shaded=true
	label.modulate=ink
	label.double_sided=false
	label.visibility_range_end=62
	label.transform=Transform3D(rot,at)
	add_child(label)

func _point(x: float,z: float) -> Vector3:
	return Vector3(x,map.height(x,z),z)

func _gates() -> void:
	var fabric:=PlaneMesh.new()
	fabric.orientation=PlaneMesh.FACE_Z
	fabric.size=Vector2(.512,1.943)
	fabric.subdivide_width=6
	fabric.subdivide_depth=12
	pennant.shader=preload("res://world/pennant.gdshader")
	fabric.material=pennant
	var post:=CylinderMesh.new()
	post.height=3.18
	post.bottom_radius=.026
	post.top_radius=.018
	post.radial_segments=8
	post.rings=3
	post.material=pennant
	staffs.mesh=post
	flags.mesh=fabric
	for group:MultiMesh in [flags,staffs]:
		group.transform_format=MultiMesh.TRANSFORM_3D
		group.use_custom_data=true
		group.instance_count=Stage.GATES.size()*2
		var panels:=MultiMeshInstance3D.new()
		panels.layers=33
		panels.multimesh=group
		add_child(panels)
	for j in Stage.GATES.size():
		var k: int = Stage.GATES[j]
		var pose := map.gate_pose(k)
		var rot := Basis(Vector3.UP,pose.basis.get_euler().y)
		for sign_x in [-1.,1.]:
			var pos: Vector3 = pose.origin+rot.x*sign_x*(Stage.Gate.REGULAR if k!=0 else Stage.Gate.FINISH)
			pos.y=map.height(pos.x,pos.z)
			_marker(pos,rot,sign_x,j+1 if k else 0)
	# Slim roadside stakes and warning chevrons outline the lane in both directions.
	for i in range(14,Route.POINTS.size()-12,14):
		var p := Route.POINTS[i]
		var heading := (Route.POINTS[i+2]-Route.POINTS[i-2]).normalized()
		var r := Basis.looking_at(Vector3(heading.x,0,heading.y))
		var bend := (p-Route.POINTS[i-9]).angle_to(Route.POINTS[i+9]-p)
		var side := -signf(bend) if absf(bend)>.35 else (-1. if i%28==0 else 1.)
		var hit := p+Vector2(r.x.x,r.x.z)*side*3.36
		var a := _point(hit.x,hit.y)
		_part(a+Vector3.UP*.44,Vector3(.089,1.16,.086),WOOD,r)
		_part(a+Vector3.UP*.934,Vector3(.094,.15,.089),WHITE,r)
		_part(a+Vector3.UP*.901,Vector3(.096,.057,.093),RED,r)
		if absf(bend)>.46:
			_part(a+Vector3.UP*.982,Vector3(.512,.612,.053),INK,r)
			for t in [-1.,1.]:
				var arrow := r*Basis(Vector3.BACK,t*side*.83)
				_part(a+r.z*.035+Vector3.UP*(.982+t*.095),Vector3(.34,.084,.026),YELLOW,arrow)

func _marker(a: Vector3,rot: Basis,s: float,number: int) -> void:
	staffs.set_instance_transform(_index,Transform3D(rot,a+Vector3.UP*1.46))
	staffs.set_instance_custom_data(_index,Color(s,number,1.,1.))
	_part(a+Vector3.UP*.102,Vector3(.294,.206,.294),INK,rot,true)
	var b := a+rot.x*(s*.256)
	flags.set_instance_transform(_index,Transform3D(rot,b+Vector3.UP*2.01))
	flags.set_instance_custom_data(_index,Color(s,number,0.,1.))
	_index+=1

func _fence(x: float,z: float,count: int,direction: Vector3) -> void:
	var old := Vector3.ZERO
	for i in range(count+1):
		var point := Vector3(x,0,z)+direction*i*2.62
		var a := _point(point.x,point.z)
		_part(a+Vector3.UP*.516,Vector3(.179,1.236,.179),WOOD)
		if i>0:
			var mid := (a+old)*.5
			var r := Basis.looking_at(a-old)
			for h in [.448,.927]:
				_part(mid+Vector3.UP*h,Vector3(.087,.142,(a-old).length()),Color("926f4e"),r)
			_box(mid+Vector3.UP*.55,Vector3(.14,1.05,(a-old).length()),r)
		old=a

func _base() -> void:
	# Ranger workshop and slatted door, timber posts, rolled metal roof.
	var a := _point(-141.3,213.6)
	_part(a+Vector3.UP*1.65,Vector3(10,3.5,6.6),Color("614538"))
	_box(a+Vector3.UP*1.65,Vector3(10,3.5,6.6))
	for i in 45:
		_part(a+Vector3(-4.93+i*.224,1.684,3.31),Vector3(.184,3.37,.048),Color("825e44") if i%3 else WOOD)
	for s in [-1.,1.]:
		var r := Basis(Vector3.RIGHT,s*.28)
		_part(a+Vector3(0,3.896,s*1.867),Vector3(11.68,.114,4.01),Color("5d342a"),r)
		for j in 32:
			_part(a+Vector3(-5.78+j*.371,3.965,s*1.867),Vector3(.038,.037,4.04),Color("864335"),r)
	for j in 8:
		_part(a+Vector3(0,3.44+j*.139,0),Vector3(9.99,.14,6.46-j*.83),WOOD)
	for x in [-4.88,.33,4.88]:
		_part(a+Vector3(x,1.69,3.45),Vector3(.186,3.47,.195),STEEL)
	_part(a+Vector3(-2.17,1.432,3.37),Vector3(4.266,2.867,.081),INK)
	for j in 13:
		_part(a+Vector3(-2.17,.095+j*.21,3.43),Vector3(4.168,.192,.062),Color("464e4a"))
	for j in 3:
		_part(a+Vector3(-3.39+j*1.226,2.218,3.472),Vector3(1.036,.337,.046),Color("202d31"))
	_part(a+Vector3(2.48,2.416,3.37),Vector3(3.726,.811,.089),INK)
	_text(a+Vector3(2.48,2.413,3.426),Basis.IDENTITY,"PINE   /   04",.57)
	_part(a+Vector3(1.402,1.02,3.387),Vector3(1.112,2.03,.154),STEEL)
	_part(a+Vector3(1.402,1.47,3.47),Vector3(.827,.754,.03),Color("93a3a0"))
	for j in 4:
		var b := a+Vector3(2.55+j*.607,.424,3.872)
		_part(b,Vector3(.538,.84,.538),RED if j%2 else STEEL,Basis.IDENTITY,true)
		for dy in [-.373,0.,.372]:
			_part(b+Vector3.UP*dy,Vector3(.557,.042,.557),SILVER,Basis.IDENTITY,true)
	_box(a+Vector3(3.5,.419,3.88),Vector3(2.56,.85,.59))
	_fence(-159.93,228,13,Vector3.FORWARD)
	_fence(-148.28,201,5,Vector3.FORWARD)
	_fence(-161.9,202,4,Vector3.LEFT)
	# Pole-mounted trailhead sign with the station altitude.
	var p := _point(-158.6,211.5)
	var rot := Basis(Vector3.UP,.26)
	for side in [-1,1]:
		_part(p+rot.x*side*.797+Vector3.UP,Vector3(.122,2.27,.122),WOOD,rot)
	_part(p+Vector3.UP*1.653,Vector3(2.364,.934,.126),INK,rot)
	_part(p+Vector3.UP*2.153,Vector3(2.426,.096,.224),WOOD,rot)
	_text(p+Vector3.UP*1.82+rot.z*.069,rot,"PINE  PASS",.342)
	_text(p+Vector3.UP*1.431+rot.z*.069,rot,"TRAIL   01    /    2.28 KM",.155,YELLOW)
	_box(p+Vector3.UP,Vector3(2.13,2,.14),rot)
	# Distinctive timber water tower
	var tank := _point(-167,203)
	for dx in [-1.,1.]:
		for dz in [-1.,1.]:
			_part(tank+Vector3(dx*1.24,3.02,dz*1.24),Vector3(.23,6.51,.23),WOOD)
		_part(tank+Vector3(dx*1.24,3.364,0),Vector3(.159,5.893,.181),STEEL,Basis(Vector3.RIGHT,.437))
		_part(tank+Vector3(0,3.364,dx*1.24),Vector3(.159,5.893,.181),STEEL,Basis(Vector3.BACK,-.437))
	_part(tank+Vector3.UP*6.16,Vector3(3.83,.244,3.83),WOOD)
	_part(tank+Vector3.UP*7.604,Vector3(3.48,2.75,3.48),Color("8e7051"),Basis.IDENTITY,true)
	for i in 5:
		_part(tank+Vector3.UP*(6.46+i*.586),Vector3(3.51,.078,3.51),STEEL,Basis.IDENTITY,true)
	_part(tank+Vector3.UP*9.024,Vector3(3.784,.202,3.784),STEEL,Basis.IDENTITY,true)
	_box(tank+Vector3.UP*3.61,Vector3(2.71,8.06,2.71))
	for j in 11:
		var p1 := _point(-164.1+float(j%4)*.57,220)
		var r := Basis(Vector3.RIGHT,PI*.5)
		p1.y+=.28+floori(j/4)*.495
		_part(p1,Vector3(.56,7.61,.56),WOOD,r,true)
		_part(p1+Vector3.BACK*3.81,Vector3(.467,.019,.467),Color("bc9466"),r,true)

func _rocks(east:Basis)->void:
	var lane:=Stage.RockLane.new()
	lane.mat=map.cast_stone
	lane.render=map.render
	add_child(lane)
	var z:=Stage.RockLane.Z
	var deck:=Stage.RockLane.DECK
	for rib:Vector4 in Stage.RockLane.STONES:
		var warn:=rib.y>.38
		var color:=RED if warn else YELLOW
		for side:float in [-1.,1.]:
			var a:=Vector3(rib.x-3.72,deck,z+side*2.84)
			_part(a+Vector3.UP*.447,Vector3(.083,1.04,.083),STEEL)
			_part(a+Vector3.UP*.903,Vector3(.711,.421,.079),INK,east)
			_part(a+Vector3.UP*1.103,Vector3(.717,.046,.083),color,east)
			_text(a+Vector3.UP*.88+east.z*.047,east,"%03d"%roundi(rib.y*1000.),.219)
			for j in 4:
				var start:=Vector3(rib.x-5.4+j*.853,deck+.002,z+side*.842)
				_part(start,Vector3(.423,.004,.039),WHITE)
			for j in 2:
				var tick:=Vector3(rib.x+(j*2-1)*(rib.z+.72),deck+.003,z+side*1.962)
				_part(tick,Vector3(.061,.006,1.36),color)
	for x in range(-113,6,5):
		for s:float in [-1.,1.]:
			_part(Vector3(x,deck+.004,z+s*2.501),Vector3(1.877,.008,.079),WHITE)

func _range() -> void:
	map.cast_stone.shader=preload("res://world/concrete.gdshader")
	map.cast_stone.set_shader_parameter("aggregate",Terrain.GRIT)
	map.cast_stone.set_shader_parameter("concrete",Terrain.EARTH)
	var east := Basis.looking_at(Vector3.RIGHT)
	_rocks(east)
	for j in Stage.LANES.size():
		var lane: Vector3=Stage.LANES[j]
		var p := _point(lane.x+7.,lane.y-3.45)
		_part(p+Vector3.UP*.761-east.z*.10,Vector3(.106,1.66,.113),WOOD)
		_part(p+Vector3.UP*1.499,Vector3(2.205,.604,.072),INK,east)
		_text(p+Vector3.UP*1.499+east.z*.041,east,["01   BRAKE","02   TWIST","03   RIPPLE","04   GRADE","05   STEPS","06   SPLIT","07   MUD","08   FORD","09   LINE","10   WINCH"][j],.31)
		if j==0: continue
		for edge in [-1.,1.]:
			var post:=_point(lane.z,lane.y+2.48*edge)
			_part(post+Vector3.UP*.81,Vector3(.123,1.75,.123),STEEL)
			for k in 3:
				_part(post+Vector3.UP*(1.61-k*.18),Vector3(.13,.176,.13),WHITE if k!=1 else RED)
	for side in [-1.,1.]:
		# Cast concrete blocks. Offset each riser by a wheelbase fraction so
		# the driver can watch each wheel compress and unload independently.
		for i in 3:
			var offset: float=side*(.72 if i!=1 else -.72)
			var start:=31.+i*4.3+offset
			var end:=61.-i*4.3-offset
			var y:=9.+i*.189
			var z: float=189.+side*1.31
			var p:=Vector3((start+end)*.5,y+.0945,z)
			var size_m:=Vector3(end-start,.189,2.62)
			if map.render:
				var slab:=MeshInstance3D.new()
				slab.mesh=_cube
				slab.material_override=map.cast_stone
				slab.position=p
				slab.scale=size_m
				add_child(slab)
			_box(p,size_m)
		for x in range(-116,-12,7):
			var pole:=_point(x,99.+side*2.57)
			_part(pole+Vector3.UP*.654,Vector3(.105,1.40,.105),SILVER,Basis.IDENTITY,true)
			for k in 5:
				_part(pole+Vector3.UP*(1.28-k*.146),Vector3(.123,.143,.123),RED if k%2==0 else WHITE,Basis.IDENTITY,true)
		for lane in [155.,172.,189.]:
			for x in range(28,115,13):
				var pole:=_point(x,lane+side*3.29)
				_part(pole+Vector3.UP*.323,Vector3(.11,.78,.11),STEEL)
				_part(pole+Vector3.UP*.589,Vector3(.125,.15,.125),YELLOW)
	for i in 29:
		var x := -117.+i*9.5
		for side in [-1.,1.]:
			_part(Vector3(x,9.022,207.+side*4.611),Vector3(4.872,.018,.114),WHITE)
			if i%2==0:
				var p := Vector3(x,9.0,207.+side*4.987)
				_part(p+Vector3.UP*.23,Vector3(.14,.462,.14),RED)
				_part(p+Vector3.UP*.33,Vector3(.148,.073,.148),WHITE)
	for x in [0.,10.,20.,30.,40.,50.,60.,70.,80.,90.,100.]:
		_part(Vector3(x,9.025,207.),Vector3(.142 if x else .42,.017,8.8),WHITE if x else YELLOW)
		_text(Vector3(x,9.056,201.82),east*Basis(Vector3.RIGHT,-PI*.5),"%d"%int(x),.79)


func _recovery_posts() -> void:
	var points: Array[Vector2] = [Vector2(-98,203.5),Vector2(-93,187.0),Vector2(-105,162.3)]
	for x:float in Stage.RockLane.POSTS:points.append(Vector2(x,Stage.RockLane.Z+3.32))
	for x in [47,63,87,103,119]:
		points.append(Vector2(x,157.3))
	for x in [-104,-79,-54,-29]:
		points.append(Vector2(x,101.28))
	for idx in [7,10,11,12,19,21,23,47,48,49,51,52]:
		var pose:=map.gate_pose(idx)
		var v:=pose.origin+pose.basis.x*3.6-pose.basis.z*8.
		points.append(Vector2(v.x,v.z))
	for point in points:
		var p:=_point(point.x,point.y)
		_part(p+Vector3.UP*.39,Vector3(.285,1.48,.285),STEEL,Basis.IDENTITY,true)
		_part(p+Vector3.UP*.859,Vector3(.30,.188,.30),YELLOW,Basis.IDENTITY,true)
		_part(p+Vector3.UP*1.08,Vector3(.34,.106,.34),WHITE,Basis.IDENTITY,true)
		_box(p+Vector3.UP*.47,Vector3(.23,1.22,.23))
		anchors.append(p+Vector3.UP*.86)

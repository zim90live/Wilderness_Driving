extends RefCounted
## SABLE compound hull. The design datum is road height, +Z towards the tail,
## the same as tools/sable.py. Keep the four arches open to suspension travel.
## Each station has (z, bottom, top, half-width) in metres. A small radius is
## cut in section, never added to the dimensions of a skid or a bumper.
const SIDE:=.998
var _car:RigidBody3D
var _cg:float
var parts:=PackedStringArray()
var section:=-1
var contact:=Vector3.ZERO
var force:=Vector3.ZERO
var load_n:=.0
var impact_speed:=.0
var scrape_power:=.0

func clear()->void:
	section=-1
	contact=Vector3.ZERO
	force=Vector3.ZERO
	load_n=.0
	impact_speed=.0
	scrape_power=.0

func observe(state:PhysicsDirectBodyState3D)->void:
	clear()
	var strongest:=.0
	for i in state.get_contact_count():
		var owner:=state.get_contact_local_shape(i)
		var f:=state.get_contact_impulse(i)/state.step
		var normal:=state.get_contact_local_normal(i)
		var point:=state.get_contact_local_position(i)
		var v:=state.get_contact_local_velocity_at_position(i)-state.get_contact_collider_velocity_at_position(i)
		var support:=maxf(.0,f.dot(normal))
		if support>strongest:
			strongest=support
			section=owner
			contact=point
		force+=f
		load_n+=support
		scrape_power+=maxf(0.,-f.dot(v.slide(normal)))
		impact_speed=maxf(impact_speed,-v.dot(normal))

func install(body:RigidBody3D,cg:float)->void:
	_car=body
	_cg=cg
	body.max_contacts_reported=16
	body.physics_material_override=PhysicsMaterial.new()
	body.physics_material_override.friction=.39
	# Driveline pan, fuel tank and frame are entirely inside the tyres.
	_strip("Engine",[
		Vector4(-1.876,.383,.689,.421),Vector4(-1.796,.325,.748,.421),
		Vector4(-.825,.325,.747,.421)],.014)
	_strip("Belly",[
		Vector4(-.85,.325,.748,.431),Vector4(-.694,.325,.748,.595),
		Vector4(.949,.325,.748,.595),Vector4(.984,.365,.74,.595)],.018)
	_strip("RearFloor",[
		Vector4(.947,.365,.725,.612),Vector4(1.147,.365,.78,.579),
		Vector4(1.305,.743,.78,.579)],.02)
	_box("AxleTunnel",Vector3(1.158,.048,.426),Vector3(.0,.767,1.515))
	_strip("Tank",[
		Vector4(1.725,.743,.78,.579),Vector4(1.896,.379,.78,.579),
		Vector4(2.061,.379,.78,.60),Vector4(2.095,.426,.78,.59)],.021)
	# The small upward slope at the nose allows the plate to ride over
	# a rounded lip. A vertical slab here would make it a step stop.
	_strip("BashPlate",[
		Vector4(-2.288,.446,.515,.399),Vector4(-2.233,.432,.553,.412),
		Vector4(-1.842,.317,.533,.412),Vector4(-1.776,.335,.492,.402)],.012)
	for side:float in [-1.,1.]:
		var prefix:="L" if side<0. else "R"
		_strip(prefix+"Rail",[
			Vector4(-.731,.378,.529,.044),Vector4(-.661,.359,.54,.052),
			Vector4(1.13,.359,.54,.052),Vector4(1.345,.66,.84,.052)],.011,.49*side)
		_strip(prefix+"RearRail",[
			Vector4(1.33,.66,.84,.052),Vector4(1.685,.66,.84,.052)],.011,.49*side)
		_strip(prefix+"RailEnd",[
			Vector4(1.685,.66,.84,.052),Vector4(1.902,.359,.54,.052),
			Vector4(2.17,.359,.54,.052),Vector4(2.207,.392,.521,.043)],.011,.49*side)
		_box(prefix+"Tower",Vector3(.108,.133,.095),Vector3(.478*side,.977,-1.3113))
		_strip(prefix+"NoseRail",[
			Vector4(-2.104,.391,.527,.043),Vector4(-2.045,.359,.54,.052),
			Vector4(-1.946,.359,.54,.052),Vector4(-1.872,.386,.532,.025)],.012,.49*side)
		# Match the 27 mm quarter-round of the rock slider. A single
		# chamfer gives an angled step a long 45-degree bearing face.
		_strip(prefix+"Slider",[
			Vector4(-.699,.467,.497,.072),Vector4(-.665,.443,.507,.095),
			Vector4(.864,.443,.507,.095),Vector4(.899,.466,.498,.071)],.027,.921*side,2)
	# Lower sill between the wheel openings, then the beltline across
	# the tops of the arches. The flexible mud flaps are not rigid stops.
	_strip("Sills",[
		Vector4(-.778,.55,1.139,.902),Vector4(-.679,.485,1.195,.933),
		Vector4(.875,.485,1.192,.933),Vector4(.938,.551,1.141,.905)],.078)
	_strip("ArchCaps",[
		Vector4(-2.085,1.027,1.171,.911),Vector4(-1.51,1.02,1.193,SIDE),
		Vector4(1.685,1.02,1.193,SIDE),Vector4(2.277,1.023,1.138,.912)],.012)
	_strip("Bonnet",[
		Vector4(-2.218,.715,1.094,.83),Vector4(-2.111,.633,1.183,.909),
		Vector4(-1.938,.538,1.265,.925),Vector4(-1.82,.603,1.268,.916)],.037)
	_strip("Hood",[
		Vector4(-1.904,1.028,1.262,.888),Vector4(-1.571,1.025,1.268,.915),
		Vector4(-.885,1.027,1.261,.879)],.032)
	_strip("FrontWings",[
		Vector4(-2.293,.543,.65,.897),Vector4(-2.231,.488,.708,.986),
		Vector4(-2.078,.488,.708,.986),Vector4(-2.015,.558,.687,.914)],.035)
	_strip("WinchTray",[
		Vector4(-2.329,.478,.631,.578),Vector4(-2.274,.432,.669,.61),
		Vector4(-2.14,.432,.669,.61),Vector4(-2.096,.49,.629,.565)],.023)
	_box("Fairlead",Vector3(.282,.074,.063),Vector3(0.,.556,-2.331))
	_strip("Tailgate",[
		Vector4(1.985,.643,1.14,.885),Vector4(2.058,.553,1.194,.924),
		Vector4(2.278,.622,1.203,.919),Vector4(2.324,.69,1.159,.861)],.035)
	_strip("RearBeam",[
		Vector4(2.179,.557,.683,.914),Vector4(2.233,.503,.706,.979),
		Vector4(2.379,.499,.706,.979),Vector4(2.423,.498,.677,.923),
		Vector4(2.455,.51,.609,.565)],.029)
	_box("Hitch",Vector3(.205,.106,.215),Vector3(0.,.473,2.395))
	var spare:=CylinderShape3D.new()
	spare.height=.266
	spare.radius=.414
	_part("Spare",spare,Vector3(-.19,1.07,2.493),Basis(Vector3.RIGHT,PI*.5))
	_strip("Cabin",[
		Vector4(-.869,1.16,1.237,.881),Vector4(-.583,1.162,1.885,.898),
		Vector4(2.212,1.165,1.908,.899),Vector4(2.288,1.175,1.829,.841)],.056)
	_strip("Rack",[
		Vector4(-.455,1.923,1.986,.75),Vector4(2.083,1.928,1.999,.768)],.018)
	_box("LampBar",Vector3(1.448,.119,.128),Vector3(0.,2.038,-.478))
	_strip("Luggage",[
		Vector4(.31,2.022,2.175,.624),Vector4(.393,1.998,2.245,.652),
		Vector4(1.704,1.998,2.245,.652),Vector4(1.781,2.035,2.178,.611)],.053,-.015)
	_car=null

func _strip(label:String,stations:Array[Vector4],radius:float,center:=.0,pieces:=1)->void:
	var points:=PackedVector3Array()
	var origin:=Vector3(center,0.,0.)
	for a in stations:
		origin+=Vector3(0.,(a.y+a.z)*.5,a.x)/stations.size()
	for a in stations:
		var h:=minf(radius,(a.z-a.y)*(.4 if pieces==1 else .49))
		for side:float in [-1.,1.]:
			var x:=center+side*a.w
			if pieces==1:
				points.append(Vector3(x-side*h,a.y,a.x)-origin)
				points.append(Vector3(x,a.y+h,a.x)-origin)
				points.append(Vector3(x,a.z-h,a.x)-origin)
				points.append(Vector3(x-side*h,a.z,a.x)-origin)
				continue
			for j in pieces+1:
				var phi:=PI*.5*j/pieces
				var point_x:=x-side*h*(1.-sin(phi))
				var dy:=h*(1.-cos(phi))
				points.append(Vector3(point_x,a.y+dy,a.x)-origin)
				points.append(Vector3(point_x,a.z-dy,a.x)-origin)
	var solid:=ConvexPolygonShape3D.new()
	solid.points=points
	_part(label,solid,origin)

func _box(label:String,extent:Vector3,position:Vector3)->void:
	var block:=BoxShape3D.new()
	block.size=extent
	_part(label,block,position)

func _part(label:String,shape:Shape3D,at:Vector3,rot:=Basis.IDENTITY)->void:
	var part:=CollisionShape3D.new()
	shape.margin=.009
	part.name=label
	part.shape=shape
	part.transform=Transform3D(rot,at-Vector3.UP*_cg)
	parts.append(label)
	_car.add_child(part)


extends SceneTree
## Move normal to a road edge, even when the wheel is parallel to it. This
## differs from following the rolling direction as in tests/contact.gd.
const Wheel=preload("res://physics/wheel.gd")
const SCAN:=772
const ANGLES:=[0.,31.,52.,63.,74.,77.,80.,83.,86.,88.,89.,90.,91.,97.,108.,132.,159.,180.]
const HEIGHTS:=[.075,.135,.205]
var rig:RigidBody3D
var slab:=StaticBody3D.new()
var failed:=0
var k:=0
var maximum:=0.
var at:=0.
var min_level:=1.
var delta_force:=0.
var previous:=0.
var last_n:=Vector3.UP
var max_n:=0.
var max_side:=0.
var prev_vertical:=0.
var biggest:=0.

class Probe extends RigidBody3D:
	var wheel:=Wheel.new(0.,0.,5250.,.746)
	var update:Callable
	func _integrate_forces(state:PhysicsDirectBodyState3D)->void:
		update.call(state,wheel)

func _block(at_position:Vector3,extent:Vector3)->void:
	var col:=CollisionShape3D.new()
	var shape:=BoxShape3D.new()
	shape.size=extent
	col.shape=shape
	col.position=at_position
	slab.add_child(col)

func _initialize()->void:
	_block(Vector3(0,-1,0),Vector3(50,2,35))
	for i in HEIGHTS.size():
		var h:float=HEIGHTS[i]
		_block(Vector3(i*4.,h*.5,-1.5),Vector3(3.,h,3.))
	root.add_child(slab)
	rig=Probe.new()
	rig.update=_step
	rig.gravity_scale=0.
	rig.collision_mask=0
	rig.can_sleep=false
	var marker:=CollisionShape3D.new()
	marker.shape=SphereShape3D.new()
	rig.add_child(marker)
	root.add_child(rig)

func _step(state:PhysicsDirectBodyState3D,w:Wheel)->void:
	if k>=HEIGHTS.size()*ANGLES.size()*SCAN:return
	var run:=k/SCAN
	var lane:=run/ANGLES.size()
	var angle:=deg_to_rad(ANGLES[run%ANGLES.size()])
	var gap:=.566-float(k%SCAN)*.001
	var h:float=HEIGHTS[lane]
	var yaw:=Basis(Vector3.UP,angle)
	state.transform=Transform3D(yaw,Vector3(lane*4.,Wheel.RADIUS,gap)-yaw*w.mount)
	w.sample(state,Callable(),1.,null)
	var level:=w.tread.support
	var change:=absf(level-previous)
	if change>maximum:
		maximum=change
		at=gap
	min_level=minf(min_level,level)
	var vertical:=maxf(0.,w._gap)*w.normal.y*Wheel.TYRE_K
	delta_force=maxf(delta_force,absf(vertical-prev_vertical))
	prev_vertical=vertical
	max_n=maxf(max_n,w.normal.angle_to(last_n))
	max_side=maxf(max_side,absf(w.normal.dot(yaw.x)))
	last_n=w.normal
	previous=level
	k+=1
	if k%SCAN==0:
		print("%d mm angle %3d°  jump %.2f mm @ %.3f m   vertical delta %.1f N   angle step %.2f°  transverse %.3f"%[roundi(1000.*h),roundi(rad_to_deg(angle)),1000.*maximum,at,delta_force,rad_to_deg(max_n),max_side])
		biggest=maxf(biggest,maximum)
		var sideways:=absf(sin(angle))>.975
		if maximum>.009 or min_level<-.0002 or absf(level-h)>.001 or max_n>.35 or (sideways and max_side<.62):
			printerr("FAIL side support ",h," angle ",rad_to_deg(angle))
			failed+=1
		maximum=0.
		min_level=1.
		previous=0.
		at=0.
		delta_force=0.
		max_side=0.
		prev_vertical=0.
		last_n=Vector3.UP
		max_n=0.
		w.reset()
		if k>=HEIGHTS.size()*ANGLES.size()*SCAN:
			print("largest side step %.2f mm"%(biggest*1000.))
			print("shoulder %d cases, %d failed"%[k/SCAN,failed])
			quit(1 if failed else 0)

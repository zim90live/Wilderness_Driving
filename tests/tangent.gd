extends SceneTree
## A rotating wheel on a horizontal plate should keep the same contact patch
## while the suspended chassis pitches around its stationary axle.
const Wheel=preload("res://physics/wheel.gd")
var rig:RigidBody3D
var k:=0
var worst:=0.
var max_arm:=0.
var worst_pitch:=0.
var last_point:=Vector3.ZERO
var worst_jump:=0.
var failed:=0

class Probe extends RigidBody3D:
	var tyre:=Wheel.new(0.,0.,5200.,.746)
	var update:Callable
	func _integrate_forces(state:PhysicsDirectBodyState3D)->void:
		update.call(state,tyre)

func _initialize()->void:
	var slab:=StaticBody3D.new()
	var col:=CollisionShape3D.new()
	var box:=BoxShape3D.new()
	box.size=Vector3(20,2,20)
	col.shape=box
	col.position.y=-1.
	slab.add_child(col)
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
	if k>1441:return
	var pitch:=k<=720
	var degrees:=float(k%721-360)*(.1 if pitch else .05)
	var angle:=deg_to_rad(degrees)
	var basis:=Basis(Vector3.RIGHT if pitch else Vector3.BACK,angle)
	# The shoulder is 5.424 mm below the centre of the unloaded tread,
	# 113 mm to either side. The cross-section is a shallow parabola.
	var curvature:=.005424/(.113*.113)
	var band:=0. if pitch else clampf(-tan(angle)/(2.*curvature),-.113,.113)
	var depth:=Wheel.RADIUS-curvature*band*band
	var y:=Wheel.RADIUS if pitch else depth*cos(angle)-band*sin(angle)
	var contact_x:=0. if pitch else depth*sin(angle)+band*cos(angle)
	state.transform=Transform3D(basis,Vector3.UP*y-basis*w.mount)
	w.sample(state,Callable(),1.,null)
	var error:=absf(w._gap)
	if error>worst:
		worst=error
		worst_pitch=degrees
	max_arm=maxf(max_arm,w.contact.distance_to(Vector3.RIGHT*contact_x))
	if k%721>0:worst_jump=maxf(worst_jump,last_point.distance_to(w.contact))
	last_point=w.contact
	if k%721==720:
		print("%s sweep max error %.3f mm at %.1f°, patch error %.3f mm jump %.3f mm"%["pitch" if pitch else "camber",worst*1000.,worst_pitch,max_arm*1000.,1000.*worst_jump])
		if worst>.001 or max_arm>.002 or worst_jump>.003:
			failed+=1
			printerr("FAIL stationary axle geometry")
		max_arm=0.
		worst=0.
		worst_jump=0.
		if not pitch:
			print("tangent failures ",failed)
			quit(failed)
	k+=1

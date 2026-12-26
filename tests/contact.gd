extends SceneTree
## A geometric test stand, separate from the moving SUV. Move a single unloaded
## sampling head past a hard edge in 1 mm increments and compare to a circle.
const Wheel=preload("res://physics/wheel.gd")
var rig:RigidBody3D
var failed:=0
var k:=0
var slab:=StaticBody3D.new()
const SCAN:=1190
const CLEATS:=[Vector2(.045,.035),Vector2(.085,.060),Vector2(.115,.078),Vector2(.165,.098),Vector2(.185,.124),Vector2(.205,.155)]
const ANGLES:=[0.,180.,19.,-31.,43.,153.,-131.]
const LEVELS:=[.04,.08,.12,.165,.205,.24,.27]
var names:=[]
var worst:=0.
var max_delta:=0.
var worst_at:=0.
var previous:=0.
var max_jump_normal:=0.
var prev_normal:=Vector3.UP

class Probe extends RigidBody3D:
	var tyre:=Wheel.new(0.,0.,5200.,.746)
	var update:Callable
	func _integrate_forces(state:PhysicsDirectBodyState3D)->void:
		update.call(state,tyre)

func _block(at:Vector3,size_m:Vector3)->void:
	var col:=CollisionShape3D.new()
	var shape:=BoxShape3D.new()
	shape.size=size_m
	col.shape=shape
	col.position=at
	slab.add_child(col)

func _initialize()->void:
	_block(Vector3(0,-1,0),Vector3(120,2,20))
	for i in LEVELS.size():
		var h:float=LEVELS[i]
		_block(Vector3(i*4.,h*.5,-1.5),Vector3(3.,h,3.))
		for a in ANGLES:
			if a in [0.,180.] or i in [2,4,6]: names.append(Vector2(i,a))
	for i in CLEATS.size():
		var size_m:Vector2=CLEATS[i]
		var lane:=LEVELS.size()+i
		_block(Vector3(lane*4.,size_m.x*.5,0.),Vector3(3.,size_m.x,size_m.y))
		names.append(Vector2(lane,0.))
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
	if k>=names.size()*SCAN:return
	var scan:Vector2=names[k/SCAN]
	var lane:=int(scan.x)
	var angle:=deg_to_rad(scan.y)
	var x:=float(k%SCAN)
	var gap:=.591-.001*x
	var rib:=lane-LEVELS.size()
	var h:float=CLEATS[rib].x if rib>=0 else LEVELS[lane]
	var r:=Wheel.RADIUS
	var yaw:=Basis(Vector3.UP,angle)
	state.transform=Transform3D(yaw,Vector3(lane*4.,r,gap*absf(cos(angle)))-yaw*w.mount)
	w.sample(state,Callable(),1.,null)
	var expected:=0.
	# Radius at the tread centre and the two shoulder contact bands.
	for band:float in [0.,-.113,.113]:
		var run:=maxf(0.,gap+band*tan(angle))
		if rib>=0: run=maxf(0.,absf(gap)-CLEATS[rib].y*.5)
		expected=maxf(expected,h+sqrt(maxf(0.,r*r-run*run))-r-.048*absf(band))
	var observed:=w._gap/maxf(.001,w.normal.y)
	if absf(observed-expected)>worst:
		worst=absf(observed-expected)
		worst_at=gap
	max_delta=maxf(max_delta,absf(observed-previous))
	max_jump_normal=maxf(max_jump_normal,prev_normal.angle_to(w.normal))
	previous=observed
	prev_normal=w.normal
	k+=1
	if k%SCAN==0:
		print("%s %3d mm at %4d° | envelope error %6.2f mm at %.3f m | rise per mm %6.2f mm | normal step %.2f deg"%["rib" if rib>=0 else "step",roundi(h*1000),scan.y,1000.*worst,worst_at,1000.*max_delta,rad_to_deg(max_jump_normal)])
		if worst>.006 or max_delta>.006 or max_jump_normal>deg_to_rad(12.):
			printerr("FAIL geometry on ",h," m riser")
			failed+=1
		worst=0.
		max_delta=0.
		max_jump_normal=0.
		previous=0.
		prev_normal=Vector3.UP
		w.reset()
		if k>=names.size()*SCAN:
			print("contact ",names.size()," cases, ",failed," failed")
			quit(1 if failed else 0)

extends SceneTree
## Ground-level sky visibility and object contact shadows. Each disc is
## centred using the same transform as the static physics geometry.
const Terrain=preload("res://world/terrain.gd")
const Forest=preload("res://world/forest.gd")
const N:=1281
var field:=Image.create(N,N,false,Image.FORMAT_RG8)
func _initialize()->void:call_deferred("_start")
func _start()->void:
	var map:=Terrain.new()
	map.render=false
	root.add_child(map)
	var woods:=Forest.new()
	woods.render=false
	map.add_child(woods)
	call_deferred("_generate",map,woods)

func _generate(map:Terrain,woods:Forest)->void:
	var count:=0
	for body in woods.get_children():
		if not body is StaticBody3D:continue
		for col:CollisionShape3D in body.get_children():
			var pos:=col.global_position
			var s:=col.global_basis.x.length()
			var tree:=col.shape is CylinderShape3D
			var radius:=s*(4.38 if tree else 1.49)
			if radius<.23:continue
			var center:=Vector2(pos.x,pos.z)*2.+Vector2(640,640)
			var half:=ceili(radius*2.)+1
			for y in range(maxi(int(center.y)-half,0),mini(int(center.y)+half+1,N)):
				for x in range(maxi(int(center.x)-half,0),mini(int(center.x)+half+1,N)):
					var r:=Vector2(x,y).distance_to(center)*.5/s
					var density:=1.-smoothstep(.09,4.35,r) if tree else 0.
					var shade:=(1.-smoothstep(.14,.69,r)) if tree else (1.-smoothstep(.38,1.47,r))
					if density<.001 and shade<.001:continue
					var prev:=field.get_pixel(x,y)
					field.set_pixel(x,y,Color(1.-(1.-prev.r)*(1.-density*.72),maxf(prev.g,shade),0.))
			count+=1
	if count!=woods.counts.x+woods.counts.y or count<1000:
		push_error("No valid forest generated")
		quit(1)
		return
	field.generate_mipmaps()
	print("canopy ",woods.counts," objects ",count)
	var err:=ResourceSaver.save(field,"res://assets/valley/occlusion.res",ResourceSaver.FLAG_COMPRESS)
	print("canopy ",error_string(err))
	map.queue_free()
	quit(err)

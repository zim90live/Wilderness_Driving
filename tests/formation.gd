extends SceneTree
const Rock=preload("res://world/formation.gd")
var failed:=0
var count:=0
func verify(ok:bool,message:String)->void:
	count+=1
	if not ok:
		failed+=1
		printerr("FAIL ",message)
func _initialize()->void:
	for j in 4:
		var shape:=Rock.new(j,StandardMaterial3D.new(),j==3)
		var v:=shape.vertices
		var bad:=0
		var empty:=0
		var miss:=0.
		var normal_dev:=0.
		var faces:=shape.mesh.get_faces()
		var directed:={}
		var volume:=0.
		for i in range(0,faces.size(),3):
			var a:=faces[i]
			var b:=faces[i+1]
			var c:=faces[i+2]
			var n:=(c-a).cross(b-a)
			volume+=n.dot(a)/6.
			for edge in [[a,b],[b,c],[c,a]]:
				if not directed.has(edge[0]):directed[edge[0]]={}
				var fan:Dictionary=directed[edge[0]]
				fan[edge[1]]=fan.get(edge[1],0)+1
			if n.dot(a)<-.000001:bad+=1
			if n.length()<.0000003:empty+=1
		for a in faces:
			var d:=-100.
			for plane in shape.faces:d=maxf(d,plane.distance_to(a))
			miss=maxf(miss,absf(d))
		for n in shape.mesh.surface_get_arrays(0)[Mesh.ARRAY_NORMAL]:
			normal_dev=maxf(normal_dev,absf(n.length()-1.))
		print("block %d hull %d triangles %d inverted %d tiny %d inset %.4f m normal error %.5f"%[j,v.size(),faces.size()/3,bad,empty,miss,normal_dev])
		verify(v.size()>12 and v.size()<=60,"hull complexity")
		verify(bad==0 and empty==0,"face winding")
		verify(miss<.016 and normal_dev<.002,"bevel and normals")
		verify(shape.mesh.get_aabb().get_center().length()<.30,"block centre")
		var good:=true
		for a:Vector3 in directed:
			for b:Vector3 in directed[a]:
				if directed[a][b]!=1 or not directed.has(b) or directed[b].get(a,0)!=1:good=false
		verify(good and directed.size()==faces.size()/6+2,"closed surface")
		verify(volume>1. and volume<4.3,"positive volume")
		var low:=shape.distant.get_faces()
		verify(low.size()==(v.size()*2-4)*3,"far hull has minimal triangle count")
		var low_volume:=0.
		var minimum:=1.
		var mismatch:=0.
		for i in range(0,low.size(),3):
			var a:=low[i]
			var normal:=(low[i+2]-a).cross(low[i+1]-a)
			low_volume+=normal.dot(a)/6.
			minimum=minf(minimum,normal.dot(a))
			for corner in 3:
				var err:=10.
				for pos in v:err=minf(err,pos.distance_to(low[i+corner]))
				mismatch=maxf(mismatch,err)
		print("far %d triangles %d least signed volume %.8f max vertex error %.7f m"%[j,low.size()/3,minimum/6.,mismatch])
		verify(minimum>0. and mismatch<.0003,"far hull winding matches collider")
		verify(absf(low_volume-volume)/volume<.005,"no volume pop")
		var close:=shape.mesh.get_aabb()
		var far:=shape.distant.get_aabb()
		verify(close.get_center().distance_to(far.get_center())<.015 and close.size.distance_to(far.size)<.052,"small silhouette change")
	print("formation %d cases, %d failed"%[count,failed])
	quit(1 if failed else 0)

extends SceneTree
## Closure, handedness and virtual work of the suspension. No tyre model
## used here. The independent calculation differences material points.
const Truck=preload("res://physics/truck.gd")
const W=Truck.Wheel
const Links=W.Links
const EPS:=.0005
var passed:=0
var failed:=0
var cal:=Links.new()

func check(ok:bool,msg:String)->void:
	if not ok:
		failed+=1
		printerr("FAIL ",msg)
	else:passed+=1

func _initialize()->void:
	var l:=Links.new()
	var r:=Links.new()
	var worst:=0.
	var error:=0.
	var mirror:=0.
	var work:=0.
	var slope:=0.
	var footprint:=Vector3(.093,-.388,.122)
	var mount:=Vector3(.84,-.345,-1.3113)
	var limits:=Vector2(INF,-INF)
	var arms:=[Links.LOWER,Links.UPPER]
	var body:=[Links.IN_LOW,Links.IN_HIGH]
	for n in 3541:
		var q:=-W.DROOP+n*.0001
		l.front(q,-1.)
		r.front(q,1.)
		limits.x=minf(limits.x,r.shift)
		limits.y=maxf(limits.y,r.shift)
		mirror=maxf(mirror,absf(l.roll+r.roll)+absf(l.shift+r.shift))
		for i in 2:
			var inboard:Vector2=arms[i]+body[i]
			var at:=mount+Vector3(inboard.x,inboard.y,0.)
			var joint:=r.centre(mount,q)+r.pin(arms[i],1.)
			worst=maxf(worst,absf(at.distance_to(joint)-body[i].length()))
		var steer:=sin(q*35.)*.70
		var axis:=r.basis(steer)
		var map:=Vector3.UP+r.velocity_map(Basis.IDENTITY,axis*footprint)
		var measured:=(front(q+EPS,steer,footprint)-front(q-EPS,steer,footprint))/(2.*EPS)
		error=maxf(error,map.distance_to(measured))
		work=maxf(work,absf(map.dot(Vector3(-.17,.94,.26))-measured.dot(Vector3(-.17,.94,.26))))
		slope=maxf(slope,absf(r.shift_rate))
		if n in [0,860,1860,2860,3540]:
			print("links %.0f mm  camber %.3f°  shift %+.3f mm  scrub %+.3f mm"%[q*1000.,-rad_to_deg(r.roll),r.shift*1e3,(r.shift+.401*sin(r.roll))*1000.])
	print("links closure %.4f mm  mirror %.9f  dx/dy %.4f  Jacobian error %.6f  work %.6f"%[worst*1e3,mirror,slope,error,work])
	check(worst<.000002 and mirror<1.e-7,"four-bar length and symmetry")
	check(slope<.55 and limits.x>-.055 and limits.y<.003,"no toggle")
	check(error<.00029 and work<.00026,"front differential and virtual work")
	r.front(.10,1.)
	l.front(-.10,-1.)
	check(rad_to_deg(r.roll)>.60 and rad_to_deg(r.roll)<.74 and rad_to_deg(l.roll)>.48 and rad_to_deg(l.roll)<.64,"bump camber direction")
	var maxlen:=0.
	var span_min:=INF
	var maxroll:=.0
	var diff:=0.
	var equality:=0.
	var draw:=0.
	var side:=0.
	for i in 119:
		for j in 119:
			var a:=-W.DROOP+i*.003
			var b:=-W.DROOP+j*.003
			var delta:=b-a
			l.rear(delta,Truck.TRACK,-1.)
			r.rear(delta,Truck.TRACK,1.)
			var p:=l.centre(Vector3(-.84,0,0),a)
			var q:=r.centre(Vector3(.84,0,0),b)
			var u:=q-p
			maxlen=maxf(maxlen,absf(u.length()-Truck.TRACK))
			equality=maxf(equality,r.basis(0.).x.distance_to(u.normalized()))
			maxroll=maxf(maxroll,absf(l.roll))
			span_min=minf(span_min,u.x)
			var y:=(-1. if i%2==0 else 1.)
			var row:=l if y<0. else r
			var v:=row.velocity_map(Basis.IDENTITY,row.basis(0.)*footprint)
			var du:=Vector3.UP*(1. if y<0. else 0.)-v
			var dv:=Vector3.UP*(1. if y>0. else 0.)+v
			var left:=(beam(a+EPS,b,y,footprint)-beam(a-EPS,b,y,footprint))/(2.*EPS)
			var right:=(beam(a,b+EPS,y,footprint)-beam(a,b-EPS,y,footprint))/(2.*EPS)
			diff=maxf(diff,maxf(du.distance_to(left),dv.distance_to(right)))
			var force:=Vector3(-.37,.57,-.23)
			var common:=force.dot(du+dv)
			draw=maxf(draw,absf(common-force.y))
			side=maxf(side,absf((left*-.71+right*.93).dot(force)-(-.71*du.dot(force)+.93*dv.dot(force))))
	print("links 14161 beam poses: min span %.4f m roll %.3f° length error %.4f mm alignment %.8f derivative %.7f work %.7f"%[span_min,rad_to_deg(maxroll),maxlen*1e3,equality,diff,side])
	check(maxlen<.000002 and equality<.000002,"rigid rear assembly")
	check(diff<.00029 and draw<.000002 and side<.00025,"rear virtual work and common mode")
	check(span_min>1.64 and span_min<1.645 and rad_to_deg(maxroll)>12.,"full articulation")
	print("links %d cases, %d failed"%[passed+failed,failed])
	quit(1 if failed else 0)

func front(q:float,steer:float,point:Vector3)->Vector3:
	cal.front(q,1.)
	return cal.centre(Vector3.ZERO,q)+cal.basis(steer)*point

func beam(a:float,b:float,side:float,point:Vector3)->Vector3:
	cal.rear(b-a,Truck.TRACK,side)
	return cal.centre(Vector3.ZERO,a if side<0. else b)+cal.basis(0.)*point


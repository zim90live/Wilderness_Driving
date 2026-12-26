extends SceneTree
## Grow a branch, a whole tree for distant reflections and a low bush. RGB
## carries leaf tone, wood fraction and freshness. A is silhouette coverage.
var rng:=RandomNumberGenerator.new()
var field:Image
func _initialize()->void:
	rng.seed=301292
	field=Image.create(640,832,false,Image.FORMAT_RGBA8)
	for i in 3:
		var root:=Vector2(320.+i*4,834.)
		shoot(root,(i-1)*.37,739.-i*90.,1.1,.42+.07*i)
	store("leaf")
	field=Image.create(576,1152,false,Image.FORMAT_RGBA8)
	for j in 43:
		var t:=j/43.
		var dir:=-1. if j%2 else 1.
		var p:=Vector2(288.+14.*sin(t*6.2),835.-t*732.)
		var a:=dir*rng.randf_range(.58,1.42)*(1.-.29*t)
		var l:=(153.+95.*sin(3.1*t))*rng.randf_range(.46,1.03)
		shoot(p,a,l*(1.-pow(t,5.)*.66),.44,rng.randf_range(.28,.66)+t*.07)
	stem(Vector2(287.,1152.),Vector2(290.,696.),17.,Color(.63,.91,.17))
	store("aspen")
	field=Image.create(640,565,false,Image.FORMAT_RGBA8)
	for j in 10:
		var root:=Vector2(318.+rng.randf_range(-38.,38.),587.)
		var a:=(j-5)*.149
		shoot(root,a,rng.randf_range(283.,498.)*(1.-a*a*.33),.92,.35+.037*j)
	store("scrub")
	quit()

func store(file:String)->void:
	var err:=field.save_png("res://assets/valley/"+file+".png")
	print(file," ",error_string(err))
	if err!=OK:quit(1)

func mark(p:Vector2,rad:int,c:Color)->void:
	var at:=Vector2i(p.round())
	if at.x<rad or at.y<rad or at.x>=field.get_width()-rad or at.y>=field.get_height()-rad:return
	if rad:field.fill_rect(Rect2i(at.x-rad,at.y-rad,1+2*rad,1+2*rad),c)
	else:field.set_pixelv(at,c)

func stem(a:Vector2,b:Vector2,width:float,c:Color)->void:
	var n:=maxi(1,ceili(a.distance_to(b)*1.09))
	for j in n+1:
		var t:=float(j)/n
		mark(a.lerp(b,t),int(width*(.5-.375*t)),c)

func leaf(a:Vector2,angle:float,size:float,tone:float,bud:float)->void:
	var axis:=Vector2.UP.rotated(angle)
	var tangent:=axis.orthogonal()
	var w:=rng.randf_range(.168,.49)
	var bend:=rng.randf_range(-.28,.28)
	var steps:=ceili(size)
	var margin:=rng.randf_range(.87,1.14)
	for i in steps:
		var t:=float(i)/steps
		var spot:=a+(axis+tangent*(bend*t))*size*t
		var radius:=w*size*pow(sin(PI*t),.67)*(1.26-.65*t)
		var r:=ceili(radius)
		for k in range(-r,r+1):
			var tint:=tone*(margin if k>0 else .97)*(.88+.25*t)
			if k==0:tint+=.084
			mark(spot+tangent*k,0,Color(tint,.0,bud))

func shoot(a:Vector2,angle:float,length:float,scale:float,value:float)->void:
	var steps:=clampi(roundi(length/(32.*scale)),8,30)
	var bend:=-angle*rng.randf_range(.04,.46)+rng.randf_range(-.15,.15)
	var prev:=a
	for i in steps:
		var t:=(i+1.)/steps
		var path:=angle+bend*t
		var p:=a+Vector2.UP.rotated(path)*length*t
		stem(prev,p,(8.5-5.*t)*scale,Color(.42,.98,.03))
		prev=p
		if t<.14:continue
		for side:float in [-1.,1.]:
			if rng.randf()<.23: continue
			var d:=Vector2.UP.rotated(path+side*rng.randf_range(.37,1.29))
			var end:=p+d*scale*rng.randf_range(83.,206.)*(1.-.73*t*t)
			var twig:=rng.randf_range(.76,1.13)*value*(.74+.47*t)
			stem(p,end,4.6*scale,Color(.41,.68,.12))
			var number:=rng.randi_range(7,14)
			for j in number:
				var f:=(j+1.)/number
				var point:=p.lerp(end,f)
				var rot:=rng.randf_range(.46,1.31)*(-1. if j%2 else 1.)
				var heading:=d.rotated(rot).angle()+PI*.5
				var s:=rng.randf_range(22.,53.)*scale*(1.-.21*t)
				leaf(point,heading,s,twig*rng.randf_range(.72,1.21),.1+.53*t+.21*f)

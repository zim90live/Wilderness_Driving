extends SceneTree
## Generate an open silhouette with many individually lit sprays. Coverage
## masks encode needle tone, woody tissue and new growth, never a whole tree.
const W:=768
const H:=1024
var image:=Image.create(W,H,false,Image.FORMAT_RGBA8)
var rng:=RandomNumberGenerator.new()

func line(a:Vector2,b:Vector2,width:float,c:Color)->void:
	var steps:=maxi(1,ceili(a.distance_to(b)*1.03))
	for i in steps+1:
		var t:=float(i)/steps
		var p:=a.lerp(b,t)
		var r:=roundi(width*(.5-.31*t))
		if p.x<=r or p.x>=W-r-1 or p.y<=r or p.y>=H-r-1:continue
		if r>0:image.fill_rect(Rect2i(roundi(p.x)-r,roundi(p.y)-r,1+2*r,1+2*r),c)
		else:image.set_pixelv(p.round(),c)

func twig(base:Vector2,angle:float,l:float,tone:float)->void:
	var dir:=Vector2.UP.rotated(angle)
	var b:=base+dir*l
	line(base,b,3.,Color(.45,.46,.12))
	for i in 26:
		var t:=i/26.
		var a:=base.lerp(b,t)
		var side:=-1. if i%2 else 1.
		var len:=rng.randf_range(7.,23.)*(1.-t**4)*minf(1.3,l/42.)
		var tip:=a+dir.rotated(rng.randf_range(.43,1.18)*side)*len
		var value:=tone*rng.randf_range(.75,1.17)*(.73+.33*t)
		line(a,tip,rng.randf_range(1.75,4.2),Color(value,.0,.22+t*.44))
	line(b-dir*2.,b+dir*6.,2.,Color(tone+.07,0.,.96))

func fan(root:Vector2,angle:float,l:float,bright:float)->void:
	var prev:=root
	var count:=clampi(roundi(l/13.),6,22)
	var bias:=rng.randf_range(-.49,.49)
	for j in count:
		var t:=(j+1.)/count
		var axis:=angle+bias*t
		var tip:=root+Vector2.UP.rotated(axis)*l*t
		line(prev,tip,4.3-t*1.85,Color(.34,.87,.07))
		prev=tip
		if t<.16:continue
		for side:float in [-1.,1.]:
			if rng.randf()<.135:continue
			var a:=axis+side*rng.randf_range(.41,1.14)
			var length:=rng.randf_range(43.,79.)*minf(l/183.,1.2)*(1.-t**3*.74)
			twig(tip,a,length,bright*rng.randf_range(.81,1.14)*(.76+t*.28))
	twig(prev,angle+bias,38.,bright*1.16)

func _initialize()->void:
	rng.seed=51473
	var last:=Vector2(W/2.,H+10.)
	for i in 25:
		var t:=(i+1.)/25.
		var p:=Vector2(W/2.+sin(t*11.8)*17.*t,H-t*951.)
		line(last,p,17.5*(1.-t)+3.,Color(.405,.97,.015))
		last=p
		for s:float in [-1.,1.]:
			var root:=p+Vector2(s*rng.randf_range(0.,5.),rng.randf_range(-14.,14.))
			if (i>1 and rng.randf()<.095) or i>=23:continue
			var angle:=s*rng.randf_range(.64,1.56)*(1.-t**2*.23)
			var length:=(238.+79.*sin(t*4.6))*rng.randf_range(.52,1.09)*(1.-pow(t,4.)*.46)
			fan(root,angle,length,rng.randf_range(.44,.70)+t*.12)
	fan(last+Vector2.DOWN*61.,-.82,78.,.74)
	fan(last+Vector2.DOWN*49.,.51,68.,.76)
	twig(last,.05,49.,.74)
	var err:=image.save_png("res://assets/valley/spray.png")
	print("spray ",error_string(err))
	quit(err)

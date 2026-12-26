extends SceneTree
## Periodic data textures for the original stone and trunks.
## R albedo modulation, GB tangent slopes, A lichen or lifted bark.
const SIZE:=768
var rng:=RandomNumberGenerator.new()

func field(seed_value:int,frequency:float,cell:=false,warp:=0.,stretch:=1.)->Image:
	var noise:=FastNoiseLite.new()
	noise.seed=seed_value
	noise.noise_type=FastNoiseLite.TYPE_CELLULAR if cell else FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency=frequency
	noise.fractal_octaves=1 if cell else 4
	noise.fractal_gain=.47
	if cell:
		noise.cellular_return_type=FastNoiseLite.RETURN_DISTANCE2_SUB
		noise.cellular_distance_function=FastNoiseLite.DISTANCE_EUCLIDEAN
		noise.cellular_jitter=.85
	if warp>0.:
		noise.domain_warp_enabled=true
		noise.domain_warp_frequency=frequency*.63
		noise.domain_warp_amplitude=warp
	var m:=noise.get_seamless_image(SIZE,roundi(SIZE/stretch),false,false,.198)
	if stretch>1.:m.resize(SIZE,SIZE,Image.INTERPOLATE_CUBIC)
	return m

func material(wood:bool)->void:
	var low:=field(32,.009,false,21.,2. if wood else 1.)
	var folds:=field(719,.051 if wood else .018,true,4.7 if wood else 19.,4. if wood else 1.)
	var faults:=field(885,.027 if wood else .0065,true,7. if wood else 26.,6. if wood else 1.)
	var mid:=field(180,.098 if wood else .065,false,6.,5. if wood else 1.)
	var grain:=field(903,.394,false,2.3,3. if wood else 1.)
	var height:=PackedFloat32Array()
	height.resize(SIZE*SIZE)
	var data:=Image.create(SIZE,SIZE,true,Image.FORMAT_RGBA8)
	for y in SIZE:
		for x in SIZE:
			var base:=low.get_pixel(x,y).r
			var patch:=mid.get_pixel(x,y).r
			var sand:=grain.get_pixel(x,y).r
			var tile:=folds.get_pixel(x,y).r
			var seam:=faults.get_pixel(x,y).r
			var tone:=0.
			var top:=0.
			var h:=0.
			var white:=rng.randf()-.5
			if wood:
				var cut:=smoothstep(.014,.245,seam+.105*(patch-.5))
				var crack:=smoothstep(.007,.206,tile+.10*(sand-.5))
				var stripe:=sin(x*1.7+6.8*patch+4.*base+tile*.8)
				h=.49*cut+.19*crack+.21*patch+.103*sand+.014*stripe
				tone=.21*patch+.16*base+.14*sand+.34*cut+.25*crack-.065+.05*stripe+.044*white
				top=smoothstep(.56,.89,patch+.14*sand+.19*base-.08)
			else:
				# Intersect long joints with smaller, discontinuous quartz seams.
				var broken:=smoothstep(.019,.079,tile+.022*(sand-.5))
				var crack:=smoothstep(.003,.039,seam+.011*(patch-.48)+.006*white)
				var ore:=smoothstep(.63,.77,sand*.66+patch*.39+.32*white)
				var mica:=smoothstep(.63,.81,(1.-sand)*.49+.53*base-.30*white)
				var fracture:=(1.-crack)*smoothstep(.20,.69,patch*.46+base*.65)
				var band:=(1.-broken)*smoothstep(.37,.72,base*.7+tile*.14+patch*.27)
				h=.32*base+.21*patch+.077*sand+.06*tile+.04*white-.39*fracture-.13*band+.08*ore
				tone=.52+.18*(base-.5)+.23*(patch-.5)+.25*(sand-.5)+.135*white+.235*ore-.22*mica-.33*fracture-.16*band
				top=smoothstep(.36,.74,base*.78+patch*.32+.14*tile+.24*(sand-.6))
			height[y*SIZE+x]=h
			data.set_pixel(x,y,Color(clampf(tone,0.,1.),0.,0.,top))
	for y in SIZE:
		for x in SIZE:
			var du:=height[y*SIZE+(x+1)%SIZE]-height[y*SIZE+(x+SIZE-1)%SIZE]
			var dv:=height[((y+1)%SIZE)*SIZE+x]-height[((y+SIZE-1)%SIZE)*SIZE+x]
			var value:=data.get_pixel(x,y)
			var strength:=1.34 if wood else 1.96
			value.g=clampf(.5+du*strength,0.,1.)
			value.b=clampf(.5+dv*strength,0.,1.)
			data.set_pixel(x,y,value)
	data.generate_mipmaps()
	var out:="res://assets/valley/%s.res"%("bark" if wood else "granite")
	var err:=ResourceSaver.save(data,out,ResourceSaver.FLAG_COMPRESS)
	print(out," ",error_string(err))
	assert(err==OK)

func _initialize()->void:
	rng.seed=52917
	material(false)
	material(true)
	quit()

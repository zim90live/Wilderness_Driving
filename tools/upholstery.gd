extends SceneTree
## Tiled, embossed hide and woven cloth. No photographic input.
const N:=512
const CELLS:=43
var rng:=RandomNumberGenerator.new()
var seeds:=PackedVector2Array()
var values:=PackedFloat32Array()
var rough:=PackedFloat32Array()
func _at(x:int,y:int)->float:
	return values[posmod(x,N)+N*posmod(y,N)]
func _initialize()->void:
	rng.seed=61539
	for j in CELLS*CELLS:
		seeds.append(Vector2(rng.randf(),rng.randf())*.87+Vector2(.065,.065))
		rough.append(rng.randf_range(.75,1.15))
	values.resize(N*N)
	for y in N:
		for x in N:
			var p:=Vector2(x,y)*float(CELLS)/N
			# Deform the cell boundaries without seams across repetitions.
			p+=Vector2(sin(TAU*y*34./N)+.45*sin(TAU*(x*31+y*13)/N),sin(TAU*x*23./N))*.059
			var u:=floori(p.x)
			var v:=floori(p.y)
			var first:=INF
			var next:=INF
			var tone:=0.
			for j in range(v-1,v+2):
				for i in range(u-1,u+2):
					var id:=posmod(j,CELLS)*CELLS+posmod(i,CELLS)
					var d:=p.distance_squared_to(Vector2(i,j)+seeds[id])
					if d<first:
						next=first
						first=d
						tone=rough[id]
					elif d<next:next=d
			var gap:=sqrt(next)-sqrt(first)
			var plateau:=smoothstep(0.,.142,gap)*.44+minf(.34,gap*.69)
			var noise:=rng.randf()
			values[x+N*y]=.069+plateau*tone+.19*noise
	var tile:=Image.create(N,N,false,Image.FORMAT_RGBA8)
	for y in N:
		for x in N:
			var wx:=TAU*float(x)/8.
			var wy:=TAU*float(y)/8.
			var twill:=.5+.24*sin(wx)*sin(wy)+.157*cos(wy-wx)*cos(wx+wy)+.17*rng.randf_range(-1.,1.)
			tile.set_pixel(x,y,Color(_at(x,y),.5+.63*(_at(x-1,y)-_at(x+1,y)),.5+.63*(_at(x,y-1)-_at(x,y+1)),twill))
	tile.generate_mipmaps()
	var texture:=ImageTexture.create_from_image(tile)
	var err:=ResourceSaver.save(texture,"res://assets/sable/trim.res",ResourceSaver.FLAG_COMPRESS)
	print("trim bake ",error_string(err))
	quit(err)

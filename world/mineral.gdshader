shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D rock_data : filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D dirt : filter_linear_mipmap,repeat_enable;
uniform sampler2D grit : filter_linear_mipmap,repeat_enable;
uniform bool bark=false;
uniform bool hardwood=false;
uniform float rain=0.;
varying vec3 wp;
varying vec3 wn;
varying float local_y;
varying flat float variety;
varying flat float small;
void vertex(){
	vec3 root=MODEL_MATRIX[3].xyz;
	variety=fract(sin(dot(root.xz,vec2(14.7415,73.861)))*713.04);
	small=float(length(MODEL_MATRIX[0].xyz)<.22);
	if(bark){
		// Low taper and an irregular buttress. The upper trunk keeps the
		// same radius where the first living branches are connected.
		float k=1.-smoothstep(-5.74,-3.92,VERTEX.y);
		float flare=.18+.155*sin(UV.x*37.699+variety*5.+.52*VERTEX.y)+.082*cos(UV.x*56.548);
		VERTEX.xz*=1.+k*k*(.57+2.2*flare)+.05*sin(25.133*UV.x+VERTEX.y*.65);
	}
	wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	wn=normalize(MODEL_NORMAL_MATRIX*NORMAL);
	local_y=VERTEX.y;
}
void fragment(){
	vec3 n=normalize(wn);
	vec3 col;
	float rough=.83;
	float spec=.32;
	vec3 weights=abs(n);
	weights*=weights;
	weights*=weights;
	weights/=max(.00001,dot(weights,vec3(1.)));
	if(bark){
		vec2 trunk=vec2(UV.x*2.+variety,wp.y*.47);
		vec4 groove=texture(rock_data,trunk);
		vec3 weather=texture(dirt,trunk*vec2(1.8,.83)).rgb-.5;
		float moss=smoothstep(.46,.84,groove.a*.7+weather.r*.47+n.z*.2+.113)*.72;
		float l=groove.r-.49;
		col=mix(vec3(.309,.224,.163),vec3(.343,.294,.232),variety);
		col*=1.+l*1.17+weather.r*.89+.13*n.y;
		col=mix(col,vec3(.235,.252,.151),moss);
		if(hardwood){
			vec4 scar=texture(rock_data,trunk.yx*vec2(.88,.52));
			float knots=smoothstep(.52,.81,scar.a*.81+scar.r*.32+weather.r*.83);
			float fleck=1.-smoothstep(.19,.37,scar.r+weather.r*.33);
			float wrap=smoothstep(-5.55,-3.97,local_y+groove.a*.63+weather.r*.6);
			vec3 pale=mix(vec3(.538,.509,.431),vec3(.748,.729,.643),variety);
			pale*=.91+weather.r*.62+scar.r*.22;
			col=mix(col,pale*(1.-.69*max(fleck,knots)),.95*wrap);
		}
		col*=.54+.46*smoothstep(-5.65,-4.69,local_y);
		vec3 circ=vec3(-n.z,0.,n.x);
		n=normalize(n-.88*(circ*(groove.g-.5)+vec3(0.,groove.b-.5,0.)));
		rough=.985;
		spec=.18;
	}else if(small>.5){
		vec3 grit_sample=texture(grit,wp.xz*.92+wp.y*vec2(1.07,.61)).rgb-.5;
		col=mix(vec3(.236,.224,.213),vec3(.49,.424,.34),variety);
		col*=.86+grit_sample.r*.88+.13*max(0.,n.y);
		n=normalize(n+grit_sample*.44);
	}else{
		// Triplanar projection at a constant physical scale across blocks.
		vec3 p=wp*.406+vec3(.25,.719,.44)*variety;
		vec4 x=texture(rock_data,p.zy);
		vec4 y=texture(rock_data,p.xz);
		vec4 z=texture(rock_data,p.xy);
		vec4 data=x*weights.x+y*weights.y+z*weights.z;
		vec2 slope_x=x.gb-.5, slope_y=y.gb-.5, slope_z=z.gb-.5;
		vec3 grad=vec3(0.,slope_x.y,slope_x.x)*weights.x+vec3(slope_y.x,0.,slope_y.y)*weights.y+vec3(slope_z.x,slope_z.y,0.)*weights.z;
		vec3 g=texture(grit,p.xz*2.3+p.y*vec2(.82,1.75)).rgb-.5;
		vec3 macro=texture(dirt,p.xz*.64+p.y*vec2(.07,.49)).rgb-.5;
		float vein=1.-smoothstep(.023,.079,abs(sin(18.*p.y+3.46*p.z-2.7*p.x+macro.r*4.+g.r*.39)));
		float pocket=data.a*.64+macro.r*.91+g.r*.45+max(n.y,0.)*.32;
		float lichen=smoothstep(.51,.605,pocket)*(.33+.46*smoothstep(.35,.68,data.r+macro.r*.79));
		float moss=smoothstep(.65,.84,pocket+max(0.,n.z)*.085-.26*variety);
		col=mix(vec3(.315,.331,.34),vec3(.444,.382,.322),variety);
		col*=.82+.23*COLOR.r+1.32*(data.r-.52)+.77*macro.r+.56*g.r;
		col+=vein*vec3(.104,.088,.063)*smoothstep(.26,.63,data.r);
		col=mix(col,vec3(.398,.401,.285)*(1.+g.r*.96+macro.r),lichen);
		col=mix(col,vec3(.195,.235,.114)*(1.+g.r*.84),moss*.86);
		col*=mix(.48,1.,smoothstep(-.10,.42,local_y));
		float damp=1.-smoothstep(.02,.37,wp.y+g.r*.19+macro.r*.18);
		col*=1.-damp*.42;
		rough=.89-.17*data.r+.07*lichen-.53*damp;
		spec+=.09*damp;
		n=normalize(n-.75*(grad-n*dot(n,grad))+.27*(g-n*dot(g,n)));
	}
	NORMAL=normalize((VIEW_MATRIX*vec4(n,0.)).xyz);
	ALBEDO=max(vec3(.018),col*(1.-rain*.235));
	if(!OUTPUT_IS_SRGB)ALBEDO=pow(ALBEDO,vec3(2.2));
	ROUGHNESS=max(.158,rough*(1.-.43*rain));
	SPECULAR=spec+rain*.118;
}

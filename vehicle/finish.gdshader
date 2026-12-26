shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D soil : repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D grit : repeat_enable,filter_linear_mipmap;
uniform vec3 paint : source_color=vec3(.86,.45,.13);
uniform float mud=0.;
uniform float wear=0.;
uniform float wet=0.;
uniform float shine=.3;
uniform float metal=.27;
uniform bool wheel=false;
uniform vec3 plane_n=vec3(.0,1.,0.);
uniform vec3 patch;
uniform float squash;
uniform vec3 floor_normal=vec3(0.,1.,0.);
uniform vec3 footprint;
uniform float floor_squash;
uniform float side_squash;
uniform vec3 side_normal;
uniform vec3 side_point;
varying vec3 local;
varying vec3 normal_m;
void vertex(){
	local=VERTEX;
	normal_m=NORMAL;
	if(wheel && squash>.0001) {
		// Push tread above the plane, bulge the sidewall just above the footprint.
		vec3 n=normalize((vec4(plane_n,0.)*MODEL_MATRIX).xyz);
		vec3 center=MODEL_MATRIX[3].xyz;
		float h=dot(plane_n,center-patch)+dot(n,VERTEX);
		float radial=length(VERTEX.yz);
		VERTEX+=n*min(max(-h,.0),squash)*smoothstep(.29,.40,radial);
		VERTEX.x+=sign(VERTEX.x)*squash*.30*smoothstep(.24,.37,radial)*(1.-smoothstep(.044,.153,abs(h)));
	}
	if(wheel && floor_squash>.0001){
		vec3 n=normalize((vec4(floor_normal,0.)*MODEL_MATRIX).xyz);
		float h=dot(floor_normal,MODEL_MATRIX[3].xyz-footprint)+dot(n,VERTEX);
		VERTEX+=n*clamp(-h,0.,floor_squash)*smoothstep(.29,.40,length(local.yz));
	}
	if(wheel && side_squash>.0001){
		vec3 n=normalize((vec4(side_normal,0.)*MODEL_MATRIX).xyz);
		float h=dot(side_normal,MODEL_MATRIX[3].xyz-side_point)+dot(n,VERTEX);
		// Keep the bead seated while the shoulder yields against a wall.
		VERTEX+=n*clamp(.002-h,0.,side_squash+.008)*smoothstep(.222,.301,length(local.yz));
	}
}
void fragment(){
	vec3 w=pow(abs(normal_m),vec3(4.));
	w/=max(.001,dot(w,vec3(1.)));
	vec2 a=vec2(local.z+local.x,local.y);
	vec3 grain=texture(soil,a*1.34).rgb;
	float v=texture(grit,a*1.66+grain.g*.004).r;
	float c=texture(soil,a*.47).r;
	float top=local.y+.746;
	float threshold=.47+mud*.60+c*.26+grain.r*.19;
	float base=1.-smoothstep(.21,1.48,top);
	float dirt=(1.-smoothstep(threshold-.18,threshold+.17,top+v*.23))*mud;
	dirt+=smoothstep(.63,.902,v+.19*grain.g)*mud*(1.-smoothstep(.51,1.37,top));
	float ao=mix(.50,1.,smoothstep(.31,.92,top));
	if(wheel){
		base=1.;
		dirt=mud*(.92-.41*smoothstep(.368,.415,length(local.yz)));
		ao=.77+.23*smoothstep(.149,.356,length(local.yz));
	}
	float dust=clamp((base*.24+wear*.18)*(.38+c+.28*v),0.,.68);
	vec3 body=mix(paint,vec3(.39,.332,.251),dust);
	body*=1.+(grain.r-.51)*.081;
	vec3 clay=mix(vec3(.128,.092,.074),vec3(.367,.265,.184),smoothstep(.21,.82,grain.r+v*.15));
	vec3 color=mix(body,clay,clamp(dirt*(.63+c),0.,.97));
	float film=wet*smoothstep(.21,.62,c*.56+v*.44+.23*max(.0,normal_m.y));
	float cavity=mix(.62,1.,clamp(COLOR.r,.15,1.));
	ALBEDO=color*ao*cavity*(1.-film*(wheel?.23:.09));
	ROUGHNESS=clamp(shine+dust*.29+grain.r*.038+dirt*.24-film*(wheel?.32:.17),.106,.95);
	METALLIC=metal*(1.-clamp(dirt+dust,0.,1.));
	SPECULAR=mix(.42,.19,clamp(dirt,0.,1.))*cavity;
}

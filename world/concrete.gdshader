shader_type spatial;
render_mode diffuse_burley,specular_schlick_ggx;
#include "res://world/contact.gdshaderinc"
uniform sampler2D aggregate : repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D concrete : repeat_enable,filter_linear_mipmap_anisotropic;
uniform float rain=0.;
varying vec3 wp;
varying vec2 inset;
varying float top;
void vertex(){
	wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	inset=VERTEX.xz*vec2(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[2].xyz));
	top=max(0.,NORMAL.y);
}
void fragment(){
	vec2 halfsize=vec2(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[2].xyz))*.5;
	vec2 uv=wp.xz+wp.y*vec2(.52,.86);
	vec3 coarse=texture(concrete,uv*.51).rgb;
	vec3 grains=texture(aggregate,uv*1.75).rgb;
	float grit=grains.r-.5;
	float stain=texture(concrete,uv*.087).g;
	vec3 base=vec3(.448,.433,.401)*(.70+grit*.33+coarse.r*.29+stain*.31);
	float grooves=abs(fract((wp.x+wp.y*1.8)/2.44)-.5);
	float joint=1.-smoothstep(.001,.004+fwidth(grooves),grooves);
	base*=1.-joint*.32;
	float edge=halfsize.x-abs(inset.x);
	float wear=smoothstep(.28,.49,coarse.b+grit*.33);
	float band=(1.-smoothstep(.114,.124,edge+grit*.019))*top*wear;
	float across=fract((wp.z+.56*edge)*2.35);
	float stripe=smoothstep(.055,.084,across)*(1.-smoothstep(.45,.481,across));
	vec3 hazard=mix(vec3(.904,.571,.117),vec3(.076,.083,.081),stripe);
	base=mix(base,hazard*(.96+.23*grit),band);
	float seam=halfsize.y-abs(inset.y);
	base*=.64+.36*smoothstep(0.,.025,seam+grit*.008);
	vec2 occlusion=occlusion_m(wp);
	float shadow=dot(occlusion,vec2(.5,.40));
	ALBEDO=base*(1.-min(.88,shadow))*(1.-.23*rain);
	if(!OUTPUT_IS_SRGB) ALBEDO=pow(ALBEDO,vec3(2.2));
	ROUGHNESS=mix(.852,.44,rain)+grit*.085;
	SPECULAR=.25+.21*rain;
}

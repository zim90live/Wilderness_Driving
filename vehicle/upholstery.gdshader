shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D trim : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 pigment : source_color = vec3(.24);
uniform float gloss = .26;
uniform float density = 6.;
uniform float weave = .0;
uniform float gain = 1.;
varying vec3 place;
varying vec3 face;
void vertex(){
	place=VERTEX*density;
	face=NORMAL;
}
void fragment(){
	vec3 w=pow(abs(face),vec3(5.));
	w/=max(.0001,w.x+w.y+w.z);
	vec4 front=texture(trim,place.xy);
	vec4 top=texture(trim,place.xz);
	vec4 side=texture(trim,place.zy);
	vec4 data=side*w.x+top*w.y+front*w.z;
	vec3 rough=vec3(0.,side.b-.5,side.g-.5)*w.x+
		vec3(top.g-.5,0.,top.b-.5)*w.y+vec3(front.gb-.5,0.)*w.z;
	float relief=mix(data.r-.55,data.a-.50,weave);
	vec3 axis=normalize(face+rough*gain*mix(.43,.17,weave));
	NORMAL=normalize(mat3(VIEW_MATRIX)*MODEL_NORMAL_MATRIX*axis);
	float cavity=clamp(COLOR.r,.2,1.);
	float occlusion=mix(.57,1.,cavity);
	ALBEDO=pigment*occlusion*(1.+gain*relief*.53);
	METALLIC=0.;
	ROUGHNESS=clamp(1.-gloss-relief*gain*.23,.32,.96);
	SPECULAR=mix(.37,.19,weave)*occlusion;
}

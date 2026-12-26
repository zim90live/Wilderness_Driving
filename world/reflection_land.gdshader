shader_type spatial;
render_mode specular_disabled, shadows_disabled;
uniform sampler2D heights : repeat_disable,filter_linear;
uniform sampler2D road : repeat_disable,filter_linear;
uniform sampler2D albedo : repeat_enable,filter_linear_mipmap;
varying vec2 p;
varying float shoreline;
void vertex(){
	p=(VERTEX.xz*2.+640.5)/1281.;
	shoreline=textureLod(heights,p,.0).r;
	VERTEX.y=max(.0,shoreline);
}
void fragment(){
	vec3 land=texture(road,p).rgb;
	vec3 base=mix(vec3(.23,.197,.15),vec3(.217,.261,.099),land.b);
	base=mix(base,vec3(.336,.286,.238),land.r);
	base=mix(base,vec3(.16,.24,.286),1.-smoothstep(.0,.18,shoreline));
	ALBEDO=base*(.67+.69*texture(albedo,p*30.).r);
	if(!OUTPUT_IS_SRGB) ALBEDO=pow(ALBEDO,vec3(2.2));
	ROUGHNESS=1.;
}

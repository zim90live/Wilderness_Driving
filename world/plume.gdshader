shader_type spatial;
render_mode cull_disabled, depth_draw_never, diffuse_lambert, specular_disabled;
uniform sampler2D cloud : repeat_enable, filter_linear_mipmap;
void vertex(){
	MODELVIEW_MATRIX=VIEW_MATRIX*mat4(INV_VIEW_MATRIX[0],INV_VIEW_MATRIX[1],INV_VIEW_MATRIX[2],MODEL_MATRIX[3]);
	MODELVIEW_MATRIX[0].xyz*=length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX[1].xyz*=length(MODEL_MATRIX[1].xyz);
}
void fragment(){
	vec2 p=UV-.5;
	float d=length(p);
	float noise=texture(cloud,UV*.55+vec2(.034,.013)*TIME).g;
	ALBEDO=COLOR.rgb;
	ALPHA=(1.-smoothstep(.03,.49,d))*COLOR.a*(.31+noise);
	NORMAL=mat3(VIEW_MATRIX)*vec3(0.,1.,0.);
	ROUGHNESS=1.;
}

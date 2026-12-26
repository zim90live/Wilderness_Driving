shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
void fragment(){
	ALBEDO=COLOR.rgb;
	if(!OUTPUT_IS_SRGB) ALBEDO=pow(ALBEDO,vec3(2.2));
	ROUGHNESS=COLOR.a;
	METALLIC=(1.-smoothstep(.14,.42,COLOR.a))*.63;
}

shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform float surface_c=24.0;
uniform float water_film=0.0;
varying vec2 radial_pos;
void vertex(){
	radial_pos=VERTEX.yz;
}
void fragment(){
	float r=length(radial_pos);
	float cut=sin(r*4300.0+1.6*sin(2300.0*r));
	float rings=cut*clamp(1.0-1450.0*fwidth(r),0.0,1.0);
	float band=smoothstep(0.107,0.113,r)*(1.0-smoothstep(0.167,0.171,r));
	float score=0.5+0.5*sin(611.0*r+sin(234.0*r));
	vec3 metal=mix(vec3(0.29,0.25,0.21),vec3(.59,.56,.522),band);
	ALBEDO=metal*(.90+.043*rings+.072*score)*COLOR.rgb;
	METALLIC=.83;
	ROUGHNESS=.5-band*(.177+.045*score)-.072*water_film;
	// Heat tint appears only after exceptional sustained abuse.
	float red=smoothstep(452.0,755.0,surface_c);
	EMISSION=vec3(1.08,.074+.194*red,.018)*red*(.23+.77*band);
}

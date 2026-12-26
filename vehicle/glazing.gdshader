shader_type spatial;
render_mode cull_disabled, depth_draw_never, diffuse_burley, specular_schlick_ggx;
uniform sampler2D grit : repeat_enable, filter_linear_mipmap;
uniform float wet=0.;
uniform sampler2D side_image : source_color, repeat_disable, filter_linear;
uniform sampler2D end_image : source_color, repeat_disable, filter_linear;
uniform mat4 side_projection;
uniform mat4 end_projection;
uniform vec2 panes;
varying vec3 panel;
varying flat vec3 eye;
varying flat float side_pane;
void vertex(){
	panel=VERTEX;
	side_pane=abs(NORMAL.x);
	eye=(inverse(MODEL_MATRIX)*vec4(CAMERA_POSITION_WORLD,1.)).xyz;
}
void fragment(){
	if(dot(NORMAL,VIEW)<0.) NORMAL=-NORMAL;
	bool inside=abs(eye.x)<.905 && eye.z>-.84 && eye.z<2.249 && eye.y<1.081;
	float grazing=pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),3.);
	bool side=side_pane>.72;
	bool windshield=panel.z<-.48 && !side;
	vec2 uv=vec2(side?panel.z:panel.x,panel.y);
	float stripes=texture(grit,uv*vec2(2.74,.33)).r;
	float drop=smoothstep(.596,.744,texture(grit,uv*2.85).g+stripes*.09)*wet;
	float tint=windshield?.44:((panel.z>.21)?.65:.54);
	ALBEDO=vec3(.055,.095,.105)+vec3(.067,.081,.085)*drop;
	METALLIC=.28+grazing*.43;
	SPECULAR=.67;
	ROUGHNESS=.137+drop*.29;
	float opacity=mix(tint,.956,grazing);
	float coverage=side ? panes.x*sign(panel.x) : panes.y*sign(panel.z);
	if(!inside && coverage>.005){
		vec4 p=side ? side_projection*vec4(panel,1.) : end_projection*vec4(panel,1.);
		vec2 st=p.xy/max(p.w,.01)*vec2(.5,-.5)+.5;
		st+=(drop*.019)*vec2(1.,.6);
		vec2 border=min(st,1.-st);
		float weight=smoothstep(.006,.08,min(border.x,border.y))*coverage;
		vec3 reflected=side?texture(side_image,st).rgb:texture(end_image,st).rgb;
		float brightness=(.45+.49*grazing)*weight;
		EMISSION=reflected*brightness*vec3(.79,.917,.989);
		SPECULAR*=1.-.83*weight;
		METALLIC*=1.-.72*weight;
		opacity+=.094*weight;
	}
	ALPHA=inside?.045:min(.98,opacity);
}

shader_type spatial;
render_mode depth_draw_never;
uniform sampler2D heights : repeat_disable, filter_linear;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D reflected : source_color, repeat_disable, filter_linear;
uniform mat4 lake_projection;
uniform float reflection_mix=0.;
uniform float direction=1.;
uniform mat4 underbody;
uniform float wake;
uniform float rain=0.;
varying vec3 wp;
void vertex(){wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
void fragment(){
	vec2 uv=(wp.xz*2.+640.5)/1281.;
	float depth=-texture(heights,uv).r;
	vec3 a=texture(noise_tex,wp.xz*vec2(.097,.156)+vec2(.036,.014)*TIME).rgb-.5;
	vec3 b=texture(noise_tex,wp.xz*vec2(.143,.31)-vec2(.024,.013)*TIME).rgb-.5;
	vec3 foam_tex=texture(noise_tex,wp.xz*.45-vec2(.052,.011)*TIME).rgb;
	vec2 local=(underbody*vec4(wp,1.)).xz;
	local.y*=direction;
	float root=abs(local.x);
	float trail=smoothstep(-2.71,-.83,local.y)*(1.-smoothstep(1.45,9.,local.y));
	float wake_d=abs(root-.94-.189*(local.y+1.32)+a.r*.35);
	float froth=(1.-smoothstep(.07,.62,wake_d+b.r*.34))*trail*wake;
	float ring=length(vec2(local.x*.8,local.y*.6));
	float bow=(1.-smoothstep(.08,.57,abs(ring-1.06)))*wake;
	float agitation=max(froth,bow);
	vec2 wave=(a.gb+b.bg)*.211 + (foam_tex.gb-.5)*agitation*.85;
	if(rain>0.){
		vec2 cell=wp.xz*6.;
		vec2 id=floor(cell);
		float tag=fract(sin(dot(id,vec2(63.1,127.2)))*4271.31);
		float phase=fract(TIME*2.4+tag*3.);
		vec2 shift=fract(cell)-.5;
		float ringlet=sin((length(shift)-phase*.41)*68.)*exp(-abs(length(shift)-phase*.41)*32.);
		wave+=shift*ringlet*(1.-phase)*.6*rain;
		wave+=rain*(a.gb-b.gb)*.36;
	}
	NORMAL=normalize((VIEW_MATRIX*vec4(wave.x,1.,wave.y,0.)).xyz);
	float f=pow(1.-max(dot(NORMAL,VIEW),0.),3.);
	float foam=smoothstep(.28,.85,agitation*(.08+foam_tex.g*1.35+a.r));
	ALBEDO=mix(vec3(.141,.244,.24),vec3(.037,.121,.142),smoothstep(0.,1.,depth));
	float cover=0.;
	vec3 mirror=vec3(.0);
	if (reflection_mix>.001){
		vec4 proj=lake_projection*vec4(wp,1.);
		vec2 sample_uv=proj.xy/max(proj.w,.01)*vec2(.5,-.5)+.5;
		vec2 ripple=(VIEW_MATRIX*vec4(wave.x,0.,wave.y,0.)).xy;
		sample_uv+=ripple*vec2(.076,.21);
		vec2 edge=min(sample_uv,1.-sample_uv);
		cover=smoothstep(.0,.045,min(edge.x,edge.y))*reflection_mix;
		cover*=1.-smoothstep(63.,101.,distance(CAMERA_POSITION_WORLD,wp));
		mirror=texture(reflected,sample_uv).rgb;
	}
	float gloss=cover*(.106+.815*f)*(1.-foam);
	ALBEDO+=vec3(.18,.236,.245)*f*(1.-cover);
	ALBEDO=mix(ALBEDO,vec3(.68,.76,.75),foam);
	ALBEDO*=1.-gloss;
	EMISSION=mirror*gloss;
	SPECULAR=(.31-.21*foam)*(1.-.56*cover);
	ROUGHNESS=.24+agitation*.36;
	ALPHA=clamp(.18+depth*.56+f*.65+foam,.0,.95);
}

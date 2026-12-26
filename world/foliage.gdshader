shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
uniform sampler2D leaves : filter_linear_mipmap, repeat_disable;
uniform sampler2D canopy : filter_linear_mipmap, repeat_disable;
uniform int kind = 0;
uniform bool hardwood=false;
uniform vec3 vehicle;
uniform float rain=0.;
uniform vec3 tint = vec3(.17,.24,.136);
uniform vec3 highlight = vec3(.24,.28,.09);
varying vec3 from_eye;
varying flat vec3 subject;
varying flat float variation;
varying flat vec2 sky_cover;
varying float distance_m;
varying float fade;
varying float needle_height;
void vertex(){
	vec3 root=MODEL_MATRIX[3].xyz;
	float k=fract(sin(dot(root.xz,vec2(.33,.17)))*613.78);
	float hash=fract(sin(dot(root.zx,vec2(.067,1.79)))*2224.66);
	variation=k;
	distance_m=distance(root,MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
	fade=1.;
	needle_height=clamp(VERTEX.y/14.,0.,1.);
	sky_cover=vec2(0.);
	if(kind==1){
		fade=smoothstep(40.+k*8.,51.+k*8.,distance_m);
	}else if(kind==0){
		fade=1.-smoothstep(47.+k*8.,64.+k*8.,distance_m);
	}
	if(kind==2||kind==3){
		sky_cover=textureLod(canopy,(root.xz*2.+640.5)/1281.,0.).rg;
		float limit_m=kind==2 ? 49. : 91.;
		float f=1.-smoothstep(limit_m*.58,limit_m,distance_m);
		// A compact base stays below the hillside. Leaf tips fan out with
		// several heights even when many copies use the same blade mask.
		float tip=1.-UV.y;
		VERTEX.xz*=mix(kind==2?.39:.32,1.23+hash*.29,tip);
		VERTEX.y*=f*(.76+hash*.42+(UV.x-.5)*(.58-1.2*k));
		VERTEX.y-=(1.-f)*.21;
		float gust=sin(root.x*.91+root.z*1.7+TIME*1.72+VERTEX.y);
		VERTEX.x+=gust*max(0.,VERTEX.y)*(.053+rain*.061);
		VERTEX.xz+=vec2(.17,-.11)*tip*VERTEX.y*hash;
		NORMAL=normalize(vec3((UV.x-.5)*.31,1.,(hash-.5)*.24));
	}else{
		// Vary the crown width, height, lift and windward lean. The near
		// branch mesh and the far silhouette share all tree-level factors.
		float crown=clamp((VERTEX.y-1.8)/12.,0.,1.);
		float shape=.86+.34*hash;
		float bend=smoothstep(.0,1.,crown);
		VERTEX.xz*=shape+(k-.5)*.34*bend;
		VERTEX.y+=crown*(k-.46)*2.4;
		VERTEX.xz+=vec2(hash-.5,k-.5)*bend*.91;
		if(kind==0){
			float phase=sin(root.x*.16+root.z*.7+TIME*1.35+VERTEX.y*.75);
			VERTEX.x+=phase*(.048+rain*.092)*(1.-UV.y)*(.55+.45*bend);
		}
	}
	if(fade<.02)VERTEX=vec3(0.);
	from_eye=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz-MAIN_CAM_INV_VIEW_MATRIX[3].xyz;
	subject=vehicle-MAIN_CAM_INV_VIEW_MATRIX[3].xyz;
}
void fragment(){
	vec4 data=texture(leaves,UV);
	float h=1.-UV.y;
	float edge=kind==0?smoothstep(0.,.054,min(UV.x,1.-UV.x)):1.-smoothstep(.29,.499,abs(UV.x-.5));
	float presence=data.a*edge*fade;
	if(kind==2||kind==3){
		presence*=.85+.19*data.r;
		presence*=smoothstep(.01,.075,h);
	}
	if(kind!=1 && kind!=4 && distance_m<22.){
		float length2=dot(subject,subject);
		float t=clamp(dot(from_eye,subject)/max(.001,length2),0.,1.);
		float radius=mix(.32,1.72,t)*smoothstep(.72,6.4,length2);
		float clearance=length(from_eye-subject*t);
		presence*=smoothstep(radius,radius+.73,clearance);
	}
	if(kind==0)presence*=hardwood?.83+.37*data.r:.72+.485*data.r;
	// Double-sided leaves share the same upward-bent shading normals.
	if(!FRONT_FACING)NORMAL=-NORMAL;
	if(presence<.48)discard;
	ALPHA=presence;
	ALPHA_SCISSOR_THRESHOLD=.48;
	vec3 color=tint+highlight*(data.b*.56+.31*h);
	float ao=.63+.37*smoothstep(.06,.74,h);
	float shade=.77+variation*.48;
	if(kind==0||kind==1||kind==4){
		float cool=smoothstep(.05,.8,variation);
		color=mix(vec3(.156,.206,.111),vec3(.122,.174,.131),cool);
		color+=highlight*(.36*data.b+.13*h+.105*needle_height);
		color=mix(color,vec3(.215,.141,.085),data.g);
		if(hardwood){
			float amber=smoothstep(.41,.99,variation)*.58;
			color=mix(vec3(.231,.302,.113),vec3(.472,.376,.102),amber);
			color+=vec3(.106,.112,.032)*(.75*data.b+.53*needle_height);
			color=mix(color,mix(vec3(.24,.205,.15),vec3(.63,.59,.486),float(kind!=0)),data.g);
		}
		float crown=.71+.39*needle_height;
		if(kind==0){
			ao=crown*mix(.78,1.19,COLOR.r)*(.78+.31*h);
		}else{
			ao=crown*.81;
			NORMAL=normalize((VIEW_MATRIX*vec4(0.,1.,0.,0.)).xyz);
		}
	}else{
		float sun=clamp(1.-.22*sky_cover.r-.27*sky_cover.g,.67,1.);
		color*=sun;
		float dry=smoothstep(.18,.97,variation)*(1.-sky_cover.r*.82);
		color=mix(color,vec3(.533,.393,.187)*(.5+data.r),dry*(kind==2?.66:.22));
		color=mix(color,vec3(.203,.149,.108),data.g);
		if(kind==2){
			ao*=.87+.21*h;
			color*=.98;
		}else{
			ao*=.84+.24*h;
			color*=.79;
		}
	}
	ALBEDO=color*shade*ao*(data.r*1.19+.43)*(1.-rain*.15);
	if(!OUTPUT_IS_SRGB)ALBEDO=pow(ALBEDO,vec3(2.2));
	ROUGHNESS=.98;
}

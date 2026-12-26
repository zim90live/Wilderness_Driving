shader_type spatial;
render_mode cull_disabled, specular_disabled;
uniform sampler2D relief : repeat_disable, filter_linear;
uniform sampler2D slope : repeat_disable, filter_linear_mipmap;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D stones : repeat_enable, filter_linear_mipmap;
varying vec3 wp;
varying vec2 cell;
varying float elevation;
void vertex(){
	wp=VERTEX;
	cell=wp.xz*(.4/1441.)+.5;
	elevation=textureLod(relief,cell,.0).r;
	float back=smoothstep(300.,694.,max(abs(wp.x),abs(wp.z)));
	wp.y=elevation*(1.-.206*back);
	VERTEX.y=wp.y;
}
void fragment(){
	vec4 rock=texture(slope,cell);
	vec2 surface=rock.rg*2.-1.;
	vec3 outward=vec3(surface.x,sqrt(max(.001,1.-dot(surface,surface))),surface.y);
	vec2 p=wp.xz+wp.y*vec2(.29,-.48);
	vec3 g=texture(stones,p*.0171).rgb-.5;
	vec3 h=texture(noise_tex,p*.0059).rgb-.5;
	float broad=texture(noise_tex,p*.0015).r-.5;
	float niche=rock.b-.5;
	vec3 n=normalize(outward+vec3(g.g*.18+h.g*.27,.0,g.b*.18+h.b*.27));
	float bench=wp.y+.23*wp.x+.17*wp.z+broad*71.+h.r*14.+g.r*6.;
	float ledge=sin(bench*.193+cos(bench*.068)*2.1);
	float wood=smoothstep(.33,.75,n.y+h.r*.39)*(1.-smoothstep(91.,217.,wp.y+g.r*63.+broad*197.));
	float t=smoothstep(-.21,.28,h.r+.24*g.r-.59*broad+niche);
	vec3 stone=mix(vec3(.202,.203,.206),vec3(.394,.367,.337),t);
	stone*=1.+.097*ledge+g.r*.51+h.r*.31;
	vec3 trees=mix(vec3(.133,.185,.154),vec3(.31,.315,.21),smoothstep(.02,.29,g.r*.82+h.r+broad*.53));
	vec3 col=mix(stone,trees,wood);
	// Sheltered gullies have drift tongues well below the sunlit crest.
	float altitude=elevation+154.*niche+58.*n.z+61.*broad+42.*g.r+58.*h.r;
	float cold=smoothstep(264.,338.,altitude+104.*(n.y-.69));
	float deposit=smoothstep(.48,.77,n.y+niche*.56+h.r*.52-.15*g.r+.0008*(wp.y-319.));
	float snow=cold*deposit;
	vec3 ice=vec3(.574,.621,.662)*(1.+g.r*.33+h.r*.26);
	col=mix(col,ice,snow);
	col*=.62+.38*rock.a;
	NORMAL=normalize((VIEW_MATRIX*vec4(n,0.)).xyz);
	ALBEDO=col;
	if(!OUTPUT_IS_SRGB)ALBEDO=pow(ALBEDO,vec3(2.2));
	ROUGHNESS=.97;
}

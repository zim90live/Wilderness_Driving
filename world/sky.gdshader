shader_type sky;
uniform sampler2D weather : repeat_enable, filter_linear_mipmap;
uniform int day = 0;
uniform float rain = 0.;
void sky() {
	vec3 ray = EYEDIR;
	float h = max(.0,ray.y);
	float s = max(dot(ray,LIGHT0_DIRECTION),0.);
	vec3 horizon = day==0 ? vec3(.80,.853,.89) : (day==1 ? vec3(.995,.703,.50) : vec3(.142,.183,.268));
	vec3 zenith = day==0 ? vec3(.16,.38,.62) : (day==1 ? vec3(.27,.319,.504) : vec3(.021,.035,.082));
	vec3 col = mix(horizon,zenith,pow(min(h*1.2,1.),.57));
	vec2 uv = ray.xz / (h+.14)*.26;
	vec3 a = texture(weather,uv).rgb;
	vec3 b = texture(weather,uv*2.3+.33).rgb;
	float cloud = smoothstep(.51,.735,a.r*.86+b.g*.27)*smoothstep(.01,.28,h);
	vec3 tint = mix(vec3(.78,.785,.801),vec3(1.,.98,.93),a.g*1.5-.16);
	if(day==1){tint*=vec3(1.04,.738,.579);}
	if(day==2){tint*=.145;}
	col = mix(col,tint,cloud);
	col += LIGHT0_COLOR * (pow(s,9.)*.14 + pow(s,280.)*.56 + smoothstep(.99986,.99996,s)*5.) * (1.-.81*cloud);
	vec3 storm=vec3(.351,.402,.458)*(.53+.49*a.g+.28*b.r+.28*a.r);
	if(day==2){storm*=.19;} else if(day==1){storm*=vec3(1.21,1.,.91);}
	col=mix(col,storm,rain*(.78+.22*smoothstep(.0,.34,h)));
	if(ray.y<0.){col=mix(horizon,vec3(.204,.193,.168),smoothstep(.0,.17,-ray.y));}
	COLOR=col;
}

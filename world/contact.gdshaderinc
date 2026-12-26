// Short-range occlusion underneath the undertray and each articulated tyre.
// Coordinates are in the centre of mass frame used by Truck and Sable.
uniform mat4 underbody;
uniform vec4 hubs=vec4(-.345,-.345,-.342,-.342);
vec2 occlusion_m(vec3 world){
	vec3 local=(underbody*vec4(world,1.)).xyz;
	vec2 offset=local.xz-vec2(0.,.099);
	vec2 rim=max(abs(offset)-vec2(.652,1.755),vec2(0.));
	float shell=(1.-smoothstep(.035,.94,length(rim)))*(1.-smoothstep(.75,1.48,abs(local.y)));
	vec2 d=abs(offset)-vec2(.84,1.41);
	float height=local.z<.099 ? (local.x<0.?hubs.x:hubs.y) : (local.x<0.?hubs.z:hubs.w);
	float gap=height-local.y;
	float touch=1.-smoothstep(.388,.631,gap);
	float area=length(d*vec2(1.14,.89));
	float tyre=touch*(1.-smoothstep(.047,.359,area));
	tyre+=.24*touch*(1.-smoothstep(.058,.194,area));
	float below=1.-smoothstep(-.24,.18,local.y);
	return clamp(vec2(shell,tyre)*below,0.,1.2);
}

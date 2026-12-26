shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 eye;
uniform vec3 travel;
uniform float clock_time=0.;
uniform float saturation=1.;
uniform float lit=1.;
uniform mat4 cabin;
varying float weight;
void vertex(){
	// A world-locked repeating volume. The camera can drive through it
	// without dragging the shower around with the vehicle.
	vec3 area=vec3(26.,14.,26.);
	vec3 rain_velocity=vec3(.93,-10.8-INSTANCE_CUSTOM.w*3.8,.47);
	vec3 p=INSTANCE_CUSTOM.xyz*area+rain_velocity*clock_time;
	p=mod(p-eye+area*.5,area)-area*.5;
	float d=length(p);
	float gain=smoothstep(.7,1.7,d)*(1.-smoothstep(7.,12.9,d));
	vec3 local=(cabin*vec4(p+eye,1.)).xyz;
	if(abs(local.x)<.915 && abs(local.z-.806)<1.48 && local.y<1.12){gain=0.;}
	vec3 streak=(VIEW_MATRIX*vec4(rain_velocity-travel,0.)).xyz;
	vec2 direction=normalize(streak.xy+vec2(.0001,0.));
	float w=max(.004,d*.00117);
	float len=clamp(length(streak.xy)*.018,.05,.58)*(.52+.71*INSTANCE_CUSTOM.w);
	vec3 value=(VIEW_MATRIX*vec4(p+eye,1.)).xyz;
	value.xy+=vec2(direction.y,-direction.x)*VERTEX.x*w+direction*VERTEX.y*len;
	POSITION=PROJECTION_MATRIX*vec4(value,1.);
	weight=gain*(.27+INSTANCE_CUSTOM.w*.73)*(.37+.63*saturation);
}
void fragment(){
	float mask=1.-smoothstep(.13,.5,abs(UV.y-.54));
	ALBEDO=vec3(.79,.87,.91)*lit;
	ALPHA=weight*mask*.43;
}

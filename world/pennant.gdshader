shader_type spatial;
render_mode cull_disabled,diffuse_lambert,specular_disabled;
uniform vec3 vehicle=vec3(0.,-300.,0.);
varying flat int gate;
varying flat float softness;
varying float wave;
varying flat float post;
varying float foot;
void vertex(){
	vec3 pole=MODEL_MATRIX[3].xyz;
	gate=int(INSTANCE_CUSTOM.y+.5);
	float dir=INSTANCE_CUSTOM.x;
	post=INSTANCE_CUSTOM.z;
	foot=VERTEX.y;
	float flex=.5+dir*(UV.x-.5);
	float seed=dot(pole.xz,vec2(.19,.43));
	float wind=TIME*3.32+seed+UV.y*2.91;
	float drag=sin(TIME*1.39+seed);
	wave=sin(wind-5.4*flex);
	float push=.054*wave+.051*drag;
	if(post>.5){
		pole+=MODEL_MATRIX[0].xyz*(dir*.256)+vec3(0.,.55,0.);
	}else{
		VERTEX.z+=push*flex;
		VERTEX.y+=flex*(.013*wave-.019);
		float slope=dir*(push-.292*flex*cos(wind-5.4*flex))/.51;
		NORMAL=normalize(vec3(-slope,.083*flex,1.));
	}
	// Fade only a fabric panel that comes between the chase camera and
	// the car. Neither a cockpit glance nor driving through a gate clips it.
	vec3 eye=MAIN_CAM_INV_VIEW_MATRIX[3].xyz;
	vec3 subject=vehicle+vec3(0.,.52,0.)-eye;
	float reach=dot(subject,subject);
	float t=clamp(dot(subject,pole-eye)/max(.01,reach),0.,1.);
	float offset=length((eye+t*subject-pole).xz);
	float rear=(1.-smoothstep(.82,1.,t))*smoothstep(7.,13.,reach);
	softness=rear*(1.-smoothstep(1.06,2.24,offset));
}
// A small two-place stencil with rounded ends. The final marker reads GO.
float bar(vec2 p,vec2 a,vec2 b){
	vec2 r=p-a,segment=b-a;
	return length(r-segment*clamp(dot(r,segment)/dot(segment,segment),0.,1.));
}
float digit(vec2 p,int index){
	const int shapes[11]=int[11](63,6,91,79,102,109,125,7,127,111,61);
	int m=shapes[clamp(index,0,10)];
	float d=10.;
	if((m&1)!=0)d=min(d,bar(p,vec2(-.203,-.398),vec2(.203,-.398)));
	if((m&2)!=0)d=min(d,bar(p,vec2(.214,-.389),vec2(.214,-.008)));
	if((m&4)!=0)d=min(d,bar(p,vec2(.214,.009),vec2(.214,.389)));
	if((m&8)!=0)d=min(d,bar(p,vec2(-.201,.398),vec2(.201,.398)));
	if((m&16)!=0)d=min(d,bar(p,vec2(-.214,.389),vec2(-.214,.008)));
	if((m&32)!=0)d=min(d,bar(p,vec2(-.214,-.008),vec2(-.214,-.389)));
	if((m&64)!=0)d=min(d,bar(p,vec2(-.202,0.),vec2(.202,0.)));
	if(index==10)d=min(d,bar(p,vec2(.008,.0),vec2(.214,.0)));
	if(index==1)d=min(bar(p,vec2(.04,-.38),vec2(.04,.39)),bar(p,vec2(-.124,-.245),vec2(.036,-.397)));
	return d;
}
void fragment(){
	if(softness>0.){
		float d=fract(52.9829189*fract(dot(FRAGCOORD.xy,vec2(.06711056,.00583715))));
		if(d<softness*(post>.5?smoothstep(-1.15,-.92,foot):1.))discard;
	}
	float u=FRONT_FACING?UV.x:1.-UV.x;
	float v=UV.y;
	float aa=max(.001,fwidth(v));
	float hem=1.-smoothstep(.032-aa,.033+aa,min(u,1.-u));
	vec3 linen=vec3(.948,.914,.791);
	vec3 col=vec3(.861,.267,.071);
	float tag=smoothstep(.019-aa,.019+aa,v)*(1.-smoothstep(.311-aa,.311+aa,v));
	col=mix(col,vec3(.082,.133,.131),tag);
	float arrow=abs(fract((v-.383-.202*abs(u-.5))/.145+.5)-.5);
	float chevron=(1.-smoothstep(.094-aa*5.,.123+aa*5.,arrow))*smoothstep(.091,.114,min(u,1.-u));
	chevron*=smoothstep(.337,.364,v)*(1.-smoothstep(.796,.82,v));
	float stripe=smoothstep(.923-aa,.923+aa,v);
	int figure=u<.5?(gate==0?10:gate/10):gate%10;
	vec2 q=vec2((u-(u<.5?.298:.702))*1.764,(v-.166)*6.29);
	float ink=1.-smoothstep(.076-aa*2.2,.096+aa*2.2,digit(q,figure));
	col=mix(col,linen,clamp(ink+stripe+chevron,0.,1.));
	ALBEDO=col*(.963+.041*wave-.14*hem);
	if(post>.5)ALBEDO=vec3(.155,.167,.158);
	if(!OUTPUT_IS_SRGB)ALBEDO=pow(ALBEDO,vec3(2.2));
	ROUGHNESS=.97;
}

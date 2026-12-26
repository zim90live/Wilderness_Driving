shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform sampler2D behind : hint_screen_texture, filter_linear, repeat_disable;
uniform float phase=0.;
uniform float parked=0.;
uniform float elapsed=0.;
uniform float saturation=0.;
uniform float lights=1.;
uniform float speed=0.;
varying vec2 face;
void vertex(){
	face=vec2(VERTEX.x,(VERTEX.y-.477)*1.174);
}
vec2 hash(vec2 p){
	vec3 v=fract(p.xyx*vec3(.1031,.1030,.0973));
	v+=dot(v,v.yzx+33.33);
	return fract((v.xx+v.yz)*v.zy);
}
float swept(vec2 p,float origin){
	vec2 q=vec2(origin-p.x,p.y);
	float radius=length(q);
	if(radius<.062 || radius>.639){return 1.;}
	float theta=atan(q.y,q.x);
	float s=(theta-.07)/1.68;
	if(s<0. || s>1.){return 1.;}
	// Both passes of the physical wiper are accounted for. The drops
	// begin to accumulate again only after the blade has crossed this point.
	float hit=acos(clamp(1.-2.*s,-1.,1.))/6.2831853;
	float age=min(fract(phase-hit),fract(phase+hit));
	return smoothstep(.034,.69,age+parked);
}
vec3 drop(vec2 p,float density,float spread){
	vec2 uv=p*density;
	vec2 cell=floor(uv);
	vec2 rnd=hash(cell);
	float t=fract(rnd.x*6.21+elapsed*(.24+.52*rnd.y));
	vec2 center=.23+rnd*.54;
	center.y-=smoothstep(.64,1.,t)*.17;
	vec2 local=(fract(uv)-center)*vec2(1.,.84);
	float size=(.07+.139*rnd.y)*spread*(.36+.64*smoothstep(.0,.23,t));
	float hill=1.-smoothstep(.63,1.,length(local)/max(.0001,size));
	hill*=1.-smoothstep(.85,1.,t);
	return vec3(local*hill/max(size,.0001),hill);
}
void fragment(){
	float clean=min(swept(face,-.074),swept(face,.646));
	float amount=saturation*mix(.014,1.,clean);
	vec2 uv=face+vec2(.003,.002)*speed;
	vec3 a=drop(uv,24.,1.);
	vec3 b=drop(uv+vec2(.823,1.39),61.,.77);
	vec3 bead=a+b*.69;
	vec2 lens=bead.xy*amount;
	vec3 light=texture(behind,SCREEN_UV+lens*.0052).rgb;
	float reflection=pow(max(0.,dot(normalize(vec3(lens,.52)),normalize(vec3(-.43,.82,.43)))),8.);
	vec3 col=light*(1.-.182*bead.z)+vec3(.53,.65,.73)*reflection*lights;
	ALBEDO=col;
	ALPHA=clamp(amount*(bead.z*.89+.052),0.,.81);
}

shader_type canvas_item;
render_mode unshaded;
uniform sampler2D terrain : filter_linear, repeat_disable;
uniform vec2 origin;
uniform float yaw;
uniform float width_m;
uniform bool mini;
float h(vec2 uv){
	return texture(terrain,uv).r;
}
void fragment(){
	vec2 d=UV-.5;
	float a=cos(yaw);
	float b=sin(yaw);
	vec2 p=origin+mat2(vec2(a,-b),vec2(b,a))*d*width_m;
	vec2 uv=(p*2.+640.5)/1281.;
	vec2 delta=vec2(mini?.001:.003,0.);
	float height=h(uv);
	vec2 slope=vec2(h(uv-delta)-h(uv+delta),h(uv-delta.yx)-h(uv+delta.yx));
	float light=clamp(dot(slope,vec2(-.38,-.51)),-1.,1.);
	float n=height*(mini?.34:.175);
	float line=1.-smoothstep(.003,max(.014,fwidth(n)*1.14),abs(fract(n+.5)-.5));
	vec3 ink=mix(vec3(.084,.137,.135),vec3(.221,.277,.227),smoothstep(0.,75.,height));
	ink+=vec3(.044,.052,.037)*light;
	ink+=vec3(.115,.122,.095)*line;
	if(height<=0.) ink=vec3(.105,.266,.313);
	if(!mini) {
		vec2 grid=abs(fract(p/50.+.5)-.5);
		float graph=1.-smoothstep(.003,.017,min(grid.x,grid.y));
		ink+=graph*.053;
	}
	float alpha=mini ? .92*(1.-smoothstep(.492,.5,length(d))) : .98;
	COLOR=vec4(ink,alpha);
}

shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D rut_depth : repeat_disable, filter_linear;
uniform sampler2D heights : repeat_disable, filter_linear;
uniform sampler2D prints : repeat_disable, filter_linear;
uniform vec2 stamp_center;
#include "res://world/contact.gdshaderinc"
uniform sampler2D soil : repeat_disable, filter_linear_mipmap;
uniform sampler2D detail : repeat_disable, filter_linear_mipmap;
uniform sampler2D wear : repeat_disable, filter_linear_mipmap;
uniform sampler2D canopy : repeat_disable, filter_linear_mipmap;
uniform sampler2D earth : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grit : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec2 eye;
uniform float rain = 0.;
varying vec3 wp;
varying vec3 norm;
float elevation(vec2 uv) {return textureLod(heights,uv,0.).r-textureLod(rut_depth,uv,0.).r;}
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
	float dist = distance(eye,wp.xz);
	// Collapse fine vertices on the coarse grid before exchanging tile meshes.
	wp.xz = mix(wp.xz,floor(wp.xz+0.5),smoothstep(42.,62.,dist));
	wp.xz = mix(wp.xz,floor(wp.xz*.5+0.5)*2.,smoothstep(91.,124.,dist));
	wp.xz = mix(wp.xz,floor(wp.xz*.25+0.5)*4.,smoothstep(179.,243.,dist));
	VERTEX.xz = wp.xz-MODEL_MATRIX[3].xz;
	vec2 uv = (wp.xz * 2. + 640.5) / 1281.;
	wp.y = elevation(uv);
	VERTEX.y = wp.y;
	vec2 dx = vec2(1./1281.,0.);
	norm = normalize(vec3(elevation(uv-dx)-elevation(uv+dx),1.,elevation(uv-dx.yx)-elevation(uv+dx.yx)));
	NORMAL = norm;
}
void fragment() {
	// Keep submerged geometry out of the planar reflection camera.
	if (CAMERA_POSITION_WORLD.y<-.015 && wp.y<-.018) { discard; }
	vec2 uv = (wp.xz * 2. + 640.5) / 1281.;
	vec3 land = texture(soil,uv).rgb;
	vec3 map = texture(detail,uv).rgb;
	vec3 pat = texture(wear,uv).rgb;
	vec2 cover=texture(canopy,uv).rg;
	vec2 p = wp.xz + wp.y*vec2(.21,.25);
	vec3 fine = texture(earth,p*.68).rgb-.5;
	vec3 coarse = texture(earth,p*.039).rgb-.5;
	vec3 stones = texture(grit,p*.255).rgb-.5;
	vec3 scree = texture(grit,p*.084).rgb-.5;
	float drive = smoothstep(.16,.77,land.r + coarse.r*.48 + fine.r*.8);
	float wet = smoothstep(.13,.94,land.g + coarse.r*.47);
	float rut = clamp(map.r * (.88 + fine.r)+texture(rut_depth,uv).r*8.,0.,1.);
	float rock = max(map.g,1.-smoothstep(.60,.85,norm.y+coarse.r*.17));
	float plants = smoothstep(.12,.76,land.b + coarse.r*.55 + fine.r*.5);
	float broad = pat.g-.5;
	vec3 lawn = mix(vec3(.416,.345,.245),vec3(.26,.32,.145),plants);
	float fallen=cover.r*smoothstep(.18,.69,cover.r+fine.r+coarse.r*.58);
	lawn=mix(lawn,vec3(.312,.253,.151)+fine.r*.18,fallen*.78);
	lawn += vec3(.092,.082,.042)*(1.-smoothstep(.3,.6,land.b+coarse.r));
	vec3 track = mix(vec3(.517,.431,.335),vec3(.66,.55,.395),map.b);
	vec3 dirt = mix(lawn,track,drive);
	dirt = mix(dirt,vec3(.39,.377,.354),rock);
	dirt = mix(dirt,vec3(.257,.17,.111),wet);
	dirt = mix(dirt,vec3(.244,.243,.241),pat.r);
	float stone_mix = mix(.34,.86,drive)*(1.-.85*wet)*(1.-.92*pat.r);
	float contrast = coarse.r*.36+broad*.39 + fine.r*.47 + mix(fine.r*.17,stones.r*.64+scree.r*(.19+.42*rock),stone_mix);
	dirt = dirt*(1.-rut*(.15+.28*wet)) + contrast*(1.-.62*pat.r);
	dirt *= mix(.68,1.,smoothstep(-.16,.55,wp.y));
	vec2 bump = fine.gb*.34+coarse.gb*.17+(stones.gb*.75+scree.gb*(.26+rock*.79))*stone_mix;
	vec3 n = normalize(norm + vec3(-bump.x,0.,-bump.y) * (1.-pat.r*.68));
	NORMAL = (VIEW_MATRIX * vec4(n,0.)).xyz;
	vec2 stamp_uv=(wp.xz-stamp_center)/64.;
	float strength = texture(prints,stamp_uv+.5).r*(1.-smoothstep(.42,.5,max(abs(stamp_uv.x),abs(stamp_uv.y))));
	dirt*=1.-strength*(.58+fine.r);
	vec2 occlusion=occlusion_m(wp);
	float shade=occlusion.x;
	dirt*=1.-min(.901,dot(occlusion,vec2(.50,.36)));
	// Low-frequency loss of sky exposure and tight contact with trunks.
	dirt*=1.-cover.r*.23*(1.-drive*.68);
	dirt*=1.-cover.g*.55;
	ALBEDO = max(dirt*.845,vec3(.024));
	if(!OUTPUT_IS_SRGB) { ALBEDO=pow(ALBEDO,vec3(2.2)); }
	ROUGHNESS = mix(.935,.34,wet*(.65+rut*.33));
	SPECULAR = (.24+wet*.145)*(1.-.77*shade)*(1.-strength*.42);
	ROUGHNESS=mix(ROUGHNESS,.85,shade*.52);
	if(rain>0.){
		float pool=smoothstep(.04,.18,-coarse.r*.55-broad*.44-fine.r*.22+rut*.14);
		float glaze=rain*clamp(.41+.24*pat.r+pool*.56+wet*.18,.26,.99);
		ALBEDO*=1.-rain*(.28+.13*pool+.08*pat.r);
		ROUGHNESS=mix(ROUGHNESS,.18,glaze);
		SPECULAR=mix(SPECULAR,.54,glaze);
	}
}

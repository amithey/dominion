shader_type spatial;
render_mode cull_disabled;
uniform sampler2D grains : filter_linear_mipmap, repeat_enable;
global uniform vec4 growing_season;
global uniform float winter;
varying vec2 world;
void vertex(){
	world = (MODEL_MATRIX * vec4(VERTEX,1.)).xz;
}
void fragment(){
	vec3 base = pow(max(COLOR.rgb,vec3(0.)),vec3(2.2));
	float n = texture(grains,world*.23).r;
	float worn = texture(grains,world*.037).r;
	float wet = growing_season.z*smoothstep(.18,.68,worn+.14*n);
	float paint = step(.51,COLOR.r);
	float steel = step(.62,COLOR.b)*(1.-step(.78,COLOR.r));
	float snow = winter*smoothstep(.4,.68,n*.23+worn*.77)*(1.-paint);
	ALBEDO = mix(base*(.68+.47*n+.21*worn)*(1.-wet*.36),vec3(.53,.59,.64),snow*.72);
	ROUGHNESS = mix(.88,.31,max(wet,steel));
	METALLIC = steel*.51;
}

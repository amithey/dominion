shader_type spatial;
render_mode cull_disabled;
global uniform vec4 growing_season;
#include "res://shaders/blast_wind.gdshaderinc"
global uniform vec4 weather_state;
#include "res://shaders/season.gdshaderinc"
instance uniform int streets = 0;
varying vec3 pigment;
void vertex() {
	vec2 p = VERTEX.xz;
	float open = 1.;
	for(int k=0;k<6;k++) {
		if ((streets & (1<<k))==0) continue;
		vec2 dir = vec2(cos(float(k)*1.0471976),sin(float(k)*1.0471976));
		if(dot(p,dir)>0.) open *= smoothstep(1.52,1.95,abs(dot(p,vec2(-dir.y,dir.x))));
	}
	float winter = snow_line(MODEL_MATRIX[3].y, 0.0);
	float growth = growing_season.x*(1.-winter)*open;
	float wind = .055*sin(TIME*1.8+p.x*.82+p.y*.74)*(1.+weather_state.w);
	VERTEX.y = VERTEX.y*growth-.045;
	VERTEX.x += UV.y*growth*wind;
	vec2 push = blast_wind(MODEL_MATRIX[3].xz);
	if (push != vec2(0.)) VERTEX += inverse(mat3(MODEL_MATRIX))*vec3(push.x,0.,push.y)*.4*UV.y*growth;
	pigment = mix(vec3(.09,.27,.029),vec3(.76,.416,.054),growing_season.y);
	pigment *= mix(.48,1.32,UV.y)*(.78+.35*UV.x);
}
void fragment(){
	NORMAL = normalize((VIEW_MATRIX*vec4(0.,1.,0.,0.)).xyz);
	ALBEDO = pigment;
	ROUGHNESS = .87;
}

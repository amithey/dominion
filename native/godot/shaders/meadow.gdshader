shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://shaders/fog.gdshaderinc"
global uniform float leaf_turn;
uniform sampler2D weather : filter_linear_mipmap, repeat_enable;
uniform float far_fade_start = 75.0;
varying vec3 blade;
varying vec2 site;

global uniform vec4 weather_state;
uniform sampler2D rut_tex : filter_linear, repeat_disable;
uniform vec2 rut_origin = vec2(100000.);
float rut(vec2 point) {
	vec2 uv = (point-rut_origin)/128.;
	if (any(lessThan(uv,vec2(0.))) || any(greaterThan(uv,vec2(1.)))) return 0.;
	return textureLod(rut_tex,uv,0.).r;
}
void vertex() {
	vec3 base = MODEL_MATRIX[3].xyz;
	site = base.xz;
	float dry = smoothstep(.05,.74,INSTANCE_CUSTOM.z+.18*leaf_turn);
	float tone = INSTANCE_CUSTOM.y;
	float dist = distance(CAMERA_POSITION_WORLD,base);
	float fade = 1.0-smoothstep(far_fade_start*.53,far_fade_start*.92,dist);
	float tip = UV.y;
	float phase = dot(site,vec2(.09,.07));
	float gust = (1.+weather_state.w*.85)*(sin(TIME*1.4+phase)*.65 + sin(TIME*3.1+phase*2.0)*.25);
	float snow = 0.0;
	if (winter>.001) {
		float patch = textureLod(weather,site*.035,0.0).r;
		snow = winter*smoothstep(.58-winter*.2,.78-winter*.14,patch);
	}
	VERTEX.y *= (1.-.82*rut(site))*fade*(1.0-.64*snow);
	VERTEX += inverse(mat3(MODEL_MATRIX))*vec3(.11,.0,.07)*gust*tip*fade;
	vec3 fresh = mix(vec3(.070,.080,.020),vec3(.185,.185,.046),tone);
	vec3 straw = mix(vec3(.170,.110,.024),vec3(.430,.300,.075),tone);
	blade = mix(fresh,straw,dry)*mix(.55,1.32,tip)*(.73+.47*UV.x);
	blade = tone_out(blade);
	blade = snowy(blade,snow*.86);
}

void fragment() {
	ALBEDO = blade*(1.0-fog_at(site));
	NORMAL = normalize((VIEW_MATRIX*vec4(0,1,0,0)).xyz);
	ROUGHNESS = .91;
	SPECULAR = .10;
}

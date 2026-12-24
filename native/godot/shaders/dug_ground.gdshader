// The churned earth of a building site, laid over the district's finished paving while it is worked on: mud, the tracks of
// the digger, puddles of spilt sand. It wears away (cover 1 -> 0) from the outside in as the yard is finished.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled, depth_draw_never;

uniform sampler2D dirt_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float hex_radius = 12.0;
global uniform float winter;
instance uniform float cover = 1.0;

varying vec3 at;
varying vec2 local;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	local = VERTEX.xz;
}

void fragment() {
	float big = texture(noise_tex, at.xz * 0.045).r;
	float fine = texture(noise_tex, at.xz * 0.31).r;
	float edge = 0.0;
	for (int k = 0; k < 6; k++) {
		float a = float(k) * 1.0471976;
		edge = max(edge, dot(local, vec2(cos(a), sin(a))));
	}
	edge /= hex_radius * 0.8660254;
	vec3 mud = texture(dirt_tex, at.xz * 0.21).rgb * mix(vec3(0.40, 0.33, 0.27), vec3(0.66, 0.56, 0.45), smoothstep(0.3, 0.7, big * 0.6 + fine * 0.4));
	// Two rings of cleated tracks where the machines go round.
	float r = length(local);
	float rut = smoothstep(0.34, 0.1, abs(abs(r - 8.6 - (big - 0.5) * 2.0) - 0.75));
	float cleat = 0.72 + 0.28 * step(0.5, fract(atan(local.y, local.x) * 26.0));
	mud *= 1.0 - rut * 0.42 * cleat;
	mud = mix(mud, vec3(0.55, 0.60, 0.68), winter * 0.45 * smoothstep(0.45, 0.7, fine));
	ALBEDO = mud;
	ROUGHNESS = 0.97 - rut * 0.18;
	SPECULAR = 0.25;
	float reach = cover * 1.25;
	ALPHA = smoothstep(0.0, 0.22, reach - edge * 0.95 - (big - 0.5) * 0.35) * smoothstep(1.0, 0.86, edge + (fine - 0.5) * 0.12) * smoothstep(0.0, 0.08, cover);
}

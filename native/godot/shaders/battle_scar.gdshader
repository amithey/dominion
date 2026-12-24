shader_type spatial;
render_mode blend_mix, depth_draw_never, specular_disabled;
#include "res://shaders/fog.gdshaderinc"

uniform sampler2D soil : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
instance uniform float opacity = 1.0;
varying vec2 xz;

void vertex() {
	xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	// Reuse the ground's dirt and break up the edge with patches of thrown earth.
	float grain = texture(noise_tex, xz * 0.37).r;
	float flecks = texture(noise_tex, xz * 0.09).r;
	vec3 earth = texture(soil, xz * 0.33).rgb;
	vec3 charred = vec3(0.009, 0.007, 0.006);
	vec3 broken = mix(charred, earth, COLOR.r) * (0.58 + grain * 0.85);
	float edge = COLOR.a + (grain + flecks - 1.0) * (1.0 - COLOR.a);
	float fog = fog_at(xz);
	ALBEDO = snowy(broken, winter * 0.16 * COLOR.r) * (1.0 - fog);
	ROUGHNESS = 1.0;
	ALPHA = opacity * smoothstep(0.12, 0.86, edge) * smoothstep(0.0, 0.25, COLOR.a) * (1.0 - smoothstep(0.45, 0.8, fog));
}

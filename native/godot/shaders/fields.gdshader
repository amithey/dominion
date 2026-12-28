// The parcels round a village (fields.gd). COLOR.r * 8 is what grows: 0 bare plough, 1 corn, 2 green crop, 3 stubble,
// 4 rows of vines. COLOR.g is the parcel's own tone. The edge is ragged, so that a field lies in the meadow and not on it.
shader_type spatial;
render_mode diffuse_burley, specular_disabled, cull_disabled;
uniform sampler2D dirt_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float aridity = 0.0;
#include "res://shaders/season.gdshaderinc"
global uniform vec4 growing_season;
varying vec3 world_pos;

void vertex() { world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
vec3 srgb(vec3 c) { return pow(c, vec3(2.2)); }

void fragment() {
	vec2 w = world_pos.xz;
	int kind = int(COLOR.r * 8.0 + 0.5);
	float tone = COLOR.g;
	float broad = texture(noise_tex, w * 0.021 + tone).r;
	float fine = texture(noise_tex, w * 0.31).r;
	float edge = min(UV2.x, UV2.y);
	if (edge < fine * 1.1 - 0.12) discard;
	// Rows fade into their mean before they shimmer in the distance.
	float pitch = kind == 4 ? 2.1 : (kind == 0 ? 0.9 : 0.62);
	float near = 1.0 - smoothstep(0.18, 0.5, fwidth(UV.x) / pitch);
	float row = mix(0.5, 0.5 + 0.5 * sin(UV.x / pitch * 6.2831853 + (fine - 0.5) * 0.8), near);
	vec3 soil = texture(dirt_tex, w * 0.22).rgb * mix(vec3(0.50, 0.41, 0.31), vec3(0.92, 0.74, 0.54), aridity) * mix(0.85, 1.15, tone);
	vec3 ripe = mix(srgb(vec3(0.74, 0.60, 0.27)), srgb(vec3(0.82, 0.70, 0.38)), tone);
	vec3 young = mix(srgb(vec3(0.30, 0.44, 0.16)), srgb(vec3(0.42, 0.52, 0.20)), tone);
	vec3 col = soil * mix(0.72, 1.12, row);
	float grown = 0.25 + 0.75 * growing_season.x;
	if (kind == 1) col = mix(soil, mix(young, ripe, clamp(0.55 + growing_season.y * 0.6 + (broad - 0.5) * 0.5, 0.0, 1.0)) * mix(0.80, 1.10, row), grown);
	else if (kind == 2) col = mix(soil, young * mix(0.62, 1.12, row), mix(0.55, 1.0, row) * grown);
	else if (kind == 3) col = mix(soil, ripe * vec3(0.86, 0.80, 0.70), 0.35 + 0.45 * row);
	else if (kind == 4) col = mix(soil * 1.12, srgb(vec3(0.24, 0.36, 0.13)) * mix(0.8, 1.2, fine), smoothstep(0.55, 0.75, row) * near + 0.4 * (1.0 - near)) ;
	col *= mix(0.86, 1.10, broad) * mix(0.94, 1.06, fine);
	// Tractor tracks along the rows.
	float tram = 1.0 - smoothstep(0.10, 0.22, abs(abs(fract(UV.x / 6.0) - 0.5) * 6.0 - 0.75));
	col = mix(col, soil * 0.9, tram * near * (kind == 4 ? 0.0 : 0.55));
	float winter = snow_line(world_pos.y, 0.0);
	if (winter > 0.0) col = mix(col, vec3(0.70, 0.74, 0.80), winter * smoothstep(0.2, 0.7, fine + winter * 0.7 - row * 0.12) * 0.92);
	ALBEDO = col;
	ROUGHNESS = 0.96;
}

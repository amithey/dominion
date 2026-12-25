// The front of a nuclear blast along the ground (nuclear_fx.gd): a wall of dust that races outward. UV.x runs round the
// ring, UV.y from its foot ahead (0) over the crest (0.5) to the settling dust behind it (1).
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform sampler3D noise : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform vec3 tint : source_color = vec3(0.6, 0.52, 0.42);
uniform float fade = 1.0;
uniform float glow = 0.0;

varying vec3 at_world;

void vertex() {
	at_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float n = texture(noise, at_world * 0.035 + vec3(0.0, TIME * 0.1, 0.0)).r * 0.6 + texture(noise, at_world * 0.11).r * 0.4;
	float body = smoothstep(0.0, 0.32, UV.y) * (1.0 - smoothstep(0.45, 1.0, UV.y));
	ALBEDO = tint * (0.55 + 1.1 * n) + vec3(1.0, 0.55, 0.2) * glow;
	ALPHA = clamp(body * smoothstep(0.15, 0.5, n) * 1.5, 0.0, 0.95) * fade;
}

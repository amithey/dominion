// The flash of a burst: a glare that blinds at its heart and fades far out, uneven like the fire it comes from (an even disc
// reads as a ball). Faces the camera at the size of its node; the ground and what stands in front do not cut it.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled, cull_disabled;

instance uniform vec3 tint = vec3(1.0, 0.66, 0.3);
uniform float strength = 9.0;
varying flat float turn;

void vertex() {
	float wide = length(MODEL_MATRIX[0].xyz);
	turn = fract(dot(MODEL_MATRIX[3].xyz, vec3(0.37, 0.71, 0.53))) * 6.2832;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * wide, INV_VIEW_MATRIX[1] * wide, INV_VIEW_MATRIX[2] * wide, MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x) + turn;
	float ray = 1.0 + 0.09 * sin(a * 3.0 + turn) + 0.06 * sin(a * 7.0 - turn * 2.0) + 0.05 * sin(a * 13.0 + turn * 3.0);
	float far = r / ray;
	ALBEDO = tint * strength * (exp(-far * 8.0) + 0.9 * exp(-far * far * 34.0)) * smoothstep(1.0, 0.45, r);
}

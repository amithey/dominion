// One frame of a flipbook sheet (assets/art/fx/*.png, grids of equal cells read left to right, top to bottom),
// drawn on a quad that always faces the camera: turning only about the vertical (ground effects, anchored at the
// quad's foot) or fully (a ball in the air). The frame is a float: the two neighbouring frames are blended, so
// a 24-frame-a-second film plays smoothly at any speed. Additive sheets (fire on black) use the same code with
// blend_add (effects.gd swaps the render mode).
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, blend_mix;

uniform sampler2D sheet : source_color, filter_linear_mipmap, repeat_disable;
uniform vec2 grid = vec2(8.0, 8.0);
uniform vec4 tint : source_color = vec4(1.0);
uniform bool yaw_only = true;
instance uniform float frame = 0.0;
instance uniform float mirror = 0.0;           // 1: the film is shown mirrored, so two bursts side by side are not twins
uniform vec3 daylight = vec3(1.0);              // the sun's light now (effects.gd): smoke is as bright as the day, fire is not
uniform float glow = 1.3;                       // how far fire is over white (it blooms)
uniform float soft = 1.0;                       // metres over which it melts into the ground or a wall behind it
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;

varying float bias;

void vertex() {
	vec3 pos = MODEL_MATRIX[3].xyz;
	vec3 scale = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), 1.0);
	vec3 to_cam = INV_VIEW_MATRIX[3].xyz - pos;
	vec3 fwd;
	vec3 up;
	if (yaw_only) {
		fwd = normalize(vec3(to_cam.x, 0.0001, to_cam.z));
		up = vec3(0.0, 1.0, 0.0);
	} else {
		fwd = normalize(to_cam);
		up = vec3(0.0, 1.0, 0.0);
	}
	vec3 right = normalize(cross(up, fwd));
	up = cross(fwd, right);
	// A ball of fire has a near side: it is not cut open by the wall it bursts on.
	bias = yaw_only ? scale.x * 0.12 : scale.x * 0.42;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(right * scale.x, 0.0), vec4(up * scale.y, 0.0), vec4(fwd, 0.0), vec4(pos, 1.0));
}

vec4 cell(vec2 uv, float f) {
	float n = grid.x * grid.y;
	float i = clamp(floor(f), 0.0, n - 1.0);
	vec2 c = vec2(mod(i, grid.x), floor(i / grid.x));
	return texture(sheet, (c + uv) / grid);
}

void fragment() {
	float f = frame;
	vec2 uv = vec2(mix(UV.x, 1.0 - UV.x, mirror), UV.y);
	vec4 a = cell(uv, f);
	vec4 b = cell(uv, f + 1.0);
	vec4 c = mix(a, b, fract(f));
	float fire = smoothstep(0.12, 0.5, c.r - c.b);
	ALBEDO = c.rgb * tint.rgb * mix(daylight, vec3(1.0 + (glow - 1.0) * smoothstep(0.3, 0.9, c.r)), fire);
	// Soft where it meets something solid: no hard line across a wall.
	float d = texture(depth_tex, SCREEN_UV).r;
	#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec4 behind = INV_PROJECTION_MATRIX * vec4(vec3(SCREEN_UV, d) * 2.0 - 1.0, 1.0);
	#else
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	#endif
	float gap = VERTEX.z - behind.z / behind.w;
	ALPHA = clamp(c.a * tint.a, 0.0, 1.0) * smoothstep(-soft * 0.6, soft, gap + bias);
}

// A filmed jet of fire (fx_muzzle_flash_4x4.png): it lies along its node's -Z, from the muzzle outwards, and turns about
// that line to face the camera, so a gun's flash points where the gun does from every side.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add;

uniform sampler2D sheet : source_color, filter_linear_mipmap, repeat_disable;
uniform vec2 grid = vec2(4.0, 4.0);
uniform float glow = 2.2;
instance uniform float frame = 0.0;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec3 along = normalize(-MODEL_MATRIX[2].xyz);
	float size = length(MODEL_MATRIX[2].xyz);
	vec3 to_cam = normalize(INV_VIEW_MATRIX[3].xyz - origin);
	vec3 side = cross(along, to_cam);
	side = length(side) > 0.02 ? normalize(side) : vec3(0.0, 1.0, 0.0);
	// In the film the muzzle is near the left edge, half way up.
	vec3 p = origin + along * (UV.x - 0.16) * size + side * (0.5 - UV.y) * size;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(p, 1.0)).xyz;
}

void fragment() {
	float i = clamp(floor(frame), 0.0, grid.x * grid.y - 1.0);
	vec4 c = texture(sheet, (vec2(mod(i, grid.x), floor(i / grid.x)) + UV) / grid);
	ALBEDO = c.rgb * glow;
	ALPHA = c.a;
}

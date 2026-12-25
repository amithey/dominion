// The flame of a rocket motor: a tongue of fire behind the nozzle, along its node's +Z, turning about that line to face
// the camera. White at the nozzle, orange at its ragged end, never still.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 colour : source_color = vec4(1.0, 0.55, 0.2, 1.0);

varying float seed;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec3 along = MODEL_MATRIX[2].xyz;
	float size = length(along);
	along /= max(size, 0.0001);
	vec3 side = cross(along, normalize(INV_VIEW_MATRIX[3].xyz - origin));
	side = length(side) > 0.02 ? normalize(side) : vec3(0.0, 1.0, 0.0);
	float px = 2.0 * distance(INV_VIEW_MATRIX[3].xyz, origin) / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
	float width = max(size * 0.2, 1.6 * px);
	seed = fract(TIME * 21.0 + origin.x * 0.37);
	vec3 p = origin + along * UV.y * size * (0.85 + 0.3 * seed) + side * (UV.x - 0.5) * 2.0 * width;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(p, 1.0)).xyz;
}

void fragment() {
	float x = abs(UV.x - 0.5) * 2.0;
	float y = UV.y;
	float open = mix(0.42, 0.95, smoothstep(0.0, 0.3, y)) * (1.0 - y * 0.75);
	float edge = clamp(1.0 - x / max(open, 0.02), 0.0, 1.0);
	float ragged = 0.8 + 0.2 * sin(y * 34.0 - TIME * 90.0 + seed * 6.0);
	float core = smoothstep(0.35, 0.95, edge) * smoothstep(0.75, 0.0, y);
	float fire = pow(edge, 1.3) * (1.0 - y) * ragged;
	ALBEDO = vec3(1.0, 0.95, 0.85) * core * 2.4 + colour.rgb * fire * 2.2;
	ALPHA = clamp(core + fire, 0.0, 1.0);
}

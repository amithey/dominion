// The glowing air around a warhead or glider that comes down many times faster than sound: a bow wave that wraps the nose,
// lies along the body and closes behind it into a tail. Drawn on one quad that turns about the body's line to face the
// camera; the body itself hides its middle. The node carries the figures: +Z backwards from the nose, scale x = its
// radius (m), y = how hot (0..1.6), z = its length (m).
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

varying float heat;
varying float seed;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec3 along = MODEL_MATRIX[2].xyz;
	float size = length(along);
	along /= max(size, 0.0001);
	heat = length(MODEL_MATRIX[1].xyz);
	vec3 side = cross(along, normalize(INV_VIEW_MATRIX[3].xyz - origin));
	side = length(side) > 0.02 ? normalize(side) : vec3(0.0, 1.0, 0.0);
	float px = 2.0 * distance(INV_VIEW_MATRIX[3].xyz, origin) / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
	float width = max(length(MODEL_MATRIX[0].xyz), 2.0 * px);
	seed = fract(TIME * 17.0 + origin.x * 0.37);
	vec3 p = origin + along * UV.y * size + side * (UV.x - 0.5) * 2.0 * width;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(p, 1.0)).xyz;
}

void fragment() {
	float x = abs(UV.x - 0.5) * 2.0;
	float y = UV.y;
	float flicker = 0.88 + 0.12 * sin(y * 40.0 - TIME * 120.0 + seed * 6.0);
	// The wave's own line: a blunt parabola at the nose, drawn in again behind the body.
	float line = 0.62 * sqrt(clamp(y / 0.3, 0.0, 1.0)) * mix(1.0, 0.22, smoothstep(0.32, 0.8, y));
	float from_line = (x - line) / mix(0.1, 0.24, smoothstep(0.0, 0.3, y));
	float shell = exp(-from_line * from_line) * smoothstep(0.012, 0.05, y);
	float inside = smoothstep(line + 0.05, line * 0.2, x);
	float cap = exp(-(x * x * 30.0 + (y - 0.035) * (y - 0.035) * 3500.0));
	float tail = inside * smoothstep(0.28, 0.42, y);
	float fade = pow(1.0 - y, 1.4) * smoothstep(1.0, 0.75, x);
	float hot = (cap * 1.3 + shell * 0.8 + tail) * fade * flicker;
	vec3 colour = mix(vec3(1.0, 0.24, 0.07), vec3(1.0, 0.66, 0.34), clamp(hot * 1.1, 0.0, 1.0));
	ALBEDO = (colour * hot * 1.7 + vec3(1.0, 0.92, 0.8) * smoothstep(0.55, 1.2, hot) * 0.9) * heat;
	ALPHA = clamp(hot * 1.4, 0.0, 1.0);
}

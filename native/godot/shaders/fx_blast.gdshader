// One frame of a simulated explosion (tools/fx/make_blast_films.py: grids of 8x8 frames read left to right, top to bottom)
// on a quad that faces the camera. The film holds no colours but what they are made of:
//   R, B  how bright the smoke is with the sun on the left and on the right     G  how hot it burns     A  how much it hides
// so the smoke is lit from where the sun stands now, in the colour of what was blown up, and the fire is far brighter
// than white and lights up at night as by day.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, blend_mix, shadows_disabled;

uniform sampler2D sheet : filter_linear_mipmap, repeat_disable;
uniform vec2 grid = vec2(8.0, 8.0);
uniform vec4 tint : source_color = vec4(1.0);   // the smoke's own colour
uniform vec3 fire_tint = vec3(1.0);
uniform float anchor = 0.2;                     // where in the frame the point of burst is, from its foot
uniform bool grounded = true;                   // it stands on the ground: what is below the anchor lies nearer the camera
uniform vec3 daylight = vec3(1.0);              // the sun's light now (effects.gd)
uniform vec3 sun = vec3(-0.6, 0.6, 0.5);        // the way to the sun
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
instance uniform float frame = 0.0;
instance uniform float mirror = 0.0;            // above 0.5: mirrored; the rest of it leans the picture, so no two bursts are twins

varying float near;     // metres it stands nearer the camera than its quad
varying float width;
varying float slope;
varying float from_left;
varying float behind_it;

void vertex() {
	vec3 pos = MODEL_MATRIX[3].xyz;
	vec2 size = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
	vec3 fwd = normalize(INV_VIEW_MATRIX[3].xyz - pos);
	vec3 right = normalize(cross(abs(fwd.y) < 0.995 ? vec3(0.0, 1.0, 0.0) : INV_VIEW_MATRIX[1].xyz, fwd));
	vec3 up = cross(fwd, right);
	float lean = (fract(mirror * 2.0) - 0.5) * 0.3;
	vec2 q = vec2(UV.x - 0.5, 1.0 - UV.y - anchor);
	q = mat2(vec2(cos(lean), sin(lean)), vec2(-sin(lean), cos(lean))) * q;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(pos + right * q.x * size.x + up * q.y * size.y, 1.0)).xyz;
	width = size.x;
	slope = grounded ? size.y * min(sqrt(max(1.0 - fwd.y * fwd.y, 0.0)) / max(fwd.y, 0.15), 3.0) : 0.0;
	near = size.x * 0.16;
	float side = dot(right, normalize(sun));
	from_left = clamp(0.5 - 0.75 * side, 0.0, 1.0);
	behind_it = clamp(-dot(fwd, normalize(sun)), 0.0, 1.0);
}

vec4 cell(vec2 uv, float f) {
	float i = clamp(floor(f), 0.0, grid.x * grid.y - 1.0);
	uv = clamp(uv, vec2(0.004), vec2(0.996));
	return texture(sheet, (vec2(mod(i, grid.x), floor(i / grid.x)) + uv) / grid);
}

void fragment() {
	bool flip = mirror >= 0.5;
	vec2 uv = vec2(flip ? 1.0 - UV.x : UV.x, UV.y);
	vec4 a = cell(uv, frame);
	vec4 b = cell(uv, frame + 1.0);
	vec4 c = mix(a, b, fract(frame));
	c.rgb *= c.rgb;
	float left = flip ? 1.0 - from_left : from_left;
	float lit = mix(c.b, c.r, left) * (1.0 - 0.35 * behind_it);
	vec3 smoke = lit * tint.rgb * 3.3 * mix(vec3(0.96, 0.98, 1.04), vec3(1.05, 1.0, 0.93), smoothstep(0.15, 0.6, lit)) * daylight;
	// Hot soot: dull red, orange, yellow, and white only at the very heart.
	float heat = min(c.g * 2.8, 2.0);
	vec3 fire = vec3(heat * 3.0, pow(heat, 1.5) * 1.05, pow(heat, 3.0) * 0.14) * fire_tint * (1.0 + 1.6 * smoothstep(1.3, 2.0, heat));
	ALBEDO = smoke + fire;
	float d = texture(depth_tex, SCREEN_UV).r;
	#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec4 back = INV_PROJECTION_MATRIX * vec4(vec3(SCREEN_UV, d) * 2.0 - 1.0, 1.0);
	#else
	vec4 back = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	#endif
	float below = max(anchor - (1.0 - UV.y), 0.0);
	float gap = VERTEX.z - back.z / back.w + near + below * slope;
	ALPHA = clamp(c.a * tint.a, 0.0, 1.0) * smoothstep(0.0, 0.1 * width + 0.2, gap);
}

// Smoke and dust left by a shot: a missile's trail, the smoke of a gun, backblast, the spurt of a bullet in the ground.
// One MultiMesh holds every puff (scripts/shot_fields.gd); an instance says how it was thrown and this shader moves it.
//   origin        where it starts                 basis.x   its velocity (m/s)
//   basis.y       birth, life, rise (m/s)         basis.z   size at birth, size at the end (m), drag (1/s)
//   custom        which puff of the sheet, heat, density (below 0: a length of a trail, drawn out along its velocity), seed
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, blend_mix, shadows_disabled, skip_vertex_transform;

uniform float now = 0.0;
uniform sampler2D sheet : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 daylight = vec3(1.0);
uniform vec3 wind = vec3(0.7, 0.0, 0.35);
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;

varying vec4 tint;
varying float hot;
varying vec2 cell;
varying float body;

void vertex() {
	vec3 from = MODEL_MATRIX[3].xyz;
	vec3 v = MODEL_MATRIX[0].xyz;
	vec3 a = MODEL_MATRIX[1].xyz;
	vec3 b = MODEL_MATRIX[2].xyz;
	float t = now - a.x;
	if (t < 0.0 || t > a.y) {
		VERTEX = vec3(0.0, 0.0, 1000.0);
	} else {
		float k = t / a.y;
		vec3 p = from + v * (1.0 - exp(-b.z * t)) / max(b.z, 0.01) + vec3(0.0, a.z * t, 0.0) + wind * t * k;
		float size = mix(b.x, b.y, 1.0 - pow(1.0 - k, 2.6));   // it swells fast, then hangs
		float turn = (INSTANCE_CUSTOM.w - 0.5) * (1.1 + k * 1.4);
		vec2 q = vec2(UV.x - 0.5, 0.5 - UV.y);
		q = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * q;
		vec2 spread = q * size;
		if (INSTANCE_CUSTOM.z < 0.0) {
			// Behind a motor the smoke is a rope and not beads: each puff reaches to the next.
			vec3 along = (VIEW_MATRIX * vec4(v, 0.0)).xyz;
			float reach = length(along.xy);
			vec2 e = reach > 0.001 ? along.xy / reach : vec2(1.0, 0.0);
			spread = e * (UV.x - 0.5) * (size + reach * 0.5) + vec2(-e.y, e.x) * (0.5 - UV.y) * size;
		}
		VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz + vec3(spread, 0.0);
		tint = COLOR;
		tint.a = min(abs(INSTANCE_CUSTOM.z) * 1.7, 1.0) * smoothstep(0.0, 0.05, k) * pow(1.0 - k, 1.2);
		hot = INSTANCE_CUSTOM.y * exp(-t * 9.0);
		body = size;
	}
	float i = floor(INSTANCE_CUSTOM.x + 0.5);
	cell = (vec2(mod(i, 4.0), floor(i / 4.0)) + UV) / 4.0;
}

void fragment() {
	vec4 c = texture(sheet, cell);
	ALBEDO = c.rgb * tint.rgb * daylight + vec3(1.0, 0.5, 0.16) * hot * 1.8;
	float d = texture(depth_tex, SCREEN_UV).r;
	#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec4 behind = INV_PROJECTION_MATRIX * vec4(vec3(SCREEN_UV, d) * 2.0 - 1.0, 1.0);
	#else
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	#endif
	float gap = VERTEX.z - behind.z / behind.w;
	ALPHA = clamp(c.a * tint.a, 0.0, 1.0) * smoothstep(-0.15 * body, 0.3 * body, gap);
}

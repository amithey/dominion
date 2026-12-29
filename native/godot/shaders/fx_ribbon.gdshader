// The smoke behind a motor as one unbroken ribbon: it swells, billows, is bent by the wind and tears into wisps as it ages.
// One MultiMesh holds every length of every trail (scripts/shot_fields.gd ribbon()); an instance is one length:
//   basis.x  where it begins      basis.y  where it ends      origin  born at its beginning, born at its end, metres along the trail
//   basis.z  life, width at birth, how grey (hundredths) and how dense (the fraction)     (all in the world, not a transform)
//   colour   the way of the trail at its beginning and at its end (each a heading and a climb, packed into 0..1)
//   custom   full width at the beginning and at the end, how whole it is at the beginning and at the end (0: thinned to nothing)
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled, skip_vertex_transform;

uniform float now = 0.0;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec3 daylight = vec3(1.0);
uniform vec3 sun = vec3(-0.6, 0.6, 0.5);
uniform vec3 wind = vec3(0.7, 0.0, 0.35);

varying float along;    // metres
varying float across;   // -1..1
varying float width;
varying float whole_width;   // the same all along a trail, or its pattern would bunch and stretch
varying float aged;     // 0..1
varying float density;
varying float whole;
varying float hot;
varying float grey;
varying float face;     // 1 seen from the side, 0 seen end on
varying vec3 side_way;
varying vec3 cam_way;

vec3 way(vec2 a) {
	float h = a.x * TAU;
	float c = (a.y - 0.5) * PI;
	return vec3(cos(h) * cos(c), sin(c), sin(h) * cos(c));
}

void vertex() {
	vec3 a = MODEL_MATRIX[0].xyz;
	vec3 b = MODEL_MATRIX[1].xyz;
	vec3 o = MODEL_MATRIX[3].xyz;
	vec3 s = MODEL_MATRIX[2].xyz;
	float u = UV.x;
	float t = max(now - mix(o.x, o.y, u), 0.0);
	float k = t / max(s.x, 0.01);
	if (s.x <= 0.0 || now - o.y > s.x) {
		VERTEX = vec3(0.0, 0.0, 1000.0);
	} else {
		float len = distance(a, b);
		vec3 ta = way(COLOR.rg) * len;
		vec3 tb = way(COLOR.ba) * len;
		float u2 = u * u;
		float u3 = u2 * u;
		vec3 p = (2.0 * u3 - 3.0 * u2 + 1.0) * a + (u3 - 2.0 * u2 + u) * ta + (3.0 * u2 - 2.0 * u3) * b + (u3 - u2) * tb;
		vec3 d = normalize((6.0 * u2 - 6.0 * u) * a + (3.0 * u2 - 4.0 * u + 1.0) * ta + (6.0 * u - 6.0 * u2) * b + (3.0 * u2 - 2.0 * u) * tb + vec3(0.0001));
		along = o.z + len * u;
		k = clamp(k, 0.0, 1.0);
		float full = mix(INSTANCE_CUSTOM.x, INSTANCE_CUSTOM.y, u);
		whole_width = max(full, 0.2);
		width = mix(s.y, full, 1.0 - pow(1.0 - k, 3.2));
		// Eddies push it out of line, more the longer it hangs; long waves and short ones.
		float f = along / max(full, 0.3);
		vec3 bend = vec3(sin(f * 0.55 + 1.3), sin(f * 0.43 + 4.0) * 0.6, sin(f * 0.61 + 2.2)) * 0.55 + vec3(sin(f * 1.7), sin(f * 1.45 + 1.0) * 0.6, sin(f * 1.9 + 3.0)) * 0.2;
		p += bend * full * 0.75 * k + wind * t * k * 1.6 + vec3(0.0, 0.25 * t * k, 0.0);
		vec3 to_cam = normalize(INV_VIEW_MATRIX[3].xyz - p);
		vec3 side = cross(d, to_cam);
		face = length(side);
		side = face > 0.03 ? side / face : INV_VIEW_MATRIX[0].xyz;
		across = UV.y * 2.0 - 1.0;
		p += side * across * width * 0.62;
		side_way = side;
		cam_way = to_cam;
		aged = k;
		density = fract(s.z);
		whole = mix(INSTANCE_CUSTOM.z, INSTANCE_CUSTOM.w, u);
		hot = exp(-t * 16.0);
		grey = floor(s.z) / 100.0;
		width *= 1.0 + 0.3 * k * (sin(f * 0.8 + 0.7) + 0.6 * sin(f * 2.1 + 2.0));
		VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	}
}

void fragment() {
	float size = max(width, 0.2);
	vec2 q = vec2(along / (whole_width * 2.2 + 0.5), across * 0.24 * (0.6 + 0.4 * size / whole_width));
	vec2 n = texture(noise, q + vec2(0.0, aged * 0.12)).rg;
	vec2 m = texture(noise, q * vec2(2.7, 2.3) + vec2(0.37, 0.2 - aged * 0.2)).rg;
	float lumps = n.r * 0.65 + m.r * 0.35;                       // 0..1
	float round_ = 1.0 - across * across;
	float body = round_ * 1.25 + (lumps - 0.5) * mix(1.1, 2.3, aged) - 0.12 - 0.85 * aged * aged - 0.45 * (1.0 - whole);
	float a = smoothstep(0.0, mix(0.35, 0.95, aged), body);
	// Lit as a rope of cloud: bright on the side of the sun, blue in its own shade, dark in the folds.
	vec3 nrm = normalize(side_way * (across + (n.g - 0.5) * 1.5) + cam_way * sqrt(max(round_, 0.0)) * 0.9 + vec3(0.0, (m.g - 0.5) * 1.3, 0.0));
	float lam = clamp(dot(nrm, normalize(sun)) * 0.62 + 0.45, 0.0, 1.0);
	vec3 col = mix(vec3(0.2, 0.225, 0.27), vec3(0.98, 0.94, 0.87), lam) * mix(0.45, 1.15, lumps) * grey * 1.75 * daylight;
	ALBEDO = col + vec3(2.6, 1.05, 0.3) * hot * a * (0.4 + round_);
	ALPHA = clamp(a * density * smoothstep(0.0, 0.75, whole) * pow(1.0 - aged * aged, 1.2) * smoothstep(0.02, 0.3, face), 0.0, 1.0);
}

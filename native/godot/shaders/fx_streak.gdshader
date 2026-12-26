// Everything of a shot that glows and flies: bullets and shells, sparks, ricochets, decoy flares. One MultiMesh holds them
// all (scripts/shot_fields.gd) and nothing is moved by script: an instance carries where and how it was thrown, and this
// shader works out where it is now. The instance transform is not a transform but a row of figures:
//   origin        where it starts                 basis.x   its velocity (m/s)
//   basis.y       birth, life, gravity            basis.z   length (m), width (m), drag (1/s)
//   custom        shape (0 a streak, 1 a ball), glow, seconds of flight, seed
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;

uniform float now = 0.0;
uniform float least_px = 1.7;      // never thinner than this on the screen: a tracer is seen from any height

varying vec4 tint;
varying float ball;
varying float heat;

vec3 place(vec3 from, vec3 v, float g, float drag, float t) {
	vec3 d = drag > 0.001 ? v * (1.0 - exp(-drag * t)) / drag : v * t;
	return from + d - vec3(0.0, 0.5 * g * t * t, 0.0);
}

void vertex() {
	vec3 from = MODEL_MATRIX[3].xyz;
	vec3 v = MODEL_MATRIX[0].xyz;
	vec3 a = MODEL_MATRIX[1].xyz;
	vec3 b = MODEL_MATRIX[2].xyz;
	float t = now - a.x;
	float flight = INSTANCE_CUSTOM.z;
	ball = INSTANCE_CUSTOM.x;
	tint = COLOR;
	heat = INSTANCE_CUSTOM.y;
	if (t < 0.0 || t > a.y) {
		VERTEX = vec3(0.0, 0.0, 1000.0);   // not yet fired, or gone: behind the camera, all four corners in one point
	} else {
		float speed = max(length(v), 0.01);
		vec3 head = (VIEW_MATRIX * vec4(place(from, v, a.z, b.z, min(t, flight)), 1.0)).xyz;
		// The tail is where the head was a moment ago, so a streak grows out of the muzzle and runs into what it strikes.
		vec3 tail = (VIEW_MATRIX * vec4(place(from, v, a.z, b.z, clamp(t - b.x / speed, 0.0, flight)), 1.0)).xyz;
		float metres_px = 2.0 * max(-head.z, 0.1) / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
		float width = max(b.y, least_px * metres_px);
		tint.a *= mix(1.0, clamp(b.y / width, 0.45, 1.0), 0.8);
		float left = 1.0 - t / a.y;
		if (ball > 0.5) {
			tint.a *= smoothstep(0.0, 0.25, left) * (0.75 + 0.25 * sin(now * 47.0 + INSTANCE_CUSTOM.w * 31.0));
			VERTEX = head + vec3((UV.x - 0.5) * width, (0.5 - UV.y) * width, 0.0) * 2.0;
		} else {
			tint.a *= b.z > 0.001 ? smoothstep(0.0, 0.5, left) : 1.0;
			vec3 along = head - tail;
			float len = length(along);
			along = len > 0.0001 ? along / len : vec3(0.0, 1.0, 0.0);
			vec3 side = cross(along, normalize(-head));
			side = length(side) > 0.001 ? normalize(side) : vec3(1.0, 0.0, 0.0);
			VERTEX = mix(head + along * width, tail - along * width, UV.y) + side * (UV.x - 0.5) * width * 2.0;
		}
	}
}

void fragment() {
	float x = (UV.x - 0.5) * 2.0;
	float y = (UV.y - 0.5) * 2.0;
	float core;
	float halo;
	if (ball > 0.5) {
		float r = length(vec2(x, y));
		core = smoothstep(0.34, 0.08, r);
		halo = pow(clamp(1.0 - r, 0.0, 1.0), 2.2);
	} else {
		float body = smoothstep(1.0, 0.86, UV.y) * smoothstep(0.0, 0.04, UV.y - 0.05 * x * x);   // (a rounded head)
		float behind = pow(1.0 - UV.y, 0.8);      // brightest at its head
		core = smoothstep(0.5, 0.05, abs(x)) * body * behind;
		halo = pow(clamp(1.0 - abs(x), 0.0, 1.0), 2.0) * body * behind;
	}
	// White only in its very middle and at its head: the colour is what tells whose fire it is.
	float white = ball > 0.5 ? 0.6 : 0.5 * smoothstep(0.35, 0.0, UV.y);
	ALBEDO = (mix(tint.rgb, vec3(1.0), white) * core * 0.8 + tint.rgb * halo * 0.7) * heat;
	ALPHA = tint.a * clamp(core + halo, 0.0, 1.0);
}

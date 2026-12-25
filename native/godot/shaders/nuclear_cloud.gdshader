// The cloud of a nuclear burst (nuclear_fx.gd), marched as a volume inside a box: a cap that rolls like a smoke ring, the
// stem it draws up behind it and the low surge of dust at its foot. Units are the cloud's own size; the script moves the
// shape (rise, cap, stem, surge) and cools it (heat). It is lit by the sun, and by its own fire while it is hot.
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, depth_test_disabled, fog_disabled, shadows_disabled;

uniform sampler3D noise : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec3 centre;            // the ground under the burst, in the world
uniform float size = 40.0;      // metres to one unit
uniform float rise = 0.6;       // height of the cap's middle
uniform float cap = 0.4;        // the cap's radius
uniform float stem = 1.0;       // how much of a stem there is
uniform float surge = 0.5;      // radius of the dust at the foot
uniform float surge_k = 1.0;    // and how thick it is
uniform float roll = 0.0;       // how far the ring has turned
uniform float heat = 1.0;       // 1 at the burst, 0 when it has cooled
uniform float thick = 1.0;      // thins to nothing at the end of its life
uniform float torn = 0.0;       // the wind pulls it apart
uniform vec2 lean = vec2(0.0);  // how far the wind has carried the top
uniform vec3 smoke : source_color = vec3(0.62, 0.55, 0.48);
uniform vec3 dirt : source_color = vec3(0.60, 0.53, 0.45);
uniform vec3 sun_dir = vec3(0.4, 0.7, 0.3);
uniform vec3 sun_col = vec3(1.0, 0.95, 0.85);
uniform vec3 sky_col = vec3(0.42, 0.5, 0.6);
uniform int steps = 44;
uniform int shade_steps = 3;

varying vec3 at_world;

void vertex() {
	at_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float smin(float a, float b, float k) {
	float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
	return mix(b, a, h) - k * h * (1.0 - h);
}

// The bare shape: below 0 inside. x: distance, y: 1 in the dust from the ground, 0 in the cap.
vec2 shape(vec3 p) {
	p.xz -= lean * smoothstep(0.0, 2.0, p.y);
	float r = length(p.xz);
	float y = p.y - rise;
	float ring = length(vec2(r - cap * 0.56, y * 1.2)) - cap * 0.44;
	float crown = length(vec3(p.x, (y - cap * 0.12) * 1.45, p.z)) - cap * 0.74;
	float top = smin(ring, crown, cap * 0.25);
	float foot = clamp(p.y / max(rise, 0.05), 0.0, 1.0);
	float rs = mix(0.36, 0.19, smoothstep(0.0, 0.45, foot)) + 0.2 * smoothstep(0.62, 1.0, foot);
	float col = max(r - rs * stem, p.y - rise);
	// The dust at the foot: a collar in tongues of uneven length, tall where it still rolls and settled behind.
	float low = 1.0;
	if (p.y < 0.5) {
		float a = atan(p.z, p.x);
		float out_r = surge * (1.0 + 0.13 * sin(a * 3.0 + 1.3) + 0.1 * sin(a * 7.0 + 0.4) + 0.06 * sin(a * 13.0 + 2.1));
		low = length(vec2((r - out_r * 0.72) * mix(0.62, 0.85, step(out_r * 0.72, r)), p.y * 1.7)) - (0.06 + 0.17 * out_r) * surge_k;
	}
	float body = stem > 0.02 ? smin(top, col, 0.09) : top;
	float d = surge_k > 0.02 ? smin(body, low, 0.12) : body;
	return vec2(d, clamp(smoothstep(-0.08, 0.1, top - min(col, low)), 0.0, 1.0));
}

// Where the billows are looked up: the ring turns, the stem streams upward.
vec3 flow(vec3 p) {
	p.xz -= lean * smoothstep(0.0, 2.0, p.y);
	float r = max(length(p.xz), 0.0001);
	vec2 m = vec2(r - cap * 0.56, p.y - rise);
	float near = (1.0 - smoothstep(cap * 0.3, cap * 1.25, length(m))) * smoothstep(0.0, cap * 0.95, r);   // (still at the axis, or it would smear)
	float a = roll * near;
	vec2 t = mat2(vec2(cos(a), -sin(a)), vec2(sin(a), cos(a))) * m;
	vec3 q = vec3(p.x / r * (t.x + cap * 0.56), t.y, p.z / r * (t.x + cap * 0.56));
	q.y -= (1.0 - near) * roll * 0.12;
	return q;
}

float density(vec3 p, out float n, out float ground) {
	vec2 s = shape(p);
	ground = s.y;
	n = 0.0;
	if (s.x > 0.2 || p.y < -0.02) return 0.0;
	vec3 q = flow(p);
	float big = textureLod(noise, q * 0.62 + 0.13, 0.0).r;
	float mid = textureLod(noise, q * 1.5 + 0.37, 0.0).r;
	float fine = textureLod(noise, q * 3.9, 0.0).r;
	n = big * 0.55 + mid * 0.3 + fine * 0.15;
	float d = s.x + (0.5 - n) * (0.46 + 0.25 * torn + 0.16 * ground * (1.0 - smoothstep(0.1, 0.5, p.y)));
	return clamp(-d * mix(15.0, 6.0, ground * (1.0 - smoothstep(0.1, 0.6, p.y))), 0.0, 1.0) * mix(1.0, smoothstep(0.35, 0.7, n), torn);
}

vec3 fire(float t) {   // from dull red through orange to white
	return vec3(1.0, 0.2, 0.025) * smoothstep(0.0, 0.4, t) * 1.3 + vec3(0.9, 0.5, 0.08) * smoothstep(0.35, 0.8, t) * 1.6 + vec3(0.8, 1.3, 1.6) * smoothstep(0.78, 1.05, t) * 2.0;
}

void fragment() {
	vec3 eye = CAMERA_POSITION_WORLD;
	vec3 dir = normalize(at_world - eye);
	vec3 ro = (eye - centre) / size;
	// The box, in the cloud's units.
	vec3 lo = vec3(-1.7, -0.05, -1.7);
	vec3 hi = vec3(1.7, 2.7, 1.7);
	vec3 inv = 1.0 / (dir + vec3(0.00001));
	vec3 t0 = (lo - ro) * inv;
	vec3 t1 = (hi - ro) * inv;
	vec3 a = min(t0, t1);
	vec3 b = max(t0, t1);
	float near = max(max(a.x, max(a.y, a.z)), 0.0);
	float far = min(b.x, min(b.y, b.z));
	// It ends at whatever stands in front of it.
	float raw = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, raw);
	if (OUTPUT_IS_SRGB) ndc.z = raw * 2.0 - 1.0;   // (the OpenGL renderer's depth)
	vec4 v = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	float solid = length(v.xyz / v.w) / size;
	far = min(far, solid);
	if (far <= near) discard;
	float dt = max((far - near) / float(steps), 0.012);
	float t = near + dt * fract(sin(dot(FRAGCOORD.xy, vec2(12.9898, 78.233))) * 43758.5453);
	vec3 light = vec3(0.0);
	float clear = 1.0;
	for (int i = 0; i < steps * 2; i++) {
		if (t >= far || clear < 0.02) break;
		vec3 p = ro + dir * t;
		float d = shape(p).x;
		if (d > 0.22) {   // nothing near: stride over the empty air
			t += max(d - 0.19, dt);
			continue;
		}
		float n, ground;
		float k = density(p, n, ground);
		if (k > 0.003) {
			float shade = 0.0;
			for (int j = 1; j <= shade_steps; j++) {
				vec3 lp = p + sun_dir * (0.075 * float(j * j));
				shade += clamp((0.1 - shape(lp).x) * 5.0, 0.0, 1.0) * float(j);
			}
			float folds = smoothstep(0.3, 0.72, n);
			shade *= mix(1.0, 0.45, ground);   // (dust near the ground is thin and lets the light through)
			float sun = exp(-shade * 0.5) * (0.22 + 1.05 * folds);
			vec3 base = mix(smoke, dirt, ground * 0.85);
			vec3 col = base * (sun_col * sun * 1.35 + sky_col * (0.35 + 0.35 * clamp(p.y / 1.6, 0.0, 1.0)) * (0.35 + 0.8 * folds));
			// Fire shows in the folds, deepest first to go out.
			float inside = clamp(-d * 5.0, 0.0, 1.0);
			float hot = heat * (0.3 + 0.55 * inside + 0.95 * (1.0 - folds)) * mix(1.0, 0.45 * smoothstep(0.0, 0.8, p.y), ground);
			col += fire(clamp(hot * 1.15 - 0.18, 0.0, 1.0)) * (0.55 + heat * 1.1);
			float o = 1.0 - exp(-k * thick * dt * 30.0);
			light += col * o * clear;
			clear *= 1.0 - o;
		}
		t += dt;
	}
	float alpha = 1.0 - clear;
	if (alpha < 0.004) discard;
	ALBEDO = light / max(alpha, 0.001);
	ALPHA = alpha;
}

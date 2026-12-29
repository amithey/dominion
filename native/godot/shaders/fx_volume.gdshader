// A simulated explosion as a body in the world, not a picture (tools/fx/make_blast_volumes.py: 32 moments of 64^3 cells):
// every pixel looks along its own line through the smoke, so it is right from every side, whatever stands in it is in it,
// and it ends at the ground, a wall or a tank as smoke does. The sun lights it from where it stands, with its own shade;
// the fire burns inside and shines through the smoke round it.
// The instance's transform is the simulation's box: its foot at the point of burst, one unit wide, deep and high.
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, depth_test_disabled, blend_premul_alpha, shadows_disabled, fog_disabled;

uniform sampler3D body : filter_linear, repeat_disable;     // thickness, fire, share of earth, light from the sky (blast_sim.cpp, body())
uniform sampler3D noise : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec4 boxes[32];                          // half the width, the floor and the ceiling of what is there at each moment
uniform bool grounded = true;
uniform vec4 soot : source_color = vec4(0.3, 0.29, 0.28, 1.0);
uniform vec4 earth : source_color = vec4(0.6, 0.52, 0.42, 1.0);
uniform vec3 daylight = vec3(1.0);
uniform vec3 sun = vec3(-0.6, 0.6, 0.5);         // the way to the sun
uniform float thick = 1.0;
uniform int steps = 28;
uniform int shade_steps = 3;
instance uniform float frame = 0.0;
instance uniform float mirror = 0.0;             // (any number: shifts the billows, so no two bursts are twins)

const float R = 64.0;
varying vec3 at_box;
varying flat vec3 eye;
varying flat vec3 sun_in;
varying flat vec4 now;
varying flat vec4 next;
varying flat vec3 lo;
varying flat vec3 hi;
varying flat float metres;

void vertex() {
	int f = int(clamp(frame, 0.0, 30.0));
	now = boxes[f];
	next = boxes[f + 1];
	float half_ = max(now.x, next.x);
	float deep = grounded ? 0.1 : 0.0;           // (on a slope the ground falls away under it: its foot reaches down)
	lo = vec3(-half_, min(now.y, next.y) - deep, -half_);
	hi = vec3(half_, max(now.z, next.z), half_);
	VERTEX = mix(lo, hi, VERTEX + 0.5);
	at_box = VERTEX;
	mat4 inside = inverse(MODEL_MATRIX);
	eye = (inside * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	sun_in = normalize(mat3(inside) * normalize(sun));
	metres = length(MODEL_MATRIX[0].xyz);
}

vec4 moment(vec3 p, vec4 box, float f) {
	vec3 q = vec3(p.x / box.x * 0.5 + 0.5, p.z / box.x * 0.5 + 0.5, (max(p.y, box.y) - box.y) / max(box.z - box.y, 0.001));
	if (any(lessThan(q, vec3(0.0))) || any(greaterThan(q, vec3(1.0)))) return vec4(0.0, 0.0, 0.5, 1.0);
	q = clamp(q, vec3(0.5 / R), vec3(1.0 - 0.5 / R));
	return textureLod(body, vec3((q.xy + vec2(mod(f, 8.0), floor(f / 8.0))) / vec2(8.0, 4.0), q.z), 0.0);
}

vec3 burning(float t) {      // soot by its heat: dull red, orange, yellow, and white only at the heart
	return vec3(1.9, 0.26, 0.01) * smoothstep(0.02, 0.6, t) + vec3(2.6, 1.35, 0.06) * smoothstep(0.4, 1.3, t) + vec3(2.5, 3.2, 2.0) * smoothstep(1.35, 2.0, t);
}

void fragment() {
	vec3 way = at_box - eye;
	float far = length(way);
	way /= far;
	vec3 inv = 1.0 / (way + vec3(0.000001));
	vec3 a = (lo - eye) * inv;
	vec3 b = (hi - eye) * inv;
	vec3 c = min(a, b);
	float near = max(max(c.x, max(c.y, c.z)), 0.0);
	// It ends at whatever stands in the way.
	float raw = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0);
	vec3 solid = (inverse(MODEL_MATRIX) * INV_VIEW_MATRIX * vec4(v.xyz / v.w, 1.0)).xyz;
	far = min(far, dot(solid - eye, way));
	if (far <= near) discard;
	float f = floor(clamp(frame, 0.0, 30.0));
	float part = clamp(frame - f, 0.0, 1.0);
	float stride = (length(hi - lo) * 0.8) / float(steps);
	float t = near + stride * fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	vec3 light = vec3(0.0);
	float clear = 1.0;
	float age = frame / 31.0;
	vec3 drift = vec3(mirror * 7.3, mirror * 3.1 - age * 0.35, mirror * 5.7);
	float grain = 2.6;
	for (int i = 0; i < steps * 2; i++) {
		if (t >= far || clear < 0.02) break;
		vec3 p = eye + way * t;
		vec4 s = mix(moment(p, now, f), moment(p, next, f + 1.0), part);
		float d = s.r * s.r * 160.0 * thick;
		float hot = s.g * s.g * 2.0;
		float under = clamp(1.0 + p.y / 0.1, 0.0, 1.0);
		if (grounded && p.y < 0.0) { d *= under; hot *= under; }
		if (d < 0.3 && hot < 0.03) {
			t += stride * 1.25;      // nothing here
			continue;
		}
		float n = textureLod(noise, p * grain + drift, 0.0).r * 0.55 + textureLod(noise, p * grain * 3.3 - drift, 0.0).r * 0.45;
		// The billows eat into its edges, not its heart.
		float eaten = smoothstep(0.3, 0.72, n + d * 0.014);
		d *= mix(0.04, 1.6, eaten);
		float go = stride * (d + hot * 26.0 > 14.0 ? 0.5 : 1.0);      // short steps where it is thick, or the picture grows a grain
		float ahead = min(go, far - t);
		float hide = 1.0 - exp(-(d + hot * 26.0) * ahead);
		float shade = 0.0;
		float reach = 0.02;
		for (int j = 0; j < shade_steps; j++) {
			vec4 o = moment(p + sun_in * reach * 1.4, part < 0.5 ? now : next, part < 0.5 ? f : f + 1.0);
			shade += o.r * o.r * 160.0 * thick * reach;
			reach *= 2.2;
		}
		float lit = 0.66 * exp(-shade) + 0.28 * exp(-0.28 * shade) + 0.06;
		float folds = mix(0.62, 1.18, smoothstep(0.25, 0.7, n));
		vec3 own = mix(soot.rgb, earth.rgb, smoothstep(0.1, 0.9, s.b));
		vec3 col = own * (vec3(2.75, 2.5, 2.2) * lit + vec3(0.5, 0.58, 0.68) * (0.25 + 0.75 * s.a)) * folds * daylight;
		col += burning(hot * mix(0.75, 1.25, n));
		light += clear * hide * col;
		clear *= 1.0 - hide;
		t += go;
	}
	ALBEDO = light;
	ALPHA = 1.0 - clear;
	PREMUL_ALPHA_FACTOR = 1.0;
}

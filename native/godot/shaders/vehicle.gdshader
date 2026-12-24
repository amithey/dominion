// Painted military vehicle surface. The source models carry flat colours, so
// realism comes from the paint itself: matte army paint in the nation's
// colour, mottled grime and weathering from a noise texture, and road dust that
// gathers low on the hull. Everything is projected in the model's own space,
// so the pattern stays on the vehicle as it drives.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://shaders/camo.gdshaderinc"
global uniform float winter;            // the season's snow, 0 to 1
global uniform vec4 weather_state;      // rain, snow, sand, wind
global uniform vec4 growing_season;     // z: how wet everything is

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 paint : source_color = vec3(0.34, 0.37, 0.25);
uniform float shade = 1.0;              // Main / Main_Light / Main_Dark panels
uniform vec3 dust_color : source_color = vec3(0.47, 0.42, 0.33);
uniform float dust_height = 1.1;        // metres above the ground below which dust gathers
instance uniform float ground_y = 0.0;  // terrain height under this vehicle, set by the game
uniform float metal = 0.0;              // 1 for tracks, wheels and fittings
uniform bool cloth = false;             // a recognition panel or painted marking: faded, dusty, never glossy
uniform float field_wear = 1.0;         // chipped edges, streaks and mud: 1 for ground vehicles, less for aircraft and ships
// Battle damage (field_finish.gd): 0 untouched, 1 about to be destroyed. Soot, scorched paint and bare-metal scars.
instance uniform float battle_wear = 0.0;
// Procedural vehicles (armor.gd) are one mesh per moving part, so each vertex
// carries its own finish: COLOR.r = shade / 2, COLOR.g = metal, COLOR.b = 1
// for the nation's markings, 0.5 for glass and lamps, 0.25 for
// the red antifouling below a ship's waterline.
uniform bool vertex_tone = false;
uniform vec3 team : source_color = vec3(0.2, 0.4, 0.9);

// Track pads (assets/art/vehicles/*.glb, Track_*): U along the loop, 0 to 1. The game sets `track_u` (how far round the loop the
// track has turned) and the pads travel along the loop, turning with it round the sprocket and the idler.
instance uniform float track_on = 0.0;
instance uniform float track_u = 0.0;
const float T_HALF = 3.23;
const float T_R = 0.57;
const float T_Y = 0.65;

varying vec3 up_dir;                    // the model-space direction that is up in the world
varying vec3 local_pos;
varying vec3 local_normal;
varying float above_ground;
varying vec3 tone;
varying vec3 vcol;

// A point on the loop (y, z), its normal and tangent (y, z), by U.
void track_sample(float u, out vec2 p, out vec2 n, out vec2 t) {
	float len = 4.0 * T_HALF + 2.0 * PI * T_R;
	float s = fract(u) * len;
	float straight = 2.0 * T_HALF;
	float arc = PI * T_R;
	if (s < straight) {
		p = vec2(T_Y - T_R, -T_HALF + s); n = vec2(-1.0, 0.0); t = vec2(0.0, 1.0);
	} else {
		s -= straight;
		if (s < arc) {
			float a = -PI * 0.5 + s / T_R;
			p = vec2(T_Y + T_R * sin(a), T_HALF + T_R * cos(a)); n = vec2(sin(a), cos(a)); t = vec2(cos(a), -sin(a));
		} else {
			s -= arc;
			if (s < straight) {
				p = vec2(T_Y + T_R, T_HALF - s); n = vec2(1.0, 0.0); t = vec2(0.0, -1.0);
			} else {
				s -= straight;
				float a = PI * 0.5 + s / T_R;
				p = vec2(T_Y + T_R * sin(a), -T_HALF + T_R * cos(a)); n = vec2(sin(a), cos(a)); t = vec2(cos(a), -sin(a));
			}
		}
	}
}

void vertex() {
	if (track_on > 0.5) {
		vec2 p0, n0, t0, p1, n1, t1;
		track_sample(UV.x, p0, n0, t0);
		track_sample(UV.x + track_u, p1, n1, t1);
		vec2 d = VERTEX.yz - p0;
		float dt = dot(d, t0);
		float dn = dot(d, n0);
		vec2 moved = p1 + dn * n1 + dt * t1;
		VERTEX.yz = moved;
		vec2 nn = vec2(dot(NORMAL.yz, n0) * n1.x + dot(NORMAL.yz, t0) * t1.x, dot(NORMAL.yz, n0) * n1.y + dot(NORMAL.yz, t0) * t1.y);
		NORMAL.yz = nn;
	}
	// Model units vary between assets (FBX centimetres, glTF metres): scale the
	// pattern to metres so grime has the same size on every vehicle.
	local_pos = VERTEX * length(MODEL_MATRIX[0].xyz);
	local_normal = NORMAL;
	up_dir = normalize(transpose(mat3(MODEL_MATRIX)) * vec3(0.0, 1.0, 0.0));
	above_ground = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y - ground_y;
	tone = vertex_tone ? COLOR.rgb : vec3(0.5, 0.0, 0.0);
	vcol = vertex_tone ? vec3(1.0) : COLOR.rgb;
}

float tri_noise(float scale) {
	vec3 b = pow(abs(normalize(local_normal)), vec3(4.0));
	b /= b.x + b.y + b.z;
	return texture(noise_tex, local_pos.zy * scale).r * b.x
		+ texture(noise_tex, local_pos.xz * scale).r * b.y
		+ texture(noise_tex, local_pos.xy * scale).r * b.z;
}

// The face's own plane, in metres: paint is masked and sprayed panel by panel, so one projection per face is enough.
vec2 face_uv(vec3 n) {
	vec3 a = abs(n);
	if (a.y >= max(a.x, a.z) * 0.9) return local_pos.zx;
	return a.x > a.z ? vec2(local_pos.z, local_pos.y + local_pos.x * 0.6) : vec2(local_pos.x + 3.1, local_pos.y + local_pos.z * 0.6);
}

void fragment() {
	vec3 ln = normalize(local_normal);
	float grime = tri_noise(0.28);
	float speckle = tri_noise(4.5);
	float s = vertex_tone ? tone.r * 2.0 : shade;
	float m = vertex_tone ? tone.g : metal;
	bool glass = vertex_tone && tone.b > 0.4 && tone.b < 0.75;
	bool marking = vertex_tone && tone.b > 0.75;
	float painted = (1.0 - m) * (vertex_tone ? 1.0 - step(0.15, tone.b) : 1.0);
	float dist = length(VERTEX);
	float near = 1.0 - smoothstep(45.0, 110.0, dist);
	vec2 fuv = face_uv(ln);
	vec2 dx = dFdx(local_pos.xy + local_pos.z);
	vec2 dy = dFdy(local_pos.xy + local_pos.z);

	vec3 ground_coat = paint;
	if (camo_kind > 0 && painted > 0.5) {
		vec2 cuv = camo_uv(fuv, 0.14);
		// Explicit gradients: neither the panel's edges nor the digital cells may upset the mip level.
		float a = textureGrad(noise_tex, cuv * 0.115 + vec2(0.17, 0.43), dx * 0.115, dy * 0.115).r;
		float b = textureGrad(noise_tex, cuv * 0.095 + vec2(0.61, 0.09), dx * 0.095, dy * 0.095).r;
		ground_coat = camo_mix(paint, a, b, camo_kind == 3 ? 0.002 : 0.008);
	}
	vec3 base = mix(ground_coat * s, vec3(0.13, 0.13, 0.12), m);
	if (camo_kind == 0) {
		// One coat of paint is never one tone: field-sprayed patches over it.
		base = mix(base, base * vec3(0.72, 0.77, 0.70), smoothstep(0.51, 0.63, grime) * painted * 0.6);
	}
	base *= vcol;
	if (marking) {
		base = team * 0.8;
	} else if (glass) {
		base = vec3(0.075, 0.15, 0.19);  // cool optical glass distinct from rubber and tracks
	} else if (vertex_tone && tone.b > 0.15) {
		base = vec3(0.32, 0.1, 0.08) * s;  // antifouling
	}
	float up = dot(ln, up_dir);
	float side = 1.0 - smoothstep(0.35, 0.75, abs(up));

	// Sun-bleached, uneven paint.
	vec3 col = base * mix(0.76, 1.12, grime) * mix(0.93, 1.05, speckle);
	float worn = field_wear * painted;
	float rough = mix(mix(0.74, 0.92, grime), 0.52, m);
	float bare = 0.0;
	if (worn > 0.0 && near > 0.0) {
		// Rain and oil run down the plates in streaks; dirt settles where they start.
		float runs = texture(noise_tex, vec2(dot(fuv, vec2(1.0, 0.05)) * 0.9, local_pos.y * 0.16 + 0.31)).r;
		col *= 1.0 - side * smoothstep(0.52, 0.74, runs) * 0.26 * worn * near;
		// Chips: the paint goes first on the corners (where the bevels bend the normal) and where boots and tools go.
		float bend = length(fwidth(ln)) / max(length(fwidth(local_pos)), 0.0008);
		float corner = smoothstep(4.0, 16.0, bend) * (1.0 - smoothstep(0.02, 0.09, length(fwidth(local_pos))));
		float chip = texture(noise_tex, fuv * 1.7 + 0.21).r;
		bare = max(corner * smoothstep(0.46, 0.56, chip), smoothstep(0.80, 0.82, chip) * 0.6) * worn * near;
		col = mix(col, mix(vec3(0.115, 0.085, 0.065), vec3(0.24, 0.23, 0.22), smoothstep(0.5, 0.7, speckle)), bare * 0.75);
	}
	// Mud and dust: caked on the running gear and the lower plates, thrown up behind, and a dry film on every flat top.
	float splash = above_ground + (grime - 0.5) * 1.3 + (speckle - 0.5) * 0.5;
	float dust = (1.0 - smoothstep(dust_height * 0.25, dust_height, splash));
	float film = smoothstep(0.55, 0.95, up) * smoothstep(0.36, 0.62, grime) * field_wear * 0.30;
	dust = max(dust * 0.78, film) * ((glass || marking) ? 0.25 : 1.0);
	vec3 mud = dust_color * mix(0.55, 1.12, smoothstep(0.35, 0.65, speckle));
	col = mix(col, mud, dust);
	rough = mix(rough, 0.97, dust);

	// Battle damage: soot spreads from the scars, and the paint burns away.
	if (battle_wear > 0.01) {
		// Broad stains first; at the end little of the paint is left.
		float reach = tri_noise(0.13) * 0.75 + grime * 0.17 + speckle * 0.08;
		float burn = smoothstep(0.65 - battle_wear * 0.36, 0.82 - battle_wear * 0.36, reach);
		float scar = smoothstep(0.70, 0.73, textureGrad(noise_tex, fuv * 1.1 + 0.7, dx * 1.1, dy * 1.1).r) * smoothstep(0.2, 0.7, battle_wear);
		col = mix(col, vec3(0.026, 0.023, 0.020) * mix(0.7, 1.6, speckle), burn * 0.82);
		col = mix(col, vec3(0.20, 0.17, 0.15), scar * (1.0 - m) * 0.7);
		rough = mix(rough, 0.98, burn);
		bare = max(bare * (1.0 - burn), scar * 0.5);
	}
	if (cloth) {
		float grey = dot(col, vec3(0.3, 0.59, 0.11));
		col = mix(vec3(grey), col, 0.88) * mix(0.42, 0.82, smoothstep(0.32, 0.64, grime * 0.55 + speckle * 0.45));
	}
	// Snow lies on what faces up; the running gear shakes it off.
	float snow = max(winter * 0.75, weather_state.y) * smoothstep(0.62, 0.9, up + (grime - 0.5) * 0.6) * smoothstep(0.5, 1.4, above_ground) * (glass ? 0.3 : 1.0);
	snow *= smoothstep(0.38, 0.56, grime * 0.7 + speckle * 0.3 + 0.12 * snow);
	col = mix(col, vec3(0.62, 0.67, 0.74), snow * 0.85);
	// Wet armour is darker and shines.
	float wet = growing_season.z * (1.0 - snow);
	col *= 1.0 - wet * 0.28;
	rough = mix(rough, 0.34, wet * 0.75);

	// Undersides and the plates near the ground sit in shade; the open top catches the sky.
	col *= mix(0.62, 1.0, smoothstep(-0.6, 0.15, up)) * mix(0.72, 1.0, smoothstep(0.1, 1.0, above_ground)) * mix(1.0, 1.10, clamp(up, 0.0, 1.0));
	// A faint rim of sky light so a dark hull still reads against dark ground and shadow (the eye finds units first).
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.0);
	EMISSION = col * rim * 0.16 * (glass ? 0.0 : 1.0);
	ALBEDO = col;
	ROUGHNESS = glass ? 0.12 : rough;
	METALLIC = glass ? 0.6 : max(mix(0.04, 0.6, m), bare * 0.6) * (1.0 - dust) * (1.0 - snow);
	SPECULAR = 0.42;
	// Cast and rolled plate is not a mirror: a fine unevenness breaks up the highlights close to.
	if (near > 0.0 && !glass) {
		vec3 view_x = normalize(dFdx(VERTEX));
		vec3 view_y = normalize(dFdy(VERTEX));
		float h = speckle * 0.6 + grime * 0.4;
		NORMAL = normalize(NORMAL - (view_x * dFdx(h) + view_y * dFdy(h)) / max(length(dFdx(VERTEX)), 0.004) * 0.0035 * near);
	}
}

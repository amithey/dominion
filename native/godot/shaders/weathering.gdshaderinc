// What years outdoors do to a building, shared by its whole walls (building.gdshader) and its broken ones
// (building_wound.gdshader), so that a wall that is hit does not turn new round the hole. Everything is worked out in the
// model's own space, in metres: the stains stay on their wall whichever way the building is turned, and when it sags.
global uniform float winter;            // the season's snow, 0 to 1
global uniform vec4 growing_season;     // z: how wet everything is

uniform sampler2D age_noise : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform bool aged = false;      // off for glass, lamps and flags
uniform float grime = 0.0;      // rain streaks, soot, splashed earth at the foot of the walls
uniform float rust = 0.0;       // rust through the paint, and its runs
uniform float bleach = 0.0;     // paint gone chalky in the sun
uniform float roofing = 0.0;    // flat tops above the ground floor are felt roofs: laid sheets, patches, dried puddles
uniform float seams = 0.0;      // sheet metal: standing seams up the slope of a roof, panel joints on a wall
uniform float moss = 0.0;       // on tiles and slates

float age(vec2 p) { return texture(age_noise, p).r; }

// at, n: position and normal in the model's space; place: a number of this building's own (0..1), so twins age differently;
// metres: how many metres of the world a model unit is. bump: how the normal leans along the wall (x) for seams.
void weather(vec3 at, vec3 n, float place, inout vec3 c, inout float rough, inout float metal, out float bump) {
	bump = 0.0;
	if (!aged) {
		return;
	}
	float kept = 0.65 + 0.55 * fract(place * 17.0);      // some owners keep their buildings better than others
	float dirt = grime * kept;
	float up = n.y;
	bool faces_x = abs(n.x) > abs(n.z);
	float along = faces_x ? at.z : at.x;         // along the wall, or along the ridge of a roof
	vec2 shift = vec2(place * 7.3, place * 3.1);
	vec2 flat_at = up > 0.7 ? at.xz : vec2(along, at.y);
	float broad = age(flat_at * 0.035 + shift);
	float mid = age(flat_at * 0.17 + shift.yx);
	float fine = age(flat_at * 0.9 + shift);
	float wall = 1.0 - smoothstep(0.35, 0.75, abs(up));
	float top = smoothstep(0.75, 0.95, up);

	// Paint that has stood in the sun: paler, greyer, uneven.
	float grey = dot(c, vec3(0.30, 0.59, 0.11));
	c = mix(c, vec3(grey) * 0.92 + 0.012, bleach * (0.20 + 0.34 * broad));
	c *= 1.0 + (broad - 0.5) * 0.30 + (mid - 0.5) * 0.14;

	// A felt roof.
	float felt = roofing * smoothstep(0.95, 0.985, up) * smoothstep(1.8, 2.2, at.y);
	if (felt > 0.0) {
		float lane = at.x / 1.1;
		float sheet = fract(sin(floor(lane) * 41.7 + floor(at.z / 5.0 + floor(lane) * 0.37) * 17.3 + place * 9.0) * 437.5);
		float blur = fwidth(lane) * 1.5;
		float lap = (1.0 - smoothstep(0.03, 0.05 + blur, abs(fract(lane) - 0.5) - 0.0)) / (1.0 + blur * 8.0);
		vec2 cell = floor(at.xz / vec2(1.9, 1.3) + place * 5.0);
		float patched = step(0.93, fract(sin(dot(cell, vec2(12.99, 78.2))) * 4375.5));
		float pond = smoothstep(0.52, 0.60, broad * 0.7 + mid * 0.3);
		float rim = pond * (1.0 - smoothstep(0.60, 0.67, broad * 0.7 + mid * 0.3));
		vec3 f = vec3(0.066, 0.064, 0.061) * (0.80 + 0.18 * sheet + 0.36 * mid + 0.24 * fine);
		f *= 1.0 - 0.34 * lap;
		f = mix(f, f * 0.55, patched);
		f = mix(f, f * 0.72, pond);
		f = mix(f, vec3(0.13, 0.12, 0.104), rim * 0.6);
		c = mix(c, f, felt * 0.88);
		rough = mix(rough, 0.95 - 0.25 * patched, felt);
	}

	// Sheet metal.
	if (seams > 0.0) {
		float period = mix(0.52, 2.2, wall);
		float s = along / period;
		float w = fwidth(s);
		float sharp = seams * (1.0 - smoothstep(0.12, 0.45, w)) * (1.0 - smoothstep(0.995, 0.9995, up));
		float d = abs(fract(s) - 0.5);
		float rib = 1.0 - smoothstep(0.04, 0.10 + w, d);
		bump = (fract(s) - 0.5) / 0.1 * rib * sharp * mix(0.9, 0.25, wall);
		c *= 1.0 - rib * sharp * mix(0.12, 0.30, wall);
		// each sheet a shade of its own
		c *= 1.0 + seams * (fract(sin(floor(s + 0.5) * 91.7 + place * 13.0) * 371.3) - 0.5) * 0.14;
	}

	// Rain has run down the walls and left its dirt; it starts anywhere and thins out below.
	float run = 0.0;
	float thin = 0.0;
	float streak = 0.0;
	if (up < 0.75) {                 // (nothing runs down what lies flat)
		run = age(vec2(along * 0.24, at.y * 0.034) + shift);
		thin = age(vec2(along * 0.95, at.y * 0.075) + shift.yx);
		streak = smoothstep(0.54, 0.86, run * 0.78 + thin * 0.22) * wall;
	}
	vec3 soil = vec3(0.105, 0.085, 0.062);
	c *= 1.0 - dirt * streak * 0.55;
	// Earth splashed up by the rain, and the damp it leaves.
	float foot = 1.0 - smoothstep(0.1, 1.0 + 1.3 * mid, at.y);
	c = mix(c, soil * (0.75 + 0.6 * fine), dirt * foot * (0.34 + 0.26 * mid) * (1.0 - top * 0.4));
	// Dust and soot lying on what faces the sky.
	c = mix(c, soil * 1.35, dirt * top * (1.0 - felt) * smoothstep(0.42, 0.72, mid) * 0.34);
	rough = mix(rough, 0.94, dirt * max(streak * 0.7, foot * 0.8));
	metal *= 1.0 - dirt * max(streak * 0.5, foot * 0.7);

	if (rust > 0.0) {
		float eaten = smoothstep(0.60 - rust * 0.10, 0.70, mid * 0.55 + fine * 0.45 + foot * 0.07);
		float runs = smoothstep(0.60, 0.80, thin) * wall * 0.45;
		float k = rust * kept * clamp(eaten + runs, 0.0, 1.0);
		c = mix(c, mix(vec3(0.150, 0.052, 0.018), vec3(0.235, 0.098, 0.036), fine), k * 0.85);
		rough = mix(rough, 0.96, k);
		metal *= 1.0 - k;
	}
	if (moss > 0.0) {
		float grown = smoothstep(0.50, 0.70, broad * 0.55 + mid * 0.45) * smoothstep(0.1, 0.5, up);
		c = mix(c, vec3(0.072, 0.082, 0.030) * (0.7 + 0.8 * fine), grown * moss * 0.6);
		c *= 1.0 - moss * 0.35 * smoothstep(0.50, 0.75, run) * smoothstep(0.1, 0.4, up);
	}
	// Wet weather darkens stone and makes it shine.
	float wet = growing_season.z * (0.35 + 0.65 * top);
	c *= 1.0 - 0.30 * wet;
	rough = mix(rough, 0.34, wet * 0.6);
	// Snow lies on what faces the sky and catches on the ledges.
	if (winter > 0.0) {
		float lies = winter * smoothstep(0.30, 0.62, up) * smoothstep(0.22, 0.50, mid * 0.6 + broad * 0.4 + winter * 0.32);
		c = mix(c, vec3(0.68, 0.72, 0.78) * (0.94 + 0.1 * fine), lies * 0.92);
		rough = mix(rough, 0.85, lies);
		metal *= 1.0 - lies;
		bump *= 1.0 - lies * 0.7;
	}
}

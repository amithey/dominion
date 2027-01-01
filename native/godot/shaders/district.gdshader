// Ground of one hex district, Civilization-style: each building owns a whole
// hex whose surface says what it is without harsh white slabs.
//   0 civic plaza   warm stone courtyard pavers around the core fading into lawn
//   1 residential   lush mown green lawn, garden path and clipped dark hedge
//   2 industrial    dark charcoal weathered tarmac/concrete with subtle amber bay line
//   3 farm          rich dark ploughed soil and green/golden crop rows
//   5 village       rough meadow with trodden earth about the houses; its roads are lanes
//   4 military      dark olive-khaki tactical tarmac with subtle bay markings
// In a town a street runs round every hex, half of it on either side of the edge, so the streets of neighbours join into one
// network with the blocks of houses between them (town.gd). `streets`: bit k = a driveway from the edge at k*60 deg to the yard,
// or a road from outside; bit 6 = this hex has a street round it; bit 8+k = the hex over edge k has the other half of it.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;

uniform sampler2D paving_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float aridity = 0.0;   // 1 in the desert: thin, sandy lawns
uniform sampler2D grass_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
#include "res://shaders/season.gdshaderinc"
global uniform vec4 growing_season;
uniform float hex_radius = 12.0;
uniform float core = 5.0;
uniform float lamp_light = 1.5;    // how bright the street lamps make the ground at night
instance uniform int style = 0;
instance uniform int streets = 0;
instance uniform float seed = 0.0;
instance uniform float solid = 0.0;

varying vec2 local;
varying vec3 world_pos;

void vertex() {
	local = VERTEX.xz;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float noise(vec2 p) { return texture(noise_tex, p).r; }
float luma(vec3 c) { return dot(c, vec3(0.3, 0.59, 0.11)); }
vec3 srgb(vec3 c) { return pow(c, vec3(2.2)); }

void fragment() {
	vec2 p = local;
	float apothem = hex_radius * 0.8660254;
	float edge = 0.0;
	float beside = 0.0;      // metres along the nearest edge, from its middle
	int side = 0;
	for (int k = 0; k < 6; k++) {
		float a = float(k) * 1.0471976;
		vec2 n = vec2(cos(a), sin(a));
		float d = dot(p, n);
		if (d > edge) {
			edge = d;
			beside = dot(p, vec2(-n.y, n.x));
			side = k;
		}
	}
	// A village or a farm lies in its meadow: its edge is ragged, not six straight sides.
	if ((style == 5 || style == 3) && apothem - edge < noise(world_pos.xz * 0.11 + seed) * 2.6 - 0.35 + noise(world_pos.xz * 0.9) * 0.5) {
		bool lane = false;
		for (int k = 0; k < 6; k++) {
			vec2 n = vec2(cos(float(k) * 1.0471976), sin(float(k) * 1.0471976));
			if ((streets & (1 << k)) != 0 && dot(p, n) > 3.0 && abs(dot(p, vec2(-n.y, n.x))) < 1.4) lane = true;
		}
		if (!lane) discard;
	}
	bool ring = (streets & 64) != 0;
	bool shared = (streets & (256 << side)) != 0;
	float in_town = ring ? 1.0 : 0.0;
	float to_rim = apothem - edge;
	float rad = length(p);
	vec2 w = world_pos.xz;
	float stain = noise(w * 0.05 + seed);
	float grain = noise(w * 0.8 + seed * 1.7);
	vec3 meadow = mix(vec3(0.115, 0.135, 0.032), vec3(0.250, 0.195, 0.048), clamp(stain * 0.6 + meadow_season(world_pos.y, 0.0, 0.6), 0.0, 1.0)) * mix(vec3(1.0), vec3(1.9, 1.35, 1.6), aridity) * (0.35 + 6.0 * texture(grass_tex, w * 0.13).g);
	vec3 stone = texture(paving_tex, w * 0.25).rgb;
	vec3 col;
	float rough = 0.90;

	if (style == 0) {
		// Civic / Research: warm medium-dark courtyard flagstones fading into manicured park lawn.
		vec2 q = w / vec2(1.5, 0.75);
		q.x += step(1.0, mod(floor(q.y), 2.0)) * 0.5;
		vec2 cell = fract(q) - 0.5;
		float joint = smoothstep(0.47, 0.43, max(abs(cell.x), abs(cell.y)));
		float tone = noise(floor(q) * 0.37 + seed);
		col = mix(srgb(vec3(0.40, 0.37, 0.33)), srgb(vec3(0.50, 0.46, 0.40)), tone) * mix(0.90, 1.04, luma(stone));
		col *= mix(0.74, 1.0, joint);
		float wobble = (noise(w * 0.09 + seed * 2.3) - 0.5) * 1.8;
		float green = smoothstep(core + 1.4, core + 3.6, rad + wobble) * (1.0 - solid) * mix(1.0, 0.45 * smoothstep(3.6, 4.2, to_rim), in_town);
		float mown = step(0.5, fract(dot(w, vec2(0.6, 0.8)) / 3.0));
		vec3 lawn = meadow * vec3(0.88, 1.02, 0.84) * mix(0.95, 1.05, mown);
		col = mix(col, lawn, green);
		rough = mix(0.82, 0.92, green);
	} else if (style == 1) {
		// Residential: lush mown green garden turf, flower beds, and warm stone footpath.
		float ang = seed * 1.7;
		float stripe = step(0.5, fract(dot(w, vec2(cos(ang), sin(ang))) / 3.2));
		col = meadow * vec3(0.88, 1.04, 0.82) * mix(0.94, 1.06, stripe);
		float bed = smoothstep(0.67, 0.71, noise(w * 0.22 + seed * 3.1)) * step(core + 0.8, rad) * step(1.5, to_rim);
		vec3 flowers = mix(srgb(vec3(0.68, 0.28, 0.36)), srgb(vec3(0.78, 0.66, 0.26)), step(0.5, noise(w * 1.3 + seed)));
		flowers = mix(texture(dirt_tex, w * 0.4).rgb * 0.48, flowers, step(0.55, grain) * 0.80);
		col = mix(col, flowers, bed);
		rough = 0.92;
	} else if (style == 2) {
		// Industrial & Energy: dark charcoal weathered asphalt/concrete so structures & unit badges pop.
		vec2 slab = abs(fract(w / 4.0) - 0.5);
		col = srgb(vec3(0.24, 0.25, 0.265)) * mix(0.90, 1.08, luma(stone));
		col *= mix(0.72, 1.0, smoothstep(0.495, 0.482, max(slab.x, slab.y)));
		col *= mix(1.0, 0.72, smoothstep(0.60, 0.82, stain));
		// Subtle muted amber safety line inside the work apron.
		float safety = (1.0 - smoothstep(0.06, 0.13, abs(to_rim - 1.9))) * (1.0 - solid * 0.5);
		col = mix(col, srgb(vec3(0.68, 0.52, 0.14)), safety * 0.65);
		float wobble = (noise(w * 0.11 + seed * 1.9) - 0.5) * 1.4;
		float verge = smoothstep(1.6, 0.2, to_rim + wobble * 0.5) * (1.0 - solid);
		col = mix(col, meadow * 0.92, verge);
		rough = mix(0.86, 0.92, verge);
	} else if (style == 3) {
		// Farm: rich dark ploughed soil and vibrant green/golden crop rows, soft meadow rim.
		float ang = seed * 2.3 + 0.4;
		vec2 dir = vec2(cos(ang), sin(ang));
		float row = sin(dot(p, vec2(-dir.y, dir.x)) * 3.8);
		vec3 soil = texture(dirt_tex, w * 0.28).rgb * vec3(0.52, 0.44, 0.34);
		vec3 crop = mix(srgb(vec3(0.26, 0.42, 0.12)), srgb(vec3(0.62, 0.52, 0.18)), smoothstep(0.32, 0.72, noise(w * 0.035 + seed)));
		crop = mix(crop*vec3(.73,1.08,.65),vec3(.52,.31,.052),growing_season.y);
		col = mix(soil, crop, smoothstep(-0.15, 0.35, row)*(.19+.81*growing_season.x));
		float margin = smoothstep(1.3, 0.1, to_rim);
		col = mix(col, meadow * 0.95, margin);
		rough = 0.95;
	} else if (style == 5) {
		// Village: uneven meadow, worn to bare earth where people and beasts walk.
		vec3 soil = texture(dirt_tex, w * 0.24).rgb * mix(vec3(0.62, 0.52, 0.40), vec3(0.95, 0.78, 0.58), aridity);
		float worn = smoothstep(8.6, 4.4, rad + (noise(w * 0.07 + seed * 1.3) - 0.5) * 7.0) * 0.62 + smoothstep(0.60, 0.78, noise(w * 0.13 + seed)) * 0.4;
		col = mix(meadow * mix(0.86, 1.08, grain), soil, clamp(worn, 0.0, 0.9));
		rough = 0.96;
	} else {
		// Military: dark olive-drab / tactical tarmac with subtle bay markings and natural scrub verge.
		col = srgb(vec3(0.26, 0.28, 0.23)) * mix(0.92, 1.06, luma(stone));
		vec2 slab = abs(fract(w / 5.0) - 0.5);
		col *= mix(0.80, 1.0, smoothstep(0.496, 0.486, max(slab.x, slab.y)));
		float bay = step(0.93, fract(p.x / 3.2)) * step(abs(p.y), 3.5) * step(core + 0.5, rad);
		col = mix(col, srgb(vec3(0.58, 0.56, 0.44)), bay * 0.55);
		float verge = smoothstep(1.5, 0.15, to_rim) * (1.0 - solid);
		col = mix(col, meadow * 0.90, verge);
		rough = 0.90;
	}

	// Connecting city streets: dark asphalt avenues from connected neighbour edges right up to the building courtyard.
	float road = 0.0;
	float kerb = 0.0;
	float walk = 0.0;
	float dash = 0.0;
	float half_w = (style == 1) ? 1.05 : 1.32;
	for (int k = 0; k < 6; k++) {
		if ((streets & (1 << k)) == 0) continue;
		float a = float(k) * 1.0471976;
		vec2 n = vec2(cos(a), sin(a));
		float along = dot(p, n);
		// In a town only yards have a driveway; a road from outside joins the street at the edge.
		float from = !ring ? 3.6 : ((style == 2 || style == 4) ? 5.2 : apothem - 1.6);
		if (along < from) continue;
		float fade_in = ring ? 1.0 : smoothstep(3.6, 5.0, along);
		float across = abs(dot(p, vec2(-n.y, n.x)));
		road = max(road, (1.0 - smoothstep(half_w, half_w + 0.14, across)) * fade_in);
		if (style != 5) kerb = max(kerb, (1.0 - smoothstep(half_w + 0.24, half_w + 0.34, across)) * smoothstep(half_w, half_w + 0.14, across) * fade_in);
		if (style == 5) continue;
		walk = max(walk, (1.0 - smoothstep(half_w + 0.85, half_w + 1.00, across)) * smoothstep(half_w + 0.24, half_w + 0.34, across) * fade_in);
		if (style != 1 && style != 5) {
			dash = max(dash, (1.0 - smoothstep(0.045, 0.085, across)) * step(0.55, fract(along / 2.2)) * smoothstep(5.4, 6.2, along));
		}
	}
	if (style == 3 || style == 5) {
		vec3 track = texture(dirt_tex, w * 0.35).rgb * 0.56;
		col = mix(col, track, road);
	} else if ((streets & 63) != 0) {
		vec3 asphalt = srgb(vec3(0.165, 0.17, 0.18)) * mix(0.90, 1.10, grain) * mix(0.94, 1.04, stain);
		asphalt = mix(asphalt, srgb(vec3(0.52, 0.50, 0.44)), dash * 0.55);
		col = mix(col, srgb(vec3(0.38, 0.37, 0.34)) * mix(0.92, 1.04, grain), walk * (style == 1 ? 0.72 : 0.50));
		col = mix(col, srgb(vec3(0.44, 0.42, 0.39)), kerb * 0.85);
		col = mix(col, asphalt, road);
		rough = mix(rough, 0.92, road);
	}

	if (ring) {
		// The pavement: slabs behind a kerb, up to the house fronts. Then the carriageway, half of it on this hex.
		float half_road = 1.9;
		vec2 flag = fract(vec2(beside, to_rim) / vec2(0.9, 0.55));
		vec3 slabs = srgb(vec3(0.53, 0.51, 0.47)) * mix(0.84, 1.08, luma(stone)) * mix(0.90, 1.06, grain);
		slabs *= mix(0.80, 1.0, smoothstep(0.0, 0.06, min(flag.x, flag.y)));
		slabs = mix(slabs, slabs * vec3(1.35, 1.12, 0.80), aridity * 0.5);
		float paved = 1.0 - smoothstep(3.02, 3.10, to_rim + (style == 1 ? 0.0 : 0.25));
		col = mix(col, slabs, paved * (1.0 - road));
		rough = mix(rough, 0.86, paved);
		float kerb_line = smoothstep(half_road - 0.02, half_road + 0.03, to_rim) * (1.0 - smoothstep(half_road + 0.17, half_road + 0.22, to_rim));
		col = mix(col, srgb(vec3(0.62, 0.60, 0.56)) * mix(0.9, 1.05, grain), kerb_line * (1.0 - road));
		float way = 1.0 - smoothstep(half_road - 0.04, half_road, to_rim);
		vec3 asphalt = srgb(vec3(0.30, 0.30, 0.305)) * mix(0.86, 1.12, grain) * mix(0.86, 1.10, stain);
		// Wheels polish two bands; repairs are darker squares; drains lie by the kerb.
		asphalt *= mix(1.0, 1.13, smoothstep(0.30, 0.0, abs(abs(to_rim - 0.95) - 0.42)));
		vec2 patch_cell = floor(w / vec2(2.7, 1.9));
		asphalt *= mix(1.0, 0.80, step(0.70, noise(patch_cell * 0.173 + 0.31)) * step(0.45, noise(patch_cell * 0.291)));
		asphalt *= mix(0.72, 1.0, smoothstep(0.0, 0.35, half_road - to_rim));
		float white = 0.0;
		float ends = abs(beside);
		if (shared) {
			// (measured from the middle both ways: the other hex counts along the edge the other way round)
			white = (1.0 - smoothstep(0.07, 0.10, to_rim)) * step(fract(ends / 1.7 + 0.25), 0.5) * step(ends, 3.4);
			// A crossing before each corner.
			white = max(white, step(3.95, ends) * step(ends, 4.85) * step(0.46, fract((to_rim + 0.14) / 0.62)) * step(to_rim, half_road - 0.15));
		}
		asphalt = mix(asphalt, srgb(vec3(0.74, 0.73, 0.69)), white * mix(0.45, 0.80, grain));
		// Where the town ends the street has a soft shoulder instead of an other half.
		float shoulder = shared ? 0.0 : smoothstep(0.55, 0.15, to_rim + (grain - 0.5) * 0.3);
		way *= 1.0 - shoulder * (1.0 - road);
		col = mix(col, mix(slabs, meadow, 0.7), shoulder * (1.0 - road));
		col = mix(col, asphalt, way);
		rough = mix(rough, 0.88, way);
		road = max(road, way);
		walk = max(walk, paved);
	}

	float open = max(road, walk);
	if (style == 1 && !ring) {
		float hedge = (1.0 - smoothstep(0.35, 0.58, abs(to_rim - 2.3))) * (1.0 - open);
		col = mix(col, srgb(vec3(0.13, 0.24, 0.09)) * mix(0.82, 1.18, grain), hedge * 0.92);
	}
	// Grounded ambient contact shadow beneath the central building footprint.
	float footprint = max(abs(p.x), abs(p.y));
	col *= mix(1.0, 0.74, (1.0 - smoothstep(core * 0.42, core * 0.42 + 1.8, footprint)) * (1.0 - open));
	if (solid > 0.5) {
		float kerb_band = 1.0 - smoothstep(0.35, 0.46, to_rim);
		col = mix(col, srgb(vec3(0.36, 0.36, 0.35)) * mix(0.95, 1.05, grain), kerb_band * (1.0 - open) * 0.8);
	}
	// Green boulevard verge around each district lot so adjacent buildings read clearly apart.
	col = mix(col, meadow * 0.94, smoothstep(2.6, 0.8, to_rim) * (1.0 - open) * (1.0 - solid) * (1.0 - in_town));
	float winter = snow_line(world_pos.y, 0.0);
	if (winter > 0.0) {
		float drift = smoothstep(0.25, 0.7, grain + winter * 0.6);
		col = mix(col, vec3(0.70, 0.74, 0.80), winter * drift * (1.0 - road * 0.8) * 0.9);
	}
	float water = growing_season.z*smoothstep(.29,.65,stain+.13*grain);
	col *= 1.-water*.24;
	rough = mix(rough,.31,water);
	if (ring && (streets & 16384) == 0 && growing_season.w > 0.01) {   // (bit 14: a power cut)
		// The street lamps of this hex, and those over the way (town.gd: a shared street has its lamps on sides 0 to 2).
		float lit = 0.0;
		for (int k = 0; k < 6; k++) {
			bool ours = k < 3 || (streets & (256 << k)) == 0;
			float a = float(k) * 1.0471976;
			vec2 n = vec2(cos(a), sin(a));
			vec2 head = n * (apothem + (ours ? -1.4 : 1.4)) + vec2(-n.y, n.x) * (ours ? 4.3 : -4.3);
			float far = distance(p, head) / 3.4;
			lit += 1.0 / (1.0 + 2.2 * far * far + 4.0 * far * far * far * far);
		}
		EMISSION = col * vec3(1.0, 0.70, 0.38) * min(lit, 1.3) * growing_season.w * lamp_light;
	}
	ALBEDO = col;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ROUGHNESS = rough;
	SPECULAR = 0.25;
}

// The skin of a building that has been hit (scripts/building_wounds.gd puts it on in place of the building's own
// material, and copies that material's colour, textures and glow into it). Up to eight wounds: at each the wall is gone
// (a ragged hole, through which the dark inside and its floors are seen), the lip shows the raw core of the wall, cracks
// run out from it and soot lies round it, thicker above, where the smoke licked up. `cut` takes away everything over a
// ragged height: a building that comes down (its walls end broken off over the rubble).
//
// The wounds are given in the mesh's own space, so they stay with the wall when the building sags; distances are measured
// in metres of the world.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://shaders/weathering.gdshaderinc"
#include "res://shaders/house.gdshaderinc"

uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D texture_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D texture_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D texture_roughness : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 uv1_scale = vec3(1.0);
uniform vec3 uv1_offset = vec3(0.0);
uniform float normal_scale = 0.0;
uniform float roughness = 0.9;
uniform float metallic = 0.0;
uniform vec4 emission : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_energy = 0.0;
uniform float vertex_colour = 0.0;
uniform vec4 core : source_color = vec4(0.42, 0.39, 0.35, 1.0);   // what the wall is made of under its skin

// xyz: the middle of the wound (mesh space); w: its radius in metres, 0 when unused
uniform vec4 wound_0 = vec4(0.0);
uniform vec4 wound_1 = vec4(0.0);
uniform vec4 wound_2 = vec4(0.0);
uniform vec4 wound_3 = vec4(0.0);
uniform vec4 wound_4 = vec4(0.0);
uniform vec4 wound_5 = vec4(0.0);
uniform vec4 wound_6 = vec4(0.0);
uniform vec4 wound_7 = vec4(0.0);
uniform vec4 hot = vec4(0.0);       // the newest wound's middle, and how much its lip still glows (0..1)
uniform vec4 ruin = vec4(1.0e6, 0.0, 0.0, 0.0);   // the world height it is broken off at, its raggedness in metres, how charred it is (0..1), the floor

// Its houses one by one (scripts/houses.gd), metres over the floor: 0 stands, over 0 broken off there, under 0 new walls up to there
uniform float house_cut[32];

varying flat float cut_here;   // this house's height in the world, and
varying flat float fresh;      // 1 when it is being raised again
varying vec3 local;
varying vec3 world;
varying vec3 facing;
varying flat float place;
varying flat float snow_here;

void vertex() {
	local = VERTEX;
	facing = NORMAL;
	place = fract(dot(NODE_POSITION_WORLD.xz, vec2(0.0731, 0.0417)));      // (as in building.gdshader)
	snow_here = snow_line(NODE_POSITION_WORLD.y, 0.0);
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	UV = UV * uv1_scale.xy + uv1_offset.xy;
	float cut = house_cut[house_of(COLOR.a)];
	cut_here = cut == 0.0 ? 1.0e6 : ruin.w + abs(cut);
	fresh = cut < 0.0 ? 1.0 : 0.0;
}

float hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

float value(vec3 p) {
	vec3 i = floor(p);
	vec3 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

// The nearest wound's edge (x: distance from its middle over its radius), and the soot of all of them (y).
void wound(mat3 metres, vec4 w, float rough, inout float near, inout float soot, inout float reach) {
	if (w.w <= 0.0) {
		return;
	}
	vec3 d = metres * (local - w.xyz);
	float k = length(d) / w.w;
	reach = min(reach, k);
	near = min(near, k + rough);
	// Soot: a round stain, drawn out upward.
	vec3 s = d / w.w;
	s.y = s.y > 0.0 ? s.y * 0.5 : s.y * 1.15;
	soot = max(soot, 1.0 - smoothstep(0.75, 2.1, length(s)));
}

void fragment() {
	// Broken masonry: big bites, and small angular ones.
	float big = value(world * 1.15 + 7.0);
	float mid = value(world * 3.1);
	float block = hash(floor(world * vec3(2.6, 4.2, 2.6) + big * 1.6));
	float rough = (big - 0.5) * 0.55 + (mid - 0.5) * 0.3 + (block - 0.5) * 0.2;
	float near = 9.0;
	float soot = 0.0;
	float reach = 9.0;
	wound(mat3(MODEL_MATRIX), wound_0, rough, near, soot, reach);
	wound(mat3(MODEL_MATRIX), wound_1, rough, near, soot, reach);
	wound(mat3(MODEL_MATRIX), wound_2, rough, near, soot, reach);
	wound(mat3(MODEL_MATRIX), wound_3, rough, near, soot, reach);
	wound(mat3(MODEL_MATRIX), wound_4, rough, near, soot, reach);
	wound(mat3(MODEL_MATRIX), wound_5, rough, near, soot, reach);
	wound(mat3(MODEL_MATRIX), wound_6, rough, near, soot, reach);
	wound(mat3(MODEL_MATRIX), wound_7, rough, near, soot, reach);
	float over = world.y - (ruin.x + ((big - 0.5) * 1.7 + (block - 0.5) * 0.5 + (value(world * 0.35) - 0.5) * 2.2) * ruin.y);
	float ragged = (big - 0.5) * 1.7 + (block - 0.5) * 0.5 + (value(world * 0.35) - 0.5) * 2.2;
	over = max(over, world.y - cut_here - mix(ragged * 0.75, (block - 0.5) * 0.3, fresh));
	if (near < 0.8 || over > 0.0) {
		discard;
	}
	float lip = max(1.0 - smoothstep(0.86, 1.04, near), 1.0 - smoothstep(0.0, 0.22, -over));

	vec4 tex = texture(texture_albedo, UV);
	vec3 c = tex.rgb * albedo.rgb * mix(vec3(1.0), COLOR.rgb, vertex_colour);
	float r = roughness * texture(texture_roughness, UV).r;
	float metal = metallic;
	float light = emission_energy;
	if (FRONT_FACING) {
		float bump;
		vec3 n = normalize(facing);
		weather(local, n, place, snow_here, c, r, metal, bump);
		if (bump != 0.0) {
			vec3 side = abs(n.x) > abs(n.z) ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
			NORMAL = normalize(NORMAL + (VIEW_MATRIX * MODEL_MATRIX * vec4(side, 0.0)).xyz * bump);
		}
		NORMAL_MAP = texture(texture_normal, UV).rgb;
		NORMAL_MAP_DEPTH = normal_scale * (1.0 - lip);
		// Cracks: thin, dark, running out of the hole and dying away.
		float vein = abs(value(world * 1.7 + 3.0) - 0.5) + abs(value(world * 5.0) - 0.5) * 0.18;
		float crack = (1.0 - smoothstep(0.012, 0.035, vein)) * (1.0 - smoothstep(1.3, 2.3, reach));
		c *= 1.0 - 0.7 * crack;
		float stain = clamp(soot * (0.5 + 0.75 * mid), 0.0, 1.0);
		stain = max(stain, ruin.z * (0.55 + 0.5 * big));
		c = mix(c, vec3(0.022, 0.02, 0.018), stain * 0.86);
		vec3 raw = core.rgb * (0.5 + 0.6 * mid + 0.35 * block);
		c = mix(c, raw * mix(1.0, 0.45, ruin.z), lip);
		float bare = fresh * smoothstep(4.2, 2.6, cut_here - world.y);     // the courses laid last are not rendered yet
		c = mix(c, vec3(0.345, 0.330, 0.300) * (0.72 + 0.5 * mid), bare);
		light *= 1.0 - fresh;
		r = mix(r, 0.97, max(max(stain, lip), bare));
		metal *= 1.0 - max(stain, lip);
		light *= 1.0 - clamp(max(stain * 1.6, ruin.z * 2.0), 0.0, 1.0);
	} else {
		// The inside: dark, burnt, with the edges of its floors.
		float storey = fract((world.y - ruin.w) / 3.1);
		float slab = smoothstep(0.86, 0.88, storey) * (1.0 - smoothstep(0.97, 0.99, storey));
		c = core.rgb * mix(0.05 + 0.09 * mid, 0.34, slab);
		// (A house that has fallen is open to the sky: daylight on the plaster and paper of its rooms.)
		float open = cut_here < 1.0e5 ? 1.0 : 0.0;
		c = mix(c, tex.rgb * albedo.rgb * mix(vec3(1.0), COLOR.rgb, vertex_colour) * (0.45 + 0.5 * mid) * mix(1.0, 0.75, slab), open);
		AO = mix(0.3, 0.85, open);
		AO_LIGHT_AFFECT = 0.8;
		r = 0.98;
		metal = 0.0;
		light = 0.0;
	}
	ALBEDO = c;
	ROUGHNESS = r;
	METALLIC = metal;
	SPECULAR = FRONT_FACING ? 0.4 : 0.05;
	EMISSION = emission.rgb * light;
	if (hot.w > 0.0) {
		float d = length(mat3(MODEL_MATRIX) * (local - hot.xyz));
		float coal = lip * smoothstep(0.35, 0.8, mid + 0.25 * block) * (1.0 - smoothstep(2.0, 4.5, d));
		EMISSION += vec3(1.0, 0.27, 0.05) * coal * hot.w * 3.0;
	}
}

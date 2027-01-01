// The crowns of the trees and the shrubs: crossed cards of one leaf cluster (assets/art/foliage/leaf_clusters.png: oak, birch,
// pine, spruce; in leaf above, bare and frosted below), built by native/tools/models/blender/build_trees.py. The normals point out
// of the crown, so it takes the light as one round body and throws ragged, broken shadows. Broadleaves turn in autumn (a few of
// them stand golden all summer) and drop their leaves in winter; evergreens carry the snow. Same wind as the bark, plus a flutter.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;

#include "res://shaders/blast_wind.gdshaderinc"
global uniform vec4 weather_state;
#include "res://shaders/fog.gdshaderinc"

varying vec3 tint;
varying vec2 fog_xz;
varying float turned;      // 0 green .. 1 autumn
varying float bare;        // 1 once the leaves have fallen
varying float russet;
varying float up;
varying float snow;
varying float bloom;
varying float fresh;       // broadleaves come out in a lighter green

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	fog_xz = origin.xz;
	float phase = origin.x * 0.043 + origin.z * 0.061;
	float force = 1.0 + weather_state.w * 0.85;
	float gust = force * (sin(TIME * 0.9 + phase) * 0.6 + sin(TIME * 2.1 + phase * 1.7) * 0.25);
	float height = max(VERTEX.y, 0.0);
	vec3 offset = vec3(gust * 0.0045, 0.0, gust * 0.0025) * height * height;
	offset.xz += blast_wind(origin.xz) * 0.03 * height * height;
	float loose = 1.0 - fract(UV.y * 2.0);                       // the outer end of a branch moves most
	offset += vec3(sin(TIME * 2.7 + VERTEX.x * 2.1 + phase), sin(TIME * 3.3 + VERTEX.z * 1.7), cos(TIME * 2.3 + VERTEX.y * 1.9)) * 0.028 * loose * force;
	VERTEX += inverse(mat3(MODEL_MATRIX)) * offset;
	tint = INSTANCE_CUSTOM.rgb;
	float deciduous = INSTANCE_CUSTOM.a;                          // 0 evergreen, else .45 .. 1
	float own = fract(deciduous * 37.7);
	russet = own;
	turned = deciduous * max(leaf_season(origin.y, own), smoothstep(0.84, 0.87, deciduous) * (0.6 + 0.4 * own) * (1.0 - season_look.y * relief.z));
	// The leaves are down before the snow lies in the valleys, and the heights stand bare first.
	bare = step(0.05, deciduous) * step(0.46 + 0.26 * own, season_look.x * relief.z + 0.16 * rise01(origin.y));
	fresh = step(0.05, deciduous);
	snow = snow_line(origin.y, 0.0);
	bloom = season_look.y * relief.z * step(0.05, deciduous) * step(0.80, fract(own * 7.3)) * (1.0 - rise01(origin.y)) * (1.0 - bare);
	up = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz).y * 0.5 + 0.5;
}

void fragment() {
	vec2 uv = UV + vec2(0.0, 0.5 * bare);
	vec4 t = texture(atlas, uv);
	// Far mips average the gaps away or the leaves away; hold the cover steady.
	vec2 px = uv * vec2(textureSize(atlas, 0));
	float level = max(0.0, 0.5 * log2(max(dot(dFdx(px), dFdx(px)), dot(dFdy(px), dFdy(px)))));
	// A card seen edge-on is a streak, not a branch: let it go.
	vec3 plane = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	float facing = abs(dot(plane, VIEW));
	ALPHA = t.a * (1.0 + level * 0.22) * (1.0 - 0.30 * bare) * smoothstep(0.10, 0.48, facing);
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	float lum = dot(t.rgb, vec3(0.3, 0.59, 0.11));
	vec3 leaf = COLOR.rgb;
	float depth = dot(leaf, vec3(0.3, 0.59, 0.11));
	// The branches differ less from one another than the sunny top of the crown from its shaded foot: paper cut-outs otherwise.
	float even = mix(depth, 0.30, 0.38 * fresh);
	leaf *= even / max(depth, 0.02) * mix(0.70, 1.08, smoothstep(0.10, 0.90, up));
	depth = even * mix(0.70, 1.08, smoothstep(0.10, 0.90, up));
	vec3 autumn = mix(vec3(2.35, 1.42, 0.17), vec3(2.45, 0.98, 0.13), russet);
	leaf = mix(leaf, leaf * vec3(1.10, 1.28, 0.72), season_look.y * 0.6 * fresh);
	leaf = mix(leaf, autumn * depth, turned);
	leaf = mix(leaf, vec3(2.9, 2.25, 2.35) * max(depth, 0.45), bloom * 0.8);
	vec3 c = t.rgb * leaf * 1.75 * mix(vec3(1.0), tint * 2.0, 0.6);
	vec3 frost = mix(vec3(0.21, 0.17, 0.14), vec3(0.50, 0.51, 0.53), snow) * (0.04 + 0.95 * lum) * (0.22 + 0.72 * up);
	c = mix(c, frost, bare);
	float turned_up = abs((INV_VIEW_MATRIX * vec4(plane, 0.0)).y);     // it lies on the boughs that are level, and slides off the steep ones
	float load = snow * (1.0 - bare) * smoothstep(0.30, 1.25, up * 0.95 + lum * 0.75 - 0.10 + (turned_up - 0.5) * 0.25) * 0.86;
	c = mix(c, vec3(0.72, 0.75, 0.80) * (0.12 + 1.0 * lum), load);
	ALBEDO = c * (1.0 - fog_at(fog_xz));
	if (!FRONT_FACING) { NORMAL = -NORMAL; }                      // both sides of a card belong to the same round crown
	BACKLIGHT = ALBEDO * 0.45 * (1.0 - bare);
	ROUGHNESS = 0.82;
	SPECULAR = 0.18;
}

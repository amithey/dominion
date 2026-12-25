// A building going up (scripts/construction.gd). It stands at its full size from the first day; a level that climbs
// (cut_y, world metres) hides what is not built yet, its edge ragged like courses still being laid. New work is bare
// concrete and dark window openings; the facade is finished from the roof down (all that stands above finish_y).
// `surface` says what the original material was: 0 textured, 1 a district's vertex-coloured props, 2 scaffolding.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_tex : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform vec4 albedo : source_color = vec4(1.0);
uniform vec3 uv_scale = vec3(1.0);
uniform vec3 uv_offset = vec3(0.0);
uniform float roughness = 0.9;
uniform float metallic = 0.0;
uniform float normal_scale = 0.8;
uniform bool has_normal = false;
uniform bool vertex_tint = true;
uniform bool opening = false;      // glass and lit windows: an open hole until the facade is done
uniform bool late = false;         // the yard's planting, paint and furniture: not there until the finishing reaches it
uniform vec3 glow = vec3(0.0);
uniform int surface = 0;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float cut_y = -10000.0;
uniform float finish_y = 10000.0;
// A block of houses goes up house by house (construction.gd): a level of its own for each, in world metres.
uniform bool by_house = false;
uniform float house_cut[32];
uniform float house_finish[32];
#include "res://shaders/house.gdshaderinc"
varying flat float cut_here;
varying flat float finish_here;

varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	UV = UV * uv_scale.xy + uv_offset.xy;
	int h = by_house ? house_of(COLOR.a) : 0;
	cut_here = h > 0 ? house_cut[h] : cut_y;
	finish_here = h > 0 ? house_finish[h] : finish_y;
}

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void fragment() {
	float ragged = surface == 2 ? 0.0 : hash(floor(at.xz * 1.7)) * 0.42;
	if (at.y > cut_here - ragged) discard;
	if (late && at.y < finish_here) discard;
	vec3 done;
	if (surface == 0) {
		done = texture(albedo_tex, UV).rgb * albedo.rgb * (vertex_tint ? COLOR.rgb : vec3(1.0));
	} else {
		done = pow(COLOR.rgb, vec3(2.2)) * (0.86 + 0.24 * texture(noise_tex, at.xz * 0.35 + at.y * 0.17).r);
	}
	float skin = surface == 2 ? 1.0 : smoothstep(-0.12, 0.12, at.y - finish_here - ragged * 0.6);
	// Bare work: grey concrete, darker where it is freshest, with the joints of the shuttering.
	float grain = texture(noise_tex, at.xz * 0.21 + vec2(at.y * 0.33, at.y * 0.11)).r;
	float joint = smoothstep(0.045, 0.0, abs(fract(at.y / 1.15) - 0.5) * 1.15 - 0.0);
	float damp = 1.0 - 0.30 * smoothstep(1.4, 0.0, cut_here - at.y);
	vec3 bare = vec3(0.345, 0.330, 0.300) * (0.72 + 0.5 * grain) * damp * (1.0 - 0.35 * joint);
	if (opening) bare = vec3(0.022, 0.023, 0.025);
	if (!FRONT_FACING && surface != 2) {
		// Seen from above through the cut the inside of a wall reads as the floor being poured: one flat slab, lit from the sky.
		bare = vec3(0.30, 0.29, 0.265) * (0.8 + 0.35 * hash(floor(at.xz * 1.7)));
		done *= 0.55;
	}
	if (!FRONT_FACING && surface != 2) NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ALBEDO = mix(bare, done, skin);
	ROUGHNESS = mix(0.96, roughness * texture(rough_tex, UV).r, skin);
	METALLIC = metallic * skin;
	SPECULAR = 0.35;
	if (has_normal && FRONT_FACING) { NORMAL_MAP = texture(normal_tex, UV).rgb; NORMAL_MAP_DEPTH = normal_scale * skin; }
	EMISSION = glow * skin;
}

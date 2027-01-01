// Cloth and kit of the foot soldiers (people.gd). The pattern is printed on the cloth's own coordinates (UV, in metres), so it moves
// with the limbs. Mud climbs from the boots, sweat and dust dull the rest, snow settles on shoulders and packs.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://shaders/camo.gdshaderinc"
#include "res://shaders/roles.gdshaderinc"
global uniform float winter;
global uniform vec4 weather_state;
global uniform vec4 growing_season;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 cloth : source_color = vec3(0.3, 0.32, 0.2);
uniform vec3 soil : source_color = vec3(0.37, 0.31, 0.23);
uniform float printed = 1.0;            // how strongly the camouflage shows (webbing carries only a hint of it)
uniform float shine = 0.0;              // leather, polymer
varying float height;                   // metres above the man's feet
varying vec3 world_n;

void vertex() {
	int role = by_role ? role_of(CUSTOM0) : 0;
	worn_paint = role_paint[role];
	worn_kind = role_kind[role];
	worn_glow = role_glow[role];
	height = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y - MODEL_MATRIX[3].y;
	world_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 cuv = camo_uv(UV, 0.035);
	vec2 dx = dFdx(UV);
	vec2 dy = dFdy(UV);
	float a = textureGrad(noise_tex, cuv * 0.62 + vec2(0.17, 0.43), dx * 0.62, dy * 0.62).r;
	float b = textureGrad(noise_tex, cuv * 0.78 + vec2(0.61, 0.09), dx * 0.78, dy * 0.78).r;
	float crease = texture(noise_tex, UV * vec2(1.3, 2.6) + 0.3).r;
	vec3 own = by_role ? worn_paint.rgb : cloth;
	float own_shine = by_role ? worn_kind.y : shine;
	vec3 col = own;
	if (camo_kind > 0) col = mix(own, camo_mix(own, a, b, 0.006), by_role ? clamp(worn_kind.x, 0.0, 1.0) : printed);
	col *= COLOR.rgb;
	col *= mix(0.68, 1.18, smoothstep(0.3, 0.7, crease));
	float up = world_n.y;
	float dirt = (1.0 - smoothstep(0.12, 0.95, height + (crease - 0.5) * 0.9)) * 0.72 + 0.10;
	col = mix(col, soil * mix(0.5, 1.0, crease), dirt);
	float snow = max(winter * 0.5, weather_state.y * 0.8) * smoothstep(0.62, 0.92, up + (crease - 0.5) * 0.7) * smoothstep(0.7, 1.4, height);
	col = mix(col, vec3(0.62, 0.67, 0.74), snow * 0.8);
	float wet = growing_season.z * (1.0 - snow);
	col *= 1.0 - wet * 0.3;
	col *= mix(0.6, 1.0, smoothstep(-0.7, 0.2, up));
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.0);
	EMISSION = col * (rim * 0.14 + growing_season.w * (0.05 + rim * 0.5));        // cloth fuzz against the sky, and a man still stands out from dark ground
	ALBEDO = col;
	ROUGHNESS = mix(mix(0.95, 0.55, own_shine), 0.45, wet * 0.6);
	SPECULAR = mix(0.2, 0.4, own_shine);
	if (by_role && worn_kind.w > 1.5) {
		// Skin, hair, metal, wood and glass are plain materials.
		ALBEDO = worn_paint.rgb * COLOR.rgb;
		METALLIC = worn_kind.x;
		ROUGHNESS = worn_kind.y;
		SPECULAR = worn_kind.z;
		EMISSION = worn_paint.rgb * worn_glow;
	}
}

// The men of a squad beside its leader (squad_figures.gd): many figures in one draw. Every frame of their clips is kept in a texture,
// a row block a frame, and INSTANCE_CUSTOM says which two to blend (x, y, z) and how this man differs from the next (w).
// The cloth is that of soldier.gdshader; each role's colour and nature come from the palette, by the role's number (scripts/welded.gd) in UV2.x.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://shaders/camo.gdshaderinc"
global uniform float winter;
global uniform vec4 weather_state;
global uniform vec4 growing_season;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D places : filter_nearest, repeat_disable;
uniform sampler2D normals : filter_nearest, repeat_disable;
uniform int rows = 7;                   // of the textures, a frame
uniform vec3 soil : source_color = vec3(0.37, 0.31, 0.23);
uniform vec4 tone[24];                  // linear colour; w: 1 for skin
uniform vec4 nature[24];                // cloth (1) or not, how strongly the camouflage shows, shine or 1 - roughness, metal
varying float height;
varying vec3 world_n;
varying flat vec4 tint;
varying flat vec4 kind;

void vertex() {
	int i = int(UV2.y + 0.5);
	ivec2 a = ivec2(i % 1024, int(INSTANCE_CUSTOM.x + 0.5) * rows + i / 1024);
	ivec2 b = ivec2(a.x, int(INSTANCE_CUSTOM.y + 0.5) * rows + i / 1024);
	VERTEX = mix(texelFetch(places, a, 0).xyz, texelFetch(places, b, 0).xyz, INSTANCE_CUSTOM.z);
	NORMAL = normalize(mix(texelFetch(normals, a, 0).xyz, texelFetch(normals, b, 0).xyz, INSTANCE_CUSTOM.z) + vec3(0.0, 0.00001, 0.0));
	int part = int(UV2.x + 0.5);
	tint = tone[part];
	tint.rgb *= 1.0 + INSTANCE_CUSTOM.w * (tint.w > 0.5 ? 0.22 : 0.07);
	kind = nature[part];
	height = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y - MODEL_MATRIX[3].y;
	world_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 col = tint.rgb;
	if (kind.x < 0.5) {
		ALBEDO = col * COLOR.rgb;
		ROUGHNESS = 1.0 - kind.z;
		METALLIC = kind.w;
	} else {
		vec2 cuv = camo_uv(UV, 0.035);
		vec2 dx = dFdx(UV);
		vec2 dy = dFdy(UV);
		float a = textureGrad(noise_tex, cuv * 0.62 + vec2(0.17, 0.43), dx * 0.62, dy * 0.62).r;
		float b = textureGrad(noise_tex, cuv * 0.78 + vec2(0.61, 0.09), dx * 0.78, dy * 0.78).r;
		float crease = textureGrad(noise_tex, UV * vec2(1.3, 2.6) + 0.3, dx * vec2(1.3, 2.6), dy * vec2(1.3, 2.6)).r;
		if (camo_kind > 0 && kind.y > 0.0) col = mix(col, camo_mix(col, a, b, 0.006), kind.y);
		col *= COLOR.rgb;
		col *= mix(0.68, 1.18, smoothstep(0.3, 0.7, crease));
		float dirt = (1.0 - smoothstep(0.12, 0.95, height + (crease - 0.5) * 0.9)) * 0.72 + 0.10;
		col = mix(col, soil * mix(0.5, 1.0, crease), dirt);
		float snow = max(winter * 0.5, weather_state.y * 0.8) * smoothstep(0.62, 0.92, world_n.y + (crease - 0.5) * 0.7) * smoothstep(0.7, 1.4, height);
		col = mix(col, vec3(0.62, 0.67, 0.74), snow * 0.8);
		float wet = growing_season.z * (1.0 - snow);
		col *= 1.0 - wet * 0.3;
		col *= mix(0.6, 1.0, smoothstep(-0.7, 0.2, world_n.y));
		float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.0);
		EMISSION = col * (rim * 0.14 + growing_season.w * (0.05 + rim * 0.5));
		ALBEDO = col;
		ROUGHNESS = mix(mix(0.95, 0.55, kind.z), 0.45, wet * 0.6);
		SPECULAR = mix(0.2, 0.4, kind.z);
	}
}

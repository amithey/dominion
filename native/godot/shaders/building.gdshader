// The surfaces of the Blender-made buildings (scripts/building_models.gd): the tileable material of the part's role, its
// vertex colour, and on top of them the marks of weather and use (weathering.gdshaderinc).
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://shaders/weathering.gdshaderinc"

uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D texture_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D texture_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D texture_roughness : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 uv1_scale = vec3(1.0);
uniform float normal_scale = 0.0;
uniform float roughness = 0.9;
uniform float metallic = 0.0;

varying vec3 local;
varying vec3 facing;
varying flat float place;
varying flat float snow_here;

void vertex() {
	local = VERTEX;
	facing = NORMAL;
	place = fract(dot(NODE_POSITION_WORLD.xz, vec2(0.0731, 0.0417)));
	snow_here = snow_line(NODE_POSITION_WORLD.y, 0.0);
	UV = UV * uv1_scale.xy;
}

void fragment() {
	vec3 n = normalize(facing);
	vec3 c = texture(texture_albedo, UV).rgb * albedo.rgb * COLOR.rgb;
	float r = roughness * texture(texture_roughness, UV).r;
	float metal = metallic;
	float bump;
	weather(local, n, place, snow_here, c, r, metal, bump);
	if (bump != 0.0) {
		vec3 side = abs(n.x) > abs(n.z) ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
		NORMAL = normalize(NORMAL + (VIEW_MATRIX * MODEL_MATRIX * vec4(side, 0.0)).xyz * bump);
	}
	NORMAL_MAP = texture(texture_normal, UV).rgb;
	NORMAL_MAP_DEPTH = normal_scale;
	ALBEDO = c;
	ROUGHNESS = r;
	METALLIC = metal;
	SPECULAR = 0.4;
}

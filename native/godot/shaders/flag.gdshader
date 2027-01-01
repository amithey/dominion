// A flag: on a pole it flies in the wind, its folds running from the pole to the free end and growing on the way; in a calm it
// sags. A board or a hanging banner of the same colour (no motion in its vertices) stays still.
// UV2 = the middle of its edge on the pole (x, y); CUSTOM0 = z, kind + (length + 8) / 16, speed, heading it flies along.
shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://shaders/season.gdshaderinc"
uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D picture : source_color, filter_linear_mipmap, repeat_disable, hint_default_white;
uniform bool pictured = false;
global uniform vec4 weather_state;      // w: how hard the wind blows
varying float fold;
varying flat float flies;

void vertex() {
	float kind = floor(CUSTOM0.y + 0.001);
	flies = kind > 3.5 && kind < 4.5 ? 1.0 : 0.0;
	fold = 0.0;
	if (flies > 0.5) {
		float span = (CUSTOM0.y - kind) * 16.0 - 8.0;
		vec3 pole = vec3(UV2, CUSTOM0.x);
		vec3 along = vec3(sin(CUSTOM0.w), 0.0, cos(CUSTOM0.w));
		vec3 across = vec3(along.z, 0.0, -along.x);
		float s = clamp(dot(VERTEX - pole, along) / span, 0.0, 1.0);
		float place = fract(dot(NODE_POSITION_WORLD.xz, vec2(0.0731, 0.0417))) * 30.0;
		float wind = 0.45 + 0.40 * weather_state.w + 0.15 * sin(TIME * 0.6 + place);
		float t = TIME * (4.2 + 2.5 * weather_state.w) + place;
		float run = s * 7.0 + (VERTEX.y - pole.y) / span * 1.1;
		float push = s * (0.35 + 0.65 * s) * span * 0.15;
		float wave = sin(run - t) * 0.70 + sin(run * 1.9 - t * 1.37 + 1.3) * 0.30;
		float lean = cos(run - t) * 0.70 + cos(run * 1.9 - t * 1.37 + 1.3) * 0.57;
		VERTEX += across * wave * push;
		VERTEX -= along * s * s * span * (0.05 + 0.16 * (1.0 - wind));
		VERTEX.y -= s * s * span * 0.42 * (1.0 - wind) - sin(run * 0.8 - t * 0.8) * s * span * 0.02;
		NORMAL = normalize(across - along * lean * push * 7.0 / span);
		fold = wave * s;
	}
}

void fragment() {
	vec3 c = pictured && flies > 0.5 ? texture(picture, UV).rgb : albedo.rgb;
	ALBEDO = c * (0.86 + 0.14 * fold);
	ROUGHNESS = 0.9;
	SPECULAR = 0.15;
	BACKLIGHT = c * 0.25;
}

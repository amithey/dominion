// The plan of a building: a drawing in light of what will stand there. Used by the placement preview and over a site
// until the real walls reach that height (cut_y, world metres; the plan shows only what is above it).
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec4 ink : source_color = vec4(0.45, 0.85, 1.0, 1.0);
uniform float strength = 1.0;
uniform float cut_y = -10000.0;
uniform bool by_house = false;
uniform float house_cut[32];
#include "res://shaders/house.gdshaderinc"
varying flat float cut_here;

varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	int h = by_house ? house_of(COLOR.a) : 0;
	cut_here = h > 0 ? house_cut[h] : cut_y;
}

void fragment() {
	if (at.y < cut_here) discard;
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.0);
	float level = abs(fract(at.y) - 0.5) * 2.0;
	float line = smoothstep(1.0 - clamp(fwidth(at.y) * 3.0, 0.06, 0.6), 1.0, level) * (1.0 - smoothstep(0.25, 0.7, fwidth(at.y)));
	float sweep = smoothstep(0.93, 1.0, fract(at.y * 0.09 - TIME * 0.22));
	ALBEDO = ink.rgb * (0.75 + 0.5 * rim + 0.4 * line);
	ALPHA = clamp((0.13 + 0.42 * rim + 0.24 * line + 0.16 * sweep) * strength, 0.0, 0.85) * ink.a;
}

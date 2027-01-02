shader_type canvas_item;
render_mode unshaded, blend_disabled;
// What an eye that is weak in one colour loses is added to the colours it sees (colour_sight.gd).
uniform sampler2D screen : hint_screen_texture, filter_nearest, repeat_disable;
uniform int kind = 2;
void fragment() {
	vec3 c = pow(textureLod(screen, SCREEN_UV, 0.0).rgb, vec3(2.2));
	// (Vienot, Brettel and Mollon 1999; blue: a common linear fit)
	vec3 s = kind == 1 ? vec3(dot(c, vec3(0.1124, 0.8876, 0.0)), dot(c, vec3(0.1124, 0.8876, 0.0)), dot(c, vec3(0.0040, -0.0040, 1.0)))
		: kind == 2 ? vec3(dot(c, vec3(0.2925, 0.7075, 0.0)), dot(c, vec3(0.2925, 0.7075, 0.0)), dot(c, vec3(-0.0223, 0.0223, 1.0)))
		: vec3(dot(c, vec3(1.0, 0.1446, -0.1446)), dot(c, vec3(0.0, 0.8595, 0.1405)), dot(c, vec3(0.0, 0.8595, 0.1405)));
	vec3 lost = c - s;
	vec3 moved = kind == 3 ? vec3(0.7 * lost.b, 0.7 * lost.b, 0.0) + vec3(lost.r, lost.g, 0.0) : vec3(0.0, 0.7 * lost.r + lost.g, 0.7 * lost.r + lost.b);
	COLOR = vec4(pow(clamp(c + moved, 0.0, 1.0), vec3(1.0 / 2.2)), 1.0);
}

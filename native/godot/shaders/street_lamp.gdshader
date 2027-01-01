// A street lamp of the towns (town.gd): a dark iron post, and a pale head that burns when it is night (growing_season.w).
shader_type spatial;

global uniform vec4 growing_season;
uniform float lit = 1.0;   // 0: a power cut

void fragment() {
	vec3 paint = pow(COLOR.rgb, vec3(2.2));
	ALBEDO = paint;
	ROUGHNESS = 0.7;
	SPECULAR = 0.3;
	EMISSION = vec3(1.0, 0.74, 0.42) * step(0.4, paint.r) * growing_season.w * 3.2 * lit;
}

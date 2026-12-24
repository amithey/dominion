// Camouflage patterns shared by vehicles (vehicle.gdshader) and soldiers (soldier.gdshader). Colours and pattern per army:
// scripts/field_finish.gd. The two samples are read from the game's seamless noise by the caller, so the pattern is fixed to
// whatever coordinates the caller chose (the hull, or the cloth).
uniform int camo_kind = 0;              // 0 one colour, 1 woodland blotches, 2 brush-stroke bands, 3 digital, 4 winter/desert wash
uniform vec3 camo_b : source_color = vec3(0.1);
uniform vec3 camo_c : source_color = vec3(0.1);

vec3 camo_mix(vec3 ground, float a, float b, float soft) {
	float cover_b = smoothstep(0.535 - soft, 0.535 + soft, a);
	float cover_c = smoothstep(0.575 - soft, 0.575 + soft, b);
	return mix(mix(ground, camo_b, cover_b), camo_c, cover_c);
}
// Where to read the pattern: stretched along the hull for bands, in square cells for a digital print.
vec2 camo_uv(vec2 metres, float cell) {
	if (camo_kind == 2) return metres * vec2(0.42, 1.7);
	if (camo_kind == 3) return floor(metres / cell) * cell;
	return metres;
}

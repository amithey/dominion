// The pressure wave of an explosion runs through grass, crops and trees (scripts/blasts.gd sets the last four bursts):
// they are thrown flat away from it, swing back past upright and come to rest.
//   xy  where it burst (x, z in the world)     z  how far the wave has run, metres     w  its strength (0: none)
global uniform vec4 blast_a;
global uniform vec4 blast_b;
global uniform vec4 blast_c;
global uniform vec4 blast_d;

vec2 one_blast(vec2 at, vec4 b) {
	if (b.w <= 0.0) return vec2(0.0);
	vec2 way = at - b.xy;
	float d = length(way);
	float behind = b.z - d;
	if (behind <= 0.0) return vec2(0.0);
	float left = clamp(1.0 - d / (9.0 + 15.0 * b.w), 0.0, 1.0);
	return way / max(d, 0.3) * min(b.w, 2.5) * left * left * smoothstep(0.0, 2.0, behind) * exp(-behind * 0.035) * cos(behind * 0.13);
}

// How far, and which way, what stands at `at` is pushed: about 1 beside a shell burst.
vec2 blast_wind(vec2 at) {
	return one_blast(at, blast_a) + one_blast(at, blast_b) + one_blast(at, blast_c) + one_blast(at, blast_d);
}

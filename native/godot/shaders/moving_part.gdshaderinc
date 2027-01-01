// Parts that move on a standing building. Each vertex carries its pivot and its motion (tools/models/blender/bl_kit.py, moving()):
// UV2 = pivot x, y; CUSTOM0 = pivot z, kind + (reach + 8) / 16, speed in radians a second, heading of its axis.
// One mesh holds all of a building's moving parts, so a yard with twelve fans costs one draw call, and nothing is done by script.
vec3 about(vec3 v, vec3 axis, float angle) {
	float c = cos(angle);
	float s = sin(angle);
	return v * c + cross(axis, v) * s + axis * dot(axis, v) * (1.0 - c);
}

void move_part(inout vec3 vertex, inout vec3 normal, inout vec3 tangent, vec2 pivot_xy, vec4 way, float yard, float time) {
	float kind = floor(way.y + 0.001);
	if (kind < 1.0) return;
	float reach = (way.y - kind) * 16.0 - 8.0;
	vec3 pivot = vec3(pivot_xy, way.x);
	vec3 level = vec3(sin(way.w), 0.0, cos(way.w));
	float turn = way.z * (time + yard * 40.0);        // no two yards keep step
	float swing = (sin(turn - 0.88) + 0.77) * reach;   // (how the models were drawn is the start of the stroke)
	if (kind < 3.5) {
		vec3 axis = kind < 1.5 ? vec3(0.0, 1.0, 0.0) : level;
		float angle = kind < 2.5 ? turn : swing;
		vertex = pivot + about(vertex - pivot, axis, angle);
		normal = about(normal, axis, angle);
		tangent = about(tangent, axis, angle);
	} else if (kind > 4.5) {
		vertex += kind < 5.5 ? vec3(0.0, swing, 0.0) : level * swing;
	}
}

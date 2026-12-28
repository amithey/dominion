// Welded units (scripts/welded.gd): one surface carries every material of a unit, and each vertex says in CUSTOM0.x which it wears.
uniform bool by_role = false;
uniform vec4 role_paint[24] : source_color;     // the colour; vehicles keep their panel shade in alpha
uniform vec4 role_kind[24];                     // the finish, see welded.gd; w above 1: a plain material
uniform float role_glow[24];
varying flat vec4 worn_paint;
varying flat vec4 worn_kind;
varying flat float worn_glow;

// The row of the tables above a vertex wears. (Only vertex() itself may write a varying, so each shader fills the three.)
int role_of(vec4 mark) {
	return clamp(int(mark.x * 255.0 + 0.5), 0, 23);
}

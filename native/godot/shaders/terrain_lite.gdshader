// The land on the lower graphics levels: terrain_body.gdshaderinc with about half the texture reads.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#define LITE
#include "res://shaders/terrain_body.gdshaderinc"

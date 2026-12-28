// The same surface for the track pads, which run round their loop.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#define TRACKS
#include "res://shaders/vehicle_body.gdshaderinc"

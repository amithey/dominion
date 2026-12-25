// Vehicles, ships and aircraft: vehicle_body.gdshaderinc. It never moves a vertex, so the shadow pass can draw it with the
// engine's own shared material.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://shaders/vehicle_body.gdshaderinc"

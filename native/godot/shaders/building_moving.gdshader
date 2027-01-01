// The parts of a building that turn or swing (fans, radars, pumping units, crane trolleys): the same surfaces, in motion.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#define MOVING
#include "res://shaders/building_body.gdshaderinc"

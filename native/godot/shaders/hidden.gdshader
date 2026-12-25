// Takes one surface of a shared model out of sight without copying the mesh.
shader_type spatial;
render_mode unshaded, shadows_disabled;
void vertex() { VERTEX = vec3(0.0); }

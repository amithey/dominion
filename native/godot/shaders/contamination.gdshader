shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// Poisoned ground (wmd.gd: _dress) and ground burnt by a nuclear flash (nuclear_ops.gd: _char, `border` 0). Patches of settled ash or liquid agent, thick near the centre, torn at the
// edge, with a thin line where the danger ends so that the player still reads the exact border. COLOR.r is the
// distance from the centre, 0 to 1.
uniform vec3 tint : source_color = vec3(0.7, 0.75, 0.4);
uniform vec3 dirt : source_color = vec3(0.3, 0.3, 0.26);
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform float strength = 1.0;
uniform float border = 1.0;     // how strong the line is
uniform float solid = 0.18;     // how much there is between the patches
varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float d = COLOR.r;
	float n = texture(noise, at.xz * 0.021).r * 0.65 + texture(noise, at.zx * 0.083 + 0.37).r * 0.35;
	float cover = 1.0 - smoothstep(mix(0.6, 0.25, border), 1.0, d + (n - 0.5) * 0.9);
	float patches = smoothstep(0.36, 0.66, n);
	float edge = smoothstep(0.955, 0.985, d) * (1.0 - smoothstep(0.99, 1.0, d));
	float line = edge * (0.55 + 0.45 * step(0.5, fract(atan(at.x - MODEL_MATRIX[3].x, at.z - MODEL_MATRIX[3].z) * 14.0)));
	line *= border;
	ALBEDO = mix(mix(dirt, tint, mix(0.6, 0.12, border) * patches + 0.18), tint, line);
	ALPHA = clamp(cover * (solid + 0.48 * patches) * strength + line * 0.5, 0.0, 0.88) * mix(1.0 - COLOR.g, 1.0, border);
}

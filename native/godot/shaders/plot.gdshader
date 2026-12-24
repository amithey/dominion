// The marked-out edge of a building plot, on the ground: a dashed line in the plan's colour that turns solid as the work
// advances round it (UV.x runs once round the plot, UV.y across the band), and the arrow at the building's front.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec4 ink : source_color = vec4(0.45, 0.85, 1.0, 1.0);
uniform vec4 done_ink : source_color = vec4(0.96, 0.76, 0.30, 1.0);
instance uniform float progress = 0.0;

void fragment() {
	float edge = smoothstep(0.0, 0.25, UV.y) * smoothstep(1.0, 0.75, UV.y);
	float dash = UV.x < 0.0 ? 1.0 : step(fract(UV.x * 36.0), 0.62);
	float done = UV.x < 0.0 ? 0.0 : step(UV.x, progress);
	ALBEDO = mix(ink.rgb, done_ink.rgb, done);
	ALPHA = edge * mix(dash * 0.7, 0.95, done) * ink.a;
}

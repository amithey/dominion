// Fog of war (fog_of_war.gd), shared by everything that draws the land (the
// terrain, the sea, the trees and the grass) through global uniforms (project
// settings, shader_globals): one texel per 10 m cell, its alpha how dark the
// land is (0 watched now, 0.45 seen before, 0.82 never seen), over the
// rectangle fog_rect (origin x, origin z, width, depth). Off the map counts as
// never seen.
global uniform bool fog_on;
global uniform sampler2D fog_tex;
global uniform vec4 fog_rect;
global uniform float fog_lift;   // the world view (world_view.gd) lets the land's shape through
// Winter (ambience.gd): 0 most of the year, 1 in deep winter; snow settles on
// what faces the sky.
global uniform float winter;
#include "res://shaders/season.gdshaderinc"

vec3 snowy(vec3 c, float amount) {
	return mix(c, vec3(0.86, 0.89, 0.93), clamp(amount, 0.0, 1.0));
}

// The OpenGL renderer shades in sRGB and never decodes a texture; Vulkan shades in linear light. Meadow tones are worked out in
// linear light, so a texture is brought there first and the finished colour is taken part of the way back (matched by eye to Vulkan: a full
// return washes the fields out to near white).
vec3 tone_in(vec3 c) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return pow(c, vec3(2.2));
#else
	return c;
#endif
}
vec3 tone_out(vec3 c) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return pow(max(c, vec3(0.0)), vec3(0.74)) * 0.92;
#else
	return c;
#endif
}

float fog_at(vec2 p) {
	if (!fog_on) { return 0.0; }
	vec2 uv = (p - fog_rect.xy) / fog_rect.zw;
	if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) { return 0.82 * (1.0 - fog_lift); }
	return texture(fog_tex, uv).a * (1.0 - fog_lift);
}

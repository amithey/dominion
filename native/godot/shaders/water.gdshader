// Sea surface, from the screen and depth textures.
// - Gerstner swell moves the vertices; fine ripples perturb the normal.
// - Colour comes from how much water the view ray crosses: the seabed shows
//   through turquoise shallows and fades into deep blue offshore.
// - The scene behind the surface is refracted, the sky is reflected through
//   the regular specular path (Fresnel), and foam gathers along the shore.
shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;
uniform vec3 shallow_color : source_color = vec3(0.12, 0.40, 0.43);
uniform vec3 deep_color : source_color = vec3(0.012, 0.075, 0.13);
global uniform vec4 weather_state;
global uniform vec4 growing_season;
global uniform vec4 sky_glow;   // the colour of the lower sky, which the water gives back
uniform float river_half = 0.0;
uniform float tropical = .3;
uniform float clarity = 0.20;          // how quickly colour saturates with depth
uniform float swell = 0.32;            // wave height in metres
uniform float clock_s = 0.0;            // the waves' clock (weather.gd); sea_swell.gd floats the ships by it
uniform float foam_width = 0.52;

varying vec3 world_pos;
varying float crest;   // 0 in a trough .. 1 on a crest of the swell
uniform sampler2D lake_tex : filter_linear, repeat_disable;   // 1 over lakes (topography.gd)
uniform sampler2D depth_map : filter_linear, repeat_disable;  // 1 over land, lakes and shallows; 0 over open sea
uniform vec4 lake_rect = vec4(-320.0, -320.0, 640.0, 640.0);   // origin x, z and size of that grid
#include "res://shaders/territory.gdshaderinc"
#include "res://shaders/fog.gdshaderinc"

uniform sampler2D floor_map : filter_linear, repeat_disable;     // height of the ground
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;

// The depth buffer as clip-space z. OpenGL's runs -1 to 1: read as it is, every sea was "shallow" there and white with foam.
float screen_depth(float raw) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return raw * 2.0 - 1.0;
#else
	return raw;
#endif
}

// Seamless noise texture: hash noise was blocky at sea-scale coordinates.
float noise(vec2 p) { return texture(noise_tex, p).r; }
// Two ripple layers drifting in different directions.
float ripples(vec2 p, float t) {
	return noise(p * 0.011 + vec2(t * 0.006, t * 0.0025)) * 0.6
		+ noise(p * 0.029 - vec2(t * 0.004, t * 0.009)) * 0.4;
}

vec3 gerstner(vec2 p, vec2 dir, float wavelength, float steep, float t) {
	float k = 6.28318 / wavelength;
	float c = sqrt(9.8 / k);
	float f = k * (dot(normalize(dir), p) - c * t * 0.35);
	float a = steep / k;
	return vec3(normalize(dir).x * a * cos(f), a * sin(f), normalize(dir).y * a * cos(f));
}

// Match the meanders in map_generator.gd, keeping the open ocean independent.
vec2 channel(vec2 p) {
	if (river_half <= 0.) return vec2(0.);
	vec2 u = p/river_half;
	float north = abs(u.y+.28-sin(u.x*3.2)*.12);
	float south = abs(u.y-.34-sin(u.x*2.6+1.3)*.1);
	float along = north < south ? cos(u.x*3.2)*.384 : cos(u.x*2.6+1.3)*.26;
	float strength = (1.-smoothstep(.053,.097,min(north,south)))*(1.-smoothstep(.82,1.,abs(u.x)));
	return vec2(strength,along);
}

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 d = gerstner(w.xz, vec2(1.0, 0.35), 38.0, 0.16, clock_s)
		+ gerstner(w.xz, vec2(-0.4, 1.0), 23.0, 0.12, clock_s)
		+ gerstner(w.xz, vec2(0.7, -0.8), 13.0, 0.08, clock_s);
	// The waves die down over shallow ground and are flat over land and lakes, so
	// the sea never rises through low land as a sheet of surf (open sea is deep).
	vec2 luv = (w.xz - lake_rect.xy) / lake_rect.zw;
	float ground = (luv.x >= 0.0 && luv.y >= 0.0 && luv.x <= 1.0 && luv.y <= 1.0) ? textureLod(depth_map, luv, 0.0).r : 0.0;
	float calm = max(channel(w.xz).x*.93,smoothstep(0.0, 1.0, ground));
	VERTEX += d * (swell / 0.32) * (1.0 - calm);
	world_pos = w + d * (swell / 0.32) * (1.0 - calm);
	crest = clamp(d.y / 0.30 * 0.5 + 0.5, 0.0, 1.0) * (1.0 - calm);
}

void fragment() {
	// Ripple normal from the gradient of an animated noise field.
	vec2 luv = (world_pos.xz - lake_rect.xy) / lake_rect.zw;
	float lake = (luv.x >= 0.0 && luv.y >= 0.0 && luv.x <= 1.0 && luv.y <= 1.0) ? texture(lake_tex, luv).r : 0.0;
	vec2 stream = channel(world_pos.xz);
	vec2 downstream = normalize(vec2(1.,stream.y));
	float e = 0.72;
	float h0 = ripples(world_pos.xz, TIME);
	float hx = ripples(world_pos.xz + vec2(e, 0.0), TIME);
	float hz = ripples(world_pos.xz + vec2(0.0, e), TIME);
	// A third, fine layer of chop that fades with distance (it would only shimmer from far away).
	float near_chop = 1.0 - smoothstep(30.0, 140.0, length(VERTEX));
	vec2 q = world_pos.xz * 0.16 + vec2(TIME * 0.05, -TIME * 0.03);
	float c0 = noise(q);
	float cx = noise(q + vec2(0.012, 0.0));
	float cz = noise(q + vec2(0.0, 0.012));
	vec2 gradient = vec2(h0-hx,h0-hz)*.72 + vec2(c0-cx,c0-cz)*.83*near_chop;
	gradient *= (1.0-.63*lake)*mix(.48,1.0,near_chop);
	gradient *= 1.+weather_state.w*.45;
	float flow = 0.;
	if (stream.x>.01) {
		vec2 aligned = vec2(dot(world_pos.xz,downstream),dot(world_pos.xz,vec2(-downstream.y,downstream.x)));
		flow = noise((aligned-vec2(TIME*1.4,0.))*vec2(.015,.11));
		gradient = mix(gradient,gradient*.5+downstream*(flow-.5)*.17,stream.x);
	}
	vec3 wn = normalize(vec3(gradient.x,e,gradient.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);

	// How deep the water stands here, from the map of the ground itself. The scene's depth buffer cannot be trusted for this: with
	// edge smoothing on (High and Ultra) it came back empty on the renderer this was checked on, and no beach had any surf.
	float ground = textureLod(floor_map, (world_pos.xz - lake_rect.xy) / lake_rect.zw + 0.5 / vec2(textureSize(floor_map, 0)), 0.0).r;
	float inside = step(max(abs(luv.x - 0.5), abs(luv.y - 0.5)), 0.498);
	float depth = max(world_pos.y - mix(-30.0, ground, inside), 0.0);
	vec3 down = (INV_VIEW_MATRIX * vec4(normalize(VERTEX), 0.0)).xyz;
	float path = depth / max(-down.y, 0.12);

	// Refract the seabed, less so in very shallow water.
	vec2 offset = NORMAL.xy * 0.022 * clamp(depth * 0.5, 0.0, 1.0);
	float raw_off = screen_depth(texture(depth_tex, SCREEN_UV + offset).r);
	vec4 view_off = INV_PROJECTION_MATRIX * vec4((SCREEN_UV + offset) * 2.0 - 1.0, raw_off, 1.0);
	if (-view_off.z / view_off.w < -VERTEX.z || SCREEN_UV.x + offset.x > 0.998 || SCREEN_UV.y + offset.y > 0.998 || SCREEN_UV.x + offset.x < 0.002 || SCREEN_UV.y + offset.y < 0.002) offset = vec2(0.0); // don't refract things above water
	vec3 behind = textureLod(screen_tex, SCREEN_UV + offset, 0.0).rgb;

	float absorb = 1.0 - exp(-path * clarity);
	// World-space bathymetry keeps the shelf attached to the seabed as the
	// camera rotates. Fade the outer grid into open water before its cutoff.
	vec2 edge_distance = min(luv,1.0-luv)*lake_rect.zw;
	float offshore = 1.0-smoothstep(0.0,26.0,min(edge_distance.x,edge_distance.y));
	float bed = mix(texture(depth_map,luv).g*24.0,24.0,offshore);
	float shelf = smoothstep(.4,6.0,bed+(h0-.5)*1.3);
	vec3 lagoon = mix(shallow_color,vec3(.027,.40,.333),.38+.55*tropical);
	vec3 shelf_blue = mix(vec3(.013,.116,.159),vec3(.012,.218,.231),tropical);
	vec3 water = mix(lagoon,shelf_blue,shelf);
	water = mix(water,deep_color+vec3(.005,.027,.059),smoothstep(5.0,18.0,bed));
	water *= .93+.16*noise(world_pos.xz*.0027);
	float caustic = 1.0-smoothstep(.01,.09,abs(h0-.50));
	water += vec3(.044,.085,.065)*caustic*(1.0-shelf)*near_chop;
	vec3 seen = mix(behind * vec3(.62,.83,.82), water, absorb);
	float grazing = pow(1.0-clamp(dot(NORMAL,VIEW),0.0,1.0),4.0);
	seen = mix(seen,sky_glow.rgb,grazing*.64);
	// Light shining through the thin crest of a wave: a green-turquoise glow on the swell's tops, strongest in deep water.
	seen += vec3(0.02, 0.10, 0.10) * smoothstep(0.55, 1.0, crest) * smoothstep(1.0, 6.0, depth) * (1.0 - smoothstep(35.0, 110.0, length(VERTEX)));   // near only: from afar the swell would draw stripes

	// Territorial waters: the owner's border line along the hex edges and a
	// soft band of colour inside it, as on land (the territory view washes more).
	seen = mix(seen,vec3(.035,.145,.132)+vec3(.043,.084,.058)*flow,stream.x*.54);
	seen *= 1.-weather_state.x*.18;
	if (show_borders || show_territory) {
		float near;
		vec4 own = hex_territory(world_pos.xz, near);
		if (own.a > 0.0) {
			float line = 1.0 - smoothstep(0.35, 1.3, near);
			float band = 1.0 - smoothstep(1.3, 6.0, near);
			seen = mix(seen, own.rgb * 0.55, show_territory ? 0.28 : band * 0.3);
			seen = mix(seen, own.rgb, line * 0.8);
		}
	}

	// Lakes are still water: darker and clearer, and no surf at their shores.
	float lake_depth = smoothstep(0.0, 3.2, depth);
	vec3 lake_water = mix(vec3(0.15, 0.48, 0.47), vec3(0.02, 0.14, 0.25), lake_depth);
	float see_bed = (1.0 - smoothstep(0.0, 1.4, depth)) * 0.4;
	seen = mix(seen, mix(lake_water, behind * vec3(0.95, 1.08, 1.02), see_bed), lake * 0.8);

	// Still water freezes in a cold winter, from the banks inward, and the snow drifts over it.
	float freeze = snow_line(world_pos.y,0.);
	if (freeze > .01) {
		// (the lake mask stops a little short of the bank)
		vec2 reach = vec2(4.5)/lake_rect.zw;
		freeze *= max(lake,max(max(texture(lake_tex,luv+vec2(reach.x,0.)).r,texture(lake_tex,luv-vec2(reach.x,0.)).r),max(texture(lake_tex,luv+vec2(0.,reach.y)).r,texture(lake_tex,luv-vec2(0.,reach.y)).r)));
	}
	float ice = 0.;
	if (freeze > .01) {
		float floes = noise(world_pos.xz*.043);
		ice = smoothstep(.0,.22,freeze*1.5-.55*smoothstep(.0,3.2,depth)-.35*floes);
		float crack = 1.-smoothstep(.0,.022,abs(noise(world_pos.xz*.021+3.7)-.5));
		vec3 sheet = mix(vec3(.30,.42,.48),vec3(.66,.72,.78),smoothstep(.36,.62,noise(world_pos.xz*.031+.3)+.25*freeze));
		sheet = mix(sheet,vec3(.20,.31,.37),crack*.55);
		NORMAL = normalize(mix(NORMAL,(VIEW_MATRIX*vec4(0.,1.,0.,0.)).xyz,ice));
		seen = mix(seen,sheet*.55,ice);
	}

	// Surf. Each swell comes in as a line of foam that runs up the slope, breaks and leaves lace behind it; the lines follow the depth,
	// so they bend round every bay. Between them the last wave drains back off the sand.
	float lace = noise(world_pos.xz * 0.05 + vec2(TIME * 0.01, 0.0));
	float net = 1.0 - smoothstep(0.02, 0.17, abs(noise(world_pos.xz * 0.117 + gradient * 0.6 + vec2(TIME * 0.006, -TIME * 0.004)) - 0.5));
	float surf_zone = (1.0 - smoothstep(0.9, 3.6, depth)) * (1.0 - lake);
	float stagger = noise(world_pos.xz * 0.0085) * 2.6 + h0 * 0.35;            // the waves do not all arrive at once along the beach
	float roll = fract(depth * 0.52 + TIME * 0.115 + stagger);                 // 0 at the front of a wave .. 1 just ahead of the next
	float front = smoothstep(0.66, 0.94, 1.0 - roll) * smoothstep(0.0, 0.03, roll) * (0.35 + 0.65 * smoothstep(0.34, 0.56, lace));
	float trail = (1.0 - smoothstep(0.0, 0.62, roll)) * net * 0.62;
	float foam = surf_zone * (front * 0.95 + trail) * smoothstep(0.03, 0.16, depth);
	// The edge of the water itself: a thin line that creeps up and down, and on a lake no more than a glint.
	float creep = 0.17 + 0.09 * sin(TIME * 0.72 + stagger * 6.28318);
	float edge_line = 1.0 - smoothstep(creep * 0.45, creep * foam_width * 4.5, depth);
	foam = max(foam, edge_line * mix(0.30 + 0.55 * net, 0.10, lake));

	// Whitecaps: the wind tears short streaks off the steepest crests, across the run of the swell, and they fall apart into lace.
	vec2 run = vec2(0.944, 0.330);
	vec2 along_wave = vec2(dot(world_pos.xz, run) - TIME * 1.1, dot(world_pos.xz, vec2(-run.y, run.x)));
	float streak = noise(along_wave * vec2(0.15, 0.040)) * 0.62 + noise(along_wave * vec2(0.27, 0.083) + 0.4) * 0.38;
	float gusty = smoothstep(0.50, 0.72, noise(world_pos.xz * 0.0061 + vec2(TIME * 0.0011, 0.3)));      // the wind raises them in places, not in rows
	float caps = smoothstep(0.765 - weather_state.w * 0.11, 0.88, streak + (crest - 0.62) * 0.30) * mix(0.35, 1.0, gusty);
	caps *= (0.35 + 0.65 * net) * smoothstep(3.5, 8.0, depth) * (1.0 - lake);
	caps *= 1.0 - smoothstep(45.0, 140.0, length(VERTEX));                      // far away they would only shimmer
	foam = clamp(max(foam, caps * (0.36 + weather_state.w * 0.30)), 0.0, 1.0);
	foam *= 1.-ice;
	foam = max(foam,stream.x*smoothstep(.67,.89,flow)*(1.-shelf)*.65);

	float fog = fog_at(world_pos.xz);   // fog of war
	ALBEDO = vec3(0.92, 0.95, 0.95) * foam * (1.0 - fog);
	EMISSION = seen * (1.-growing_season.w*.72) * (1.0 - foam) * (1.0 - fog);
	ROUGHNESS = mix(mix(.18-.06*near_chop,.42,ice), .65, foam);
	METALLIC = 0.0;
	SPECULAR = 0.35 * (1.0 - fog);
	ALPHA = 1.0;
}

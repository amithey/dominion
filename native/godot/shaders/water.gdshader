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

	// Vertical water depth below this pixel, from the scene depth buffer.
	float raw = screen_depth(texture(depth_tex, SCREEN_UV).r);
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0);
	view.xyz /= view.w;
	vec3 floor_world = (INV_VIEW_MATRIX * vec4(view.xyz, 1.0)).xyz;
	float depth = max(world_pos.y - floor_world.y, 0.0);
	float path = max(length(view.xyz) - length(VERTEX), 0.0);

	// Refract the seabed, less so in very shallow water.
	vec2 offset = NORMAL.xy * 0.022 * clamp(depth * 0.5, 0.0, 1.0);
	float raw_off = screen_depth(texture(depth_tex, SCREEN_UV + offset).r);
	vec4 view_off = INV_PROJECTION_MATRIX * vec4((SCREEN_UV + offset) * 2.0 - 1.0, raw_off, 1.0);
	if (-view_off.z / view_off.w < -VERTEX.z) offset = vec2(0.0); // don't refract things above water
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

	// Shore foam: a thin broken line at the waterline with lacy streaks behind it.
	float band = 1.0 - smoothstep(0.0, foam_width * mix(1.0, 0.35, lake), depth);
	float lace = noise(world_pos.xz * 0.05 + vec2(TIME * 0.01, 0.0));
	float wash = .34+.14*sin(TIME*1.85+h0*7.0)+.12*(lace-.5);
	float breaker = 1.0-smoothstep(.025,.16,abs(depth-wash));
	float foam = smoothstep(.39,.72,lace+band*.41)*band + breaker*.53*(1.0-lake);
	// Broken surf, not a solid white outline drawn around every coastline.
	float breakup = mix(0.25, 1.0, smoothstep(0.38, 0.65, lace));
	foam = clamp(foam + pow(band, 6.0) * 0.25, 0.0, 1.0) * breakup * mix(0.78, 0.3, lake);

	// Whitecaps: sparse broken foam on the highest crests of open water only.
	float cap_noise = noise(world_pos.xz * 0.09 + vec2(TIME * 0.02, TIME * 0.011));
	float cap_patch = smoothstep(0.58, 0.8, noise(world_pos.xz * 0.013 + 7.3));   // the wind raises them in places, not in rows
	float caps = smoothstep(0.88, 1.0, crest + (cap_noise - 0.5) * 0.7) * cap_patch * smoothstep(3.0, 9.0, depth) * (1.0 - lake);
	caps *= 1.0 - smoothstep(60.0, 220.0, length(VERTEX));   // far away they would only draw stripes
	foam = max(foam, caps * (.5+weather_state.w*.22));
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

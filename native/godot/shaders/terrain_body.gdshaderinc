// Terrain surface for maps exported from the browser game.
// Ground materials (tall grass rendered in Blender, the rest CC0 photographs from ambientCG) are blended by height, slope and
// large-scale noise: wet sand at the waterline, grass, patches of worn dirt,
// and rock on steep ground. Each is sampled at two scales, steep rock is
// projected from the side (triplanar), and layers with no weight are skipped,
// so most of the screen (plain grass) costs four texture reads.
// Noise comes from a seamless texture: per-pixel hash noise was both the
// single most expensive part of the frame and blocky at map-scale coordinates.
// LITE (terrain_lite.gdshader, the lower graphics levels) leaves out what costs many texture reads and shows least:
// the swells, the second grass normal, sand ripples, spring flowers and the lips of the ruts.
uniform sampler2D grass_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D dirt_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D tracks_tex : filter_linear, repeat_disable;
uniform vec4 tracks_rect = vec4(-320.0, -320.0, 640.0, 640.0);
uniform sampler2D sand_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float tile = 0.16;          // repeats per metre, near scale
uniform float far_tile = 0.031;     // second, coarser scale that hides repetition
uniform float sea_level = 0.0;
uniform float cloud_shadow = 0.3;  // how dark drifting cloud shadows get
// Territory (territory.gd): the land is the districts' hex grid. One texel per
// hex: the owner's colour in RGB and the tint strength in A (0 = unclaimed),
// stored by row (r) and offset column. Borders between owners are always
// drawn along the hex edges, each nation's colour on its own side; the
// territory view (show_territory) also washes the land and hatches contested
// hexes in gold.
#include "res://shaders/territory.gdshaderinc"
#include "res://shaders/fog.gdshaderinc"
// Buildable ground (buildable.gd). The map's heights, so slopes can be measured
// over a district's width: ground too steep to build on is bare grey rock.
uniform sampler2D height_tex : filter_linear, repeat_disable;
uniform vec4 height_grid = vec4(0.0, 0.0, 1.0, 0.0);   // origin x, origin z, step, size (0: none)
// While a district is being placed, one texel per hex (the territory layout):
// G = it can go here, R = the land forbids it, B = something else does.
uniform bool show_build = false;
uniform sampler2D build_tex : filter_nearest, repeat_disable;

varying vec3 world_pos;
varying vec3 world_normal;
varying vec4 weights;               // grass, dirt, sand, rock
varying float macro;
varying vec3 ecology;
global uniform vec4 growing_season;

float noise(vec2 p) { return textureLod(noise_tex, p, 0.0).r; }
float map_height(vec2 p) {
	return textureLod(height_tex, ((p - height_grid.xy) / height_grid.z + 0.5) / height_grid.w, 0.0).r;
}



uniform sampler2D rut_tex : filter_linear, repeat_disable;
uniform vec2 rut_origin = vec2(100000.);
float rut(vec2 point) {
	vec2 uv = (point-rut_origin)/160.;
	if (any(lessThan(uv,vec2(0.))) || any(greaterThan(uv,vec2(1.)))) return 0.;
	return textureLod(rut_tex,uv,0.).r;
}
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	// The grid is 2.5 m, finer than every feature below, so the weights are
	// computed per vertex and interpolated.
	vec2 p = world_pos.xz;
	float h = world_pos.y - sea_level;
	float slope = 1.0 - world_normal.y;
	ecology = COLOR.rgb;
	macro = noise(p * 0.0035);
	float detail = noise(p * 0.021 + 0.31);
	float sand = 1.0 - smoothstep(0.45, 1.5, h + (detail - 0.5) * 1.6);
	float rock = smoothstep(0.16, 0.34, slope + (macro - 0.5) * 0.14);
	float dirt = smoothstep(0.6, 0.76, noise(p * 0.0045 + 0.57) * 0.65 + noise(p * 0.017 + 0.21) * 0.35) * 0.75;
	dirt = max(dirt, smoothstep(0.08, 0.16, slope) * 0.6);
	// Rise across a district's width (16 m), the same measure the building
	// rules use (more than 6 m across a hex is too steep): such ground reads
	// as a rocky hillside, not as meadow you could build a town on.
	if (height_grid.w > 0.0) {
		float gx = map_height(p + vec2(8.0, 0.0)) - map_height(p - vec2(8.0, 0.0));
		float gz = map_height(p + vec2(0.0, 8.0)) - map_height(p - vec2(0.0, 8.0));
		float broad = length(vec2(gx, gz)) / 16.0;
		rock = max(rock, smoothstep(0.22, 0.32, broad + (detail - 0.5) * 0.05) * 0.95);
	}
	rock *= 1.0 - sand * 0.7;
	float parched = smoothstep(.62,.93,ecology.r);
	sand = max(sand,parched*(.6+.36*detail)*(1.0-rock));
	dirt = max(dirt,ecology.g*.62 + parched*.45);
	dirt *= (1.0 - rock) * (1.0 - sand);
	weights = vec4(max(0.0, 1.0 - sand - rock - dirt), dirt, sand, rock);
}

// How much of the fine, near texture shows: all of it close up, none from
// far away (the 6 m repeat of the photo turns into a speckle of dots from high
// above; the coarse scale alone reads as smooth meadow).
vec3 two_scale(sampler2D t, vec2 p, float near_detail) {
	vec3 coarse = texture(t, p * far_tile, 1.5 * (1.0 - near_detail)).rgb;
	if (near_detail < 0.01) return coarse;
	return mix(coarse, mix(texture(t, p * tile).rgb, coarse, 0.35), near_detail);
}
vec3 two_scale_normal(sampler2D t, vec2 p, float near_detail) {
#ifdef LITE
	if (near_detail < 0.01) return vec3(0.0, 0.0, 1.0);
	return mix(vec3(0.5, 0.5, 1.0), texture(t, p * tile).rgb, 0.025 + 0.4 * near_detail) * 2.0 - 1.0;
#endif
	vec3 coarse = texture(t, p * far_tile, 1.5 * (1.0 - near_detail)).rgb;
	vec3 n = near_detail < 0.01 ? coarse : mix(coarse, mix(texture(t, p * tile).rgb, coarse, 0.35), near_detail);
	return mix(vec3(0.5, 0.5, 1.0), n, 0.025 + 0.65 * near_detail) * 2.0 - 1.0;
}
// Tangent-space normal -> world, for a surface whose texture axes are u and v.
vec3 to_world(vec3 n_ts, vec3 n, vec3 u, vec3 v) {
	vec3 t = normalize(u - n * dot(u, n));
	vec3 b = normalize(v - n * dot(v, n));
	return t * n_ts.x + b * n_ts.y + n * n_ts.z;
}

void fragment() {
	vec2 p = world_pos.xz;
	float nd = 1.0 - smoothstep(35.0, 115.0, length(VERTEX));
	vec3 n = normalize(world_normal);
	// Keep drainage boundaries irregular even where the mesh is coarse.
	float moisture = 1.0-ecology.r;
	float edge = texture(noise_tex,p*.028).r-.5;
	float brush = texture(noise_tex,p*.005+vec2(.13,.36)).r;
	vec4 w = max(weights + (weights*(1.0-weights))*vec4(-1.0,.9,1.1,1.5)*edge,vec4(0));
	w /= max(dot(w,vec4(1.0)),.001);
	vec3 albedo = vec3(0.0);
	vec3 wn = vec3(0.0);
	float grass_light = 0.0;
	const vec3 X = vec3(1, 0, 0);
	const vec3 Z = vec3(0, 0, 1);
	if (w.x > 0.01) {
		// Waist-high grass lying in swathes: once at its own size (10 m a tile) and once much larger and turned, so that no tile
		// shows and the field still looks combed by the wind from high above.
		vec2 broad_uv = vec2(p.x * .8 - p.y * .6, p.x * .6 + p.y * .8) * .017;
		float own = mix(.45, 1., nd);
		vec3 blades = tone_in(texture(grass_albedo, p * .1).rgb);
		vec3 swathe = tone_in(texture(grass_albedo, broad_uv, .6).rgb);
		blades = mix(vec3(.107, .092, .042), blades, own) * (.40 + .60 * swathe / vec3(.107, .092, .042));
		vec3 bn = texture(grass_normal, p * .1).xyz * 2. - 1.;
#ifdef LITE
		vec3 sn = vec3(0., 0., 1.);
#else
		vec3 sn = texture(grass_normal, broad_uv, .6).xyz * 2. - 1.;
		sn.xy = vec2(sn.x * .8 + sn.y * .6, -sn.x * .6 + sn.y * .8);
#endif
		albedo += blades * w.x;
		grass_light = dot(blades, vec3(.24,.66,.10));
		wn += to_world(normalize(vec3(bn.xy * .75 * own + sn.xy * .5, 1.)), n, X, Z) * w.x;
	}
	if (w.y > 0.01) { albedo += two_scale(dirt_albedo, p, nd) * w.y; wn += to_world(two_scale_normal(dirt_normal, p, nd), n, X, Z) * w.y; }
	if (w.z > 0.01) { albedo += two_scale(sand_albedo, p, nd) * w.z; wn += to_world(two_scale_normal(sand_normal, p, nd), n, X, Z) * w.z; }
	if (w.w > 0.01) {
		// Rock is projected from the side on steep ground so it does not smear.
		vec3 blend = pow(abs(n), vec3(4.0));
		blend /= (blend.x + blend.y + blend.z);
		vec3 rock = two_scale(rock_albedo, world_pos.zy, nd) * blend.x + two_scale(rock_albedo, p, nd) * blend.y + two_scale(rock_albedo, world_pos.xy, nd) * blend.z;
		vec3 rn = to_world(two_scale_normal(rock_normal, world_pos.zy, nd), n, Z, vec3(0, 1, 0)) * blend.x
			+ to_world(two_scale_normal(rock_normal, p, nd), n, X, Z) * blend.y
			+ to_world(two_scale_normal(rock_normal, world_pos.xy, nd), n, X, vec3(0, 1, 0)) * blend.z;
		// The photograph is darkened by its own shading, so it is lifted and drawn toward grey granite and warm limestone in turn.
		float grain = dot(rock, vec3(.3,.59,.11));
		vec3 stone = mix(rock, vec3(grain), .35) * mix(vec3(1.62,1.70,1.80),vec3(2.20,1.90,1.55),smoothstep(.30,.70,brush));
		stone = pow(stone, vec3(1.08)) * 1.32;
		// Beds of rock: bands of uneven thickness that dip and break, each with its own shade, seen on the walls and not on the ledges.
		float wall = smoothstep(.10,.34,1.0-n.y);
		float dip = world_pos.y + dot(p,vec2(.10,-.07)) + edge*2.6;
		float bed = texture(noise_tex,vec2(dip*.021,macro*.11)).r;
		float seam = abs(texture(noise_tex,vec2(dip*.060,.37+macro*.13)).r-.5);
		stone *= mix(1.0, .70+.62*smoothstep(.34,.66,bed), wall);
		stone *= 1.0-.34*wall*(1.0-smoothstep(.012,.05,seam));
		// Gullies and cracks run down the walls; loose, paler scree lies where they ease off.
		vec2 face = abs(n.x)>abs(n.z) ? world_pos.zy : world_pos.xy;
		face += vec2(edge*5.0+brush*9.0, 0.);
		float crack = abs(texture(noise_tex,face*vec2(.031,.011)).r-.5);
		float broken = smoothstep(.40,.60,texture(noise_tex,world_pos.xz*.017+world_pos.y*.02).r);      // (whole walls between the gullied ones)
		stone *= 1.0-(.12+.30*broken)*wall*(1.0-smoothstep(.01,.075,crack));
		float scree = (1.0-wall)*smoothstep(.42,.62,texture(noise_tex,p*.043).r);
		stone = mix(stone, vec3(.235,.215,.185)*(.55+3.2*grain), scree*.6);
#ifndef LITE
		float crack_by = abs(texture(noise_tex,(face+vec2(.9,0.))*vec2(.031,.011)).r-.5);
		vec3 sideways = abs(n.x)>abs(n.z) ? Z : X;
		rn = normalize(rn) - sideways*clamp((crack_by-crack)*8.0,-.6,.6)*wall*(.35+.65*broken) + vec3(0.,(bed-.5)*1.1*wall,0.);
#endif
		albedo += stone * w.w;
		wn += rn * w.w;
	}

	// Large-scale colour variation: meadows are never one flat green.
	// Pull distant grass toward a broad meadow tone instead of magnifying
	// photographic flecks with sharpening. Close-up ground keeps its detail.
	// Bare earth and worn ground: warmer and lighter than the grey photograph, so a hillside reads as
	// dry soil between the grass and the stone and never as a dark smear.
	albedo = mix(albedo, albedo * vec3(1.5, 1.32, 1.08), w.y * 0.85);
	// Large fields keep their colour from tactical to strategic distance.
	float north = clamp(-n.z*2.6,-1.,1.);
	float damp = clamp(1.-ecology.r*1.25+(ecology.b-.5)*2.4,0.,1.);
	float arid = smoothstep(.12,.78,ecology.r+edge*.15+(brush-.5)*.36+meadow_season(world_pos.y,north,damp));
	float lightness = dot(albedo,vec3(.24,.66,.10));
	// Olive in the damp hollows, straw on the open ground, and the tips of the stalks always yellower than their feet.
	vec3 meadow = mix(vec3(.088,.097,.026),vec3(.292,.198,.043),arid);
	// (from the grass alone: with the stone or sand beside it in the sum, every edge of a meadow burned yellow)
	float stalk = pow(clamp(grass_light*10.5,0.,2.6),1.35);
	// Spring's young grass, and the red-brown of the dying year on the heights first.
	meadow = mix(meadow,vec3(.080,.128,.024),season_look.y*(.30+.35*damp)*(1.-.6*relief.w));
	float rust = leaf_season(world_pos.y,brush)*smoothstep(.30,.72,brush+edge*.4);
	meadow = mix(meadow,vec3(.205,.112,.036),rust*.55);
	meadow = mix(meadow*vec3(.74,.92,1.),meadow*vec3(1.12,1.04,.9),smoothstep(.5,1.5,stalk));
	albedo = mix(albedo,tone_out(meadow*(.16+.80*stalk)),step(.01,w.x)*w.x);
#ifndef LITE
	// Wild flowers in drifts through the damp meadows of spring.
	if (season_look.y > .05 && nd > .02) {
		float bed = smoothstep(.50,.66,texture(noise_tex,p*.019+vec2(.44,.09)).r+.12*damp);
		vec2 cell = floor(p*3.2);
		vec3 dice = fract(sin(vec3(dot(cell,vec2(127.1,311.7)),dot(cell,vec2(269.5,183.3)),dot(cell,vec2(419.2,371.9))))*43758.5453);
		float head = 1.-smoothstep(.10,.24,length(fract(p*3.2)-.25-.5*dice.xy));
		vec3 petal = dice.z<.45 ? vec3(.80,.60,.06) : (dice.z<.78 ? vec3(.80,.78,.72) : vec3(.40,.14,.46));
		albedo = mix(albedo,petal,head*step(.52,dice.x)*bed*w.x*season_look.y*nd*(1.-relief.w*.7));
	}
#endif
	// A northern beach is pale and grey-gold; the desert's sand is warm.
	albedo *= mix(vec3(1),mix(vec3(1.10,1.0,.86),vec3(1.42,1.08,.72),smoothstep(.45,.85,relief.w)),w.z);
	albedo *= mix(.80,1.10,smoothstep(.15,.83,macro*.58+brush*.42));
#ifndef LITE
	// Wind ripples on dry sand, and long low drifts under them.
	float dry_sand = w.z*smoothstep(1.1,2.6,world_pos.y-sea_level);
	if (dry_sand > .02) {
		float warp = texture(noise_tex,p*.031).r*7.+brush*9.;
		float near_sand = 1.-smoothstep(40.,130.,length(VERTEX));
		vec2 wind = vec2(.86,.51);
		float fine = cos(dot(p,wind)*8.6+warp*2.2);
		float drift = cos(dot(p,wind.yx*vec2(1.,-1.))*.62+warp*1.3);
		wn += vec3(wind.x,0.,wind.y)*(fine*.17*near_sand)*dry_sand + vec3(wind.y,0.,-wind.x)*drift*.12*dry_sand;
		albedo *= 1.+(.05*fine*near_sand+.05*drift)*dry_sand;
	}
#endif
	float litter = smoothstep(.06,.95,ecology.g+edge*.21)*(1.0-w.z);
	albedo *= mix(vec3(1),vec3(.59,.52,.42),litter);
	albedo *= 1.0-.21*smoothstep(.51,.84,ecology.b);
	albedo *= mix(vec3(1),vec3(.85,1.04,.93),moisture*w.x);

	{
		vec2 tuv = (p - tracks_rect.xy) / tracks_rect.zw;
		float tr = (tuv.x >= 0.0 && tuv.y >= 0.0 && tuv.x <= 1.0 && tuv.y <= 1.0) ? texture(tracks_tex, tuv).r : 0.0;
		// Two wheel ruts, a grassy crown between them and trodden verges (tracks.gd, lines(): distance from the middle).
		float ragged = texture(noise_tex, p * 0.21).r - 0.5;
		float off = (1.0 - tr) * 3.6 + ragged * 0.55;
		float on = step(0.004, tr) * step(sea_level + 0.5, world_pos.y);
		float verge = (1.0 - smoothstep(1.5, 2.9, off)) * on;
		float wheel = (1.0 - smoothstep(0.24, 0.52, abs(off - 0.95))) * on;
		vec3 earth = mix(vec3(0.215, 0.158, 0.098), vec3(0.36, 0.275, 0.175), noise(p * 0.05)) * (0.72 + 2.2 * texture(dirt_albedo, p * 0.23).g);
		earth = mix(earth, albedo * 0.8, w.z * 0.6);
		albedo = mix(albedo, earth, verge * (0.42 + 0.22 * ragged));
		albedo = mix(albedo, earth * 0.52, wheel * 0.9);
		wn = mix(wn, n, max(wheel, verge * 0.4) * 0.8);
	}

	// Shadows of drifting clouds: large soft patches crossing the land slowly.
	float cloud = noise(p * 0.0016 + vec2(TIME * 0.0009, TIME * 0.0004));
	albedo *= 1.0 - cloud_shadow * smoothstep(0.5, 0.68, cloud);

	// Wet band just above the water and a darker, smoother seabed below it.
	float h = world_pos.y - sea_level;
	float wet = 1.0 - smoothstep(.04,.51,h + edge*.17);
	float lip = (1.0-smoothstep(.45,1.28,h))*w.z;
	albedo = mix(albedo,mix(vec3(.50,.43,.315),vec3(.60,.445,.251),smoothstep(.45,.85,relief.w))*(.38+1.55*lightness+edge*.19),lip*.71);
	albedo *= mix(1.0, 0.52, wet);
	// Winter: snow on flat ground above the shore, patchy at first, then whole. It lies under the territory
	// and building overlays below, so the borders and the verdicts stay readable in snow.
	float snow = snow_line(world_pos.y,north);
	if (snow > 0.0) {
		float flat_ground = smoothstep(0.80, 0.95, n.y);
		float patch = texture(noise_tex, p * 0.035).r;
		// Not a white sheet: frost-bitten ground first (dead grass, cooler and duller), then patches of snow that
		// keep the ground's own light and shade showing through, so relief, tracks and the territory stay readable.
		float luma = dot(albedo, vec3(0.3, 0.59, 0.11));
		albedo = mix(albedo, vec3(luma) * vec3(1.0, 0.98, 0.94) + vec3(0.03, 0.025, 0.02), snow * 0.4);
		// Deep winter lies white and whole, and only the tips of the grass, the ruts and the steep ground show through it.
		// Where it lies thin it is a crust in the hollows with the grass standing through, and the earth round it is wet from the thaw.
		float speck = texture(noise_tex, p * 0.41).r - 0.5;
		float depth = snow * 1.5 - 0.62 * (1.0 - smoothstep(0.2, 0.75, patch)) - 1.1 * clamp(luma - 0.12, 0.0, 0.4) + speck * 0.42 * (1.0 - snow * 0.6);
		float cover = flat_ground * smoothstep(0.04, 0.52, depth) * smoothstep(0.12, 0.5, world_pos.y - sea_level);
		albedo *= 1.0 - 0.30 * smoothstep(-0.22, 0.10, depth) * (1.0 - cover) * flat_ground;
		// Its light keeps below white, so that drifts, tracks and shadows can be read in it.
		vec3 snow_tone = vec3(0.63, 0.665, 0.715) * (0.86 + 0.18 * patch + 0.10 * edge + 0.07 * speck);
		albedo = mix(albedo, snow_tone, cover * 0.94);
#ifndef LITE
		vec2 lay = vec2(texture(noise_tex, p * 0.052 + 0.013).r, texture(noise_tex, p * 0.052 + vec2(0.31, 0.7)).r) - 0.5;
		wn = mix(wn, n + vec3(lay.x, 0.0, lay.y) * 0.34, cover * 0.85);
#endif
	}
	{
		// Ruts and footprints (trails.gd): bare, pressed earth in a hollow with a crumbled lip; through snow the dark ground shows.
		float r = rut(p);
#ifndef LITE
		vec2 lean = vec2(rut(p+vec2(.22,0.))-rut(p-vec2(.22,0.)),rut(p+vec2(0.,.22))-rut(p-vec2(0.,.22)));
#endif
		float crumble = texture(noise_tex,p*.31).r;
		float bite = smoothstep(.06,.95,r*(.55+.72*crumble));
		float lightness_here = dot(albedo,vec3(.3,.59,.11));
		vec3 pressed = mix(albedo*vec3(.72,.60,.48),vec3(.19,.142,.092)*(.6+lightness_here*2.2),.55);
		albedo = mix(albedo,pressed,bite*.8);
#ifndef LITE
		albedo *= 1.+.16*smoothstep(.12,.55,length(lean))*(1.-bite);
		wn += vec3(lean.x,0.,lean.y)*.42*(1.-smoothstep(60.,170.,length(VERTEX)));
#endif
	}
	if ((show_territory || show_borders) && world_pos.y > sea_level - 0.2) {
		float near;
		vec4 own = hex_territory(world_pos.xz, near);
		if (own.a > 0.0) {
			float edge = 1.0 - smoothstep(0.2, 0.75, near);   // a fine border line
			float band = 1.0 - smoothstep(0.75, 2.0, near);
			bool contested = own.a > 0.95;
			if (show_territory) {
				float strength = contested ? 0.5 : own.a;
				vec3 tint = own.rgb;
				if (contested) {
					float stripe = step(0.5, fract((world_pos.x + world_pos.z) * 0.12));
					tint = mix(own.rgb, vec3(1.0, 0.78, 0.25), stripe);
				}
				albedo = mix(albedo, tint * (0.4 + dot(albedo, vec3(0.3, 0.59, 0.11)) * 0.8), strength);
			} else {
				// Outside the territory view: a soft band of colour inside the border, as a 4X map shows it.
				albedo = mix(albedo, own.rgb * 0.75 + albedo * 0.35, band * 0.22);
			}
			albedo = mix(albedo, own.rgb * 0.9, edge * 0.7);
		}
	}
	if (show_build && world_pos.y > sea_level - 1.5) {
		// Placing a district: every hex says whether it can go there.
		vec2 hx = hex_round(vec2((sqrt(3.0) / 3.0 * p.x - p.y / 3.0) / hex_radius, (2.0 / 3.0 * p.y) / hex_radius));
		float col = hx.x + (hx.y - mod(hx.y, 2.0)) * 0.5 + hex_grid.x;
		float row = hx.y + hex_grid.y;
		vec4 verdict = vec4(0.0);
		if (col >= 0.0 && row >= 0.0 && col < hex_grid.z && row < hex_grid.w) {
			verdict = texelFetch(build_tex, ivec2(int(col), int(row)), 0);
		}
		if (verdict.a > 0.0) {
			vec2 d = p - hex_centre(hx);
			float inset = hex_radius * 0.8660254 - max(abs(d.x), max(abs(0.5 * d.x + 0.8660254 * d.y), abs(-0.5 * d.x + 0.8660254 * d.y)));
			float rim = 1.0 - smoothstep(0.25, 0.9, inset);
			float grey = dot(albedo, vec3(0.3, 0.59, 0.11));
			vec3 mark;
			if (verdict.g > 0.5) {
				mark = vec3(0.3, 0.95, 0.45);
				albedo = mix(albedo, albedo * 0.7 + mark * 0.3, 0.55);
			} else if (verdict.r > 0.5) {
				mark = vec3(0.95, 0.18, 0.12);
				float stripe = step(0.55, fract((p.x - p.y) * 0.22));
				albedo = mix(albedo, mix(vec3(grey) * 0.8, mark * (0.35 + grey), 0.35 + 0.4 * stripe), 0.8);
			} else {
				mark = vec3(0.55);
				albedo = mix(albedo, vec3(grey * 0.55), 0.7);
			}
			albedo = mix(albedo, mark, rim * 0.85);
		}
	}
	float rain = growing_season.z;
	float pool = rain*smoothstep(.47,.64,ecology.b+.17*(brush-.5)+edge*.13)*smoothstep(.96,.999,n.y)*(1.-snow);
	albedo *= 1.-rain*.14-pool*.16;
	wn = mix(wn,n,pool*.76);
	ALBEDO = albedo * (1.0 - fog_at(world_pos.xz));   // fog of war
	ROUGHNESS = mix(mix(0.92, 0.82, w.w), 0.28, max(wet,pool));
	SPECULAR = mix(0.35, 0.59, max(wet,pool));
#ifndef LITE
	// Gentle swells and hollows the height grid is too coarse to carry: the surface normal is tilted by broad noise, so the
	// ground catches the low sun in long soft bands. Nothing moves (units, buildings and roads stand on the real heights), and
	// the effect fades on steep ground, which has its own relief, and in the distance, where it would only shimmer.
	{
		float e2 = 1.5;
		vec2 q1 = p * 0.045;
		vec2 q2 = p * 0.13;
		float a0 = noise(q1) * 0.7 + noise(q2) * 0.3;
		float ax = noise(q1 + vec2(e2 * 0.045, 0.0)) * 0.7 + noise(q2 + vec2(e2 * 0.13, 0.0)) * 0.3;
		float az = noise(q1 + vec2(0.0, e2 * 0.045)) * 0.7 + noise(q2 + vec2(0.0, e2 * 0.13)) * 0.3;
		float amount = (w.x + w.y * 0.8) * (1.0 - smoothstep(0.15, 0.3, 1.0 - n.y)) * (1.0 - smoothstep(180.0, 420.0, length(VERTEX)));
		wn = normalize(wn) + vec3((a0 - ax), 0.0, (a0 - az)) * 1.08 * amount;
	}
#endif
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(wn), 0.0)).xyz);
}

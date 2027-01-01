extends Node3D
## Explosions by kind (effects.blast -> play): a grenade, a tank shell, a shaped charge, an artillery shell, an aircraft
## bomb, a fuel-air cloud, a burst in the air, a torpedo and a nuclear warhead do not look alike, so each is a *look*: a
## short list of layers played together, some after a delay. The layers are the building blocks:
##
##   flash     a white-hot flash at the point of burst            light     the light it throws on the ground around
##   book      a filmed sheet (effects.BOOKS: the ground burst, the air burst, the fireball, the smoke column, a puff,
##             the dust of an impact, a splash), any size, shape and tint; from Low up the simulated ones are bodies (effects.VOLUMES)
##   fire      tongues of fire: filmed fireballs round the point of burst (fewer on Low)
##   smoke     what is left: soft smoke, dust or vapour that rises, spreads and thins, tinted by its palette, with a film
##   sparks    a shower of sparks                                 streaks   fragments flying out, drawn as streaks
##   dirt      a fountain of earth and clods thrown from the hole dust      a low ring of dust rolling out along the ground
##   dome      the pressure wave of a big burst, a thin shell     ring      the shock front along the ground
##   scorch    the burnt mark on the ground                       embers    glowing embers drifting down
##   fires     patches of ground left burning                     water     a column of white water and spray
##   pops      many small bursts scattered over an area (a look of their own, at random moments)
##   sound, shake, mushroom (the nuclear cloud), emp (a pulse), classic (the old explosion)
##
## A munition's profile names its look (firepower.gd: `look`) and its `fx` is the size. Whether it leaves a crater is
## the profile's to say (`crater`), not the look's: a burst on the ground with a crater gets one whatever it looks like.
## A new weapon takes a look that exists or adds a row to LOOKS; tools/explosion-view.gd films every look and
## tools/explosion-check.gd checks them.
##
## Lengths are for size 1 and grow with the size (as size^0.85, like the old blast). "Ground" layers are skipped for a
## burst in the air or at sea; a burst at the sea's surface throws up water whatever its look.

var fx: Node   # effects.gd: the shared particle materials, lights, films, debris and sound

const GROUND := ["dirt", "dust", "ring", "scorch", "fires"]
## Every layer a look may use (tools/explosion-check.gd fails on any other).
const LAYERS := ["flash", "light", "book", "fire", "smoke", "sparks", "streaks", "dirt", "dust", "dome", "ring", "scorch", "embers",
	"fires", "water", "pops", "sound", "shake", "mushroom", "emp", "classic"]
## Layers a warm-up burst leaves out: what would be heard, felt, left on the ground or shown far and wide.
const NOT_IN_WARMUP := ["light", "scorch", "fires", "pops", "sound", "shake", "mushroom", "emp", "classic"]
## Looks that make their own crater (they are the old explosion).
const OWN_CRATER := ["classic", "pulse"]

## What smoke and fire are made of: [soot (the smoke's own colour), the film it is shown with ("": the soft smoke alone),
## the tint of the fire's film]. The films are photographs of grey smoke and orange fire; the tint colours them.
const PALETTES := {
	"he": [Color(0.2, 0.19, 0.18), "", Color(1.0, 1.0, 1.0)],          # high explosive: a quick yellow fire, grey-black smoke
	"fuel": [Color(0.11, 0.1, 0.095), "", Color(1.0, 0.78, 0.55)],     # burning fuel: deep orange, thick black smoke
	"smoke": [Color(0.2, 0.19, 0.18), "", Color(1.0, 1.0, 1.0)],         # dark grey smoke
	"grey": [Color(0.46, 0.45, 0.43), "puff", Color(1.0, 1.0, 1.0)],          # light grey smoke
	"dust": [Color(0.42, 0.35, 0.26), "", Color(1.0, 1.0, 1.0)],          # earth thrown up
	"mist": [Color(0.78, 0.79, 0.77), "puff", Color(1.0, 1.0, 1.0)],          # an aerosol cloud, water vapour
	"blue": [Color(0.4, 0.42, 0.46), "puff", Color(0.72, 0.86, 1.15)],        # a hypervelocity strike: white-blue plasma
}

const LOOKS := {
	# A rail gun: the slug arrives as plasma. A blue-white flash, long streaks, a puff of what it struck.
	"railgun": [
		["flash", {"s": 2.6, "col": Color(0.8, 0.9, 1.0)}],
		["light", {"e": 9.0, "life": 0.3, "col": Color(0.6, 0.78, 1.0)}],
		["fire", {"n": 1, "w": 2.8, "life": 0.45, "pal": "blue"}],
		["streaks", {"n": 26, "speed": 1.6, "life": 0.7, "col": Color(0.75, 0.88, 1.0)}],
		["sparks", {"n": 36}],
		["book", {"kind": "ground", "w": 7.0, "life": 3.2}],
		["dirt", {"n": 12, "debris": 8}],
		["smoke", {"pal": "grey", "w": 3.5, "life": 2.4, "n": 5, "delay": 0.15}],
		["ring", {}], ["scorch", {"s": 2.4}],
		["sound", {}], ["shake", {}],
	],
	# A hand grenade, a grenade launcher: a sharp crack, a puff of dust and grey smoke, fragments. Hardly any fire.
	"grenade": [
		["flash", {"s": 1.6}],
		["light", {"e": 6.0, "life": 0.18}],
		["book", {"kind": "grenade", "w": 8.0, "life": 2.0}],
		["streaks", {"n": 10, "speed": 1.1, "life": 0.3, "spread": 85.0}],
		["dirt", {"n": 6, "debris": 3}],
		["scorch", {"s": 2.2}],
		["sound", {"vol": -5.0}], ["shake", {"k": 0.18}],
	],
	# A gun's high-explosive shell on a flat path: the ground burst, a short fireball, earth thrown up, dark smoke.
	"shell": [
		["flash", {"s": 2.2}],
		["light", {}],
		["book", {"kind": "shell", "w": 7.8, "life": 3.2}],
		["book", {"kind": "fuel", "w": 4.4, "life": 2.6, "up": 0.1, "tint": Color(1.7, 1.7, 1.7)}],
		["sparks", {"n": 14}],
		["dirt", {"n": 14, "debris": 9}],
		["dust", {"n": 12, "reach": 3.0}],
		["ring", {}], ["scorch", {}],
		["sound", {}], ["shake", {}],
	],
	# One small shell of an automatic gun: a snap of fire, a spurt of dust, splinters. Five of them walk along a wall.
	"autocannon": [
		["flash", {"s": 2.2, "life": 0.07}],
		["book", {"kind": "dust", "w": 4.4, "life": 1.7}],
		["sparks", {"n": 10}],
		["scorch", {"s": 2.0}],
		["sound", {"vol": -9.0}],
	],
	# A tank's solid shot on armour: a white-hot point and a spray of burning metal, a wisp of grey smoke. No earth, no crater.
	"sabot": [
		["flash", {"s": 3.0, "col": Color(1.0, 0.97, 0.9), "life": 0.08}],
		["light", {"e": 11.0, "life": 0.2}],
		["fire", {"n": 1, "w": 1.9, "life": 0.3, "up": 0.3}],
		["streaks", {"n": 26, "speed": 1.5, "life": 0.4, "spread": 30.0, "dir": "back"}],
		["sparks", {"n": 20}],
		["smoke", {"pal": "smoke", "w": 2.8, "life": 2.6, "n": 4, "up": 0.5, "delay": 0.12}],
		["sound", {"vol": -3.0}], ["shake", {"k": 0.2}],
	],
	# A shaped charge (a rocket, an anti-tank missile, an FPV drone's warhead): a white-hot point, a jet of spall
	# thrown back the way it came, thin grey smoke. Little fire and little earth.
	"heat": [
		["flash", {"s": 2.6, "col": Color(1.0, 0.97, 0.9), "life": 0.08}],
		["light", {"e": 12.0, "life": 0.22}],
		["book", {"kind": "missile", "w": 5.8, "life": 2.8}],
		["streaks", {"n": 22, "speed": 1.6, "life": 0.32, "spread": 24.0, "dir": "back"}],
		["sparks", {"n": 26}],
		["dust", {"n": 8, "reach": 2.2}],
		["scorch", {"s": 2.4}],
		["sound", {}], ["shake", {"k": 0.2}],
	],
	# A mortar bomb: it comes down steeply, so the earth goes straight up in a tall spout; fragments fly low and wide.
	"mortar": [
		["flash", {"s": 1.8}],
		["light", {"e": 7.0}],
		["book", {"kind": "ground", "w": 7.0, "life": 3.8, "aspect": 1.25}],
		["dirt", {"n": 20, "h": 1.5, "debris": 10}],
		["streaks", {"n": 10, "speed": 1.2, "life": 0.3, "spread": 88.0}],
		["dust", {"n": 16, "reach": 3.4}],
		["ring", {}], ["scorch", {}],
		["sound", {}], ["shake", {}],
	],
	# A heavy artillery shell: a big ground burst, a tall fountain of earth, fragments, a ring of dust, a column that stands.
	"artillery": [
		["flash", {"s": 3.0}],
		["light", {}],
		["book", {"kind": "ground", "w": 9.6, "life": 5.2, "aspect": 1.12}],
		["book", {"kind": "fuel", "w": 6.0, "life": 3.2, "up": 0.1, "tint": Color(1.7, 1.7, 1.7)}],
		["dirt", {"n": 26, "h": 1.7, "debris": 14}],
		["streaks", {"n": 12, "speed": 1.4, "life": 0.36, "spread": 82.0}],
		["dust", {"n": 26, "reach": 4.8}],
		["ring", {}], ["scorch", {}],
		["sound", {}], ["shake", {}],
	],
	# Rockets with a high-explosive head (a salvo, a helicopter's pods): orange fire and black smoke, less earth.
	"rocket": [
		["flash", {"s": 2.0}],
		["light", {}],
		["book", {"kind": "shell", "w": 8.4, "life": 3.6, "aspect": 1.2}],
		["book", {"kind": "dust", "w": 6.0, "life": 2.6}],
		["sparks", {"n": 22}],
		["streaks", {"n": 8, "speed": 1.0, "life": 0.35}],
		["dust", {"n": 14, "reach": 3.2}],
		["ring", {}], ["scorch", {}],
		["sound", {}], ["shake", {}],
	],
	# A guided missile's warhead and what is left of its motor: a fireball, burning pieces, black smoke.
	"missile": [
		["flash", {"s": 2.8}],
		["light", {}],
		["book", {"kind": "missile", "w": 9.0, "life": 4.4}],
		["book", {"kind": "fuel", "w": 6.0, "life": 4.4, "up": 0.3}],
		["streaks", {"n": 10, "speed": 1.3, "life": 0.4}],
		["sparks", {"n": 24}],
		["dirt", {"n": 12, "debris": 9}],
		["dust", {"n": 14, "reach": 3.6}],
		["ring", {}], ["scorch", {}],
		["sound", {}], ["shake", {}],
	],
	# An aircraft bomb, a demolition charge: the biggest conventional burst. The pressure wave shows; the column towers.
	"bomb": [
		["flash", {"s": 4.0}],
		["light", {"e": 12.0}],
		["dome", {"reach": 11.0, "life": 0.3, "strength": 0.04}],
		["book", {"kind": "bomb", "w": 13.0, "life": 7.0}],
		["book", {"kind": "fuel", "w": 8.0, "life": 5.6, "up": 0.6}],
		["dirt", {"n": 34, "h": 1.9, "debris": 22}],
		["streaks", {"n": 14, "speed": 1.6, "life": 0.4, "spread": 80.0}],
		["dust", {"n": 38, "reach": 7.0}],
		["book", {"kind": "smoke", "w": 9.0, "life": 11.0, "delay": 1.0}],
		["ring", {}], ["scorch", {}],
		["sound", {}], ["shake", {}],
	],
	# A fuel-air warhead: a pale cloud spreads low and wide, then the whole cloud burns at once and goes on burning;
	# thick black smoke after it.
	"thermobaric": [
		["smoke", {"pal": "mist", "w": 7.0, "life": 0.7, "n": 8, "aspect": 0.45, "rise": 0.1, "density": 0.6}],
		["flash", {"s": 4.5, "delay": 0.25, "col": Color(1.0, 0.86, 0.55)}],
		["light", {"e": 14.0, "life": 0.9, "delay": 0.25}],
		["dome", {"reach": 12.0, "life": 0.36, "strength": 0.045, "delay": 0.27}],
		["book", {"kind": "fuel", "w": 13.0, "life": 7.5, "aspect": 0.9, "delay": 0.25}],
		["book", {"kind": "fuel", "w": 8.5, "life": 6.5, "up": 0.7, "delay": 0.4}],
		["dust", {"n": 34, "reach": 7.0, "delay": 0.3}],
		["embers", {"n": 40, "reach": 2.2, "delay": 0.5}],
		["fires", {"n": 4, "reach": 1.8, "life": 9.0, "delay": 0.7}],
		["book", {"kind": "smoke", "w": 9.0, "life": 11.0, "delay": 1.4}],
		["ring", {"delay": 0.27}], ["scorch", {"s": 5.0}],
		["sound", {"delay": 0.25}], ["shake", {"delay": 0.25}],
	],
	# A warhead that bursts in the air beside an aircraft: a flash, a black puff that hangs, fragments every way.
	"flak": [
		["flash", {"s": 2.4}],
		["light", {"e": 7.0, "life": 0.25}],
		["book", {"kind": "air", "w": 6.6, "life": 4.6}],
		["streaks", {"n": 12, "speed": 1.3, "life": 0.3, "dir": "all"}],
		["sparks", {"n": 16}],
		["sound", {"vol": -2.0}], ["shake", {"k": 0.1}],
	],
	# A torpedo under a hull: the sea is thrown up in a tall column, with a dull flash inside it, and spray drifts off.
	"torpedo": [
		["light", {"e": 5.0, "life": 0.3}],
		["fire", {"n": 1, "w": 1.4, "life": 0.3, "pal": "fuel"}],
		["water", {"n": 46, "h": 1.6}],
		["book", {"kind": "splash", "w": 6.5, "life": 2.3, "aspect": 1.6}],
		["smoke", {"pal": "mist", "w": 6.0, "life": 3.2, "n": 6, "delay": 0.45}],
		["sound", {}], ["shake", {}],
	],
	# One bomblet of a cluster warhead (the pops of "cluster").
	"bomblet": [
		["flash", {"s": 1.8}],
		["book", {"kind": "grenade", "w": 7.5, "life": 2.0}],
		["sparks", {"n": 8}],
		["scorch", {"s": 2.0}],
	],
	# Bomblets over an area: no single fireball, a crackle of small bursts and a haze of dust over the whole area.
	"cluster": [
		["pops", {"n": 18, "look": "bomblet", "reach": 0.7, "over": 0.9, "size": 0.24}],
		["dust", {"n": 26, "reach": 5.0, "delay": 0.4}],
		["smoke", {"pal": "dust", "w": 6.0, "life": 4.0, "n": 10, "aspect": 0.6, "delay": 0.6}],
		["sound", {}], ["shake", {"k": 0.15}],
	],
	# A penetrator: it goes in with hardly a mark, then the ground heaves from below: earth and dust, little fire.
	"penetrator": [
		["flash", {"s": 1.2}],
		["streaks", {"n": 12, "speed": 0.9, "life": 0.35, "spread": 30.0}],
		["book", {"kind": "dust", "w": 9.5, "life": 4.4, "aspect": 1.25, "delay": 0.35}],
		["dirt", {"n": 40, "h": 1.3, "debris": 26, "delay": 0.35}],
		["dust", {"n": 34, "reach": 5.5, "delay": 0.35}],
		["fire", {"n": 1, "w": 1.6, "life": 0.5, "up": 0.5, "delay": 0.4}],
		["smoke", {"pal": "dust", "w": 7.0, "life": 5.0, "n": 10, "delay": 0.5}],
		["ring", {"delay": 0.35}], ["scorch", {}],
		["sound", {"delay": 0.35}], ["shake", {"delay": 0.35}],
	],
	# A chemical or biological warhead: a small burster charge opens it, and the agent spreads as a pale low cloud
	# (the cloud that lingers and does the harm is wmd.gd's).
	"aerosol": [
		["flash", {"s": 1.2, "col": Color(1.0, 0.9, 0.7)}],
		["fire", {"n": 1, "w": 1.2, "life": 0.3}],
		["smoke", {"pal": "mist", "w": 8.0, "life": 6.0, "n": 10, "aspect": 0.4, "rise": 0.1, "density": 0.5}],
		["dust", {"n": 12, "reach": 3.0}],
		["sound", {"vol": -6.0}], ["shake", {"k": 0.08}],
	],
	# A nuclear burst: the flash, the fireball, the cloud and the front along the ground are nuclear_fx.gd's.
	"nuclear": [
		["flash", {"s": 9.0, "life": 0.35, "col": Color(1.0, 1.0, 0.96)}],
		["mushroom", {}],
		["dust", {"n": 40, "reach": 9.0, "delay": 0.3}],
	],
	# A pulse: no fire at all.
	"pulse": [["emp", {}]],
	# The explosion as it was before looks (a burst that names no look of its own).
	"classic": [["classic", {}]],
}

var _dome_mesh: SphereMesh
var _streak_mesh: BoxMesh
var _streak_mat: StandardMaterial3D
var _streaks := {}        # "axis:spread:speed" -> ParticleProcessMaterial
var _smokes := {}         # "palette:rise:density" -> ParticleProcessMaterial
var _dust: ParticleProcessMaterial
var _dust_mesh: QuadMesh
var _embers: ParticleProcessMaterial
var _spray: ParticleProcessMaterial
var _spray_mesh: QuadMesh
var _live: Array[Dictionary] = []     # the pressure waves this node animates
var _wait: Array[Dictionary] = []     # layers that play after a delay: {t, call}
var played := {}                      # look -> how many times it was played (tests)

func setup(effects: Node) -> void:
	fx = effects
	var dome_mat := ShaderMaterial.new()
	dome_mat.shader = preload("res://shaders/fx_shockdome.gdshader")
	_dome_mesh = SphereMesh.new()
	_dome_mesh.radius = 1.0
	_dome_mesh.height = 1.0
	_dome_mesh.is_hemisphere = true
	_dome_mesh.radial_segments = 28
	_dome_mesh.rings = 8
	_dome_mesh.material = dome_mat
	# Fragments: a thin bright bar laid along its own flight, so it reads as a streak from any side.
	_streak_mat = StandardMaterial3D.new()
	_streak_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_streak_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_streak_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	for wave in ["blast_a", "blast_b", "blast_c", "blast_d"]:
		RenderingServer.global_shader_parameter_set(wave, Vector4.ZERO)   # (nothing left of the last match's)
	_streak_mat.vertex_color_use_as_albedo = true
	_streak_mesh = BoxMesh.new()
	_streak_mesh.size = Vector3(0.035, 0.75, 0.035)
	_streak_mesh.material = _streak_mat
	# Dust rolling out along the ground: thrown flat in every direction, slowing fast, hanging.
	_dust = fx._particle_material(Vector3.RIGHT, 180.0, 1.5, 9.0, Vector3(0, 0.25, 0), 3.2,
		[Color(0.45, 0.39, 0.31, 0.0), Color(0.45, 0.39, 0.31, 0.2), Color(0.52, 0.47, 0.4, 0.11), Color(0.56, 0.52, 0.46, 0.0)],
		[0.0, 0.12, 0.55, 1.0], 1.5, 3.4, [0.6, 1.8, 3.2])
	_dust.flatness = 1.0
	_dust_mesh = fx._quad(2.2, fx.puffs(fx._billboard(fx.PUFFS, false, true)))
	_embers = fx._particle_material(Vector3.UP, 60.0, 2.0, 6.0, Vector3(0, -1.6, 0), 1.4,
		[Color(1.0, 0.8, 0.4, 1), Color(1.0, 0.45, 0.1, 1), Color(0.5, 0.1, 0.02, 0)],
		[0.0, 0.6, 1.0], 0.5, 1.1, [1.0, 0.9, 0.5])
	_embers.turbulence_influence_max = 0.5
	_spray = fx._particle_material(Vector3.UP, 16.0, 9.0, 17.0, Vector3(0, -9.8, 0), 0.2,
		[Color(0.95, 0.97, 1.0, 0.0), Color(0.95, 0.97, 1.0, 0.85), Color(0.86, 0.9, 0.95, 0.5), Color(0.8, 0.86, 0.92, 0.0)],
		[0.0, 0.06, 0.6, 1.0], 0.6, 1.3, [0.5, 1.3, 2.0])
	_spray_mesh = fx._quad(1.4, fx.puffs(fx._billboard(fx.PUFFS, false, true)))

## Draws one burst of every look out of sight (below the map) at the start of a match, so the graphics card
## builds each kind of particle and film the first time here, not with a stutter in the first battle.
func warm() -> void:
	for look in LOOKS:
		if not look in ["nuclear", "pulse", "classic"]:
			play(look, Vector3(0, -400, 0), 1.0, {"on_ground": true, "crater": false, "warmup": true})

func has(look: String) -> bool:
	return LOOKS.has(look)

func _low() -> bool:
	return preload("res://scripts/graphics_levels.gd").sparse(fx.world_ref)

## Plays `look` at `at` for a burst of `size`. opts: on_ground (default: by the height over the ground), crater
## (default true), dir (the way the round was flying, for what is thrown back), radius (a strategic burst's radius),
## air (a nuclear burst high over the ground).
func play(look: String, at: Vector3, size: float, opts := {}) -> void:
	if not LOOKS.has(look):
		push_error("blasts: no explosion look '%s' (add it to Blasts.LOOKS)" % look)
		look = "classic"
	var warmup: bool = opts.get("warmup", false)
	if not warmup:
		played[look] = int(played.get(look, 0)) + 1
	var ctx := {"size": size, "g": pow(maxf(size, 0.2), 0.85), "c": clampf(size, 0.4, 4.0), "ground": bool(opts.get("on_ground", true)), "sea": false,
		"crater": bool(opts.get("crater", true)), "dir": Vector3(opts.get("dir", Vector3.ZERO)), "radius": float(opts.get("radius", size * 4.5)),
		"air": bool(opts.get("air", false)), "low": _low(), "body": fx.volumes_on(), "books": fx.books_on(), "warmup": warmup}
	if fx.world_ref != null and not warmup:
		var floor_y: float = fx.world_ref.height_at(at.x, at.z)
		var sea_y: float = fx.world_ref.map.seaLevel
		if not opts.has("on_ground"):
			ctx.ground = at.y - maxf(floor_y, sea_y) < 1.5 and floor_y >= sea_y - 0.5
		# Over water a burst near the surface throws up the sea, not earth.
		if floor_y < sea_y - 0.5:
			ctx.ground = false
			ctx.sea = at.y < sea_y + 4.0
	if ctx.sea and not look in ["torpedo", "pulse", "classic", "nuclear"]:
		_layer("water", Vector3(at.x, float(fx.world_ref.map.seaLevel), at.z), {"n": 26, "h": 1.0}, ctx)
	var burning := 0.0
	var filmed := false
	for entry in LOOKS[look]:
		var layer: String = entry[0]
		var p: Dictionary = entry[1]
		if layer == "book" and float(p.get("delay", 0.0)) > 0.0 and not ctx.ground and str(p.kind) == "smoke":
			continue   # the column stands on the ground
		if layer == "book":
			burning = 0.9
		if ctx.low and layer in ["streaks", "ring", "dome"]:
			continue
		if (ctx.low or ctx.body) and layer == "book" and float(p.get("delay", 0.0)) <= 0.0 and str(p.kind) != "splash":
			if filmed:
				continue   # one film, or one body of fire and smoke, a burst
			filmed = true
		if layer in GROUND and not ctx.ground:
			continue
		if warmup and layer in NOT_IN_WARMUP:
			continue
		var delay: float = p.get("delay", 0.0)
		if layer == "smoke" and not ctx.ground and ctx.books:
			delay = maxf(delay, burning)   # off the ground its smoke starts inside the ball of fire: it waits until that has burnt out
		if delay > 0.0 and not warmup:
			_wait.append({"t": delay, "call": _layer.bind(layer, at, p, ctx)})
		else:
			_layer(layer, at, p, ctx)
	if not warmup and not ctx.sea and not look in ["nuclear", "pulse", "aerosol", "torpedo"]:
		var late := 0.0      # (a cloud that is lit a moment later, a bomb that goes off underground)
		for entry in LOOKS[look]:
			if entry[0] in ["ring", "light"]: late = maxf(late, float(entry[1].get("delay", 0.0)))
		if late > 0.0:
			_wait.append({"t": late, "call": _reach_out.bind(at, ctx)})
		else:
			_reach_out(at, ctx)
	# The crater is the munition's: a burst on the ground that leaves one gets one, whatever it looks like.
	if ctx.ground and ctx.crater and not look in OWN_CRATER and fx.world_ref != null and fx.world_ref.get("battle_scars") != null:
		fx.world_ref.battle_scars.add_crater(at, size)

func _layer(layer: String, at: Vector3, p: Dictionary, ctx: Dictionary) -> void:
	var size: float = ctx.size
	var g: float = ctx.g
	var c: float = ctx.c
	match layer:
		"flash":
			var flash := MeshInstance3D.new()
			flash.mesh = fx._flash_mesh
			flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			flash.scale = Vector3.ONE * float(p.get("s", 2.0)) * g * (3.2 if ctx.body and size >= 0.5 else 1.0)      # (blinding, wider than the burst itself, and gone at once)
			if p.has("col"):
				flash.set_instance_shader_parameter("tint", Vector3(p.col.r, p.col.g * 0.85, p.col.b * 0.65))
			fx.add_child(flash)
			flash.global_position = at + Vector3.UP * 0.4 * g
			fx._live.append({"node": flash, "age": 0.0, "life": float(p.get("life", 0.1)), "kind": "flash"})
		"light":
			var light := OmniLight3D.new()
			light.light_color = p.get("col", Color(1.0, 0.62, 0.3))
			var energy: float = float(p.get("e", 9.0)) * size * 0.55
			if ctx.body:
				energy *= 2.4
			light.light_energy = energy
			light.omni_range = 8.0 + 4.5 * size
			light.shadow_enabled = false
			fx.add_child(light)
			light.global_position = at + Vector3.UP * size
			fx._live.append({"node": light, "age": 0.0, "life": float(p.get("life", 0.35)) + 0.1 * size, "kind": "light", "energy": energy})
		"book":
			if ctx.books:
				# (the ground burst is filmed standing on the ground: on a wall or a roof the burst in the air takes its place)
				var kind := str(p.kind)
				var width: float = float(p.get("w", 5.0)) * g * 1.2
				var life: float = float(p.get("life", 1.7)) * (1.0 + 0.05 * minf(size, 12.0)) * (1.35 if ctx.body else 1.0)   # (its smoke hangs)
				if kind in ["ground", "dust"] and not ctx.ground:
					kind = "air"
				if kind == "air" and not ctx.sea and size >= 0.5 and not ctx.low and not ctx.body:
					# In the air or on a vehicle there is no earth to throw: a ball of fire that turns to smoke, and the shot-out smoke smaller behind it.
					fx.flipbook("fuel", at - Vector3.UP * 0.2 * width, width * 0.72, life * 0.95)
					width *= 0.72
				fx.flipbook(kind, at + Vector3.UP * float(p.get("up", 0.0)) * g, width, life, 0.0, p.get("tint", Color.WHITE), false, float(p.get("aspect", 1.0)))
		"fire":
			var n: int = int(p.get("n", 1))
			if ctx.low:
				n = (n + 1) >> 1
			var pal: Array = PALETTES[p.get("pal", "he")]
			for i in range(n):
				# The first tongue of fire is on the point of burst; the others crowd round it.
				var off := Vector3.ZERO
				if i > 0:
					var a := TAU * (float(i) / float(maxi(n - 1, 1))) + randf() * 0.7
					off = Vector3(cos(a), randf_range(-0.1, 0.3), sin(a)) * float(p.get("spread", 0.5)) * g * randf_range(0.7, 1.1)
				var where: Vector3 = at + Vector3.UP * float(p.get("up", 0.4)) * g + off
				var width: float = float(p.get("w", 2.0)) * g * randf_range(0.85, 1.15)
				var life: float = float(p.get("life", 0.6)) * (1.0 + 0.06 * minf(size, 10.0))
				var delay: float = float(p.get("stagger", 0.0)) * i
				if ctx.books:
					fx.flipbook("fireball", where, width, maxf(life * 1.7, 0.45), delay, pal[2], false, float(p.get("aspect", 1.0)))
				elif delay <= 0.0:
					fx._burst(fx._fire, fx._fire_mesh, where, int(10.0 * width), life + 0.3, width * 0.35)
				else:
					_wait.append({"t": delay, "call": fx._burst.bind(fx._fire, fx._fire_mesh, where, int(10.0 * width), life + 0.3, width * 0.35)})
		"smoke":
			var pal: Array = PALETTES[p.get("pal", "smoke")]
			var width: float = float(p.get("w", 4.0)) * g
			var life: float = float(p.get("life", 3.0)) * (1.0 + 0.05 * minf(size, 12.0))
			var aspect: float = p.get("aspect", 1.0)
			var mat := _smoke_for(str(p.get("pal", "smoke")), float(p.get("rise", 1.0)), float(p.get("density", 1.0)))
			var count := int(float(p.get("n", 6)) * minf(c, 2.5) * (0.5 if ctx.low else 1.0) * (1.0 if ctx.ground else 1.5))
			# Soft smoke that rises and thins (the particles carry the motion); the film gives it its folds.
			fx._burst(mat, fx._smoke_mesh, at + Vector3.UP * float(p.get("up", 0.5)) * g, count, life, width * 0.22)
			var film: String = p.get("film", pal[1])
			if ctx.books and film != "":
				var tint: Color = p.get("tint", _film_tint(pal, film))
				tint.a = float(p.get("density", 1.0)) * tint.a
				fx.flipbook(film, at, width, life, 0.0, tint, false, aspect)
		"sparks":
			fx._burst(fx._sparks, fx._spark_mesh, at + Vector3.UP * 0.3, int(float(p.get("n", 18)) * c), float(p.get("life", 1.3)), 1.0)
		"streaks":
			var way: String = p.get("dir", "up")
			if not ctx.ground and way == "up":
				way = "all"   # nothing below it to stop the fragments
			var axis := Vector3.UP
			var spread: float = p.get("spread", 75.0)
			if way == "all":
				spread = 180.0
			elif way == "back":
				var d: Vector3 = ctx.dir
				axis = (-Vector3(d.x, 0.0, d.z).normalized() + Vector3.UP * 0.7).normalized() if Vector3(d.x, 0.0, d.z).length() > 0.01 else Vector3.UP
			var k: float = p.get("speed", 1.0)
			var key := "%s:%d:%.2f" % [str(axis.snappedf(0.25)), int(spread), k]
			if not _streaks.has(key):
				var m: ParticleProcessMaterial = fx._particle_material(axis, spread, 13.0 * k, 30.0 * k, Vector3(0, -9.8, 0), 0.5,
					[Color(1.0, 0.95, 0.7, 1), Color(1.0, 0.6, 0.18, 0.9), Color(0.6, 0.15, 0.03, 0)], [0.0, 0.45, 1.0], 0.6, 1.3, [1.0, 0.8, 0.3])
				m.particle_flag_align_y = true
				m.angle_min = 0.0
				m.angle_max = 0.0
				m.angular_velocity_min = 0.0
				m.angular_velocity_max = 0.0
				m.turbulence_enabled = false
				if _streaks.size() > 48:
					_streaks.clear()   # (thrown-back jets come from every bearing; the cache does not grow without end)
				_streaks[key] = m
			var burst: GPUParticles3D = fx._burst(_streaks[key], _streak_mesh, at + Vector3.UP * 0.3, int(float(p.get("n", 16)) * minf(c, 2.5)), float(p.get("life", 0.6)), 0.8 + 0.2 * g)
			if p.has("col"):
				var tinted: StandardMaterial3D = _streak_mat.duplicate()
				tinted.albedo_color = p.col
				burst.material_override = tinted
		"dirt":
			var h: float = p.get("h", 1.0)
			fx._burst(fx._dirt, fx._dirt_mesh, at, int(float(p.get("n", 12)) * minf(c, 3.0)), 1.4 * sqrt(h), size * 0.6 * h)
			fx.debris.scatter(at, int(float(p.get("debris", 8)) * minf(c, 3.0)), (6.0 + 3.0 * size) * sqrt(h), 0.28 + 0.1 * minf(size, 3.0), Color(0.27, 0.22, 0.16))
		"dust":
			fx._burst(_dust, _dust_mesh, at + Vector3.UP * 0.5, int(float(p.get("n", 16)) * minf(c, 2.5) * (0.5 if ctx.low else 1.0)), float(p.get("life", 2.6)), float(p.get("reach", 3.0)) * g / 3.0)
		"dome":
			if ctx.low:
				return
			var dome := MeshInstance3D.new()
			dome.mesh = _dome_mesh
			dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			dome.set_instance_shader_parameter("age", 0.0)
			dome.set_instance_shader_parameter("strength", float(p.get("strength", 0.3)))
			dome.set_instance_shader_parameter("tint", p.get("tint", Color(1.0, 0.93, 0.8)))
			add_child(dome)
			dome.global_position = at
			dome.scale = Vector3.ONE * 0.5
			_live.append({"node": dome, "age": 0.0, "life": float(p.get("life", 0.3)) * (1.0 + 0.08 * minf(size, 10.0)), "reach": float(p.get("reach", 8.0)) * g})
		"ring":
			if size < 0.9:
				return
			var shock := MeshInstance3D.new()
			shock.mesh = fx._shock_mesh
			shock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			fx.add_child(shock)
			shock.global_position = at + Vector3.UP * 0.25
			shock.scale = Vector3.ONE * 0.5
			fx._live.append({"node": shock, "age": 0.0, "life": 0.28 + 0.06 * size, "kind": "shock", "reach": 5.0 + 4.5 * size})
		"scorch":
			var mark := Decal.new()
			mark.texture_albedo = fx._scorch
			var s: float = float(p.get("s", 3.4)) * size
			mark.size = Vector3(s, 4.0, s)
			mark.rotation.y = randf() * TAU
			fx.add_child(mark)
			mark.global_position = at
			fx._live.append({"node": mark, "age": 0.0, "life": 45.0, "kind": "scorch"})
		"embers":
			if not ctx.low:
				var reach: float = float(p.get("reach", 2.0)) * g
				fx._burst(_embers, fx._spark_mesh, at + Vector3.UP * 1.2 * g, int(float(p.get("n", 30)) * minf(c, 2.5)), 2.6, reach / 2.0)
		"fires":
			for i in range(int(p.get("n", 3))):
				var a := randf() * TAU
				var where := at + Vector3(cos(a), 0, sin(a)) * float(p.get("reach", 1.5)) * g * randf_range(0.3, 1.0)
				if fx.world_ref != null:
					where.y = fx.world_ref.height_at(where.x, where.z)
				fx.burn(where, float(p.get("life", 8.0)) * randf_range(0.7, 1.2))
		"water":
			var top: float = p.get("h", 1.0)
			fx._burst(_spray, _spray_mesh, at, int(float(p.get("n", 30)) * minf(c, 2.5)), 1.7 * sqrt(top), (0.6 + 0.5 * g) * top)
			if ctx.books:
				fx.flipbook("splash", at, 5.0 * g, 1.9, 0.0, Color.WHITE, false, top)
		"pops":
			var reach: float = ctx.radius * float(p.get("reach", 0.8))
			for i in range(int(float(p.get("n", 12)) * (0.5 if ctx.low else 1.0))):
				var a := randf() * TAU
				var where := at + Vector3(cos(a), 0, sin(a)) * reach * sqrt(randf())
				if fx.world_ref != null:
					where.y = maxf(fx.world_ref.height_at(where.x, where.z), float(fx.world_ref.map.seaLevel))
				_wait.append({"t": randf() * float(p.get("over", 0.9)), "call": play.bind(str(p.get("look", "bomblet")), where, maxf(0.45, size * float(p.get("size", 0.16))), {"crater": false})})
		"sound":
			if fx.audio:
				fx.audio.play("explosion", at, float(p.get("vol", -4.0 + 3.0 * minf(size, 3.0))), 1.6 + size)
		"shake":
			fx.shake.emit(float(p.get("k", 0.25)) * size, at)
		"mushroom":
			fx.mushroom(at, minf(float(ctx.radius), 72.0), ctx.air, float(ctx.radius))
		"emp":
			fx.emp_flash(at, float(ctx.radius))
		"classic":
			fx.explosion(at, size, ctx.ground, ctx.crater)
		_:
			push_error("blasts: no layer '%s'" % layer)

## The tint that turns a smoke film into a palette's smoke: the films are photographs of grey smoke, so the tint is the
## palette's colour against the film's own grey.
# ---------------------------------------------------------------- what a burst does to what is around it

const Clearing := preload("res://scripts/site_clearing.gd")
const WAVE_SPEED := 62.0
var _waves: Array[Dictionary] = []     # pressure waves running through grass and trees (shaders/blast_wind.gdshaderinc)
var _shade: GradientTexture2D

## The burst acts on its surroundings: the pressure wave bends grass, crops and trees and rocks vehicles, shakes the dust
## out of walls, the fire lights the ground and the smoke darkens it. All of it is seen only: harm is firepower.gd's.
func _reach_out(at: Vector3, ctx: Dictionary) -> void:
	var size: float = ctx.size
	var g: float = ctx.g
	if size < 0.4:
		return
	_waves.append({"at": at, "age": 0.0, "k": clampf(0.75 * g, 0.3, 3.0)})
	if _waves.size() > 4:
		_waves.pop_front()
	var w: Node = fx.world_ref
	if w == null:
		return
	var reach := 9.0 + 7.0 * g
	for u in w.get("units") if w.get("units") != null else []:
		if u.get("vehicle", false) and not u.dead and u.node != null:
			var d: float = u.node.position.distance_to(at)
			if d < reach:
				preload("res://scripts/motion.gd").shove(u, at, 0.45 * minf(g, 2.0) * (1.0 - d / reach))
	if size < 0.8:
		return
	preload("res://scripts/dead_weight.gd").blast(w, at, reach, g)
	if ctx.ground and size >= 1.0:
		_topple(w, at, 2.2 + 2.2 * g)
	if ctx.body:
		_cast_shade(at, size, g)
		# The fire goes on lighting the ground after the flash.
		fx._light(at + Vector3.UP * 1.6 * g, 3.4 * size, 7.0 + 6.0 * g, 1.1 + 0.25 * size)
	if ctx.low:
		return
	var shaken := 0
	for b in w.get("buildings") if w.get("buildings") != null else []:
		if shaken >= 3 or b.get("root") == null or b.get("dead", false):
			continue
		var to: Vector3 = at - b.root.position
		to.y = 0.0
		var half: float = float(b.get("footprint", 6.0)) * 0.5
		var gap := to.length() - half
		if gap < 0.0 or gap > reach:
			continue
		shaken += 1
		var out := to.normalized()
		var side := Vector3(-out.z, 0, out.x)
		for i in range(int(4 + 3 * g)):
			fx.shots.air.puff(b.root.position + out * half * 0.92 + side * randf_range(-half, half) * 0.8 + Vector3.UP * randf_range(0.6, 5.0), out * randf_range(0.6, 2.2) + Vector3.DOWN * 0.3,
				Color(0.72, 0.68, 0.6), {"life": randf_range(1.6, 3.0), "s0": 0.4, "s1": randf_range(1.8, 3.2), "drag": 2.4, "density": 0.32, "rise": -0.25, "delay": maxf(gap, 0.0) / WAVE_SPEED + randf() * 0.15})

## The shadow of the smoke: a soft dark patch, off to the side the sun does not stand on.
func _cast_shade(at: Vector3, size: float, g: float) -> void:
	if _shade == null:
		var ramp := Gradient.new()
		ramp.set_color(0, Color(0, 0, 0, 1))
		ramp.set_color(1, Color(0, 0, 0, 0))
		ramp.add_point(0.45, Color(0, 0, 0, 0.7))
		_shade = GradientTexture2D.new()
		_shade.gradient = ramp
		_shade.fill = GradientTexture2D.FILL_RADIAL
		_shade.fill_from = Vector2(0.5, 0.5)
		_shade.fill_to = Vector2(0.5, 0.0)
	var count := 0
	for e in _live:
		if e.has("shade"): count += 1
	if count >= 12:
		return
	var mark := Decal.new()
	mark.texture_albedo = _shade
	mark.size = Vector3(1, 14.0, 1)
	mark.modulate.a = 0.0
	add_child(mark)
	mark.global_position = at
	_live.append({"node": mark, "age": 0.0, "life": 4.5 + 1.6 * minf(size, 4.0), "shade": 7.0 * g, "at": at})

## Trees close to a big burst are blown over and lie where they fall. Only their picture: what counts as wood stays wood,
## and a building put there later still clears them.
var _falling: Array[Dictionary] = []
var _down := {}          # tree -> true
func _topple(w: Node, at: Vector3, reach: float) -> void:
	if w.get("tree_parts") == null:
		return
	var grid: Dictionary = Clearing._tree_grid(w)
	var c := Clearing.TREE_CELL
	for cx in range(floori((at.x - reach) / c), floori((at.x + reach) / c) + 1):
		for cz in range(floori((at.z - reach) / c), floori((at.z + reach) / c) + 1):
			for k: Vector2 in grid.get(Vector2i(cx, cz), []):
				var d := k.distance_to(Vector2(at.x, at.z))
				if d > reach or _falling.size() >= 16 or _down.has(k) or w.tree_parts[k].is_empty() or not _is_tree(w, k):
					continue
				_down[k] = true
				var out := Vector3(k.x - at.x, 0, k.y - at.z)
				out = _free_way(w, Vector3(k.x, at.y, k.y), out.normalized() if d > 0.1 else Vector3.RIGHT)
				if out == Vector3.ZERO:
					continue      # (hemmed in: it stands, scorched and swaying)
				var was := []
				for part in w.tree_parts[k]:
					was.append((part[0] as MultiMesh).get_instance_transform(part[1]))
				_falling.append({"key": k, "parts": w.tree_parts[k], "was": was, "axis": Vector3.UP.cross(out).normalized(), "t": -d / WAVE_SPEED, "end": randf_range(1.36, 1.5), "slow": randf_range(0.8, 1.2)})

static func _is_tree(w: Node, k: Vector2) -> bool:
	return w.tree_parts[k][0][0].get_meta("stands", "") == "tree"   # (boulders and shrubs are kept in the same book)

## A hull drives into what grows at `k`, going `way`: a tree goes over ahead of it, a shrub is pressed flat. Returns true for a tree.
func push_over(w: Node, k: Vector2, way: Vector3) -> bool:
	var parts: Array = w.tree_parts.get(k, [])
	if parts.is_empty() or _down.has(k):
		return false
	var tree := _is_tree(w, k)
	if not tree and not parts[0][0].has_meta("bush"):
		return false
	_down[k] = true
	var was := []
	for part in parts:
		was.append((part[0] as MultiMesh).get_instance_transform(part[1]))
	if not tree:
		for j in range(parts.size()):
			var flat: Transform3D = was[j]
			(parts[j][0] as MultiMesh).set_instance_transform(parts[j][1], Transform3D(Basis.from_scale(Vector3(1.15, 0.22, 1.15)) * flat.basis, flat.origin))
		return false
	_falling.append({"key": k, "parts": parts, "was": was, "axis": Vector3.UP.cross(way).normalized(), "t": 0.0, "end": randf_range(1.42, 1.53), "slow": randf_range(0.75, 1.0)})
	return true

## The way a tree at `foot` can fall, as near to `out` as may be, without lying across a vehicle or a building; ZERO: none.
const TREE_LIES := 11.0
func _free_way(w: Node, foot: Vector3, out: Vector3) -> Vector3:
	var things := []       # [middle, half its width]
	for u in w.get("units") if w.get("units") != null else []:
		if u.get("vehicle", false) and not u.dead and u.node != null and u.node.position.distance_to(foot) < TREE_LIES + 5.0:
			things.append([u.node.position, 3.4])
	for b in w.get("buildings") if w.get("buildings") != null else []:
		if b.get("root") != null and not b.get("dead", false):
			var half: float = float(b.get("footprint", 6.0)) * 0.6
			if b.root.position.distance_to(foot) < TREE_LIES + half + 2.0:
				things.append([b.root.position, half + 1.0])
	for turn in [0.0, 0.5, -0.5, 1.0, -1.0, 1.5, -1.5, 2.1, -2.1]:
		var way := out.rotated(Vector3.UP, turn)
		var free := true
		for t in things:
			var to: Vector3 = t[0] - foot
			to.y = 0.0
			if (to - way * clampf(to.dot(way), 0.0, TREE_LIES)).length() < t[1] + 1.2:
				free = false
				break
		if free:
			return way
	return Vector3.ZERO

func _fall(delta: float) -> void:
	for i in range(_falling.size() - 1, -1, -1):
		var e: Dictionary = _falling[i]
		if fx.world_ref.tree_parts[e.key].is_empty():      # (cleared for a building while it fell)
			_falling.remove_at(i)
			continue
		e.t += delta
		if e.t < 0.0:
			continue
		var k: float = minf(e.t / e.slow, 1.0)
		var turn := Basis(e.axis, e.end * (0.25 * k + 0.75 * k * k * k))
		for j in range(e.parts.size()):
			var xf: Transform3D = e.was[j]
			(e.parts[j][0] as MultiMesh).set_instance_transform(e.parts[j][1], Transform3D(turn * xf.basis, xf.origin))
		if k >= 1.0:
			_falling.remove_at(i)

func _run_waves(delta: float) -> void:
	_fall(delta)
	if not _waves.is_empty():
		for i in range(_waves.size() - 1, -1, -1):
			_waves[i].age += delta
			if _waves[i].age > 2.6:
				_waves.remove_at(i)
		for i in range(4):
			var v := Vector4.ZERO
			if i < _waves.size():
				var e: Dictionary = _waves[i]
				v = Vector4(e.at.x, e.at.z, e.age * WAVE_SPEED, e.k * clampf((2.6 - e.age) / 0.8, 0.0, 1.0))
			RenderingServer.global_shader_parameter_set(["blast_a", "blast_b", "blast_c", "blast_d"][i], v)

func _film_tint(pal: Array, film: String) -> Color:
	var own: float = {"puff": 0.62}.get(film, 0.5)
	var soot: Color = pal[0]
	return Color(soot.r / own, soot.g / own, soot.b / own, 1.0)

## Soft smoke of a palette: it rises (by `rise`), swells, and its colour lightens and thins as it ages.
func _smoke_for(palette: String, rise: float, density: float) -> ParticleProcessMaterial:
	var key := "%s:%.2f:%.2f" % [palette, rise, density]
	if _smokes.has(key):
		return _smokes[key]
	var soot: Color = PALETTES[palette][0]
	var aged := Color(minf(soot.r * 1.5 + 0.12, 1.0), minf(soot.g * 1.5 + 0.12, 1.0), minf(soot.b * 1.5 + 0.12, 1.0))
	var m: ParticleProcessMaterial = fx._particle_material(Vector3.UP, 35.0, 0.6 + 1.2 * rise, 1.6 + 2.6 * rise, Vector3(0, 0.9 * rise, 0), 1.3,
		[Color(soot, 0.0), Color(soot, 0.85 * density), Color(aged, 0.5 * density), Color(aged, 0.0)],
		[0.0, 0.08, 0.5, 1.0], 1.0, 2.0, [0.5, 1.6, 3.0])
	m.gravity += Vector3(_wind.x, 0, _wind.z) * 0.5
	_smokes[key] = m
	return m

var _wind := Vector3.ZERO
func set_wind(wind: Vector3) -> void:
	_wind = wind
	for m in _smokes.values(): m.gravity = Vector3(wind.x * 0.5, m.gravity.y, wind.z * 0.5)

## Advances the pressure waves and the delayed layers (effects._physics_process calls it).
func step(delta: float) -> void:
	_run_waves(delta)
	for i in range(_wait.size() - 1, -1, -1):
		var w: Dictionary = _wait[i]
		w.t -= delta
		if w.t <= 0.0:
			_wait.remove_at(i)
			(w.call as Callable).call()
	for i in range(_live.size() - 1, -1, -1):
		var e: Dictionary = _live[i]
		e.age += delta
		if e.has("shade"):
			var part: float = minf(e.age / e.life, 1.0)
			var grown := pow(part, 0.5)
			var wide: float = e.shade * lerpf(0.5, 2.3, grown)
			var sun: Vector3 = fx._sun_way
			e.node.size = Vector3(wide, 14.0, wide)
			e.node.global_position = Vector3(e.at) - Vector3(sun.x, 0, sun.z) / maxf(sun.y, 0.35) * wide * 0.3
			e.node.modulate.a = 0.78 * smoothstep(0.01, 0.1, part) * (1.0 - smoothstep(0.55, 1.0, part)) * clampf(sun.y * 3.0, 0.0, 1.0)
			if part >= 1.0:
				e.node.queue_free()
				_live.remove_at(i)
			continue
		var node: MeshInstance3D = e.node
		var k: float = minf(e.age / e.life, 1.0)
		var eased := 1.0 - (1.0 - k) * (1.0 - k)
		node.scale = Vector3.ONE * lerpf(0.5, float(e.reach), eased)
		node.set_instance_shader_parameter("age", k)
		if e.age >= e.life:
			node.queue_free()
			_live.remove_at(i)

## Everything of this node's still playing (tests: nothing is left behind).
func busy() -> int:
	return _live.size() + _wait.size()

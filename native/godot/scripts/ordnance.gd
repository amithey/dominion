extends RefCounted
## What is fired and how it flies (native/GUNFIRE.md). Two tables:
##
##   GUNS     barrels: how many rounds a burst has and how fast, their speed, their tracers, the flash at the muzzle, the
##            sound, and how the damage of one shot of the unit is shared among the shells that carry it.
##   FLIGHTS  everything with its own body: rockets, missiles, bombs, shells on a high arc, torpedoes, drones. Its path,
##            how it gathers speed, its shape, its motor and what it leaves in the air.
##
## What a round does where it lands is firepower.gd's; how the burst looks, blasts.gd's. A new gun or missile adds a row
## here and names it in GUN_OF or in the call of effects.projectile (opts.flight).

const GUNS := {
	# rounds in a burst, seconds between them, speed (m/s), tracer: length, width (m); every n-th round glows; flash (m)
	"rifle":      {"rounds": 3, "gap": 0.085, "speed": 230.0, "len": 4.5, "width": 0.035, "every": 1, "flash": 0.75, "sound": "rifle", "vol": -7.0},
	"carbine":    {"rounds": 4, "gap": 0.07, "speed": 230.0, "len": 4.0, "width": 0.035, "every": 1, "flash": 0.65, "sound": "carbine", "vol": -8.0},
	"sniper":     {"rounds": 1, "gap": 0.0, "speed": 340.0, "len": 9.0, "width": 0.03, "every": 1, "flash": 1.1, "sound": "sniper", "vol": -4.0, "wake": true},
	"mg":         {"rounds": 6, "gap": 0.065, "speed": 240.0, "len": 5.5, "width": 0.045, "every": 1, "flash": 1.0, "sound": "mg_burst", "vol": -6.0, "spread": 0.8},
	# The rest fire shells: `hits` of them carry the damage between them, the others are seen and do nothing.
	"heavy_mg":   {"rounds": 5, "gap": 0.075, "speed": 230.0, "len": 6.0, "width": 0.07, "every": 1, "flash": 1.6, "sound": "heavy_mg", "vol": -4.0, "hits": 2, "burst": "heavy_mg", "kick": 0.12, "spread": 0.8},
	"autocannon": {"rounds": 5, "gap": 0.11, "speed": 210.0, "len": 6.5, "width": 0.1, "every": 1, "flash": 2.4, "sound": "autocannon", "vol": -2.5, "hits": 3, "burst": "autocannon", "kick": 0.3, "spread": 0.7},
	"flak":       {"rounds": 10, "gap": 0.045, "speed": 260.0, "len": 7.0, "width": 0.09, "every": 1, "flash": 2.2, "sound": "flak", "vol": -3.0, "hits": 2, "burst": "autocannon", "kick": 0.2, "spread": 1.8, "airburst": true},
	"tank":       {"rounds": 1, "gap": 0.0, "speed": 210.0, "len": 9.0, "width": 0.16, "every": 1, "flash": 6.4, "sound": "cannon", "vol": 0.0, "hits": 1, "burst": "shell", "kick": 1.4, "brake": true, "wake": true},
	"naval":      {"rounds": 1, "gap": 0.0, "speed": 180.0, "len": 7.0, "width": 0.18, "every": 1, "flash": 7.2, "sound": "naval_gun", "vol": 1.0, "hits": 1, "burst": "shell", "kick": 0.7, "wake": true},
	"naval_fast": {"rounds": 3, "gap": 0.24, "speed": 190.0, "len": 6.0, "width": 0.13, "every": 1, "flash": 4.6, "sound": "naval_fast", "vol": -3.0, "hits": 3, "burst": "autocannon", "kick": 0.5, "spread": 0.8},
	"railgun":    {"rounds": 1, "gap": 0.0, "speed": 700.0, "len": 60.0, "width": 0.16, "every": 1, "flash": 5.0, "sound": "railgun", "vol": 1.0, "hits": 1, "burst": "railgun", "kick": 0.7, "wake": true},
}
const GUN_OF := {"soldier": "rifle", "medic": "carbine", "scoutTeam": "carbine", "commando": "carbine", "ctsGolden": "carbine", "sniper": "sniper",
	"machineGunTeam": "mg", "robotDog": "heavy_mg", "apc": "heavy_mg", "bushmaster": "heavy_mg", "heavyAPC": "heavy_mg", "mineLayer": "heavy_mg", "recoveryVehicle": "heavy_mg",
	"heavyLift": "heavy_mg", "ifv": "autocannon", "reconVehicle": "autocannon", "combatUGV": "autocannon", "aaVehicle": "flak", "gunboat": "autocannon",
	"landingShip": "autocannon", "carrier": "flak", "corvette": "naval_fast", "destroyer": "naval", "tank": "tank", "directFire": "tank"}

## Tracers of the armies that shoot Soviet and Chinese ammunition burn green; the others' burn red and orange.
const GREEN := ["russia", "china", "iran", "north_korea", "syria", "iraq", "yemen", "houthis", "afghanistan", "ethiopia", "sudan", "south_sudan", "egypt", "india", "ukraine"]
const GREEN_TRACER := Color(0.42, 1.0, 0.38)
const RED_TRACER := Color(1.0, 0.46, 0.16)

## path: how it goes from the muzzle to the mark
##   arc    a parabola `arc` times the range high          top    climbs, then dives onto the roof
##   bend   leaves the tube at `up`, then turns to the mark  skim   out of its box, down to the sea, in low
##   drop   falls off its rail, then the motor lights      fall   a bomb: keeps the aircraft's way and gathers speed
##   run    in the water or on it
## start: the share of its speed it leaves the tube with. burn: the share of the flight the motor burns (0 no motor).
## trail: metres between puffs, s0, s1 (sizes), life, density, grey.
const FLIGHTS := {
	"missile":   {"path": "arc", "arc": 0.1, "speed": 85.0, "start": 0.45, "burn": 1.0, "body": "agm", "plume": 1.5, "trail": [0.9, 0.25, 1.5, 2.2, 0.5, 0.86], "sound": "missile_launch"},
	"agm":       {"path": "drop", "arc": 0.05, "speed": 46.0, "start": 0.3, "light": 0.12, "burn": 0.75, "body": "agm", "plume": 1.7, "trail": [0.9, 0.22, 1.4, 2.4, 0.5, 0.88], "sound": "missile_launch"},
	"aam":       {"path": "drop", "arc": 0.02, "speed": 60.0, "start": 0.35, "light": 0.08, "burn": 0.8, "body": "aam", "plume": 1.5, "trail": [1.0, 0.18, 1.1, 2.0, 0.45, 0.92], "sound": "missile_launch"},
	"sam":       {"path": "bend", "up": 1.15, "speed": 64.0, "start": 0.3, "burn": 0.7, "body": "sam", "plume": 3.0, "trail": [1.0, 0.45, 2.6, 3.6, 0.62, 0.9], "sound": "missile_launch", "blast": 1.6},
	"manpads":   {"path": "bend", "up": 0.75, "speed": 46.0, "start": 0.22, "light": 0.07, "burn": 0.8, "body": "manpads", "plume": 1.2, "trail": [0.9, 0.16, 1.1, 2.4, 0.45, 0.92], "sound": "rocket_launch", "blast": 0.6},
	"atgm":      {"path": "top", "arc": 0.2, "speed": 62.0, "start": 0.28, "light": 0.08, "burn": 0.7, "body": "atgm", "plume": 1.1, "trail": [0.8, 0.14, 0.9, 1.8, 0.36, 0.92], "sound": "rocket_launch", "blast": 0.7},
	"asm":       {"path": "skim", "up": 0.6, "speed": 32.0, "start": 0.3, "burn": 1.0, "body": "asm", "plume": 2.2, "trail": [1.0, 0.4, 2.0, 2.8, 0.5, 0.86], "sound": "missile_launch", "blast": 1.5},
	"rocket":    {"path": "arc", "arc": 0.05, "speed": 72.0, "start": 0.55, "burn": 0.6, "body": "rocket", "plume": 1.1, "trail": [0.8, 0.18, 1.0, 1.6, 0.42, 0.84], "sound": "rocket_launch", "blast": 0.8},
	"recoilless": {"path": "arc", "arc": 0.02, "speed": 120.0, "start": 1.0, "burn": 0.0, "body": "rocket", "glow": true, "trail": [1.6, 0.12, 0.6, 0.9, 0.25, 0.85], "sound": "rocket_launch", "blast": 1.3},
	"pod":       {"path": "arc", "arc": 0.02, "speed": 95.0, "start": 0.4, "burn": 0.7, "body": "pod", "plume": 1.1, "trail": [0.8, 0.16, 0.95, 1.5, 0.42, 0.88], "sound": "rocket_launch"},
	"mlrs":      {"path": "arc", "arc": 0.24, "speed": 46.0, "start": 0.4, "burn": 0.5, "body": "mlrs", "plume": 3.0, "trail": [1.1, 0.5, 2.8, 3.4, 0.6, 0.82], "sound": "rocket_launch", "blast": 2.0},
	"gmlrs":     {"path": "top", "arc": 0.4, "speed": 50.0, "start": 0.35, "burn": 0.55, "body": "mlrs", "plume": 3.4, "trail": [1.1, 0.5, 3.0, 4.0, 0.62, 0.88], "sound": "missile_launch", "blast": 2.2},
	"tos":       {"path": "arc", "arc": 0.16, "speed": 62.0, "start": 0.45, "burn": 0.6, "body": "mlrs", "plume": 3.0, "trail": [1.1, 0.5, 2.6, 2.8, 0.58, 0.7], "sound": "rocket_launch", "blast": 1.8},
	"howitzer":  {"path": "arc", "arc": 0.32, "speed": 55.0, "start": 1.0, "burn": 0.0, "body": "shell", "glow": true, "trail": [], "sound": "artillery_fire", "whistle": true},
	"mortar":    {"path": "arc", "arc": 0.62, "speed": 34.0, "start": 1.0, "burn": 0.0, "body": "mortar", "trail": [], "sound": "mortar_fire", "whistle": true},
	"bomb":      {"path": "fall", "speed": 0.0, "burn": 0.0, "body": "bomb", "trail": []},
	"torpedo":   {"path": "run", "speed": 26.0, "start": 0.7, "burn": 0.0, "body": "torpedo", "wake": 1.0, "trail": [], "sound": "torpedo_launch"},
	"boat":      {"path": "run", "speed": 30.0, "start": 0.8, "burn": 0.0, "body": "boat", "wake": 1.6, "trail": []},
	"dive":      {"path": "arc", "arc": 0.1, "speed": 46.0, "start": 0.6, "burn": 0.0, "body": "loiterer", "trail": [2.4, 0.1, 0.5, 0.8, 0.16, 0.5], "sound": ""},
	"delta":     {"path": "arc", "arc": 0.1, "speed": 46.0, "start": 0.6, "burn": 0.0, "body": "delta", "trail": [2.4, 0.12, 0.6, 1.0, 0.2, 0.4], "sound": ""},
	"fpv":       {"path": "arc", "arc": 0.2, "speed": 22.0, "start": 1.0, "burn": 0.0, "body": "fpv", "trail": [], "sound": "fpv_launch"},
}
## The flight of a projectile named only by its kind (effects.projectile's first word).
const OF_KIND := {"missile": "missile", "rocket": "rocket", "bomb": "bomb", "shell_arc": "howitzer", "torpedo": "torpedo", "fpv": "fpv"}

static func gun_of(unit: Dictionary) -> Dictionary:
	var key := str(unit.get("key", ""))
	var name: String = GUN_OF.get(key, "")
	if name == "":
		name = GUN_OF.get(preload("res://scripts/additional_factions.gd").base(key), "tank" if unit.get("vehicle", false) else ("naval_fast" if unit.get("naval", false) else ("autocannon" if unit.get("fly", false) else "rifle")))
	return GUNS[name]

static func tracer_colour(w: Node, owner: int) -> Color:
	if w == null or w.map.get("nations") == null or owner < 0 or owner >= w.map.nations.size():
		return RED_TRACER
	return GREEN_TRACER if str(w.map.nations[owner].get("id", "")) in GREEN else RED_TRACER

static func flight(kind: String, opts: Dictionary) -> Dictionary:
	return FLIGHTS[str(opts.get("flight", OF_KIND.get(kind, "missile")))]

## How far along its path a round is after the share `u` of its time: it gathers speed.
static func progress(f: Dictionary, u: float) -> float:
	if f.path == "fall":
		return u
	var b: float = f.get("start", 1.0)
	return u * (b + (1.0 - b) * u)

## Where a round of flight `f` is at the share `k` of its path. p: from, to, dist (as fired), lift (over ground in the
## way), and for a bend `ahead`, the way it left its tube.
static func place(f: Dictionary, p: Dictionary, k: float) -> Vector3:
	var from: Vector3 = p.from
	var to: Vector3 = p.to
	var hump := 4.0 * k * (1.0 - k)
	var pos := from.lerp(to, k)
	match f.path:
		"fall":
			pos.y = lerpf(from.y, to.y, k * k)
			return pos
		"arc":
			pos.y += float(f.arc) * float(p.dist) * hump
		"top":
			pos.y += float(f.arc) * float(p.dist) * 1.9 * k * (1.0 - k * k * k * k)
		"bend":
			var turn: Vector3 = from + Vector3(p.ahead) * float(p.dist) * 0.42
			pos = from.lerp(turn, k).lerp(turn.lerp(to, k), k)
		"skim":
			var out := minf(k / 0.42, 1.0)
			pos.y = lerpf(from.y, to.y, smoothstep(0.12, 0.45, k)) + sin(PI * out) * minf(float(p.dist) * 0.12, 7.0)
		"drop":
			pos.y += float(f.arc) * float(p.dist) * hump - pow(sin(PI * minf(k / 0.5, 1.0)), 2.0) * 1.6
	pos.y += float(p.get("lift", 0.0)) * hump
	return pos

# ---------------------------------------------------------------- bodies

## Each body: its outline from tail to nose as [distance along, radius] in metres, its colour, bands [from, to, colour],
## and fins [distance along, how far out, how long, how many]. Real sizes, a little stout so they read from above.
const BODIES := {
	"agm":      {"line": [[0.0, 0.09], [0.08, 0.12], [1.55, 0.12], [1.8, 0.09], [1.95, 0.0]], "colour": Color("d5d8d6"), "bands": [[1.2, 1.28, Color("c9a227")]], "fins": [[0.1, 0.3, 0.34, 4], [0.95, 0.2, 0.3, 4]]},
	"aam":      {"line": [[0.0, 0.07], [0.06, 0.085], [2.3, 0.085], [2.55, 0.05], [2.7, 0.0]], "colour": Color("e6e8e8"), "bands": [[1.7, 1.78, Color("c9a227")], [0.7, 0.78, Color("8a5a2b")]], "fins": [[0.08, 0.32, 0.4, 4], [1.95, 0.22, 0.24, 4]]},
	"sam":      {"line": [[0.0, 0.17], [0.1, 0.2], [3.3, 0.2], [3.9, 0.12], [4.3, 0.0]], "colour": Color("dfe2dd"), "bands": [[2.6, 2.7, Color("3b4148")]], "fins": [[0.1, 0.4, 0.5, 4], [1.6, 0.24, 1.1, 4]]},
	"manpads":  {"line": [[0.0, 0.05], [0.04, 0.06], [1.25, 0.06], [1.4, 0.04], [1.46, 0.0]], "colour": Color("7c8468"), "bands": [], "fins": [[0.04, 0.13, 0.12, 4]]},
	"atgm":     {"line": [[0.0, 0.07], [0.05, 0.09], [0.95, 0.09], [1.1, 0.085], [1.2, 0.0]], "colour": Color("5c6449"), "bands": [[0.8, 0.86, Color("c9a227")]], "fins": [[0.05, 0.22, 0.16, 4], [0.5, 0.2, 0.3, 4]]},
	"asm":      {"line": [[0.0, 0.17], [0.2, 0.22], [3.5, 0.22], [4.0, 0.14], [4.3, 0.0]], "colour": Color("cfd6da"), "bands": [[2.9, 3.0, Color("b23b2e")]], "fins": [[0.2, 0.42, 0.45, 4], [1.9, 0.62, 0.5, 4]]},
	"rocket":   {"line": [[0.0, 0.05], [0.5, 0.05], [0.62, 0.11], [0.85, 0.11], [1.08, 0.0]], "colour": Color("565d42"), "bands": [], "fins": [[0.0, 0.16, 0.14, 4]]},
	"pod":      {"line": [[0.0, 0.055], [0.05, 0.06], [1.15, 0.06], [1.4, 0.0]], "colour": Color("d0d3c9"), "bands": [[0.95, 1.05, Color("c9a227")]], "fins": [[0.0, 0.17, 0.16, 4]]},
	"mlrs":     {"line": [[0.0, 0.13], [0.1, 0.16], [3.0, 0.16], [3.5, 0.09], [3.75, 0.0]], "colour": Color("69705a"), "bands": [[2.2, 2.3, Color("c9a227")]], "fins": [[0.08, 0.36, 0.4, 4]]},
	"shell":    {"line": [[0.0, 0.09], [0.1, 0.11], [0.5, 0.115], [0.8, 0.07], [1.0, 0.0]], "colour": Color("5b6048"), "bands": [[0.12, 0.17, Color("b87a3a")]], "fins": []},
	"mortar":   {"line": [[0.0, 0.03], [0.22, 0.03], [0.34, 0.09], [0.55, 0.09], [0.8, 0.0]], "colour": Color("4e5440"), "bands": [], "fins": [[0.0, 0.1, 0.13, 6]]},
	"bomb":     {"line": [[0.0, 0.05], [0.5, 0.14], [1.0, 0.24], [1.7, 0.24], [2.2, 0.13], [2.4, 0.0]], "colour": Color("4b5340"), "bands": [[1.85, 1.93, Color("c9a227")]], "fins": [[0.02, 0.34, 0.45, 4]]},
	"torpedo":  {"line": [[0.0, 0.04], [0.35, 0.2], [0.6, 0.26], [4.4, 0.26], [4.8, 0.17], [4.95, 0.0]], "colour": Color("2c3236"), "bands": [[3.9, 4.0, Color("c9a227")]], "fins": [[0.2, 0.32, 0.3, 4]]},
	"loiterer": {"line": [[0.0, 0.06], [0.08, 0.1], [1.4, 0.1], [1.65, 0.0]], "colour": Color("6d7466"), "bands": [], "fins": [[0.15, 0.55, 0.16, 4], [0.95, 0.6, 0.18, 4]]},
	"delta":    {"line": [[0.0, 0.12], [0.2, 0.2], [1.9, 0.18], [2.5, 0.09], [2.7, 0.0]], "colour": Color("8b8f88"), "bands": [], "fins": [[0.0, 1.2, 1.7, 2], [0.0, 0.4, 0.35, 4]]},
	"boat":     {"line": [[0.0, 0.42], [0.3, 0.5], [3.4, 0.46], [4.6, 0.2], [5.1, 0.0]], "colour": Color("3f474d"), "bands": [[2.2, 2.6, Color("1f2427")]], "fins": []},
	"cruise":   {"line": [[0.0, 0.2], [0.2, 0.27], [4.6, 0.27], [5.2, 0.17], [5.5, 0.0]], "colour": Color("b9c0c2"), "bands": [[4.0, 4.1, Color("b23b2e")]], "fins": [[0.05, 0.6, 0.45, 3], [2.3, 1.55, 0.6, 2]]},
	"ballistic": {"line": [[0.0, 0.42], [0.25, 0.46], [6.3, 0.46], [7.0, 0.4], [8.6, 0.06], [8.7, 0.0]], "colour": Color("7f8a72"), "bands": [[6.2, 6.4, Color("2d322c")], [3.2, 3.3, Color("2d322c")]], "fins": [[0.1, 0.85, 0.9, 4]]},
	"brahmos":  {"line": [[0.0, 0.3], [0.25, 0.36], [5.6, 0.36], [5.9, 0.3], [6.15, 0.2], [6.8, 0.0]], "colour": Color("d9dcd8"), "bands": [[4.4, 4.5, Color("b23b2e")], [5.88, 6.05, Color("2b2f33")]], "fins": [[0.1, 0.75, 0.5, 4], [2.2, 0.85, 1.0, 4]]},
	"harm":     {"line": [[0.0, 0.12], [0.06, 0.14], [3.4, 0.14], [3.9, 0.08], [4.15, 0.0]], "colour": Color("e8eae8"), "bands": [[2.6, 2.7, Color("c9a227")], [1.0, 1.1, Color("8a5a2b")]], "fins": [[0.05, 0.36, 0.34, 4], [1.9, 0.56, 0.7, 4]]},
	"iskander": {"line": [[0.0, 0.4], [0.2, 0.46], [4.4, 0.46], [5.3, 0.38], [7.0, 0.07], [7.15, 0.0]], "colour": Color("5d6650"), "bands": [[4.35, 4.5, Color("23271f")], [6.2, 6.4, Color("2d322c")]], "fins": [[0.05, 0.8, 0.6, 4]]},
	"warhead":  {"line": [[0.0, 0.34], [0.12, 0.38], [1.6, 0.16], [2.1, 0.0]], "colour": Color("2f2b28"), "bands": [[1.2, 1.6, Color("4b3a30")]], "fins": [[0.02, 0.5, 0.35, 4]]},
	"stage":    {"line": [[0.0, 0.42], [0.25, 0.46], [6.1, 0.46], [6.2, 0.36], [6.3, 0.0]], "colour": Color("6f7a64"), "bands": [[3.2, 3.3, Color("2d322c")]], "fins": [[0.1, 0.85, 0.9, 4]]},
	"booster":  {"line": [[0.0, 0.2], [0.1, 0.27], [1.3, 0.27], [1.45, 0.0]], "colour": Color("d8d6cc"), "bands": [[0.9, 1.0, Color("2b2f33")]], "fins": [[0.05, 0.45, 0.3, 4]]},
	"hgv":      {"line": [[0.0, 0.3], [0.1, 0.34], [2.2, 0.2], [3.7, 0.0]], "colour": Color("24272a"), "bands": [], "fins": [[0.0, 0.95, 3.1, 2], [0.0, 0.5, 0.5, 2]]},
	"hgvStack": {"line": [[0.0, 0.44], [0.25, 0.5], [5.4, 0.5], [5.9, 0.34], [8.0, 0.2], [9.4, 0.0]], "colour": Color("5e6759"), "bands": [[5.3, 5.5, Color("2d322c")], [5.9, 9.4, Color("24272a")]], "fins": [[0.1, 0.9, 0.9, 4], [5.9, 0.95, 3.1, 2]]},
	"tamir":    {"line": [[0.0, 0.07], [0.05, 0.09], [2.5, 0.09], [2.8, 0.05], [3.0, 0.0]], "colour": Color("dcdcd2"), "bands": [[1.9, 1.98, Color("c9a227")]], "fins": [[0.05, 0.3, 0.32, 4], [2.1, 0.24, 0.22, 4]]},
	"pac3":     {"line": [[0.0, 0.12], [0.06, 0.14], [4.0, 0.14], [4.8, 0.05], [5.0, 0.0]], "colour": Color("d3d6cf"), "bands": [[3.3, 3.4, Color("3b4148")]], "fins": [[0.05, 0.4, 0.4, 4], [2.2, 0.28, 0.9, 4]]},
	"abm":      {"line": [[0.0, 0.26], [0.2, 0.3], [3.4, 0.3], [3.7, 0.22], [5.6, 0.2], [6.4, 0.0]], "colour": Color("e4e6e2"), "bands": [[3.4, 3.6, Color("23282c")], [5.0, 5.1, Color("b23b2e")]], "fins": [[0.05, 0.55, 0.5, 4]]},
}
static var _bodies := {}

## The mesh of a body, nose toward -Z, its middle at the origin.
static func body(name: String) -> ArrayMesh:
	if _bodies.has(name):
		return _bodies[name]
	var def: Dictionary = BODIES[name]
	var line: Array = def.line
	var total: float = line[-1][0]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SIDES := 10
	# The outline is cut where a band begins and ends, so a band has a clean edge.
	var cuts: Array = line.map(func(q): return float(q[0]))
	for band in def.bands:
		cuts.append(float(band[0]))
		cuts.append(float(band[1]))
	cuts.sort()
	var radius := func(at: float) -> float:
		for i in range(line.size() - 1):
			if at <= float(line[i + 1][0]):
				return lerpf(line[i][1], line[i + 1][1], inverse_lerp(line[i][0], line[i + 1][0], at))
		return 0.0
	for i in range(cuts.size() - 1):
		var a: float = cuts[i]
		var b: float = cuts[i + 1]
		if b - a < 0.001:
			continue
		var ra: float = radius.call(a)
		var rb: float = radius.call(b)
		var tint: Color = def.colour
		for band in def.bands:
			if (a + b) * 0.5 > float(band[0]) and (a + b) * 0.5 < float(band[1]):
				tint = band[2]
		st.set_color(tint)
		for s in range(SIDES):
			var u := Vector3(cos(TAU * s / SIDES), sin(TAU * s / SIDES), 0.0)
			var v := Vector3(cos(TAU * (s + 1) / SIDES), sin(TAU * (s + 1) / SIDES), 0.0)
			var za := total * 0.5 - a
			var zb := total * 0.5 - b
			var slope := (ra - rb) / (b - a)
			var quad := [[u * ra + Vector3(0, 0, za), u], [u * rb + Vector3(0, 0, zb), u], [v * rb + Vector3(0, 0, zb), v], [v * ra + Vector3(0, 0, za), v]]
			for j in [0, 1, 2, 0, 2, 3]:
				st.set_normal((quad[j][1] - Vector3(0, 0, slope)).normalized())
				st.add_vertex(quad[j][0])
	# The base, dark: a nozzle.
	st.set_color(Color("191b1c"))
	st.set_normal(Vector3(0, 0, 1))
	for s in range(SIDES):
		for q in [Vector3.ZERO, Vector3(cos(TAU * s / SIDES), sin(TAU * s / SIDES), 0), Vector3(cos(TAU * (s + 1) / SIDES), sin(TAU * (s + 1) / SIDES), 0)]:
			st.add_vertex(q * float(line[0][1]) + Vector3(0, 0, total * 0.5))
	st.set_color(Color(def.colour).darkened(0.28))
	for fin in def.fins:
		var n: int = fin[3]
		for i in range(n):
			var ang := TAU * i / n + (0.0 if n == 2 else (PI / 2.0 if n == 3 else PI / 4.0))
			var out := Vector3(cos(ang), sin(ang), 0)
			var root: float = radius.call(float(fin[0]) + 0.01) * 0.7
			var z0: float = total * 0.5 - float(fin[0])
			var z1: float = z0 - float(fin[2])
			var pts := [out * root + Vector3(0, 0, z0), out * float(fin[1]) + Vector3(0, 0, z0), out * float(fin[1]) + Vector3(0, 0, lerpf(z0, z1, 0.45)), out * root + Vector3(0, 0, z1)]
			st.set_normal(Vector3(-out.y, out.x, 0) if out.x >= 0.0 else Vector3(out.y, -out.x, 0))
			for j in [0, 1, 2, 0, 2, 3]:
				st.add_vertex(pts[j])
	var mesh := st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.5
	mat.metallic = 0.15
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, mat)
	_bodies[name] = mesh
	return mesh

static func body_length(name: String) -> float:
	return float(BODIES[name].line[-1][0])

static var _sheath: QuadMesh
## The glowing air around a body in hypersonic flight (shaders/fx_sheath.gdshader); its scale is radius, heat and length.
static func sheath() -> MeshInstance3D:
	if _sheath == null:
		_sheath = QuadMesh.new()
		_sheath.size = Vector2.ONE
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/fx_sheath.gdshader")
		m.render_priority = 2
		_sheath.material = m
		_sheath.custom_aabb = AABB(Vector3(-1, -1, -0.1), Vector3(2, 2, 1.2))
	var node := MeshInstance3D.new()
	node.name = "Sheath"
	node.mesh = _sheath
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node

static var _plume: QuadMesh
## The flame of a motor `size` metres long, to stand at the tail of a body.
static func plume(size: float) -> MeshInstance3D:
	if _plume == null:
		_plume = QuadMesh.new()
		_plume.size = Vector2.ONE
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/fx_plume.gdshader")
		m.render_priority = 2
		_plume.material = m
		_plume.custom_aabb = AABB(Vector3(-1, -1, -1), Vector3(2, 2, 3))
	var node := MeshInstance3D.new()
	node.name = "Plume"
	node.mesh = _plume
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.scale = Vector3.ONE * size
	return node

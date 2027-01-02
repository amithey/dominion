extends RefCounted
## What the night, the weather and the ground do to those who fight in them (native/FOURTEEN-2027-01.md, 1).
##
##   Sight    Night, fog, rain, snow and blown sand shorten how far a unit sees. At night it depends on whose army it is:
##            one rich in night sights loses little, a poor one almost half. Vehicles and aircraft carry better sights than men.
##   Ground   Rain leaves mud, winter leaves snow. Off the road wheels suffer most, men less, tracks least. A road stays a road.
##   Storms   The two heaviest storms of the year keep helicopters and small drones on the ground. Those in the air finish their
##            work and come home.
##
## The rules follow what is seen: with Weather or Night lighting switched off in Settings there is no weather, or no night, here
## either. Everybody obeys them, rivals too. Nothing is random: the same second of the same map always has the same weather.

const Weather := preload("res://scripts/weather.gd")
const Daylight := preload("res://scripts/daylight.gd")
const Prices := preload("res://scripts/prices.gd")
const Factions := preload("res://scripts/factions.gd")

const TICK := 1.0
const NIGHT := 0.48             # of its sight, lost by one with no night sights at all
const FOG := 0.25
const RAIN := 0.18
const SNOWFALL := 0.25
const SAND := 0.45
const WORST := 0.4              # nobody sees less than this much of what he sees on a clear day
const MUD := {"wheels": 0.30, "foot": 0.12, "tracks": 0.14}
const SNOW := {"wheels": 0.25, "foot": 0.20, "tracks": 0.10}
const GALES := [[78, 116], [550, 580]]   # on daylight.gd's dial, two of weather.gd's spells: the summer storm and the first blizzard
const GALE := 0.7
const GROUNDED := ["helicopter", "gunship", "scoutHelicopter", "heavyLift", "navalHelicopter", "drone"]
const THERMAL := 0.3            # a vehicle's or an aircraft's own sights, added to those of its army

var w: Node
var night := 0.0
var fog := 0.0
var rain := 0.0
var snowfall := 0.0
var sand := 0.0
var mud := 0.0
var snow := 0.0
var gale := false
var asleep := false             # tests of other things: always a clear day
var _t := TICK
var _eyes := {}                 # nation -> how good its night sights are, 0 to 1
var _haze := 1.0                # what the air leaves of everybody's sight

func _init(world: Node) -> void:
	w = world

func update(delta: float) -> void:
	_t += delta
	if _t < TICK: return
	_t = 0.0
	read()

## The weather of this second.
func read() -> void:
	var was := gale
	var s := Weather.sample(w.game_time, w.climate, int(w.map.get("mapSeed", 7)))
	var on: bool = w.weather_enabled and not asleep
	var state: Vector4 = s.state
	night = float(s.night) if w.night_enabled and not asleep else 0.0
	rain = state.x if on else 0.0
	snowfall = state.y if on else 0.0
	sand = state.z if on else 0.0
	fog = float(s.haze) if on else 0.0
	snow = clampf(Daylight.season(Daylight.dial(w.game_time)).x, 0.0, 1.0) * smoothstep(0.38, 0.88, w.climate.y) if on else 0.0
	mud = float(s.wet) * (1.0 - snow) if on else 0.0   # (frozen ground carries)
	_haze = (1.0 - FOG * fog) * (1.0 - RAIN * rain) * (1.0 - SNOWFALL * snowfall) * (1.0 - SAND * sand)
	gale = on and maxf(rain, maxf(snowfall, sand)) > GALE * 0.6 and in_gale(w.game_time)
	if gale and not was and w.game_over == "" and w.hud != null and w.units.any(func(u): return int(u.owner) == 0 and not u.dead and u.key in GROUNDED):
		w.hud.notice("A %s: helicopters and small drones stay on the ground until it passes." % gale_name())

func in_gale(seconds: float) -> bool:
	var front := fposmod(Daylight.dial(seconds) - float(posmod(int(w.map.get("mapSeed", 7)) * 17, 23)), Daylight.YEAR)
	return GALES.any(func(g): return front >= g[0] and front <= g[1])

func gale_name() -> String:
	return "sandstorm" if sand > maxf(rain, snowfall) else ("blizzard" if snowfall > rain else "thunderstorm")

# ---------------------------------------------------------------- sight

## How good the night sights of nation `id` are: 0 for the poorest army, 1 for the richest.
func eyes(id: int) -> float:
	if not _eyes.has(id):
		_eyes[id] = clampf((float(Prices.LEVEL.get(Factions.identity(w, id), 0.5)) - 0.2) / 0.6, 0.0, 1.0)
	return _eyes[id]

## What is left of the sight of `u`, 1 on a clear day.
func sight_mult(u: Dictionary) -> float:
	if night <= 0.01 and _haze > 0.995: return 1.0
	var good := eyes(int(u.owner)) * 0.8 + (THERMAL if u.get("vehicle", false) or u.get("fly", false) or u.get("naval", false) else 0.0)
	if preload("res://scripts/refits.gd").sees_in_the_dark(u): good = 1.0
	var m := (1.0 - NIGHT * night * (1.0 - minf(good, 0.92))) * _haze
	if u.get("naval", false): m = lerpf(m, 1.0, 0.5)   # radar looks through most of it
	return maxf(m, WORST)

# ---------------------------------------------------------------- ground

static func gait(u: Dictionary) -> String:
	if not u.get("vehicle", false): return "foot"
	return "tracks" if not (u.get("tracks", []) as Array).is_empty() else "wheels"

## What the ground leaves of the pace of `u`, 1 on dry ground and on any road.
func pace_mult(u: Dictionary) -> float:
	if mud < 0.05 and snow < 0.05 or u.has("rail"): return 1.0
	# Once a second and a bit, each at its own moment: the roads near a unit are many.
	if w.game_time >= float(u.get("_ground_until", -1.0)) or w.game_time < float(u.get("_ground_until", -1.0)) - 3.0:
		u._ground_until = w.game_time + randf_range(0.9, 1.5)
		u._ground = 1.0 if w.get("drills") != null and w.drills.on_road(u.node.position) else off_road(gait(u))
	return u._ground

func off_road(kind: String) -> float:
	return (1.0 - float(MUD[kind]) * mud) * (1.0 - float(SNOW[kind]) * snow)

# ---------------------------------------------------------------- storms

## Why `u` cannot take off now, or "".
func grounded(u: Dictionary) -> String:
	return "A %s keeps it on the ground. It can fly in about %d s." % [gale_name(), ceili(passes_in())] if gale and u.key in GROUNDED else ""

func passes_in() -> float:
	var left := 0.0
	while left < 400.0 and in_gale(w.game_time + left): left += 5.0
	return left

# ---------------------------------------------------------------- words

## The line of a selection card: only what matters to these units now.
func line(units: Array) -> String:
	var said := []
	var mine: Array = units.filter(func(u): return not u.dead and int(u.owner) == 0)
	if mine.is_empty(): return ""
	var see: float = mine.map(func(u): return sight_mult(u)).min()
	if see < 0.95: said.append("%s: sees %d%% as far" % [air(), roundi(see * 100.0)])
	var ground: Array = mine.filter(func(u): return not u.get("fly", false) and not u.get("naval", false))
	if not ground.is_empty():
		var go: float = ground.map(func(u): return off_road(gait(u))).min()
		if go < 0.95: said.append("%s: %d%% of its speed off the road" % ["Snow" if snow > mud else "Mud", roundi(go * 100.0)])
	if gale and mine.any(func(u): return u.key in GROUNDED): said.append("%s: no take-off" % gale_name().capitalize())
	return "  ·  ".join(PackedStringArray(said))

## The air now, in a word or two.
func air() -> String:
	var worst := [[night * 0.48, "Night"], [fog * FOG, "Fog"], [rain * RAIN, "Rain"], [snowfall * SNOWFALL, "Snowfall"], [sand * SAND, "Blown sand"]].filter(func(p): return p[0] > 0.04)
	worst.sort_custom(func(a, b): return a[0] > b[0])
	return "Clear" if worst.is_empty() else (str(worst[0][1]) if worst.size() == 1 else "%s and %s" % [worst[0][1], str(worst[1][1]).to_lower()])

## For the tooltip of the calendar.
func report() -> String:
	var out := "Now: %s" % air().to_lower()
	if mud > 0.3 or snow > 0.3: out += ", %s off the roads" % ("snow" if snow > mud else "mud")
	return out + ". Night, fog and storms shorten sight; mud and snow slow what leaves the road."

func capture() -> Dictionary: return {}
func restore(_data: Dictionary) -> void:
	_eyes.clear()
	read()

extends RefCounted
## Screens that open during a campaign (CLARITY-2026-12-28.md): a screen or a tab is shown once the nation can do something
## with it, and one line says that it has opened. The rest of the game does not wait for this: rivals, events and rules run
## as they always did. Settings, Game, Screens shows everything from the first minute, and so do matches without the era
## ladder (progression.gd).

const Progression := preload("res://scripts/progression.gd")
## key -> [what it is called, what it is for, the era that opens it]
const SCREENS := {
	"intel": ["Intelligence (I)", "You can train spies now, and catch the ones sent against you.", 1],
	"missile": ["Missiles (P)", "You can build a silo now: this is where you choose a missile and its target.", 2],
	"space": ["Space, a tab of Intelligence (I)", "Satellites are within your reach.", 3],
	"great": ["Great works, a tab of National Works (N)", "Your country can build for the ages now.", 3],
	"nuclear": ["Nuclear, a tab of Defence (K)", "Nuclear weapons concern you now.", 4],
	"ai": ["AI, a tab of Defence (K)", "Artificial intelligence is within your reach.", 4],
}
const EVERY := 1.0

var w: Node
var _open := {}
var _started := false
var _tick := 0.0

func _init(world: Node) -> void:
	w = world

## Whether the screen or tab `key` is shown.
func open(key: String) -> bool:
	if not SCREENS.has(key) or w.all_screens or not Progression.on(w): return true
	if not _open.get(key, false) and _possible(key): _open[key] = true
	return _open.get(key, false)

func _possible(key: String) -> bool:
	if w.economy == null or w.defcon == null or w.missiles == null or w.espionage == null: return false   # the world is still being made
	if Progression.era_of(w, 0) >= int(SCREENS[key][2]): return true
	var e: Node = w.economy
	match key:
		"intel": return e.standing("intelAgency") > 0 or not w.espionage.agents.is_empty()
		"missile": return e.standing("missileSilo") > 0 or w.missiles.stored("conventional") + w.missiles.stored("nuclear") + w.missiles.stored("special") + w.missiles.total_for("tactical") > 0
		"space": return w.get("space") != null and not w.space.bonuses().is_empty()
		"great": return w.buildings.any(func(b): return b.owner == 0 and not b.dead and w.GreatWorks.is_work(b.key))
		"nuclear": return w.defcon.level() < 5 or e.standing("strategicComplex") > 0 or w.missiles.stored("nuclear") > 0
		"ai": return e.standing("aiDataCenter") > 0 or w.directorate != null and w.directorate.level(0) > 0
	return false

static func when(key: String) -> String:
	return Progression.ERA_NAMES[int(SCREENS[key][2])]

## The tabs of a window without the ones that have not opened; the one that is open stays. `keys`: tab -> key here.
func tabs(list: Array, keys: Dictionary, now: String) -> Array:
	return list.filter(func(t): return not keys.has(t[1]) or t[1] == now or open(keys[t[1]]))

## What is still to come in a window, in a line; "" when nothing is.
func later(keys: Dictionary) -> String:
	var out := PackedStringArray()
	for t in keys:
		if not open(keys[t]): out.append("%s in the %s" % [str(SCREENS[keys[t]][0]).get_slice(",", 0).get_slice(" (", 0), when(keys[t])])
	return "" if out.is_empty() else "Opens later: %s." % ", ".join(out)

## Why a screen of the rail does not open yet.
func reason(key: String) -> String:
	return "%s opens in the %s. Settings, Game, Screens shows every screen from the start." % [str(SCREENS[key][0]).get_slice(" (", 0), when(key)]

func update(delta: float) -> void:
	_tick -= delta
	if _tick > 0.0: return
	_tick = EVERY
	for key in SCREENS:
		var was: bool = _open.get(key, false)
		if open(key) and not was and _open.get(key, false) and _started:
			w.hud.notice("New screen: %s. %s" % [SCREENS[key][0], SCREENS[key][1]])
	_started = true
	w.hud.show_screens()

## After loading a game or starting a match: what is open already is no news.
func reset() -> void:
	_open.clear()
	_started = false
	_tick = 0.0

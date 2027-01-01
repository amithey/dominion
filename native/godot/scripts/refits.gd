extends RefCounted
## Units already in service are improved, not only replaced (native/FOURTEEN-2027-01.md, 6).
##
## A unit that stands by the building that makes its kind, in supply and out of the fight, can be given a kit. It costs a share of the
## unit's price and takes half a minute; the unit keeps its experience, its name and its damage. A unit has room for two kits.
## The work goes on only while the unit stays near and nobody shoots at it. Rivals refit their own.
##
## In the unit: refits = the kits it has; refitting = {kit, left, cost}.

const Base := preload("res://scripts/additional_factions.gd")
const TIME := 30.0
const ROOM := 2
const REACH := 70.0
const CALM := 12.0              # seconds since it was last hit
const TICK := 0.5
const RIVAL_EVERY := 50.0
const RIVAL_PURSE := 1800.0     # a rival with less has better uses for it

## name, who can have it, its price as a share of the unit's, what it gives, in the words of the card
const KITS := {
	"sights": ["Thermal sights", "ground", 0.12, "Sees at night as by day"],
	"armour": ["Add-on armour", "armour", 0.25, "Health +18%, speed -5%"],
	"cage": ["Anti-drone cage", "armour", 0.10, "Drones do 40% less damage to it"],
	"guided": ["Guided rounds", "guns", 0.30, "Damage +15%, range +8%"],
	"pod": ["Targeting pod", "strike", 0.15, "Damage +12%"],
	"decoys": ["Missile decoys", "air", 0.10, "Air defence does 25% less damage to it"],
	"closein": ["Close-in guns", "ships", 0.12, "Missiles and drones do 30% less damage to it"],
}
const DRONES := ["drone", "loiterer", "fpvTeam", "shahed", "harop", "akinci", "wingman", "heavyBomberDrone", "carrierDrone", "coastalDrone", "seaDrone"]
const MADE_AT := {"foot": ["barracks"], "ground": ["tankFactory"], "air": ["airfield", "helipad"], "ships": ["shipyard"]}

var w: Node
var _t := 0.0
var asleep := false             # tests: the rivals refit nothing
var _rival := {}                # nation -> seconds to its next refit

func _init(world: Node) -> void:
	w = world

# ---------------------------------------------------------------- who, what and where

static func arm(u: Dictionary) -> String:
	if u.get("fly", false): return "air"
	if u.get("naval", false): return "ships"
	return "ground" if u.get("vehicle", false) else "foot"

static func fits(u: Dictionary, kit: String) -> bool:
	if u.dead or float(u.dmg) <= 0.0 or u.has("convoy") or u.key == "worker" or kit in u.get("refits", []): return false
	var a := arm(u)
	match str(KITS[kit][1]):
		"ground": return a in ["foot", "ground"]
		"armour": return a == "ground"
		"guns": return a == "ground" and (Base.base(u.key) in ["artillery", "mlrs", "himars"] or u.key in preload("res://scripts/war_tools.gd").GUNS)
		"strike": return a == "air" and not Base.base(u.key) in DRONES
		"air": return a == "air"
		_: return a == "ships"

func price(u: Dictionary, kit: String) -> int:
	var cost: Dictionary = w.unit_defs.get(u.key, {}).get("cost", {})
	if int(u.owner) == 0: cost = w.research.unit_cost(u.key, cost)
	return maxi(10, roundi(float(cost.get("money", 100.0)) * float(KITS[kit][2]) / 5.0) * 5)

## The building where it is done, or null.
func shop(u: Dictionary) -> Variant:
	for b in w.buildings:
		if int(b.owner) != int(u.owner) or not b.built or b.dead or not b.key in MADE_AT[arm(u)] or not b.get("supplied", true) or w.disabled(b): continue
		if Vector2(b.root.position.x - u.node.position.x, b.root.position.z - u.node.position.z).length() <= REACH: return b
	return null

func calm(u: Dictionary) -> bool:
	return w.game_time - float(u.get("last_hit", -100.0)) > CALM and not (u.get("fly", false) and not w.AirOperations.on_ground(u))

## Why `u` cannot have `kit` now, "" when it can.
func problem(u: Dictionary, kit: String) -> String:
	if not fits(u, kit): return "It has no use for that."
	if u.has("refitting"): return "It is being refitted already."
	if u.get("refits", []).size() >= ROOM: return "No room: a unit carries two kits."
	if shop(u) == null: return "Bring it to a supplied %s." % {"foot": "Barracks", "ground": "Tank Factory", "air": "Airfield or Helipad", "ships": "Shipyard"}[arm(u)]
	if not calm(u): return "Not under fire, and not in the air."
	return ""

## Kits that one of `list` could have here and now: [kit, who, price of all].
func offers(list: Array) -> Array:
	var out := []
	for kit in KITS:
		var who := list.filter(func(u): return problem(u, kit) == "")
		if not who.is_empty(): out.append([kit, who, who.reduce(func(a, u): return a + price(u, kit), 0)])
	return out

## Starts on as many as the money is there for. How many.
func order(list: Array, kit: String) -> int:
	var n := 0
	for u in list:
		if problem(u, kit) != "": continue
		var cost := price(u, kit)
		if int(u.owner) == 0:
			if not w.economy.pay({"money": float(cost)}): break
		u.refitting = {"kit": kit, "left": TIME, "cost": cost}
		n += 1
	return n

func cancel(list: Array) -> int:
	var n := 0
	for u in list:
		if not u.has("refitting"): continue
		if int(u.owner) == 0: w.economy.refund({"money": float(u.refitting.cost)})
		u.erase("refitting")
		n += 1
	return n

## What a card says about the kits of `u`.
func line(u: Dictionary) -> String:
	var said := PackedStringArray()
	for kit in u.get("refits", []): said.append("%s (%s)" % [KITS[kit][0], str(KITS[kit][3]).to_lower()])
	if u.has("refitting"):
		said.append("%s in %d s" % [KITS[u.refitting.kit][0], ceili(u.refitting.left)] if shop(u) != null and calm(u) else "%s waits: stay by the base, out of the fight" % KITS[u.refitting.kit][0])
	return "" if said.is_empty() else "Refits: " + ", ".join(said)

# ---------------------------------------------------------------- the work

func update(delta: float) -> void:
	_t += delta
	if _t < TICK: return
	var dt := _t
	_t = 0.0
	var done := {}
	for u in w.units:
		if not u.has("refitting") or u.dead: continue
		if shop(u) == null or not calm(u): continue
		u.refitting.left -= dt
		if u.refitting.left > 0.0: continue
		var kit: String = u.refitting.kit
		u.erase("refitting")
		fit(u, kit)
		if int(u.owner) == 0: done[kit] = int(done.get(kit, 0)) + 1
	for kit in done:
		w.hud.notice("%s fitted to %d unit%s." % [KITS[kit][0], done[kit], "" if done[kit] == 1 else "s"])
	_rivals(dt)

## The kit goes on. The numbers of the unit itself change here; what depends on the enemy is asked in taken_mult.
func fit(u: Dictionary, kit: String) -> void:
	u.refits = u.get("refits", []) + [kit]
	match kit:
		"armour":
			u.max_hp *= 1.18
			u.hp *= 1.18
			u.speed *= 0.95
		"guided": u.range *= 1.08

static func sees_in_the_dark(u: Dictionary) -> bool:
	return u.has("refits") and "sights" in u.refits

static func damage_mult(source: Dictionary) -> float:
	if not source.has("refits"): return 1.0
	return (1.15 if "guided" in source.refits else 1.0) * (1.12 if "pod" in source.refits else 1.0)

static func taken_mult(u: Dictionary, source: Dictionary) -> float:
	if not u.has("refits"): return 1.0
	var by := str(source.get("key", ""))
	var drone: bool = by in DRONES or Base.base(by) in DRONES
	var m := 1.0
	if drone and "cage" in u.refits: m *= 0.6
	if "decoys" in u.refits and by in preload("res://scripts/war_tools.gd").AIR_DEFENCE: m *= 0.75
	if "closein" in u.refits and (drone or by == "missile" or str(source.get("munition", "")) in ["missile", "guided", "kamikaze"]): m *= 0.7
	return m

## A rival with money to spare improves what stands by its own works: the most experienced first.
func _rivals(dt: float) -> void:
	if w.ai == null or asleep: return
	for n in w.ai.nations:
		_rival[n.id] = float(_rival.get(n.id, RIVAL_EVERY * randf_range(0.5, 1.5))) - dt * float(n.speed)
		if _rival[n.id] > 0.0: continue
		_rival[n.id] = RIVAL_EVERY * randf_range(0.8, 1.3)
		if n.defeated or float(n.money) < RIVAL_PURSE: continue
		var own: Array = w.units.filter(func(u): return int(u.owner) == int(n.id) and not u.dead and not u.has("refitting") and u.get("refits", []).size() < ROOM and u.get("enemy") == null)
		own.sort_custom(func(a, b): return float(a.get("xp", 0.0)) > float(b.get("xp", 0.0)))
		for u in own.slice(0, 12):
			var kits: Array = KITS.keys().filter(func(k): return problem(u, k) == "")
			if kits.is_empty(): continue
			var kit: String = kits[randi() % kits.size()]
			n.money -= price(u, kit)
			order([u], kit)
			break

# ---------------------------------------------------------------- saves (the kits themselves are kept with the unit: save.gd)

func capture() -> Dictionary: return {}

func restore(_data: Dictionary) -> void: _rival.clear()

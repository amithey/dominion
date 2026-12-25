extends RefCounted
## Joint command (native/THREE-LEVELS.md, levels 2 and 3): an ally puts part of its army under your orders.
##
## Its troops become a division on your order of battle. It takes every order yours do, and strikes harder beside one of
## yours (`TOGETHER`). It is lent, not given: `faith` falls when its men die while yours stand by, when it is starved or cut off,
## and rises with towns taken and with your troops fighting at its side. Below `LEAVES` the ally calls it home; its
## government does not forget how you used it.
##
## It fights whom its nation fights. Ask it into another war, and its government answers first.

const COST := 10.0
const SHARE := 0.6
const LEAVES := 22.0
const TOGETHER := 0.08
const NEAR := 90.0

var w: Node
var _t := 0.0

func _init(world: Node) -> void:
	w = world

func lent() -> Array:
	return w.divisions.all.filter(func(d): return d.has("joint"))

func of_ally(id: int) -> Dictionary:
	for d in lent():
		if int(d.owner) == id: return d
	return {}

func free_army(id: int) -> Array:
	return w.units.filter(func(u): return int(u.owner) == id and w.divisions.fit(u) and float(u.dmg) > 0.0 and u.get("enemy") == null and u.get("garrison_building") == null and not u.has("general"))

func blocked(id: int) -> String:
	var d: Node = w.diplomacy
	if not d.allied(0, id): return "Only an ally lends you its troops."
	if not of_ally(id).is_empty(): return "Its troops are under your command."
	if w.standoffs.credibility_of(0) < 40.0: return "Your word is not worth enough (credibility 40)."
	if float(w.standoffs.influence[0]) < COST: return "Not enough influence"
	if free_army(id).size() < w.divisions.FEWEST + 1: return "It has no troops to spare."
	return ""

func ask(id: int) -> String:
	var why := blocked(id)
	if why != "": return why
	var men := free_army(id)
	for u in men: w.divisions._loose(u)
	w.divisions._sweep()
	men.sort_custom(func(a, b): return w.divisions.power([a]) > w.divisions.power([b]))
	men = men.slice(0, clampi(roundi(men.size() * SHARE), w.divisions.FEWEST, 14))
	var d: Dictionary = w.divisions.form(men, id)
	if d.is_empty(): return "Its staff cannot spare a headquarters."
	w.standoffs._spend(0, COST)
	d.joint = 0
	d.auto = false
	d.faith = clampf(45.0 + w.diplomacy.rel(0, id) * 0.3, 40.0, 80.0)
	d.count = men.size()
	d.name = "%s %s" % [w.diplomacy.name_of(id), d.name]
	w.hud.notice("%s puts %d units under your command: %s, on your order of battle." % [w.diplomacy.name_of(id), men.size(), d.name], w.divisions.centre(d))
	return ""

func release(d: Dictionary, why := "") -> void:
	d.erase("joint")
	d.plan = {}
	if why != "": w.hud.notice(why, w.divisions.centre(d))
	var home = w.divisions._nearest_home(int(d.owner), w.divisions.centre(d)) if not w.divisions.members(d).is_empty() else null
	if home != null and not d.has("lift"): w.order_move(w.divisions.members(d), home, false)
	if not d.has("lift"): w.divisions.disband(d)

## "" or why the ally will not strike at `foe`.
func refuses(d: Dictionary, foe: int) -> String:
	if not d.has("joint") or foe < 0 or foe == int(d.owner) or w.hostile(int(d.owner), foe): return ""
	if foe == 0: return "Its troops will not march on your own land."
	return "%s is not at war with %s. Ask it to join the war first." % [w.diplomacy.name_of(int(d.owner)), w.diplomacy.name_of(foe)]

func join_war(id: int, foe: int) -> String:
	return w.diplomacy.request_joint_war(id, foe)

## A division of yours close by when an allied one strikes, or the other way round (divisions.execute).
func bonus(d: Dictionary, at: Vector3) -> float:
	for o in w.divisions.all:
		if o.id == d.id or int(o.owner) == int(d.owner) or not (o.has("joint") or d.has("joint")) or not (o.owner == 0 or o.has("joint")): continue
		var goal = o.plan.get("at", o.goal)
		if goal != null and goal.distance_to(at) < NEAR and (not o.plan.is_empty() or o.order in w.divisions.OFFENSIVE): return TOGETHER
	return 0.0

func update(delta: float) -> void:
	_t += delta
	if _t < 2.0: return
	var dt := _t
	_t = 0.0
	for d in lent():
		var id := int(d.owner)
		var who: String = w.diplomacy.name_of(id)
		if not w.diplomacy.allied(0, id):
			release(d, "The alliance is over: %s takes its troops back." % who)
			continue
		if d.has("lift"): continue
		var men: Array = w.divisions.members(d)
		var here: Vector3 = w.divisions.centre(d)
		var beside: bool = w.divisions.of(0).any(func(o): return not o.has("lift") and w.divisions.centre(o).distance_to(here) < NEAR)
		var fell: int = maxi(0, int(d.count) - men.size())
		d.count = men.size()
		d.faith = float(d.faith) - fell * (1.5 if beside else 4.0)
		if d.cut or float(d.supply) < 20.0: d.faith = float(d.faith) - dt * 0.35
		var fighting: bool = men.any(func(u): return u.get("enemy") != null)
		if fighting and beside: d.faith = float(d.faith) + dt * 0.12
		d.faith = clampf(float(d.faith), 0.0, 100.0)
		if float(d.faith) < LEAVES:
			w.diplomacy.change(0, id, -14.0)
			release(d, "%s calls its troops home: you spent its men too freely." % who)

## A town that falls near them is their success too (towns.capture_town).
func town_taken(town: Dictionary, by: int) -> void:
	for d in lent():
		if (by == 0 or by == int(d.owner)) and w.divisions.centre(d).distance_to(town.root.position) < NEAR * 1.5: d.faith = minf(100.0, float(d.faith) + 12.0)

func capture() -> Dictionary:
	return {}   # it is all in the divisions (d.joint, d.faith, d.count)

func restore(_data: Dictionary) -> void: pass
func clear() -> void: pass

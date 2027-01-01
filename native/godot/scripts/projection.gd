extends RefCounted
## Reach beyond your own land (native/THREE-LEVELS.md, levels 2 and 3): lifts, bases abroad, blockades.
##
##   Lifts       A division crosses by sea or air. It gathers at a port or an airfield, boards, and is one target on the way:
##               air defence, fighters and warships it passes take men from it, an escort halves that. Vehicles land by air
##               only at an airfield or a base; infantry can drop on open ground. A landing costs organisation.
##   Bases       A friendly government lends you ground for a rent: leave to cross its land, a place where lifts land, troops
##               heal and divisions are supplied. Its enemies resent it, and it can be taken back.
##   Blockades   Warships off a nation's coast, declared in public. Its sea trade stops and its income falls with every ship
##               on station; it weighs in a crisis and at the peace table. Without cause the world disapproves, and a proud
##               government answers with war. Ships that leave end it, at the price of your word.
##
## A lift lives in its division (d.lift) and is saved with it. The rivals lift divisions, keep bases with their friends and
## blockade by the same rules.

const Costs := preload("res://scripts/war_costs.gd")
const Airlift := preload("res://scripts/airlift.gd")
const Command := preload("res://scripts/ai_command.gd")
const KINDS := {
	"sealift": {"name": "By sea", "from": ["port", "shipyard"], "need": "a port or a shipyard", "speed": 11.0, "money": 12.0, "oil": 2.0, "org": 18.0, "model": "landingShip", "high": 0.0, "each": 10},
	"airlift": {"name": "By air", "from": ["airfield"], "need": "an airfield", "speed": 34.0, "money": 30.0, "oil": 5.0, "org": 12.0, "model": "heavyLift", "high": 26.0, "each": 6},
}
const GATHER := 95.0            # how far from the port or airfield a division may stand
const BOARD_TIME := 40.0        # who has not reached it by then stays behind
const LANDING := 70.0           # a base or an airfield this near the goal receives vehicles by air
const BASE_COST := 20.0         # influence
const BASE_RENT := 1.4          # money a second
const BASE_REACH := 38.0
const BLOCKADE_COST := 12.0
const STATION := 85.0
const FEWEST_SHIPS := 2
const HURT := 0.35              # of income, at full strength

var w: Node
var bases: Array = []           # {id, host, owner, at, name, node, since, warned}
var _way := {}                  # the last sea route looked for: {key, route}
var blockades: Array = []       # {by, on, at, since, strength, empty, asked}
var _models := {}               # division id -> the craft you see
var _t := 0.0
var _serial := 0
var _next_ai := 300.0

func _init(world: Node) -> void:
	w = world

func enabled() -> bool:
	return w.towns.enabled()

# ---------------------------------------------------------------- lifts

func gate_near(owner: int, kind: String, at: Vector3, reach: float) -> Vector3:
	var best := Vector3.INF
	for b in w.buildings:
		if int(b.owner) == owner and b.built and not b.dead and b.key in KINDS[kind].from and b.root.position.distance_to(at) < minf(reach, best.distance_to(at) if best != Vector3.INF else INF): best = b.root.position
	for b in bases:
		if int(b.owner) == owner and (kind == "airlift" or b.coast) and b.at.distance_to(at) < minf(reach, best.distance_to(at) if best != Vector3.INF else INF): best = b.at
	return best

## "" or why division `d` cannot go to `to` this way.
func lift_blocked(d: Dictionary, kind: String, to: Vector3) -> String:
	var row: Dictionary = KINDS[kind]
	if d.has("lift"): return "%s is on its way already." % d.name
	var men: Array = w.divisions.members(d)
	if men.is_empty(): return "Nobody is left in %s." % d.name
	if gate_near(d.owner, kind, w.divisions.centre(d), GATHER) == Vector3.INF: return "%s needs %s of yours, or a base, within %d m." % [d.name, row.need, int(GATHER)]
	if to == Vector3.INF: return ""
	if w.height_at(to.x, to.z) < float(w.map.seaLevel) + 0.4: return "Point at land."
	var host: int = w.territory.owner_at(to)
	if not w.passage.free_to_cross(d.owner, host) and base_at(d.owner, to).is_empty(): return "%s has not given you leave to land there: ask for passage, or for a base." % w.diplomacy.name_of(host)
	if kind == "sealift":
		if not w.coast_near(to, 45.0): return "Ships can only land troops near the sea."
		if sea_way(gate_near(d.owner, kind, w.divisions.centre(d), GATHER), to).is_empty(): return "No sea joins the two places."
	elif gate_near(d.owner, kind, to, LANDING) == Vector3.INF and men.any(func(u): return u.get("vehicle", false)): return "Its vehicles need an airfield or a base of yours at the other end. Infantry can drop anywhere."
	var price := lift_cost(d, kind)
	if not Costs.can_pay(w, d.owner, price.money, price.oil): return "The lift costs $%d and %d oil." % [price.money, price.oil]
	return ""

func lift_cost(d: Dictionary, kind: String) -> Dictionary:
	var n: int = w.divisions.members(d).size()
	return {"money": ceili(n * KINDS[kind].money), "oil": ceili(n * KINDS[kind].oil)}

func lift_time(d: Dictionary, kind: String, to: Vector3) -> float:
	var way := lift_way(d, kind, to)
	return BOARD_TIME * 0.5 + length(way) / float(KINDS[kind].speed)

func lift_way(d: Dictionary, kind: String, to: Vector3) -> Array:
	var from: Vector3 = w.divisions.centre(d)
	var gate := gate_near(d.owner, kind, from, GATHER)
	var sea := sea_way(gate, to) if kind == "sealift" and gate != Vector3.INF else []
	return sea if not sea.is_empty() else [from, to]

## What can reach the way a lift would take, of what you can see: a number for the plan.
func lift_danger(owner: int, kind: String, way: Array) -> int:
	var n := 0
	for t in _threats(owner, kind):
		if owner == 0 and w.fog != null and not w.fog.shows(t[2]): continue
		for i in range(1, way.size()):
			if Geometry3D.get_closest_point_to_segment(t[0], way[i - 1], way[i]).distance_to(t[0]) < float(t[1]):
				n += 1
				break
	return n

func order_lift(d: Dictionary, kind: String, to: Vector3) -> String:
	var why := lift_blocked(d, kind, to)
	if why != "": return why
	var price := lift_cost(d, kind)
	Costs.pay(w, d.owner, price.money, price.oil)
	var gate := gate_near(d.owner, kind, w.divisions.centre(d), GATHER)
	d.plan = {}
	d.prep = 0.0
	d.order = kind
	d.goal = to
	d.reached = false
	d.lift = {"kind": kind, "stage": "board", "gate": gate, "at": gate, "to": to, "left": BOARD_TIME, "aboard": [], "whole": 1.0, "route": [], "from_n": w.divisions.members(d).size()}
	var men: Array = w.divisions.members(d)
	for i in range(men.size()):
		var a := TAU * i / men.size()
		w.order_move([men[i]], w.divisions._ground(gate + Vector3(cos(a), 0, sin(a)) * 14.0))
	return ""

func _board(d: Dictionary, dt: float) -> void:
	var l: Dictionary = d.lift
	l.left -= dt
	var waiting: Array = w.divisions.members(d)
	var here: Array = waiting.filter(func(u): return Vector2(u.node.position.x - l.gate.x, u.node.position.z - l.gate.z).length() < 30.0)
	if here.size() < waiting.size() and float(l.left) > 0.0: return
	if here.is_empty():
		d.erase("lift")
		d.order = ""
		_tell(d, "%s never reached its %s." % [d.name, "ships" if l.kind == "sealift" else "aircraft"])
		return
	for u in waiting:
		if not here.any(func(o): return is_same(o, u)): w.divisions._loose(u)   # left behind: loose troops now
	d.size = maxi(int(d.size), here.size())
	for u in here:
		var gen := int(u.get("general", -1))
		l.aboard.append({"key": u.key, "hp": float(u.hp), "max": float(u.max_hp), "xp": float(u.get("xp", 0.0)), "general": gen, "battle_group": int(u.get("battle_group", 0)), "kept": w.drills.keep(u)})
		if gen >= 0 and w.generals != null:
			for g in w.generals.roster:
				if g.alive and int(g.id) == gen: g.unit = null   # aboard: it commands nobody until it lands
		preload("res://scripts/future_weapons.gd").stow(w, u)
	l.stage = "way"
	l.whole = 100.0
	l.route = _route(d, l)
	_tell(d, "%s has left: %d units, %s." % [d.name, l.aboard.size(), KINDS[l.kind].name.to_lower()])

func _route(d: Dictionary, l: Dictionary) -> Array:
	if l.kind == "sealift":
		var sea := sea_way(l.gate, l.to)
		if not sea.is_empty(): return sea
	return [l.gate, l.to]

## The way over water between two places on the coast; empty when no sea joins them (a lake, a closed strait).
func sea_way(from: Vector3, to: Vector3) -> Array:
	var key := [Vector2i(roundi(from.x / 12.0), roundi(from.z / 12.0)), Vector2i(roundi(to.x / 12.0), roundi(to.z / 12.0))]
	if _way.get("key") == key: return _way.route.duplicate()
	var route := []
	var a := _sea_by(from)
	var b := _sea_by(to)
	if a != Vector3.INF and b != Vector3.INF: route = Array(w.sea_lanes().route(a, b))
	if route.size() == 1: route = [a, b]
	_way = {"key": key, "route": route}
	return route.duplicate()

## Deep water of the sea, not of a lake, nearest to a place on the coast.
func _sea_by(at: Vector3) -> Vector3:
	for r in range(6, 96, 5):
		for i in range(16):
			var p := at + Vector3(cos(i * TAU / 16.0), 0, sin(i * TAU / 16.0)) * r
			if w.is_water(p, w.DEEP * 1.5) and not w.lake_at(p): return p
	return Vector3.INF

static func length(route: Array) -> float:
	var sum := 0.0
	for i in range(1, route.size()): sum += route[i - 1].distance_to(route[i])
	return sum

## [where, reach, who] of everything hostile that can stop a ship or an aircraft.
func _threats(owner: int, kind: String) -> Array:
	var out := []
	for u in w.units:
		if u.dead or not w.hostile(owner, int(u.owner)) or float(u.dmg) <= 0.0: continue
		var able: bool = u.key in w.AIR_DEFENCE or (u.get("fly", false) and u.key in ["jet", "lightFighter", "stealthFighter", "raptor", "sixthGen", "jf17"]) if kind == "airlift" else u.get("naval", false) or u.key in ["coastalASM", "attackJet", "maritimePatrol"]
		if able: out.append([u.node.position, float(u.range) + 12.0, u])
	for b in w.buildings:
		if not b.dead and b.built and b.key == "samSite" and kind == "airlift" and w.hostile(owner, int(b.owner)): out.append([b.root.position, 90.0, b])
	return out

func _escorts(owner: int, kind: String, at: Vector3) -> int:
	return w.units.filter(func(u): return not u.dead and int(u.owner) == owner and float(u.dmg) > 0.0 and u.node.position.distance_to(at) < 70.0 and (u.get("naval", false) if kind == "sealift" else u.get("fly", false) and u.get("vehicle", true) and not u.key in ["helicopter", "drone"])).size()

func _travel(d: Dictionary, dt: float) -> void:
	var l: Dictionary = d.lift
	var step: float = float(KINDS[l.kind].speed) * dt
	while step > 0.0 and not l.route.is_empty():
		var gap: float = Vector2(l.route[0].x - l.at.x, l.route[0].z - l.at.z).length()
		if gap <= step:
			l.at = l.route.pop_front()
			step -= maxf(gap, 0.01)
		else:
			l.at = l.at.move_toward(l.route[0], step)
			step = 0.0
	# Under fire on the way.
	var near: Array = _threats(d.owner, l.kind).filter(func(t): return Vector2(t[0].x - l.at.x, t[0].z - l.at.z).length() < float(t[1]))
	if not near.is_empty():
		var was: float = l.whole
		l.whole = maxf(0.0, l.whole - dt * minf(near.size(), 5) * 3.2 * (0.5 if _escorts(d.owner, l.kind, l.at) > 0 else 1.0))
		if w.effects != null and randf() < dt * 0.6: w.effects.explosion(l.at + Vector3(randf_range(-6, 6), float(KINDS[l.kind].high) + 2.0, randf_range(-6, 6)), 0.7, false)
		if not l.get("told", false):
			l.told = true
			_tell(d, "%s is under fire on the way!" % d.name)
		# Every tenth of the lift that is shot away takes a tenth of the units with it.
		var stay: int = ceili(l.aboard.size() * l.whole / maxf(was, 0.01) - 0.001) if floori(was / 10.0) != floori(l.whole / 10.0) else l.aboard.size()
		while l.aboard.size() > stay: l.aboard.remove_at(randi() % l.aboard.size())
		if l.aboard.is_empty() or l.whole <= 0.0:
			_tell(d, "%s was lost on the way." % d.name)
			d.erase("lift")
			_show(d)
			w.divisions.all.erase(d)
			if w.support != null: w.support.change(int(d.owner), -5.0)
			return
	if l.route.is_empty(): _land(d)

func _land(d: Dictionary) -> void:
	var l: Dictionary = d.lift
	d.erase("lift")
	_show(d)
	var used := []
	var out := []
	for c in l.aboard:
		var spot: Vector3 = Airlift.landing_spot(w, l.to, used, null, 30.0)
		if spot == Vector3.INF: spot = Airlift.landing_spot(w, l.to, used, null, 60.0)
		if spot == Vector3.INF: spot = w.divisions._ground(l.to)
		used.append(spot)
		var u: Dictionary = w.spawn_unit(str(c.key), spot, int(d.owner))
		if u.is_empty(): continue
		u.hp = clampf(float(c.hp), 1.0, float(u.max_hp))
		if float(c.xp) > 0.0: w.Vet.set_xp(u, float(c.xp))
		w.drills.put_back(u, c.kept)
		u.division = d.id
		if int(c.get("battle_group", 0)) > 0: u.battle_group = int(c.battle_group)
		if int(c.general) >= 0 and w.generals != null:
			for g in w.generals.roster:
				if g.alive and int(g.id) == int(c.general):
					if g.unit != null: g.unit.erase("general")
					g.unit = u
					u.general = int(c.general)
			w.generals._rebuild()
		out.append(u)
	d.org = maxf(15.0, float(d.org) - float(KINDS[l.kind].org))
	d.order = "defend"
	d.goal = l.to
	d.reached = false
	d.erase("hq_id")
	_tell(d, "%s has landed with %d of %d units." % [d.name, out.size(), int(l.from_n)], l.to)

func _tell(d: Dictionary, text: String, at = null) -> void:
	if (d.owner == 0 or d.has("joint")) and w.hud != null: w.hud.notice(text, at if at != null else d.get("lift", {}).get("at", w.divisions.centre(d)))

## The craft themselves, for everyone who may see them.
func _show(d: Dictionary) -> void:
	var on: bool = d.has("lift") and d.lift.stage == "way"
	if not on:
		if _models.has(d.id):
			if is_instance_valid(_models[d.id]): _models[d.id].queue_free()
			_models.erase(d.id)
		return
	var l: Dictionary = d.lift
	var row: Dictionary = KINDS[l.kind]
	if not _models.has(d.id):
		var group := Node3D.new()
		w.add_child(group)
		for i in range(clampi(ceili(l.aboard.size() / float(row.each)), 1, 4)):
			var craft: Node3D = w.display_model(row.model)
			if craft == null: continue
			craft.position = Vector3((i % 2 * 2 - 1) * 9.0 * (1 if i > 0 else 0), 0, -(i / 2 + i % 2) * 15.0)
			group.add_child(craft)
		group.position = l.at + Vector3.UP * float(row.high)
		_models[d.id] = group
	var node: Node3D = _models[d.id]
	var ground: float = maxf(w.height_at(l.at.x, l.at.z), float(w.map.seaLevel)) if row.high > 0.0 else float(w.map.seaLevel)
	var to := Vector3(l.at.x, ground + float(row.high), l.at.z)
	var dir := to - node.position
	if Vector2(dir.x, dir.z).length() > 0.05: node.rotation.y = lerp_angle(node.rotation.y, atan2(dir.x, dir.z), 0.15)
	node.position = node.position.lerp(to, 0.12)
	node.visible = d.owner == 0 or d.has("joint") or w.fog == null or not w.fog.enabled or w.fog.watches(l.at)

# ---------------------------------------------------------------- bases abroad

func base_with(host: int, owner := 0) -> Dictionary:
	for b in bases:
		if int(b.host) == host and int(b.owner) == owner: return b
	return {}

func base_at(owner: int, at: Vector3) -> Dictionary:
	for b in bases:
		if int(b.owner) == owner and b.at.distance_to(at) < LANDING: return b
	return {}

func base_chance(host: int, owner := 0) -> float:
	var d: Node = w.diplomacy
	var p: float = 0.15 + (d.rel(host, owner) - 20.0) / 90.0 + (0.25 if d.allied(host, owner) else 0.0) + (w.standoffs.credibility_of(owner) - 50.0) / 160.0
	if not d.enemies_of(host).is_empty(): p += 0.15   # it could use a friend's troops nearby
	return clampf(p, 0.0, 0.97)

func base_blocked(host: int, owner := 0) -> String:
	var d: Node = w.diplomacy
	if d.at_war(host, owner): return "You are at war."
	if not base_with(host, owner).is_empty(): return "You have a base there."
	if d.rel(host, owner) < 20.0: return "Relations of +20 needed"
	if float(w.standoffs.influence[owner]) < BASE_COST: return "Not enough influence"
	return ""

func ask_base(host: int, owner := 0) -> String:
	var why := base_blocked(host, owner)
	if why != "": return why
	if randf() > base_chance(host, owner):
		w.standoffs._spend(owner, 6.0)
		return "%s will not have foreign troops on its soil. Asking cost 6 influence." % w.diplomacy.name_of(host)
	var at := _base_ground(host, owner)
	if at == Vector3.INF: return "%s has no ground to spare." % w.diplomacy.name_of(host)
	w.standoffs._spend(owner, BASE_COST)
	open_base(host, owner, at)
	return "%s lends you ground for a base: $%.1f a second." % [w.diplomacy.name_of(host), BASE_RENT]

## Open ground of the host's, by the sea if it has any, on the side of whoever threatens it or you.
func _base_ground(host: int, owner: int) -> Vector3:
	var t: Node = w.territory
	var toward = null
	for e in w.diplomacy.enemies_of(owner) + w.diplomacy.enemies_of(host):
		var hq = w.ai.hq(e) if e > 0 else null
		if hq != null and int(e) != host: toward = hq.root.position
	var best := Vector3.INF
	var best_score := -INF
	for i in range(t.owner_of.size()):
		if t.owner_of[i] != host or t.terrain[i] == t.Terrain.WATER: continue
		var c: Vector3 = t.center(i)
		c.y = w.height_at(c.x, c.z)
		if not _roomy(c): continue
		var s: float = (60.0 if w.coast_near(c, 40.0) else 0.0) - (c.distance_to(toward) * 0.25 if toward != null else 0.0)
		if s > best_score:
			best_score = s
			best = c
	return best

func _roomy(at: Vector3) -> bool:
	for k in range(8):
		if not w.open_ground(at + Vector3.FORWARD.rotated(Vector3.UP, k * PI / 4.0) * 11.0): return false
	return w.open_ground(at) and w.buildings.all(func(b): return b.dead or b.root.position.distance_to(at) > 26.0) and bases.all(func(b): return b.at.distance_to(at) > 60.0)

func open_base(host: int, owner: int, at: Vector3) -> Dictionary:
	_serial += 1
	var b := {"id": _serial, "host": host, "owner": owner, "at": at, "coast": w.coast_near(at, 45.0), "name": "Camp %s" % ["Resolve", "Liberty", "Anvil", "Harbour", "Sentinel", "Granite"][_serial % 6], "since": w.game_time, "warned": 0.0, "node": null}
	bases.append(b)
	_raise(b)
	w.diplomacy.change(host, owner, 6.0)
	for e in w.diplomacy.enemies_of(host):
		if e != owner: w.diplomacy.change(e, owner, -10.0)
	w.passage.grant(owner, host, 1.0e6)
	if owner == 0 and w.hud != null: w.hud.notice("%s in %s is open. Divisions can land there, heal and be supplied." % [b.name, w.diplomacy.name_of(host)], at)
	return b

func _raise(b: Dictionary) -> void:
	var node := Node3D.new()
	w.add_child(node)
	node.position = b.at
	var hut: Node3D = w.building_model("barracks", b.at.x, b.at.z)
	hut.scale *= 0.6
	node.add_child(hut)
	w.add_flag(node, 7.0, int(b.owner))
	b.node = node

func close_base(b: Dictionary, why := "") -> void:
	bases = bases.filter(func(o): return not is_same(o, b))
	if is_instance_valid(b.node): b.node.queue_free()
	w.passage.grants.erase(w.passage.key(int(b.owner), int(b.host)))
	if why != "" and 0 in [int(b.owner), int(b.host)] and w.hud != null: w.hud.notice(why, b.at)

func _step_bases(dt: float) -> void:
	for b in bases.duplicate():
		var host := int(b.host)
		var owner := int(b.owner)
		var name: String = w.diplomacy.name_of(host)
		if w.diplomacy.defeated(host) or w.diplomacy.defeated(owner) or w.diplomacy.at_war(host, owner):
			close_base(b, "%s is lost." % b.name)
			continue
		if not Costs.pay(w, owner, BASE_RENT * dt):
			close_base(b, "The rent of %s was not paid: %s takes its ground back." % [b.name, name])
			continue
		if host == 0: w.economy.refund({"money": BASE_RENT * dt})
		elif w.standoffs._nation(host) != null: w.standoffs._nation(host).money += BASE_RENT * dt
		if w.diplomacy.rel(host, owner) < 0.0:
			if float(b.warned) <= 0.0:
				b.warned = w.game_time + 90.0
				if owner == 0: w.hud.notice("%s wants your troops out of %s within 90 seconds, unless relations mend." % [name, b.name], b.at)
			elif w.game_time > float(b.warned):
				close_base(b, "%s has closed %s." % [name, b.name])
				continue
		else: b.warned = 0.0
		for u in w.units:
			if u.dead or int(u.owner) != owner or u.hp >= u.max_hp or u.node.position.distance_to(b.at) > BASE_REACH or w.game_time - float(u.get("last_hit", -99.0)) < 8.0: continue
			u.hp = minf(u.max_hp, float(u.hp) + float(u.max_hp) * 0.012 * dt)

## Supply for a division far from its own towns (divisions._live).
func supplies(owner: int, at: Vector3) -> float:
	var best := INF
	for b in bases:
		if int(b.owner) == owner: best = minf(best, b.at.distance_to(at))
	return best

# ---------------------------------------------------------------- blockades

static func warship(u: Dictionary) -> bool:
	return not u.dead and u.get("naval", false) and float(u.dmg) > 0.0 and not u.key in ["seaDrone", "landingShip"]

func ships(owner: int) -> Array:
	return w.units.filter(func(u): return int(u.owner) == owner and warship(u))

func blockade_of(on: int, by := -1) -> Dictionary:
	for b in blockades:
		if int(b.on) == on and (by < 0 or int(b.by) == by): return b
	return {}

## The water ships would close: off its port, or the coast by its capital. INF when it has none.
func station(on: int) -> Vector3:
	for keys in [["port", "shipyard"], ["hq", "cityCenter", "villageCenter"]]:
		for b in w.buildings:
			if int(b.owner) != on or b.dead or not b.key in keys: continue
			for r in [40.0, 60.0, 80.0, 110.0, 150.0, 200.0, 260.0, 330.0, 420.0]:
				for k in range(16):
					var p: Vector3 = b.root.position + Vector3.FORWARD.rotated(Vector3.UP, k * TAU / 16.0) * r
					if w.is_water(p) and not w.lake_at(p): return Vector3(p.x, float(w.map.seaLevel), p.z)
	return Vector3.INF

func blockade_blocked(on: int, by := 0) -> String:
	if not blockade_of(on, by).is_empty(): return "Your ships are there already."
	if w.diplomacy.allied(by, on): return "It is your ally."
	if w.diplomacy.nap[by][on]: return "Your non-aggression pact forbids it."
	if ships(by).size() < FEWEST_SHIPS: return "It takes %d warships; you have %d." % [FEWEST_SHIPS, ships(by).size()]
	if not w.diplomacy.at_war(by, on) and float(w.standoffs.influence[by]) < BLOCKADE_COST: return "Not enough influence"
	if station(on) == Vector3.INF: return "It has no coast."
	return ""

func blockade(on: int, by := 0) -> String:
	var why := blockade_blocked(on, by)
	if why != "": return why
	var at := station(on)
	var war: bool = w.diplomacy.at_war(by, on)
	if not war and w.accords != null: w.accords.blockaded(by, on)   # the Free Seas Convention (accords.gd)
	if not war: w.standoffs._spend(by, BLOCKADE_COST)
	var fleet := ships(by)
	fleet.sort_custom(func(a, b): return a.node.position.distance_to(at) < b.node.position.distance_to(at))
	w.order_move(fleet.slice(0, 5), at)
	blockades.append({"by": by, "on": on, "at": at, "since": w.game_time, "strength": 0.0, "empty": 0.0, "asked": w.game_time + 75.0})
	if not war:
		w.diplomacy.change(by, on, -22.0)
		var cause: bool = w.standoffs.involves(on) and w.standoffs.involves(by) or w.standoffs.red_lines.any(func(r): return int(r.by) == by and int(r.on) == on and r.get("crossed", false))
		if not cause: w.standoffs.trust(by, -6.0, "a blockade nobody called for")
	if 0 in [by, on]:
		w.hud.notice("BLOCKADE: %s." % ("your ships close the sea to %s" % w.diplomacy.name_of(on) if by == 0 else "%s closes the sea to you. Break it, or give way" % w.diplomacy.name_of(by)), at)
	return ""

## Whether a ship is on station in a blockade of its nation's, and not to be sent elsewhere (ai_navy.gd).
func on_station(u: Dictionary) -> bool:
	return blockades.any(func(b): return int(b.by) == int(u.owner) and u.node.position.distance_to(b.at) < STATION * 1.6)

func lift_blockade(b: Dictionary, kept := true) -> void:
	blockades = blockades.filter(func(o): return not is_same(o, b))
	if not kept: w.standoffs.trust(int(b.by), -8.0, "your blockade melted away" if int(b.by) == 0 else "")
	else: w.diplomacy.change(int(b.by), int(b.on), 5.0)

func strength_of(b: Dictionary) -> float:
	var mine := 0
	var theirs := 0
	for u in w.units:
		if not warship(u) or Vector2(u.node.position.x - b.at.x, u.node.position.z - b.at.z).length() > STATION: continue
		if int(u.owner) == int(b.by) or w.diplomacy.allied(int(u.owner), int(b.by)): mine += 1
		elif int(u.owner) == int(b.on) or w.diplomacy.allied(int(u.owner), int(b.on)): theirs += 1
	return clampf((mine - theirs) / 4.0, 0.0, 1.0)

func _step_blockades(dt: float) -> void:
	for b in blockades.duplicate():
		var by := int(b.by)
		var on := int(b.on)
		if w.diplomacy.defeated(on) or w.diplomacy.defeated(by) or w.diplomacy.allied(by, on):
			lift_blockade(b)
			continue
		b.strength = strength_of(b)
		if float(b.strength) <= 0.0:
			b.empty += dt
			if float(b.empty) > (150.0 if w.game_time - float(b.since) < 160.0 else 45.0): lift_blockade(b, false)
			continue
		b.empty = 0.0
		w.power_effects = w.power_effects.filter(func(e): return not (e.get("blockade", false) and int(e.nation) == on and int(e.by) == by))
		for e in [["income", 1.0 - HURT * float(b.strength)], ["sea_ban", 1.0]]: w.power_effects.append({"kind": e[0], "nation": on, "by": by, "value": e[1], "until": w.game_time + 5.0, "blockade": true})
		if w.support != null: w.support.change(on, -0.03 * float(b.strength) * dt)
		w.diplomacy.change(by, on, -0.03 * dt)
		if on == 0 or w.game_time < float(b.asked) or w.diplomacy.at_war(by, on): continue
		b.asked = w.game_time + 90.0
		_answer(b, by, on)

## What a blockaded government does about it: war if it dares, an offer if it cannot, a protest otherwise.
func _answer(b: Dictionary, by: int, on: int) -> void:
	var d: Node = w.diplomacy
	var dare: float = 0.12 + d.aggression_of(on) * 0.35 + (0.2 if d.army_strength(on) > d.army_strength(by) else -0.1) - (0.1 if w.support != null and w.support.value(on) < 40.0 else 0.0)
	if randf() < dare:
		w.standoffs.just["%d:%d" % [on, by]] = w.game_time + 30.0
		d.declare_war(on, by, "%s calls your blockade an act of war." % d.name_of(on) if by == 0 else "")
	elif randf() < 0.4 + 0.5 * float(b.strength) and by == 0:
		w.hud.choose("THE BLOCKADE OF %s" % d.name_of(on), "%s cannot feed its ports. It offers $600 if your ships go home." % d.name_of(on), [
			["Take it", "good", func():
				w.standoffs._pay(on, 0, 600.0)
				w.standoffs.trust(0, 3.0, "your blockade worked")
				lift_blockade(b), "$600, and the ships are free"],
			["Hold the line", "bad", func(): pass, "It keeps losing income, and patience"]])
	elif by == 0: w.hud.notice("%s protests against your blockade at every capital." % d.name_of(on))

## Weight in a crisis and at the peace table (standoffs.gd).
func weight(by: int, on: int) -> float:
	var b := blockade_of(on, by)
	return 12.0 * float(b.strength) if not b.is_empty() else 0.0

# ---------------------------------------------------------------- the rivals

## An attack that has no way by land goes by sea, when there is a port to leave from (divisions.ai_attack).
func ai_lift(d: Dictionary, target: Vector3) -> bool:
	if d.has("lift"): return false
	var from: Vector3 = w.divisions.centre(d)
	var walk: PackedVector3Array = w.path_between(from, target)
	if not walk.is_empty() and Vector2(walk[-1].x - target.x, walk[-1].z - target.z).length() < 35.0: return false
	var shore := Airlift.shore_point(w, target, 110.0)
	if shore == Vector3.INF: return false
	d.onward = Command.pack(target)
	if order_lift(d, "sealift", shore) == "": return true
	# No port where it stands: it marches to one first.
	var gate := gate_near(d.owner, "sealift", from, 400.0)
	var price := lift_cost(d, "sealift")
	if gate != Vector3.INF and gate.distance_to(from) > GATHER * 0.7 and Costs.can_pay(w, d.owner, price.money, price.oil) and not sea_way(gate, shore).is_empty():
		Command.muster(w, d, "sealift", gate, shore, target)
		return true
	d.erase("onward")
	return false

func _rivals() -> void:
	var d: Node = w.diplomacy
	if w.MatchSetup.passive(w.match_config): return
	for id in range(1, d.n):
		if d.defeated(id): continue
		var foes: Array = d.enemies_of(id)
		if foes.is_empty() and w.standoffs.enabled():   # in peace, to press a demand or to answer a line that was crossed
			foes = range(d.n).filter(func(i): return i != id and not d.defeated(i) and blockade_blocked(i, id) == "" and randf() < d.aggression_of(id) and (w.standoffs.involves(id) and w.standoffs.involves(i) or w.standoffs.red_lines.any(func(r): return int(r.by) == id and int(r.on) == i and r.get("crossed", false))))
		for foe in foes:
			if ships(id).size() >= FEWEST_SHIPS + 1 and blockade_of(foe, id).is_empty() and randf() < 0.5:
				blockade(foe, id)
				return
		for friend in range(d.n):
			if friend == id or d.defeated(friend) or not d.allied(id, friend) and d.rel(id, friend) < 45.0 or d.enemies_of(id).is_empty() or not base_with(friend, id).is_empty() or randf() > 0.35: continue
			var at := _base_ground(friend, id)
			if at == Vector3.INF: continue
			if friend > 0:
				open_base(friend, id, at)
				return
			w.hud.choose("A REQUEST FROM %s" % d.name_of(id), "%s asks for a base on your land. It pays $%.1f a second. Its enemies will not like you for it." % [d.name_of(id), BASE_RENT], [
				["Agree", "good", func():
					open_base(0, id, at)
					w.standoffs.influence[0] = minf(100.0, float(w.standoffs.influence[0]) + 6.0), "Rent, +6 influence, and a friend who is near"],
				["Refuse", "", func(): d.change(0, id, -5.0), "Relations -5"]])
			return

# ---------------------------------------------------------------- time, saves

func update(delta: float) -> void:
	for d in w.divisions.all:
		if d.has("lift"): _show(d)
	_t += delta
	if _t < 0.5: return
	var dt := _t
	_t = 0.0
	if not enabled(): return
	for d in w.divisions.all.duplicate():
		if not d.has("lift"): continue
		if d.lift.stage == "board": _board(d, dt)
		else: _travel(d, dt)
	_step_bases(dt)
	_step_blockades(dt)
	_next_ai -= dt
	if _next_ai <= 0.0:
		_next_ai = randf_range(150.0, 260.0)
		_rivals()

static func pack(l: Dictionary) -> Dictionary:
	var out: Dictionary = l.duplicate(true)
	for k in ["gate", "at", "to"]: out[k] = [l[k].x, l[k].y, l[k].z]
	out.route = l.route.map(func(p): return [p.x, p.y, p.z])
	return out

static func unpack(s: Dictionary) -> Dictionary:
	var out: Dictionary = s.duplicate(true)
	for k in ["gate", "at", "to"]: out[k] = Vector3(float(s[k][0]), float(s[k][1]), float(s[k][2]))
	out.route = s.route.map(func(p): return Vector3(float(p[0]), float(p[1]), float(p[2])))
	return out

func capture() -> Dictionary:
	return {"serial": _serial, "next_ai": _next_ai,
		"bases": bases.map(func(b): return {"id": b.id, "host": b.host, "owner": b.owner, "at": [b.at.x, b.at.y, b.at.z], "coast": b.coast, "name": b.name, "since": b.since, "warned": b.warned}),
		"blockades": blockades.map(func(b): return {"by": b.by, "on": b.on, "at": [b.at.x, b.at.y, b.at.z], "since": b.since, "strength": b.strength, "empty": b.empty, "asked": b.asked})}

func restore(data: Dictionary) -> void:
	clear()
	_serial = int(data.get("serial", 0))
	_next_ai = float(data.get("next_ai", 300.0))
	for s in data.get("bases", []):
		var b: Dictionary = s.duplicate()
		for k in ["id", "host", "owner"]: b[k] = int(b[k])
		b.at = Vector3(float(s.at[0]), float(s.at[1]), float(s.at[2]))
		b.node = null
		bases.append(b)
		_raise(b)
		w.passage.grant(b.owner, b.host, 1.0e6)
	for s in data.get("blockades", []):
		var b: Dictionary = s.duplicate()
		for k in ["by", "on"]: b[k] = int(b[k])
		b.at = Vector3(float(s.at[0]), float(s.at[1]), float(s.at[2]))
		blockades.append(b)

func clear() -> void:
	for id in _models:
		if is_instance_valid(_models[id]): _models[id].queue_free()
	_models.clear()
	for b in bases:
		if is_instance_valid(b.node): b.node.queue_free()
	bases.clear()
	blockades.clear()

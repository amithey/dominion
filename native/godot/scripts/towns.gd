extends RefCounted
## Towns and provinces: ground worth taking whole (native/THREE-LEVELS.md, level 2).
##
## Taking a town. Only troops who were ordered to take it do, and only in a war (town_orders.gd, `orders`): others may stand in
## its streets for ever. The troops of one side alone within CENTRE metres of its hall for HOLD seconds (a capital: longer)
## take it, with every building that still stands. A cut-off town falls faster. The hall may also be summoned to
## surrender (`summon`): its mayor answers by supply, damage, the garrison and how the town feels. A capital taken
## is a nation fallen, as when it is destroyed. Troops do not open fire on a town's buildings by themselves (`spares`):
## a town is levelled only when somebody orders it. Before the hall falls the streets do, block by block: town_blocks.gd
## (`blocks`).
##
## Occupation. A town held by another nation than its founder carries resistance and compliance (0-100) and a policy
## that pulls on both. Resistance sabotages roads and buildings (25), strikes and raises armed cells (50) and
## revolts (75); compliance replaces garrison troops with local police (25) and opens recruiting and quiet annexation (60).
##
## Provinces. The hexes gather round centres: towns, deposits, hills, junctions. Whoever holds a centre alone
## slowly gains the province's hexes. Land cut off from the nation's towns pays nothing (territory.yields).
##
## The people of the towns, their mayors and requests: town_hall.gd (`hall`).

const TownHall := preload("res://scripts/town_hall.gd")
const TownBlocks := preload("res://scripts/town_blocks.gd")
const TownOrders := preload("res://scripts/town_orders.gd")
const HALLS := ["hq", "cityCenter", "villageCenter"]
const CENTRE := 28.0
const HOLD := 45.0
const HOLD_CAPITAL := 90.0
const GARRISON := 50.0
const STEP := 1.0
const SABOTAGE_EVERY := 80.0   # seconds between two acts in an unguarded town at full resistance
## Blown up by their own crews rather than handed over.
const SCUTTLED := ["missileSilo", "strategicComplex", "specialLab", "nuclearReactor"]
## What each occupation policy does a second to resistance and compliance, its output, and its words.
const POLICIES := {
	"military": {"name": "Military rule", "res": -0.05, "floor": 30.0, "comp": 0.0, "out": 0.4, "text": "Holds resistance down if a garrison stays. Output 40%."},
	"exploit": {"name": "Exploitation", "res": 0.22, "floor": 100.0, "comp": -0.08, "out": 0.8, "text": "Output 80%. Resistance climbs fast, and the world condemns it."},
	"local": {"name": "Local administration", "res": -0.06, "floor": 18.0, "comp": 0.08, "out": 0.5, "text": "Output 50%. Costs $1 a second; compliance grows slowly."},
	"autonomy": {"name": "Autonomy", "res": -0.14, "floor": 4.0, "comp": 0.16, "out": 0.3, "text": "Output 30%, no recruits. The quietest road to loyalty."},
}
## The first decision after a town falls: [label, resistance, compliance, words]
const FIRST := {
	"loot": ["Loot", 30.0, -10.0, "Money now; the town will not forgive it."],
	"order": ["Keep order", 0.0, 0.0, "Patrols, curfew notices, business as usual."],
	"aid": ["Bring aid", -14.0, 12.0, "Food and doctors: $150 and 60 food."],
}
const PROVINCE_KINDS := {"town": "Town", "junction": "Junction", "port": "Port", "hill": "Hill", "deposit": "Deposit", "field": "Farmland"}
const PROVINCE_NAMES := ["Amber", "Ashford", "Birch", "Blackwater", "Bramble", "Cedar", "Chalk", "Clearwater", "Copper", "Crane", "Dunmore", "Eagle", "Elder", "Falcon", "Fern", "Flint",
	"Foxglove", "Granite", "Greywater", "Harrow", "Hawthorn", "Hazel", "Heron", "Highmoor", "Iron", "Juniper", "Kestrel", "Larch", "Linden", "Longmere", "Marsh", "Merrow", "Millbrook", "Northgate",
	"Oakridge", "Olive", "Osprey", "Pine", "Quarry", "Raven", "Redstone", "Rowan", "Saltmarsh", "Sandgate", "Silver", "Slate", "Southgate", "Stonebridge", "Swan", "Tamarisk", "Thorn", "Thistle",
	"Umber", "Vale", "Walnut", "Westmere", "Whitecliff", "Willow", "Windmill", "Wolf", "Wren", "Yarrow"]
const PROVINCE_SUFFIX := {"town": "County", "junction": "Crossing", "port": "Harbour", "hill": "Heights", "deposit": "Basin", "field": "Plain"}
const TOWN_NAMES := ["Alderton", "Belmora", "Caldera", "Dorvale", "Eastwick", "Farrow", "Galen", "Halden", "Istria", "Jorvik", "Kelby", "Lorne", "Marlow", "Norden", "Orsova", "Pellham", "Quell",
	"Rosdorf", "Selby", "Tarn", "Ulmen", "Varna", "Westhaven", "Yelland", "Zelen", "Ardmore", "Brightwater", "Castel", "Drayton", "Elmira", "Fairmont", "Gravena", "Holm", "Ivrea", "Karst", "Lindow"]

const LOCAL_COSTS := 1.0        # self-rule in an occupied town, a second

var w: Node
var info := {}              # key_of(hall) -> record
var hall: RefCounted        # town_hall.gd: mayors, groups, decrees, requests
var blocks: RefCounted      # town_blocks.gd: who holds which block of a town that is fought over
var orders: RefCounted      # town_orders.gd: who was told to take a town
var provinces: Array = []   # {name, kind, at, cell, cells, owner, hold: {by, t}}
var province_of := PackedInt32Array()
var cut := {}               # nation -> {cell: true}: land no road, coast or neighbour hex joins to a town of its own
var truces: Array = []      # local ceasefires: {a, b, at, r, until}
var spare := true           # the player's troops leave town buildings standing
var own_towns := {}         # nation -> how many towns it holds that nobody occupies (counted every two seconds)
var taken := 0              # (statistics) towns the player has taken
var _t := 0.0
var _slow := 0.0
var _named := 0

func _init(world: Node) -> void:
	w = world
	hall = TownHall.new(world, self)
	blocks = TownBlocks.new(world, self)
	orders = TownOrders.new(world, self)
	_lay_provinces()

var asleep := false         # (checks of other systems)

func enabled() -> bool:
	return not asleep and (w.get("modes") == null or not w.modes.active())

static func key_of(b: Dictionary) -> String:
	return "%d,%d" % [roundi(b.root.position.x), roundi(b.root.position.z)]

func halls(owner := -1) -> Array:
	return w.buildings.filter(func(b): return b.key in HALLS and b.built and not b.dead and (owner < 0 or b.owner == owner))

## The record of a town: its name, founder, people and occupation.
func of(b: Dictionary) -> Dictionary:
	var k := key_of(b)
	if not info.has(k):
		# Its real name (gazetteer.gd); an invented one when its nation's list is spent.
		var name: String = str(b.get("place", ""))
		if name == "" and w.get("homeland") != null: name = w.homeland.name_for(b.key, int(b.owner))
		if name == "":
			name = TOWN_NAMES[_named % TOWN_NAMES.size()]
			if _named >= TOWN_NAMES.size(): name = "New " + name
			_named += 1
		info[k] = {"name": name, "founder": int(b.owner), "owner": int(b.owner), "policy": "", "resistance": 0.0, "compliance": 0.0, "by": -1, "held": 0.0, "since": 0.0, "decided": true}
		hall.found(info[k])
	return info[k]

func name_of(b: Dictionary) -> String:
	return str(of(b).name)

func occupied(b: Dictionary) -> bool:
	return str(of(b).policy) != ""

## The enemy that holds this block of a town, or -1.
func holder_of(b: Dictionary) -> int:
	return TownBlocks.holder(b)

## The buildings that belong to a town, its hall included.
func buildings_of(town: Dictionary) -> Array:
	var towns: Dictionary = w.logistics.towns_by_owner()
	return w.buildings.filter(func(b): return not b.dead and b.owner == town.owner and is_same(w.logistics.settlement_of(b, towns), town))

func town_of(b: Dictionary):
	return w.logistics.settlement_of(b)

# ---------------------------------------------------------------- time

func update(delta: float) -> void:
	if not enabled() or w.match_stopped():
		return
	_t += delta
	if _late > 0.0:
		_slow_work(_late)
		_late = 0.0
	if _t < STEP:
		return
	var dt := _t
	_t = 0.0
	truces = truces.filter(func(t): return float(t.until) > w.game_time)
	blocks.update(dt)
	_sort_fighters()
	for b in halls():
		_siege(b, dt)
	_cells = {}
	_slow += dt
	if _slow >= 2.0:
		_late = _slow   # (in the step after this one: the two together were a jolt)
		_slow = 0.0
	hall.update(dt)

var _late := 0.0
func _slow_work(dt: float) -> void:
	for b in halls():
		if occupied(b): _occupation(b, dt)
	orders.tidy()
	_count_own()
	_hold_provinces(dt)
	_find_cut()

# ---------------------------------------------------------------- taking a town

static func _fights(u: Dictionary) -> bool:
	return not u.dead and float(u.dmg) > 0.0 and not u.get("fly", false) and not u.get("naval", false) and not u.get("captive", false) and not u.has("retreating")

var _cells := {}         # who can fight, by squares of CELL metres, while the sieges are counted: {square: [units]}
const CELL := 48.0

func _sort_fighters() -> void:
	_cells = {"sorted": true}
	for u in w.units:
		if _fights(u): _cells.get_or_add(Vector2i(floori(u.node.position.x / CELL), floori(u.node.position.z / CELL)), []).append(u)

func troops_near(at: Vector3, radius: float) -> Dictionary:
	var out := {}
	if not _cells.is_empty():
		for x in range(floori((at.x - radius) / CELL), floori((at.x + radius) / CELL) + 1):
			for z in range(floori((at.z - radius) / CELL), floori((at.z + radius) / CELL) + 1):
				for u in _cells.get(Vector2i(x, z), []):
					if not u.dead and Vector2(u.node.position.x - at.x, u.node.position.z - at.z).length() <= radius:
						out.get_or_add(int(u.owner), []).append(u)
		return out
	for u in w.units:
		if _fights(u) and Vector2(u.node.position.x - at.x, u.node.position.z - at.z).length() <= radius:
			out.get_or_add(int(u.owner), []).append(u)
	return out

## Seconds the taker still has to hold the centre, and who it is: {"by", "left", "share"}; empty when nobody is taking it.
func taking(b: Dictionary) -> Dictionary:
	var r := of(b)
	if int(r.by) < 0 or float(r.held) <= 0.0: return {}
	var need := HOLD_CAPITAL if b.key == "hq" else HOLD
	return {"by": int(r.by), "left": need - float(r.held), "share": clampf(float(r.held) / need, 0.0, 1.0)}

func _siege(b: Dictionary, dt: float) -> void:
	var r := of(b)
	r.owner = int(b.owner)
	var here := troops_near(b.root.position, CENTRE + float(b.footprint) * 0.3)
	var near: Array = here.keys().filter(func(o): return o != b.owner and orders.at_war(o, b.owner))   # (no town changes hands in an operation: military_operations.gd)
	var foes: Array = near.filter(func(o): return here[o].any(func(u): return orders.wants(u, b)))
	var held: bool = here.keys().any(func(o): return o == b.owner or (not o in foes and w.diplomacy.allied(o, b.owner)))
	if foes.is_empty() and not held and 0 in near: orders.remind(b)
	if foes.size() != 1 or held or near.any(func(o): return o != foes[0] and w.hostile(o, foes[0])) or truce_at(b.root.position):
		r.held = maxf(0.0, float(r.held) - dt * (2.0 if held else 0.5))
		if float(r.held) <= 0.0: r.by = -1
		return
	var by: int = foes[0]
	if int(r.by) != by:
		r.by = by
		r.held = 0.0
		if by == 0 or b.owner == 0:
			w.hud.notice("%s is falling: %s alone hold%s its centre. %d seconds." % [r.name, "you" if by == 0 else w.diplomacy.name_of(by), "" if by == 0 else "s", int(HOLD_CAPITAL if b.key == "hq" else HOLD)], b.root.position)
	var pace: float = blocks.pace(b, by)
	if not b.get("supplied", true): pace *= 1.6
	if hall.mayor_turns(r): pace *= 1.5
	if occupied(b) and int(r.founder) == by: pace *= 1.0 + float(r.resistance) / 100.0   # the people open the gates to their own
	r.held = float(r.held) + dt * pace
	if float(r.held) >= (HOLD_CAPITAL if b.key == "hq" else HOLD):
		capture_town(b, by)

## Whether `unit` leaves `target` alone when nobody ordered it to shoot: the homes and halls of a town that can be taken.
func spares(unit: Dictionary, target: Dictionary) -> bool:
	if not enabled() or (int(unit.owner) == 0 and not spare) or unit.get("fly", false) or unit.get("naval", false):
		return false
	if str(unit.get("taking", "")) == key_of(target): return true   # (a capital counts as military ground, but not to those sent to take it)
	return not str(target.def.get("cat", "")) in ["military", "defence", "defense"]

## The town goes over to `by` with what still stands. `quiet` for a surrender or a deal.
func capture_town(town: Dictionary, by: int, peaceful := false) -> void:
	var from: int = int(town.owner)
	if from == by or town.dead: return
	var r := of(town)
	var capital: bool = town.key == "hq"
	if w.get("joint") != null: w.joint.town_taken(town, by)
	if w.get("staff") != null and not peaceful: w.staff.town_taken(from, by)   # the fame of generals
	var all := buildings_of(town)
	var standing := 0.0
	for b in all: standing += float(b.hp) / maxf(float(b.max_hp), 1.0)
	standing /= maxf(all.size(), 1.0)
	blocks.settled(all)
	for b in all:
		if b.key in SCUTTLED or not b.built:
			w.destroy_building(b)
		else:
			hand_over(b, by)
	var t: Node = w.territory
	if t != null:
		for k in t.purchased:
			if str(t.purchased[k].settlement) == t.settlement_key(town): t.purchased[k].owner = by
		var centre: Vector2i = t.hex_at(town.root.position)
		var reach := int(town.get("rings_now", 2))
		for dq in range(-reach, reach + 1):
			for dr in range(maxi(-reach, -dq - reach), mini(reach, -dq + reach) + 1):
				var i: int = t.index_of(centre + Vector2i(dq, dr))
				if i >= 0 and t.owner_of[i] == from:
					t.owner_of[i] = by
					t.control[i] = 30.0
		t._dirty = true
	_take_roads(town, from, by)
	for u in w.units:
		if str(u.get("taking", "")) == key_of(town): u.erase("taking")
	r.owner = by
	r.by = -1
	r.held = 0.0
	r.since = w.game_time
	var freed: bool = int(r.founder) == by
	if freed:
		r.policy = ""
		r.resistance = 0.0
		r.compliance = 0.0
		r.decided = true
	else:
		r.policy = "military"
		r.resistance = clampf((18.0 if peaceful else 34.0) + (1.0 - standing) * 40.0, 0.0, 70.0)
		r.compliance = 20.0 if peaceful else 5.0
		r.decided = by != 0
	hall.changed_hands(r, by, freed)
	if w.get("townsfolk") != null: w.townsfolk.changed_hands(town, from, by)
	if w.support != null:
		w.support.change(from, -8.0 * w.support.sensitivity(from))
		w.support.change(by, 4.0)
	w.economy.recalculate()
	w.logistics.dirty = true
	w.streets_changed()
	if by == 0: taken += 1
	var who: String = "You" if by == 0 else w.diplomacy.name_of(by)
	if by == 0 or from == 0 or capital:
		w.hud.notice("%s %s %s%s: %d buildings change hands." % [who, "liberated" if freed else "took", r.name, "" if from == 0 or by == 0 else " from %s" % w.diplomacy.name_of(from), all.size()], town.root.position)
	else:
		w.hud.notice("World news: %s took %s from %s." % [who, r.name, w.diplomacy.name_of(from)])
	for sys in ["politics", "standoffs", "divisions", "chronicle"]:
		var s = w.get(sys)
		if s != null and s.has_method("town_taken"): s.town_taken(town, from, by, freed)
	if capital:
		if w.ai != null: w.ai._hq_cache.clear()
		if w.get("regions") != null: w.regions.capital_fell(town, from)
		w.check_game_over()
	if by == 0 and not freed and w.game_over == "":
		w.hud.choose("OCCUPATION", "%s is yours, with %d of its buildings standing. What do your soldiers do first?" % [r.name, all.filter(func(b): return not b.dead).size()], FIRST.keys().map(func(k): return [FIRST[k][0], "bad" if k == "loot" else ("good" if k == "aid" else ""), func(): first_order(town, k), FIRST[k][3]]))
	elif by > 0 and not freed:
		var free: bool = w.support != null and w.support.regime(by) == "democracy"
		first_order(town, "aid" if free else ("loot" if randf() < 0.4 else "order"))
		r.policy = "local" if free else ["military", "exploit"][randi() % 2]

## A building changes sides as it stands: its flag, its orders and its aircraft.
func hand_over(b: Dictionary, by: int) -> void:
	var from: int = int(b.owner)
	w.UrbanGarrison.evacuate(w, b, true)
	if w.missiles != null: w.missiles.on_entity_destroyed(b, false)
	b.queue.clear()
	b.queue_costs = []
	b.queue_prog = 0.0
	if w.AirOperations.is_base(b):
		for u in w.units:
			if u.dead or not is_same(u.get("air_base"), b): continue
			if not u.get("ferrying", false) and String(u.get("air_state", "")) in ["parked", "rearming", "taxi_in", "rollout", "taxi_out", "standby"]:
				w.kill(u)
			else:
				u.air_base = null
				u.slot = -1
	for u in w.units:
		if is_same(u.build_site, b): u.build_site = null
		if is_same(u.get("enemy"), b) and u.owner == by: w.Tactics.drop(u)
	if from == 0 and is_same(w.selected_building, b): w.select_building(null)
	b.owner = by
	b.erase("rally_point")
	b.ai_build = by > 0
	b.last_hit = w.game_time
	if b.key == "samSite":
		b.def = preload("res://scripts/air_defence_systems.gd").def_for(w, by, w.building_defs.samSite)
	for c in b.root.get_children():
		if c.has_meta("owner_flag"): c.queue_free()
	if b.def.get("settlement") != null or b.def.get("cat", "") == "military" or b.key == "hq":
		w.add_flag(b.root, b.footprint, by)

## The roads and rails that touch the town, or lie in its land, go with it.
func _take_roads(town: Dictionary, from: int, by: int) -> void:
	var at: Vector2i = w.logistics.world_hex(town.root.position)
	var reach := int(town.get("rings_now", 2)) + 1
	if w.get("power_grid") != null: w.power_grid.changed_hands(at, reach, from, by)
	for e in w.logistics.edges.values():
		if e.owner == from and mini(w.logistics.hex_distance(e.a, at), w.logistics.hex_distance(e.b, at)) <= reach:
			e.owner = by

func first_order(town: Dictionary, kind: String) -> void:
	var r := of(town)
	r.decided = true
	if kind == "aid" and town.owner == 0 and not w.economy.pay({"money": 150.0, "food": 60.0}):
		w.hud.notice("There is nothing to send: aid costs $150 and 60 food. Your troops keep order.")
		kind = "order"
	r.resistance = clampf(float(r.resistance) + FIRST[kind][1], 0.0, 100.0)
	r.compliance = clampf(float(r.compliance) + FIRST[kind][2], 0.0, 100.0)
	if kind == "loot":
		var haul := 80.0 + 25.0 * buildings_of(town).size()
		if town.owner == 0:
			w.economy.refund({"money": haul})
			w.hud.notice("Your troops loot %s: $%d. It will be remembered." % [r.name, int(haul)])
		else:
			var n = w.market.ai_nation(int(town.owner))
			if n != null: n.money += haul
		if w.get("standoffs") != null: w.standoffs.trust(int(town.owner), -4.0, "looting %s" % r.name)

## The chance that a summoned town opens its gates to `by`.
func surrender_chance(b: Dictionary, by: int) -> float:
	var r := of(b)
	var p := 0.05
	if not b.get("supplied", true): p += 0.30
	p += (1.0 - float(b.hp) / maxf(float(b.max_hp), 1.0)) * 0.25
	var near := troops_near(b.root.position, 90.0)
	var ours: int = (near.get(by, []) as Array).size()
	var theirs: int = (near.get(int(b.owner), []) as Array).size()
	p += clampf((ours - theirs * 2.0) * 0.04, -0.4, 0.35)
	p += (50.0 - float(r.mayor.loyalty)) * 0.004
	if occupied(b) and int(r.founder) == by: p += float(r.resistance) * 0.005
	if w.get("standoffs") != null: p += (w.standoffs.credibility_of(by) - 50.0) * 0.003   # a word that is kept opens gates
	if b.key == "hq": p -= 0.35
	return clampf(p, 0.0, 0.9)

## Calls on an enemy town to give up. Its garrison leaves under a flag of truce. "" or why not.
func summon(b: Dictionary, by := 0) -> String:
	var r := of(b)
	if b.owner == by or not orders.at_war(by, b.owner): return "You are not at war with whoever holds %s." % r.name
	if (troops_near(b.root.position, 90.0).get(by, []) as Array).is_empty(): return "No troops of yours stand before %s." % r.name
	if float(r.get("asked", -999.0)) + 60.0 > w.game_time: return "%s has given its answer. Ask again in %d seconds." % [r.name, int(float(r.asked) + 60.0 - w.game_time)]
	r.asked = w.game_time
	if randf() < surrender_chance(b, by):
		truce(b.root.position, 70.0, by, int(b.owner), 45.0)
		var out: Array = troops_near(b.root.position, 60.0).get(int(b.owner), [])
		if by == 0: w.hud.notice("%s of %s opens the gates. The garrison leaves under a flag of truce." % [r.mayor.name, r.name], b.root.position)
		var home = _refuge(int(b.owner), b)
		capture_town(b, by, true)
		if home != null and not out.is_empty(): w.order_move(out, home)
		return ""
	r.mayor.loyalty = minf(100.0, float(r.mayor.loyalty) + 5.0)
	if by == 0: w.hud.notice("%s of %s refuses to surrender." % [r.mayor.name, r.name], b.root.position)
	return ""

func _refuge(owner: int, except: Dictionary):
	var best = null
	for b in halls(owner):
		if is_same(b, except): continue
		if best == null or b.root.position.distance_to(except.root.position) < best.distance_to(except.root.position): best = b.root.position
	return best

# ---------------------------------------------------------------- local deals

func truce(at: Vector3, radius: float, a: int, b: int, seconds: float) -> void:
	truces.append({"a": a, "b": b, "at": at, "r": radius, "until": w.game_time + seconds})
	for u in w.units:
		if not u.dead and int(u.owner) in [a, b] and u.node.position.distance_to(at) <= radius and u.get("enemy") != null: w.Tactics.drop(u)

func truce_at(at: Vector3) -> bool:
	return truces.any(func(t): return Vector2(t.at.x - at.x, t.at.z - at.z).length() <= float(t.r))

## Whether a truce keeps `a` and `b` from fighting where `a` stands.
func calm(a: Dictionary, b: Dictionary) -> bool:
	for t in truces:
		if int(a.owner) in [t.a, t.b] and int(b.owner) in [t.a, t.b] and a.node.position.distance_to(t.at) <= float(t.r) and b.node.position.distance_to(t.at) <= float(t.r) * 1.3:
			return true
	return false

## A minute without shooting round `at`, to bring in the wounded of both sides. "" when agreed.
func local_ceasefire(at: Vector3, by := 0) -> String:
	var near := troops_near(at, 60.0)
	var foes: Array = near.keys().filter(func(o): return o != by and w.hostile(o, by))
	if foes.is_empty(): return "There is no enemy commander here to talk to."
	var foe: int = foes[0]
	var ours: float = (near.get(by, []) as Array).size()
	var hurt: float = near[foe].filter(func(u): return u.hp < u.max_hp * 0.6).size()
	var p: float = 0.35 + hurt / maxf(near[foe].size(), 1.0) * 0.4 + (0.15 if ours >= near[foe].size() else -0.1)
	if w.get("standoffs") != null: p += (w.standoffs.credibility_of(by) - 50.0) * 0.006
	if randf() > p: return "%s's commander refuses." % w.diplomacy.name_of(foe)
	truce(at, 60.0, by, foe, 60.0)
	for u in near.get(by, []) + near[foe]:
		if not u.get("vehicle", false): u.hp = minf(float(u.max_hp), float(u.hp) + float(u.max_hp) * 0.25)
	if by == 0: w.hud.notice("Local ceasefire: one minute to bring in the wounded. An attack now would break your word.", at)
	return ""

## Every prisoner on both sides goes home, by agreement between commanders.
func swap_prisoners(foe: int) -> String:
	if w.soldiers == null or w.soldiers.held_by(0, foe) + w.soldiers.held_by(foe, 0) == 0: return "Neither side holds prisoners."
	if randf() > 0.55 + (w.standoffs.credibility_of(0) - 50.0) * 0.006 if w.get("standoffs") != null else 0.55: return "%s will not swap prisoners now." % w.diplomacy.name_of(foe)
	var home = w.soldiers.exchange(0, foe)
	if w.get("standoffs") != null: w.standoffs.trust(0, 2.0, "")
	return "Prisoners exchanged: %s went home." % str(home)

## An order to attack inside a truce breaks it, and everybody hears of it.
func broke_truce(units: Array, target: Dictionary) -> void:
	for t in truces.duplicate():
		if Vector2(t.at.x - target.node.position.x, t.at.z - target.node.position.z).length() <= float(t.r) and int(target.owner) in [t.a, t.b] and units.any(func(u): return int(u.owner) in [t.a, t.b]):
			truces.erase(t)
			if w.get("standoffs") != null: w.standoffs.trust(int(units[0].owner), -15.0, "breaking a local ceasefire")

# ---------------------------------------------------------------- occupation

func set_policy(b: Dictionary, policy: String) -> String:
	var r := of(b)
	if not occupied(b): return "%s is not occupied." % r.name
	if policy == "annex": return annex(b)
	r.policy = policy
	if policy == "exploit" and w.get("standoffs") != null: w.standoffs.trust(int(b.owner), -3.0, "exploiting %s" % r.name)
	return ""

## The town becomes part of the nation: all its output, and one leap of anger unless its people are ready.
func annex(b: Dictionary) -> String:
	var r := of(b)
	var willing: bool = float(r.compliance) >= 60.0
	if w.get("politics") != null and not w.politics.may_annex(int(b.owner), willing): return "The law on occupied land does not allow annexation%s." % ("" if willing else " against a town's will: it needs 60 compliance, or the right to annex")
	r.founder = int(b.owner)
	r.policy = ""
	if willing:
		r.resistance = 0.0
	else:
		r.resistance = 0.0
		for g in r.groups: r.groups[g] = maxf(5.0, float(r.groups[g]) - 30.0)
		if w.get("standoffs") != null: w.standoffs.trust(int(b.owner), -10.0, "annexing %s by force" % r.name)
		for i in range(1, w.diplomacy.n):
			if i != b.owner and not w.diplomacy.defeated(i): w.diplomacy.change(int(b.owner), i, -6.0)
	if b.owner == 0: w.hud.notice("%s is annexed%s." % [r.name, "" if willing else " against the will of its people; the world protests"], b.root.position)
	return ""

func _occupation(b: Dictionary, dt: float) -> void:
	var r := of(b)
	var p: Dictionary = POLICIES[r.policy]
	var men: int = (troops_near(b.root.position, GARRISON).get(int(b.owner), []) as Array).size()
	var police := 3.0 if float(r.compliance) >= 25.0 else 0.0
	var need := 2.0 + buildings_of(b).size() * 0.4
	var quiet := clampf((men + police) / need, 0.0, 1.5)
	var pull: float = float(p.res)
	if r.policy == "military": pull = 0.10 - 0.24 * quiet
	elif quiet < 0.5: pull += 0.07
	if hall.has_decree(r, "curfew"): pull -= 0.05
	if w.get("politics") != null: pull += w.politics.occupation_pull(int(b.owner))
	if pull < 0.0 and float(r.resistance) <= float(p.floor): pull = 0.0
	r.resistance = clampf(float(r.resistance) + pull * dt, 0.0, 100.0)
	r.compliance = clampf(float(r.compliance) + (float(p.comp) * (0.4 if float(r.resistance) > 50.0 else 1.0)) * dt, 0.0, 100.0)
	if r.policy == "local":
		if b.owner == 0: w.economy.res.money = maxf(0.0, w.economy.res.money - LOCAL_COSTS * dt)
	r.quiet = quiet
	var risk: float = dt * (0.5 if hall.has_decree(r, "curfew") else 1.0) * (1.0 - 0.45 * minf(quiet, 1.0))
	if float(r.resistance) >= 25.0 and randf() < risk * float(r.resistance) / 100.0 / SABOTAGE_EVERY:
		_sabotage(b, r)
	if float(r.resistance) >= 50.0 and randf() < risk * float(r.resistance) / 100.0 / 90.0:
		_cell(b, r, 2)
	if float(r.resistance) >= 75.0 and float(r.get("revolt_at", -999.0)) + 180.0 < w.game_time and randf() < risk / 40.0:
		r.revolt_at = w.game_time
		_cell(b, r, 6)
		if b.owner == 0: w.hud.notice("REVOLT in %s: the town has risen against you." % r.name, b.root.position)

func _sabotage(b: Dictionary, r: Dictionary) -> void:
	var own: Array = buildings_of(b).filter(func(x): return x.key != "hq")
	if own.is_empty(): return
	var x: Dictionary = own[randi() % own.size()]
	x.hp = maxf(float(x.max_hp) * 0.15, float(x.hp) - float(x.max_hp) * 0.2)
	x.fire = maxf(float(x.get("fire", 0.0)), 0.3)
	w.logistics.damage_at(b.root.position + Vector3(randf_range(-30, 30), 0, randf_range(-30, 30)), 14.0, 160.0)
	var men: Array = troops_near(b.root.position, GARRISON).get(int(b.owner), [])
	if not men.is_empty():
		var m: Dictionary = men[randi() % men.size()]
		m.hp = maxf(1.0, float(m.hp) - float(m.max_hp) * 0.25)
	if b.owner == 0: w.hud.notice("Resistance in %s: %s sabotaged." % [r.name, x.def.name], x.root.position)

## An armed cell of the founder's people appears at the edge of the town (while their nation still stands and is at war).
func _cell(b: Dictionary, r: Dictionary, count: int) -> void:
	var side: int = int(r.founder)
	if side == b.owner or w.diplomacy.defeated(side) or not w.hostile(side, b.owner) or w.units.size() > 420:
		_sabotage(b, r)
		return
	var turn := randf() * TAU
	for i in range(count):
		var at: Vector3 = b.root.position + Vector3(cos(turn + i * 0.3), 0, sin(turn + i * 0.3)) * 36.0
		if w.open_ground(at):
			var u: Dictionary = w.spawn_unit("soldier", at, side)
			u.partisan = true
			u.foreign_recruit = true
			w.order_move([u], b.root.position, true)
	if b.owner == 0 and count < 6: w.hud.notice("An armed cell strikes in %s." % r.name, b.root.position)

## How much of its worth a town's building yields: 1 at home, less under occupation, protest or strike.
func output(b: Dictionary) -> float:
	if holder_of(b) >= 0: return 0.0
	if not enabled() or info.is_empty(): return 1.0
	var town = w.logistics.settlement_of(b)
	if town == null or not info.has(key_of(town)): return 1.0
	return output_of(town)

func output_of(town: Dictionary) -> float:
	var r := of(town)
	var m: float = POLICIES[r.policy].out if str(r.policy) != "" else 1.0
	if str(r.policy) != "" and float(r.resistance) >= 50.0: m *= 0.6
	if str(r.policy) == "" and float(r.resistance) > 0.0: m *= 1.0
	return m * hall.output(r)

## A rival's income for the towns it has founded, taken and lost (it does not count them otherwise). Yours grows with your
## towns and citizens; without this a rival earned at the fortieth minute what it earned at the first.
const TOWN_INCOME := 0.06      # for each town of its own beyond the capital
const TOWN_INCOME_MAX := 0.45
func income_mult(owner: int) -> float:
	if not enabled(): return 1.0
	var m := 1.0
	if owner > 0:
		m += minf(TOWN_INCOME * maxi(0, int(own_towns.get(owner, 0)) - 1), TOWN_INCOME_MAX)
		for k in info:
			var r: Dictionary = info[k]
			if int(r.owner) == owner and str(r.policy) != "": m += 0.12 * float(POLICIES[r.policy].out)
			elif int(r.founder) == owner and int(r.owner) != owner: m -= 0.10
	return maxf(m, 0.5)

## Mean resistance over the towns `owner` occupies (0 when it occupies none).
func unrest(owner: int) -> float:
	var sum := 0.0
	var count := 0
	for b in halls(owner):
		if occupied(b):
			sum += float(of(b).resistance)
			count += 1
	return sum / count if count > 0 else 0.0

## A new town, or one whose hall was destroyed (world.destroy_building).
func destroyed(b: Dictionary) -> void:
	if b.key in HALLS: info.erase(key_of(b))

# ---------------------------------------------------------------- provinces

## Centres on the towns' starting places, the deposits, the high ground and the open country between, no two close together;
## every land hex belongs to the nearest.
func _lay_provinces() -> void:
	provinces.clear()
	var t: Node = w.territory
	if t == null or t.owner_of.is_empty(): return
	var gap: float = clampf(float(w.map.mapSize) / 9.0, 70.0, 170.0)
	var seeds: Array = []
	for b in w.buildings:
		if b.key in HALLS and not b.dead: _seed(seeds, "town", b.root.position, gap * 0.6)
	var points := {}
	for d in w.deposits:
		if not d.get("water", false): _seed(seeds, "deposit", d.pos, gap)
	var order: Array = range(t.owner_of.size()).filter(func(i): return t.terrain[i] != t.Terrain.WATER)
	for i in order:
		if t.terrain[i] == t.Terrain.MOUNTAIN: _seed(seeds, "hill", t.center(i), gap)
	for i in order:
		if t.terrain[i] == t.Terrain.COAST: _seed(seeds, "port", t.center(i), gap * 1.3)
	for i in order: _seed(seeds, "junction" if (i % 3) == 0 else "field", t.center(i), gap)
	points.clear()
	for k in range(seeds.size()):
		var s: Dictionary = seeds[k]
		provinces.append({"name": "%s %s" % [PROVINCE_NAMES[(k * 7) % PROVINCE_NAMES.size()], PROVINCE_SUFFIX[s.kind]], "kind": s.kind, "at": s.at, "cell": t.cell_of(s.at), "cells": [], "by": -1, "hold": 0.0})
	province_of.resize(t.owner_of.size())
	province_of.fill(-1)
	for i in order:
		var c: Vector3 = t.center(i)
		var best := -1
		var best_d := INF
		for k in range(provinces.size()):
			var d2: float = Vector2(c.x - provinces[k].at.x, c.z - provinces[k].at.z).length_squared()
			if d2 < best_d:
				best_d = d2
				best = k
		province_of[i] = best
		if best >= 0: provinces[best].cells.append(i)

func _seed(seeds: Array, kind: String, at: Vector3, gap: float) -> void:
	for s in seeds:
		if Vector2(s.at.x - at.x, s.at.z - at.z).length() < gap: return
	seeds.append({"kind": kind, "at": Vector3(at.x, 0, at.z)})

func province_at(at: Vector3) -> Dictionary:
	if province_of.is_empty(): return {}
	var i: int = w.territory.cell_of(at)
	return provinces[province_of[i]] if i >= 0 and i < province_of.size() and province_of[i] >= 0 else {}

func _count_own() -> void:
	own_towns.clear()
	for b in halls():
		if not occupied(b): own_towns[int(b.owner)] = int(own_towns.get(int(b.owner), 0)) + 1

func holder(p: Dictionary) -> int:
	return w.territory.owner_of[int(p.cell)]

func provinces_of(owner: int) -> Array:
	return provinces.filter(func(p): return holder(p) == owner)

## Whoever stands alone on a centre in enemy land gains the province hex by hex, from the centre outward.
func _hold_provinces(dt: float) -> void:
	var t: Node = w.territory
	if t == null or provinces.is_empty(): return
	var on := {}
	var town_land: Dictionary = orders.lands()   # (a town's own land goes with the town)
	for u in w.units:
		if not _fights(u): continue
		var i: int = t.cell_of(u.node.position)
		var k: int = province_of[i]
		var hall = town_land.get(i)
		if hall != null and w.hostile(int(u.owner), int(hall.owner)) and not orders.wants(u, hall): continue
		if k >= 0 and Vector2(u.node.position.x - provinces[k].at.x, u.node.position.z - provinces[k].at.z).length() < 30.0:
			on.get_or_add(k, {})[int(u.owner)] = true
	var changed := false
	for k in on:
		var p: Dictionary = provinces[k]
		var sides: Array = on[k].keys()
		if sides.size() != 1: continue
		var by: int = sides[0]
		var loose: Array = p.cells.filter(func(i): return t.owner_of[i] >= 0 and t.owner_of[i] != by and w.hostile(by, t.owner_of[i]) and not town_land.has(i))
		if loose.is_empty():
			p.hold = 0.0
			continue
		p.hold = float(p.hold) + dt if int(p.by) == by else 0.0
		p.by = by
		if float(p.hold) < 20.0: continue
		loose.sort_custom(func(a, b): return t.center(a).distance_squared_to(p.at) < t.center(b).distance_squared_to(p.at))
		for i in loose.slice(0, 2):
			var c: Vector3 = t.center(i)
			if w.buildings.any(func(b): return not b.dead and b.owner == t.owner_of[i] and b.root.position.distance_to(c) < 26.0): continue
			t.owner_of[i] = by
			t.control[i] = 25.0
			changed = true
	if changed: t._dirty = true

## Land of each nation that no chain of its own hexes joins to one of its towns or harbours.
func _find_cut() -> void:
	var t: Node = w.territory
	if t == null: return
	cut.clear()
	var joined := PackedByteArray()
	joined.resize(t.owner_of.size())
	var queue: Array = []
	for b in w.buildings:
		if b.dead or not b.built or not (b.key in HALLS or b.key in ["shipyard", "port", "airfield"]): continue
		if b.key in HALLS and b.key != "hq" and not b.get("supplied", true): continue
		var i: int = t.cell_of(b.root.position)
		if t.owner_of[i] == b.owner and joined[i] == 0:
			joined[i] = 1
			queue.append(i)
	while not queue.is_empty():
		var i: int = queue.pop_back()
		for j in t.neighbours(i):
			if joined[j] == 0 and t.owner_of[j] == t.owner_of[i]:
				joined[j] = 1
				queue.append(j)
	for i in range(t.owner_of.size()):
		if t.owner_of[i] >= 0 and joined[i] == 0 and t.terrain[i] != t.Terrain.WATER:
			cut.get_or_add(t.owner_of[i], {})[i] = true

func is_cut(owner: int, cell: int) -> bool:
	return cut.has(owner) and cut[owner].has(cell)

## What the centres a nation holds give it: sight and guns from hills, faster supply from junctions, a deposit's trickle.
func centre_count(owner: int, kind: String) -> int:
	var c := 0
	for p in provinces:
		if p.kind == kind and holder(p) == owner and not is_cut(owner, int(p.cell)): c += 1
	return c

# ---------------------------------------------------------------- save

func capture() -> Dictionary:
	return {"info": info.duplicate(true), "named": _named, "spare": spare, "taken": taken, "hall": hall.capture(), "blocks": blocks.capture(),
		"provinces": provinces.map(func(p): return [p.name, p.kind, p.at.x, p.at.z])}

func restore(data: Dictionary) -> void:
	info = data.get("info", {}).duplicate(true)
	for k in info:
		for n in ["founder", "owner", "by"]: info[k][n] = int(info[k][n])
		hall.found(info[k])
	_named = int(data.get("named", 0))
	spare = bool(data.get("spare", true))
	taken = int(data.get("taken", 0))
	truces.clear()
	hall.restore(data.get("hall", {}))
	blocks.restore(data.get("blocks", {}))
	var saved: Array = data.get("provinces", [])
	if saved.is_empty() or w.territory == null:
		_lay_provinces()
		return
	provinces.clear()
	for s in saved:
		var at := Vector3(float(s[2]), 0, float(s[3]))
		provinces.append({"name": str(s[0]), "kind": str(s[1]), "at": at, "cell": w.territory.cell_of(at), "cells": [], "by": -1, "hold": 0.0})
	province_of.resize(w.territory.owner_of.size())
	province_of.fill(-1)
	for i in range(province_of.size()):
		if w.territory.terrain[i] == w.territory.Terrain.WATER: continue
		var c: Vector3 = w.territory.center(i)
		var best := 0
		for k in range(1, provinces.size()):
			if c.distance_squared_to(provinces[k].at) < c.distance_squared_to(provinces[best].at): best = k
		province_of[i] = best
		provinces[best].cells.append(i)

func clear() -> void:
	info.clear()
	truces.clear()
	cut.clear()
	_named = 0
	hall.clear()

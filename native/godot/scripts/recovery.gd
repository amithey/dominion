extends RefCounted
## Rebuilding towns after a war (native/LATE-GAME-2026-12-27.md).
##
## Every building that is destroyed is remembered: what stood where, and which way it faced. A reconstruction programme for a
## town is one decision and one payment: contractors mend what is damaged, clear the ruins and put back what was lost on its
## own lot, and repair the roads. It costs a quarter more than building the same by hand, and gives what that does not: the
## people of the town see their streets come back. In an occupied town it is the strongest argument an occupier has.
## The same programme can be paid for in a friend's town (foreign_aid.gd), and rivals rebuild their own.

const STEP := 1.0
const PREMIUM := 1.25
const REACH := 110.0             # a lost building belongs to the nearest town within this
const ROADS := 60.0
const ROAD_COST := 15.0
const LONGEST := 150.0
const NEXT := 5.0                # seconds between two lots
const MEND := 0.02               # of full strength a second
const FORGET := 2400.0
const MOST := 160
const LEAST := 60.0              # less than this is a repair, not a programme

var w: Node
var lost: Array = []       # {key, owner, at: [x, y, z], turn, t}
var jobs: Array = []       # {town, owner, payer, lots, left, next, cost, put, all, skipped}
var done: Array = []       # [game time, payer, owner, town's name, buildings put back, cost]
var _t := 0.0
var _slow := 0.0
var _asking: Array = []

func _init(world: Node) -> void:
	w = world

func enabled() -> bool:
	return w.towns != null and w.towns.enabled()

## A building came down (world.destroy_building).
func destroyed(b: Dictionary) -> void:
	if not b.get("built", false) or b.key == "hq" or w.GreatWorks.is_work(b.key) or not w.building_defs.has(b.key): return
	var at: Vector3 = b.root.position
	lost.append({"key": b.key, "owner": int(b.owner), "at": [at.x, at.y, at.z], "turn": int(b.get("turn", 0)), "t": w.game_time})
	if lost.size() > MOST: lost.pop_front()

static func _at(e: Dictionary) -> Vector3:
	return Vector3(float(e.at[0]), float(e.at[1]), float(e.at[2]))

func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

func _worth(key: String) -> float:
	var def: Dictionary = w.building_defs[key]
	return w.ai.weighted_cost(def.get("base_cost", def.cost))

## Is the lot still empty? Somebody may have built there since.
func _empty(e: Dictionary) -> bool:
	var there = w.district_hex.get(w.logistics.world_hex(_at(e)))
	return there == null or there.dead or not w.is_district(e.key)

## What a town has lost and may have back: the lots nearest to it.
func lots(town: Dictionary, halls: Array = []) -> Array:
	if halls.is_empty(): halls = w.towns.halls()
	var out := []
	for e in lost:
		var at := _at(e)
		var gap := _flat(at, town.root.position)
		if gap > REACH or w.game_time - float(e.t) > FORGET or not _empty(e): continue
		if halls.any(func(h): return not is_same(h, town) and _flat(h.root.position, at) < gap): continue
		out.append(e)
	return out

## The same for every town at once: {its root's id: [lots]}. (Town by town it took a third of a second late in a long war.)
func _lots_by_town(halls: Array) -> Dictionary:
	var out := {}
	for e in lost:
		if w.game_time - float(e.t) > FORGET: continue
		var at := _at(e)
		var near = null
		var gap := REACH
		for h in halls:
			var d := _flat(h.root.position, at)
			if d <= gap:
				gap = d
				near = h
		if near != null and _empty(e): out.get_or_add(near.root.get_instance_id(), []).append(e)
	return out

func damaged(town: Dictionary) -> Array:
	var halls: Dictionary = w.logistics.towns_by_owner()
	return w.buildings.filter(func(b): return b.hp < b.max_hp * 0.99 and b.built and not b.dead and b.owner == town.owner and is_same(w.logistics.settlement_of(b, halls), town))

func _all_broken() -> Array:
	return w.logistics.edges.values().filter(func(e): return minf(e.half[0], e.half[1]) < float(e.max_hp) * 0.99)

func _broken_roads(town: Dictionary, broken = null) -> Array:
	return (_all_broken() if broken == null else broken).filter(func(e): return _flat(w.logistics.hex_center(e.a), town.root.position) <= ROADS)

## What rebuilding this town takes: {cost, lots, damaged, roads}.
func survey(town: Dictionary, known = null, broken = null) -> Dictionary:
	var out := {"lots": lots(town) if known == null else known, "damaged": damaged(town), "roads": _broken_roads(town, broken), "cost": 0.0}
	var sum := 0.0
	for e in out.lots: sum += _worth(e.key)
	for b in out.damaged: sum += (_worth(b.key) if not w.GreatWorks.is_work(b.key) else w.works.cost(b.owner, b.key)) * (1.0 - float(b.hp) / float(b.max_hp)) * 0.4
	out.cost = roundf((sum * PREMIUM + out.roads.size() * ROAD_COST) / 10.0) * 10.0
	return out

## The towns of `owner` with something to rebuild, the worst first: [{town, cost, lots, damaged, roads}].
func needs(owner: int) -> Array:
	var out := []
	var halls: Array = w.towns.halls()
	var by_town := _lots_by_town(halls)
	var broken := _all_broken()
	for town in halls:
		if town.owner != owner or not job_of(town).is_empty(): continue
		var s := survey(town, by_town.get(town.root.get_instance_id(), []), broken)
		if float(s.cost) < LEAST: continue
		s.town = town
		out.append(s)
	out.sort_custom(func(a, b): return float(a.cost) > float(b.cost))
	return out

func job_of(town: Dictionary) -> Dictionary:
	for j in jobs:
		if j.town == w.towns.key_of(town): return j
	return {}

func blocked(town: Dictionary) -> String:
	if not enabled(): return "Not in this kind of match"
	if not job_of(town).is_empty(): return "Being rebuilt"
	for id in w.towns.troops_near(town.root.position, 60.0):
		if w.hostile(int(id), int(town.owner)): return "There is fighting in the town"
	return ""

## `payer` rebuilds a town: its own, or a friend's.
func start(town: Dictionary, payer: int) -> String:
	var why := blocked(town)
	if why != "": return why + "."
	var s := survey(town)
	if float(s.cost) < LEAST: return "There is nothing to rebuild in %s." % w.towns.name_of(town)
	if payer == 0:
		if not w.economy.pay({"money": s.cost}): return "Rebuilding %s costs $%d." % [w.towns.name_of(town), int(s.cost)]
	elif not w.works.spend(payer, s.cost): return "Too dear."
	for e in s.lots: lost.erase(e)
	for r in s.roads:
		r.half = [float(r.max_hp), float(r.max_hp)]
		r.hp = float(r.max_hp)
	if not s.roads.is_empty():
		w.logistics.dirty = true
		w.streets_changed()
		w._notify_traffic()
	jobs.append({"town": w.towns.key_of(town), "owner": int(town.owner), "payer": payer, "lots": s.lots, "left": LONGEST, "next": 1.0, "cost": s.cost, "put": 0, "all": s.lots.size(), "tries": 0})
	var name: String = w.towns.name_of(town)
	if payer != 0 and int(town.owner) == 0: w.hud.notice("%s pays for the rebuilding of %s: $%d." % [w.diplomacy.name_of(payer), name, int(s.cost)], town.root.position)
	return "%s is being rebuilt: %d building%s to put back, %d to mend." % [name, s.lots.size(), "" if s.lots.size() == 1 else "s", s.damaged.size()]

func _hall(j: Dictionary):
	for h in w.towns.halls():
		if w.towns.key_of(h) == j.town: return h
	return null

func update(delta: float) -> void:
	if not enabled() or w.match_stopped(): return
	_t += delta
	if _t < STEP: return
	var dt := _t
	_t = 0.0
	for j in jobs.duplicate(): _work(j, dt)
	_slow += dt
	if _slow >= 20.0:
		_slow = 0.0
		_asking = w.ai.nations.filter(func(n): return not n.defeated)
	elif not _asking.is_empty(): _rival(int(_asking.pop_back().id))   # (one nation a second)

func _work(j: Dictionary, dt: float) -> void:
	var town = _hall(j)
	if town == null or int(town.owner) != int(j.owner):   # the town fell, or is no more: the contractors go home
		jobs.erase(j)
		if int(j.payer) == 0: w.hud.notice("The rebuilding stops: the town is no longer %s." % ("yours" if int(j.owner) == 0 else "theirs"))
		return
	j.left = float(j.left) - dt
	j.next = float(j.next) - dt
	var hurt := damaged(town)
	for b in hurt:
		if float(b.get("fire", 0.0)) > 0.001 or w.game_time - float(b.get("last_hit", -100.0)) < 6.0: continue
		b.hp = minf(b.max_hp, b.hp + b.max_hp * MEND * dt)
		preload("res://scripts/building_fires.gd").sync_damage_state(w, b)
		if b.hp >= b.max_hp and w.wounds != null: w.wounds.mended(b)
	if not j.lots.is_empty() and float(j.next) <= 0.0:
		j.next = NEXT
		_put_back(j, town)
	if (j.lots.is_empty() and hurt.is_empty() and not _sites(town)) or float(j.left) <= 0.0: _finish(j, town)

func _sites(town: Dictionary) -> bool:
	return w.buildings.any(func(b): return b.get("contract", false) and not b.get("mayor", false) and not b.built and not b.dead and b.owner == town.owner and _flat(b.root.position, town.root.position) <= REACH)

func _put_back(j: Dictionary, town: Dictionary) -> void:
	var e: Dictionary = j.lots[0]
	var owner: int = town.owner
	var why: String = w.site_problem(e.key, _at(e), owner)
	if why == "Units in the way" and int(j.tries) < 3:
		j.tries = int(j.tries) + 1
		return
	j.tries = 0
	j.lots.pop_front()
	if why != "":   # the land is another's now, or poisoned: that share of the money comes back
		var back := roundf(_worth(e.key) * PREMIUM)
		if int(j.payer) == 0: w.economy.refund({"money": back})
		else: w.works.fund[int(j.payer)] = float(w.works.fund.get(int(j.payer), 0.0)) + back
		return
	var b: Dictionary = w.place_building(e.key, _at(e), owner, false, int(e.turn))
	b.contract = true   # (contractors: world.update_construction)
	w.close_navigation(b.root.position, w.DISTRICT_NAV_SIZE if w.is_district(e.key) else b.footprint)
	w.streets_changed()
	j.put = int(j.put) + 1

func _finish(j: Dictionary, town: Dictionary) -> void:
	jobs.erase(j)
	var owner: int = town.owner
	var payer: int = j.payer
	var r: Dictionary = w.towns.of(town)
	for k in r.get("groups", {}): r.groups[k] = minf(100.0, float(r.groups[k]) + 14.0)
	if w.towns.occupied(town):
		r.resistance = maxf(0.0, float(r.resistance) - 25.0)
		r.compliance = minf(100.0, float(r.compliance) + 18.0)
	if w.support != null: w.support.change(owner, 4.0)
	if w.politics != null and w.politics.enabled: w.politics.please("citizens", 6.0, owner)
	done.append([int(w.game_time), payer, owner, str(r.name), int(j.put), int(j.cost)])
	if payer != owner: w.aid.thanked(payer, owner, 14.0, 6.0)
	if payer == 0 or owner == 0: w.hud.notice("%s is rebuilt: %d of %d lost buildings stand again%s." % [r.name, int(j.put), int(j.all), "" if payer == owner else (", and %s will not forget it" % w.diplomacy.name_of(owner) if payer == 0 else ", by the help of %s" % w.diplomacy.name_of(payer))], town.root.position)
	elif int(j.put) >= 3: w.hud.notice("World news: %s rebuilds %s after the war." % [w.diplomacy.name_of(payer), r.name])

## A rival rebuilds when the guns are silent, the worst town first.
func _rival(id: int) -> void:
	if not w.diplomacy.enemies_of(id).is_empty() or jobs.any(func(j): return int(j.payer) == id): return
	if lost.is_empty(): return
	for s in needs(id):
		if s.lots.is_empty() or w.works.has(id) < float(s.cost): continue
		start(s.town, id)
		return

func capture() -> Dictionary:
	return {"lost": lost, "jobs": jobs, "done": done, "sites": w.buildings.filter(func(b): return b.get("contract", false) and not b.built and not b.dead).map(func(b): return w.towns.key_of(b))}.duplicate(true)

func restore(data: Dictionary) -> void:
	lost = data.get("lost", []).duplicate(true)
	jobs = data.get("jobs", []).duplicate(true)
	done = data.get("done", []).duplicate(true)
	for j in jobs:
		for k in ["owner", "payer", "put", "all", "tries"]: j[k] = int(j[k])
	for e in lost: e.owner = int(e.owner)
	var sites: Array = data.get("sites", [])
	for b in w.buildings:
		if not b.built and w.towns.key_of(b) in sites: b.contract = true

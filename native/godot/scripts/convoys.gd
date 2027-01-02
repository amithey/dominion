extends RefCounted
## Supply on wheels: in wartime a nation's towns live on what its lorries bring.
##
## A road (or railway) still has to join a town to the capital (logistics.gd). At war, lorries also
## drive that road from the capital, and each town keeps a store of three loads. A load that arrives
## refills it; a lorry destroyed on the way costs it one; an empty store cuts the town off just as a
## broken road does, until the next lorry gets through. In peacetime the store is full and nothing
## drives. So a road can be starved without touching it: lie in wait beside it, or guard your own.
##
##   Ambush   whoever destroys a lorry takes part of its load
##   Escort   troops right-clicked onto one of your lorries guard that town's road from then on
##   Rivals   send small parties against your roads (and each other's)
##
## The lorries are the nation's Field Supply Truck, driven by the state: they cost nothing, take no
## room in the army and take no orders.

const Future := preload("res://scripts/future_weapons.gd")
const FULL := 3
const EVERY := 45.0          # seconds between lorries to one town
const HURRY := 15.0          # when its store is empty
const FIRST := 12.0
const MAX_PER_NATION := 4
const LOOT := {"money": 90.0, "oil": 12.0}
const RAID_EVERY := 130.0
const RAID_PARTY := 3
const ESCORT_GAP := 9.0
const TICK := 0.5

var w: Node
var _t := 0.0
var _raid := {}              # rival -> seconds to its next party
var delivered := 0
var lost_loads := 0

func _init(world: Node) -> void:
	w = world

static func is_lorry(u: Dictionary) -> bool:
	return u.has("convoy") and not u.has("merchant")   # (freighters: merchants.gd)

static func store(town: Dictionary) -> int:
	return int(town.get("store", FULL))

## Whether a town has anything left to live on (logistics.update_supply).
static func fed(town) -> bool:
	return town == null or store(town) > 0

func at_war(owner: int) -> bool:
	return w.diplomacy != null and not w.diplomacy.enemies_of(owner).is_empty()

func lorries(owner := -1) -> Array:
	return w.units.filter(func(u): return is_lorry(u) and not u.dead and (owner < 0 or int(u.owner) == owner))

func _towns() -> Array:
	return w.buildings.filter(func(b): return not b.dead and b.built and b.def.get("settlement") != null and b.key != "hq")

func update(delta: float) -> void:
	_t += delta
	if _t < TICK:
		return
	var dt := _t
	_t = 0.0
	var count := {}
	var running := lorries()
	for u in running:
		count[int(u.owner)] = int(count.get(int(u.owner), 0)) + 1
		_drive(u)
	for town in _towns():
		var owner := int(town.owner)
		if not at_war(owner):
			if store(town) != FULL:
				town.store = FULL
				w.logistics.dirty = true
			town.erase("next_lorry")
			continue
		town.next_lorry = float(town.get("next_lorry", FIRST + randf() * 10.0)) - dt
		if store(town) <= 0:
			town.next_lorry = minf(town.next_lorry, HURRY)
		if town.next_lorry > 0.0 or int(count.get(owner, 0)) >= MAX_PER_NATION:
			continue
		if running.any(func(u): return is_same(u.convoy, town)):
			continue
		town.next_lorry = EVERY
		if not send(town).is_empty():
			count[owner] = int(count.get(owner, 0)) + 1
	_escorts()
	_raids(dt)

# ---------------------------------------------------------------- the road

## The road from the capital to `town`, as points on the ground between the two (not in the towns themselves).
func road_to(town: Dictionary) -> PackedVector3Array:
	var out := PackedVector3Array()
	var owner := int(town.owner)
	var goal: Vector2i = w.logistics.world_hex(town.root.position)
	var graph := {}
	for e in w.logistics.edges.values():
		if int(e.owner) != owner or e.hp <= 0.0:
			continue
		graph.get_or_add(e.a, []).append(e.b)
		graph.get_or_add(e.b, []).append(e.a)
	var from := {}
	var queue: Array = []
	for b in w.buildings:
		if int(b.owner) == owner and b.key == "hq" and not b.dead:
			var h: Vector2i = w.logistics.world_hex(b.root.position)
			from[h] = h
			queue.append(h)
	while not queue.is_empty():
		var h: Vector2i = queue.pop_front()
		if h == goal:
			break
		for n in graph.get(h, []):
			if not from.has(n):
				from[n] = h
				queue.append(n)
	if not from.has(goal) or from[goal] == goal:
		return out
	var h: Vector2i = from[goal]
	while from[h] != h:
		out.insert(0, w.logistics.hex_center(h))
		h = from[h]
	return out

## One lorry leaves the capital for `town`. {} when no road takes it there.
func send(town: Dictionary) -> Dictionary:
	var road := road_to(town)
	if road.size() < 2:
		return {}
	var u: Dictionary = w.spawn_unit("supplyTruck", road[0], int(town.owner))
	u.convoy = town
	u.road = road
	u._fuel_m = 0.0
	u.heading = atan2(road[1].x - road[0].x, road[1].z - road[0].z)
	w.place_on_ground(u, road[0])
	_on_road(u)
	return u

func _on_road(u: Dictionary) -> void:
	var road: PackedVector3Array = u.road
	var at: Vector3 = u.node.position
	var next := 0
	var best := INF
	for i in range(road.size()):
		var d := Vector2(road[i].x - at.x, road[i].z - at.z).length()
		if d < best:
			best = d
			next = i
	next = mini(next + 1, road.size() - 1)
	u.target = road[road.size() - 1]
	u.path = road.slice(next)
	u.path_goal = u.target
	u.repath = 0.8
	u.best_rem = INF
	u.best_go = INF
	u.stall = 0.0
	u.stuck = 0

func _drive(u: Dictionary) -> void:
	var town: Dictionary = u.convoy
	if town.dead or int(town.owner) != int(u.owner) or not at_war(int(u.owner)):
		Future.stow(w, u)   # nowhere to go, or nothing to run from: it goes home
		return
	var end: Vector3 = u.road[u.road.size() - 1]
	if Vector2(u.node.position.x - end.x, u.node.position.z - end.z).length() < 4.0:
		_arrive(u, town)
	elif u.target == null and not u.has("track_left"):
		_on_road(u)

func _arrive(u: Dictionary, town: Dictionary) -> void:
	delivered += 1
	var was := store(town)
	town.store = mini(FULL, was + 1)
	if was == 0:
		w.logistics.dirty = true
	Future.stow(w, u)

## A lorry was destroyed (world.kill).
func lost(u: Dictionary) -> void:
	var town = u.get("convoy")
	if town == null or town.dead:
		return
	lost_loads += 1
	town.store = maxi(0, store(town) - 1)
	w.logistics.dirty = true
	var by := int(u.get("last_by", -1))
	if by == 0:
		w.economy.refund(LOOT)
	elif by > 0:
		for n in w.ai.nations:
			if int(n.id) == by:
				n.money += float(LOOT.money) + float(LOOT.oil) * 2.0
	if w.hud == null:
		return
	if int(u.owner) == 0:
		w.hud.notice("Your supply lorry to the %s was destroyed: %d of %d loads left there. Guard the road." % [town.def.name, town.store, FULL], u.node.position)
	elif by == 0:
		w.hud.notice("Ambush: a supply lorry of %s destroyed. You take $%d and %d oil." % [w.diplomacy.name_of(int(u.owner)), int(LOOT.money), int(LOOT.oil)], u.node.position)

# ---------------------------------------------------------------- guards and raiders

## Your lorry under the mouse, or null.
func under(screen: Vector2) -> Variant:
	return w.Picking.pick(w.camera, lorries(0).filter(func(u): return u.node.is_visible_in_tree()), screen)

func order_escort(list: Array, lorry: Dictionary) -> int:
	list = list.filter(func(u): return not u.dead and u.dmg > 0.0 and int(u.owner) == int(lorry.owner) and not u.get("fly", false) and not u.get("naval", false))
	if list.is_empty():
		return 0
	w.order_move(list, lorry.node.position, true)
	for i in range(list.size()):
		list[i].escort = lorry.convoy
		list[i].escort_slot = i
	if int(lorry.owner) == 0 and w.hud != null:
		w.hud.notice("%d unit%s now guard%s the road to the %s." % [list.size(), "" if list.size() == 1 else "s", "s" if list.size() == 1 else "", lorry.convoy.def.name])
	return list.size()

func _escorts() -> void:
	for u in w.units:
		if u.dead or not u.has("escort"):
			continue
		var town: Dictionary = u.escort
		if town.dead or int(town.owner) != int(u.owner):
			u.erase("escort")
			continue
		if u.enemy != null:
			continue
		var lorry = null
		for l in w.units:
			if is_lorry(l) and not l.dead and is_same(l.convoy, town):
				lorry = l
				break
		if lorry == null:
			continue   # it waits where it is for the next one
		var slot := int(u.get("escort_slot", 0))
		var ahead := Vector3(sin(lorry.heading), 0, cos(lorry.heading))
		var side := Vector3(ahead.z, 0, -ahead.x) * (1.0 if slot % 2 == 0 else -1.0)
		var spot: Vector3 = lorry.node.position + ahead * (12.0 - 8.0 * float(slot / 2)) + side * ESCORT_GAP
		if not w.open_ground(spot):
			spot = lorry.node.position - ahead * (8.0 + 4.0 * slot)
		if u.target != null and u.target.distance_to(spot) < 8.0 or u.node.position.distance_to(spot) < 7.0:
			continue
		u.target = spot
		u.attack_move = true
		u.pace = INF
		u.path = PackedVector3Array()
		u.best_rem = INF
		u.stall = 0.0
		u.stuck = 0

func _raids(dt: float) -> void:
	if w.ai == null or w.match_config.get("style", "standard") in ["sandbox", "defence"]:
		return
	for n in w.ai.nations:
		if n.defeated:
			continue
		_raid[n.id] = float(_raid.get(n.id, RAID_EVERY * randf_range(0.5, 1.2))) - dt * float(n.speed)
		if _raid[n.id] > 0.0:
			continue
		_raid[n.id] = RAID_EVERY * randf_range(0.8, 1.4)
		var prey: Array = lorries().filter(func(u): return w.hostile(n.id, u.owner))
		if not prey.is_empty():
			raid(n, prey[randi() % prey.size()])

func _idle(u: Dictionary) -> bool:
	if u.target != null or u.enemy != null or u.get("fly", false) or u.get("naval", false):
		return false
	return not u.has("general") and u.get("garrison_building") == null and w.ai.available(u)

## A small party goes to lie in wait halfway along the road. Returns who went.
func raid(n: Dictionary, lorry: Dictionary) -> Array:
	var spare: Array = w.units.filter(func(u): return int(u.owner) == int(n.id) and _idle(u) and w.effectiveness(u, lorry) > 0.0)
	if spare.size() < RAID_PARTY + 2:
		return []   # it keeps a guard at home
	var road: PackedVector3Array = lorry.road
	var spot: Vector3 = road[road.size() / 2]
	var route: PackedVector3Array = w.path_between(spare[0].node.position, spot)
	if route.is_empty() or Vector2(route[-1].x - spot.x, route[-1].z - spot.z).length() > 15.0:
		return []   # across the sea
	spare.sort_custom(func(a, b): return a.speed > b.speed)
	var party := spare.slice(0, RAID_PARTY)
	w.order_move(party, spot, true)
	return party

# ---------------------------------------------------------------- saves

func clear() -> void:
	_raid.clear()
	_t = 0.0
	delivered = 0
	lost_loads = 0

func capture() -> Dictionary:
	var towns := []
	for town in _towns():
		if store(town) != FULL:
			towns.append({"x": town.root.position.x, "z": town.root.position.z, "store": store(town)})
	var going := []
	for u in lorries():
		going.append({"x": u.node.position.x, "z": u.node.position.z, "hp": u.hp, "owner": u.owner, "town": [u.convoy.root.position.x, u.convoy.root.position.z]})
	var guards := []
	for u in w.units:
		if not u.dead and u.has("escort"):
			guards.append({"x": u.node.position.x, "z": u.node.position.z, "slot": u.get("escort_slot", 0), "town": [u.escort.root.position.x, u.escort.root.position.z]})
	return {"towns": towns, "lorries": going, "guards": guards}

func _town_at(x: float, z: float) -> Variant:
	for town in _towns():
		if Vector2(town.root.position.x - x, town.root.position.z - z).length() < 1.0:
			return town
	return null

func restore(data: Dictionary) -> void:
	clear()
	for t in data.get("towns", []):
		var town = _town_at(t.x, t.z)
		if town != null:
			town.store = int(t.store)
	for l in data.get("lorries", []):
		var town = _town_at(l.town[0], l.town[1])
		if town == null:
			continue
		var u := send(town)
		if u.is_empty():
			continue
		u.hp = float(l.hp)
		w.place_on_ground(u, Vector3(l.x, 0, l.z))
		_on_road(u)
	for g in data.get("guards", []):
		var town = _town_at(g.town[0], g.town[1])
		for u in w.units:
			if town != null and not u.dead and Vector2(u.node.position.x - g.x, u.node.position.z - g.z).length() < 0.1:
				u.escort = town
				u.escort_slot = int(g.slot)
				break
	w.logistics.dirty = true

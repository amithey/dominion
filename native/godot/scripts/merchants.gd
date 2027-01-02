extends RefCounted
## Trade at sea that can be fought over (native/FOURTEEN-2027-01.md, 2).
##
## Every trade route by sea has its freighter, and so has every rival with a harbour. They are real ships: warships, submarines,
## aircraft and mines sink them. What was aboard is lost, and the route waits for a new ship. A rival without its freighter cannot
## buy or sell on the world market until another sails. Nobody orders freighters about: route_traffic.gd steers them.
##
##   Raid trade   your warships look for the enemy's freighters by themselves, and lie in wait on his sea lane until one comes
##   Escort       warships right-clicked onto one of your freighters keep beside it and meet whoever attacks it
##   Sea mines    laid by warships, swept by small ones (war_tools.gd)
##
## In the unit: convoy (it takes no orders, costs nothing, is no part of the army) and merchant = the id of its route.

const TICK := 1.0
const NEW_SHIP := 60.0            # seconds until another freighter takes over the route
const RIVAL_CARGO := 260.0        # what a rival's nation loses with a ship, in money
const HARBOURS := ["port", "shipyard", "fishingWharf"]
const SEEN := 240.0               # a raider goes for a freighter this near, wherever it lies in wait
const BESIDE := 16.0

var w: Node
var sunk := {}                    # nation -> freighters lost
var asleep := false              # tests: no rival trade
var _t := 0.0
var _rivals := []                 # the sea lanes of the rivals: {id, owner, nation, shipment, until}
var _kept := {}                   # from a save: route id -> how far along its ship was

func _init(world: Node) -> void:
	w = world

static func is_one(u: Dictionary) -> bool: return u.has("merchant")

func ships(owner := -1) -> Array:
	return w.units.filter(func(u): return u.has("merchant") and not u.dead and (owner < 0 or int(u.owner) == owner))

## All routes that sail: yours from the market, one for each rival with a harbour and somebody to trade with.
func lanes() -> Array:
	var out := []
	for r in w.market.routes:
		if not r.get("overland", false): out.append({"id": "ship:%d" % r.id, "owner": 0, "nation": int(r.nation), "busy": r.shipment != null, "until": float(r.get("no_ship_until", 0.0))})
	return out + _rivals

func lane(id: String) -> Variant:
	for l in lanes():
		if l.id == id: return l
	return null

func harbour(owner: int) -> Variant:
	for b in w.buildings:
		if int(b.owner) == owner and b.built and not b.dead and (b.key in HARBOURS if owner > 0 else b.key == "port" or b.get("local_improvement") == "Harbour"): return b
	return null

## A rival whose freighter lies on the bottom: nothing in, nothing out (market.trade_ai).
func cut_off(nation: int) -> bool:
	return _rivals.any(func(l): return l.owner == nation and l.until > w.game_time)

func update(delta: float) -> void:
	_t += delta
	if _t < TICK: return
	_t = 0.0
	if not asleep: _lanes_of_rivals()
	_duties()

func _lanes_of_rivals() -> void:
	if w.ai == null: return
	for n in w.ai.nations:
		var id: int = n.id
		var mine = null
		for l in _rivals:
			if l.owner == id: mine = l
		var partner := _partner(id) if not w.diplomacy.defeated(id) and harbour(id) != null else -1
		if partner < 0:
			if mine != null: _rivals.erase(mine)
		elif mine == null:
			_rivals.append({"id": "rival:%d" % id, "owner": id, "nation": partner, "busy": true, "until": 0.0})
		elif w.diplomacy.at_war(id, mine.nation) or w.diplomacy.defeated(mine.nation):
			mine.nation = partner

## Who a rival sails to: a pact first, then whoever it is not at war with.
func _partner(id: int) -> int:
	var found := -1
	for other in range(w.diplomacy.n):
		if other == id or w.diplomacy.defeated(other) or w.diplomacy.at_war(id, other): continue
		if w.diplomacy.pact[id][other]: return other
		if found < 0: found = other
	return found

# ---------------------------------------------------------------- the ships (route_traffic.gd)

## A freighter for a route: a unit like any other warship's prey.
func launch(l: Dictionary, at: Vector3) -> Dictionary:
	var u: Dictionary = w.spawn_unit("freighter", at, int(l.owner))
	u.merchant = l.id
	u.convoy = {}
	return u

func retire(u: Dictionary) -> void:
	if u.dead: return
	preload("res://scripts/future_weapons.gd").stow(w, u)

## How far along its ship was when the game was saved: {s, dir, hp}.
func kept(id: String) -> Dictionary:
	var k: Dictionary = _kept.get(id, {})
	_kept.erase(id)
	return k

## A storm, pirates or a saboteur: the ship goes down with the cargo (market.gd).
func founder(route: Dictionary) -> void:
	for u in ships(0):
		if u.merchant == "ship:%d" % route.id:
			w.kill(u)
			return

## A freighter was sunk (world.kill).
func lost(u: Dictionary) -> void:
	var owner := int(u.owner)
	sunk[owner] = int(sunk.get(owner, 0)) + 1
	var by := int(u.get("last_by", -1))
	var at: Vector3 = u.node.position
	if owner > 0:
		for l in _rivals:
			if l.id == u.merchant: l.until = w.game_time + NEW_SHIP
		for n in w.ai.nations:
			if n.id == owner: n.money = maxf(0.0, n.money - RIVAL_CARGO)
		if by == 0 and w.hud != null:
			w.hud.notice("A freighter of %s is sunk. It loses a cargo worth $%d, and the world market is closed to it until another ship sails." % [w.diplomacy.name_of(owner), int(RIVAL_CARGO)], at)
		return
	for r in w.market.routes:
		if "ship:%d" % r.id != u.merchant: continue
		r.no_ship_until = w.game_time + NEW_SHIP
		r.status = "Ship lost: another sails in %ds" % int(NEW_SHIP)
		if r.shipment == null:
			continue
		r.shipment = null
		w.market.lost += 1
		if w.hud != null:
			var who := "" if by <= 0 else " by %s" % w.diplomacy.name_of(by)
			w.hud.notice("Your freighter on the %s route was sunk%s, with its %s. Another sails in a minute. Warships right-clicked onto a freighter escort it." % [w.diplomacy.name_of(r.nation), who, r.res], at)

# ---------------------------------------------------------------- raiders and escorts

static func fit(u: Dictionary) -> bool:
	return not u.dead and u.get("naval", false) and float(u.dmg) > 0.0 and not u.has("merchant")

## Your freighter under the mouse, or null.
func under(screen: Vector2) -> Variant:
	return w.Picking.pick(w.camera, ships(0).filter(func(u): return u.node.is_visible_in_tree()), screen)

func order_escort(list: Array, ship: Dictionary) -> int:
	var able := list.filter(func(u): return fit(u) and int(u.owner) == int(ship.owner))
	for i in range(able.size()):
		_free(able[i])
		able[i].trade = {"duty": "escort", "route": ship.merchant, "slot": i}
	if not able.is_empty() and int(ship.owner) == 0 and w.hud != null:
		w.hud.notice("%d warship%s escort%s this trade route from now on." % [able.size(), "" if able.size() == 1 else "s", "s" if able.size() == 1 else ""])
	_duties()
	return able.size()

func order_raid(list: Array) -> int:
	var able := list.filter(fit)
	for i in range(able.size()):
		_free(able[i])
		able[i].trade = {"duty": "raid", "slot": i}
	_duties()
	return able.size()

func end(list: Array) -> int:
	var done := list.filter(func(u): return u.has("trade"))
	for u in done: _free(u)
	return done.size()

func _free(u: Dictionary) -> void:
	u.erase("trade")
	u.target = null
	u.enemy = null
	u.path = PackedVector3Array()

func _duties() -> void:
	for u in w.units:
		if not u.has("trade") or u.dead or u.enemy != null: continue
		if u.trade.duty == "raid": _raid(u)
		else: _escort(u)

func _raid(u: Dictionary) -> void:
	var best = null
	var near := INF
	for m in ships():
		if not w.hostile(int(u.owner), int(m.owner)): continue
		var d: float = w.flat_distance(u, m)
		if d < near:
			near = d
			best = m
	if best == null: return
	if near <= SEEN:
		u.enemy = best
		u.target = null
		u.forced = true
		u.attack_move = true
		u.path = PackedVector3Array()
		return
	# Too far to see: the lane it must come along is no secret.
	var v = w.traffic_ctrl.vehicles.get(best.merchant) if w.traffic_ctrl != null else null
	if v != null: _sail(u, v.path[v.path.size() / 2], 30.0)

func _escort(u: Dictionary) -> void:
	for m in ships(int(u.owner)):
		if m.merchant != u.trade.route: continue
		var ahead := Vector3(sin(m.heading), 0, cos(m.heading))
		var slot := int(u.trade.slot)
		var side := Vector3(ahead.z, 0, -ahead.x) * (BESIDE if slot % 2 == 0 else -BESIDE)
		var spot: Vector3 = m.node.position + side + ahead * (14.0 - 12.0 * (slot / 2))
		if not w.is_water(spot): spot = m.node.position - ahead * (BESIDE + 8.0 * slot)
		if w.is_water(spot): _sail(u, spot, 10.0)
		return

func _sail(u: Dictionary, spot: Vector3, near: float) -> void:
	if Vector2(u.node.position.x - spot.x, u.node.position.z - spot.z).length() < near: return
	if u.target != null and u.target.distance_to(spot) < 8.0: return
	u.target = Vector3(spot.x, 0, spot.z)
	u.attack_move = true
	u.repath = 0.0

# ---------------------------------------------------------------- saves

func capture() -> Dictionary:
	var way := {}
	if w.traffic_ctrl != null:
		for id in w.traffic_ctrl.vehicles:
			var v: Dictionary = w.traffic_ctrl.vehicles[id]
			if v.unit.dead: continue
			way[id] = {"s": v.get("s", 0.0), "dir": v.get("dir", 1.0), "hp": v.unit.hp}
	var duties := []
	for u in w.units:
		if not u.dead and u.has("trade"): duties.append({"x": u.node.position.x, "z": u.node.position.z, "trade": u.trade.duplicate()})
	return {"sunk": sunk.duplicate(), "way": way, "rivals": _rivals.duplicate(true), "duties": duties}

func restore(data: Dictionary) -> void:
	sunk.clear()
	for k in data.get("sunk", {}): sunk[int(k)] = int(data.sunk[k])
	_kept = data.get("way", {}).duplicate(true)
	_rivals.clear()
	for l in data.get("rivals", []):
		_rivals.append({"id": str(l.id), "owner": int(l.owner), "nation": int(l.nation), "busy": true, "until": float(l.until)})
	for d in data.get("duties", []):
		for u in w.units:
			if not u.dead and fit(u) and Vector2(u.node.position.x - d.x, u.node.position.z - d.z).length() < 0.1:
				u.trade = d.trade.duplicate()
				u.trade.slot = int(u.trade.slot)
				break
	if w.traffic_ctrl != null: w.traffic_ctrl.fleet_anew()

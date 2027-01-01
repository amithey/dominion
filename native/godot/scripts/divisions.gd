extends RefCounted
## Divisions: a hundred units commanded as six cards (native/THREE-LEVELS.md, level 2).
##
## A division is a named group of units with a headquarters (the unit its general rides with, or its strongest), an
## organisation (0-100), a supply (0-100) and one order. An offensive order is a plan first: it is drawn on the map,
## says how long the way is, what it burns, what is known of the enemy and the odds, and gathers 2% of attack for every ten
## seconds of preparation, up to 20%, until it is executed. Fighting and marching use organisation up; rest, supply and
## the reserve bring it back. Below 25 an attack stops where it is.
##
## Encircled (no way left to a town of its own) a division starves, and may be offered terms. Its headquarters hit, it
## keeps its last order and takes no new one for a minute. The commander of a division (generals.gd) is chosen
## when it is formed, or later: his skills work for all of its men.
##
## The rivals form divisions for their attacks (`ai_attack`), prepare them in sight of a source in their army
## (spy_rings.gd), and send reserves to what they believe you are preparing to attack.

const Generals := preload("res://scripts/generals.gd")
const Command := preload("res://scripts/ai_command.gd")
const RAID_TIME := 25.0        # how long a raid strikes before it turns for home
const STEP := 1.0
const FEWEST := 3
const BASE_COUNT := 6
const PREP_STEP := 0.002       # of attack a second
const PREP_MAX := 0.20
const PREP_LASTS := 90.0
const STALL := 25.0
const SILENCE := 60.0
const FUEL := 0.0025           # oil a unit burns for each metre
const ORDERS := {
	"attack": ["Attack", "Prepare, then drive on the target. A town reached is held until it falls."],
	"defend": ["Defend", "Go there and dig in: 15% less damage taken once in place."],
	"line": ["Hold line", "Spread along a front across the way the enemy comes."],
	"encircle": ["Encircle", "Two wings round the target, meeting behind it, to cut every road."],
	"raid": ["Raid", "Strike and come back: fast, at the enemy's supply rather than the town."],
	"reserve": ["Reserve", "Rest near home: organisation returns three times as fast, and it answers calls alone."],
	"withdraw": ["Withdraw", "Break off and retreat to the nearest town of yours."],
	"sealift": ["By sea", "Board at a port or shipyard and land on a coast. Warships on the way sink men; an escort halves that."],
	"airlift": ["By air", "Board at an airfield. Infantry drops anywhere open; vehicles need an airfield or a base at the other end. Air defence on the way costs men."],
}
const OFFENSIVE := ["attack", "encircle", "raid"]
const WAYS := {"road": ["By road", 1.0, "Ambushes and broken bridges"], "rail": ["By rail", 2.6, "Fast, but a cut line strands it"]}
const MOST := 24               # units in a division of the player's (generals.BRANCHES.land.size)

var w: Node
var all: Array = []           # {id, owner, name, order, goal, plan, prep, attack_until, org, supply, cut, silent_until, auto, way, moved, home}
var _serial := 0
var _t := 0.0
var _slow := 0.0

func _init(world: Node) -> void:
	w = world

func of(owner: int) -> Array:
	return all.filter(func(d): return d.owner == owner)

func by_id(id: int) -> Dictionary:
	for d in all:
		if int(d.id) == id: return d
	return {}

## What the player commands: his own divisions and those an ally lent him (joint_command.gd).
func commanded() -> Array:
	return all.filter(func(d): return d.owner == 0 or d.has("joint"))

func lent(id: int) -> bool:
	var d := by_id(id)
	return d.has("joint") or d.has("lift")

func members(d: Dictionary) -> Array:
	return w.units.filter(func(u): return not u.dead and int(u.get("division", 0)) == int(d.id))

func division_of(u: Dictionary) -> Dictionary:
	return by_id(int(u.get("division", 0))) if u.has("division") else {}

func most(owner: int) -> int:
	if owner == 0: return 1000   # yours: as many as you like
	return BASE_COUNT + w.buildings.filter(func(b): return b.owner == owner and b.built and not b.dead and b.key in ["cityCenter", "villageCenter"]).size() / 2

static func fit(u: Dictionary) -> bool:
	return not u.dead and u.key != "worker" and not u.get("fly", false) and not u.get("naval", false) and not u.has("convoy") and not u.has("wave") and not u.get("captive", false)

func form(list: Array, owner := 0) -> Dictionary:
	var men: Array = list.filter(func(u): return int(u.owner) == owner and fit(u))
	if men.size() < FEWEST:
		if owner == 0: w.hud.notice("A division needs at least %d ground units: select them first." % FEWEST)
		return {}
	if of(owner).size() >= most(owner): return {}
	if owner == 0: men = men.slice(0, MOST)
	_serial += 1
	var used: Array = of(owner).map(func(d): return d.number)
	var number := 0
	while number in used: number += 1
	var armour: int = men.filter(func(u): return u.get("vehicle", false)).size()
	var kind := "Armoured" if armour * 2 > men.size() else ("Mechanised" if armour > 0 else "Infantry")
	var d := {"id": _serial, "owner": owner, "number": number, "name": "%s %s" % [Generals.ordinal(number + 1), kind], "order": "", "goal": null, "plan": {}, "prep": 0.0, "attack_until": 0.0, "org": 70.0,
		"supply": 100.0, "cut": false, "silent_until": 0.0, "auto": true, "size": men.size(), "way": "road", "ready_at": 0.0, "home": Vector3.INF}
	all.append(d)
	for u in men: u.division = d.id
	_sweep()
	return d

func disband(d: Dictionary) -> void:
	for u in members(d): _loose(u)
	all.erase(d)

func _loose(u: Dictionary) -> void:
	for k in ["division", "rail", "dug_in"]: u.erase(k)

func add(d: Dictionary, list: Array) -> void:
	var room: int = MOST - members(d).size() if int(d.owner) == 0 else 1000
	for u in list:
		if room <= 0: break
		if int(u.owner) != int(d.owner) or not fit(u) or int(u.get("division", 0)) == int(d.id): continue
		u.division = d.id
		room -= 1
	d.size = maxi(int(d.size), members(d).size())
	_sweep()

func _sweep() -> void:
	all = all.filter(func(d): return d.has("lift") or not members(d).is_empty() or riding(d))

## Whether men of it are aboard a helicopter or a landing ship (airlift.gd).
func riding(d: Dictionary) -> bool:
	return w.units.any(func(u): return not u.dead and u.get("cargo", []).any(func(c): return int(c.get("division", 0)) == int(d.id)))

## The unit that carries the headquarters: the general's, or the strongest.
func hq_of(d: Dictionary):
	var best = null
	for u in members(d):
		if u.has("general"): return u
		if best == null or u.max_hp > best.max_hp: best = u
	return best

## Its commander, while he is fit to command. (generals.leader also names a wounded one.)
func general_of(d: Dictionary):
	if int(d.owner) == 0 and w.generals != null:
		var led: Dictionary = w.generals.leader(d)
		return null if led.is_empty() or float(led.wounded_until) > w.game_time else led
	for u in members(d):
		var g = w.generals.general_of(u) if w.generals != null else null
		if g != null: return g
	return null

func centre(d: Dictionary) -> Vector3:
	if d.has("lift") and d.lift.stage == "way": return d.lift.at
	var men := members(d)
	var sum := Vector3.ZERO
	for u in men: sum += u.node.position
	return sum / maxf(men.size(), 1.0)

## Share of the size it was formed at that is still there, with their health.
func strength(d: Dictionary) -> float:
	var sum := 0.0
	if d.has("lift"):
		for c in d.lift.aboard: sum += float(c.hp) / maxf(float(c.max), 1.0)
	for u in members(d): sum += float(u.hp) / maxf(float(u.max_hp), 1.0)
	return clampf(sum / maxf(float(d.size), 1.0), 0.0, 1.0)

func power(list: Array) -> float:
	var sum := 0.0
	for u in list: sum += sqrt(maxf(float(u.hp) * float(u.dmg) / maxf(float(u.cooldown), 0.2), 0.0))
	return sum

func experience(d: Dictionary) -> float:
	var men := members(d)
	var sum := 0.0
	for u in men: sum += w.Vet.rank(u)
	return sum / maxf(men.size(), 1.0)

# ---------------------------------------------------------------- orders and plans

## What the high command changes (high_command.gd).
func _staff(owner: int, stat: String) -> float:
	return w.staff.value(owner, stat) if w.get("staff") != null else 0.0

func prep_max(owner: int) -> float:
	return maxf(0.0, PREP_MAX + _staff(owner, "prepMax"))

func silent(d: Dictionary) -> bool:
	return float(d.silent_until) > w.game_time

## What an order would mean, before it is given.
func estimate(d: Dictionary, kind: String, point: Vector3) -> Dictionary:
	var men := members(d)
	var from := centre(d)
	var way := Vector2(point.x - from.x, point.z - from.z).length() * 1.25
	var slowest := INF
	for u in men: slowest = minf(slowest, float(u.speed))
	var foes: Array = w.units.filter(func(u): return not u.dead and u.owner != d.owner and w.hostile(d.owner, u.owner) and u.dmg > 0.0 and u.node.position.distance_to(point) < 75.0 and (d.owner != 0 or w.fog == null or w.fog.shows(u)))
	var ours := power(men) * (1.0 + (prep_max(d.owner) if kind in OFFENSIVE else 0.0)) * (0.6 + 0.4 * float(d.org) / 100.0)
	var theirs := power(foes) * 1.2
	var charted: bool = d.owner != 0 or w.fog == null or not w.fog.enabled or w.fog.watches(point)
	return {"eta": way / maxf(slowest * float(WAYS[d.way][1]), 0.5) if slowest < INF else 0.0, "fuel": way * FUEL * maxf(0.3, 1.0 + _staff(d.owner, "fuelPct")) * men.filter(func(u): return u.get("vehicle", false)).size(), "foes": foes.size(), "seen": charted,
		"odds": clampf(ours / maxf(ours + theirs, 0.01), 0.02, 0.98)}

## Gives an order. An offensive one becomes a plan and waits for `execute`; the rest are obeyed at once. "" or why not.
func command(d: Dictionary, kind: String, point = null) -> String:
	if silent(d): return "%s's headquarters was hit: no new orders for %d seconds." % [d.name, ceili(float(d.silent_until) - w.game_time)]
	if not ORDERS.has(kind): return "No such order."
	if d.has("lift"): return "%s is on its way: no orders until it lands." % d.name
	if point == null: point = centre(d)
	if kind in ["sealift", "airlift"]: return w.reach.order_lift(d, kind, point)
	if kind in OFFENSIVE and d.has("joint"):
		var no: String = w.joint.refuses(d, w.territory.owner_at(point))
		if no != "": return no
	if kind in OFFENSIVE:
		if float(d.org) < STALL: return "%s is exhausted (organisation %d): let it rest." % [d.name, int(d.org)]
		if float(d.supply) < 20.0: return "%s has no ammunition or fuel for an attack." % d.name
		d.plan = {"kind": kind, "at": point, "since": w.game_time, "from": centre(d)}
		d.prep = 0.0
		return ""
	d.plan = {}
	d.prep = 0.0
	_carry(d, kind, point)
	return ""

func execute(d: Dictionary) -> String:
	if d.plan.is_empty(): return "%s has no plan to execute." % d.name
	if silent(d): return "%s's headquarters was hit: it cannot begin." % d.name
	var kind: String = d.plan.kind
	var at: Vector3 = d.plan.at
	d.attack_until = w.game_time + PREP_LASTS
	d.bonus = float(d.prep) + (w.joint.bonus(d, at) if w.joint != null else 0.0)   # struck together with an ally
	d.plan = {}
	d.prep = 0.0
	_carry(d, kind, at)
	return ""

## All plans of `owner` at once.
func execute_all(owner := 0) -> int:
	var n := 0
	for d in of(owner):
		if not d.plan.is_empty() and execute(d) == "": n += 1
	return n

func cancel(d: Dictionary) -> void:
	d.plan = {}
	d.prep = 0.0

func _carry(d: Dictionary, kind: String, at: Vector3) -> void:
	d.order = kind
	d.goal = at
	d.reached = false
	d.home = centre(d)
	var men := members(d)
	for u in men:
		u.erase("dug_in")
		u.erase("rail")
	if d.owner == 0:
		var cost: float = estimate(d, kind, at).fuel
		w.economy.res.oil = maxf(0.0, w.economy.res.oil - cost)
	if d.way == "rail" and _rails(d, at):
		for u in men: u.rail = true
	match kind:
		"attack", "raid":
			w.order_move(men, at, true)
			if kind == "attack": w.towns.orders.mark(men, w.towns.orders.town_at(at, int(d.owner)))   # a town attacked is a town to take
		"defend": w.order_move(men, at, false)
		"line": _line(d, men, at)
		"encircle":
			var dir := at - centre(d)
			dir.y = 0.0
			dir = dir.normalized() if dir.length() > 1.0 else Vector3.FORWARD
			var side := Vector3(-dir.z, 0, dir.x)
			men.sort_custom(func(a, b): return (a.node.position - at).dot(side) < (b.node.position - at).dot(side))
			for wing in range(2):
				var s := -1.0 if wing == 0 else 1.0
				var half: Array = men.slice(0, men.size() / 2) if wing == 0 else men.slice(men.size() / 2)
				if half.is_empty(): continue
				var flank := _ground(at + side * s * 55.0)
				w.order_move(half, flank, true)
				for u in half: u.legs = [{"at": _ground(at + dir * 45.0 + side * s * 18.0), "attack": true}]
		"reserve", "withdraw":
			var home = _nearest_home(d.owner, centre(d))
			if home != null:
				d.goal = home
				w.order_move(men, home, false)

func _ground(p: Vector3) -> Vector3:
	var best := p
	for ring in range(0, 5):
		for k in range(8 if ring > 0 else 1):
			var q := p + Vector3(cos(k * TAU / 8.0), 0, sin(k * TAU / 8.0)) * ring * 8.0
			if w.open_ground(q): return Vector3(q.x, w.height_at(q.x, q.z), q.z)
	return best

## Along a front of ten metres a unit, facing the nearest enemy land.
func _line(d: Dictionary, men: Array, at: Vector3) -> void:
	var enemy = null
	for b in w.buildings:
		if not b.dead and w.hostile(d.owner, b.owner) and (enemy == null or b.root.position.distance_to(at) < enemy.distance_to(at)): enemy = b.root.position
	var face: Vector3 = (enemy - at) if enemy != null else Vector3.FORWARD
	face.y = 0.0
	face = face.normalized()
	var side := Vector3(-face.z, 0, face.x)
	men.sort_custom(func(a, b): return a.node.position.dot(side) < b.node.position.dot(side))
	for i in range(men.size()):
		w.order_move([men[i]], _ground(at + side * (i - (men.size() - 1) * 0.5) * 9.0), false)

func _nearest_home(owner: int, at: Vector3):
	var best = null
	for b in w.buildings:
		if b.owner == owner and b.built and not b.dead and b.key in ["hq", "cityCenter", "villageCenter"]:
			var p: Vector3 = b.root.position
			if best == null or p.distance_to(at) < best.distance_to(at): best = p
	return best

## Whether a railway joins the towns nearest the division and its goal.
func _rails(d: Dictionary, at: Vector3) -> bool:
	return rail_ready(d.owner, centre(d)) and rail_ready(d.owner, at)

func rail_ready(owner: int, at: Vector3) -> bool:
	for b in w.buildings:
		if b.owner == owner and b.built and not b.dead and b.key in ["hq", "cityCenter", "villageCenter"] and b.root.position.distance_to(at) < 75.0:
			if b.get("rail_supplied", false) or (b.key == "hq" and not (w.logistics.rail_reachable.get(owner, {}) as Dictionary).is_empty()): return true
	return false

# ---------------------------------------------------------------- time

func update(delta: float) -> void:
	_t += delta
	if _t < STEP: return
	var dt := _t
	_t = 0.0
	_slow += dt
	var slow := _slow >= 4.0
	if slow: _slow = 0.0
	for d in all.duplicate():
		var men := members(d)
		if d.has("lift") and d.lift.stage == "way": continue
		if men.is_empty():
			if not riding(d): all.erase(d)
			continue
		_live(d, men, dt)
		if slow: _surrounded(d, men)
	if slow:
		_rivals_watch()
		for d in all:
			if d.has("lift"): continue
			if d.auto and members(d).size() < int(d.size): _fill(d)
			if d.order == "reserve": _answer(d)

func _live(d: Dictionary, men: Array, dt: float) -> void:
	if not d.plan.is_empty():
		d.prep = minf(prep_max(d.owner), float(d.prep) + PREP_STEP * dt * maxf(0.3, 1.0 + _staff(d.owner, "prepPct")) * (0.5 if float(d.org) < 50.0 else 1.0))
	var fighting: int = men.filter(func(u): return w.game_time - float(u.get("last_hit", -99.0)) < 4.0 or u.get("enemy") != null).size()
	var moving: int = men.filter(func(u): return u.target != null).size()
	var g = general_of(d)
	var share := float(fighting) / men.size()
	if fighting > 0:
		d.org = maxf(0.0, float(d.org) - dt * 0.55 * share * maxf(0.4, 1.0 + _staff(d.owner, "orgLoss")) * (0.75 if g != null and "cautious" in g.traits else 1.0))
	elif moving * 2 > men.size():
		d.org = maxf(20.0, float(d.org) - dt * 0.04)
	else:
		d.org = minf(100.0, float(d.org) + dt * (1.2 if d.order == "reserve" else 0.4) * (0.2 if float(d.supply) < 30.0 else 1.0) * (1.25 if g != null and "logistician" in g.traits else 1.0) * (1.0 + _staff(d.owner, "orgGain")))
	# Supply: from the nearest supplied town of its own, less with distance; none when surrounded.
	var from := centre(d)
	var near := INF
	for b in w.buildings:
		if b.owner == d.owner and b.built and not b.dead and b.key in ["hq", "cityCenter", "villageCenter"] and b.get("supplied", true): near = minf(near, b.root.position.distance_to(from))
	if w.get("reach") != null: near = minf(near, w.reach.supplies(d.owner, from))   # a base abroad
	var reach := 260.0 + (60.0 * mini(2, w.towns.centre_count(d.owner, "junction")) if w.get("towns") != null else 0.0) + _staff(d.owner, "reach")
	if d.cut: d.supply = maxf(0.0, float(d.supply) - dt * 0.8)
	elif near > reach: d.supply = maxf(25.0, float(d.supply) - dt * 0.25)
	else: d.supply = minf(100.0, float(d.supply) + dt * 1.5 * maxf(0.3, 1.0 + _staff(d.owner, "supplyGain")))
	if float(d.supply) <= 0.0 and randf() < dt / 45.0 and men.size() > 1:
		var gone: Dictionary = men[randi() % men.size()]
		if not gone.get("vehicle", false) and not gone.has("general"):
			_loose(gone)
			w.kill(gone, true)
			if d.owner == 0: w.hud.notice("Men are deserting from %s: it has had no supply." % d.name, from)
	# An attack without organisation stops where it stands.
	if d.order in OFFENSIVE and float(d.org) < STALL and fighting * 2 <= men.size():
		d.order = "defend"
		d.goal = from
		w.order_move(men, from, false)
		if d.owner == 0: w.hud.notice("%s's attack has run out of breath. It digs in and needs rest." % d.name, from)
	if d.goal != null:
		var there: bool = Vector2(from.x - d.goal.x, from.z - d.goal.z).length() < 26.0 + men.size()
		if there and not d.get("reached", false):
			d.reached = true
			for u in men: u.erase("rail")
			if d.order == "raid":
				d.strike_until = w.game_time + RAID_TIME
				if d.owner > 0: _wreck(d, men)
			elif d.owner == 0 and d.order in ["attack", "defend", "line"]:
				w.hud.notice("%s has arrived." % d.name, d.goal)
		if d.order == "raid" and d.get("reached", false) and w.game_time >= float(d.get("strike_until", 0.0)): _carry(d, "withdraw", from)
		if d.get("reached", false) and d.order in ["defend", "line"]:
			for u in men:
				if u.target == null: u.dug_in = true
	# The headquarters under fire: a general's guard, or the strongest hull, badly hit.
	var hq = hq_of(d)
	var id: int = hq.node.get_instance_id() if hq != null else 0
	if d.has("hq_id") and int(d.hq_id) != id and not _still_there(d, int(d.hq_id)):
		d.silent_until = w.game_time + SILENCE
		if d.owner == 0: w.hud.notice("%s's headquarters is gone: it follows its last order and takes no new one for a minute." % d.name, from)
	d.hq_id = id
	# What a rival's general does on their own. (Yours never moves your men.)
	if d.owner != 0 and g != null and fighting == 0 and d.order in ["defend", "line"] and d.get("reached", false) and "reckless" in g.traits and float(d.org) > 60.0:
		var prey = _nearest_foe(d.owner, from, 70.0)
		if prey != null: w.order_move(men.slice(0, maxi(1, men.size() / 2)), prey, true)

## A rival's raid sets about the works it came for. (Yours shoots at what you point it at, and at whoever is there.)
func _wreck(d: Dictionary, men: Array) -> void:
	for b in w.buildings:
		if not b.dead and w.hostile(d.owner, int(b.owner)) and b.root.position.distance_to(d.goal) < 20.0:
			w.order_attack(men.filter(func(u): return u.get("enemy") == null), b)
			return

func _still_there(d: Dictionary, id: int) -> bool:
	return members(d).any(func(u): return u.node.get_instance_id() == id)

func _nearest_foe(owner: int, at: Vector3, radius: float):
	var best = null
	for u in w.units:
		if u.dead or not w.hostile(owner, u.owner) or (owner == 0 and w.fog != null and not w.fog.shows(u)): continue
		var d: float = u.node.position.distance_to(at)
		if d < radius:
			radius = d
			best = u.node.position
	return best

## Replacements: loose units of its owner that stand idle at home join a division below its size.
func _fill(d: Dictionary) -> void:
	for u in w.units:
		if u.owner == d.owner and fit(u) and u.dmg > 0.0 and not u.has("division") and u.target == null and u.get("enemy") == null and int(u.get("group", 0)) == 0 and w.game_time - float(u.get("born", -999.0)) < 40.0:
			u.division = d.id
			w.order_move([u], centre(d) if d.goal == null else d.goal, false)
			return

## The reserve comes on its own to a division of yours that is being beaten.
func _answer(d: Dictionary) -> void:
	if float(d.org) < 60.0: return
	for other in of(d.owner):
		if other.id == d.id or other.order == "reserve": continue
		var men := members(other)
		var hurt: int = men.filter(func(u): return w.game_time - float(u.get("last_hit", -99.0)) < 6.0).size()
		if hurt * 2 >= men.size() and (float(other.org) < 45.0 or strength(other) < 0.6):
			_carry(d, "attack", centre(other))
			if d.owner == 0: w.hud.notice("%s leaves the reserve to help %s." % [d.name, other.name], centre(other))
			return

## Whether any way is left from the division to a town of its own: hexes near enemy troops are closed.
func _surrounded(d: Dictionary, men: Array) -> void:
	var t: Node = w.territory
	if t == null: return
	var from: int = t.cell_of(centre(d))
	var closed := {}
	var any := false
	for u in w.units:
		if u.dead or u.dmg <= 0.0 or not w.hostile(d.owner, u.owner) or u.get("fly", false) or u.get("naval", false): continue
		if u.node.position.distance_to(t.center(from)) > 130.0: continue
		any = true
		var c: int = t.cell_of(u.node.position)
		closed[c] = true
		for j in t.neighbours(c): closed[j] = true
	var was: bool = d.cut
	d.cut = any and not _way_out(t, d.owner, from, closed)
	if d.cut and not was:
		if d.owner == 0: w.hud.notice("%s is ENCIRCLED: no supply reaches it. Break out, or relieve it." % d.name, centre(d))
		elif _seen(d): w.hud.notice("You have encircled a division of %s. Offer it terms, or let it starve." % w.diplomacy.name_of(d.owner), centre(d))
	if d.cut and d.owner > 0 and float(d.supply) < 25.0 and float(d.org) < 40.0 and randf() < 0.12: _offer_from(d)

func _seen(d: Dictionary) -> bool:
	return members(d).any(func(u): return w.fog == null or w.fog.shows(u))

func _way_out(t: Node, owner: int, from: int, closed: Dictionary) -> bool:
	var goals := {}
	for b in w.buildings:
		if b.owner == owner and b.built and not b.dead and b.key in ["hq", "cityCenter", "villageCenter", "shipyard", "airfield"]: goals[t.cell_of(b.root.position)] = true
	if goals.is_empty(): return false
	var seen := {from: true}
	var queue: Array = [from]
	var head := 0
	while head < queue.size() and queue.size() < 2500:
		var i: int = queue[head]
		head += 1
		if goals.has(i): return true
		for j in t.neighbours(i):
			if not seen.has(j) and not closed.has(j) and t.terrain[j] != t.Terrain.WATER:
				seen[j] = true
				queue.append(j)
	return queue.size() >= 2500   # (a wide open country: not surrounded)

# ---------------------------------------------------------------- terms for an encircled division

func surrender_chance(d: Dictionary, by: int) -> float:
	var p := (0.25 if d.cut else 0.0) + (60.0 - float(d.supply)) * 0.006 + (60.0 - float(d.org)) * 0.005 + (0.7 - strength(d)) * 0.3
	if w.get("standoffs") != null: p += (w.standoffs.credibility_of(by) - 50.0) * 0.004
	return clampf(p, 0.0, 0.92) if d.cut else 0.0

## Offers `d` its lives for its weapons. "" when it accepts.
func demand_surrender(d: Dictionary, by := 0) -> String:
	if not d.cut: return "%s is not encircled: its road home is open." % d.name
	if float(d.get("asked", -999.0)) + 45.0 > w.game_time: return "Its commander has answered. Ask again shortly."
	d.asked = w.game_time
	if randf() > surrender_chance(d, by): return "Its commander refuses: supply %d, organisation %d." % [int(d.supply), int(d.org)]
	take_surrender(d, by)
	return ""

func take_surrender(d: Dictionary, by: int) -> void:
	var men := members(d)
	var at := centre(d)
	for u in men:
		_loose(u)
		if u.get("vehicle", false) and w.drills != null and randf() < 0.5:
			u.owner_was = u.owner
			w.kill(u, true)
		else:
			if w.soldiers != null and not u.get("vehicle", false): w.soldiers._captured(by, int(d.owner), at)
			w.kill(u, true)
	all.erase(d)
	if w.support != null:
		w.support.change(by, 5.0)
		w.support.change(int(d.owner), -6.0 * w.support.sensitivity(int(d.owner)))
	if by == 0 or d.owner == 0: w.hud.notice("%s of %s has surrendered: %d units laid down their arms." % [d.name, w.diplomacy.name_of(int(d.owner)) if d.owner > 0 else "yours", men.size()], at)

func _offer_from(d: Dictionary) -> void:
	var by := -1
	for u in w.units:
		if not u.dead and w.hostile(d.owner, u.owner) and u.node.position.distance_to(centre(d)) < 90.0: by = int(u.owner)
	if by != 0: return
	w.hud.ask("The encircled %s of %s offers to lay down its arms if its men are spared." % [d.name, w.diplomacy.name_of(d.owner)], func():
		if d in all: take_surrender(d, 0), func(): pass, "FLAG OF TRUCE")

# ---------------------------------------------------------------- fighting

func damage_mult(u: Dictionary) -> float:
	if not u.has("division"): return 1.0
	var d := by_id(int(u.division))
	if d.is_empty(): return 1.0
	var m := 0.85 + 0.15 * clampf(float(d.org) / 60.0, 0.0, 1.0)
	if float(d.supply) < 20.0: m *= 0.8
	if float(d.attack_until) > w.game_time: m *= 1.0 + float(d.get("bonus", 0.0))
	return m

func taken_mult(u: Dictionary) -> float:
	var m := 1.0
	if w.get("staff") != null and u.has("division"):
		var less: float = w.staff.value(int(u.owner), "attackTaken")
		if less != 0.0 and float(by_id(int(u.division)).get("attack_until", 0.0)) > w.game_time: m += less
	return m * (0.85 + _staff(int(u.owner), "dugIn") if u.has("dug_in") and u.target == null else 1.0) * (1.4 if u.has("rail") else 1.0)

func speed_mult(u: Dictionary) -> float:
	return float(WAYS.rail[1]) if u.has("rail") else 1.0

# ---------------------------------------------------------------- the rivals

## An attack wave of ai.gd as a prepared division. False when it should simply march (too few, or no room on the staff).
func ai_attack(owner: int, squad: Array, target: Dictionary, kind := "attack") -> bool:
	if not w.towns.enabled(): return false   # (defence and front line matches keep their own pace)
	for d in of(owner):
		if not d.plan.is_empty(): return true   # one attack in preparation at a time
	for u in squad: _loose(u)
	_sweep()
	var d := form(squad, owner)
	if d.is_empty(): return false
	d.auto = false
	if w.reach != null and w.reach.ai_lift(d, target.root.position): return true   # across the water
	if command(d, kind, target.root.position) != "":
		disband(d)
		return false
	d.ready_at = w.game_time + 25.0
	d.busy_until = w.game_time + Command.OPERATION
	return true

func _rivals_watch() -> void:
	for d in all.duplicate():
		if d.owner == 0 or d.has("joint") or d.has("lift"): continue
		if not d.plan.is_empty() and w.game_time >= float(d.ready_at): execute(d)
		elif d.plan.is_empty() and d.get("reached", false) and d.order == "attack" and float(d.org) < 40.0: _carry(d, "reserve", centre(d))
		elif d.plan.is_empty(): Command.watch(w, d)
	Command.offer_terms(w)
	# They see your preparations, and strengthen what they think you mean to attack: a feint draws them as well as the truth.
	var mine: Array = of(0).filter(func(d): return not d.plan.is_empty() and w.game_time - float(d.plan.since) > 35.0 and not d.plan.has("told"))
	if mine.is_empty() or (w.get("staff") != null and w.staff.unseen(0)) or randf() > 0.35: return
	var d: Dictionary = mine[randi() % mine.size()]
	d.plan.told = true
	var owner := -1
	var best := 120.0
	for b in w.buildings:
		if not b.dead and b.owner > 0 and w.hostile(0, b.owner) and b.root.position.distance_to(d.plan.at) < best:
			best = b.root.position.distance_to(d.plan.at)
			owner = b.owner
	if owner < 0: return
	var free: Array = w.units.filter(func(u): return u.owner == owner and fit(u) and u.dmg > 0.0 and u.target == null and u.get("enemy") == null and not u.has("division"))
	free.sort_custom(func(a, b): return a.node.position.distance_to(d.plan.at) < b.node.position.distance_to(d.plan.at))
	if free.is_empty(): return
	w.order_move(free.slice(0, 4), _ground(d.plan.at), true)
	w.hud.notice("%s has noticed %s's preparations and is moving reserves." % [w.diplomacy.name_of(owner), d.name], d.plan.at)

# ---------------------------------------------------------------- save

func capture() -> Dictionary:
	var out: Array = []
	for d in all:
		var c: Dictionary = d.duplicate(true)
		c.erase("hq_id")
		c.goal = _v(d.goal)
		c.home = _v(d.home)
		if d.has("lift"): c.lift = w.reach.pack(d.lift)
		if not c.plan.is_empty():
			c.plan.at = _v(d.plan.at)
			c.plan.from = _v(d.plan.from)
		out.append(c)
	return {"all": out, "serial": _serial}

static func _v(p):
	return null if p == null or p == Vector3.INF else [p.x, p.y, p.z]

static func _p(a):
	return null if a == null else Vector3(float(a[0]), float(a[1]), float(a[2]))

## (The units already carry their division's number: save.gd.)
func restore(data: Dictionary) -> void:
	all.clear()
	_serial = int(data.get("serial", 0))
	for s in data.get("all", []):
		var d: Dictionary = s.duplicate(true)
		for k in ["id", "owner", "number", "size"]: d[k] = int(d[k])
		d.goal = _p(s.goal)
		var home = _p(s.home)
		d.home = home if home != null else Vector3.INF
		if not d.plan.is_empty():
			d.plan.at = _p(s.plan.at)
			d.plan.from = _p(s.plan.from)
		if s.has("lift"): d.lift = preload("res://scripts/projection.gd").unpack(s.lift)
		all.append(d)
	_sweep()
	if w.generals != null: w.generals.settle()

func clear() -> void:
	all.clear()
	_serial = 0

extends RefCounted
## How a rival fights a war on land (native/RIVALS-2026-12-25.md): the army it keeps, the town it goes for, how it attacks,
## and what a division does once it has arrived. ai.gd calls `wave` when an attack is due, divisions.gd calls `watch` every
## four seconds for each rival division. The orders themselves are the player's own (divisions.gd, projection.gd, towns.gd).
##
##   Army       grows with the length of the match and with war; the money for the next building does not always come first.
##   Objective  the enemy town that is worth most, nearest and weakest; one that was the nation's own before all others.
##   Order      attack or encircle with the odds in its favour, a raid on the enemy's works against them, a lift by sea or
##              air where no road leads. With bad odds it waits and gathers, but not for ever.
##   Arrival    the hall is summoned or its centre held until it falls; men are left behind to hold it, and the rest go on to
##              the next town while they have the breath for it. A landing goes on inland.
##   Home       part of the army holds the town the enemy is nearest to.
##
## Everything kept on a nation or a division is plain numbers and arrays, so the save service needs to know nothing of it.

const Doctrine := preload("res://scripts/national_doctrine.gd")
const Garrison := preload("res://scripts/urban_garrison.gd")
const HALLS := ["hq", "cityCenter", "villageCenter"]
## What a raid is for: what feeds the war rather than the towns.
const WORKS := ["extractor", "powerPlant", "ammoDepot", "oilRefinery", "foodDepot", "warehouse", "samSite", "tankFactory", "barracks", "port"]
## How often a government uses the finer tools it has, by its difficulty.
const SKILL := {"easy": 0.35, "normal": 0.65, "hard": 1.0}
const FULL_ARMY_AT := 1500.0   # seconds until the army is meant to stand at its full size
const GOOD_ODDS := 0.5
const POOR_ODDS := 0.36
const PATIENCE := 2            # waves put off for bad odds before it goes all the same
const OPERATION := 300.0       # seconds a division is left to its task
const NEXT_TOWN := 280.0       # how far a division that took a town looks for another
const MUSTER_TIME := 150.0

static func skill(n: Dictionary) -> float:
	return float(SKILL.get(str(n.get("level", "")), 0.65))

# ---------------------------------------------------------------- the army

## The land army `n` wants now, of the most its difficulty allows.
static func wanted_army(w: Node, ai: Node, n: Dictionary) -> int:
	var grown := clampf(float(w.game_time) * float(n.speed) / FULL_ARMY_AT, 0.0, 1.0)
	var share: float = lerpf(0.4, 1.0, grown) if not w.diplomacy.enemies_of(n.id).is_empty() else lerpf(0.2, 0.55, grown) * (float(Doctrine.of(w, n.id).arms) * (0.8 + w.disputes.tension(n.id) / 140.0) if w.get("disputes") != null else 1.0)   # it arms as a quarrel grows
	return ceili(float(ai.row(n).maxArmy) * share * lerpf(0.75, 1.0, skill(n)))

## Whether this unit may be bought with the money that was being kept for the next building.
static func arms_first(w: Node, ai: Node, n: Dictionary, army: int) -> bool:
	return army < wanted_army(w, ai, n) and randf() < 0.25 + 0.65 * skill(n)

# ---------------------------------------------------------------- what to attack

static func at_of(a) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))

static func pack(p: Vector3) -> Array:
	return [p.x, p.y, p.z]

## Armed enemies of `owner` on the ground within `reach` of a place.
static func defenders(w: Node, owner: int, at: Vector3, reach := 75.0) -> Array:
	return w.units.filter(func(u): return not u.dead and u.dmg > 0.0 and not u.get("fly", false) and not u.get("naval", false) and w.hostile(owner, int(u.owner)) and u.node.position.distance_to(at) < reach)

static func odds(w: Node, squad: Array, owner: int, at: Vector3) -> float:
	var ours: float = w.divisions.power(squad)
	var theirs: float = w.divisions.power(defenders(w, owner, at)) * 1.2
	return clampf(ours / maxf(ours + theirs, 0.01), 0.02, 0.98)

static func walkable(w: Node, from: Vector3, to: Vector3) -> bool:
	var walk: PackedVector3Array = w.path_between(from, to)
	return not walk.is_empty() and Vector2(walk[-1].x - to.x, walk[-1].z - to.z).length() < 35.0

## The enemy town `squad` should go for, {} when none is known: {hall, odds, walk}.
static func objective(w: Node, owner: int, squad: Array, from: Vector3, reach := INF) -> Dictionary:
	var rows := []
	for b in w.buildings:
		if b.dead or not b.built or not b.key in HALLS or not w.diplomacy.at_war(owner, int(b.owner)): continue
		if w.fog != null and not w.fog.rival_knows(owner, b): continue
		var far: float = b.root.position.distance_to(from)
		if far > reach: continue
		var p := odds(w, squad, owner, b.root.position)
		var r: Dictionary = w.towns.of(b)
		var score := p * 2.4 - far / 260.0
		if int(r.founder) == owner: score += 0.9                       # its own people, waiting
		if not b.get("supplied", true): score += 0.4
		if b.key == "cityCenter": score += 0.3
		if b.key == "hq": score += 0.8 if p > 0.65 else -0.5           # the end of a war, for whoever can bring it about
		if int(r.by) == owner: score += 0.8
		rows.append({"hall": b, "odds": p, "score": score, "walk": true})
	rows.sort_custom(func(a, b): return a.score > b.score)
	# The best that can be walked to; else the best there is, across the water. (Routes are dear: only the first few.)
	for row in rows.slice(0, 4):
		if walkable(w, from, row.hall.root.position): return row
	if rows.is_empty(): return {}
	rows[0].walk = false
	return rows[0]

## Works of the enemy that few men guard.
static func prey(w: Node, owner: int, squad: Array, from: Vector3) -> Dictionary:
	var best := {}
	var best_score := -INF
	var ours: float = w.divisions.power(squad)
	for b in w.buildings:
		if b.dead or not b.built or not b.key in WORKS or not w.diplomacy.at_war(owner, int(b.owner)): continue
		if w.fog != null and not w.fog.rival_knows(owner, b): continue
		var far: float = b.root.position.distance_to(from)
		var theirs: float = w.divisions.power(defenders(w, owner, b.root.position, 55.0))
		var score := -far / 200.0 - theirs / maxf(ours, 0.01) * 2.0 - WORKS.find(b.key) * 0.05
		if theirs < ours * 1.1 and score > best_score:
			best_score = score
			best = b
	return best if best.is_empty() or walkable(w, from, best.root.position) else {}

# ---------------------------------------------------------------- the attack

## At its task still, and not to be broken up for the next wave.
static func busy(w: Node, u: Dictionary) -> bool:
	var d: Dictionary = w.divisions.division_of(u)
	if d.is_empty(): return false
	return d.has("lift") or d.has("joint") or d.has("muster") or not d.plan.is_empty() or d.has("guard") or float(d.get("busy_until", 0.0)) > w.game_time

static func soldiers(w: Node, ai: Node, owner: int) -> Array:
	return w.units.filter(func(u): return int(u.owner) == owner and ai.available(u) and w.divisions.fit(u) and u.dmg > 0.0 and not u.get("partisan", false) and u.get("board") == null and u.get("garrison_building") == null and not u.has("garrison_order"))

## An attack is due (ai.think). True when something was set in motion, or put off for a reason.
static func wave(w: Node, ai: Node, n: Dictionary, home: Dictionary) -> bool:
	if w.divisions == null or w.towns == null or not w.towns.enabled(): return false
	var owner: int = n.id
	var army := soldiers(w, ai, owner)
	var free: Array = army.filter(func(u): return not busy(w, u))
	var want := clampi(roundi(army.size() * 0.6), 3, maxi(int(ai.row(n).squad), int(army.size() * 0.6)))
	guard(w, owner, home, free, army.size())
	free = free.filter(func(u): return not busy(w, u))
	if free.size() < mini(want, int(ai.row(n).squad)) or free.size() < 4: return true   # still gathering
	var from: Vector3 = home.root.position
	free.sort_custom(func(a, b): return w.divisions.power([a]) > w.divisions.power([b]))
	var squad: Array = free.slice(0, want)
	var goal := objective(w, owner, squad, from)
	if goal.is_empty(): return false   # no town of theirs is known: the old way, at the nearest thing that is
	if float(goal.odds) < POOR_ODDS and randf() < skill(n):
		var soft := prey(w, owner, squad, from)
		if not soft.is_empty(): return w.divisions.ai_attack(owner, squad, soft, "raid")
		n.held_back = int(n.get("held_back", 0)) + 1
		if int(n.held_back) <= PATIENCE and army.size() < int(ai.row(n).maxArmy): return true
	n.held_back = 0
	var kind := "encircle" if squad.size() >= 8 and float(goal.odds) > GOOD_ODDS and randf() < 0.45 * skill(n) else "attack"
	if float(goal.odds) > 0.7 and squad.size() < 14 and squad.size() >= 6 and randf() < 0.25 * skill(n) and drop(w, owner, squad, goal.hall): return true
	return w.divisions.ai_attack(owner, squad, goal.hall, kind)

## Infantry by air onto a town that few men hold, while the enemy looks the other way.
static func drop(w: Node, owner: int, squad: Array, hall: Dictionary) -> bool:
	var men: Array = squad.filter(func(u): return not u.get("vehicle", false))
	if men.size() < 4 or odds(w, men, owner, hall.root.position) < 0.6: return false
	var from: Vector3 = hall.root.position
	var gate: Vector3 = w.reach.gate_near(owner, "airlift", men[0].node.position, 320.0)
	if gate == Vector3.INF or gate.distance_to(from) < 160.0: return false
	if w.reach.lift_danger(owner, "airlift", [gate, from]) > 2: return false
	for u in men: w.divisions._loose(u)
	w.divisions._sweep()
	var d: Dictionary = w.divisions.form(men, owner)
	if d.is_empty(): return false
	d.auto = false
	muster(w, d, "airlift", gate, w.divisions._ground(from + (gate - from).normalized() * 34.0), from)
	return true

## To the port or the airfield first; it boards when it is there (`_mustered`).
static func muster(w: Node, d: Dictionary, kind: String, gate: Vector3, to: Vector3, onward: Vector3) -> void:
	d.muster = {"kind": kind, "gate": pack(gate), "to": pack(to), "until": w.game_time + MUSTER_TIME}
	d.onward = pack(onward)
	d.plan = {}
	d.order = ""
	if w.divisions.centre(d).distance_to(gate) > 60.0: w.order_move(w.divisions.members(d), w.divisions._ground(gate + Vector3(16, 0, 0)), false)

static func _mustered(w: Node, d: Dictionary) -> void:
	var m: Dictionary = d.muster
	if w.divisions.centre(d).distance_to(at_of(m.gate)) < 75.0:
		var kind: String = m.kind
		var to := at_of(m.to)
		d.erase("muster")
		if w.divisions.command(d, kind, to) == "": return
	elif w.game_time < float(m.until): return
	d.erase("muster")
	d.erase("onward")
	w.divisions.disband(d)

# ---------------------------------------------------------------- at home

## The town the enemy is nearest to is held by a division of its own, a quarter of the army at most.
static func guard(w: Node, owner: int, home: Dictionary, free: Array, army: int) -> void:
	var on: Array = w.divisions.of(owner).filter(func(d): return d.has("guard"))
	var post = threatened(w, owner)
	if not on.is_empty():
		var d: Dictionary = on[0]
		if post != null and d.goal != null and post.root.position.distance_to(d.goal) > 60.0 and not w.divisions.members(d).any(func(u): return u.get("enemy") != null):
			w.divisions.command(d, "defend", _outside(w, owner, post))
		return
	var size := clampi(army / 4, 3, 8)
	if army < 9 or free.size() < size + 4 or post == null: return
	var men: Array = free.duplicate()
	men.sort_custom(func(a, b): return a.node.position.distance_squared_to(post.root.position) < b.node.position.distance_squared_to(post.root.position))
	men = men.slice(0, size)
	for u in men: w.divisions._loose(u)
	w.divisions._sweep()
	var d: Dictionary = w.divisions.form(men, owner)
	if d.is_empty(): return
	d.guard = true
	w.divisions.command(d, "line" if not same(post, home) and randf() < 0.5 else "defend", _outside(w, owner, post))

static func same(a, b) -> bool:
	return is_same(a, b)

## The town of `owner` nearest to enemy troops, or to an enemy town while none are about.
static func threatened(w: Node, owner: int):
	var told = w.rings.believes(owner) if w.get("rings") != null else null   # false plans in its hands (spy_rings.gd)
	if told != null: return told
	var best = null
	var best_d := INF
	var foes: Array = w.units.filter(func(u): return not u.dead and u.dmg > 0.0 and not u.get("fly", false) and not u.get("naval", false) and w.diplomacy.at_war(owner, int(u.owner))).map(func(u): return u.node.position)
	for b in w.buildings:
		if not b.dead and b.key in HALLS and w.diplomacy.at_war(owner, int(b.owner)): foes.append(b.root.position)
	for b in w.towns.halls(owner):
		for p in foes:
			var d: float = b.root.position.distance_squared_to(p)
			if d < best_d:
				best_d = d
				best = b
	return best

## In front of the town, on the side the enemy is on.
static func _outside(w: Node, owner: int, town: Dictionary) -> Vector3:
	var at: Vector3 = town.root.position
	var foe = null
	for b in w.buildings:
		if not b.dead and b.key in HALLS and w.diplomacy.at_war(owner, int(b.owner)) and (foe == null or b.root.position.distance_to(at) < foe.distance_to(at)): foe = b.root.position
	return at if foe == null else w.divisions._ground(at + (Vector3(foe.x, at.y, foe.z) - at).normalized() * 26.0)

# ---------------------------------------------------------------- arrived

static func _hall_at(w: Node, at: Vector3):
	for b in w.buildings:
		if not b.dead and b.key in HALLS and b.root.position.distance_to(at) < 30.0: return b
	return null

## Every four seconds for a rival's division that is not at sea, not lent and not preparing a plan.
static func watch(w: Node, d: Dictionary) -> void:
	if d.has("muster"):
		_mustered(w, d)
		return
	var owner := int(d.owner)
	var men: Array = w.divisions.members(d)
	if men.is_empty() or w.divisions.silent(d): return
	if d.has("guard"):
		if w.diplomacy.enemies_of(owner).is_empty(): w.divisions.disband(d)
		return
	# Cut off, with strength left: back the way it came, before it starves.
	if d.cut and not d.get("broke_out", false) and float(d.supply) < 60.0:
		d.broke_out = true
		w.divisions.command(d, "withdraw")
		return
	if not d.cut: d.erase("broke_out")
	# Landed: on to the town it came for.
	if d.has("onward") and d.order == "defend":
		var on := at_of(d.onward)
		d.erase("onward")
		if w.divisions.command(d, "attack", on) == "":
			d.ready_at = w.game_time + 6.0
			d.busy_until = w.game_time + OPERATION
		return
	if not d.order in ["attack", "encircle"] or d.goal == null: return
	var hall = _hall_at(w, d.goal)
	var here: Vector3 = w.divisions.centre(d)
	if hall == null:
		if d.get("reached", false): d.busy_until = 0.0
		return
	if int(hall.owner) == owner:
		_taken(w, d, men, hall)
		return
	if not w.hostile(owner, int(hall.owner)):
		_rest(w, d)
		return
	if here.distance_to(hall.root.position) > 75.0: return
	# Beaten: what is left of it comes home.
	if w.divisions.strength(d) < 0.35 and odds(w, men, owner, hall.root.position) < POOR_ODDS:
		w.divisions.command(d, "withdraw")
		d.busy_until = w.game_time + 40.0
		return
	d.busy_until = maxf(float(d.get("busy_until", 0.0)), w.game_time + 60.0)
	# A town that sees how it stands is asked first; else its centre is held, and it falls. (Yours is asked only when it
	# is cut off: its mayor does not hand it over behind the back of a government that can still help.)
	if w.towns.surrender_chance(hall, owner) > 0.3 and (int(hall.owner) > 0 or not hall.get("supplied", true)) and float(w.towns.of(hall).get("asked", -999.0)) + 75.0 < w.game_time:
		var was := int(hall.owner)
		w.towns.summon(hall, owner)
		if was == 0: w.hud.notice("%s calls on %s to surrender. %s" % [w.diplomacy.name_of(owner), w.towns.name_of(hall), "Its mayor opens the gates." if int(hall.owner) == owner else "Its mayor refuses."], hall.root.position)
		if int(hall.owner) == owner: return
	var ring: float = w.towns.CENTRE * 0.6 + float(hall.footprint) * 0.3
	var idle: Array = men.filter(func(u): return u.target == null and u.get("enemy") == null and not u.has("drill") and Vector2(u.node.position.x - hall.root.position.x, u.node.position.z - hall.root.position.z).length() > ring)
	for i in range(idle.size()):
		var a := TAU * i / idle.size() + float(d.id)
		w.order_move([idle[i]], w.divisions._ground(hall.root.position + Vector3(cos(a), 0, sin(a)) * ring * 0.8), true)

## The town is theirs: some stay, the rest go on or get their breath back.
static func _taken(w: Node, d: Dictionary, men: Array, hall: Dictionary) -> void:
	var foot: Array = men.filter(func(u): return not u.get("vehicle", false) and not u.has("general"))
	foot.sort_custom(func(a, b): return a.hp / a.max_hp < b.hp / b.max_hp)   # the worn ones stay
	var stay: Array = foot.slice(0, clampi(men.size() / 4, 1, 3)) if men.size() > 4 else []
	for u in stay: w.divisions._loose(u)
	if not stay.is_empty() and Garrison.capacity_of(hall) > 0: Garrison.order_garrison(w, stay, hall)
	d.size = maxi(1, w.divisions.members(d).size())
	men = w.divisions.members(d)
	if float(d.org) > 45.0 and men.size() >= 4:
		var next := objective(w, int(d.owner), men, w.divisions.centre(d), NEXT_TOWN)
		if not next.is_empty() and next.walk and float(next.odds) > GOOD_ODDS and w.divisions.command(d, "attack", next.hall.root.position) == "":
			d.ready_at = w.game_time + 15.0
			d.busy_until = w.game_time + OPERATION
			return
	_rest(w, d)

static func _rest(w: Node, d: Dictionary) -> void:
	d.busy_until = 0.0
	w.divisions._carry(d, "reserve", w.divisions.centre(d))

# ---------------------------------------------------------------- an enemy division cut off

## Every four seconds: rivals offer terms to the enemies they have surrounded (yours answers by letter).
static func offer_terms(w: Node) -> void:
	for d in w.divisions.all.duplicate():
		if not d.cut or d.has("lift") or float(d.get("asked", -999.0)) + 60.0 > w.game_time or w.divisions.members(d).is_empty(): continue
		var at: Vector3 = w.divisions.centre(d)
		var by := -1
		for u in w.units:
			if not u.dead and int(u.owner) > 0 and u.dmg > 0.0 and w.hostile(int(d.owner), int(u.owner)) and u.node.position.distance_to(at) < 90.0: by = int(u.owner)
		if by < 0 or w.divisions.surrender_chance(d, by) < 0.35: continue
		if int(d.owner) > 0:
			w.divisions.demand_surrender(d, by)
			continue
		d.asked = w.game_time + 60.0
		w.hud.ask("%s has surrounded %s and offers its men their lives for their weapons." % [w.diplomacy.name_of(by), d.name], func():
			if d in w.divisions.all and d.cut: w.divisions.take_surrender(d, by), func(): pass, "TERMS OF SURRENDER")

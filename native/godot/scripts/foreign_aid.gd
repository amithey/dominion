extends RefCounted
## Help to other nations (native/LATE-GAME-2026-12-27.md).
##
## Four kinds. A package: money at once, most of it into their economy, which grows by it for good. Standing aid: a sum every
## ten seconds until it is stopped, like every other policy. Weapons: a shipment that stands in their army tomorrow, and that
## their enemies hold against the sender. And a town of theirs rebuilt (recovery.gd).
## Rivals with money to spare do the same for their friends, and for you.

const TURN := 10.0
const PACKAGE := 1500.0
const PACKAGE_EVERY := 150.0
const GROWS := 0.03              # of the receiver's income, for good (disputes.growth, with its ceiling)
const RATES := [0, 60, 150, 300] # dollars every ten seconds
const ARMS := 1200.0
const ARMS_EVERY := 120.0
const ARMS_UNITS := 3
const FRIEND := 40.0             # relations from which a rival gives

var w: Node
var streams := {}      # "by:to" -> {rate, since, given}
var last := {}         # "kind:by:to" -> game time
var given := {}        # nation -> all it ever gave
var log: Array = []    # [game time, by, to, kind, dollars]
var _t := 0.0
var _next := 60.0

func _init(world: Node) -> void:
	w = world

func enabled() -> bool:
	return w.disputes != null and w.disputes.enabled()

static func key(by: int, to: int) -> String:
	return "%d:%d" % [by, to]

func rate(by: int, to: int) -> int:
	return int(streams.get(key(by, to), {}).get("rate", 0))

func _wait(kind: String, by: int, to: int, every: float) -> float:
	return maxf(0.0, float(last.get(kind + ":" + key(by, to), -INF)) + every - w.game_time)

func blocked(by: int, to: int, kind: String) -> String:
	if not enabled(): return "Not in this kind of match"
	if by == to or (to > 0 and w.diplomacy.defeated(to)): return "There is no government to help"
	if w.diplomacy.at_war(by, to): return "You are at war with them"
	match kind:
		"package":
			var s := _wait(kind, by, to, PACKAGE_EVERY)
			if s > 0.0: return "They are still spending the last one: %d s" % ceili(s)
		"arms":
			if w.diplomacy.rel(by, to) < 20.0 and not w.diplomacy.allied(by, to): return "Relations of +20 or an alliance are needed"
			var s := _wait(kind, by, to, ARMS_EVERY)
			if s > 0.0: return "The next ship sails in %d s" % ceili(s)
	return ""

func _pay(by: int, amount: float) -> bool:
	if by == 0: return w.economy.pay({"money": amount})
	return w.works.spend(by, amount)

func _receive(to: int, amount: float) -> void:
	if to == 0: w.economy.refund({"money": amount})
	else: w.market.ai_nation(to).money += amount

func _note(by: int, to: int, kind: String, amount: float) -> void:
	last[kind + ":" + key(by, to)] = w.game_time
	given[by] = float(given.get(by, 0.0)) + amount
	log.append([int(w.game_time), by, to, kind, int(amount)])
	if log.size() > 60: log.pop_front()

## Relations now, and where they rest when nothing is the matter; and a name in the world.
func thanked(by: int, to: int, now: float, lasting: float) -> void:
	w.diplomacy.change(by, to, now)
	var k: String = w.disputes.key(by, to)
	w.disputes.base[k] = minf(60.0, float(w.disputes.base.get(k, 0.0)) + lasting)
	if w.standoffs != null: w.standoffs.influence[by] = minf(100.0, float(w.standoffs.influence[by]) + now * 0.4)

func package(by: int, to: int) -> String:
	var why := blocked(by, to, "package")
	if why != "": return why + "."
	if not _pay(by, PACKAGE): return "An aid package costs $%d." % int(PACKAGE)
	_receive(to, PACKAGE * 0.6)
	if to > 0: w.disputes.growth[to] = minf(0.3, w.disputes.income_bonus(to) + GROWS)
	thanked(by, to, 14.0, 4.0)
	if to > 0 and w.support != null: w.support.change(to, 4.0)
	_note(by, to, "package", PACKAGE)
	if by > 0 and to > 0: w.hud.notice("World news: %s sends an aid package to %s." % [w.diplomacy.name_of(by), w.diplomacy.name_of(to)])
	return "$%d for %s: roads, power and wages. Its economy grows by it, and it knows who paid." % [int(PACKAGE), w.diplomacy.name_of(to)]

## A sum every ten seconds, until it is changed or stopped.
func standing(by: int, to: int, amount: int) -> String:
	var k := key(by, to)
	if amount <= 0:
		if not streams.has(k): return ""
		streams.erase(k)
		w.diplomacy.change(by, to, -6.0)   # (what was counted on is missed)
		return "Standing aid to %s ends." % w.diplomacy.name_of(to)
	var why := blocked(by, to, "standing")
	if why != "": return why + "."
	if streams.has(k): streams[k].rate = amount
	else: streams[k] = {"rate": amount, "since": w.game_time, "given": 0.0}
	return "%s receives $%d every ten seconds until you stop it." % [w.diplomacy.name_of(to), amount]

func arms(by: int, to: int) -> String:
	var why := blocked(by, to, "arms")
	if why != "": return why + "."
	var pick := _weapons(to)
	if pick.is_empty(): return "%s has no factory or barracks to receive them." % w.diplomacy.name_of(to)
	if not _pay(by, ARMS): return "A shipment of weapons costs $%d." % int(ARMS)
	var sent := 0
	for i in range(ARMS_UNITS):
		if w.ai.deploy(to, pick[i % pick.size()]): sent += 1
	thanked(by, to, 10.0, 2.0)
	_note(by, to, "arms", ARMS)
	var foes: Array = w.diplomacy.enemies_of(to).filter(func(i): return i != by)
	for f in foes:
		w.diplomacy.change(by, f, -8.0)
		w.disputes.note(by, f, "arming")
	var names := PackedStringArray(foes.map(func(i): return w.diplomacy.name_of(i)))
	if by > 0: w.hud.notice("World news: %s ships weapons to %s." % [w.diplomacy.name_of(by), w.diplomacy.name_of(to)])
	return "%d units with your weapons join the army of %s.%s" % [sent, w.diplomacy.name_of(to), "" if names.is_empty() else " %s will hold it against you." % ", ".join(names)]

## What the receiver's own soldiers know how to use: the heaviest land units it could train.
func _weapons(to: int) -> Array:
	var pool: Array = w.ai.train_pool.filter(func(k): return _fits(to, k))
	pool.sort_custom(func(a, b): return float(w.unit_defs[a].cost.get("money", 0.0)) > float(w.unit_defs[b].cost.get("money", 0.0)))
	return pool.filter(func(k): return float(w.unit_defs[k].cost.get("money", 0.0)) <= ARMS / ARMS_UNITS * 1.5).slice(0, ARMS_UNITS)

func _fits(to: int, k: String) -> bool:
	var def: Dictionary = w.unit_defs[k]
	if float(def.dmg) <= 0.0 or def.get("fly", false) or def.get("naval", false) or not w.unit_allowed(to, k): return false
	if preload("res://scripts/progression.gd").unit_blocked(w, to, k) != "": return false
	if to > 0 and not preload("res://scripts/additional_factions.gd").ai_unlocked(w, to, k): return false
	return not w.ai.production_sites(to, k).is_empty()

func update(delta: float) -> void:
	if not enabled() or w.match_stopped(): return
	_t += delta
	if _t < TURN: return
	_t = 0.0
	for k in streams.keys(): _flow(k)
	_next -= TURN
	if _next <= 0.0:
		_next = randf_range(30.0, 60.0)
		for n in w.ai.nations:
			if not n.defeated: _rival(n.id)

func _flow(k: String) -> void:
	var by := int(k.get_slice(":", 0))
	var to := int(k.get_slice(":", 1))
	var s: Dictionary = streams[k]
	if w.diplomacy.at_war(by, to) or (to > 0 and w.diplomacy.defeated(to)) or (by > 0 and w.diplomacy.defeated(by)):
		streams.erase(k)
		return
	var amount := float(s.rate)
	if not _pay(by, amount):
		streams.erase(k)
		if by == 0: w.hud.notice("The treasury is empty: standing aid to %s ends." % w.diplomacy.name_of(to))
		return
	_receive(to, amount * 0.7)
	s.given = float(s.given) + amount
	given[by] = float(given.get(by, 0.0)) + amount
	if to > 0: w.disputes.growth[to] = minf(0.3, w.disputes.income_bonus(to) + 0.0004 * amount / 60.0)
	var steady := sqrt(amount / 60.0)
	thanked(by, to, 0.35 * steady, 0.15 * steady)

## A rival with money set aside helps a friend: weapons in its war, a town, or its economy.
func _rival(by: int) -> void:
	if w.MatchSetup.passive(w.match_config) or not w.diplomacy.enemies_of(by).is_empty() or w.works.has(by) < PACKAGE * 1.6: return
	if randf() > 0.4: return
	var friends: Array = range(w.diplomacy.n).filter(func(i): return i != by and (i == 0 or not w.diplomacy.defeated(i)) and not w.diplomacy.at_war(by, i) and (w.diplomacy.allied(by, i) or w.diplomacy.rel(by, i) >= FRIEND))
	friends.shuffle()
	for to in friends:
		var war: bool = not w.diplomacy.enemies_of(to).is_empty()
		if war and to > 0 and blocked(by, to, "arms") == "":
			arms(by, to)
			return
		var worst: Array = w.recovery.needs(to) if not war else []
		if not worst.is_empty() and not worst[0].lots.is_empty() and w.works.has(by) >= float(worst[0].cost):
			w.recovery.start(worst[0].town, by)
			return
		var purse: float = w.economy.res.money if to == 0 else float(w.market.ai_nation(to).money)
		if purse < (2500.0 if war else 900.0) and _wait("package", by, to, PACKAGE_EVERY * 3.0) <= 0.0:
			package(by, to)
			if to == 0: w.hud.notice("%s sends you an aid package: $%d for the treasury." % [w.diplomacy.name_of(by), int(PACKAGE * 0.6)])
			return

func capture() -> Dictionary:
	return {"streams": streams, "last": last, "given": given, "log": log}.duplicate(true)

func restore(data: Dictionary) -> void:
	streams = data.get("streams", {}).duplicate(true)
	last = data.get("last", {}).duplicate(true)
	log = data.get("log", []).duplicate(true)
	given.clear()
	for id in data.get("given", {}): given[int(id)] = float(data.given[id])
	for k in streams: streams[k].rate = int(streams[k].rate)

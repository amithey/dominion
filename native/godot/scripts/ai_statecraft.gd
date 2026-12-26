extends RefCounted
## What a rival does with its influence, its word and its navy between a handshake and a war (native/RIVALS-2026-12-25.md).
## The tools are the player's own (standoffs.gd, national_policies.gd, projection.gd, towns.gd), at the player's prices, and
## each government thinks about them in turn, a clever one more often than a dull one. Called by ai.gd.
##
##   Sanctions, export controls   on whoever it is at war with, and in peace over a quarrel that has grown tense (one government
##                                at a time in peace, and one nation's export controls at a time in war)
##   Guarantees                   to a friend that is weaker than those who hate it, and honoured, or not, when the day comes
##   Red lines                    against a neighbour that makes war; crossed, they are answered with sanctions or with war
##   Arms                         money for whoever fights its enemy
##   Ultimatums                   between rivals: the weaker side gives way, or there is war with its aims declared
##   Peace                        between rivals, with terms that follow how the war went
##   Occupied towns               governed by how they feel, and annexed when they are ready

const Command := preload("res://scripts/ai_command.gd")
const Policies := preload("res://scripts/national_policies.gd")
const EVERY := 45.0
const FIRST := 300.0           # nobody reaches for these in the opening minutes
const AT_ONCE := 2             # nations one government keeps under sanctions of its own
const ARMS := 350.0

static func update(w: Node, ai: Node, n: Dictionary, delta: float) -> void:
	if w.game_time * float(n.speed) < FIRST or w.MatchSetup.passive(w.match_config) or (w.modes != null and w.modes.active()): return
	n.next_statecraft = float(n.get("next_statecraft", randf() * EVERY)) - delta * float(n.speed)
	if float(n.next_statecraft) > 0.0: return
	n.next_statecraft = EVERY * randf_range(0.8, 1.3) / maxf(Command.skill(n), 0.3)
	_govern(w, int(n.id), n)
	if w.standoffs != null and w.standoffs.enabled(): _foreign(w, n)

## One act a turn at most, the most pressing first.
static func _foreign(w: Node, n: Dictionary) -> void:
	var id: int = n.id
	var s: RefCounted = w.standoffs
	var purse: float = float(s.influence[id])
	if _answer_line(w, id): return
	var foes: Array = w.diplomacy.enemies_of(id)
	foes.sort_custom(func(a, b): return w.diplomacy.army_strength(a) > w.diplomacy.army_strength(b))
	for foe in foes:
		if not s.sanctioning(foe, "sanction", id) and purse >= s.TOOLS.sanction:
			s.sanction(foe, id)
			return
	for foe in foes:
		if not _under(w, "embargo", foe) and purse >= s.TOOLS.embargo + 6.0:
			s.embargo(foe, id)
			return
	if not foes.is_empty():
		_arm(w, n, foes)
		return
	if _guarantee(w, id, purse) or _line(w, id, purse): return
	var worst := -1
	for other in range(w.diplomacy.n):
		if other == id or w.diplomacy.defeated(other) or w.disputes.heat(id, other) < w.disputes.TENSE or w.disputes.causes(id, other).is_empty() or w.diplomacy.nap[id][other] or w.diplomacy.pact[id][other] or _under(w, "sanction", other): continue
		if worst < 0 or w.disputes.heat(id, other) > w.disputes.heat(id, worst): worst = other
	if worst >= 0 and w.game_time * float(n.speed) > FIRST * 2.0 and purse >= s.TOOLS.sanction + 8.0 and Policies.list(w).filter(func(p): return p.policy == "sanction" and p.by == id).size() < AT_ONCE: s.sanction(worst, id)

## Whether anybody has done this to `on` already: rivals do not pile on, or a nation nobody likes could never rise.
static func _under(w: Node, tool: String, on: int) -> bool:
	return Policies.list(w).any(func(p): return p.policy == tool and p.at == on)

## Weapons for whoever else fights its enemy.
static func _arm(w: Node, n: Dictionary, foes: Array) -> void:
	var id: int = n.id
	if float(n.money) < ARMS * 4.0 or float(w.standoffs.influence[id]) < w.standoffs.TOOLS.arm: return
	for friend in range(w.diplomacy.n):
		if friend == id or w.diplomacy.defeated(friend) or w.diplomacy.at_war(id, friend) or w.diplomacy.rel(id, friend) < -20.0: continue
		var shared: Array = foes.filter(func(f): return w.diplomacy.at_war(friend, f))
		if shared.is_empty(): continue
		n.money -= ARMS
		w.standoffs._spend(id, w.standoffs.TOOLS.arm)
		if friend == 0: w.economy.refund({"money": ARMS * 2.0})
		elif w.standoffs._nation(friend) != null: w.standoffs._nation(friend).money += ARMS * 2.0
		w.diplomacy.change(id, friend, 12.0)
		if friend == 0: w.hud.notice("%s sends you arms worth $%d for the war against %s." % [w.diplomacy.name_of(id), int(ARMS * 2.0), w.diplomacy.name_of(shared[0])])
		elif 0 in foes: w.hud.notice("World news: %s is sending weapons to %s." % [w.diplomacy.name_of(id), w.diplomacy.name_of(friend)])
		return

static func _guarantee(w: Node, id: int, purse: float) -> bool:
	var s: RefCounted = w.standoffs
	if purse < s.TOOLS.guarantee + 10.0 or s.guarantees.any(func(g): return int(g.by) == id): return false
	var mine: int = w.diplomacy.army_strength(id)
	for friend in range(w.diplomacy.n):
		if friend == id or w.diplomacy.defeated(friend) or w.diplomacy.rel(id, friend) < 30.0 or not w.diplomacy.enemies_of(friend).is_empty(): continue
		if s.guarantees.any(func(g): return int(g.of) == friend): continue
		var threat := -1
		for other in range(w.diplomacy.n):
			if other in [id, friend] or w.diplomacy.defeated(other) or w.diplomacy.rel(other, friend) > -30.0 or w.diplomacy.allied(id, other): continue
			if w.diplomacy.army_strength(other) > w.diplomacy.army_strength(friend) * 0.8 and mine > w.diplomacy.army_strength(other) * 0.7: threat = other
		if threat < 0: continue
		s.guarantee(friend, id)
		return true
	return false

static func _line(w: Node, id: int, purse: float) -> bool:
	var s: RefCounted = w.standoffs
	if purse < s.TOOLS.red_line + 14.0 or s.red_lines.any(func(r): return int(r.by) == id): return false
	for other in range(w.diplomacy.n):
		if other == id or w.diplomacy.defeated(other) or w.diplomacy.allied(id, other) or w.diplomacy.rel(id, other) > -10.0 or w.diplomacy.enemies_of(other).is_empty(): continue
		if w.diplomacy.army_strength(id) < w.diplomacy.army_strength(other) * 0.8: continue
		s.draw_line(other, "war", id)
		return true
	return false

## A red line of its own was crossed: it does something, or its word is worth less (standoffs._lines).
static func _answer_line(w: Node, id: int) -> bool:
	var s: RefCounted = w.standoffs
	for r in s.red_lines:
		if int(r.by) != id or not r.get("crossed", false) or w.diplomacy.at_war(id, int(r.on)): continue
		var on := int(r.on)
		var strong: bool = w.diplomacy.army_strength(id) > w.diplomacy.army_strength(on) * 1.1
		if strong and not w.diplomacy.nap[id][on] and randf() < w.diplomacy.aggression_of(id) * 0.6:
			s.just["%d:%d" % [id, on]] = w.game_time + 30.0
			w.diplomacy.declare_war(id, on, "%s goes to war: you crossed the line it drew." % w.diplomacy.name_of(id) if on == 0 else "")
			return true
		if not s.sanctioning(on, "sanction", id) and float(s.influence[id]) >= s.TOOLS.sanction:
			s.sanction(on, id)
			return true
	return false

# ---------------------------------------------------------------- rivals among themselves

## `a` demands something of `b` instead of simply attacking. True when it was settled without a war.
static func ultimatum(w: Node, a: int, b: int) -> bool:
	var s: RefCounted = w.standoffs
	var d: Node = w.diplomacy
	if s == null or not s.enabled() or a <= 0 or b <= 0:
		d.declare_war(a, b)
		return false
	var push := _weight(w, a, b)
	var hold := _weight(w, b, a)
	var demand: String = ["reparations", "province", "demilitarise"][randi() % 3]
	if randf() < clampf(0.25 + (push - hold) / maxf(push + hold, 1.0) * 1.1, 0.03, 0.6):
		w.hud.notice("World news: %s gives way to %s: %s." % [d.name_of(b), d.name_of(a), str(s.DEMANDS[demand][0]).to_lower()])
		s._grant(demand, a, b)
		s.trust(a, 5.0, "")
		d.set_score(a, b, -45.0)
		return true
	s.just["%d:%d" % [a, b]] = w.game_time + 30.0
	s._war(a, b).aims = [demand]
	d.declare_war(a, b)
	return false

static func _weight(w: Node, a: int, b: int) -> float:
	var v: float = sqrt(float(w.diplomacy.army_strength(a)) + 1.0) * 9.0 * (0.75 + w.standoffs.credibility_of(a) / 200.0)
	for i in range(w.diplomacy.n):
		if i != a and i != b and not w.diplomacy.defeated(i) and w.diplomacy.allied(i, a): v += sqrt(float(w.diplomacy.army_strength(i)) + 1.0) * 4.0
	return v + w.reach.weight(a, b) + (10.0 if w.defcon != null and w.defcon.nuclear(a) else 0.0)

## Two rivals have had enough. The side that did better names terms.
static func peace(w: Node, a: int, b: int) -> void:
	var s: RefCounted = w.standoffs
	if s == null or not s.enabled():
		w.diplomacy.make_peace(a, b)
		w.hud.notice("World news: %s and %s signed a ceasefire." % [w.diplomacy.name_of(a), w.diplomacy.name_of(b)])
		return
	var score: float = s.score(a, b)
	var winner := a if score >= 0.0 else b
	var loser := b if winner == a else a
	var terms := []
	if absf(score) > 45.0: terms = ["towns", "reparations", "province"]
	elif absf(score) > 20.0: terms = ["towns", "reparations"]
	s.conclude(winner, loser, terms)
	w.hud.notice("World news: %s and %s signed a ceasefire%s." % [w.diplomacy.name_of(a), w.diplomacy.name_of(b), "" if terms.is_empty() else ": %s pays for the war" % w.diplomacy.name_of(loser)])

## The guns are silent: rivals lift what they imposed for the war (diplomacy.make_peace).
static func war_over(w: Node, a: int, b: int) -> void:
	for pair in [[a, b], [b, a]]:
		if pair[0] == 0: continue
		for tool in ["sanction", "embargo"]:
			if Policies.on(w, tool, pair[0], pair[1]): Policies.lift(w, tool, pair[0], pair[1])

## Whether a government that guaranteed `of` keeps its word against `a` (standoffs.war_declared).
static func keeps_word(w: Node, by: int, a: int) -> bool:
	if w.diplomacy.allied(by, a) or w.diplomacy.nap[by][a]: return false
	var strong: bool = w.diplomacy.army_strength(by) > w.diplomacy.army_strength(a) * 0.7
	return randf() < minf(0.92, 0.3 + w.standoffs.credibility_of(by) / 200.0 + (0.2 if strong else -0.25))

# ---------------------------------------------------------------- occupied towns

static func _govern(w: Node, id: int, n: Dictionary) -> void:
	if w.towns == null or not w.towns.enabled(): return
	var free: bool = w.support != null and w.support.regime(id) == "democracy"
	for b in w.towns.halls(id):
		if not w.towns.occupied(b): continue
		var r: Dictionary = w.towns.of(b)
		if float(r.compliance) >= 60.0 and w.politics.may_annex(id, true):
			w.towns.annex(b)
			continue
		var want: String = r.policy
		if float(r.resistance) > 50.0: want = "military" if float(r.get("quiet", 0.0)) > 0.9 else "autonomy"
		elif not free and float(r.resistance) < 30.0 and float(n.money) < 300.0 and not w.diplomacy.enemies_of(id).is_empty(): want = "exploit"
		elif float(r.resistance) < 40.0: want = "local"
		if want != str(r.policy) and randf() < Command.skill(n): w.towns.set_policy(b, want)

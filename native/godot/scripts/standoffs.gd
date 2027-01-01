extends RefCounted
## Foreign policy between a handshake and a war (native/THREE-LEVELS.md, level 3).
##
## Influence is spent on persuading; credibility (0-100, 50 at the start) is how far a nation's word is believed. It rises
## when promises, guarantees and red lines are kept and falls when they are not, when war comes without warning, when
## prisoners' truces are broken or towns looted.
##
## A crisis. Instead of a declaration of war a government makes demands (`demand`). Two minutes of manoeuvre follow:
## both sides court third parties, move troops to the border, publish evidence. Then positions lock for 45 seconds and
## the other side yields, offers half, or refuses; whoever demanded then goes to war with its aims declared, or backs
## down in public. War without a crisis costs credibility.
##
## Peace is bought at a table (`offer`) with war score: towns taken, losses inflicted, weariness. Each term has a price.
## Terms beyond what a proud nation can bear leave it wanting the next war.
##
## Guarantees and red lines are promises made in public. Sanctions, loans and arms for others' wars are pressure without war.

const STEP := 1.0
const MANOEUVRE := 120.0
const LOCK := 45.0
const DEMANDS := {
	"province": ["A border province", 34.0], "reparations": ["Reparations of $900", 24.0], "demilitarise": ["Demilitarisation: a smaller army for 10 minutes", 30.0],
	"sanctions": ["An end to its sanctions on you", 12.0], "regime": ["A new government", 78.0],
}
## What can be asked at the peace table: name and its price in war score (a province and money can be asked more than once).
const TERMS := {
	"towns": ["Keep the towns you hold", 14.0], "province": ["A border province", 12.0], "reparations": ["Reparations, $500", 9.0], "demilitarise": ["Demilitarisation for 10 minutes", 16.0],
	"prisoners": ["Prisoners sent home", 3.0], "pact": ["A trade pact", 8.0], "regime": ["A new government", 60.0], "return": ["Return its towns", -16.0], "pay": ["Pay $500", -10.0],
}
const TOOLS := {"sanction": 14.0, "loan": 0.0, "arm": 6.0, "guarantee": 15.0, "red_line": 8.0, "embargo": 18.0}

var w: Node
var credibility := {}
var influence := {}
var crisis := {}              # {from, to, demands, stage, until, sides: {id: side}, edge: {from, to}, promised, moved}
var record := {}              # "a:b" -> {score: {a, b}, since, aims, lost: {a, b}}
var guarantees: Array = []    # {by, of, until}
var red_lines: Array = []     # {by, on, kind, until, crossed}
var limits := {}              # nation -> until: a demilitarised army
var grudges := {}             # nation -> {against, until}
var loans: Array = []         # {to, due, at}
var just := {}                # "a:b" -> until: a war its world accepts
var next_ai := 420.0
var _t := 0.0
var _began := {}

func _init(world: Node) -> void:
	w = world
	for id in range(w.map.nations.size()):
		credibility[id] = 50.0
		influence[id] = 25.0

func enabled() -> bool:
	return w.get("politics") == null or w.politics.enabled

func credibility_of(id: int) -> float:
	return float(credibility.get(id, 50.0))

func trust(id: int, amount: float, why: String) -> void:
	if not enabled() or not credibility.has(id): return
	credibility[id] = clampf(credibility_of(id) + amount, 0.0, 100.0)
	if id == 0 and why != "": w.hud.notice("Credibility %+d: %s." % [roundi(amount), why])

func _spend(id: int, amount: float) -> bool:
	if float(influence[id]) < amount: return false
	influence[id] = float(influence[id]) - amount
	return true

static func key(a: int, b: int) -> String:
	return "%d:%d" % [mini(a, b), maxi(a, b)]

func influence_rate(id: int) -> float:
	var d: Node = w.diplomacy
	var r := 0.05
	for i in range(d.n):
		if i == id or d.defeated(i): continue
		if d.allied(id, i): r += 0.025
		elif d.pact[id][i]: r += 0.015
	if id == 0: r += 0.02 * mini(w.economy.owned("embassy"), 3)
	if w.get("politics") != null and w.politics.enabled:
		r += 0.02 * int(w.politics.state[id].budget.aid) + 0.008 * (float(w.politics.state[id].ministers.foreign.skill) - 3.0)
	return maxf(r, 0.0) * (0.5 + credibility_of(id) / 100.0)

# ---------------------------------------------------------------- time

func update(delta: float) -> void:
	if not enabled() or w.match_stopped() or (w.modes != null and w.modes.active()): return
	_t += delta
	if _t < STEP: return
	var dt := _t
	_t = 0.0
	var now: float = w.game_time
	for id in influence:
		influence[id] = minf(100.0, float(influence[id]) + influence_rate(id) * dt)
		var level := 50.0
		if w.get("politics") != null and w.politics.enabled:
			level += {0: 5.0, 2: -6.0}.get(int(w.politics.state[id].laws.press), 0.0) + (3.0 if int(w.politics.state[id].laws.nuclear) == 0 else 0.0) + (4.0 if float(w.politics.state[id].mood.citizens) >= 70.0 else 0.0)
		credibility[id] = move_toward(credibility_of(id), level, dt * 0.008)
	guarantees = guarantees.filter(func(g): return float(g.until) > now and not w.diplomacy.defeated(int(g.of)))
	red_lines = red_lines.filter(func(r): return float(r.until) > now)
	for id in limits.keys():
		if float(limits[id]) < now: limits.erase(id)
	_loans(now)
	_lines(now)
	if not crisis.is_empty(): _crisis(now)
	else:
		next_ai -= dt
		if next_ai <= 0.0:
			next_ai = randf_range(300.0, 480.0)
			_rival_demand()

# ---------------------------------------------------------------- the crisis

func demand_blocked(to: int, demands: Array) -> String:
	var d: Node = w.diplomacy
	if to <= 0 or d.defeated(to): return "Choose a nation."
	if d.at_war(0, to): return "You are at war already: talk terms at the peace table."
	if not crisis.is_empty(): return "One crisis at a time."
	if demands.is_empty(): return "Say what you want."
	if d.nap[0][to]: return "Your non-aggression pact forbids it."
	if float(influence[0]) < 10.0: return "A crisis costs 10 influence."
	return ""

func demand(to: int, demands: Array) -> String:
	var why := demand_blocked(to, demands)
	if why != "": return why
	_spend(0, 10.0)
	if demands.size() > 1: trust(0, -2.0 * (demands.size() - 1), "asking for more than one thing at once")
	_open(0, to, demands)
	return ""

func _open(from: int, to: int, demands: Array) -> void:
	crisis = {"from": from, "to": to, "demands": demands.duplicate(), "stage": "manoeuvre", "until": w.game_time + MANOEUVRE, "sides": {}, "edge": {"from": 0.0, "to": 0.0}, "moved": false, "leaked": false}
	w.diplomacy.change(from, to, -20.0)
	for i in range(1, w.diplomacy.n):
		if i in [from, to] or w.diplomacy.defeated(i): continue
		if w.diplomacy.allied(i, to): crisis.sides[str(i)] = "to"
		elif w.diplomacy.allied(i, from): crisis.sides[str(i)] = "from"
	var words := ", ".join(PackedStringArray(demands.map(func(k): return str(DEMANDS[k][0]).to_lower())))
	if to == 0:
		w.hud.notice("CRISIS: %s demands %s. Two minutes to find friends, move troops, or give way." % [w.diplomacy.name_of(from), words])
	else:
		w.hud.notice("CRISIS: you demand %s of %s. Two minutes to build your case." % [words, w.diplomacy.name_of(to)])
	w.diplomacy.changed.emit()

func involves(id: int) -> bool:
	return not crisis.is_empty() and id in [int(crisis.from), int(crisis.to)]

func side_of(id: int) -> String:
	if crisis.is_empty(): return ""
	return "from" if id == int(crisis.from) else ("to" if id == int(crisis.to) else str(crisis.sides.get(str(id), "")))

## Brings an undecided nation to your side: influence, or $400 of promises.
func court(id: int, with_money := false) -> String:
	if not involves(0) or crisis.stage != "manoeuvre": return "The positions are locked."
	if side_of(id) != "": return "%s has chosen its side." % w.diplomacy.name_of(id)
	if with_money:
		if not w.economy.pay({"money": 400.0}): return "The promises cost $400."
	elif not _spend(0, 12.0): return "Persuasion costs 12 influence."
	var other: int = int(crisis.to) if int(crisis.from) == 0 else int(crisis.from)
	var p := clampf(0.40 + w.diplomacy.rel(0, id) / 160.0 - w.diplomacy.rel(other, id) / 220.0 + (credibility_of(0) - 50.0) / 150.0 + (0.12 if with_money else 0.0), 0.05, 0.92)
	if randf() < p:
		crisis.sides[str(id)] = side_of(0)
		return "%s stands with you." % w.diplomacy.name_of(id)
	return "%s stays out of it." % w.diplomacy.name_of(id)

## Troops to the border: pressure everyone can see. It costs fuel, and the other side does the same.
func mobilise() -> String:
	if not involves(0) or crisis.stage != "manoeuvre": return "The positions are locked."
	if crisis.moved: return "Your troops are at the border."
	if not w.economy.pay({"oil": 20.0}): return "Moving the army costs 20 oil."
	crisis.moved = true
	crisis.edge[side_of(0)] = float(crisis.edge[side_of(0)]) + 12.0
	var other: int = int(crisis.to) if int(crisis.from) == 0 else int(crisis.from)
	var at = _border(0, other)
	if at != null:
		var army: Array = w.units.filter(func(u): return u.owner == 0 and not u.dead and u.dmg > 0.0 and not u.get("fly", false) and not u.get("naval", false) and u.target == null and u.get("enemy") == null and not u.has("division"))
		w.order_move(army.slice(0, maxi(3, army.size() / 3)), at, false)
	return "Your army moves to the border."

func leak(piece: Dictionary) -> String:
	if not involves(0) or crisis.stage != "manoeuvre": return "The positions are locked."
	crisis.edge[side_of(0)] = float(crisis.edge[side_of(0)]) + float(piece.weight)
	w.rings.evidence.erase(piece)
	for i in range(1, w.diplomacy.n):
		if side_of(i) == "" and randf() < 0.35: crisis.sides[str(i)] = side_of(0)
	return "The papers carry it on every front page."

func _border(a: int, b: int):
	var t: Node = w.territory
	var home = null
	for x in w.buildings:
		if x.owner == b and x.key == "hq" and not x.dead: home = x.root.position
	if home == null: return null
	var best = null
	for i in range(t.owner_of.size()):
		if t.owner_of[i] == a and t.terrain[i] != t.Terrain.WATER:
			var c: Vector3 = t.center(i)
			if (best == null or c.distance_squared_to(home) < best.distance_squared_to(home)) and w.open_ground(c): best = c
	return null if best == null else Vector3(best.x, w.height_at(best.x, best.z), best.z)

## How hard each side leans: armies, friends, a believed word, the bomb and the evidence.
func weight_of(side: String) -> float:
	var lead: int = int(crisis[side])
	var v: float = sqrt(float(w.diplomacy.army_strength(lead)) + 1.0) * 9.0
	for i in range(w.diplomacy.n):
		if i != lead and side_of(i) == side: v += sqrt(float(w.diplomacy.army_strength(i)) + 1.0) * 4.0 + 5.0
	v *= 0.75 + credibility_of(lead) / 200.0
	v += float(crisis.edge[side])
	if w.get("reach") != null: v += w.reach.weight(lead, int(crisis.to if side == "from" else crisis.from))   # a blockade on station (projection.gd)
	if w.defcon != null and w.defcon.nuclear(lead):
		v += 10.0 + (6.0 if w.get("politics") != null and int(w.politics.state[lead].laws.nuclear) == 2 else 0.0)
	return v

## The chance that the side asked gives way, all or half.
func yield_chance() -> float:
	var push := weight_of("from")
	var hold := weight_of("to")
	var price := 0.0
	for k in crisis.demands: price += float(DEMANDS[k][1])
	return clampf(0.5 + (push - hold) / maxf(push + hold, 1.0) * 1.1 - (price - 24.0) / 110.0, 0.02, 0.95)

func _crisis(now: float) -> void:
	var from: int = int(crisis.from)
	var to: int = int(crisis.to)
	if w.diplomacy.at_war(from, to) or w.diplomacy.defeated(from) or w.diplomacy.defeated(to):
		if w.diplomacy.at_war(from, to): _aims(from, to)
		crisis = {}
		return
	if now < float(crisis.until): return
	if crisis.stage == "manoeuvre":
		crisis.stage = "locked"
		crisis.until = now + LOCK
		if from == 0: w.hud.notice("Positions are locked. %s answers in %d seconds." % [w.diplomacy.name_of(to), int(LOCK)])
		else:
			w.hud.choose("CRISIS WITH %s" % w.diplomacy.name_of(from), "%s stands by its demands: %s. What is your answer?" % [w.diplomacy.name_of(from), ", ".join(PackedStringArray(crisis.demands.map(func(k): return str(DEMANDS[k][0]).to_lower())))], [
				["Give way", "", func(): answer("yield"), "The demands are met; no war"],
				["Offer half", "", func(): answer("half"), "$450 and no more; they may refuse"],
				["Refuse", "bad", func(): answer("refuse"), "They go to war or lose face"]])
		return
	if to == 0:
		answer("refuse")   # silence is a refusal
		return
	var p := yield_chance()
	var r := randf()
	if r < p * 0.6: _settle("yield")
	elif r < p: _offer_half()
	else: _refused()

func _offer_half() -> void:
	var name: String = w.diplomacy.name_of(int(crisis.to))
	w.hud.choose("CRISIS WITH %s" % name, "%s will not give you all of it. It offers $450 and an end to the matter." % name, [
		["Take it", "good", func(): _settle("half"), "Money and a kept peace"],
		["Refuse", "bad", func(): _refused(), "All or war"]])
	crisis.until = w.game_time + 75.0

func answer(how: String) -> void:
	if crisis.is_empty() or int(crisis.to) != 0: return
	match how:
		"yield": _settle("yield")
		"half":
			if randf() < 0.65 and w.economy.res.money >= 450.0: _settle("half")
			else: answer("refuse")
		_:
			var from: int = int(crisis.from)
			if randf() < clampf(0.35 + (weight_of("from") - weight_of("to")) / maxf(weight_of("from") + weight_of("to"), 1.0) + w.diplomacy.aggression_of(from) * 0.4, 0.08, 0.85):
				_aims(from, 0)
				var sides: Dictionary = crisis.sides.duplicate()
				crisis = {}
				w.diplomacy.declare_war(from, 0, "%s has gone to war over its demands." % w.diplomacy.name_of(from))
				_call(sides, from, 0)
			else:
				trust(from, -12.0, "")
				trust(0, 6.0, "you stood your ground")
				w.hud.notice("%s backs down. The world saw it." % w.diplomacy.name_of(from))
				if w.get("politics") != null: w.politics.please("nationalists", 10.0)
				if w.get("disputes") != null: w.disputes.settle(from, 0)
				crisis = {}

func _refused() -> void:
	var to: int = int(crisis.to)
	var name: String = w.diplomacy.name_of(to)
	crisis.stage = "decide"
	crisis.until = w.game_time + 90.0
	w.hud.choose("CRISIS WITH %s" % name, "%s refuses. Your word is on the table." % name, [
		["Go to war", "bad", func(): go_to_war(), "A just war in the eyes of your friends"],
		["Back down", "", func(): back_down(), "Credibility -12"]])

func go_to_war() -> void:
	if crisis.is_empty(): return
	var to: int = int(crisis.to)
	var sides: Dictionary = crisis.sides.duplicate()
	_aims(0, to)
	crisis = {}
	w.diplomacy.declare_war(0, to, "Your demands refused, you are at war with %s." % w.diplomacy.name_of(to))
	_call(sides, 0, to)

func back_down() -> void:
	if crisis.is_empty(): return
	if w.get("disputes") != null: w.disputes.settle(0, int(crisis.to))
	crisis = {}
	trust(0, -12.0, "you made a threat and did not mean it")
	if w.get("politics") != null:
		w.politics.please("nationalists", -12.0)
		w.politics.please("citizens", 5.0)

func _aims(from: int, to: int) -> void:
	just["%d:%d" % [from, to]] = w.game_time + 30.0
	_war(from, to).aims = crisis.demands.duplicate() if not crisis.is_empty() else []

func _call(sides: Dictionary, from: int, to: int) -> void:
	for i in sides:
		var id := int(i)
		if randf() > 0.7: continue
		if sides[i] == "from" and id != to and not (w.blocs != null and w.blocs.together(id, from, "defence")): w.diplomacy.declare_war(id, to, "%s joins the coalition as an ally." % w.diplomacy.name_of(id))
		elif sides[i] == "to" and id != from: w.diplomacy.declare_war(id, from, "%s stands by its ally." % w.diplomacy.name_of(id))

func _settle(how: String) -> void:
	var from: int = int(crisis.from)
	var to: int = int(crisis.to)
	var demands: Array = crisis.demands
	crisis = {}
	if how == "half": _pay(to, from, 450.0)
	else:
		for k in demands: _grant(k, from, to)
	trust(from, 5.0 if how == "yield" else 1.0, "your demands were met" if from == 0 and how == "yield" else "")
	if w.get("disputes") != null: w.disputes.settle(from, to)
	w.diplomacy.change(from, to, -8.0)
	if w.get("politics") != null:
		w.politics.please("nationalists", 12.0 if how == "yield" else 3.0, from)
		w.politics.please("nationalists", -14.0 if how == "yield" else -5.0, to)
	if 0 in [from, to]:
		w.hud.notice("%s: the crisis ends without a shot." % ("%s gives way" % ("You" if to == 0 else w.diplomacy.name_of(to)) if how == "yield" else "A compromise"))

# ---------------------------------------------------------------- what is given

func _nation(id: int):
	return w.market.ai_nation(id) if w.get("market") != null else null

func _pay(from: int, to: int, amount: float) -> void:
	var a = _nation(from)
	var paid := amount
	if from == 0:
		paid = minf(amount, w.economy.res.money)
		w.economy.res.money -= paid
	elif a != null:
		paid = maxf(amount * 0.5, minf(amount, a.money))
		a.money = maxf(0.0, a.money - paid)
	if to == 0: w.economy.refund({"money": paid})
	elif _nation(to) != null: _nation(to).money += paid

func _grant(k: String, winner: int, loser: int) -> void:
	match k:
		"province": cede_province(loser, winner)
		"reparations": _pay(loser, winner, 900.0)
		"pay": _pay(winner, loser, 500.0)
		"demilitarise": limits[loser] = w.game_time + 600.0
		"sanctions":
			w.power_ready[loser] = maxf(float(w.power_ready.get(loser, 0.0)), w.game_time + 300.0)   # (they do not come straight back)
			w.power_effects = w.power_effects.filter(func(e): return not (int(e.get("by", -1)) == loser and int(e.get("nation", -1)) == winner))
		"prisoners": if w.soldiers != null: w.soldiers.exchange(winner, loser)
		"pact":
			w.diplomacy.set_flag(w.diplomacy.pact, winner, loser, true)
		"regime":
			if w.get("politics") != null: w.politics._new_government(loser)
			if loser > 0: preload("res://scripts/regime_change.gd").install(w.espionage, loser, winner)
		"return":
			for b in w.towns.halls(winner):
				if w.towns.occupied(b) and int(w.towns.of(b).founder) == loser: w.towns.capture_town(b, loser, true)

## The loser's border province nearest the winner changes hands.
func cede_province(from: int, to: int) -> String:
	if w.get("towns") == null: return ""
	var home = null
	for b in w.buildings:
		if b.owner == to and b.key == "hq" and not b.dead: home = b.root.position
	var best := {}
	for p in w.towns.provinces:
		if w.towns.holder(p) != from: continue
		if w.buildings.any(func(b): return b.owner == from and b.key == "hq" and not b.dead and w.towns.province_at(b.root.position) == p): continue
		if best.is_empty() or home == null or p.at.distance_to(home) < best.at.distance_to(home): best = p
	if best.is_empty():
		_pay(from, to, 500.0)
		return ""
	var t: Node = w.territory
	for b in w.towns.halls(from):
		if w.towns.province_at(b.root.position) == best: w.towns.capture_town(b, to, true)
	for i in best.cells:
		if t.owner_of[i] == from:
			t.owner_of[i] = to
			t.control[i] = 45.0
	for b in w.buildings.duplicate():
		if b.owner == from and not b.dead and t.owner_of[t.cell_of(b.root.position)] == to and b.key != "hq": w.towns.hand_over(b, to)
	t._dirty = true
	w.logistics.dirty = true
	w.hud.notice("%s passes from %s to %s." % [best.name, "you" if from == 0 else w.diplomacy.name_of(from), "you" if to == 0 else w.diplomacy.name_of(to)], best.at)
	return best.name

# ---------------------------------------------------------------- war and its score

func _war(a: int, b: int) -> Dictionary:
	var k := key(a, b)
	if not record.has(k): record[k] = {"since": w.game_time, "aims": [], "lost": {str(a): 0.0, str(b): 0.0}, "towns": {str(a): 0, str(b): 0}}
	return record[k]

## Called by diplomacy.declare_war. War out of a clear sky is remembered.
func war_declared(a: int, b: int, reason: String) -> void:
	_war(a, b)
	if not enabled() or (w.modes != null and w.modes.active()): return
	var ok: bool = float(just.get("%d:%d" % [a, b], -1.0)) > w.game_time or reason.contains("ally") or reason.contains("coalition") or (w.disputes.cause(a, b) != "" if w.get("disputes") != null else w.diplomacy.rel(a, b) < -75.0) \
		or grudges.get(a, {}).get("against", -1) == b or red_lines.any(func(r): return int(r.by) == a and int(r.on) == b and r.get("crossed", false))
	if not ok:
		trust(a, -14.0, "war without warning on %s" % w.diplomacy.name_of(b) if a == 0 else "")
		if w.get("politics") != null: w.politics.please("citizens", -8.0, a)
	# Those who promised to stand by the victim are called.
	for g in guarantees.duplicate():
		if int(g.of) != b or int(g.by) == a: continue
		if int(g.by) == 0:
			w.hud.choose("YOUR GUARANTEE", "%s has attacked %s, whose safety you guaranteed." % [w.diplomacy.name_of(a), w.diplomacy.name_of(b)], [
				["Honour it", "good", func():
					guarantees.erase(g)
					just["0:%d" % a] = w.game_time + 30.0
					trust(0, 14.0, "a guarantee honoured")
					w.diplomacy.declare_war(0, a, "You go to war for %s as its ally." % w.diplomacy.name_of(b)), "War with %s" % w.diplomacy.name_of(a)],
				["Look away", "bad", func():
					guarantees.erase(g)
					trust(0, -22.0, "a guarantee broken"), "Credibility -22"]])
		elif not w.diplomacy.at_war(int(g.by), a):   # a rival's word (ai_statecraft.gd)
			guarantees.erase(g)
			var by := int(g.by)
			if load("res://scripts/ai_statecraft.gd").keeps_word(w, by, a):
				just["%d:%d" % [by, a]] = w.game_time + 30.0
				trust(by, 14.0, "")
				w.diplomacy.declare_war(by, a, "%s keeps its word to %s and goes to war with you as its ally." % [w.diplomacy.name_of(by), w.diplomacy.name_of(b)] if a == 0 else "")
			else:
				trust(by, -22.0, "")
				if 0 in [a, b]: w.hud.notice("%s guaranteed %s, and looks away." % [w.diplomacy.name_of(by), "your safety" if b == 0 else w.diplomacy.name_of(b)])
	for r in red_lines:
		if int(r.on) == a and r.kind == "war" and int(r.by) != a: _cross(r)

## A unit or a town lost counts for the other side (world.kill, towns.capture_town).
func lost(u: Dictionary) -> void:
	for foe in w.diplomacy.enemies_of(int(u.owner)):
		var r := _war(int(u.owner), foe)
		r.lost[str(u.owner)] = float(r.lost.get(str(u.owner), 0.0)) + (1.0 if u.get("vehicle", false) else 0.5)

func town_taken(town: Dictionary, from: int, by: int, _freed: bool) -> void:
	var r := _war(from, by)
	r.towns[str(by)] = int(r.towns.get(str(by), 0)) + (3 if town.key == "hq" else 1)
	r.towns[str(from)] = int(r.towns.get(str(from), 0)) - (3 if town.key == "hq" else 1)

## -100..100: how the war stands for `a` against `b`.
func score(a: int, b: int) -> float:
	var r := _war(a, b)
	var s := float(int(r.towns.get(str(a), 0))) * 14.0
	s += clampf((float(r.lost.get(str(b), 0.0)) - float(r.lost.get(str(a), 0.0))) * 1.2, -30.0, 30.0)
	var pa := float(w.diplomacy.army_strength(a))
	var pb := float(w.diplomacy.army_strength(b))
	s += clampf((pa - pb) / maxf(pa + pb, 1.0) * 25.0, -25.0, 25.0)
	if w.support != null: s += (w.support.value(a) - w.support.value(b)) * 0.15
	if w.get("divisions") != null:
		for d in w.divisions.all:
			if d.cut and d.owner in [a, b]: s += 5.0 if d.owner == b else -5.0
	if w.get("reach") != null: s += w.reach.weight(a, b) - w.reach.weight(b, a)
	return clampf(s, -100.0, 100.0)

func price(terms: Array) -> float:
	var sum := 0.0
	for k in terms:
		if k == "towns": sum += TERMS.towns[1] * maxi(1, w.towns.halls(0).filter(func(b): return w.towns.occupied(b)).size() if w.get("towns") != null else 1)
		else: sum += float(TERMS[k][1])
	return sum

func peace_chance(other: int, terms: Array) -> float:
	var s := score(0, other)
	var tired: float = (55.0 - w.support.value(other)) * 0.004 if w.support != null else 0.0
	return clampf(0.45 + (s - price(terms)) / 45.0 + tired + (credibility_of(0) - 50.0) / 250.0 - w.diplomacy.aggression_of(other) * 0.15, 0.0, 0.97)

func offer(other: int, terms: Array) -> String:
	if not w.diplomacy.at_war(0, other): return "You are not at war with %s." % w.diplomacy.name_of(other)
	if w.modes != null and w.modes.active(): return "There is no separate peace in this match."
	var last: float = float(_war(0, other).get("asked", -999.0))
	if last + 40.0 > w.game_time: return "Their delegation is still reading your last offer: %d seconds." % ceili(last + 40.0 - w.game_time)
	_war(0, other).asked = w.game_time
	if randf() > peace_chance(other, terms): return "%s will not sign that." % w.diplomacy.name_of(other)
	conclude(0, other, terms)
	return "%s signs. The war is over." % w.diplomacy.name_of(other)

func conclude(winner: int, loser: int, terms: Array) -> void:
	var weight := price(terms) if winner == 0 else terms.size() * 14.0
	w.diplomacy.make_peace(winner, loser)
	for k in terms:
		if k == "towns":
			for b in w.towns.halls(winner):
				if w.towns.occupied(b) and int(w.towns.of(b).founder) == loser:
					w.towns.of(b).resistance = maxf(0.0, float(w.towns.of(b).resistance) - 20.0)
					w.towns.of(b).compliance = minf(100.0, float(w.towns.of(b).compliance) + 15.0)
		else: _grant(k, winner, loser)
	record.erase(key(winner, loser))
	if weight > 45.0:
		grudges[loser] = {"against": winner, "until": w.game_time + 1200.0}
		w.diplomacy.set_score(winner, loser, -70.0)
		if winner == 0: w.hud.notice("A humiliating peace: %s will not forget it." % w.diplomacy.name_of(loser))
	if w.get("politics") != null:
		w.politics.peace_made(winner, weight)
		w.politics.peace_made(loser, -weight)

## A rival that is winning, or that has had enough, names its terms.
func rival_terms(other: int) -> bool:
	if not w.diplomacy.at_war(0, other): return false
	var s := score(other, 0)
	var terms: Array = []
	if s > 45.0: terms = ["reparations", "province"]
	elif s > 20.0: terms = ["reparations"]
	elif s < -25.0: terms = []
	else: return false
	var name: String = w.diplomacy.name_of(other)
	var words := "an end to the war, and nothing more" if terms.is_empty() else ", ".join(PackedStringArray(terms.map(func(k): return str(TERMS[k][0]).to_lower())))
	w.hud.choose("PEACE TERMS FROM %s" % name, "%s offers peace. Its terms: %s." % [name, words], [
		["Sign", "good", func():
			if w.diplomacy.at_war(0, other): conclude(other, 0, terms), "The war ends now"],
		["Fight on", "bad", func(): pass, "Nothing changes"]])
	return true

# ---------------------------------------------------------------- promises in public

func guarantee(id: int, by := 0) -> String:
	if guarantees.any(func(g): return int(g.by) == by and int(g.of) == id): return "You have already guaranteed %s." % w.diplomacy.name_of(id)
	if w.diplomacy.at_war(by, id): return "You are at war with %s." % w.diplomacy.name_of(id)
	if not _spend(by, TOOLS.guarantee): return "A guarantee costs %d influence." % int(TOOLS.guarantee)
	guarantees.append({"by": by, "of": id, "until": w.game_time + 900.0})
	w.diplomacy.change(by, id, 14.0)
	if by > 0: w.hud.notice("%s guarantees %s for fifteen minutes: whoever attacks %s may have to fight both." % [w.diplomacy.name_of(by), "your safety" if id == 0 else w.diplomacy.name_of(id), "you" if id == 0 else "it"])
	return "You guarantee %s for fifteen minutes. If it is attacked, the world will look at you." % w.diplomacy.name_of(id)

## kind "war": it must not attack anybody; "border": its troops must not enter your land.
func draw_line(on: int, kind: String, by := 0) -> String:
	if red_lines.any(func(r): return int(r.by) == by and int(r.on) == on and r.kind == kind): return "That line is drawn."
	if not _spend(by, TOOLS.red_line): return "A public warning costs %d influence." % int(TOOLS.red_line)
	if by > 0 and on == 0: w.hud.notice("%s warns you in public: no new wars for fifteen minutes. If you start one, expect sanctions or worse." % w.diplomacy.name_of(by))
	red_lines.append({"by": by, "on": on, "kind": kind, "until": w.game_time + 900.0, "crossed": false})
	return "You warn %s in public: %s. If it is crossed and you do nothing, your word is worth less." % [w.diplomacy.name_of(on), "no new wars" if kind == "war" else "keep your troops off our land"]

func _lines(now: float) -> void:
	for r in red_lines.duplicate():
		if r.get("crossed", false):
			var by := int(r.by)
			if w.hostile(by, int(r.on)) or (involves(int(r.on)) if by == 0 else sanctioning(int(r.on), "sanction", by)):
				red_lines.erase(r)
				trust(by, 9.0, "you did what you said")
			elif now > float(r.deadline):
				red_lines.erase(r)
				trust(int(r.by), -15.0, "a red line crossed, and you did nothing")
			continue
		if r.kind == "border" and w.units.any(func(u): return not u.dead and u.owner == int(r.on) and u.dmg > 0.0 and not u.get("fly", false) and w.territory.owner_of[w.territory.cell_of(u.node.position)] == int(r.by)): _cross(r)

func _cross(r: Dictionary) -> void:
	if r.get("crossed", false): return
	r.crossed = true
	r.deadline = w.game_time + 75.0
	r.until = maxf(float(r.until), w.game_time + 90.0)
	if int(r.by) == 0: w.hud.notice("RED LINE CROSSED by %s. Answer within 75 seconds, by a crisis or by force, or your word means nothing." % w.diplomacy.name_of(int(r.on)))
	elif int(r.on) == 0: w.hud.notice("You crossed the line %s drew. It has to answer, or lose face." % w.diplomacy.name_of(int(r.by)))

## Whether `id` thinks twice before attacking `other`: a believed guarantee or a red line (diplomacy.ai_wants_war).
func deters(id: int, other: int) -> bool:
	if not enabled(): return false
	for g in guarantees:
		if int(g.of) == other and int(g.by) != id and credibility_of(int(g.by)) > 45.0: return true
	for r in red_lines:
		if int(r.on) == id and r.kind == "war" and credibility_of(int(r.by)) > 55.0: return true
	return false

func army_cap(id: int) -> float:
	return 0.55 if limits.has(id) else 1.0

# ---------------------------------------------------------------- pressure without war

const Policies := preload("res://scripts/national_policies.gd")
## Sanctions and export controls stand until you lift them (national_policies.gd): the same order lifts them.
func sanctioning(id: int, tool := "sanction", by := 0) -> bool:
	return Policies.on(w, tool, by, id)

func sanction(id: int, by := 0) -> String:
	if sanctioning(id, "sanction", by): return Policies.lift(w, "sanction", by, id)
	if w.diplomacy.allied(by, id): return "Not on an ally."
	if not _spend(by, TOOLS.sanction): return "Sanctions cost %d influence." % int(TOOLS.sanction)
	w.power_effects.append({"kind": "income", "nation": id, "by": by, "value": 0.85, "until": w.game_time + 240.0})
	Policies.adopt(w, "sanction", "Sanctions", by, id, w.power_effects.size() - 1)
	w.diplomacy.change(by, id, -14.0)
	if id == 0: w.hud.notice("%s puts you under sanctions: income -15%% until it lifts them. Peace, better relations or a crisis can end them." % w.diplomacy.name_of(by))
	return "Sanctions on %s: its income falls 15%% until you lift them." % w.diplomacy.name_of(id)

func embargo(id: int, by := 0) -> String:
	if sanctioning(id, "embargo", by): return Policies.lift(w, "embargo", by, id)
	if w.diplomacy.allied(by, id): return "Not on an ally."
	if not _spend(by, TOOLS.embargo): return "Export controls cost %d influence." % int(TOOLS.embargo)
	var ready: bool = Policies.prepared(w, id)
	w.power_effects.append({"kind": "production", "nation": id, "by": by, "value": 0.0, "until": w.game_time + 75.0})
	Policies.adopt(w, "embargo", "Export controls", by, id, w.power_effects.size() - 1)
	w.diplomacy.change(by, id, -16.0)
	if id == 0: w.hud.notice("%s stops selling parts to you: your arms factories %s 25%% slower until it lifts its export controls." % [w.diplomacy.name_of(by), "were ready for it, and only work" if ready else "stand for 75 seconds, then work"])
	if ready: return "%s was ready for it: its arms factories only work 25%% slower until you lift the controls." % w.diplomacy.name_of(id)
	return "%s's arms factories wait 75 seconds for your parts, then work 25%% slower until you lift the controls." % w.diplomacy.name_of(id)

const LOAN := 600.0
func lend(id: int) -> String:
	if loans.any(func(l): return int(l.to) == id): return "%s owes you already." % w.diplomacy.name_of(id)
	if not w.economy.pay({"money": LOAN}): return "A loan worth having is $%d." % int(LOAN)
	if _nation(id) != null: _nation(id).money += LOAN
	loans.append({"to": id, "due": LOAN * 1.25, "at": w.game_time + 420.0})
	w.diplomacy.change(0, id, 16.0)
	influence[0] = minf(100.0, float(influence[0]) + 8.0)
	return "%s borrows $%d. It owes you $%d in seven minutes, and a hearing." % [w.diplomacy.name_of(id), int(LOAN), int(LOAN * 1.25)]

func _loans(now: float) -> void:
	for l in loans.duplicate():
		if w.diplomacy.defeated(int(l.to)):
			loans.erase(l)
			continue
		if now < float(l.at): continue
		loans.erase(l)
		var n = _nation(int(l.to))
		if n != null and n.money >= float(l.due):
			n.money -= float(l.due)
			w.economy.refund({"money": float(l.due)})
			w.hud.notice("%s repays its loan: $%d." % [w.diplomacy.name_of(int(l.to)), int(l.due)])
		else:
			w.diplomacy.change(0, int(l.to), 10.0)
			influence[0] = minf(100.0, float(influence[0]) + 14.0)
			w.hud.notice("%s cannot repay. It will remember who was patient: influence +14." % w.diplomacy.name_of(int(l.to)))

## Money and weapons for somebody else's war.
func arm(id: int) -> String:
	var foes: Array = w.diplomacy.enemies_of(id).filter(func(i): return i != 0)
	if foes.is_empty(): return "%s is not fighting anyone but you." % w.diplomacy.name_of(id)
	if float(influence[0]) < float(TOOLS.arm): return "It costs %d influence and $350." % int(TOOLS.arm)
	if not w.economy.pay({"money": 350.0}): return "Weapons for a friend's war cost $350."
	_spend(0, TOOLS.arm)
	if _nation(id) != null: _nation(id).money += 700.0
	w.diplomacy.change(0, id, 12.0)
	for f in foes: w.diplomacy.change(0, f, -9.0)
	return "Your weapons reach %s. %s notices." % [w.diplomacy.name_of(id), w.diplomacy.name_of(foes[0])]

# ---------------------------------------------------------------- the rivals

## A rival that wants war and trusts its strength asks first.
func _rival_demand() -> void:
	if w.MatchSetup.passive(w.match_config) or w.ai == null: return
	var d: Node = w.diplomacy
	for id in range(1, d.n):
		if d.at_war(0, id) and randf() < 0.5 and rival_terms(id): return
	if w.get("disputes") != null: return   # demands come out of a quarrel (disputes.gd)
	var able: Array = range(1, d.n).filter(func(i): return not d.defeated(i) and not d.at_war(0, i) and not d.allied(0, i) and not d.nap[0][i] and d.rel(0, i) < -10.0 and not deters(i, 0) and (w.support == null or w.support.value(i) > 40.0))
	if able.is_empty(): return
	var id: int = able[randi() % able.size()]
	if d.army_strength(id) < d.army_strength(0) * 0.6: return
	_open(id, 0, [["reparations", "province", "demilitarise"][randi() % 3]])
	if randf() < 0.6: crisis.edge.from = 12.0

func capture() -> Dictionary:
	return {"credibility": credibility, "influence": influence, "crisis": crisis, "record": record, "guarantees": guarantees, "red_lines": red_lines, "limits": limits,
		"grudges": grudges, "loans": loans, "next_ai": next_ai}.duplicate(true)

func restore(data: Dictionary) -> void:
	for id in range(w.map.nations.size()):
		credibility[id] = float(data.get("credibility", {}).get(str(id), 50.0))
		influence[id] = float(data.get("influence", {}).get(str(id), 25.0))
	crisis = data.get("crisis", {}).duplicate(true)
	for k in ["from", "to"]:
		if crisis.has(k): crisis[k] = int(crisis[k])
	if not crisis.is_empty() and crisis.stage in ["locked", "decide"]: crisis.until = maxf(float(crisis.until), w.game_time + 5.0)
	record = data.get("record", {}).duplicate(true)
	guarantees = data.get("guarantees", []).duplicate(true)
	red_lines = data.get("red_lines", []).duplicate(true)
	loans = data.get("loans", []).duplicate(true)
	next_ai = float(data.get("next_ai", 420.0))
	limits.clear()
	grudges.clear()
	for k in data.get("limits", {}): limits[int(k)] = float(data.limits[k])
	for k in data.get("grudges", {}): grudges[int(k)] = {"against": int(data.grudges[k].against), "until": float(data.grudges[k].until)}

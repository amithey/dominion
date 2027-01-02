extends RefCounted
## Blocs of nations (native/GEOPOLITICS-2027-01-01.md).
##
## Two kinds. A defence pact: its members are allies, whoever attacks one is asked to account for it by all, and a bloc that is
## strong and of one mind is not attacked. A trade community: its members trade freely, and every member is paid for every other.
## Nations join by a vote of all members, and every member has one vote and its own reasons. A bloc has a cohesion (0-100): it
## falls when members quarrel or look away from a member under attack, and grows with friendship, exercises and common decisions.
## Twice in three seasons or so it meets and decides one thing together (`AGENDA`); a member that is outvoted goes along.
##
## Rivals found blocs for the reasons states do: the strength of somebody they fear, or trade among friends.

const Doctrine := preload("res://scripts/national_doctrine.gd")
const STEP := 2.0
const TURN := 10.0
const FIRST := 420.0             # no blocs in the opening minutes
const SUMMIT := 480.0
const FOUND_COST := 20.0         # influence
const PERSUADE_COST := 10.0
const WARMS := 10.0              # relations, for one talk before a vote
const ASK_AGAIN := 90.0
const SHARE := 12.0              # dollars every ten seconds to each member, for each other member, at a cohesion of 60
const ANSWER := 75.0             # seconds you have to answer a call
const KINDS := {
	"defence": {"name": "Defence pact", "one": "a defence pact", "needs": 25.0, "words": "An attack on one is an attack on all. Members are allies: their land is open to you and yours to them. A bloc that stands together is seldom attacked."},
	"trade": {"name": "Trade community", "one": "a trade community", "needs": 10.0, "words": "Members trade freely. Each is paid for every other member, more when the community stands together."},
}
## key -> [what is decided, what it does, how each policy leans to it]
const AGENDA := {
	"defence": {
		"exercise": ["A great exercise", "All armies train together: cohesion +12, every member's ground units gain experience, and nobody starts a war with a member for five minutes.", {"guardian": 2.0, "fortress": 2.0, "claimant": 1.6}],
		"warn": ["A joint warning to %s", "All members stand behind it: for eight minutes %s will not go to war with a member. It will not forget it.", {"guardian": 1.5, "fortress": 1.8, "claimant": 1.2, "nonaligned": 0.6}],
		"fund": ["A common fund", "Every member pays $300, and the weakest army gets all of it. Cohesion +8.", {"trader": 1.6, "rebuilding": 2.0, "nonaligned": 1.5}]},
	"trade": {
		"market": ["A common market", "Borders open wide: trade inside pays half as much again until the next meeting.", {"trader": 2.2, "nonaligned": 1.6, "guardian": 1.2}],
		"science": ["Common laboratories", "Universities work together: research points for you, and every member's science moves forward.", {"trader": 1.5, "guardian": 1.3, "fortress": 1.4, "claimant": 1.4}],
		"fund": ["A development fund", "Every member pays $300, and the poorest gets all of it. Its economy grows for good. Cohesion +8.", {"rebuilding": 2.4, "nonaligned": 1.5, "claimant": 1.0}]},
}

var w: Node
var list: Array = []       # {id, kind, name, lead, members, since, cohesion, made, policy, meets}
var started := {}          # "a:b" -> game time a began a war of its own against b
var calls: Array = []      # {bloc, for, on, until}: an attack on a fellow member that waits for your answer
var warned := {}           # nation -> {until, by: bloc id}
var calm_until := {}       # bloc id -> game time until which nobody begins a war with a member
var asked := {}            # bloc id -> game time of your last application
var history: Array = []    # [game time, words]
var meeting := {}          # the meeting that waits for your vote: {bloc, until, against}
var _id := 1
var _t := 0.0
var _turn := 0.0
var _think := 60.0

func _init(world: Node) -> void:
	w = world

func enabled() -> bool:
	return w.disputes != null and w.disputes.enabled() and w.standoffs != null

func _alive(id: int) -> bool:
	return id == 0 or not w.diplomacy.defeated(id)

func _name(id: int) -> String:
	return "You" if id == 0 else str(w.diplomacy.name_of(id))

func _names(ids: Array) -> String:
	return ", ".join(PackedStringArray(ids.map(func(i): return "you" if i == 0 else str(w.diplomacy.name_of(i)))))

func _log(text: String) -> void:
	history.append([int(w.game_time), text])
	if history.size() > 40: history.pop_front()

# ---------------------------------------------------------------- who is in what

func by_id(id: int) -> Dictionary:
	for b in list:
		if int(b.id) == id: return b
	return {}

func of(nation: int, kind: String) -> Dictionary:
	for b in list:
		if b.kind == kind and nation in b.members: return b
	return {}

func together(a: int, b: int, kind: String) -> bool:
	var bloc := of(a, kind)
	return not bloc.is_empty() and b in bloc.members

## No bloc holds the whole world: three in five nations at most, and two at least.
func most() -> int:
	return maxi(2, ceili(w.diplomacy.n * 0.6))

func title(nation: int, kind: String) -> String:
	var hall = w.ai.hq(nation)
	var city: String = w.towns.name_of(hall) if hall != null and w.towns != null else w.diplomacy.name_of(nation)
	var said := "%s %s" % [city, "Pact" if kind == "defence" else "Community"]
	return said if not list.any(func(b): return b.name == said) else "New " + said

# ---------------------------------------------------------------- joining and leaving

## Why member `m` would vote against `id`, or "" when it would vote for it.
func objection(bloc: Dictionary, m: int, id: int) -> String:
	var d: Node = w.diplomacy
	if d.at_war(m, id): return "at war with it"
	if bloc.kind == "defence" and d.Terms.across(w.match_config, m, id): return "stands on the other side"   # (the blocs chosen in New Game: start_terms.gd)
	if w.disputes.heat(m, id) >= w.disputes.TENSE: return "in a quarrel with it"
	if bloc.kind == "defence" and not d.enemies_of(id).is_empty(): return "will not be drawn into its war"
	if Doctrine.movement(w, id) and not d.allied(m, id): return "does not sign with an armed movement"
	var need: float = KINDS[bloc.kind].needs
	return "" if d.rel(m, id) >= need else "relations %+d, it takes %+d" % [int(d.rel(m, id)), int(need)]

## Members who would vote no: {member: why}. You vote for yourself.
func against(bloc: Dictionary, id: int) -> Dictionary:
	var out := {}
	for m in bloc.members:
		var why := objection(bloc, m, id)
		if why != "" and m != 0: out[m] = why
	return out

func join_blocked(bloc: Dictionary, id: int) -> String:
	if not enabled(): return "Not in this kind of match"
	if id in bloc.members: return "Already a member"
	if not of(id, bloc.kind).is_empty(): return "Already in the %s" % of(id, bloc.kind).name
	if bloc.members.size() >= most(): return "It takes no more members"
	if id == 0 and w.game_time < float(asked.get(int(bloc.id), -INF)) + ASK_AGAIN: return "They voted a moment ago"
	return ""

## You ask to be let in. Every member has to agree, as in life.
func apply(bloc: Dictionary) -> String:
	var why := join_blocked(bloc, 0)
	if why != "": return why + "."
	asked[int(bloc.id)] = w.game_time
	var no := against(bloc, 0)
	if not no.is_empty(): return "The %s votes no. %s: %s." % [bloc.name, _name(no.keys()[0]), no.values()[0]]
	_admit(bloc, 0)
	return "You are a member of the %s." % bloc.name

## A talk with one member before the vote.
func persuade(m: int) -> String:
	if not w.standoffs._spend(0, PERSUADE_COST): return "A talk costs %d influence." % int(PERSUADE_COST)
	w.diplomacy.change(0, m, WARMS)
	return "You make your case in %s. Relations %+d." % [_name(m), int(w.diplomacy.rel(0, m))]

func _admit(bloc: Dictionary, id: int) -> void:
	var grid: Array = w.diplomacy.alliance if bloc.kind == "defence" else w.diplomacy.pact
	for m in bloc.members:
		if not grid[m][id]:
			w.diplomacy.set_flag(grid, m, id, true)
			bloc.made[w.disputes.key(m, id)] = true
		w.diplomacy.change(m, id, 6.0)
	bloc.members.append(id)
	if bloc.members.size() > 2:
		_log("%s joins the %s" % [_name(id), bloc.name])
		w.hud.notice("World news: %s the %s." % ["you join" if id == 0 else _name(id) + " joins", bloc.name])
	w.diplomacy.changed.emit()

func leave(bloc: Dictionary, id: int, news := "") -> String:
	if not id in bloc.members: return ""
	bloc.members.erase(id)
	var grid: Array = w.diplomacy.alliance if bloc.kind == "defence" else w.diplomacy.pact
	for m in bloc.members:
		var k: String = w.disputes.key(m, id)
		if bloc.made.has(k):
			w.diplomacy.set_flag(grid, m, id, false)
			bloc.made.erase(k)
		if _alive(id): w.diplomacy.change(m, id, -8.0)
	if int(bloc.lead) == id and not bloc.members.is_empty(): bloc.lead = bloc.members[0]
	bloc.cohesion = maxf(0.0, float(bloc.cohesion) - 8.0)
	var text := news if news != "" else "%s the %s" % ["you leave" if id == 0 else _name(id) + " leaves", bloc.name]
	_log(text)
	w.hud.notice("World news: %s." % text)
	if bloc.members.size() < 2: _end(bloc)
	w.diplomacy.changed.emit()
	return ""

func _end(bloc: Dictionary) -> void:
	var grid: Array = w.diplomacy.alliance if bloc.kind == "defence" else w.diplomacy.pact
	for k in bloc.made: w.diplomacy.set_flag(grid, int(k.get_slice(":", 0)), int(k.get_slice(":", 1)), false)
	bloc.made.clear()
	list.erase(bloc)
	calls = calls.filter(func(c): return int(c.bloc) != int(bloc.id))
	if int(meeting.get("bloc", -1)) == int(bloc.id): meeting = {}
	_log("the %s is no more" % bloc.name)
	w.hud.notice("World news: the %s is no more." % bloc.name)

# ---------------------------------------------------------------- founding

## Who would found one with `by` now, the closest friend first.
func partners(by: int, kind: String) -> Array:
	var trial := {"kind": kind, "members": [by]}
	var out: Array = range(w.diplomacy.n).filter(func(i): return i != by and _alive(i) and of(i, kind).is_empty() and objection(trial, i, by) == "" and objection(trial, by, i) == "" and (i == 0 or by == 0 or not Doctrine.movement(w, i)))
	out.sort_custom(func(a, b): return w.diplomacy.rel(by, a) > w.diplomacy.rel(by, b))
	return out

func found_blocked(by: int, kind: String) -> String:
	if not enabled(): return "Not in this kind of match"
	if not of(by, kind).is_empty(): return "Already a member of the %s" % of(by, kind).name
	if list.filter(func(b): return b.kind == kind).size() >= 2: return "There are two already: join one"
	if partners(by, kind).is_empty(): return "Nobody is close enough: it takes relations of %+d" % int(KINDS[kind].needs)
	return "" if float(w.standoffs.influence[by]) >= FOUND_COST else "It costs %d influence" % int(FOUND_COST)

func found(by: int, kind: String, with := []) -> String:
	var why := found_blocked(by, kind)
	if why != "": return why + "."
	w.standoffs._spend(by, FOUND_COST)
	var company: Array = with if not with.is_empty() else partners(by, kind).slice(0, most() - 1)
	var bloc := {"id": _id, "kind": kind, "name": title(by, kind), "lead": by, "members": [by], "since": w.game_time, "cohesion": 60.0, "made": {}, "policy": "", "meets": w.game_time + SUMMIT * randf_range(0.35, 0.6)}
	_id += 1
	list.append(bloc)
	for id in company:
		if against(bloc, id).is_empty(): _admit(bloc, id)   # (they must bear each other too)
	if bloc.members.size() < 2:
		list.erase(bloc)
		return "They cannot agree with one another."
	_log("%s found the %s" % [_names(bloc.members), bloc.name])
	w.hud.notice("World news: %s found %s, the %s." % [_names(bloc.members), KINDS[kind].one, bloc.name])
	w.standoffs.trust(by, 3.0, "")
	return "The %s is founded: %s." % [bloc.name, _names(bloc.members)]

# ---------------------------------------------------------------- deterrence and war

## Whether `id` thinks twice before a war with `other`: what stands behind it (diplomacy.ai_wants_war).
func deters(id: int, other: int) -> bool:
	if not enabled() or Doctrine.movement(w, id): return false
	var bloc := of(other, "defence")
	if bloc.is_empty() or id in bloc.members: return false
	if float(calm_until.get(int(bloc.id), -1.0)) > w.game_time: return true
	var line: Dictionary = warned.get(id, {})
	if not line.is_empty() and float(line.until) > w.game_time and int(line.by) == int(bloc.id): return true
	var behind: float = w.diplomacy.army_strength(other)
	for m in bloc.members:
		if m != other: behind += w.diplomacy.army_strength(m) * 0.9 * float(bloc.cohesion) / 100.0
	return behind * 1.25 > w.diplomacy.army_strength(id)

## A war has begun (diplomacy.declare_war). A member was attacked: the others are called.
func war_declared(a: int, b: int, joined: bool) -> void:
	if not enabled(): return
	for kind in KINDS:
		var both := of(a, kind)
		if not both.is_empty() and b in both.members: leave(both, a, "the %s throws out %s for attacking a member" % [both.name, "you" if a == 0 else _name(a)])
	if joined: return
	var answered: bool = float(started.get("%d:%d" % [b, a], -INF)) > w.game_time - 180.0
	started["%d:%d" % [a, b]] = w.game_time
	if answered or range(w.diplomacy.n).any(func(i): return float(started.get("%d:%d" % [b, i], -INF)) > w.game_time - 180.0): return   # (whoever began it himself calls nobody)
	var bloc := of(b, "defence")
	if bloc.is_empty() or a in bloc.members: return
	for m in bloc.members.duplicate():
		if m == b or m == a or w.diplomacy.at_war(m, a) or not _alive(m): continue
		if m == 0: _call(bloc, b, a)
		elif keeps(bloc, m, a): _answer(bloc, m, b, a)
		else: _look_away(bloc, m, b)

## Whether member `m` comes when it is called against `a`.
func keeps(bloc: Dictionary, m: int, a: int) -> bool:
	var strong: bool = w.diplomacy.army_strength(m) > w.diplomacy.army_strength(a) * 0.5
	var busy: bool = not w.diplomacy.enemies_of(m).is_empty()
	return randf() < clampf(0.30 + float(bloc.cohesion) / 200.0 + (w.standoffs.credibility_of(m) - 50.0) / 250.0 + (0.12 if strong else -0.15) - (0.25 if busy else 0.0), 0.1, 0.95)

func _answer(bloc: Dictionary, m: int, b: int, a: int) -> void:
	w.standoffs.just["%d:%d" % [m, a]] = w.game_time + 30.0
	bloc.cohesion = minf(100.0, float(bloc.cohesion) + 4.0)
	w.standoffs.trust(m, 8.0, "you stood by the %s" % bloc.name)
	w.diplomacy.change(m, b, 10.0)
	var who := "You join" if m == 0 else _name(m) + " joins"
	w.diplomacy.declare_war(m, a, "%s the war as an ally of %s: the %s keeps its word." % [who, "yours" if b == 0 else _name(b), bloc.name])
	if 0 not in [m, a]: w.hud.notice("World news: %s goes to war with %s for the %s." % [_name(m), _name(a), bloc.name])

func _look_away(bloc: Dictionary, m: int, b: int) -> void:
	bloc.cohesion = maxf(0.0, float(bloc.cohesion) - 14.0)
	w.standoffs.trust(m, -10.0, "you looked away when the %s called" % bloc.name)
	w.diplomacy.change(m, b, -12.0)
	if m != 0: w.hud.notice("%s%s stays out of the war, whatever the %s says." % ["" if b == 0 else "World news: ", _name(m), bloc.name])

func _call(bloc: Dictionary, b: int, a: int) -> void:
	var call := {"bloc": int(bloc.id), "for": b, "on": a, "until": w.game_time + ANSWER}
	calls.append(call)
	w.hud.choose("THE %s CALLS" % str(bloc.name).to_upper(), "%s has attacked %s, a member of the %s like you. An attack on one is an attack on all." % [_name(a), _name(b), bloc.name], [
		["Go to war for it", "good", func(): answer(call, "war"), "War with %s. Your word is worth more." % _name(a)],
		["Send money and weapons", "", func(): answer(call, "help"), "$600. They understand, more or less."],
		["Stay out", "bad", func(): answer(call, "no"), "Credibility -10, and the bloc is weaker for it"]])

func answer(call: Dictionary, how: String) -> void:
	if not call in calls: return
	calls.erase(call)
	var bloc := by_id(int(call.bloc))
	if bloc.is_empty() or not w.diplomacy.at_war(int(call.for), int(call.on)): return
	if how == "help" and w.economy.pay({"money": 600.0}):
		w.market.ai_nation(int(call.for)).money += 900.0
		w.diplomacy.change(0, int(call.for), 4.0)
		w.diplomacy.change(0, int(call.on), -12.0)
		w.hud.notice("Your money and weapons go to %s. The %s takes note." % [_name(int(call.for)), bloc.name])
	elif how == "war": _answer(bloc, 0, int(call.for), int(call.on))
	else: _look_away(bloc, 0, int(call.for))

# ---------------------------------------------------------------- time

func update(delta: float) -> void:
	if not enabled() or w.match_stopped(): return
	_t += delta
	if _t < STEP: return
	var dt := _t
	_t = 0.0
	step(dt)

func step(dt: float) -> void:
	for call in calls.duplicate():
		if w.game_time > float(call.until): answer(call, "no")
	if not meeting.is_empty() and w.game_time > float(meeting.until): vote("")
	_turn += dt
	if _turn < TURN: return
	_turn = 0.0
	for bloc in list.duplicate(): _live(bloc)
	_think -= TURN * maxf(float(w.diplomacy.speed), 0.1)
	if _think <= 0.0:
		_think = randf_range(45.0, 90.0)
		if w.game_time * maxf(float(w.diplomacy.speed), 0.1) > FIRST: _rivals()

func _live(bloc: Dictionary) -> void:
	for m in bloc.members.duplicate():
		if not _alive(m): leave(bloc, m, "%s has fallen, and with it its seat in the %s" % [_name(m), bloc.name])
	if not bloc in list: return
	var sum := 0.0
	var pairs := 0
	var quarrel := 0
	for i in range(bloc.members.size()):
		for j in range(i):
			var a: int = bloc.members[i]
			var b: int = bloc.members[j]
			sum += w.diplomacy.rel(a, b)
			pairs += 1
			if w.disputes.heat(a, b) >= w.disputes.DISPUTE: quarrel += 1
	var goal := clampf(48.0 + sum / maxf(pairs, 1.0) * 0.45 - 16.0 * quarrel, 0.0, 95.0)
	bloc.cohesion = move_toward(float(bloc.cohesion), goal, 0.5)
	if bloc.kind == "trade":
		for m in bloc.members:
			if m == 0: w.economy.refund({"money": pays(bloc)})
			else: w.market.ai_nation(m).money += pays(bloc)
	for m in bloc.members.duplicate():
		if m == 0: continue
		var others: Array = bloc.members.filter(func(i): return i != m)
		var mean := 0.0
		for o in others: mean += w.diplomacy.rel(m, o) / others.size()
		if mean < -15.0 or float(bloc.cohesion) < 12.0:
			leave(bloc, m)
			return
	if w.game_time >= float(bloc.meets) and (meeting.is_empty() or not 0 in bloc.members):
		if bloc.members.any(func(m): return not w.diplomacy.enemies_of(m).is_empty()) and bloc.kind == "trade": bloc.meets = w.game_time + 60.0
		else: _meet(bloc)

## What a trade community pays each member every ten seconds.
func pays(bloc: Dictionary) -> float:
	return SHARE * (bloc.members.size() - 1) * float(bloc.cohesion) / 60.0 * (1.5 if bloc.policy == "market" else 1.0)

## What you are paid by it, a second (budget.gd).
func income(nation: int) -> float:
	var bloc := of(nation, "trade")
	return 0.0 if bloc.is_empty() or not enabled() else pays(bloc) / TURN

# ---------------------------------------------------------------- meetings

## The outsider members worry about most: -1 when nobody does.
func worry(bloc: Dictionary) -> int:
	var worst := -1
	var most_heat := 0.0
	for o in range(w.diplomacy.n):
		if o in bloc.members or not _alive(o) or bloc.members.any(func(m): return w.diplomacy.at_war(m, o)): continue
		var h := 0.0
		for m in bloc.members: h = maxf(h, w.disputes.heat(m, o) + maxf(0.0, -w.diplomacy.rel(m, o)) * 0.2)
		if h > most_heat:
			most_heat = h
			worst = o
	return worst if most_heat >= w.disputes.DISPUTE else -1

func choices(bloc: Dictionary) -> Array:
	return AGENDA[bloc.kind].keys().filter(func(k): return k != "warn" or worry(bloc) >= 0)

func words(bloc: Dictionary, key: String, which := 0) -> String:
	var text: String = AGENDA[bloc.kind][key][which]
	return text % ("you" if worry(bloc) == 0 else _name(worry(bloc))) if text.contains("%s") else text

func _leaning(bloc: Dictionary, m: int, key: String) -> float:
	var policy: String = Doctrine._row(w, m)[0]
	var v: float = float(AGENDA[bloc.kind][key][2].get(policy, 0.8))
	if key == "warn": v += w.disputes.heat(m, worry(bloc)) / 50.0
	if key == "fund" and w.market.ai_nation(m).money < 800.0: v += 0.5
	return v

func _meet(bloc: Dictionary) -> void:
	bloc.meets = w.game_time + SUMMIT * randf_range(0.85, 1.15)
	if not 0 in bloc.members:
		_decide(bloc, "", false)
		return
	meeting = {"bloc": int(bloc.id), "until": w.game_time + 90.0, "choices": choices(bloc)}
	w.hud.notice("The %s meets. Your vote is wanted within 90 seconds (Diplomacy, Blocs)." % bloc.name)

## Your vote; "" when you gave none.
func vote(key: String) -> String:
	if meeting.is_empty(): return "No meeting waits for you."
	var bloc := by_id(int(meeting.bloc))
	var open: Array = meeting.choices
	meeting = {}
	if bloc.is_empty(): return ""
	return _decide(bloc, key if key in open else "", true)

func _decide(bloc: Dictionary, mine: String, yours: bool) -> String:
	var open := choices(bloc)
	var votes := {}
	for k in open: votes[k] = 0.0
	if open.has(mine): votes[mine] += 1.0 + w.standoffs.credibility_of(0) / 200.0   # (a word that is believed weighs more)
	for m in bloc.members:
		if m == 0: continue
		var best := ""
		var top := -1.0
		for k in open:
			var v: float = _leaning(bloc, m, k) * randf_range(0.7, 1.3) + (w.diplomacy.rel(0, m) / 120.0 if yours and k == mine else 0.0)
			if v > top:
				top = v
				best = k
		votes[best] += 1.0
	open.sort_custom(func(a, b): return votes[a] > votes[b])
	var key: String = open[0]
	var what := words(bloc, key)
	_carry_out(bloc, key)
	_log("the %s decides: %s" % [bloc.name, what.to_lower() if key != "warn" else what.left(1).to_lower() + what.substr(1)])
	var text := "the %s decides: %s%s." % [bloc.name, what.left(1).to_lower() + what.substr(1), ", as you wanted" if yours and key == mine else (", against your vote" if yours and mine != "" else "")]
	w.hud.notice(("World news: " if not yours else "") + (text if not yours else text.left(1).to_upper() + text.substr(1)))
	w.diplomacy.changed.emit()
	return ""

func _carry_out(bloc: Dictionary, key: String) -> void:
	bloc.policy = key
	match key:
		"exercise":
			bloc.cohesion = minf(100.0, float(bloc.cohesion) + 12.0)
			calm_until[int(bloc.id)] = w.game_time + 300.0
			for u in w.units:
				if not u.dead and int(u.owner) in bloc.members and u.dmg > 0.0 and not u.get("fly", false) and not u.get("naval", false): w.Vet.add(w, u, float(u.max_hp) * 0.25)
			for i in range(bloc.members.size()):
				for j in range(i): w.diplomacy.change(bloc.members[i], bloc.members[j], 5.0)
		"warn":
			var on := worry(bloc)
			if on < 0: return
			warned[on] = {"until": w.game_time + 480.0, "by": int(bloc.id)}
			for m in bloc.members: w.diplomacy.change(m, on, -8.0)
			if on == 0: w.hud.notice("The %s warns you: whoever attacks one member faces all of them." % bloc.name)
		"fund":
			var last := -1
			for m in bloc.members:
				if last < 0 or _means(bloc, m) < _means(bloc, last): last = m
			var pot := 0.0
			for m in bloc.members:
				if m == last: continue
				var part := minf(300.0, float(w.economy.res.money) if m == 0 else float(w.market.ai_nation(m).money))
				if m == 0: w.economy.pay({"money": part})
				else: w.market.ai_nation(m).money -= part
				pot += part
				w.diplomacy.change(m, last, 6.0)
			if last == 0: w.economy.refund({"money": pot})
			else:
				w.market.ai_nation(last).money += pot
				if bloc.kind == "trade": w.disputes.growth[last] = minf(0.3, w.disputes.income_bonus(last) + 0.03)
			bloc.cohesion = minf(100.0, float(bloc.cohesion) + 8.0)
			if 0 in bloc.members: w.hud.notice("The fund of the %s, $%d, goes to %s." % [bloc.name, int(pot), "you" if last == 0 else _name(last)])
		"science":
			bloc.cohesion = minf(100.0, float(bloc.cohesion) + 4.0)
			for m in bloc.members:
				if m == 0: w.research.add_points(25.0 * bloc.members.size())
				else:
					var n = w.market.ai_nation(m)
					n.tech = minf(10.0, float(n.get("tech", 0.0)) + 0.05 * bloc.members.size() / w.research.rival_climb(n))

func _means(bloc: Dictionary, m: int) -> float:
	if bloc.kind == "defence": return w.diplomacy.army_strength(m)
	return float(w.economy.res.money) if m == 0 else float(w.market.ai_nation(m).money)

# ---------------------------------------------------------------- the rivals

## The nation `id` fears: one it quarrels with, or one that is far stronger than it and no friend.
func fears(id: int) -> int:
	var worst := -1
	var top := 0.0
	for o in range(w.diplomacy.n):
		if o == id or not _alive(o) or w.diplomacy.allied(id, o): continue
		var v: float = w.disputes.heat(id, o) / 40.0
		if w.diplomacy.rel(id, o) < 15.0: v += maxf(0.0, (4.0 + w.diplomacy.army_strength(o)) / (4.0 + w.diplomacy.army_strength(id)) - 1.3)
		if v > top:
			top = v
			worst = o
	return worst if top >= 0.55 else -1

func _rivals() -> void:
	var ids: Array = w.ai.nations.filter(func(n): return not n.defeated and not Doctrine.movement(w, n.id)).map(func(n): return int(n.id))
	ids.shuffle()
	for id in ids:
		for kind in ["defence", "trade"]:
			if not of(id, kind).is_empty(): continue
			var motive: bool = fears(id) >= 0 if kind == "defence" else float(Doctrine.of(w, id).talk) >= 0.4
			if not motive or randf() > 0.5: continue
			for bloc in list:
				if bloc.kind == kind and join_blocked(bloc, id) == "" and against(bloc, id).is_empty() and (not 0 in bloc.members or objection(bloc, 0, id) != "at war with it") and not (kind == "defence" and fears(id) in bloc.members):
					_admit(bloc, id)
					return
			if found_blocked(id, kind) != "": continue
			var company: Array = partners(id, kind).filter(func(i): return i != fears(id) or kind == "trade").slice(0, most() - 1)
			if company.is_empty() or w.diplomacy.rel(id, company[0]) < float(KINDS[kind].needs) + 10.0: continue
			if 0 in company: _invite(id, kind, company)
			else: found(id, kind, company)
			return

func _invite(by: int, kind: String, company: Array) -> void:
	var others: Array = company.filter(func(i): return i != 0)
	var fear := fears(by) if kind == "defence" else -1
	w.hud.choose("AN INVITATION FROM %s" % _name(by), "%s wants to found %s%s%s. %s" % [_name(by), KINDS[kind].one, " with you" if others.is_empty() else " with you and " + _names(others), "" if fear < 0 else ", because it fears " + _name(fear), KINDS[kind].words], [
		["Join", "good", func():
			if found_blocked(by, kind) == "" and of(0, kind).is_empty(): found(by, kind, company), "You are a founding member"],
		["Stay free", "", func():
			w.diplomacy.change(0, by, -3.0)
			if not others.is_empty() and found_blocked(by, kind) == "": found(by, kind, others), "They may found it without you"]])

# ---------------------------------------------------------------- saves

func capture() -> Dictionary:
	return {"list": list, "started": started, "calls": calls, "warned": warned, "calm": calm_until, "asked": asked, "history": history, "meeting": meeting, "id": _id}.duplicate(true)

func restore(data: Dictionary) -> void:
	list = data.get("list", []).duplicate(true)
	for b in list:
		for k in ["id", "lead"]: b[k] = int(b[k])
		b.members = b.members.map(func(m): return int(m))
	started = data.get("started", {}).duplicate(true)
	history = data.get("history", []).duplicate(true)
	meeting = data.get("meeting", {}).duplicate(true)
	calls = data.get("calls", []).duplicate(true)
	for c in calls:
		for k in ["bloc", "for", "on"]: c[k] = int(c[k])
	warned.clear()
	calm_until.clear()
	asked.clear()
	for k in data.get("warned", {}): warned[int(k)] = data.warned[k].duplicate()
	for k in data.get("calm", {}): calm_until[int(k)] = float(data.calm[k])
	for k in data.get("asked", {}): asked[int(k)] = float(data.asked[k])
	_id = int(data.get("id", 1))
	_think = 60.0

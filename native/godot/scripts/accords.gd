extends RefCounted
## Treaties of many nations, and peace made between others (native/GEOPOLITICS-2027-01-01.md).
##
## A treaty is made at a conference. Somebody calls it; for a minute and a half every government weighs it by its policy, its
## friendship with the host and the state of the world, and can be talked to; then those who are for it sign, if at least half
## of the world is. A treaty binds: whoever breaks it gives every other signatory a grievance (disputes.gd) and loses its word.
##
## Mediation: a third nation brings two that quarrel, or fight, to one table. Three ways, after the research on mediators:
## carry messages, put a plan on the table, or put weight behind it. It can fail, and it is remembered when it works.

const Doctrine := preload("res://scripts/national_doctrine.gd")
const Statecraft := preload("res://scripts/ai_statecraft.gd")
const Cbrn := preload("res://scripts/cbrn_data.gd")
const STEP := 2.0
const HOST_COST := 15.0          # influence
const PERSUADE_COST := 8.0
const PUSH := 0.35               # what one talk moves a government
const LASTS := 90.0              # seconds a conference sits
const EVERY := 300.0             # seconds between two conferences
const FIRST := 480.0
const GRACE := 60.0              # seconds over the limit before a treaty is broken
const TREATIES := {
	"arms": {"name": "Arms Limits Treaty", "words": "No signatory keeps more than %d ground and air units. What is not spent on armies goes home: $%d every ten seconds to each. Nobody fears a signatory for its strength.", "pays": 18.0,
		"lean": {"guardian": 0.05, "trader": 0.4, "fortress": -0.35, "claimant": -0.3, "nonaligned": 0.15, "rebuilding": 0.35, "movement": -1.5}},
	"seas": {"name": "Free Seas Convention", "words": "No signatory closes the sea to another or quarrels over fish and shipping. Safe seas pay: $%d every ten seconds to each signatory.", "pays": 14.0,
		"lean": {"guardian": 0.4, "trader": 0.5, "fortress": 0.1, "claimant": -0.05, "nonaligned": 0.25, "rebuilding": 0.2, "movement": -1.5}},
	"tests": {"name": "Test Ban Treaty", "words": "No signatory tests nuclear weapons. Signatories trust each other more, for good.", "pays": 0.0,
		"lean": {"guardian": 0.35, "trader": 0.45, "fortress": -0.15, "claimant": -0.1, "nonaligned": 0.25, "rebuilding": 0.3, "movement": -0.8}},
}
## how -> [words, influence, money, what it adds to the chance, what it does]
const WAYS := {
	"carry": ["Carry messages", 6.0, 0.0, 0.0, "You listen and pass on what each side says. Cheap, and nobody is angry if it fails."],
	"plan": ["Put a plan on the table", 12.0, 0.0, 0.14, "You say how it should end, and both must answer."],
	"weight": ["Put your weight behind it", 12.0, 600.0, 0.28, "A plan, and money for both if they sign. If it fails, both hold it against you a little."],
}
const AGAIN := 90.0

var w: Node
var treaties := {}         # key -> {since, host, members, limit, over: {nation: since}}
var conference := {}       # {key, host, until, push: {nation: amount}, mine: -1 undecided, 0 no, 1 yes, limit}
var tried := {}            # "a:b" -> game time of the last mediation
var peaces := {}           # nation -> how many quarrels and wars it ended between others
var history: Array = []    # [game time, words]
var next_call := FIRST
var _next_mediator := 200.0
var _pay := 0.0
var _t := 0.0

func _init(world: Node) -> void:
	w = world

func enabled() -> bool:
	return w.disputes != null and w.disputes.enabled() and w.standoffs != null

func _alive(id: int) -> bool:
	return id == 0 or not w.diplomacy.defeated(id)

func _name(id: int) -> String:
	return "you" if id == 0 else str(w.diplomacy.name_of(id))

func _log(text: String) -> void:
	history.append([int(w.game_time), text])
	if history.size() > 40: history.pop_front()

# ---------------------------------------------------------------- treaties

func signed(id: int, key: String) -> bool:
	return treaties.has(key) and id in treaties[key].members

func both(a: int, b: int, key: String) -> bool:
	return signed(a, key) and signed(b, key)

## Everybody's army, counted once.
func army(id: int) -> int:
	return w.units.filter(func(u): return int(u.owner) == id and not u.dead and u.dmg > 0.0 and not u.get("naval", false)).size()

## The most units a signatory of the arms treaty may keep; a very large number for the others.
func army_limit(id: int) -> int:
	return int(treaties.arms.limit) if signed(id, "arms") else 100000

func _limit() -> int:
	var sum := 0.0
	var ids: Array = range(w.diplomacy.n).filter(_alive)
	for i in ids: sum += army(i)
	return maxi(12, ceili(sum / maxf(ids.size(), 1.0) * 1.2))

func describe(key: String, limit := -1) -> String:
	var t: Dictionary = TREATIES[key]
	match key:
		"arms": return t.words % [limit if limit >= 0 else _limit(), int(t.pays)]
		"seas": return t.words % int(t.pays)
	return t.words

## How government `id` stands to the treaty on the table: above zero it signs.
func leaning(id: int) -> float:
	if conference.is_empty() or id == 0: return 0.0
	var key: String = conference.key
	var host := int(conference.host)
	var v: float = float(TREATIES[key].lean[Doctrine._row(w, id)[0]]) + float(conference.push.get(id, 0.0))
	if id == host: return 1.0
	v += clampf(w.diplomacy.rel(id, host) / 160.0, -0.5, 0.5) + (w.standoffs.credibility_of(host) - 50.0) / 250.0
	if w.diplomacy.at_war(id, host): v -= 1.0
	if key == "arms":
		v -= w.disputes.tension(id) / 130.0 + (0.6 if not w.diplomacy.enemies_of(id).is_empty() else 0.0)
		if army(id) > int(conference.limit): v -= 0.3
	if key == "tests" and Cbrn.has(w, id, "nuke") and str(Cbrn.treaty(w, id, "npt")) != "nws": v -= 0.4
	return v

static func word_for(v: float) -> String:
	return "for it" if v > 0.3 else ("leans for" if v > 0.0 else ("leans against" if v > -0.35 else "against it"))

func call_blocked(by: int, key: String) -> String:
	if not enabled(): return "Not in this kind of match"
	if not conference.is_empty(): return "A conference is sitting"
	if treaties.has(key): return "It is in force"
	if w.game_time < next_call - EVERY * 0.5 and by == 0 and next_call > FIRST: return "The world has just met: %d seconds" % ceili(next_call - EVERY * 0.5 - w.game_time)
	return "" if float(w.standoffs.influence[by]) >= HOST_COST else "It costs %d influence" % int(HOST_COST)

func convene(by: int, key: String) -> String:
	var why := call_blocked(by, key)
	if why != "": return why + "."
	w.standoffs._spend(by, HOST_COST)
	conference = {"key": key, "host": by, "until": w.game_time + LASTS, "push": {}, "mine": 1 if by == 0 else -1, "limit": _limit()}
	if by > 0:
		for i in range(1, w.diplomacy.n): conference.push[i] = randf_range(0.0, 0.35)   # (a host among the rivals has prepared it)
	next_call = w.game_time + EVERY * randf_range(0.9, 1.4)
	w.hud.notice("%s the world to a conference on the %s. It sits for %d seconds (Diplomacy, Peace)." % ["You call" if by == 0 else _name(by) + " calls", TREATIES[key].name, int(LASTS)])
	w.diplomacy.changed.emit()
	return ""

func persuade(id: int) -> String:
	if conference.is_empty(): return "No conference is sitting."
	if not w.standoffs._spend(0, PERSUADE_COST): return "A talk costs %d influence." % int(PERSUADE_COST)
	conference.push[id] = float(conference.push.get(id, 0.0)) + PUSH
	return "%s now is %s." % [w.diplomacy.name_of(id), word_for(leaning(id))]

func sign_it(yes: bool) -> String:
	if conference.is_empty(): return "No conference is sitting."
	conference.mine = 1 if yes else 0
	return "You will sign when the conference closes." if yes else "You will not sign."

func close_conference() -> void:
	var c := conference
	var key: String = c.key
	var t: Dictionary = TREATIES[key]
	var alive: Array = range(w.diplomacy.n).filter(_alive)
	var yes: Array = alive.filter(func(i): return (int(c.mine) == 1) if i == 0 else leaning(i) > 0.0)
	conference = {}
	var host := int(c.host)
	if yes.size() < 2 or yes.size() * 2 < alive.size():
		_log("the conference on the %s ends without one" % t.name)
		w.hud.notice("The conference on the %s ends without a treaty: %d of %d would sign." % [t.name, yes.size(), alive.size()])
		w.diplomacy.changed.emit()
		return
	treaties[key] = {"since": w.game_time, "host": host, "members": yes, "limit": int(c.limit), "over": {}}
	for i in range(yes.size()):
		for j in range(i):
			w.diplomacy.change(yes[i], yes[j], 4.0)
			_closer(yes[i], yes[j], 6.0 if key == "tests" else 3.0)
	w.standoffs.influence[host] = minf(100.0, float(w.standoffs.influence[host]) + 18.0)
	w.standoffs.trust(host, 5.0, "the world signs the %s at your table" % t.name)
	_log("the %s is signed by %s" % [t.name, ", ".join(PackedStringArray(yes.map(_name)))])
	w.hud.notice("The %s is signed by %d of %d nations%s." % [t.name, yes.size(), alive.size(), ", you among them" if 0 in yes else ""])
	w.diplomacy.changed.emit()

func _closer(a: int, b: int, amount: float) -> void:
	var k: String = w.disputes.key(a, b)
	w.disputes.base[k] = minf(60.0, float(w.disputes.base.get(k, 0.0)) + amount)

## `id` did what the treaty forbids.
func break_treaty(id: int, key: String, what: String) -> void:
	if not signed(id, key): return
	var t: Dictionary = treaties[key]
	t.members.erase(id)
	t.over.erase(id)
	for m in t.members:
		w.disputes.note(id, m, "treaty")
		w.diplomacy.change(id, m, -10.0)
	w.standoffs.trust(id, -12.0, "you broke the %s" % TREATIES[key].name)
	_log("%s breaks the %s" % [_name(id), TREATIES[key].name])
	w.hud.notice("%s the %s: %s. The other signatories will hold it against %s." % ["You broke" if id == 0 else "World news: " + _name(id) + " breaks", TREATIES[key].name, what, "you" if id == 0 else "it"])
	_few(key)

## Leaving openly costs less than breaking it.
func withdraw(id: int, key: String) -> String:
	if not signed(id, key): return ""
	treaties[key].members.erase(id)
	treaties[key].over.erase(id)
	for m in treaties[key].members: w.diplomacy.change(id, m, -5.0)
	w.standoffs.trust(id, -5.0, "you leave the %s" % TREATIES[key].name)
	_log("%s leaves the %s" % [_name(id), TREATIES[key].name])
	_few(key)
	return "You leave the %s." % TREATIES[key].name

func _few(key: String) -> void:
	if treaties[key].members.size() >= 2: return
	treaties.erase(key)
	w.hud.notice("World news: the %s is no longer in force." % TREATIES[key].name)

## Called when `by` closes the sea to `on` (projection.blockade) and when it tests a weapon (nuclear_tests.conduct).
func blockaded(by: int, on: int) -> void:
	if both(by, on, "seas"): break_treaty(by, "seas", "it closed the sea to %s" % _name(on))

func tested(by: int) -> void:
	break_treaty(by, "tests", "a nuclear test")

## What the treaties pay you a second (budget.gd).
func income(id: int) -> float:
	var sum := 0.0
	for key in treaties:
		if id in treaties[key].members: sum += float(TREATIES[key].pays) / 10.0
	return sum if enabled() else 0.0

func _watch() -> void:
	for key in treaties.keys():
		var gone: Array = treaties[key].members.filter(func(i): return not _alive(i))
		for i in gone: treaties[key].members.erase(i)
		if not gone.is_empty(): _few(key)
	if not treaties.has("arms"): return
	var t: Dictionary = treaties.arms
	for id in t.members.duplicate():
		if army(id) <= int(t.limit) or not w.diplomacy.enemies_of(id).is_empty():   # (in a war the limit rests)
			t.over.erase(id)
			continue
		if not t.over.has(id):
			t.over[id] = w.game_time
			if id == 0: w.hud.notice("Your army is over the limit of the Arms Limits Treaty: %d units, %d allowed. In %d seconds the treaty is broken." % [army(0), int(t.limit), int(GRACE)])
		elif w.game_time > float(t.over[id]) + GRACE:
			break_treaty(id, "arms", "its army is over the limit")
			if not treaties.has("arms"): return

# ---------------------------------------------------------------- mediation

## Quarrels and wars between two others that a third could help to end, the worst first: [{a, b, war, heat, over}].
func troubles(id := 0) -> Array:
	var out := []
	for a in range(w.diplomacy.n):
		for b in range(a + 1, w.diplomacy.n):
			if id in [a, b] or not _alive(a) or not _alive(b): continue
			var war: bool = w.diplomacy.at_war(a, b)
			var h: float = 100.0 if war else w.disputes.heat(a, b)
			if h < w.disputes.DISPUTE: continue
			out.append({"a": a, "b": b, "war": war, "heat": h, "over": w.disputes.matter(a, b)})
	out.sort_custom(func(x, y): return x.heat > y.heat)
	return out

func mediate_blocked(a: int, b: int, how: String, by := 0) -> String:
	if not enabled(): return "Not in this kind of match"
	for side in [a, b]:
		if w.diplomacy.at_war(by, side): return "You are at war with %s" % _name(side)
		if w.diplomacy.rel(by, side) < -35.0: return "%s will not hear of it from you" % w.diplomacy.name_of(side)
	var left: float = float(tried.get(w.disputes.key(a, b), -INF)) + AGAIN - w.game_time
	if left > 0.0: return "They have just talked: %d seconds" % ceili(left)
	var way: Array = WAYS[how]
	if float(w.standoffs.influence[by]) < float(way[1]): return "It costs %d influence" % int(way[1])
	if float(way[2]) > 0.0 and (float(w.economy.res.money) if by == 0 else float(w.market.ai_nation(by).money)) < float(way[2]): return "It costs $%d" % int(way[2])
	return ""

func chance(a: int, b: int, how: String, by := 0) -> float:
	var v: float = 0.28 + float(WAYS[how][3]) + (w.diplomacy.rel(by, a) + w.diplomacy.rel(by, b)) / 420.0 + (w.standoffs.credibility_of(by) - 50.0) / 220.0
	v += (w.disputes._talk(a) + w.disputes._talk(b)) * 0.14
	if w.diplomacy.allied(by, a) != w.diplomacy.allied(by, b): v -= 0.08   # (one of them asks whose side you are on)
	if w.diplomacy.at_war(a, b):
		v -= 0.22
		if w.support != null: v += maxf(0.0, 55.0 - minf(w.support.value(a), w.support.value(b))) / 110.0
	else: v -= maxf(0.0, w.disputes.heat(a, b) - 45.0) / 260.0
	return clampf(v, 0.05, 0.9)

func mediate(a: int, b: int, how: String, by := 0) -> String:
	var why := mediate_blocked(a, b, how, by)
	if why != "": return why + "."
	var way: Array = WAYS[how]
	w.standoffs._spend(by, float(way[1]))
	tried[w.disputes.key(a, b)] = w.game_time
	var p := chance(a, b, how, by)
	var money := float(way[2])
	if randf() >= p:
		if how == "weight":
			for side in [a, b]: w.diplomacy.change(by, side, -4.0)
		if money > 0.0: _spend(by, money * 0.25)
		if by == 0: return "%s and %s go home without an agreement." % [w.diplomacy.name_of(a), w.diplomacy.name_of(b)]
		return ""
	if money > 0.0:
		_spend(by, money)
		for side in [a, b]: _give(side, money * 0.5)
	var war: bool = w.diplomacy.at_war(a, b)
	var over: String = w.disputes.matter(a, b)
	var table := "at your table" if by == 0 else "at the table of %s" % w.diplomacy.name_of(by)
	if war: Statecraft.peace(w, a, b)
	else: w.disputes.settle(a, b)
	w.hud.notice("World news: %s and %s %s, %s." % [w.diplomacy.name_of(a), w.diplomacy.name_of(b), "make peace" if war else "settle their quarrel" + (" over " + over if over != "" else ""), table])
	_log("%s and %s %s %s" % [_name(a), _name(b), "make peace" if war else "settle their quarrel", table])
	peaces[by] = int(peaces.get(by, 0)) + 1
	for side in [a, b]:
		w.diplomacy.change(by, side, 9.0)
		_closer(by, side, 3.0)
	w.standoffs.influence[by] = minf(100.0, float(w.standoffs.influence[by]) + (24.0 if war else 15.0))
	w.standoffs.trust(by, 6.0 if war else 3.0, "you made peace between %s and %s" % [_name(a), _name(b)])
	return ""

func _spend(by: int, amount: float) -> void:
	if by == 0: w.economy.pay({"money": amount})
	else: w.market.ai_nation(by).money -= minf(amount, float(w.market.ai_nation(by).money))

func _give(to: int, amount: float) -> void:
	if to == 0: w.economy.refund({"money": amount})
	else: w.market.ai_nation(to).money += amount

## A friend of both offers to help you out of a quarrel.
func _friend_offers() -> bool:
	for foe in range(1, w.diplomacy.n):
		if not _alive(foe) or w.diplomacy.at_war(0, foe) or w.disputes.heat(0, foe) < w.disputes.TENSE: continue
		if float(tried.get(w.disputes.key(0, foe), -INF)) + AGAIN * 3.0 > w.game_time: continue
		for m in range(1, w.diplomacy.n):
			if m == foe or not _alive(m) or w.diplomacy.rel(m, 0) < 10.0 or w.diplomacy.rel(m, foe) < 10.0 or float(Doctrine.of(w, m).talk) < 0.45: continue
			tried[w.disputes.key(0, foe)] = w.game_time
			w.hud.choose("%s OFFERS TO HELP" % str(w.diplomacy.name_of(m)).to_upper(), "%s is on good terms with you and with %s, and offers to bring you to one table. %s" % [w.diplomacy.name_of(m), w.diplomacy.name_of(foe), w.disputes.why(0, foe)], [
				["Come to the table", "good", func(): _table(m, foe), "About %d%% that it ends the quarrel" % roundi(_table_chance(m, foe) * 100.0)],
				["No, thank you", "", func(): w.diplomacy.change(0, m, -2.0), "The quarrel goes on"]])
			return true
	return false

func _table_chance(m: int, foe: int) -> float:
	return clampf(0.45 + w.diplomacy.rel(m, foe) / 200.0 + w.disputes._talk(foe) * 0.25, 0.3, 0.9)

func _table(m: int, foe: int) -> void:
	if w.diplomacy.at_war(0, foe) or w.disputes.heat(0, foe) < 1.0: return
	if randf() < _table_chance(m, foe):
		w.disputes.settle(0, foe)
		w.diplomacy.change(0, m, 6.0)
		peaces[m] = int(peaces.get(m, 0)) + 1
		w.hud.notice("You and %s close the matter at the table of %s." % [w.diplomacy.name_of(foe), w.diplomacy.name_of(m)])
	else: w.hud.notice("The talks with %s at the table of %s end without an agreement." % [w.diplomacy.name_of(foe), w.diplomacy.name_of(m)])

# ---------------------------------------------------------------- time

func update(delta: float) -> void:
	if not enabled() or w.match_stopped(): return
	_t += delta
	if _t < STEP: return
	var dt := _t
	_t = 0.0
	step(dt)

func step(dt: float) -> void:
	if not conference.is_empty() and w.game_time >= float(conference.until): close_conference()
	_pay += dt
	if _pay >= 10.0:
		_pay = 0.0
		_watch()
		for id in range(w.diplomacy.n):
			if _alive(id) and income(id) > 0.0: _give(id, income(id) * 10.0)
	var pace: float = maxf(float(w.diplomacy.speed), 0.1)
	if conference.is_empty() and w.game_time >= next_call and w.game_time * pace >= FIRST: _rival_call()
	_next_mediator -= dt * pace
	if _next_mediator <= 0.0:
		_next_mediator = randf_range(150.0, 260.0)
		if not _friend_offers(): _rival_mediates()

## A government that believes in talks calls the world together.
func _rival_call() -> void:
	next_call = w.game_time + 90.0
	var open: Array = TREATIES.keys().filter(func(k): return not treaties.has(k))
	var hosts: Array = w.ai.nations.filter(func(n): return not n.defeated and w.diplomacy.enemies_of(n.id).is_empty() and float(Doctrine.of(w, n.id).summits) >= 0.9).map(func(n): return int(n.id))
	if open.is_empty() or hosts.is_empty(): return
	var host: int = hosts.pick_random()
	var likes: Array = open.filter(func(k): return float(TREATIES[k].lean[Doctrine._row(w, host)[0]]) > 0.0)
	if not likes.is_empty() and float(w.standoffs.influence[host]) >= HOST_COST: convene(host, likes.pick_random())

func _rival_mediates() -> void:
	var list := troubles(-1).filter(func(t): return t.a != 0 and float(tried.get(w.disputes.key(t.a, t.b), -INF)) + AGAIN * 2.0 < w.game_time and (t.war or t.heat >= 35.0))
	if list.is_empty() or randf() > 0.6: return
	var t: Dictionary = list.pick_random()
	for n in w.ai.nations:
		var id: int = n.id
		if n.defeated or id in [t.a, t.b] or float(Doctrine.of(w, id).talk) < 0.5 or w.diplomacy.rel(id, t.a) < 5.0 or w.diplomacy.rel(id, t.b) < 5.0: continue
		var how := "weight" if float(n.money) > 2500.0 else "plan"
		if mediate_blocked(t.a, t.b, how, id) == "":
			mediate(t.a, t.b, how, id)
			return

# ---------------------------------------------------------------- saves

func capture() -> Dictionary:
	return {"treaties": treaties, "conference": conference, "tried": tried, "peaces": peaces, "history": history, "next": next_call}.duplicate(true)

func restore(data: Dictionary) -> void:
	treaties = data.get("treaties", {}).duplicate(true)
	for key in treaties:
		var t: Dictionary = treaties[key]
		t.members = t.members.map(func(m): return int(m))
		t.host = int(t.host)
		t.limit = int(t.limit)
		var over := {}
		for k in t.over: over[int(k)] = float(t.over[k])
		t.over = over
	conference = data.get("conference", {}).duplicate(true)
	if not conference.is_empty():
		for k in ["host", "mine", "limit"]: conference[k] = int(conference[k])
		var push := {}
		for k in conference.push: push[int(k)] = float(conference.push[k])
		conference.push = push
	tried = data.get("tried", {}).duplicate(true)
	history = data.get("history", []).duplicate(true)
	next_call = float(data.get("next", maxf(FIRST, w.game_time + 120.0)))
	peaces.clear()
	for k in data.get("peaces", {}): peaces[int(k)] = int(data.peaces[k])

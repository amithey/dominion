extends RefCounted
## The people of a town (towns.gd holds its records): a mayor with a character and a loyalty, four groups who pull
## different ways, two decrees at a time, and a request about every three minutes, whose promises are remembered.
##
## Group moods run 0-100 towards what the town really lives through: food, homes, danger, taxes, roads, long shifts
## and the dead. A happy group helps and an angry one hurts (`output`, `training`, `recruits`).

const ASK_EVERY := 180.0
const DECREE_TIME := 180.0
const GROUPS := {
	"residents": ["Residents", "Food, homes and safety", "The town grows", "Protests: income falls"],
	"merchants": ["Merchants", "Open roads and low taxes", "They pay more tax", "Money leaves the town"],
	"workers": ["Workers", "Pay and rest", "Faster production", "They strike"],
	"families": ["Soldiers' families", "The wounded brought home, few dead", "Faster training", "They refuse the draft"],
}
const DECREES := {
	"curfew": {"name": "Curfew", "text": "Halves sabotage. Merchants and residents resent it.", "moods": {"merchants": -15.0, "residents": -10.0}},
	"rationing": {"name": "Food rationing", "text": "Saves 1.2 food a second. Residents resent it.", "moods": {"residents": -16.0}},
	"draft": {"name": "Emergency draft", "text": "Three militia squads at once. Families and workers will not forget.", "moods": {"families": -24.0, "workers": -12.0}},
	"production": {"name": "War production", "text": "Factories here work 30% faster. Workers tire.", "moods": {"workers": -22.0}},
	"market": {"name": "Open market", "text": "$2.5 a second and happy merchants, but spies slip in.", "moods": {"merchants": 18.0}},
	"rebuild": {"name": "Rebuild first", "text": "Repairs this town's buildings for $2 a second.", "moods": {"residents": 12.0, "workers": 4.0}},
}
const TRAITS := {
	"loyal": ["Loyal servant", 82.0, "Obeys. Hard to turn."],
	"popular": ["Popular", 58.0, "Residents 8 points happier."],
	"corrupt": ["Corrupt", 45.0, "Takes a tenth of what the town makes."],
	"firebrand": ["Firebrand", 38.0, "Loud in a crisis, first to change sides."],
	"organiser": ["Organiser", 62.0, "The town works 8% better."],
}
## group, the request, the promise it can be bought off with ([building keys, words] or [] for "rest").
const REQUESTS := [
	["workers", "The factories of %s have run three shifts for a year. The workers ask for a pause.", [], "Two minutes of slower production"],
	["residents", "Families in %s share rooms. The residents ask for new homes.", ["cottage", "apartments", "residential", "luxuryVillas"], "Homes within five minutes"],
	["merchants", "The merchants of %s ask for a market of their own.", ["market", "bank"], "A market or bank within five minutes"],
	["families", "The wounded of %s lie in school halls. Their families ask for a hospital.", ["hospital"], "A hospital within five minutes"],
	["residents", "Food is dear in %s. The residents ask for grain from the national store.", ["farm", "foodDepot", "fishingWharf"], "A farm or food store within five minutes"],
	["residents", "The children of %s have no school and no green place. Their parents write to you.", ["school", "park", "library"], "A school, park or library within five minutes"],
	["merchants", "The merchants of %s say the taxes are eating their shops.", [], "Two minutes of lighter taxes"],
	["families", "The mothers of %s ask that no more of their sons be called this season.", [], "Two minutes without recruiting here"],
]

const MARKET_PAYS := 2.5        # a market day, a second (budget.gd counts these too)
const REBUILD_COSTS := 2.0

var w: Node
var towns: RefCounted
var next_ask := 150.0
var asked := 0
var promises_kept := 0
var promises_broken := 0
var _t := 0.0

func _init(world: Node, owner: RefCounted) -> void:
	w = world
	towns = owner

## Gives a record what it lacks: people, a mayor, decrees.
func found(r: Dictionary) -> void:
	if not r.has("groups"):
		r.groups = {}
		for g in GROUPS: r.groups[g] = 55.0
	if not r.has("decrees"): r.decrees = {}
	if not r.has("mayor"): r.mayor = _person(int(r.founder))

func _person(nation: int) -> Dictionary:
	var names: Dictionary = preload("res://scripts/generals.gd").NAMES
	var pool: Array = names.get(preload("res://scripts/factions.gd").identity(w, nation), names["*"])
	var trait_key: String = TRAITS.keys()[randi() % TRAITS.size()]
	return {"name": "Mayor %s" % pool[randi() % pool.size()], "trait": trait_key, "loyalty": float(TRAITS[trait_key][1]) + randf_range(-6.0, 6.0), "of": nation, "chosen": "kept"}

func mood(r: Dictionary) -> float:
	var sum := 0.0
	for g in r.groups: sum += float(r.groups[g])
	return sum / maxf(r.groups.size(), 1.0)

func has_decree(r: Dictionary, key: String) -> bool:
	return float(r.decrees.get(key, 0.0)) > w.game_time

func mayor_turns(r: Dictionary) -> bool:
	return float(r.mayor.loyalty) < 25.0

# ---------------------------------------------------------------- time

func update(dt: float) -> void:
	_t += dt
	if _t < 2.0: return
	var step := _t
	_t = 0.0
	for b in towns.halls():
		_live(b, towns.of(b), step)
	if w.get("politics") != null and not w.politics.enabled: return
	if w.get("regions") != null and w.regions.active(): return   # (the regions speak for them on budget day: regions.gd)
	next_ask -= step
	if next_ask <= 0.0:
		next_ask = ASK_EVERY * randf_range(0.8, 1.2)
		ask()

func _live(b: Dictionary, r: Dictionary, dt: float) -> void:
	var mine: bool = b.owner == 0
	var e: Node = w.economy
	var want := {"residents": 55.0, "merchants": 55.0, "workers": 55.0, "families": 58.0}
	if mine:
		want.residents += (e.happiness - 60.0) * 0.8 - (30.0 if e.res.food <= 0.5 else 0.0) - (12.0 if e.cold else 0.0)
		want.merchants += {"Relief": 14.0, "Standard": 0.0, "Levy": -20.0}.get(e.tax_policy, 0.0)
		want.workers += (e.happiness - 60.0) * 0.4
		want.families += (w.support.value(0) - 55.0) * 0.5 if w.support != null else 0.0
	if not b.get("supplied", true):
		want.residents -= 15.0
		want.merchants -= 25.0
	if b.hp < b.max_hp * 0.6 or float(b.get("last_hit", -999.0)) + 60.0 > w.game_time:
		want.residents -= 15.0
		want.families -= 8.0
	if str(r.policy) != "":
		for g in want: want[g] -= 18.0 - float(r.compliance) * 0.25
	if r.mayor.trait == "popular": want.residents += 8.0
	for k in r.decrees.keys():
		if float(r.decrees[k]) <= w.game_time:
			r.decrees.erase(k)
			continue
		for g in DECREES[k].moods: want[g] += DECREES[k].moods[g]
	if w.get("politics") != null:
		var state: Dictionary = w.politics.town_moods(int(b.owner))
		for g in state: want[g] += float(state[g])
	for g in want:
		r.groups[g] = move_toward(float(r.groups[g]), clampf(want[g], 0.0, 100.0), dt * 0.35)
	r.mayor.loyalty = clampf(move_toward(float(r.mayor.loyalty), clampf(float(TRAITS[r.mayor.trait][1]) + (mood(r) - 50.0) * 0.5 - (25.0 if str(r.policy) != "" and int(r.mayor.of) != b.owner else 0.0), 5.0, 95.0), dt * 0.1), 0.0, 100.0)
	# Strikes: angry workers put down their tools for a minute, then for another.
	if float(r.groups.workers) < 25.0 and float(r.get("strike_until", -999.0)) + 120.0 < w.game_time:
		r.strike_until = w.game_time + 60.0
		if mine: w.hud.notice("STRIKE in %s: its factories stand still for a minute. The workers want rest and pay." % r.name, b.root.position)
	if mine:
		if has_decree(r, "rationing"): e.res.food = minf(float(e.caps.get("food", INF)), e.res.food + 1.2 * dt)
		if has_decree(r, "market"): e.res.money += MARKET_PAYS * dt
	if has_decree(r, "rebuild") and (not mine or e.res.money > REBUILD_COSTS * dt):
		if mine: e.res.money -= REBUILD_COSTS * dt
		for x in towns.buildings_of(b):
			if x.built and x.hp < x.max_hp: x.hp = minf(float(x.max_hp), float(x.hp) + float(x.max_hp) * 0.006 * dt)
	_promise(b, r)

# ---------------------------------------------------------------- what the people's mood does

func output(r: Dictionary) -> float:
	var m := 1.0
	if float(r.groups.residents) < 25.0: m *= 0.8
	if float(r.groups.merchants) >= 70.0: m *= 1.1
	elif float(r.groups.merchants) < 25.0: m *= 0.8
	if r.mayor.trait == "corrupt": m *= 0.9
	elif r.mayor.trait == "organiser": m *= 1.08
	if float(r.get("relief_until", 0.0)) > w.game_time: m *= 0.85
	return m

## Pace of the factories and barracks in a town (world.update_training).
func production(b: Dictionary) -> float:
	if not towns.enabled(): return 1.0
	var town = towns.town_of(b)
	if town == null: return 1.0
	var r: Dictionary = towns.of(town)
	if float(r.get("strike_until", 0.0)) > w.game_time and b.key != "hq": return 0.0
	var m := 1.0
	if has_decree(r, "production"): m *= 1.3
	if float(r.groups.workers) >= 70.0: m *= 1.1
	if float(r.get("rest_until", 0.0)) > w.game_time: m *= 0.6
	if b.key in ["barracks", "hq"]:
		if float(r.get("no_draft_until", 0.0)) > w.game_time: m *= 0.4
		elif float(r.groups.families) >= 70.0: m *= 1.1
		elif float(r.groups.families) < 25.0: m *= 0.5
	if str(r.policy) != "": m *= float(towns.POLICIES[r.policy].out)
	return m

## Our dead: their families remember (world.kill).
func lost(u: Dictionary) -> void:
	if u.key == "worker" or u.get("foreign_recruit", false): return
	for b in towns.halls(int(u.owner)):
		var r: Dictionary = towns.of(b)
		r.groups.families = maxf(0.0, float(r.groups.families) - 0.6)

# ---------------------------------------------------------------- decrees, mayors

func decree(b: Dictionary, key: String) -> String:
	var r: Dictionary = towns.of(b)
	if has_decree(r, key):
		r.decrees.erase(key)
		return ""
	if r.decrees.size() >= 2: return "%s already lives under two decrees." % r.name
	if key == "draft":
		if float(r.groups.families) < 25.0: return "The families of %s refuse the draft." % r.name
		if str(r.policy) != "" and float(r.compliance) < 60.0: return "An occupied town fights for you only at 60 compliance."
		for i in range(3):
			var u: Dictionary = w.spawn_unit("soldier", w.barracks_door(b) if w.has_method("barracks_door") else b.root.position + Vector3(14 + i * 2, 0, 12), int(b.owner))
			u.militia = true
	r.decrees[key] = w.game_time + DECREE_TIME
	return ""

func appoint(b: Dictionary) -> String:
	var r: Dictionary = towns.of(b)
	if float(r.get("seated", -999.0)) + 120.0 > w.game_time: return "%s changed mayors a moment ago." % r.name
	r.mayor = _person(int(b.owner))
	r.mayor.trait = "loyal"
	r.mayor.loyalty = 90.0
	r.mayor.chosen = "appointed"
	r.seated = w.game_time
	for g in r.groups: r.groups[g] = maxf(0.0, float(r.groups[g]) - 9.0)
	return ""

func elect(b: Dictionary) -> String:
	var r: Dictionary = towns.of(b)
	if float(r.get("seated", -999.0)) + 120.0 > w.game_time: return "%s changed mayors a moment ago." % r.name
	r.mayor = _person(int(r.founder))
	r.mayor.chosen = "elected"
	if r.mayor.trait == "loyal": r.mayor.trait = "popular"
	r.mayor.loyalty = 55.0
	r.seated = w.game_time
	for g in r.groups: r.groups[g] = minf(100.0, float(r.groups[g]) + 10.0)
	if str(r.policy) != "":
		r.resistance = maxf(0.0, float(r.resistance) - 10.0)
		r.compliance = minf(100.0, float(r.compliance) + 6.0)
	return ""

func changed_hands(r: Dictionary, by: int, freed: bool) -> void:
	r.decrees.clear()
	r.erase("promise")
	r.mayor.loyalty = 75.0 if freed else 30.0
	for g in r.groups: r.groups[g] = 72.0 if freed else 32.0

# ---------------------------------------------------------------- requests and promises

func ask(which := -1, at = null) -> void:
	var mine: Array = towns.halls(0)
	if mine.is_empty(): return
	var b: Dictionary = at if at != null else mine[randi() % mine.size()]
	var r: Dictionary = towns.of(b)
	if r.has("promise"): return
	# The group that is worst off speaks first.
	var pool: Array = range(REQUESTS.size())
	pool.shuffle()
	pool.sort_custom(func(x, y): return float(r.groups[REQUESTS[x][0]]) + (x % 3) * 4.0 < float(r.groups[REQUESTS[y][0]]) + (y % 3) * 4.0)
	var i: int = which if which >= 0 else pool[randi() % mini(3, pool.size())]
	var q: Array = REQUESTS[i]
	asked += 1
	if w.get("politics") != null and w.politics.delegated("interior"):
		_minister(b, i)
		return
	var answers := [["Agree", "good", func(): agree(b, i), q[3] if q[2].is_empty() else "$250 now, and the matter is closed"]]
	if not q[2].is_empty(): answers.append(["Promise", "", func(): promise(b, i), "%s, or your word is worth less" % q[3]])
	answers.append(["Refuse", "", func(): refuse(b, i), "They will remember"])
	answers.append(["Send police", "bad", func(): police(b, i), "Quiet now, anger later"])
	w.hud.choose("TOWN HALL · %s" % str(r.name), q[1] % r.name, answers)

## The minister of the interior answers instead: a gifted one pays or gives way, a poor one refuses.
func _minister(b: Dictionary, i: int) -> void:
	var m: Dictionary = w.politics.state[0].ministers.interior
	if randf() < 0.25 + 0.13 * float(m.skill) and (REQUESTS[i][2].is_empty() or w.economy.res.money > 700.0): agree(b, i)
	else: refuse(b, i)

func agree(b: Dictionary, i: int) -> void:
	var r: Dictionary = towns.of(b)
	var q: Array = REQUESTS[i]
	if not q[2].is_empty():
		if not w.economy.pay({"money": 250.0}):
			w.hud.notice("The treasury cannot pay $250. %s takes it as a refusal." % r.name)
			refuse(b, i)
			return
	else:
		match str(q[0]):
			"workers": r.rest_until = w.game_time + 120.0
			"merchants": r.relief_until = w.game_time + 120.0
			"families": r.no_draft_until = w.game_time + 120.0
	r.groups[q[0]] = minf(100.0, float(r.groups[q[0]]) + 22.0)
	r.mayor.loyalty = minf(100.0, float(r.mayor.loyalty) + 6.0)

func promise(b: Dictionary, i: int) -> void:
	var r: Dictionary = towns.of(b)
	var q: Array = REQUESTS[i]
	r.promise = {"q": i, "until": w.game_time + 300.0, "had": _count(b, q[2])}
	r.groups[q[0]] = minf(100.0, float(r.groups[q[0]]) + 12.0)

func refuse(b: Dictionary, i: int) -> void:
	var r: Dictionary = towns.of(b)
	r.groups[REQUESTS[i][0]] = maxf(0.0, float(r.groups[REQUESTS[i][0]]) - 14.0)

func police(b: Dictionary, i: int) -> void:
	var r: Dictionary = towns.of(b)
	for g in r.groups: r.groups[g] = maxf(0.0, float(r.groups[g]) - (18.0 if g == REQUESTS[i][0] else 5.0))
	r.resistance = clampf(float(r.resistance) + (6.0 if str(r.policy) != "" else 0.0), 0.0, 100.0)
	r.erase("strike_until")
	if w.get("politics") != null: w.politics.please("citizens", -4.0)

func _count(b: Dictionary, keys: Array) -> int:
	return towns.buildings_of(b).filter(func(x): return x.built and x.key in keys).size()

func _promise(b: Dictionary, r: Dictionary) -> void:
	if not r.has("promise"): return
	var p: Dictionary = r.promise
	var q: Array = REQUESTS[int(p.q)]
	if _count(b, q[2]) > int(p.had):
		r.erase("promise")
		promises_kept += 1
		r.groups[q[0]] = minf(100.0, float(r.groups[q[0]]) + 20.0)
		r.mayor.loyalty = minf(100.0, float(r.mayor.loyalty) + 10.0)
		if w.get("politics") != null: w.politics.gain_capital(4.0)
		w.hud.notice("%s: the promise is kept, and noticed." % r.name, b.root.position)
	elif float(p.until) < w.game_time:
		r.erase("promise")
		promises_broken += 1
		r.groups[q[0]] = maxf(0.0, float(r.groups[q[0]]) - 28.0)
		r.mayor.loyalty = maxf(0.0, float(r.mayor.loyalty) - 15.0)
		if w.get("standoffs") != null: w.standoffs.trust(0, -3.0, "")
		w.hud.notice("%s: a promise was broken. %s" % [r.name, q[3]], b.root.position)

func capture() -> Dictionary:
	return {"next_ask": next_ask, "kept": promises_kept, "broken": promises_broken}

func restore(data: Dictionary) -> void:
	next_ask = float(data.get("next_ask", 150.0))
	promises_kept = int(data.get("kept", 0))
	promises_broken = int(data.get("broken", 0))

func clear() -> void:
	next_ask = 150.0
	promises_kept = 0
	promises_broken = 0

extends RefCounted
## Home politics (native/THREE-LEVELS.md, level 3): six blocs of power, a cabinet of six ministers, seven laws, a budget
## and the way a government keeps or loses office. Every nation has one; the player decides, rivals decide for themselves.
## Switched off per match (match_config "politics": false): then nothing here has any effect.
##
## Blocs. A bloc's weight comes from the world (factories make industrialists, a large army makes generals); its
## satisfaction (0-100) moves towards what laws, budget, ministers and events give it. From 70 it helps, below 25 it hurts.
## Political capital grows with approval and pays for bills, appointments and favours.
## A bill passes three readings, or dies of three defeats; a bloc can be bought off, or the bill forced by decree.
## Democracies vote every two game years (24 minutes); a hybrid state can rig the vote and be caught; an autocracy that
## angers its army or its nationalists is overthrown. None of these ends the match: they change who governs with you.

const Doctrine := preload("res://scripts/national_doctrine.gd")
const Factions := preload("res://scripts/factions.gd")
const STEP := 1.0
const TERM := 1440.0
const READING := 18.0
const HAPPY := 70.0
const ANGRY := 25.0
const BLOCS := {
	"army": ["The Army", "Budget and victories", "Units train 8% faster", "6% less damage; plots a coup"],
	"industry": ["Industrialists", "Trade and low taxes", "Production +6%", "Capital flees: income -8%"],
	"workers": ["Workers", "Welfare and peace", "Happiness +4", "General strike: production -15%"],
	"regions": ["The Regions", "Roads and repairs", "Income +4%", "Demand autonomy: income -6%"],
	"nationalists": ["Nationalists", "Land and honour", "Units train 8% faster", "Riots: happiness -6"],
	"citizens": ["Citizens & Press", "Rights and openness", "Your word is worth more abroad", "Scandals: happiness -6, credibility falls"],
}
## area -> name, then three options: name, what it does to the nation, what it does to the blocs, words.
const LAWS := {
	"conscription": ["Conscription", [
		["Volunteers", {"trainPct": -0.08, "incomePct": 0.03}, {"citizens": 7, "workers": 4, "army": -5}, "Fewer recruits, a freer economy"],
		["Compulsory service", {}, {}, "The usual army"],
		["Mass mobilisation", {"trainPct": 0.22, "incomePct": -0.07}, {"workers": -12, "citizens": -10, "army": 9, "nationalists": 6}, "Units train 22% faster; income -7%"]]],
	"economy": ["Economy", [
		["Free market", {"incomePct": 0.08, "prodPct": -0.05}, {"industry": 12, "workers": -8}, "Income +8%, production -5%"],
		["Mixed economy", {}, {}, "A little of both"],
		["War economy", {"prodPct": 0.15, "incomePct": -0.08}, {"industry": -8, "army": 10, "workers": -8}, "Production +15%, income -8%"]]],
	"press": ["Press", [
		["Free press", {}, {"citizens": 10, "army": -3}, "Your word counts for more; scandals come out"],
		["Supervised", {}, {}, "Editors are telephoned"],
		["Censorship", {"counterSpy": 0.06}, {"citizens": -16, "nationalists": 6}, "Quiet papers, suspicious citizens"]]],
	"security": ["Internal security", [
		["Police only", {}, {"citizens": 5}, "The law, and no more"],
		["Secret service", {"counterSpy": 0.10}, {"citizens": -7}, "Catches more foreign agents"],
		["State of emergency", {"counterSpy": 0.14, "happiness": -4.0}, {"citizens": -18, "army": 6, "workers": -6}, "Plots and resistance are held down"]]],
	"welfare": ["Welfare", [
		["Minimal", {"incomePct": 0.05}, {"workers": -12, "industry": 6}, "Income +5%"],
		["Social insurance", {}, {}, "The sick and the old are kept"],
		["Welfare state", {"incomePct": -0.08, "happiness": 5.0}, {"workers": 14, "citizens": 6, "industry": -6}, "Happiness +5, income -8%"]]],
	"occupied": ["Occupied land", [
		["Temporary hold", {}, {"citizens": 5, "nationalists": -9}, "No annexation at all"],
		["Self-rule", {}, {"regions": 6}, "Only willing towns may be annexed; resistance is lower"],
		["Right to annex", {}, {"nationalists": 11, "citizens": -6}, "Any town may be annexed"]]],
	"nuclear": ["Nuclear doctrine", [
		["No first use", {}, {"citizens": 6, "army": -4}, "Your word counts for more"],
		["Retaliation", {}, {}, "An eye for an eye"],
		["First use", {}, {"army": 6, "nationalists": 6, "citizens": -9}, "Threats carry further in a crisis"]]],
}
## key -> name, effect for each step above or below normal, bloc moods for each step, words.
const BUDGET := {
	"army": ["Armed forces", {"dmgAll": 0.02, "hpAll": 0.01}, {"army": 9}, "Damage and armour"],
	"welfare": ["Welfare", {"happiness": 2.0}, {"workers": 8, "citizens": 3}, "Happiness"],
	"infrastructure": ["Infrastructure", {"buildPct": 0.06}, {"regions": 9}, "Building speed"],
	"research": ["Research", {"researchPct": 0.10}, {"citizens": 2, "industry": 2}, "Research points"],
	"intelligence": ["Intelligence", {"spyPct": 0.03, "counterSpy": 0.03}, {"citizens": -1}, "Operations and counter-intelligence"],
	"aid": ["Foreign aid", {}, {"citizens": 2, "nationalists": -3}, "Influence abroad"],
}
const PAY_BACK := 6.0           # of the debt, a second, while the treasury holds more than 600
const INTEREST := 0.0004        # of the debt, a second
const LINE_COST := 0.035        # of gross income, for each step of a budget line
const MINISTERS := {
	"defence": ["Defence", "trainPct", 0.02], "treasury": ["Treasury", "incomePct", 0.015], "foreign": ["Foreign Affairs", "", 0.0],
	"interior": ["Interior", "happiness", 0.7], "intelligence": ["Intelligence", "spyPct", 0.015], "industry": ["Industry", "prodPct", 0.015],
}

var w: Node
var enabled := true
var state := {}               # nation -> {mood, push, laws, budget, ministers, capital, bill, next_vote, plot, debt, gone}
var history: Array = []       # the player's: [game time, words]
var _t := 0.0
var _told := ""
var _edges := {}              # rival -> its bonuses

func _init(world: Node) -> void:
	w = world
	enabled = bool(w.match_config.get("politics", true))
	for id in range(w.map.nations.size()): state[id] = _fresh(id)

func regime(id: int) -> String:
	return w.support.regime(id) if w.support != null else "democracy"

func _fresh(id: int) -> Dictionary:
	var kind := regime(id)
	var s := {"mood": {}, "push": {}, "laws": {}, "budget": {}, "ministers": {}, "capital": 40.0, "bill": {}, "next_vote": w.game_time + TERM, "plot": 0.0, "debt": 0.0, "rigged": false, "delegate": {}, "lost": 0, "won": 0}
	for b in BLOCS:
		s.mood[b] = 55.0
		s.push[b] = 0.0
	for a in LAWS: s.laws[a] = 1
	if kind == "democracy":
		s.laws.press = 0
		s.laws.security = 0
	elif kind == "autocracy":
		s.laws.press = 2
	for l in BUDGET: s.budget[l] = 0
	if id > 0:   # a rival starts with the laws of its own home policy, and its own rule for the bomb
		var policy: Dictionary = Doctrine.home(w, id)
		for a in policy.laws: s.laws[a] = policy.laws[a]
		if policy.budget != "": s.budget[policy.budget] = 1
		s.laws.nuclear = Doctrine.nuclear_rule(w, id)
	var order: Array = BLOCS.keys()
	order.shuffle()
	var k := 0
	for role in MINISTERS:
		s.ministers[role] = _candidate(id, order[k % 4])   # a coalition of four of the six, none of them a genius yet
		s.ministers[role].skill = 3
		k += 1
	return s

func _candidate(id: int, bloc: String) -> Dictionary:
	var names: Dictionary = preload("res://scripts/generals.gd").NAMES
	var pool: Array = names.get(Factions.identity(w, id), names["*"])
	return {"name": "%s. %s" % ["ABDEGHIJKLMNRSTY"[randi() % 16], pool[randi() % pool.size()]], "bloc": bloc, "skill": randi_range(1, 5), "loyalty": randf_range(45.0, 80.0), "ambition": randf_range(15.0, 90.0)}

func of(id: int) -> Dictionary:
	return state[id]

func coalition(id: int) -> Array:
	var out: Array = []
	for role in state[id].ministers:
		var b: String = state[id].ministers[role].bloc
		if not b in out: out.append(b)
	return out

# ---------------------------------------------------------------- weight and approval

func weights(id: int) -> Dictionary:
	var c := {"factory": 0, "trade": 0, "town": 0, "learn": 0}
	for b in w.buildings:
		if b.owner != id or b.dead or not b.built: continue
		if b.key in ["tankFactory", "shipyard", "airfield", "oilRefinery", "powerPlant", "extractor", "mountainMine"]: c.factory += 1
		elif b.key in ["market", "bank", "port", "warehouse"]: c.trade += 1
		elif b.key in ["hq", "cityCenter", "villageCenter"]: c.town += 1
		elif b.key in ["school", "university", "library", "museum"]: c.learn += 1
	var wars: int = w.diplomacy.enemies_of(id).size()
	return {"army": 8.0 + minf(w.diplomacy.army_strength(id) * 0.5, 22.0), "industry": 8.0 + minf(c.factory * 1.6 + c.trade * 2.4, 24.0), "workers": 12.0 + minf(c.factory * 1.8, 14.0),
		"regions": 5.0 + minf(c.town * 4.0, 20.0), "nationalists": 8.0 + minf(wars * 4.0, 12.0), "citizens": (16.0 if regime(id) == "democracy" else 9.0) + minf(c.learn * 2.0, 12.0)}

## The nation's mood, each bloc by its weight.
func approval(id: int) -> float:
	var ws := weights(id)
	var sum := 0.0
	var all := 0.0
	for b in ws:
		sum += ws[b] * float(state[id].mood[b])
		all += ws[b]
	return clampf(sum / maxf(all, 1.0) + (w.directorate.effects.support(id) if w.get("directorate") != null else 0.0), 0.0, 100.0)   # services that work (ai_effects.gd)

## What a bloc is moving towards now.
func want(id: int, bloc: String) -> float:
	var s: Dictionary = state[id]
	var v := 50.0
	for a in LAWS: v += float(LAWS[a][1][int(s.laws[a])][2].get(bloc, 0))
	for l in BUDGET: v += float(BUDGET[l][2].get(bloc, 0)) * int(s.budget[l])
	for role in s.ministers:
		if s.ministers[role].bloc == bloc: v += 5.0
	var wars: int = w.diplomacy.enemies_of(id).size()
	match bloc:
		"workers": v -= 5.0 * mini(wars, 2)
		"citizens": v -= 4.0 * mini(wars, 2)
		"nationalists": v += 5.0 if wars > 0 else -2.0
		"industry":
			v -= clampf(float(s.debt) / 150.0, 0.0, 14.0)
			if id == 0: v += {"Relief": 8.0, "Standard": 0.0, "Levy": -14.0}.get(w.economy.tax_policy, 0.0)
	if id == 0 and bloc in ["workers", "citizens", "regions"]: v += (w.economy.happiness - 60.0) * 0.3
	if w.get("towns") != null and bloc == "regions": v -= w.towns.unrest(id) * 0.15
	return clampf(v + float(s.push[bloc]), 0.0, 100.0)

## An event a bloc likes or hates; it fades over a few minutes.
func please(bloc: String, amount: float, id := 0) -> void:
	if not enabled: return
	state[id].push[bloc] = clampf(float(state[id].push[bloc]) + amount, -45.0, 45.0)
	state[id].mood[bloc] = clampf(float(state[id].mood[bloc]) + amount * 0.4, 0.0, 100.0)

func gain_capital(amount: float, id := 0) -> void:
	state[id].capital = clampf(float(state[id].capital) + amount, 0.0, 100.0)

func _spend(id: int, amount: float) -> bool:
	if float(state[id].capital) < amount: return false
	state[id].capital = float(state[id].capital) - amount
	return true

# ---------------------------------------------------------------- effects

func bonuses(id := 0) -> Dictionary:
	var out := {}
	if not enabled or not state.has(id): return out
	var s: Dictionary = state[id]
	for a in LAWS: _sum(out, LAWS[a][1][int(s.laws[a])][1], 1.0)
	for l in BUDGET: _sum(out, BUDGET[l][1], float(s.budget[l]))
	for role in MINISTERS:
		if MINISTERS[role][1] != "": _sum(out, {MINISTERS[role][1]: MINISTERS[role][2]}, float(s.ministers[role].skill) - 3.0)
	for bloc in BLOCS:
		var m: float = s.mood[bloc]
		if m >= HAPPY: _sum(out, {"army": {"trainPct": 0.08}, "industry": {"prodPct": 0.06}, "workers": {"happiness": 4.0}, "regions": {"incomePct": 0.04}, "nationalists": {"trainPct": 0.08}}.get(bloc, {}), 1.0)
		elif m < ANGRY: _sum(out, {"army": {"dmgAll": -0.06}, "industry": {"incomePct": -0.08}, "workers": {"prodPct": -0.15}, "regions": {"incomePct": -0.06}, "nationalists": {"happiness": -6.0}, "citizens": {"happiness": -6.0}}.get(bloc, {}), 1.0)
	return out

static func _sum(into: Dictionary, fx: Dictionary, times: float) -> void:
	for k in fx: into[k] = float(into.get(k, 0.0)) + float(fx[k]) * times

## A rival's income and its army's edge from its politics (the player's come through research bonuses).
func income_mult(id: int) -> float:
	return maxf(0.6, 1.0 + float(bonuses(id).get("incomePct", 0.0)) + 0.5 * float(bonuses(id).get("prodPct", 0.0))) if enabled and id > 0 else 1.0

func occupation_pull(id: int) -> float:
	if not enabled: return 0.0
	var s: Dictionary = state[id]
	return (-0.03 if int(s.laws.occupied) == 1 else 0.0) + (-0.05 if int(s.laws.security) == 2 else 0.0) - 0.008 * (float(s.ministers.interior.skill) - 3.0)

func may_annex(id: int, willing: bool) -> bool:
	return not enabled or int(state[id].laws.occupied) == 2 or (int(state[id].laws.occupied) == 1 and willing)

## What the national laws mean on the streets of a town (town_hall.gd).
func town_moods(id: int) -> Dictionary:
	if not enabled: return {}
	var s: Dictionary = state[id]
	return {"workers": 6.0 * (int(s.laws.welfare) - 1) + 3.0 * int(s.budget.welfare), "families": -8.0 * (int(s.laws.conscription) - 1), "merchants": -6.0 * (int(s.laws.economy) - 1), "residents": 4.0 * (int(s.laws.welfare) - 1) + 3.0 * int(s.budget.infrastructure)}

## What the budget costs a second beyond the ordinary (negative: it saves).
func budget_cost(id := 0) -> float:
	if not enabled: return 0.0
	var steps := 0
	for l in state[id].budget: steps += int(state[id].budget[l])
	return steps * LINE_COST * maxf(8.0, _gross(id))

func _gross(id: int) -> float:
	if id == 0: return maxf(0.0, float(w.economy.civilians) * float(w.economy.cfg.taxPerCivilian) + 4.0)
	var n = w.market.ai_nation(id) if w.market != null else null
	return 12.0 if n == null else float(w.ai.row(n).income) * float(n.speed)

## What a rival's laws, budget and ministers give it in one matter, as of its last second (its army, its builders and its yards).
func edge(id: int, stat: String) -> float:
	return float(_edges.get(id, {}).get(stat, 0.0)) if enabled else 0.0

func delegated(role: String) -> bool:
	return enabled and bool(state[0].delegate.get(role, false))

# ---------------------------------------------------------------- time

func update(delta: float) -> void:
	if not enabled or w.match_stopped(): return
	_t += delta
	if _t < STEP: return
	var dt := _t
	_t = 0.0
	for id in state:
		if id > 0 and w.diplomacy.defeated(id): continue
		_live(id, dt)
	_follow_player()

func _live(id: int, dt: float) -> void:
	var s: Dictionary = state[id]
	for b in BLOCS:
		s.push[b] = move_toward(float(s.push[b]), 0.0, dt * 0.10)
		s.mood[b] = move_toward(float(s.mood[b]), want(id, b), dt * 0.30)
	var gain := dt * 0.05 * approval(id) / 50.0
	if w.get("directorate") != null:
		var more: float = gain * w.directorate.effects.political_power(id)   # AI in the offices of state
		if id == 0 and float(s.capital) < 100.0: w.directorate.effects.count("power", more)
		gain += more
	s.capital = clampf(float(s.capital) + gain, 0.0, 100.0)
	for role in s.ministers:
		var m: Dictionary = s.ministers[role]
		m.loyalty = clampf(move_toward(float(m.loyalty), float(s.mood[m.bloc]), dt * 0.05), 0.0, 100.0)
		if float(m.loyalty) < 30.0 and float(m.ambition) > 55.0 and randf() < dt / 150.0: _resign(id, role)
	if id == 0: _treasury(s, dt)
	else:
		_rival_treasury(id, s, dt)
		_edges[id] = bonuses(id)
	if not s.bill.is_empty() and w.game_time >= float(s.bill.next): _reading(id)
	var kind := regime(id)
	if kind == "autocracy":
		_plots(id, s, dt)
	else:
		if id == 0 and w.game_time >= float(s.next_vote) - 120.0 and not s.get("warned", false):
			s.warned = true
			w.hud.notice("ELECTION in two minutes. Polls: %d%%." % roundi(vote_share(0)))
		if w.game_time >= float(s.next_vote): _vote(id)
	if id == 0 and delegated("treasury") and w.economy != null:
		w.economy.tax_policy = "Levy" if w.economy.res.money < 150.0 and w.economy.happiness > 45.0 else ("Relief" if w.economy.happiness < 45.0 or w.economy.res.money > 4000.0 else "Standard")
	if id > 0 and s.bill.is_empty() and randf() < dt / 120.0: _rival_law(id)

func _treasury(s: Dictionary, dt: float) -> void:
	var due := budget_cost(0) * dt + float(s.debt) * INTEREST * dt
	if due <= 0.0:
		w.economy.res.money -= due
	elif w.economy.res.money >= due:
		w.economy.res.money -= due
		if float(s.debt) > 0.0 and w.economy.res.money > 600.0:
			var back: float = minf(float(s.debt), minf(PAY_BACK * dt, w.economy.res.money - 600.0))
			w.economy.res.money -= back
			s.debt = float(s.debt) - back
	else:
		s.debt = minf(6000.0, float(s.debt) + due - w.economy.res.money)
		w.economy.res.money = 0.0

## A rival pays for its state budget and its debts as you do, and looks it over about every ninety seconds: less of something when the
## money is short, more of what the times ask for when there is enough.
func _rival_treasury(id: int, s: Dictionary, dt: float) -> void:
	var n = w.market.ai_nation(id)
	if n == null or n.defeated: return
	var due := budget_cost(id) * dt + float(s.debt) * INTEREST * dt
	if due <= float(n.money):
		n.money -= due
		if float(s.debt) > 0.0 and float(n.money) > 600.0:
			var back: float = minf(float(s.debt), minf(PAY_BACK * dt, float(n.money) - 600.0))
			n.money -= back
			s.debt = float(s.debt) - back
	else:
		s.debt = minf(6000.0, float(s.debt) + due - float(n.money))
		n.money = 0.0
	if randf() > dt / 90.0: return
	var war: bool = not w.diplomacy.enemies_of(id).is_empty()
	if float(s.debt) > 50.0 or float(n.money) < 200.0:
		for l in ["aid", "intelligence", "infrastructure", "research", "welfare", "army"]:
			if int(s.budget[l]) > (0 if l in ["welfare", "army"] else -1):
				set_budget(l, int(s.budget[l]) - 1, id)
				return
	elif float(n.money) > 2200.0:
		var order: Array = ["army", "intelligence", "welfare"] if war else (["welfare", "infrastructure"] if approval(id) < 50.0 else []) + [Doctrine.home(w, id).budget, "research", "infrastructure", "welfare"]
		for l in order:
			if s.budget.has(l) and int(s.budget[l]) < 2:
				set_budget(l, int(s.budget[l]) + 1, id)
				return

## The player's bonuses change with the laws and the blocs: recomputed only when they do.
func _follow_player() -> void:
	var now := JSON.stringify(bonuses(0))
	if now == _told: return
	_told = now
	if w.research != null: w.research._recompute()
	if w.economy != null: w.economy.recalculate()

func _note(text: String) -> void:
	history.push_front([w.game_time, text])
	if history.size() > 12: history.pop_back()

func _resign(id: int, role: String) -> void:
	var m: Dictionary = state[id].ministers[role]
	please(m.bloc, -8.0, id)
	gain_capital(-8.0, id)
	if id == 0:
		if w.get("standoffs") != null: w.standoffs.trust(0, -3.0, "")
		w.hud.notice("%s, your minister for %s, resigns and tells the papers why. Political capital -8." % [m.name, MINISTERS[role][0]])
		_note("%s resigned" % m.name)
	state[id].ministers[role] = _candidate(id, BLOCS.keys()[randi() % BLOCS.size()])

# ---------------------------------------------------------------- the cabinet, the budget

const APPOINT_COST := 8.0
func appoint(role: String, bloc: String, id := 0) -> String:
	if not enabled: return "Politics are off in this match."
	if not _spend(id, APPOINT_COST): return "An appointment costs %d political power." % int(APPOINT_COST)
	var old: Dictionary = state[id].ministers[role]
	if old.bloc != bloc: please(old.bloc, -7.0, id)
	state[id].ministers[role] = _candidate(id, bloc)
	please(bloc, 9.0, id)
	return ""

func set_budget(line: String, step: int, id := 0) -> void:
	state[id].budget[line] = clampi(step, -2, 2)

## A favour to a bloc: political power for goodwill.
func court(bloc: String, id := 0) -> String:
	if not _spend(id, 12.0): return "A favour costs 12 political power."
	please(bloc, 16.0, id)
	return ""

# ---------------------------------------------------------------- laws

## How a bloc stands on a change of law: above 0 for, below against.
func stance(id: int, bloc: String, area: String, option: int) -> float:
	var now := float(LAWS[area][1][int(state[id].laws[area])][2].get(bloc, 0))
	var then := float(LAWS[area][1][option][2].get(bloc, 0))
	return then - now + (4.0 if bloc in coalition(id) else -1.0)

func odds(id: int, area: String, option: int, bought: Array = []) -> float:
	var ws := weights(id)
	var yes := 0.0
	var no := 0.0
	for b in ws:
		var v := 6.0 if b in bought else stance(id, b, area, option)
		if v >= 0.0: yes += ws[b] * minf(1.0, 0.35 + v / 12.0)
		else: no += ws[b] * minf(1.0, 0.35 - v / 12.0)
	return clampf(yes / maxf(yes + no, 0.01) + (0.15 if regime(id) == "autocracy" else 0.0), 0.05, 0.95)

func bill_cost(id: int, area: String, option: int) -> float:
	return 10.0 * absi(option - int(state[id].laws[area]))

func propose(area: String, option: int, id := 0) -> String:
	var s: Dictionary = state[id]
	if not enabled: return "Politics are off in this match."
	if not s.bill.is_empty(): return "Parliament is still debating %s." % LAWS[s.bill.area][0]
	if int(s.laws[area]) == option: return "That is the law already."
	if not _spend(id, bill_cost(id, area, option)): return "The bill costs %d political power." % int(bill_cost(id, area, option))
	s.bill = {"area": area, "option": option, "passed": 0, "failed": 0, "next": w.game_time + READING, "bought": []}
	return ""

## A bloc against the bill is brought round, for a price.
func compromise(bloc: String, id := 0) -> String:
	var s: Dictionary = state[id]
	if s.bill.is_empty(): return "There is no bill before parliament."
	if bloc in s.bill.bought: return "%s are with you already." % BLOCS[bloc][0]
	if not _spend(id, 10.0): return "A deal costs 10 political power."
	s.bill.bought.append(bloc)
	please(bloc, 5.0, id)
	return ""

## The bill becomes law tonight, by emergency decree.
func force(id := 0) -> String:
	var s: Dictionary = state[id]
	if s.bill.is_empty(): return "There is no bill before parliament."
	var price := 12.0 if regime(id) == "autocracy" else 30.0
	if not _spend(id, price): return "A decree costs %d political power." % int(price)
	please("citizens", -8.0 if regime(id) == "autocracy" else -20.0, id)
	if id == 0 and w.get("standoffs") != null: w.standoffs.trust(0, -3.0, "")
	_enact(id)
	return ""

func _reading(id: int) -> void:
	var b: Dictionary = state[id].bill
	b.next = w.game_time + READING
	if randf() < odds(id, b.area, int(b.option), b.bought): b.passed = int(b.passed) + 1
	else: b.failed = int(b.failed) + 1
	if int(b.passed) >= 3: _enact(id)
	elif int(b.failed) >= 3:
		state[id].bill = {}
		gain_capital(-3.0, id)
		if id == 0:
			w.hud.notice("The bill on %s is defeated after three readings." % str(LAWS[b.area][0]).to_lower())
			_note("Bill defeated: %s" % LAWS[b.area][0])

func _enact(id: int) -> void:
	var b: Dictionary = state[id].bill
	var words: String = LAWS[b.area][1][int(b.option)][0]
	state[id].laws[b.area] = int(b.option)
	state[id].bill = {}
	if id == 0:
		w.hud.notice("A new law: %s, %s." % [LAWS[b.area][0], words.to_lower()])
		_note("Law passed: %s" % words)

## A rival government legislates for its weakest bloc, or for its war.
func _rival_law(id: int) -> void:
	var s: Dictionary = state[id]
	var weakest: String = "army"
	for b in s.mood:
		if float(s.mood[b]) < float(s.mood[weakest]): weakest = b
	if not w.diplomacy.enemies_of(id).is_empty() and randf() < 0.5: weakest = "army"
	var best: Array = []
	var gain := 2.0
	for a in LAWS:
		if a == "nuclear": continue   # (not a matter for a quiet afternoon)
		for o in range(3):
			var v := float(LAWS[a][1][o][2].get(weakest, 0)) - float(LAWS[a][1][int(s.laws[a])][2].get(weakest, 0))
			if v > gain:
				gain = v
				best = [a, o]
	if not best.is_empty(): propose(best[0], best[1], id)
	var line: String = {"army": "army", "workers": "welfare", "regions": "infrastructure"}.get(weakest, "")
	if line != "" and int(s.budget[line]) < 1:
		for l in s.budget: s.budget[l] = 0
		s.budget[line] = 1

# ---------------------------------------------------------------- keeping office

func vote_share(id: int) -> float:
	return clampf(approval(id) * 0.65 + (w.support.value(id) if w.support != null else 60.0) * 0.3 + 3.0, 5.0, 95.0)

## A hybrid state counts the votes itself.
func rig() -> String:
	if regime(0) != "hybrid": return "Only a half-free state can bend its elections."
	if state[0].rigged: return "It is arranged."
	if not _spend(0, 15.0): return "Bending an election costs 15 political power."
	state[0].rigged = true
	return ""

func _vote(id: int) -> void:
	var s: Dictionary = state[id]
	s.next_vote = w.game_time + TERM
	s.warned = false
	var share := vote_share(id) + randf_range(-4.0, 4.0) + (15.0 if s.rigged else 0.0)
	if s.rigged and randf() < 0.45:
		please("citizens", -30.0, id)
		gain_capital(-20.0, id)
		if w.get("standoffs") != null: w.standoffs.trust(id, -15.0, "a stolen election")
		w.hud.notice("The rigged count is exposed. The streets fill; the world takes note.")
	s.rigged = false
	if share >= 50.0:
		s.won = int(s.won) + 1
		gain_capital(25.0, id)
		if id == 0:
			w.hud.notice("ELECTION WON with %d%%: political power +25." % roundi(share))
			_note("Election won, %d%%" % roundi(share))
		return
	s.lost = int(s.lost) + 1
	_new_government(id)
	if id == 0:
		w.hud.notice("ELECTION LOST with %d%%: a new coalition takes the ministries and repeals two laws. You stay on, with them." % roundi(share))
		_note("Election lost, %d%%" % roundi(share))
	else:
		w.diplomacy.change(0, id, 12.0 if w.diplomacy.rel(0, id) < 0.0 else -4.0)
		w.hud.notice("World news: %s votes its government out." % w.diplomacy.name_of(id))

func _new_government(id: int) -> void:
	var s: Dictionary = state[id]
	var angry: Array = BLOCS.keys()
	angry.sort_custom(func(a, b): return float(s.mood[a]) < float(s.mood[b]))
	var k := 0
	for role in s.ministers:
		s.ministers[role] = _candidate(id, angry[k % 3])
		k += 1
	var changed: Array = LAWS.keys().filter(func(a): return int(s.laws[a]) != 1)
	changed.shuffle()
	for a in changed.slice(0, 2): s.laws[a] = 1
	s.bill = {}
	s.capital = 25.0
	for b in angry.slice(0, 3): please(b, 18.0, id)

func _plots(id: int, s: Dictionary, dt: float) -> void:
	var anger := maxf(0.0, 30.0 - float(s.mood.army)) + maxf(0.0, 22.0 - float(s.mood.nationalists)) * 0.7
	if int(s.laws.security) == 2: anger *= 0.6
	var was: float = s.plot
	s.plot = clampf(float(s.plot) + (anger * 0.03 if anger > 0.0 else -0.4) * dt, 0.0, 100.0)
	if id == 0 and was < 50.0 and float(s.plot) >= 50.0: w.hud.notice("Officers are meeting without you. Win back the army or the nationalists, or there will be a coup.")
	if float(s.plot) < 100.0: return
	s.plot = 0.0
	s.lost = int(s.lost) + 1
	_new_government(id)
	s.capital = 5.0
	if id == 0:
		var lost: float = w.economy.res.money * 0.3
		w.economy.res.money -= lost
		if w.support != null: w.support.change(0, -10.0)
		w.hud.notice("COUP: a junta takes the ministries and $%d of the treasury. You govern on its terms." % int(lost))
		_note("Coup")
	else:
		var n = w.market.ai_nation(id)
		if n != null: n.money *= 0.6
		w.hud.notice("World news: a coup in %s." % w.diplomacy.name_of(id))

## A town won or lost moves the blocs (towns.capture_town).
func town_taken(_town: Dictionary, from: int, by: int, freed: bool) -> void:
	please("army", 9.0, by)
	please("nationalists", 14.0 if freed else 10.0, by)
	please("citizens", 6.0 if freed else 0.0, by)
	please("army", -8.0, from)
	please("nationalists", -14.0, from)
	please("regions", -12.0, from)

## Peace: "good" on favourable terms, humiliating otherwise.
func peace_made(id: int, good: float) -> void:
	please("workers", 8.0, id)
	please("citizens", 8.0, id)
	please("nationalists", clampf(good * 0.3, -24.0, 12.0), id)
	please("army", clampf(good * 0.2, -16.0, 8.0), id)

func capture() -> Dictionary:
	return {"state": state.duplicate(true), "history": history.duplicate(true)}

func restore(data: Dictionary) -> void:
	enabled = bool(w.match_config.get("politics", true))
	_told = ""
	history = data.get("history", []).duplicate(true)
	for id in range(w.map.nations.size()):
		state[id] = _fresh(id)
		var saved: Dictionary = data.get("state", {}).get(str(id), {})
		for k in saved:
			if state[id].get(k) is Dictionary and k != "bill": state[id][k].merge(saved[k], true)
			else: state[id][k] = saved[k].duplicate(true) if saved[k] is Dictionary else saved[k]
		for a in state[id].laws: state[id].laws[a] = clampi(int(state[id].laws[a]), 0, 2)
		for l in state[id].budget: state[id].budget[l] = int(state[id].budget[l])

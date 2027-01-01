extends RefCounted
## Espionage as a story with decisions (native/THREE-LEVELS.md, level 3), on top of the service in espionage.gd.
##
## Sources: a person inside a rival's government, army, industry or media. Each makes the operations of its field
## likelier, and tells its own things: a source in the army draws its attack plans on your theatre map.
## A large operation goes in three stages, each with a choice: how to get in, whether to strike, how to get out.
## An exposed operation leaves evidence with the other side; a caught foreign agent leaves some with you. Evidence is
## used once: in a crisis, before the UN, or quietly, for money.
## A caught agent can be jailed, swapped, or turned. Yours can be turned too, and only a counter-intelligence review finds it.

const Spy := preload("res://scripts/espionage.gd")
const FIELDS := {
	"government": ["Government", ["assassinate", "cyberAttack", "falseFlag"], "Its fears and its next crisis"],
	"army": ["Army", ["sabotage", "armRebels", "proxyCell", "deception"], "Its attack plans, drawn on the Region map"],
	"industry": ["Industry", ["stealFunds", "stealTech", "shipping"], "Its treasury and its laboratories"],
	"media": ["Media", ["influence"], "Its people's mood; your evidence travels further"],
}
const PLACE_COST := 220.0
const PLACE_TIME := 50.0
const BIG := ["influence", "cyberAttack", "stealFunds", "stealTech", "sabotage", "shipping", "proxyCell", "armRebels", "falseFlag", "deception", "assassinate"]
const LURE := 180.0            # seconds a deceived army believes it
const LURE_ASK := 30.0         # and how long it waits for you to name the town
const WAY_IN := {"quiet": ["Quietly", 0.10, 1.5, "+10% success, half as long again"], "fast": ["Quickly", -0.06, 0.55, "Nearly twice as fast, -6%"], "bribe": ["With money", 0.08, 1.0, "$180, +8%, and a paper trail"]}
const WAY_OUT := {"clean": ["By the back door", 0.55, 0.55, "Slow and safe"], "burn": ["Burn the network", 0.15, 0.8, "Network -15; the agents come home"], "blame": ["Leave a false trail", 0.9, 0.35, "The other side may blame a third nation"]}

var w: Node
var sources := {}            # nation -> {field: {strength, burnt_until}}
var placing: Array = []      # {nation, field, agent, ends}
var running: Array = []      # {op, nation, role, stage, ends, edge, exposure, escape, roll, trail}: keyed to an espionage mission by lead agent
var evidence: Array = []     # yours: {on, what, weight, t}
var against: Array = []      # theirs on you
var moles := {}              # nation -> true: it reads your army's plans
var held: Array = []         # foreign agents in your prison: {of, t}
var doubles := {}            # nation -> misled attempts left
var turned := {}             # your agent id -> the nation that owns them now
var lured := {}              # nation -> {at: [x, y, z], until}: it expects you there (ai_command.threatened)
var luring := {}             # nation -> when the staff names the town itself
var _t := 0.0

func _init(world: Node) -> void:
	w = world

func enabled() -> bool:
	return w.get("politics") == null or w.politics.enabled

func has_source(nation: int, field: String) -> bool:
	return float(sources.get(nation, {}).get(field, 0.0)) > 0.0

func sees_plans(nation: int) -> bool:
	return has_source(nation, "army") or int(doubles.get(nation, 0)) > 0

func field_of(op: String) -> String:
	for f in FIELDS:
		if op in FIELDS[f][1]: return f
	return ""

# ---------------------------------------------------------------- sources

func place(nation: int, field: String) -> String:
	var spy: Node = w.espionage
	if not spy.has_agency(): return "Build an Intelligence Agency first."
	if has_source(nation, field): return "You have someone there."
	if placing.any(func(p): return int(p.nation) == nation and p.field == field): return "An agent is working on it."
	if spy.ready_agents().is_empty(): return "No agent is free."
	if not w.economy.pay({"money": PLACE_COST}): return "Finding a source costs $%d." % int(PLACE_COST)
	var a: Dictionary = spy.ready_agents()[0]
	a.status = "deployed"
	placing.append({"nation": nation, "field": field, "agent": int(a.id), "ends": spy.clock + PLACE_TIME})
	return ""

func _placed(p: Dictionary) -> void:
	var spy: Node = w.espionage
	var nation: int = int(p.nation)
	var a: Dictionary = spy._agent(int(p.agent))
	var chance := clampf(0.55 + float(spy.network.get(nation, 0.0)) * 0.004 - spy.counter_spy(nation) + 0.06 * (int(a.get("skill", 1)) - 1), 0.1, 0.92)
	if not a.is_empty():
		a.status = "recovering"
		a.ready_at = spy.clock + 25.0
	if randf() < chance:
		sources.get_or_add(nation, {})[p.field] = 1.0
		spy.intel[nation] = minf(100.0, float(spy.intel.get(nation, 0.0)) + 10.0)
		w.hud.notice("A source in the %s of %s: %s." % [str(FIELDS[p.field][0]).to_lower(), w.diplomacy.name_of(nation), str(FIELDS[p.field][2]).to_lower()])
	else:
		spy.heat[nation] = minf(100.0, float(spy.heat.get(nation, 0.0)) + 12.0)
		w.hud.notice("Nobody in the %s of %s would talk." % [str(FIELDS[p.field][0]).to_lower(), w.diplomacy.name_of(nation)])

func _burn(nation: int) -> void:
	var known: Array = sources.get(nation, {}).keys()
	if known.is_empty(): return
	var f: String = known[randi() % known.size()]
	sources[nation].erase(f)
	w.hud.notice("Your source in the %s of %s has gone silent." % [str(FIELDS[f][0]).to_lower(), w.diplomacy.name_of(nation)])

# ---------------------------------------------------------------- an operation in three stages

## Begins `op` through the service (its costs, its team, its cooldown), but the ending is played out here.
func begin(op: String, nation: int, role := "", team := 1, agent := -1) -> String:
	var spy: Node = w.espionage
	if not op in BIG or not enabled(): return spy.run(op, nation, role, agent, -1.0, team)
	var before: int = spy.missions.size()
	var said: String = spy.run(op, nation, role, agent, -1.0, team)
	if spy.missions.size() == before: return said
	var m: Dictionary = spy.missions[-1]
	m.staged = true
	var span: float = float(m.ends) - spy.clock
	m.ends = 1.0e12
	var r := {"op": op, "nation": nation, "agent": int(m.agent), "stage": "in", "span": span, "ends": spy.clock + 40.0, "edge": 0.0, "exposure": 1.0, "escape": 1.0, "trail": false, "asked": false}
	running.append(r)
	_ask(r)
	return said

func mission_of(r: Dictionary) -> Dictionary:
	for m in w.espionage.missions:
		if m.get("staged", false) and int(m.agent) == int(r.agent) and str(m.op) == str(r.op): return m
	return {}

func chance(r: Dictionary) -> float:
	var spy: Node = w.espionage
	var m := mission_of(r)
	var lead := 1
	for id in spy.mission_agents(m): lead = maxi(lead, int(spy._agent(int(id)).get("skill", 1)))
	var turned_one: bool = spy.mission_agents(m).any(func(id): return int(turned.get(int(id), -1)) == int(r.nation))
	return clampf(spy.success_chance(str(r.op), int(r.nation), maxi(1, spy.mission_agents(m).size())) + (lead - 1) * float(spy.cfg.skillBonus) + float(r.edge) - (0.3 if turned_one else 0.0), 0.03, 0.97)

func _title(r: Dictionary) -> String:
	return "OPERATION · %s" % str(w.espionage.ops()[r.op].name).to_upper()

func _ask(r: Dictionary) -> void:
	r.asked = true
	var name: String = w.diplomacy.name_of(int(r.nation))
	match str(r.stage):
		"in":
			w.hud.choose(_title(r), "Stage one, the way into %s. The odds now: %d%%." % [name, roundi(chance(r) * 100.0)], WAY_IN.keys().map(func(k): return [WAY_IN[k][0], "", func(): go_in(r, k), WAY_IN[k][3]]))
		"strike":
			w.hud.choose(_title(r), "Stage two. The agents are in place in %s. The odds: %d%%." % [name, roundi(chance(r) * 100.0)], [
				["Strike", "good", func(): strike(r), "Now"], ["Wait", "", func(): wait(r), "Twenty-five seconds more: +7%, and more tracks"], ["Call it off", "", func(): call_off(r), "The agents come home; the money is spent"]])
		"out":
			w.hud.choose(_title(r), "Stage three. %s Now to get out of %s." % ["It is done." if float(r.roll) < float(r.odds) else "It went wrong.", name], WAY_OUT.keys().map(func(k): return [WAY_OUT[k][0], "", func(): go_out(r, k), WAY_OUT[k][3]]))

func go_in(r: Dictionary, how: String) -> void:
	if not r in running or r.stage != "in": return
	if how == "bribe":
		if w.economy.pay({"money": 180.0}): r.trail = true
		else: how = "quiet"
	r.edge = float(r.edge) + float(WAY_IN[how][1])
	r.stage = "waiting"
	r.ends = w.espionage.clock + float(r.span) * 0.75 * float(WAY_IN[how][2])

func wait(r: Dictionary) -> void:
	if not r in running or r.stage != "strike": return
	r.edge = float(r.edge) + 0.07
	r.exposure = float(r.exposure) * 1.3
	r.stage = "waiting"
	r.ends = w.espionage.clock + 25.0

func strike(r: Dictionary) -> void:
	if not r in running or r.stage != "strike": return
	r.odds = chance(r)
	r.roll = randf()
	r.stage = "out"
	r.ends = w.espionage.clock + 40.0
	_ask(r)

func call_off(r: Dictionary) -> void:
	running.erase(r)
	w.espionage.cancel_mission(int(r.agent))

func go_out(r: Dictionary, how: String) -> void:
	if not r in running or r.stage != "out": return
	running.erase(r)
	var spy: Node = w.espionage
	var m := mission_of(r)
	if m.is_empty(): return
	var nation: int = int(r.nation)
	if how == "burn": spy.network[nation] = maxf(0.0, float(spy.network.get(nation, 0.0)) - 15.0)
	m.odds = float(r.odds)
	m.roll = float(r.roll)
	m.escape = float(WAY_OUT[how][1])
	m.exposure = float(r.exposure) * float(WAY_OUT[how][2]) * (1.25 if r.trail else 1.0)
	m.ends = spy.clock + (12.0 if how == "clean" else 1.0)
	m.staged = false
	if how == "blame" and randf() < 0.5:
		var others: Array = range(1, w.diplomacy.n).filter(func(i): return i != nation and not w.diplomacy.defeated(i))
		if not others.is_empty(): w.diplomacy.change(nation, others[randi() % others.size()], -18.0)

func update(delta: float) -> void:
	_t += delta
	if _t < 0.5: return
	_t = 0.0
	var now: float = w.espionage.clock
	for nation in luring.keys():
		if w.game_time >= float(luring[nation]):   # no answer: the town farthest from your troops
			var towns := _far_first(nation)
			if towns.is_empty(): luring.erase(nation)
			else: lure(nation, towns[0])
	for p in placing.duplicate():
		if now >= float(p.ends):
			placing.erase(p)
			_placed(p)
	for r in running.duplicate():
		if mission_of(r).is_empty():
			running.erase(r)
			continue
		if now < float(r.ends): continue
		match str(r.stage):
			"in": go_in(r, "quiet")          # no answer: the service does it the safe way
			"waiting":
				r.stage = "strike"
				r.ends = now + 45.0
				_ask(r)
			"strike": strike(r)
			"out": go_out(r, "clean")

# ---------------------------------------------------------------- evidence

## Our operation came out (espionage._expose): the other side holds proof.
func exposed(nation: int, op: String) -> void:
	against.append({"by": nation, "what": op, "weight": 12.0 if op in ["assassinate", "armRebels", "falseFlag"] else 7.0, "t": w.game_time})
	if w.get("standoffs") != null: w.standoffs.trust(0, -4.0, "")
	if randf() < 0.4: _burn(nation)

func gather(nation: int, what: String, weight := 9.0) -> void:
	evidence.append({"on": nation, "what": what, "weight": weight, "t": w.game_time})
	if evidence.size() > 8: evidence.pop_front()

## "crisis", "un" or "money".
func use(piece: Dictionary, how: String) -> String:
	if not piece in evidence: return "That file is gone."
	var nation: int = int(piece.on)
	var name: String = w.diplomacy.name_of(nation)
	match how:
		"crisis": return w.standoffs.leak(piece)
		"un":
			evidence.erase(piece)
			for i in range(1, w.diplomacy.n):
				if i != nation and not w.diplomacy.defeated(i): w.diplomacy.change(i, nation, -float(piece.weight) * (1.3 if has_source(nation, "media") else 1.0))
			w.standoffs.trust(nation, -float(piece.weight), "")
			if w.un != null: w.un.table("evidence", nation, -1, 0, "espionage proved by documents", "condemn")
			return "The file on %s goes before the Security Council." % name
		"money":
			evidence.erase(piece)
			var n = w.market.ai_nation(nation)
			var sum: float = minf(float(n.money) if n != null else 0.0, 60.0 * float(piece.weight))
			if randf() < 0.7:
				if n != null: n.money -= sum
				w.economy.refund({"money": sum})
				w.diplomacy.change(0, nation, -6.0)
				return "%s pays $%d for a quiet drawer." % [name, int(sum)]
			w.diplomacy.change(0, nation, -14.0)
			return "%s would rather be exposed than pay." % name
	return ""

# ---------------------------------------------------------------- agents who change sides

## A foreign agent is caught in your country (espionage.enemy_attempt).
func caught(nation: int) -> void:
	gather(nation, "a captured agent's papers")
	if not enabled(): return
	held.append({"of": nation, "t": w.game_time})
	w.hud.choose("COUNTER-INTELLIGENCE", "An agent of %s sits in your cell. What becomes of them?" % w.diplomacy.name_of(nation), [
		["Jail", "", func(): pass, "Held for a swap, or for a trial"],
		["Swap", "good", func(): w.hud.notice(swap(nation)), "For one of yours in their hands"],
		["Turn", "", func(): w.hud.notice(turn(nation)), "They go home and work for you, if they do"]])

func swap(nation: int) -> String:
	for a in w.espionage.agents:
		if a.status == "captured" and int(a.captured_by) == nation:
			a.status = "recovering"
			a.ready_at = w.espionage.clock + 45.0
			a.captured_by = -1
			_free(nation)
			w.diplomacy.change(0, nation, 6.0)
			if randf() < 0.2: turned[int(a.id)] = nation
			return "Agent \"%s\" walks home across the bridge." % a.name
	_free(nation)
	w.diplomacy.change(0, nation, 9.0)
	return "%s holds none of yours. You send its agent home, and it is noted." % w.diplomacy.name_of(nation)

func turn(nation: int) -> String:
	_free(nation)
	if randf() < 0.6:
		doubles[nation] = 3
		return "The agent goes home with a story, and a second employer. You read %s's plans." % w.diplomacy.name_of(nation)
	return "The agent told their own service everything. %s knows how you asked." % w.diplomacy.name_of(nation)

func _free(nation: int) -> void:
	for h in held:
		if int(h.of) == nation:
			held.erase(h)
			return

# ---------------------------------------------------------------- deception

func towns_of(nation: int) -> Array:
	return w.towns.halls(nation) if w.get("towns") != null else []

## The false plans are in their hands (espionage._succeed): which town are they to believe in?
func deceived(nation: int) -> String:
	var name: String = w.diplomacy.name_of(nation)
	var towns := _far_first(nation)
	if towns.is_empty(): return "%s has the false plans, but nothing left to guard." % name
	luring[nation] = w.game_time + LURE_ASK
	w.hud.choose("DECEPTION · %s" % name.to_upper(), "Their staff is reading our false plans. Which town should they expect us at? Their guard and reserves will go there for three minutes.",
		towns.slice(0, 4).map(func(b): return [town_name(b), "", func(): lure(nation, b), "%d m from your nearest troops" % roundi(_from_us(b))]))
	return "%s believes the false plans. Choose the town it is to guard." % name

func town_name(b: Dictionary) -> String:
	return w.towns.name_of(b)

func _from_us(b: Dictionary) -> float:
	var near := INF
	for u in w.units:
		if int(u.owner) == 0 and not u.dead and u.dmg > 0.0 and not u.get("fly", false): near = minf(near, u.node.position.distance_to(b.root.position))
	return near if near < INF else w.start.distance_to(b.root.position)

func _far_first(nation: int) -> Array:
	var towns: Array = towns_of(nation).duplicate()
	var far := {}
	for b in towns: far[b.node] = _from_us(b)
	towns.sort_custom(func(a, b): return far[a.node] > far[b.node])
	return towns

## From now on `nation` expects you at `town`: its guard (ai_command.guard) and half of its idle troops go there.
func lure(nation: int, town: Dictionary) -> int:
	if not luring.has(nation) or town.dead: return 0
	luring.erase(nation)
	var at: Vector3 = town.root.position
	lured[nation] = {"at": [at.x, at.y, at.z], "until": w.game_time + LURE}
	var idle: Array = w.units.filter(func(u): return int(u.owner) == nation and w.divisions.fit(u) and u.dmg > 0.0 and w.ai.available(u) and u.target == null and u.get("enemy") == null and not u.has("division") and u.node.position.distance_to(at) > 60.0)
	idle.sort_custom(func(a, b): return a.node.position.distance_squared_to(at) < b.node.position.distance_squared_to(at))
	var go := idle.slice(0, ceili(idle.size() / 2.0))
	if not go.is_empty(): w.order_move(go, w.divisions._ground(at), true)
	w.hud.notice("%s moves %d units to %s, where it expects you. You have three minutes." % [w.diplomacy.name_of(nation), go.size(), town_name(town)], at)
	return go.size()

## The town where `nation` expects an attack because you told it so, or null.
func believes(nation: int) -> Variant:
	if not lured.has(nation): return null
	if w.game_time >= float(lured[nation].until):
		lured.erase(nation)
		return null
	var a: Array = lured[nation].at
	for b in towns_of(nation):
		if Vector2(b.root.position.x - a[0], b.root.position.z - a[2]).length() < 2.0: return b
	return null

## A hostile service's attempt meets your double agent first. True when it comes to nothing.
func misled(nation: int) -> bool:
	if int(doubles.get(nation, 0)) <= 0: return false
	doubles[nation] = int(doubles[nation]) - 1
	return true

## A finished counter-intelligence review (espionage._succeed).
func reviewed() -> void:
	var found: Array = turned.keys()
	for id in found:
		turned.erase(id)
		var a: Dictionary = w.espionage._agent(int(id))
		if not a.is_empty(): w.hud.notice("The review finds that Agent \"%s\" was turned. They answer to you again." % a.name)
	if not moles.is_empty():
		for n in moles: gather(int(n), "a mole in your general staff", 11.0)
		w.hud.notice("A mole in the general staff has been arrested. The papers name %s." % w.diplomacy.name_of(int(moles.keys()[0])))
		moles.clear()

## A dossier's army estimate, which a watched service may have been fed: the factor it is wrong by.
func planted(nation: int, quality: String) -> float:
	if not enabled() or quality == "high" or has_source(nation, "army") or randf() > 0.15: return 1.0
	return [0.5, 1.7][randi() % 2]

func capture() -> Dictionary:
	return {"sources": sources, "placing": placing, "running": running, "evidence": evidence, "against": against, "moles": moles, "held": held, "doubles": doubles, "turned": turned, "lured": lured, "luring": luring}.duplicate(true)

func restore(data: Dictionary) -> void:
	for f in ["placing", "running", "evidence", "against", "held"]: set(f, data.get(f, []).duplicate(true))
	for f in ["sources", "moles", "doubles", "turned"]:
		var into: Dictionary = get(f)
		into.clear()
		for k in data.get(f, {}):
			var v = data[f][k]
			into[int(k)] = v.duplicate(true) if v is Dictionary else (int(v) if f != "moles" else true)
	lured.clear()
	luring.clear()
	for k in data.get("lured", {}): lured[int(k)] = data.lured[k].duplicate(true)
	for k in data.get("luring", {}): luring[int(k)] = w.game_time + 2.0   # (the letter was not saved: the staff chooses)
	for list in [placing, running]:
		for x in list:
			x.nation = int(x.nation)
			x.agent = int(x.agent)
	for x in evidence: x.on = int(x.on)
	for r in running:
		if r.stage in ["in", "strike", "out"]: r.ends = w.espionage.clock + 6.0   # (the letter was not saved: the safe answer comes shortly)

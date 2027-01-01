extends SceneTree
## Plays one whole match for the balance work: the rivals as they are, and in your seat a steady player that pays for
## everything (workers build, factories queue, research and eras as usual), defends its towns, answers letters, and goes
## to war when it is strong enough. Nothing is given for free, so what it measures is what a player meets.
## Writes build/balance/<name>.json: how the match ended, one row a minute for every nation, and the news.
##   godot --headless --fixed-fps 10 --path . --script res://tools/balance-matches.gd -- name=a map=steppe players=4 level=normal seed=1 cap=3600
## Options: start=city|country|scratch (city), style=standard|defence|frontline, attack=<seconds before it starts a war; 0 never>, temper=war|careful|peace, speed of play is fixed at
## 0.1 s a step. tools/balance_matches.py runs many side by side and adds them up.
class QuietMenu extends "res://scripts/menu.gd":
	func load_settings() -> void: world.apply_ui_scale()
	func save_settings() -> void: pass

const Policies := preload("res://scripts/national_policies.gd")
const Powers := preload("res://scripts/faction_powers.gd")
const Ladder := preload("res://scripts/progression.gd")
const STEP := 3.0
var args := {}
var w: Node
var me := {"id": 0, "age": 0.0, "level": "normal", "money": 0.0}
var rows: Array = []
var news: Array = []
var said := 0
var planned_at := 0.0
var asked_at := -999.0
var planned := ""
var last_target = null
var sent_at := -999.0
var lost_units := {}
var seen := {}
var answers := {}

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=", true, 1)
		if kv.size() == 2: args[kv[0]] = kv[1]
	call_deferred("run")

func wait(seconds: float) -> void:
	var until: float = w.game_time + seconds
	var guard := 0
	while w.game_time < until and guard < 20000 and w.game_over == "":
		guard += 1
		await process_frame
		if paused: paused = false

func mine(key := "") -> Array:
	return w.buildings.filter(func(b): return b.owner == 0 and not b.dead and (key == "" or b.key == key))

# ---------------------------------------------------------------- building

## The next thing to build: a home when nobody can be recruited, what the next era asks for, else a rival's own plan.
func next_building() -> String:
	var eco: Node = w.economy
	var waiting := func(key: String) -> bool: return mine(key).any(func(b): return not b.built)
	var open := func(key: String) -> bool: return Ladder.building_blocked(w, 0, key) == "" and preload("res://scripts/national_variants.gd").builds(w, 0, key) and float(me.get("no_room", {}).get(key, 0.0)) <= w.game_time and not waiting.call(key)
	# The market sells what the mines dig: that is a young nation's income.
	for key in ["market", "extractor", "barracks", "school", "housing", "bank"]:
		if mine(key).is_empty() and open.call(key): return key
	if w.modes.active():   # dug in, and more than one place to train
		if mine("barracks").size() < 2 and open.call("barracks"): return "barracks"
		if mine("tankFactory").is_empty() and open.call("tankFactory"): return "tankFactory"
		if w.modes.style == "defence" and mine("bunker").size() < mini(2 + w.modes.wave / 2, 5) and open.call("bunker"): return "bunker"
	if eco.rates.get("food", 0.0) < 0.0 and open.call("farm"): return "farm"
	if eco.res.money > 5000.0 and mine("hospital").is_empty() and open.call("hospital"): return "hospital"   # towns, trade, schools, health and a reserve: the economic victory
	if eco.pop_used >= eco.pop_cap - 2 and open.call("housing"): return "housing"
	if eco.civilians > eco.civ_cap * 0.93 and open.call("cottage"): return "cottage"
	if mine("extractor").size() < 2 + w.research.era * 2 and open.call("extractor"): return "extractor"
	var learning: float = eco.provided("researchRate")
	if learning < 0.4 * float(w.towns.halls(0).size()):   # a state that wants the next era pays for its schools
		for key in ["university", "techPark", "library", "school"]:
			if open.call(key) and mine(key).size() < w.towns.halls(0).size(): return key
	var station: String = w.power_grid.wanted(0) if w.get("power_grid") != null else ""   # a capital short of light
	if station != "" and open.call(station): return station
	for r in w.research.era_requirements(w.research.era + 1):
		if float(r[1]) >= float(r[2]): continue
		var want: String = {"Village Centres": "villageCenter", "City Centres": "cityCenter", "Chip Fabs": "chipFab", "Universities": "university"}.get(str(r[0]), "")
		if str(r[0]).begins_with("Power"): want = "powerPlant"
		if str(r[0]).begins_with("Citizens"): want = "residential" if open.call("residential") else "cottage"
		if want != "" and open.call(want): return want
	return w.ai.pick_building(me)

func build() -> void:
	var sites: Array = mine().filter(func(b): return not b.built)
	for s in sites:
		if not w.units.any(func(u): return not u.dead and is_same(u.build_site, s)): w.call_worker(s)
	if sites.size() >= 3: return
	if planned == "":
		planned = next_building()
		planned_at = w.game_time
	if planned == "": return
	var cost: Dictionary = w.building_defs[planned].cost
	for res in cost:   # what no mine of ours digs is bought
		if res != "money" and w.economy.res.get(res, 0.0) < float(cost[res]) and w.economy.res.money > float(cost.get("money", 0.0)) * 0.6 + 150.0: w.market.buy(res, 25)
	if not w.economy.can_afford(cost):
		if w.game_time - planned_at > 90.0: planned = ""   # out of reach: think again
		return
	var home = w.ai.hq(0)
	var spot = null
	for hall in ([home] if home != null else []) + w.towns.halls(0).filter(func(h): return h.built and not is_same(h, home)):   # a full capital: the next town
		spot = w.ai.find_spot(me, hall, planned)
		if spot != null: break
	if spot == null or not w.build_site(planned, spot):
		if not me.has("no_room"): me.no_room = {}
		me.no_room[planned] = w.game_time + 90.0
		if planned == "hospital":   # every plot is taken: something the nation has twice makes way
			for key in ["park", "library", "warehouse", "cottage", "housing", "barracks"]:
				var spare: Array = mine(key).filter(func(b): return b.built)
				if spare.size() < 2: continue
				w.demolish(spare[-1], true)
				me.no_room.erase(planned)
				break
	planned = ""

## What the stores hold beyond a reserve goes to the market; winter gas is bought.
func trade() -> void:
	var eco: Node = w.economy
	for res in w.market.resources():
		var over: float = eco.res.get(res, 0.0) - {"food": 220.0, "iron": 150.0, "oil": 120.0, "gas": 400.0}.get(res, 80.0)
		if over >= 25.0: w.market.sell(res, 25)
	for res in ["iron", "oil", "silicon"]:   # a full purse and empty stores: nothing can be built or crewed
		if eco.res.money > 1500.0 and eco.res.get(res, 0.0) < 100.0 and res in w.market.resources(): w.market.buy(res, 50)
	# Gas for the winter, bought through the autumn (the last season is winter).
	var season: float = preload("res://scripts/daylight.gd").SEASON_LENGTH
	var year := fmod(w.game_time, season * 4.0)
	var left := season if year < season * 3.0 else season * 4.0 - year
	if year > season * 1.7 and eco.res.gas < minf(eco.caps.gas, eco.civilians * eco.HEATING * left * 1.1) and eco.res.money > 160.0: w.market.buy("gas", 50)
	for i in range(1, w.diplomacy.n):
		if w.diplomacy.defeated(i) or w.diplomacy.at_war(0, i): continue
		var r: float = w.diplomacy.rel(0, i)
		if not w.diplomacy.pact[0][i]:
			if r >= 20.0: w.diplomacy.propose_pact(i)
			elif r > -30.0 and eco.res.money > 900.0: w.diplomacy.gift(i)
		elif eco.res.get("iron", 0.0) > 100.0 and w.market.route_problem(i, "iron") == "": w.market.open_route(i, "iron", "export", 25)

## A full treasury at work (great_works.gd, recovery.gd, foreign_aid.gd): towns rebuilt, a great work or two, the Games, a friend helped.
func spend_wealth() -> void:
	if w.get("works") == null or args.get("works", "1") == "0" or not w.works.enabled(): return
	var eco: Node = w.economy
	var peace: bool = w.diplomacy.enemies_of(0).is_empty()
	# Works fill half of the reserve an economic victory asks for; the other half it then keeps in the treasury.
	var half: float = w.victory.reserve() * w.works.RESERVE_SHARE
	var spare: float = eco.res.money - (half + 500.0 if w.works.invested(0) >= half else 0.0)
	for s in w.recovery.needs(0):
		if not s.lots.is_empty() and eco.res.money > float(s.cost) + 1000.0: w.recovery.start(s.town, 0)
	if spare > 5000.0 and w.works.busy(0) < 2:
		for key in w.works.list(0):
			if w.works.blocked(0, key) != "": continue
			var spot = w.works.room_for(0, key)
			if spot != null and w.build_site(key, spot):
				news.append([int(w.game_time), "BOT begins " + key])
				return
		for b in w.works.standing(0):
			if w.works.extend_blocked(0, b.key) == "" and spare > w.works.extend_price(0, b.key) + 1500.0:
				w.works.extend(0, b.key)
				news.append([int(w.game_time), "BOT extends " + b.key])
				return
	if not peace or spare < 9000.0: return
	if w.works.fair_blocked(0) == "": w.works.host(0)
	for i in range(1, w.diplomacy.n):
		if not w.diplomacy.defeated(i) and w.diplomacy.rel(0, i) > 10.0 and w.aid.blocked(0, i, "package") == "" and spare > 9000.0: w.aid.package(0, i)

func link_towns() -> void:
	if w.get("power_grid") != null: w.power_grid.connect_isolated(0)   # a dark town: the cheapest line, as its button does
	var home = w.ai.hq(0)
	if home == null: return
	for b in mine():
		if b.built and b.def.get("settlement") != null and not b.get("supplied", true) and not is_same(b, home):
			var route: Array = w.logistics.plan(w.logistics.world_hex(home.root.position), w.logistics.world_hex(b.root.position), 0, "road")
			if route.size() > 1 and w.logistics.build(route, "road", 0): return

# ---------------------------------------------------------------- troops

func army() -> Array:
	return w.units.filter(func(u): return u.owner == 0 and not u.dead and float(u.dmg) > 0.0 and not u.get("naval", false) and not u.get("stowed", false) and w.ai.available(u))

func train() -> void:
	var eco: Node = w.economy
	var workers: int = w.units.filter(func(u): return u.owner == 0 and not u.dead and u.key == "worker").size()
	var home = w.ai.hq(0)
	if home != null and workers < mini(3 + mine().size() / 8, 8) and home.queue.is_empty(): w.queue_unit(home, "worker")
	var men := army().size()
	var war: bool = not w.diplomacy.enemies_of(0).is_empty()
	var keep: float = 0.0 if men < (8 if war else 5) else float(w.building_defs.get(planned, {"cost": {}}).cost.get("money", 0.0))
	if w.modes.active(): keep = minf(keep, 200.0)
	if eco.pop_used >= eco.pop_cap: return
	# Strong enough for anybody: the money goes to the country and to the reserve, as a person would do.
	var strongest := 0
	for i in range(1, w.diplomacy.n):
		if not w.diplomacy.defeated(i): strongest = maxi(strongest, int(w.diplomacy.army_strength(i)))
	if men >= 40 and men > strongest * 1.6: return
	for b in mine():
		if not b.built or b.queue.size() > 0 or is_same(b, home) or not b.get("supplied", true): continue
		var can: Array = b.def.get("trains", []).filter(func(k): return k != "worker" and float(w.unit_defs[k].dmg) > 0.0 and w.unit_allowed(0, k) and w.research.unit_locked(k) == "" and Ladder.unit_blocked(w, 0, k) == "")
		can = can.filter(func(k): return eco.can_afford(w.research.unit_cost(k, w.unit_defs[k].cost)) and eco.res.money - float(w.unit_defs[k].cost.get("money", 0.0)) >= keep)
		if not can.is_empty(): w.queue_unit(b, can[randi() % can.size()])

func reachable(from: Vector3, to: Vector3) -> bool:
	var path: PackedVector3Array = w.path_between(from, to)
	return not path.is_empty() and Vector2(path[-1].x - to.x, path[-1].z - to.z).length() < 30.0

func fight() -> void:
	var men := army()
	if men.is_empty(): return
	# At home first: whoever stands near a town of ours.
	for hall in w.towns.halls(0):
		for u in w.units:
			if u.dead or u.owner == 0 or not w.hostile(0, u.owner) or not u.node.visible: continue
			if u.node.position.distance_to(hall.root.position) > 75.0: continue
			var near: Array = men.filter(func(m): return m.get("enemy") == null and m.node.position.distance_to(hall.root.position) < 260.0 and w.effectiveness(m, u) > 0.0)
			if not near.is_empty(): w.order_move(near, u.node.position, true)
			return
	if w.modes.active():
		if w.modes.style == "frontline" and men.size() >= 5 and w.game_time - sent_at > 40.0:
			var goal: int = w.modes.next_for(0)
			if goal >= 0: w.order_move(men, w.modes.sectors[goal].at, true)
			sent_at = w.game_time
		return
	var home = w.ai.hq(0)
	var from: Vector3 = home.root.position if home != null else men[0].node.position
	var foes: Array = w.diplomacy.enemies_of(0)
	var start := float(args.get("attack", "900"))
	# An enemy across the water keeps nobody busy: a large idle army looks for a war it can walk to.
	var idle: bool = last_target == null and men.size() >= 40 and w.game_time - sent_at > 180.0
	if (foes.is_empty() or idle) and start > 0.0 and w.game_time > start and men.size() >= 14:
		seek_war(from, men.size(), foes)
		if foes.is_empty(): return
	if stop_winner(from, men.size(), foes): foes = w.diplomacy.enemies_of(0)
	if foes.is_empty() or w.game_time - sent_at < 60.0: return
	if last_target != null and (last_target.dead or not int(last_target.owner) in foes): last_target = null
	if last_target == null:
		if men.size() < 10: return
		var best := INF
		for f in foes:
			for h in w.towns.halls(f):
				var d: float = h.root.position.distance_to(from)
				if men.size() >= 40 and h.key == "hq": d *= 0.3   # strong enough for the capital itself
				if d < best and reachable(from, h.root.position):
					best = d
					last_target = h
	if last_target != null:
		if men.size() < 5:
			last_target = null
			w.order_move(men, w.start)
		else:
			w.order_move(men, last_target.root.position, true)
			w.towns.orders.mark(men, last_target)   # (a town falls only to those told to take it)
		sent_at = w.game_time

## War as the world expects it (disputes.gd): over a cause, or after a demand was refused. temper=peace never starts one, temper=careful only at two to one.
func seek_war(from: Vector3, men: int, foes: Array) -> void:
	if peaceful(): return
	var weak := -1
	var quarrel := -1
	for i in range(1, w.diplomacy.n):
		if w.diplomacy.defeated(i) or i in foes or w.diplomacy.allied(0, i) or w.ai.hq(i) == null: continue
		if w.diplomacy.army_strength(i) * (2.0 if str(args.get("temper", "")) == "careful" else 1.3) > men or not reachable(from, w.ai.hq(i).root.position): continue
		if w.disputes.cause(0, i) != "":
			if weak < 0 or w.diplomacy.army_strength(i) < w.diplomacy.army_strength(weak): weak = i
		elif w.standoffs.demand_blocked(i, ["reparations"]) == "" and (quarrel < 0 or w.disputes.heat(0, i) > w.disputes.heat(0, quarrel)): quarrel = i
	if weak > 0:
		news.append([int(w.game_time), "BOT war on %s over %s" % [w.diplomacy.name_of(weak), w.disputes.cause(0, weak)]])
		w.diplomacy.declare_war(0, weak)
	elif quarrel > 0 and men >= 20 and w.game_time > 1200.0 and w.game_time - asked_at > 300.0:
		asked_at = w.game_time
		news.append([int(w.game_time), "BOT demand on %s" % w.diplomacy.name_of(quarrel)])
		w.standoffs.demand(quarrel, ["reparations"])

## A rival's countdown to victory is a reason to march on its capital, whatever else is going on.
func stop_winner(from: Vector3, men: int, foes: Array) -> bool:
	if peaceful() or men < 30 or start_never(): return false
	for since in [w.victory.land_since, w.victory.tech_since, w.victory.economic_since]:
		for i in since:
			if int(i) == 0 or w.diplomacy.defeated(i) or w.ai.hq(i) == null or not reachable(from, w.ai.hq(i).root.position): continue
			if not i in foes:
				news.append([int(w.game_time), "BOT war on %s to stop its victory" % w.diplomacy.name_of(i)])
				w.diplomacy.declare_war(0, i)
			if last_target == null or not is_same(last_target, w.ai.hq(i)):
				last_target = w.ai.hq(i)
				sent_at = 0.0
			return true
	return false

func start_never() -> bool:
	return float(args.get("attack", "900")) <= 0.0

func peaceful() -> bool:
	return str(args.get("temper", "war")) == "peace"

## A quarrel with somebody stronger is talked over; so is every quarrel of a peaceful government.
func settle_quarrels() -> void:
	if w.modes.active(): return
	for i in range(1, w.diplomacy.n):
		if w.diplomacy.defeated(i) or w.disputes.heat(0, i) < (22.0 if peaceful() else 40.0): continue
		if (peaceful() or w.diplomacy.army_strength(i) > army().size()) and w.disputes.talks_blocked(i) == "": w.disputes.talks(i)

func sue() -> void:
	for f in w.diplomacy.enemies_of(0):
		if w.standoffs.score(0, f) < -12.0 and randf() < 0.3: w.standoffs.offer(f, [])

# ---------------------------------------------------------------- the desk

func answer() -> void:
	var box = w.hud._letter_box
	if box == null or not is_instance_valid(box) or box.is_queued_for_deletion(): return
	var text := ""
	for l in box.find_children("*", "Label", true, false): text += l.text + " "
	var pick := {}
	for b in box.find_children("*", "Button", true, false): pick[b.text] = b
	var strong := army().size()
	var other := 0
	for i in range(1, w.diplomacy.n):
		if text.contains(w.diplomacy.name_of(i)): other = i
	var weaker: bool = other > 0 and w.diplomacy.army_strength(other) > strong
	var want: Array = []
	if pick.has("Give way"): want = ["Offer half"] if weaker else ["Refuse"]
	elif pick.has("Go to war"): want = ["Back down"] if weaker or peaceful() else ["Go to war"]
	elif text.contains("TALKS WITH"): want = ["Agree"] if weaker or peaceful() else ["Refuse"]
	elif text.contains("non-aggression") and not peaceful() and not weaker: want = ["Decline"]
	elif pick.has("Sign"): want = ["Sign"] if weaker or w.standoffs.score(0, other) < 10.0 else ["Fight on"]
	elif pick.has("Keep order"): want = ["Keep order"]
	elif text.contains("tribute"): want = ["Accept"] if weaker else ["Decline"]
	elif text.contains("ceasefire"): want = ["Decline"] if not weaker and w.standoffs.score(0, other) > 20.0 else ["Accept"]
	elif pick.has("Accept"): want = ["Accept"]
	elif pick.has("Agree") and w.economy.res.money < 500.0: want = pick.keys().filter(func(k): return k != "Agree")
	for k in want + pick.keys():
		if pick.has(k):
			var said_title := text.left(60)
			answers[k] = int(answers.get(k, 0)) + 1
			news.append([int(w.game_time), "ANSWER %s: %s" % [k, said_title]])
			pick[k].pressed.emit()
			return

func study() -> void:
	var r: Node = w.research
	if r.queue.size() >= 3: return
	var open: Array = r.discoveries.keys().filter(func(k): return not k in r.queue and not r.done(k) and r.blocker(k) == "")
	open.sort_custom(func(a, b): return r.stage_points(a, 0) < r.stage_points(b, 0))
	if not open.is_empty(): r.enqueue(open[0])

# ---------------------------------------------------------------- the record

func read_news() -> void:
	# notice_log keeps the last 120 lines: remember the last one read.
	var log: Array = w.hud.notice_log
	var from := 0
	if said != 0:
		for i in range(log.size() - 1, -1, -1):
			if hash(log[i]) == said:
				from = i + 1
				break
	for i in range(from, log.size()): news.append([int(w.game_time), str(log[i]).substr(8)])
	if not log.is_empty(): said = hash(log[-1])

func count_losses() -> void:
	for u in w.units:
		if not u.dead: seen[u.node.get_instance_id()] = [u.owner, u.key, u]
	for id in seen.keys():
		if seen[id][2].dead:
			lost_units[seen[id][0]] = int(lost_units.get(seen[id][0], 0)) + 1
			seen.erase(id)

## The high command (high_command.gd; staff=no leaves it to deputies): the first candidates, and the chief's measure when it can be had.
## `command` notes every chief of every nation, and every measure.
var command: Array = []
var _chiefs := {}
func _command() -> void:
	var s: RefCounted = w.staff
	if args.get("staff", "yes") == "yes":
		for post in s.POSTS: if s.holder(0, post).is_empty() and s.price(s.offers[post][0]) <= w.economy.res.money * 0.3: s.appoint(post, 0)
		if s.plan_blocked(0) == "" and w.economy.res.money > 3000.0: s.approve(0)
	for id in s.desk:
		var g: Dictionary = s.holder(id, "chief")
		var now: String = "" if g.is_empty() else "%s, %s, skill %d, candour %d" % [g.name, g.school, g.skill, g.candour]
		if s.plan_on(id): now += ", " + s.desk[id].plan + " measure"
		if now != _chiefs.get(id, ""): command.append([int(w.game_time), id, now])
		_chiefs[id] = now

func row() -> Dictionary:
	var out := {"t": int(w.game_time), "nations": [], "quarrels": w.disputes.quarrels.keys().map(func(k): return [k, int(w.disputes.quarrels[k].heat)]), "policies": Policies.list(w).map(func(p): return [p.policy, p.by, p.at])}
	var shares: PackedFloat64Array = w.victory._land_shares() if w.victory != null else PackedFloat64Array()
	for id in range(w.map.nations.size()):
		var n = null if id == 0 else w.market.ai_nation(id)
		var halls: Array = w.towns.halls(id)
		var r := {"id": id, "name": w.diplomacy.name_of(id) if id > 0 else "You", "level": "" if id == 0 else n.level, "out": id > 0 and w.diplomacy.defeated(id),
			"army": w.diplomacy.army_strength(id), "buildings": w.buildings.filter(func(b): return b.owner == id and not b.dead).size(), "towns": halls.size(),
			"occupied": halls.filter(func(b): return w.towns.occupied(b)).size(), "unrest": snappedf(w.towns.unrest(id), 0.1),
			"blocks_held": w.buildings.filter(func(b): return b.owner == id and not b.dead and b.has("holder")).size(),
			"money": int(w.economy.res.money if id == 0 else n.money), "era": Ladder.era_of(w, id), "land": snappedf(shares[id], 0.001) if id < shares.size() else 0.0,
			"wars": w.diplomacy.enemies_of(id).size(), "power_income": snappedf(Powers.income_mult(w, id), 0.01), "power_production": snappedf(Powers.production_mult(w, id), 0.01),
			"town_income": snappedf(w.towns.income_mult(id), 0.01), "support": snappedf(w.support.value(id), 0.1) if w.support != null else 0.0, "lost": int(lost_units.get(id, 0))}
		if w.get("works") != null: r.merge({"works": w.works.standing(id).map(func(b): return b.key), "building": w.works.under_way(id).size(), "invested": int(w.works.invested(id)), "fund": int(w.works.fund.get(id, 0.0)), "fairs": int(w.works.fairs.get(id, {}).get("held", 0)), "aid": int(w.aid.given.get(id, 0.0)), "rebuilt": w.recovery.done.filter(func(e): return int(e[1]) == id).size()})
		if w.politics != null and w.politics.enabled:
			var s: Dictionary = w.politics.state[id]
			r.merge({"approval": snappedf(w.politics.approval(id), 0.1), "mood": s.mood.values().map(func(v): return int(v)), "politics_income": snappedf(w.politics.income_mult(id), 0.01),
				"won": s.won, "fell": s.lost, "plot": int(s.plot), "laws": s.laws.values(), "capital": int(s.capital), "debt": int(s.debt)})
		if w.standoffs != null: r.merge({"credibility": int(w.standoffs.credibility_of(id)), "influence": int(w.standoffs.influence[id])})
		if id == 0: r.merge({"rate": snappedf(w.economy.rates.money, 0.01), "ledger": w.economy.ledger.get("money", []).duplicate(true), "food": snappedf(w.economy.rates.food, 0.01), "citizens": int(w.economy.civilians), "happiness": int(w.economy.happiness), "discoveries": w.research.completed_count(), "research": snappedf(w.research.rate, 0.01), "pop": [w.economy.pop_used, w.economy.pop_cap], "res": w.economy.res.duplicate()})
		out.nations.append(r)
	if w.modes.active(): out.mode = {"wave": w.modes.wave, "attackers": w.modes.alive().size() if w.modes.style == "defence" else 0, "held": w.modes.held(0), "theirs": w.modes.held(w.modes.enemy)}
	return out

func run() -> void:
	var lv := str(args.get("level", "normal"))
	var cfg := {"map": args.get("map", "steppe"), "players": int(args.get("players", "4")), "nation": int(args.get("nation", "0")), "style": args.get("style", "standard"), "pace": 1.0, "levels": [lv, lv, lv, lv, lv, lv, lv]}
	if cfg.style == "standard": cfg.merge({"opening": "light", "progression": true, "start": args.get("start", "city")})   # as from the New Game screen
	if args.get("politics", "1") == "0": cfg.politics = false
	if args.has("rivals"): cfg.rivals = Array(str(args.rivals).split(",")).map(func(s): return int(s))
	set_meta("match_config", cfg)
	seed(int(args.get("seed", "1")))
	change_scene_to_file("res://world.tscn")
	for i in range(20000):
		await process_frame
		if current_scene != null and current_scene.get("menu") != null and current_scene.get("nav_ready") == true:
			w = current_scene
			break
	if w == null:
		print("BAL FATAL the world never became ready"); quit(2); return
	var old = w.menu
	w.menu = QuietMenu.new(); w.add_child(w.menu); w.menu.setup(w); old.queue_free()
	w.start_match(lv)
	w.menu.close()
	w.saves.autosave_every = 0
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 10
	seed(int(args.get("seed", "1")))
	me.level = lv
	var cap := float(args.get("cap", "3600"))
	var began := Time.get_ticks_msec()
	print("BAL START ", JSON.stringify(w.match_config), " ", w.ai.nations.map(func(n): return n.name))
	var tick := 0
	while w.game_time < cap and w.game_over == "":
		await wait(STEP)
		tick += 1
		me.age = w.game_time
		_command()
		me.tech = w.research.era * 2.0
		answer()
		build()
		train()
		fight()
		count_losses()
		read_news()
		if tick % 5 == 0:
			link_towns()
			study()
			trade()
			spend_wealth()
		if tick % 10 == 0:
			sue()
			settle_quarrels()
		if tick % 20 == 0:
			rows.append(row())
			var r: Dictionary = rows[-1]
			print("BAL T ", r.t, " [", planned, " ", mine().filter(func(b): return not b.built).map(func(b): return b.key), " ", str(w.economy.missing(w.building_defs[planned].cost)) if planned != "" else "", "]", " civil ", w.victory._civil_accounts()[0].services.keys(), " in $%.1f food %.1f pop %d/%d" % [w.economy.rates.money, w.economy.rates.food, int(w.economy.civilians), int(w.economy.civ_cap)], " wall ", (Time.get_ticks_msec() - began) / 1000, " ", r.nations.map(func(n): return "%s%s a%d b%d t%d $%d e%d w%d+%d f%d" % [n.name.left(6), "X" if n.out else "", n.army, n.buildings, n.towns, n.money, n.era, n.get("works", []).size(), n.get("building", 0), n.get("fund", 0)]))
	rows.append(row())
	read_news()
	var end := ""
	for l in w.hud._end_box.find_children("*", "Label", true, false) if w.hud.end_visible() else []: end += l.text + " "
	var result := {"name": args.get("name", "match"), "config": cfg, "level": lv, "seed": int(args.get("seed", "1")), "result": w.game_over, "end": end, "t": int(w.game_time),
		"wall": (Time.get_ticks_msec() - began) / 1000, "answers": answers, "command": command, "history": w.disputes.history, "rows": rows, "news": news}
	var dir := ProjectSettings.globalize_path("res://../../build/%s" % args.get("out", "balance"))
	DirAccess.make_dir_recursive_absolute(dir)
	var f := FileAccess.open("%s/%s.json" % [dir, result.name], FileAccess.WRITE)
	f.store_string(JSON.stringify(result)); f.close()
	print("BAL RESULT %s at %d s (%s), wall %d s" % [result.result if result.result != "" else "open", result.t, end, result.wall])
	quit(0)

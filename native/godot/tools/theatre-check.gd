extends SceneTree
## The theatre and world levels' rules: towns that change hands, provinces, occupation, mayors, divisions, home politics,
## crises, peace terms, staged espionage, and all of it through a save.
var passed := 0
var failed := 0
var w: Node

func ok(cond: bool, msg: String) -> void:
	if cond: passed += 1
	else: failed += 1
	print(("ok   " if cond else "FAIL ") + msg)

func _initialize() -> void: call_deferred("_run")

func ticks(n: int) -> void:
	for i in range(n): await physics_frame

func flat_spot(from: Vector3, clear_of := 70.0) -> Vector3:
	for ring in range(3, 40):
		for k in range(16):
			var p: Vector3 = from + Vector3(cos(k * TAU / 16.0), 0, sin(k * TAU / 16.0)) * ring * 8.0
			var clear := true
			for dx in range(-4, 5):
				for dz in range(-4, 5):
					var q := p + Vector3(dx * 5.0, 0, dz * 5.0)
					if not w.open_ground(q) or w.height_at(q.x, q.z) < 1.0: clear = false
			if clear and w.buildings.all(func(b): return b.root.position.distance_to(p) > clear_of): return p
	return from

func wipe() -> void:
	w.drills.clear()
	w.divisions.clear()
	for u in w.units: u.node.queue_free()
	w.units.clear()

func squad(n: int, at: Vector3, owner: int, key := "soldier") -> Array:
	var out := []
	for i in range(n): out.append(w.spawn_unit(key, at + Vector3((i % 6 - 3) * 2.6, 0, (i / 6) * 3.0), owner))
	return out

## Presses the letter's button with this label.
func answer(label: String) -> bool:
	var box = w.hud._letter_box
	if box == null: return false
	for b in box.find_children("*", "Button", true, false):
		if b.text == label:
			b.pressed.emit()
			return true
	return false

func drop_letters() -> void:
	w.hud._letters.clear()
	if w.hud._letter_box != null:
		w.hud._letter_box.queue_free()
		w.hud._letter_box = null

func _run() -> void:
	seed(11)
	set_meta("match_config", {"map": "island", "players": 3, "nation": 0, "style": "sandbox", "fog": false})
	change_scene_to_file("res://world.tscn")
	for _i in range(40000):
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true and current_scene.get("menu") != null:
			w = current_scene
			break
	w.start_match("normal")
	if w.menu.get("_root") != null: w.menu._root.hide()
	paused = false
	preload("res://tools/test_kit.gd").quiet(w, ["levels", "support"])
	await process_frame
	var t: RefCounted = w.towns
	var e: Node = w.economy
	e.res.money = 50000.0
	e.res.oil = 500.0
	Engine.time_scale = 4.0
	w.diplomacy.declare_war(0, 1)
	drop_letters()

	# ---- provinces
	ok(t.provinces.size() >= 6 and t.provinces.all(func(p): return p.name != ""), "the land has %d named provinces" % t.provinces.size())
	var land := 0
	for i in range(t.province_of.size()):
		if w.territory.terrain[i] != 0 and t.province_of[i] < 0: land += 1
	ok(land == 0, "every hex of land belongs to one")

	# ---- a town is taken
	wipe()
	var home: Vector3 = w.ai.hq(1).root.position
	var at := flat_spot(home + (w.start - home).normalized() * 70.0)
	var town: Dictionary = w.place_building("villageCenter", at, 1, true)
	at = town.root.position
	var farm: Dictionary = w.place_building("farm", w.logistics.hex_center(town.hex + Vector2i(1, 0)) if w.logistics.has_method("hex_center") else at + Vector3(22, 0, 0), 1, true)
	w.territory.tick()
	w.logistics.update_supply()
	var r: Dictionary = t.of(town)
	ok(r.founder == 1 and r.mayor.name != "" and r.groups.size() == 4, "a town has a name, a mayor and four groups (%s, %s)" % [r.name, r.mayor.name])
	var men := squad(5, at + Vector3(0, 0, 18), 0)
	await ticks(30)
	ok(men.all(func(u): return u.get("enemy") == null), "troops do not open fire on its homes unasked")
	ok(t.taking(town).is_empty(), "nor take it without the order")
	t.orders.mark(men, town)
	await ticks(30)
	ok(not t.taking(town).is_empty() and t.taking(town).by == 0, "alone in its centre they begin to take it")
	var guard: Dictionary = w.spawn_unit("tank", at + Vector3(14, 0, 14), 1)
	guard.dmg = 0.01
	guard.hp = 90000.0
	guard.max_hp = 90000.0
	var held: float = r.held
	for i in range(4): t._siege(town, 1.0)
	ok(r.held < held, "a defender in the centre stops it")
	guard.node.queue_free()
	w.units.erase(guard)
	for u in men: w.Tactics.drop(u)
	for i in range(60):
		if town.owner == 0: break
		t._siege(town, 1.0)
	ok(town.owner == 0 and farm.owner == 0 and not farm.dead, "it changes hands with its buildings standing")
	ok(w.territory.owner_of[w.territory.cell_of(at)] == 0, "and its land")
	ok(t.occupied(town) and r.resistance > 0.0, "it is occupied, and resents it (%d)" % int(r.resistance))
	var before: float = r.resistance
	ok(answer("Bring aid") and r.resistance < before, "the first decision sets the tone")
	ok(t.output_of(town) < 0.5, "military rule yields little")
	ok(t.set_policy(town, "autonomy") == "" and t.output_of(town) < 0.4, "autonomy yields less")
	for i in range(200): t._occupation(town, 2.0)
	ok(r.compliance >= 60.0 and r.resistance < 12.0, "and buys loyalty (compliance %d, resistance %d)" % [r.compliance, r.resistance])
	r.resistance = 80.0
	r.compliance = 0.0
	r.policy = "exploit"
	var army: int = w.units.size()
	for i in range(900):
		t._occupation(town, 2.0)
		r.resistance = 90.0
	ok(w.units.any(func(u): return u.get("partisan", false)) or town.hp < town.max_hp, "exploitation breeds armed cells (%d new)" % (w.units.size() - army))
	w.politics.state[0].laws.occupied = 0
	ok(t.annex(town) != "", "the law can forbid annexation")
	w.politics.state[0].laws.occupied = 2
	ok(t.annex(town) == "" and not t.occupied(town), "or allow it")
	r.founder = 1
	r.policy = "military"

	# ---- it is taken back
	wipe()
	t.capture_town(town, 1)
	ok(town.owner == 1 and not t.occupied(town), "its founder liberates it: no occupation")
	town.hp = town.max_hp
	r.mayor.loyalty = 5.0
	town.supplied = false
	men = squad(16, at + Vector3(0, 0, 40), 0)
	var agreed := false
	for i in range(30):
		r.asked = -999.0
		if t.summon(town) == "" and town.owner == 0:
			agreed = true
			break
	ok(agreed and r.resistance < 40.0, "a cut-off town with a faithless mayor surrenders whole when summoned")
	drop_letters()

	# ---- the people of a town
	var hall: RefCounted = t.hall
	var cap: Dictionary = w.buildings.filter(func(b): return b.owner == 0 and b.key == "hq")[0]
	var c: Dictionary = t.of(cap)
	ok(hall.decree(cap, "production") == "" and hall.production(cap) > 1.2, "war production speeds a town's factories")
	hall.decree(cap, "curfew")
	ok(hall.decree(cap, "market") != "", "two decrees at a time")
	hall.decree(cap, "curfew")
	var units: int = w.units.size()
	hall.decree(cap, "draft")
	ok(w.units.size() == units + 3, "an emergency draft raises three squads")
	for i in range(140): hall._live(cap, c, 2.0)
	ok(c.groups.workers < 40.0 and c.groups.families < 45.0, "and the town pays for it (workers %d, families %d)" % [c.groups.workers, c.groups.families])
	c.groups.workers = 10.0
	c.erase("strike_until")
	hall._live(cap, c, 2.0)
	var works: Dictionary = {"key": "tankFactory", "owner": 0, "root": cap.root, "def": {"settlement": null}, "dead": false}
	ok(float(c.get("strike_until", 0.0)) > w.game_time and hall.production(works) == 0.0, "angry workers strike")
	c.groups.workers = 60.0
	hall.ask(3, cap)
	ok(answer("Promise") and c.has("promise"), "a request can be bought off with a promise")
	w.game_time += 400.0
	before = c.groups.families
	hall._promise(cap, c)
	ok(not c.has("promise") and c.groups.families < before and hall.promises_broken == 1, "a broken one is remembered")
	hall.ask(0, cap)
	ok(answer("Agree") and float(c.get("rest_until", 0.0)) > w.game_time, "agreeing to a pause slows the factories for a while")
	c.seated = -999.0
	hall.elect(cap)
	ok(c.mayor.chosen == "elected", "a mayor can be elected")

	# ---- divisions
	wipe()
	drop_letters()
	town.owner = 0
	t.capture_town(town, 1)
	var dv: RefCounted = w.divisions
	var field := flat_spot(w.start)
	men = squad(10, field, 0)
	var d: Dictionary = dv.form(men)
	ok(not d.is_empty() and dv.members(d).size() == 10, "ten men become the %s" % d.get("name", "?"))
	ok(dv.form(squad(2, field, 0)).is_empty(), "two do not")
	var look: Dictionary = dv.estimate(d, "attack", at)
	ok(look.eta > 5.0 and look.odds > 0.0, "a plan is estimated before it is given (%d s, odds %d%%)" % [look.eta, look.odds * 100])
	ok(dv.command(d, "attack", at) == "" and not d.plan.is_empty() and men[0].target == null, "an attack is a plan first")
	for i in range(120): dv._live(d, dv.members(d), 1.0)
	ok(is_equal_approx(d.prep, dv.PREP_MAX), "two minutes of preparation are worth 20%%")
	ok(dv.execute(d) == "" and men[0].target != null and dv.damage_mult(men[0]) > 1.15, "then it goes, and hits harder")
	d.org = 10.0
	for u in men: u.enemy = null
	dv._live(d, dv.members(d), 1.0)
	ok(d.order == "defend", "an exhausted attack stops")
	dv.command(d, "reserve")
	for u in men: u.target = null
	before = d.org
	dv._live(d, dv.members(d), 10.0)
	ok(d.org > before + 8.0, "the reserve recovers fast")
	w.generals = preload("res://scripts/generals.gd").new(w)
	var g: Dictionary = w.generals._new(0, "Gen. Test", ["fortress", "gunner"])
	w.generals.assign(g, men[0])
	men[9].node.position = men[0].node.position + Vector3(90, 0, 0)
	ok(w.generals.taken_mult(men[9]) < 0.9, "a general's traits reach the whole division, however far")
	dv._live(d, dv.members(d), 1.0)
	w.units.erase(men[0])
	men[0].dead = true
	dv._live(d, dv.members(d), 1.0)
	ok(dv.silent(d) and dv.command(d, "defend", at) != "", "with its headquarters gone it takes no orders for a minute")
	# Encircled.
	wipe()
	var foe := squad(6, field, 1)
	for u in foe: u.dmg = 0.001
	var fd: Dictionary = dv.form(foe, 1)
	for k in range(24): w.spawn_unit("soldier", field + Vector3(cos(k * TAU / 24.0), 0, sin(k * TAU / 24.0)) * 42.0, 0)
	dv._surrounded(fd, foe)
	ok(fd.cut, "a ring of troops cuts a division off")
	for i in range(200):
		if fd.supply <= 1.0: break
		dv._live(fd, dv.members(fd), 1.0)
	fd.org = 10.0
	ok(fd.supply < 5.0 and dv.surrender_chance(fd, 0) > 0.5, "it starves (surrender %d%%)" % (dv.surrender_chance(fd, 0) * 100))
	for i in range(20):
		fd.asked = -999.0
		if dv.demand_surrender(fd) == "": break
	ok(not fd in dv.all, "and lays down its arms")
	wipe()
	foe = squad(8, w.ai.hq(1).root.position + Vector3(0, 0, 40), 1)
	ok(dv.ai_attack(1, foe, cap) and not dv.of(1).is_empty() and not dv.of(1)[0].plan.is_empty(), "a rival prepares its attacks as a division")
	dv.of(1)[0].ready_at = 0.0
	dv._rivals_watch()
	ok(dv.of(1)[0].plan.is_empty() and foe[0].target != null, "and launches them")

	# ---- home politics
	var p: RefCounted = w.politics
	ok(p.weights(0).size() == 6 and p.approval(0) > 30.0, "six blocs, and an approval of %d" % p.approval(0))
	p.state[0].capital = 100.0
	ok(p.propose("welfare", 2) == "" and p.propose("press", 1) != "", "one bill at a time")
	for b in p.BLOCS: p.compromise(b)
	p.state[0].capital = 100.0
	for i in range(8):
		if p.state[0].bill.is_empty(): break
		p._reading(0)
	ok(p.state[0].laws.welfare == 2 and p.bonuses(0).get("happiness", 0.0) >= 5.0, "a bill with every bloc behind it passes, and changes the nation")
	p.propose("conscription", 2)
	ok(p.force() == "" and p.state[0].laws.conscription == 2, "a decree skips parliament")
	ok(p.want(0, "citizens") < p.want(0, "army"), "citizens hate what the army loves")
	p.set_budget("army", 2)
	ok(p.budget_cost(0) > 0.0, "a larger budget costs money")
	p.set_budget("army", 0)
	var kind: String = p.regime(0)
	for b in p.BLOCS: p.state[0].mood[b] = 5.0
	w.support.support[0] = 5.0
	if kind != "autocracy":
		p._vote(0)
		ok(p.state[0].lost == 1 and w.game_over == "", "an angry nation votes its government out, and the match goes on")
	else:
		p.state[0].plot = 99.9
		p._plots(0, p.state[0], 1.0)
		ok(p.state[0].lost == 1 and w.game_over == "", "an angry army takes over, and the match goes on")
	for b in p.BLOCS: p.state[0].mood[b] = 70.0
	w.support.support[0] = 70.0

	# ---- crises and peace
	var s: RefCounted = w.standoffs
	drop_letters()
	s.influence[0] = 100.0
	w.diplomacy.nap[0][2] = false
	w.diplomacy.nap[2][0] = false
	ok(s.demand(2, ["reparations"]) == "" and s.crisis.stage == "manoeuvre", "a demand opens a crisis, not a war")
	ok(not w.diplomacy.at_war(0, 2), "nobody shoots yet")
	var easy: float = s.yield_chance()
	s.mobilise()
	ok(s.yield_chance() > easy, "troops at the border add weight")
	w.rings.gather(2, "test", 10.0)
	ok(s.leak(w.rings.evidence[0]) != "" and w.rings.evidence.is_empty(), "evidence is spent once")
	s.crisis.until = 0.0
	s._crisis(w.game_time)
	ok(s.crisis.stage == "locked" and s.mobilise() != "Your army moves to the border.", "then the positions lock")
	before = s.credibility_of(0)
	s._refused()
	ok(answer("Back down") and s.credibility_of(0) < before and s.crisis.is_empty(), "backing down costs credibility")
	s.credibility[0] = 50.0
	before = 50.0
	w.diplomacy.set_score(0, 2, 0.0)
	w.diplomacy.declare_war(0, 2)
	ok(s.credibility_of(0) < before - 10.0, "so does war without warning")
	w.diplomacy.make_peace(0, 2)
	wipe()
	squad(12, field, 0)
	squad(3, w.ai.hq(1).root.position + Vector3(0, 0, 40), 1)
	var stood: float = s.score(0, 1)
	t.capture_town(town, 0)
	drop_letters()
	ok(s.score(0, 1) > stood + 10.0, "a town taken counts in the war score (%d)" % s.score(0, 1))
	ok(s.peace_chance(1, []) > s.peace_chance(1, ["regime"]), "the more you ask, the less they sign")
	var cells: int = t.provinces_of(0).size()
	s.conclude(0, 1, ["province", "towns", "reparations"])
	ok(not w.diplomacy.at_war(0, 1) and town.owner == 0, "peace is made on terms")
	ok(t.provinces_of(0).size() >= cells, "and a province comes with it (%d, then %d)" % [cells, t.provinces_of(0).size()])
	s.influence[0] = 100.0
	s.guarantee(2)
	ok(s.deters(1, 2) or s.credibility_of(0) <= 45.0, "a believed guarantee deters")
	drop_letters()
	s.credibility[0] = 50.0
	w.diplomacy.set_score(1, 2, -20.0)
	w.diplomacy.declare_war(1, 2)
	ok(answer("Look away") and s.credibility_of(0) < 32.0, "and a broken one is dear")
	s.draw_line(2, "border")
	var intruder: Dictionary = w.spawn_unit("soldier", w.start + Vector3(0, 0, 25), 2)
	s._lines(w.game_time)
	ok(s.red_lines[0].get("crossed", false), "a red line notices who crosses it")
	intruder.node.queue_free()
	w.units.erase(intruder)

	# ---- espionage in stages
	var spy: Node = w.espionage
	var ring: RefCounted = w.rings
	e.res.money = 50000.0
	drop_letters()
	w.place_building("intelAgency", flat_spot(w.start, 30.0), 0, true)
	w.logistics.update_supply()
	for b in w.buildings:
		if b.key == "intelAgency": b.supplied = true
	for i in range(4): spy.recruit()
	ok(ring.place(2, "army") == "", "an agent looks for a source")
	for i in range(12):
		if ring.has_source(2, "army"): break
		if ring.placing.is_empty():
			for a in spy.agents: a.status = "ready"
			ring.place(2, "army")
		ring._placed(ring.placing.pop_back())
	ok(ring.sees_plans(2), "one in the army shows its plans")
	for a in spy.agents: a.status = "ready"
	spy.network[2] = 80.0
	spy.intel[2] = 80.0
	drop_letters()
	ring.begin("sabotage", 2)
	ok(ring.running.size() == 1 and answer("Quietly") and ring.running[0].stage == "waiting", "an operation begins with a choice of way in")
	spy.clock += 200.0
	ring._t = 1.0
	ring.update(0.1)
	ok(ring.running[0].stage == "strike" and answer("Strike") and ring.running[0].stage == "out", "then the decision to strike")
	ok(answer("By the back door") and ring.running.is_empty(), "then the way out")
	spy.advance(20.0)
	ok(spy.missions.is_empty(), "and the service reports the result")
	drop_letters()
	ring.caught(2)
	ok(ring.evidence.size() >= 1 and ring.held.size() == 1 and answer("Turn"), "a caught agent can be turned, and leaves papers")
	ok(ring.held.is_empty(), "either way the cell is empty")

	# ---- through a save
	drop_letters()
	men = squad(5, field, 0)
	d = dv.form(men)
	dv.command(d, "attack", at)
	w.rings.sources.get_or_add(2, {}).army = 1.0   # (the agent caught above may have cost it)
	var kept: Dictionary = JSON.parse_string(JSON.stringify(w.saves.capture()))
	var name: String = r.name
	w.saves.restore(kept)
	var same: Array = w.towns.halls().filter(func(b): return w.towns.name_of(b) == name)
	ok(same.size() == 1 and same[0].owner == 0 and w.towns.of(same[0]).founder == 1, "a town keeps its name, founder and owner")
	ok(w.divisions.all.size() >= 1 and not w.divisions.of(0).is_empty() and w.divisions.members(w.divisions.of(0)[-1]).size() == 5 and w.divisions.of(0)[-1].plan.at is Vector3, "divisions keep their men and plans")
	ok(w.politics.state[0].laws.conscription is int and w.standoffs.credibility.size() == 3, "politics and credibility too")
	ok(w.rings.has_source(2, "army"), "and sources")
	kept.erase("deep")
	w.saves.restore(kept)
	ok(w.towns.provinces.size() >= 6 and w.politics.enabled, "a save from before all this opens")
	await ticks(200)

	# ---- a capital
	drop_letters()
	wipe()
	var capital: Dictionary = w.ai.hq(1)
	w.towns.capture_town(capital, 0)
	await ticks(10)
	ok(w.diplomacy.defeated(1), "a nation falls with its capital")
	print("THEATRE %s (%d passed, %d failed)" % ["PASS" if failed == 0 else "FAIL", passed, failed])
	quit(0 if failed == 0 else 1)

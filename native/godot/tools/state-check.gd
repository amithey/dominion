extends SceneTree
## Ministers with more work (ministers.gd), national companies (companies.gd), rivals that govern by the player's rules (regions.gd, home_politics.gd).
var passed := 0
var failed := 0
var w: Node

func _initialize() -> void: call_deferred("run")

func ok(good: bool, what: String) -> void:
	if good: passed += 1
	else: failed += 1
	print(("ok   " if good else "FAIL ") + what)

func texts(node: Node, out := []) -> Array:
	for c in node.get_children():
		if c is Label or c is Button: out.append(c.text)
		texts(c, out)
	return out

func run() -> void:
	seed(7)
	set_meta("match_config", {"map": "continent", "players": 4, "nation": 0, "style": "standard", "opening": "light", "progression": true, "country": true})
	change_scene_to_file("res://world.tscn")
	for i in range(40000):
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true and current_scene.get("menu") != null:
			w = current_scene
			break
	if w.menu.get("_root") == null: w.menu.setup(w)
	w.start_match("normal"); w.menu._root.hide(); w.saves.autosave_every = 0
	preload("res://tools/test_kit.gd").quiet(w, ["levels"])
	paused = true
	w.logistics.update_supply()
	w.economy.recalculate()
	var p: RefCounted = w.politics
	p.enabled = true
	var m: RefCounted = w.ministers
	var s: Dictionary = p.state[0]
	w.economy.grant_test_resources()

	# --- ministers
	w.research.queue.clear()
	m.update(40.0)
	ok(w.research.queue.is_empty(), "a minister nobody trusts does nothing")
	s.delegate.industry = true
	for i in range(3): m.update(20.0)
	ok(w.research.queue.size() >= 1, "the minister for industry fills the research list (%s)" % str(m.said.get("industry", "")))
	s.delegate.industry = false
	w.research.queue.clear()
	m.update(40.0)
	ok(w.research.queue.is_empty(), "and stops the moment the work is taken back")
	var hurt: Dictionary = w.buildings.filter(func(b): return b.owner == 0 and b.built and not b.dead and b.key != "hq")[0]
	hurt.hp = hurt.max_hp * 0.5
	s.delegate.defence = true
	m.update(20.0)
	ok(hurt.repairing, "the minister of defence orders repairs")
	s.delegate.foreign = true
	w.market.routes.clear()
	w.diplomacy.set_flag(w.diplomacy.pact, 0, 1, true)
	var sea = w.water_near(w.start, 600)
	if sea != null: w.place_building("port", sea, 0, true)
	w.economy.recalculate()
	w.economy.res.oil = 0.0
	w.economy.rates.oil = -1.0
	m.update(60.0)
	ok(w.market.routes.any(func(r): return r.get("minister", false) and r.dir == "import"), "the foreign minister buys what is short (%s)" % str(m.said.get("foreign", "")))
	for r in w.market.routes: w.economy.res[r.res] = w.market.cap_of(r.res) * 0.9
	w.economy.rates.oil = 1.0
	var bought: int = w.market.routes.size()
	m.update(60.0)
	ok(w.market.routes.size() < bought, "and ends the route when there is enough")
	w.hud.zoom_ui.soon()

	# --- companies
	var c: RefCounted = w.companies
	var at: Vector3 = w.start + Vector3(60, 0, 60)
	var plants: Array = c.plants(0, "arms")
	while plants.size() < 2:
		var b: Dictionary = w.place_building("tankFactory", at + Vector3(30 * plants.size(), 0, 0), 0, true)
		b.supplied = true
		plants = c.plants(0, "arms")
	for b in plants: b.supplied = true
	w.economy.res.money = 30000.0
	ok(c.invest("arms") == "" and c.level(0, "arms") == 1 and w.economy.res.money == 28000.0, "a company is founded for $2,000")
	ok(c.earns(0, "arms") > 0.2, "it earns ($%.2f a second)" % c.earns(0, "arms"))
	ok(c.invest("arms") == "" and c.of(0).arms.has("growing"), "it is expanded")
	for i in range(61): c.update(1.0)
	ok(c.level(0, "arms") == 2, "a minute later it is larger")
	ok(w.research.bonus("costVehiclePct") < -0.03, "and vehicles are cheaper (%.0f%%)" % (w.research.bonus("costVehiclePct") * 100.0))
	var full: float = c.earns(0, "arms")
	for b in plants.slice(1): w.destroy_building(b)
	c.update(1.0)
	ok(c.earns(0, "arms") < full * 0.6, "a bombed plant costs it half of that")
	ok(w.budget_lines().any(func(l): return l[0] == "Your national companies") if w.has_method("budget_lines") else preload("res://scripts/budget.gd").lines(w).any(func(l): return l[0] == "Your national companies"), "it is a line in the budget")
	var back: Dictionary = JSON.parse_string(JSON.stringify(c.capture()))
	c.restore(back)
	ok(c.level(0, "arms") == 2, "a save keeps it")
	w.hud.open_works("companies")
	w.hud.refresh_side()
	var words: Array = texts(w.hud._side_rows)
	ok("National Arsenals" in words and "Invest" in words, "the window shows it")
	var n: Dictionary = w.ai.nations[0]
	n.money = 20000.0
	c.asleep = false
	c._rival[n.id] = 0.0
	c._rivals(0.1)
	c._rival[n.id] = 99.0
	ok(not c.of(n.id).is_empty() and n.money < 20000.0, "a rich rival founds one too (%s)" % str(c.of(n.id).keys()))
	c.asleep = true

	# --- rivals govern
	var g: RefCounted = w.regions
	n.money = 4000.0
	var spent := 0.0
	var halls: int = w.towns.halls(n.id).size()
	ok(halls >= 2, "the rival has towns (%d)" % halls)
	var t0 := Time.get_ticks_usec()
	for i in range(150):
		n.money = maxf(n.money, 1000.0)
		w.game_time += 5.0
		var had: float = n.money
		g._rivals(5.0)
		spent += had - n.money
	var took := float(Time.get_ticks_usec() - t0) / 150000.0
	var mine: Array = g.plans.values().filter(func(x): return int(x.get("owner", 0)) == n.id)
	ok(not mine.is_empty() and spent > 100.0, "its regions get a share of its income ($%d in 750 s)" % spent)
	ok(mine.any(func(x): return not x.built.is_empty()) or w.buildings.any(func(b): return b.owner == n.id and b.get("mayor", false)), "and its mayors build (%.1f ms a turn)" % took)
	ok(g.list(0).all(func(r): return r.centre.owner == 0), "yours are not mixed with them")
	var r: Dictionary = p.state[n.id]
	n.money = 5000.0
	for l in r.budget: r.budget[l] = 0
	for i in range(400): p._rival_treasury(n.id, r, 2.0); n.money = 5000.0
	ok(r.budget.values().any(func(v): return v > 0), "rich, it spends more (%s)" % str(r.budget))
	var was: float = p.budget_cost(n.id)
	for i in range(400): n.money = 0.0; p._rival_treasury(n.id, r, 2.0)
	ok(p.budget_cost(n.id) < was and float(r.debt) > 0.0, "poor, it owes and cuts ($%.1f to $%.1f a second)" % [was, p.budget_cost(n.id)])
	g.restore(JSON.parse_string(JSON.stringify(g.capture())))
	ok(g.plans.values().any(func(x): return x.owner == n.id), "a save keeps their regions")
	print("STATE %s: %d passed, %d failed" % ["PASS" if failed == 0 else "FAIL", passed, failed])
	quit(0 if failed == 0 else 1)

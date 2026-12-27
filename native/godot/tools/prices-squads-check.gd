extends SceneTree
## Real prices, a market of its own for every nation, interceptors that cost what they cost, and foot soldiers who are trained,
## paid for, fight, fall and are replaced as squads (prices.gd, squads.gd).
const Prices := preload("res://scripts/prices.gd")
const Squads := preload("res://scripts/squads.gd")
const Costs := preload("res://scripts/war_costs.gd")
const Profile := preload("res://scripts/national_profile.gd")
const Registry := preload("res://scripts/nation_registry.gd")
var w: Node
var failures := 0

func check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok: failures += 1

func total(cost: Dictionary) -> float:
	return Prices._weighed(cost)

func _initialize() -> void: call_deferred("run")

func as_nation(owner: int, id: String) -> void:
	w.map.nations[owner].id = id

func spot_from(at: Vector3, near: float, far: float) -> Vector3:
	for ring in range(int(near), int(far), 3):
		for i in range(24):
			var p := at + Vector3(ring, 0, 0).rotated(Vector3.UP, i * TAU / 24.0)
			if w.open_ground(p) and w.height_at(p.x, p.z) > 1.0: return p
	return at

func run() -> void:
	set_meta("match_config", {"map": "island", "players": 3, "nation": 0, "style": "sandbox"})
	change_scene_to_file("res://world.tscn")
	for i in range(40000):
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true and current_scene.get("menu") != null:
			w = current_scene
			break
	w.start_match("easy")
	w.menu.close()
	w.saves.autosave_every = 0
	seed(20261227)
	tables()
	markets()
	rounds()
	await production()
	await losses()
	screens()
	print("PRICES_SQUADS %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)

func tables() -> void:
	var missing := []
	for id in Registry.column("id"):
		for table in [Prices.SOLDIERS, Prices.LEVEL]:
			if not table.has(id): missing.append(id)
	check(missing.is_empty(), "every nation has its soldiers and its price level %s" % str(missing))
	var unpriced := []
	for key in w.unit_defs:
		if Prices.generic(key) <= 0.0 and total(w.unit_defs[key].get("cost", {})) > 0.0 and key != "worker": unpriced.append(key)
	check(unpriced.is_empty(), "every unit that is bought has a real price %s" % str(unpriced))
	var wrong := []
	for key in Prices.NATIONAL:
		for id in Prices.NATIONAL[key]:
			if not Prices.SOLDIERS.has(id): wrong.append(id)
	for id in Prices.IMPORTS:
		for group in Prices.IMPORTS[id]:
			if Prices.IMPORTS[id][group] != "" and not Prices.SOLDIERS.has(Prices.IMPORTS[id][group]): wrong.append(id)
	check(wrong.is_empty(), "the tables name nations that exist %s" % str(wrong))
	var order := ["soldier", "apc", "tank", "helicopter", "jet", "stealthFighter", "corvette", "destroyer", "carrier"]
	var rising := true
	for i in range(1, order.size()):
		rising = rising and total(w.unit_defs[order[i]].cost) > total(w.unit_defs[order[i - 1]].cost)
	check(rising, "prices rise as in life, from a rifle squad to an aircraft carrier")
	var before: float = total(w.unit_defs.tank.cost)
	Prices.apply(w)
	check(is_equal_approx(before, total(w.unit_defs.tank.cost)), "applied twice, prices change once")

func markets() -> void:
	var tank := {}
	var squad := {}
	var time := {}
	for id in ["usa", "germany", "russia", "china", "israel", "iran"]:
		as_nation(1, id)
		tank[id] = Prices.factor(w, 1, "tank")
		squad[id] = Prices.factor(w, 1, "soldier")
		time[id] = Prices.seconds(id, "soldier")
	check(tank.germany > tank.usa and tank.usa > tank.russia and tank.russia > tank.china, "a tank: Germany, then the United States, Russia, China")
	check(squad.usa > squad.israel and squad.israel > squad.russia and squad.russia > squad.iran, "a rifle squad: the United States, Israel, Russia, Iran")
	check(time.israel > time.usa and time.usa > time.russia * 2.0, "training: Israel longest, Russia less than half the American time")
	as_nation(0, "germany")
	as_nation(1, "uk")
	as_nation(2, "usa")
	w.diplomacy.set_flag(w.diplomacy.war, 1, 2, false)
	w.diplomacy.set_score(1, 2, 0.0)
	var friend: float = Prices.factor(w, 1, "stealthFighter")
	w.diplomacy.set_score(1, 2, -60.0)
	var cold: float = Prices.factor(w, 1, "stealthFighter")
	w.diplomacy.set_flag(w.diplomacy.war, 1, 2, true)
	var war: float = Prices.factor(w, 1, "stealthFighter")
	check(friend < cold and cold < war, "a British F-35 costs more when Washington is cold, and most at war with it")
	check(is_equal_approx(Prices.factor(w, 1, "destroyer"), Prices.home_factor("uk", "destroyer")), "a ship built at home does not care")
	w.diplomacy.set_flag(w.diplomacy.war, 1, 2, false)
	w.diplomacy.set_score(1, 2, 0.0)
	check(is_equal_approx(Profile.cost_mult(w, 1, "tank"), Prices.factor(w, 1, "tank") * float(Profile.of(w, 1).get("unit_costs", {}).get("tank", Profile.of(w, 1).get("costs", {}).get("armor", 1.0)))), "the rivals pay their own nation's price")
	var circle := []
	for id in Registry.column("id"):
		as_nation(1, id)
		for res in w.market.resources():
			if w.market.quote(res, 10, true, 1) <= w.market.quote(res, 10, false, 1) * Profile.trade_mult(w, 1): circle.append(id + " " + res)
	check(circle.is_empty(), "nobody can buy and sell in a circle for profit %s" % str(circle))
	as_nation(1, "saudi")
	var saudi: float = w.market.local_price("oil", 1)
	as_nation(1, "south_korea")
	check(saudi < 1.0 and w.market.local_price("oil", 1) > 1.0, "oil is cheaper in Saudi Arabia and dearer in South Korea")

func rounds() -> void:
	as_nation(0, "usa")
	var thaad: float = Prices.intercept(w, 0, "abmLauncher", "ballistic")
	var patriot: float = Prices.intercept(w, 0, "samSite", "ballistic")
	check(thaad > patriot and patriot > Prices.intercept(w, 0, "irisT") and Prices.intercept(w, 0, "irisT") > Prices.rocket_round() and Prices.rocket_round() > Prices.intercept(w, 0, "laserAD"), "THAAD, Patriot, IRIS-T, Tamir, laser: %.0f, %.0f, %.0f, %.1f, %.2f" % [thaad, patriot, Prices.intercept(w, 0, "irisT"), Prices.rocket_round(), Prices.intercept(w, 0, "laserAD")])
	check(Prices.intercept(w, 0, "aegisCruiser", "ballistic") > Prices.intercept(w, 0, "aegisCruiser", "cruise"), "an Aegis ship fires its dear round at what comes from space")
	var battery: Dictionary = w.spawn_unit("samLauncher", spot_from(w.start, 20, 60), 0)
	w.economy.res.money = 5000.0
	var had: float = w.economy.res.money
	check(Costs.shot(w, battery, "sam") and absf(had - w.economy.res.money - patriot * Prices.AIR_SHARE) < 0.5, "a Patriot fired at an aircraft takes $%.0f from the treasury" % (patriot * Prices.AIR_SHARE))
	w.economy.res.money = 3.0
	check(not Costs.shot(w, battery, "sam"), "and is not fired without the money")
	w.economy.res.money = 50000.0
	w.kill(battery, true)

func production() -> void:
	as_nation(0, "usa")
	for res in w.economy.res: w.economy.res[res] = 5000.0
	var hq: Dictionary = w.buildings.filter(func(b): return b.owner == 0 and b.key == "hq")[0]
	var barracks: Dictionary = w.place_building("barracks", spot_from(hq.root.position, 26, 90), 0, true)
	barracks.built = true
	barracks.supplied = true
	var before: int = w.units.filter(func(u): return u.owner == 0 and u.key == "soldier").size()
	var money: float = w.economy.res.money
	w.queue_unit(barracks, "soldier")
	check(barracks.queue.size() == 1, "one order at the barracks")
	var paid: float = money - w.economy.res.money
	barracks.queue_prog = 0.999
	for i in range(30):
		barracks.supplied = true
		w.update_training(0.2)
	var squads: Array = w.units.filter(func(u): return u.owner == 0 and u.key == "soldier")
	check(squads.size() == before + 1, "one order, one squad")
	var squad: Dictionary = squads[-1]
	check(Squads.men(squad) == 9 and int(squad.squad) == 9, "of nine men, all at once (paid $%d)" % int(paid))
	check(w.unit_defs.soldier.name == "Rifle Squad", "and it is called a squad")
	as_nation(1, "germany")
	var ten: Dictionary = w.spawn_unit("soldier", spot_from(squad.node.position, 12, 40), 1)
	check(Squads.men(ten) == 10, "a German squad is ten")
	w.kill(ten, true)
	await process_frame

func losses() -> void:
	var hq: Dictionary = w.buildings.filter(func(b): return b.owner == 0 and b.key == "hq")[0]
	hq.supplied = true
	var squad: Dictionary = w.spawn_unit("soldier", spot_from(hq.root.position, 18, 50), 0)
	squad.hp = squad.max_hp * 0.5
	check(Squads.men(squad) == 5, "half its health is five men of nine")
	check(Squads.fire(squad) < 0.8 and Squads.fire(squad) > 0.6, "who fire %d%% of what nine do" % roundi(Squads.fire(squad) * 100))
	var gun: Dictionary = w.spawn_unit("mortarTeam", spot_from(hq.root.position, 24, 55), 0)
	gun.hp = gun.max_hp * 0.3
	check(is_equal_approx(Squads.fire(gun), 1.0), "a mortar fires as before while a man is left to serve it")
	w.kill(gun, true)
	squad.last_hit = w.game_time
	check(not w.squads.can_join(squad), "nobody joins a squad under fire")
	squad.last_hit = -100.0
	squad.enemy = null
	var money: float = w.economy.res.money
	for i in range(7): w.squads.update(1.0)
	check(Squads.men(squad) == 6 and w.economy.res.money < money, "beside the headquarters a man joins after six seconds, for $%.0f" % (money - w.economy.res.money))
	check(w.squads.describe([squad]).contains("6 of 9"), "the card says: " + w.squads.describe([squad]))
	for i in range(60): w.squads.update(1.0)
	check(Squads.men(squad) == 9 and squad.hp <= squad.max_hp, "and in the end the squad is whole")
	var whole: float = float(w.research.unit_cost("soldier", w.unit_defs.soldier.cost).money)
	check(money - w.economy.res.money < whole * 0.62, "for its share of the price, not a squad's")
	squad.node.position += Vector3(4000, 0, 0)
	squad.hp = squad.max_hp * 0.5
	for i in range(8): w.squads.update(1.0)
	check(Squads.men(squad) == 5, "far from any post nobody joins")
	squad.node.position -= Vector3(4000, 0, 0)
	w.economy.res.money = 0.0
	for i in range(8): w.squads.update(1.0)
	check(Squads.men(squad) == 5, "nor without the money")
	w.economy.res.money = 50000.0
	var worker: Dictionary = w.spawn_unit("worker", spot_from(hq.root.position, 20, 50), 0)
	check(not worker.has("squad"), "a worker is one man")
	# A rival's squads fill up the same way, out of its own treasury.
	var home = null
	for b in w.buildings:
		if b.owner == 1 and b.key == "hq": home = b
	if home != null:
		home.supplied = true
		var theirs: Dictionary = w.spawn_unit("soldier", spot_from(home.root.position, 18, 50), 1)
		theirs.hp = theirs.max_hp * 0.4
		theirs.enemy = null
		var nation = w.market.ai_nation(1)
		nation.money = 3000.0
		var men: int = Squads.men(theirs)
		for i in range(7): w.squads.update(1.0)
		check(Squads.men(theirs) > men and nation.money < 3000.0, "a rival's squad is filled from its own treasury")
	await process_frame

func screens() -> void:
	as_nation(0, "uk")
	as_nation(1, "usa")
	check(Prices.card(w, 0, "soldier").contains("8 men, 28 weeks"), "card: " + Prices.card(w, 0, "soldier"))
	check(Prices.card(w, 0, "stealthFighter").contains("United States"), "card: " + Prices.card(w, 0, "stealthFighter"))
	w.hud.toggle_panel("market", true)
	w.hud.refresh_side()
	var words := ""
	for l in w.hud._side_rows.find_children("*", "Label", true, false): words += l.text + "\n"
	check(words.contains("28 weeks") and words.containsn("interceptors") and words.containsn("arms market"), "the market window shows the nation's own prices")

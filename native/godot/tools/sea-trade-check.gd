extends SceneTree
## Freighters that can be sunk, raiders and escorts (merchants.gd), mines at sea (war_tools.gd).
var passed := 0
var failed := 0
var w: Node

func _initialize() -> void: call_deferred("run")

func ok(good: bool, what: String) -> void:
	if good: passed += 1
	else: failed += 1
	print(("ok   " if good else "FAIL ") + what)

func until(what: Callable, most: float) -> bool:
	var end: float = w.game_time + most
	while w.game_time < end:
		if what.call(): return true
		await process_frame
	return what.call()

func afloat(near: Vector3, off := Vector3.ZERO) -> Vector3:
	var p = w.water_near(near + off, 120, 2.5)
	return p if p != null else near

func run() -> void:
	seed(5)
	set_meta("match_config", {"map": "island", "players": 3, "nation": 0, "style": "sandbox"})
	change_scene_to_file("res://world.tscn")
	for i in range(40000):
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true and current_scene.get("menu") != null:
			w = current_scene
			break
	w.start_match("easy"); w.menu.close(); w.saves.autosave_every = 0
	preload("res://tools/test_kit.gd").quiet(w, ["trade ships"])
	w.ai.nations.map(func(n): n.budget = 0.0)
	var m: RefCounted = w.merchants
	Engine.time_scale = 4.0
	var WT := preload("res://scripts/war_tools.gd")
	var d: Node = w.diplomacy
	w.economy.grant_test_resources()
	var sea: Vector3 = w.water_near(w.start, 400)
	var port: Dictionary = w.place_building("port", sea, 0, true)
	d.set_flag(d.pact, 0, 1, true)
	w.economy.recalculate()
	var army: int = d.army_strength(0)
	print("  ", w.market.open_route(1, "iron", "export", 25))
	w.market.tick()
	w.traffic_ctrl._sync()
	var mine: Array = m.ships(0)
	ok(mine.size() == 1, "a route by sea has a freighter, a real ship")
	if mine.is_empty(): quit(1); return
	var ship: Dictionary = mine[0]
	ok(is_equal_approx(d.army_strength(0), army) and w.Picking != null and not w.saves.capture().units.any(func(u): return u.key == "freighter"), "she is no part of the army and the save keeps her apart")
	var from: Vector3 = ship.node.position
	await until(func(): return ship.node.position.distance_to(from) > 15.0, 30.0)
	ok(ship.node.position.distance_to(from) > 15.0 and w.is_water(ship.node.position), "she sails with her cargo")
	# --- escort
	var guard: Dictionary = w.spawn_unit("corvette", afloat(ship.node.position, Vector3(40, 0, 20)), 0)
	ok(m.order_escort([guard], ship) == 1 and guard.trade.duty == "escort", "a warship is told to escort her")
	await until(func(): return guard.node.position.distance_to(ship.node.position) < 40.0, 40.0)
	ok(guard.node.position.distance_to(ship.node.position) < 40.0, "and keeps beside her (%.0f m)" % guard.node.position.distance_to(ship.node.position))
	# --- saves
	var data: Dictionary = JSON.parse_string(JSON.stringify(m.capture()))
	var s_was: float = w.traffic_ctrl.vehicles[ship.merchant].s
	ship.hp = 300.0
	data.way[ship.merchant].hp = 300.0
	m.restore(data)
	w.traffic_ctrl._sync()
	ship = m.ships(0)[0]
	ok(absf(w.traffic_ctrl.vehicles[ship.merchant].s - s_was) < 1.0 and is_equal_approx(ship.hp, 300.0) and m.ships(0).size() == 1 and guard.has("trade"), "a save brings back where she was, her damage and her escort")
	# --- sunk
	w.kill(guard)
	w.market.tick()
	ok(w.market.routes[0].shipment != null, "a cargo is at sea")
	var lost: int = w.market.lost
	ship.last_by = 2
	w.damage(ship, 5000.0, {"owner": 2, "key": "destroyer", "dead": false, "covert": true})
	ok(ship.dead and w.market.routes[0].shipment == null and w.market.lost == lost + 1, "sunk, and her cargo is gone with her")
	w.market.tick(); w.traffic_ctrl._sync()
	ok(m.ships(0).is_empty() and str(w.market.routes[0].status).begins_with("Ship lost"), "the route waits for another ship")
	w.market.routes[0].no_ship_until = w.game_time
	w.traffic_ctrl._sync()
	ok(m.ships(0).size() == 1, "and another sails")
	w.market.sabotaged = 1
	w.market.tick(); w.market.routes[0].shipment.eta = 0.5; w.market.tick()
	ok(m.ships(0).is_empty() and w.market.sabotaged == 0, "saboteurs sink the ship, not a number")
	# --- a rival's trade
	var home: Dictionary = w.buildings.filter(func(b): return b.owner == 1 and b.key == "hq")[0]
	w.place_building("port", w.water_near(home.root.position, 400), 1, true)
	m._lanes_of_rivals(); w.traffic_ctrl._sync()
	var theirs: Array = m.ships(1)
	ok(theirs.size() == 1 and not m.cut_off(1), "a rival with a harbour has a freighter too")
	if theirs.is_empty(): quit(1); return
	var prey: Dictionary = theirs[0]
	var nation: Dictionary = w.ai.nations.filter(func(n): return n.id == 1)[0]
	d.set_flag(d.pact, 0, 1, false)
	d.set_flag(d.war, 0, 1, true)
	nation.money = 5000.0
	var raider: Dictionary = w.spawn_unit("destroyer", afloat(prey.node.position, Vector3(60, 0, 60)), 0)
	ok(m.order_raid([raider]) == 1 and is_same(raider.enemy, prey), "a raider goes for the nearest enemy freighter")
	raider.dmg *= 6.0
	await until(func(): return prey.dead, 90.0)
	ok(prey.dead and m.cut_off(1) and nation.money < 5000.0, "she is sunk: the rival loses money, and the world market is closed to it")
	w.traffic_ctrl._sync()
	ok(m.ships(1).is_empty(), "no new ship while it waits")
	ok(m.end([raider]) == 1 and not raider.has("trade"), "the raid can be called off")
	# --- mines
	var spot: Vector3 = afloat(raider.node.position, Vector3(30, 0, 0))
	var money: float = w.economy.res.money
	ok(not WT.order_sea_mine(w, [raider], w.start), "no sea mines on land")
	ok(WT.order_sea_mine(w, [raider], spot), "a warship sails to lay mines")
	await until(func(): return WT.sea_fields(w, 0) == 1, 60.0)
	ok(WT.sea_fields(w, 0) == 1 and w.economy.res.money <= money - WT.SEA_MINE_COST + 60.0, "and lays them there")
	var field: Dictionary = WT.state(w).fields.filter(func(f): return f.kind == "sea")[0]
	var hp: float = raider.hp
	var victim: Dictionary = w.spawn_unit("destroyer", field.at, 1)
	victim.dmg = 0.0
	raider.dmg = 0.0
	hp = victim.hp
	await until(func(): return victim.hp < hp, 3.0)
	ok(victim.hp < hp and int(field.charges) == WT.SEA_MINE_CHARGES - 1, "an enemy ship over them is struck (%d of %d left)" % [int(victim.hp), int(hp)])
	w.kill(victim)
	WT.restore(w, JSON.parse_string(JSON.stringify(WT.capture(w))))
	ok(WT.sea_fields(w, 0) == 1, "a save keeps the field")
	var theirs2 := WT.lay_quiet(w, 1, afloat(raider.node.position, Vector3(-60, 0, 30)), "sea")
	var sweeper: Dictionary = w.spawn_unit("gunboat", afloat(theirs2.at, Vector3(28, 0, 0)), 0)
	await until(func(): return not theirs2 in WT.state(w).fields, 15.0)
	ok(not theirs2 in WT.state(w).fields and not sweeper.dead, "a gunboat finds enemy mines and sweeps them")
	var fleet: Array = [w.spawn_unit("corvette", afloat(raider.node.position, Vector3(-30, 0, -30)), 1)]
	ok(WT.mine_his_waters(w, nation, fleet, raider) and WT.sea_fields(w, 1) == 1, "a rival's task force lays mines too")
	# --- the card
	raider.dmg = 50.0
	w.hud._fill_launch([raider])
	var words: Array = w.hud._launch_row.find_children("*", "Button", true, false).map(func(b): return b.text)
	ok("Raid trade" in words and words.any(func(t): return t.begins_with("Lay sea mines")), "both orders are on a warship's card: " + str(words))
	print("SEA TRADE %s: %d passed, %d failed" % ["PASS" if failed == 0 else "FAIL", passed, failed])
	quit(0 if failed == 0 else 1)

extends SceneTree
## Kits for units already in service (refits.gd) and false plans that draw an army to the wrong town (spy_rings.gd).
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

func hit(u: Dictionary, by: Dictionary) -> float:
	var was: float = u.hp
	w.damage(u, 20.0, by)
	var took: float = was - u.hp
	u.hp = was
	u.last_hit = -100.0
	return took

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
	preload("res://tools/test_kit.gd").quiet(w, ["levels"])
	w.towns.asleep = false
	w.economy.grant_test_resources()
	var r: RefCounted = w.refits
	var at: Vector3 = w.start + Vector3(0, 0, 70)
	var works: Dictionary = w.place_building("tankFactory", at, 0, true)
	works.supplied = true
	var tank: Dictionary = w.spawn_unit("tank", at + Vector3(20, 0, 0), 0)
	var twin: Dictionary = w.spawn_unit("tank", at + Vector3(30, 0, 0), 0)
	var gun: Dictionary = w.spawn_unit("artillery", at + Vector3(20, 0, 14), 0)
	var far: Dictionary = w.spawn_unit("tank", at + Vector3(0, 0, 200), 0)
	w.Vet.set_xp(tank, tank.max_hp * 1.2)
	ok(r.offers([tank]).map(func(o): return o[0]) == ["sights", "armour", "cage"], "a tank by its factory is offered what a tank can use")
	ok(r.problem(far, "armour").begins_with("Bring it"), "one in the field is not")
	ok("guided" in r.offers([gun]).map(func(o): return o[0]), "a gun can have guided rounds")
	w.hud._fill_refits([tank])
	ok(w.hud._refit_row.visible and w.hud._refit_row.get_child_count() == 3, "three buttons on its card")
	var money: float = w.economy.res.money
	ok(r.order([tank], "armour") == 1 and w.economy.res.money < money, "the kit is paid for ($%d)" % int(tank.refitting.cost))
	ok(r.cancel([tank]) == 1 and absf(w.economy.res.money - money) < 30.0, "and the money comes back when it is stopped")
	r.order([tank], "armour")
	var hp: float = tank.max_hp
	tank.last_hit = w.game_time
	r._t = 1.0; r.update(0.0)
	ok(is_equal_approx(tank.refitting.left, r.TIME), "no work under fire")
	tank.last_hit = -100.0
	Engine.time_scale = 4.0
	await until(func(): return tank.has("refits"), 45.0)
	Engine.time_scale = 1.0
	ok(tank.get("refits", []) == ["armour"] and absf(tank.max_hp - hp * 1.18) < 0.1 and w.Vet.rank(tank) >= 1, "half a minute later it has more armour and its experience still")
	var drone := {"owner": 1, "key": "drone", "dead": true, "covert": true}
	var bare: float = hit(tank, drone)
	r.fit(tank, "cage")
	ok(absf(hit(tank, drone) / bare - 0.6) < 0.02, "a cage takes 40% off a drone's blow")
	ok(r.problem(tank, "sights").begins_with("No room"), "two kits and no more")
	w.conditions.night = 1.0
	w.conditions._eyes[0] = 0.0
	var dark: float = w.conditions.sight_mult(twin)
	r.fit(twin, "sights")
	ok(dark < 0.75 and w.conditions.sight_mult(twin) > 0.95, "thermal sights see by night (%.2f, then %.2f)" % [dark, w.conditions.sight_mult(twin)])
	w.conditions.night = 0.0
	r.order([gun], "guided")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(w.saves.capture()))
	var kept: Array = saved.units.filter(func(u): return not u.refits.is_empty() or not u.refitting.is_empty())
	ok(kept.size() == 3, "the save keeps the kits and the work in hand")
	# --- a rival
	var home: Dictionary = w.buildings.filter(func(b): return b.owner == 1 and b.key == "hq")[0]
	var yard: Vector3 = home.root.position + Vector3(0, 0, 60)
	var plant: Dictionary = w.place_building("tankFactory", yard, 1, true)
	plant.supplied = true
	var foe: Dictionary = w.spawn_unit("tank", yard + Vector3(18, 0, 0), 1)
	var nation: Dictionary = w.ai.nations.filter(func(n): return n.id == 1)[0]
	nation.money = 9000.0
	r.asleep = false
	r._rival[1] = 0.0
	r._rivals(0.1)
	ok(w.units.any(func(u): return u.owner == 1 and u.has("refitting")) and nation.money < 9000.0, "a rival refits its own and pays for it")

	# --- deception
	var rings: RefCounted = w.rings
	var spy: Node = w.espionage
	ok(spy.ops().has("deception") and "deception" in rings.BIG, "a deception plan is an operation in three stages")
	var towns: Array = rings.towns_of(1)
	for k in range(6):
		if towns.size() >= 2: break
		var p: Vector3 = w.nearest_walkable(home.root.position + Vector3(cos(k), 0, sin(k)) * 150.0) if w.has_method("nearest_walkable") else home.root.position + Vector3(cos(k), 0, sin(k)) * 150.0
		w.place_building("villageCenter", p, 1, true)
		towns = rings.towns_of(1)
	ok(towns.size() >= 2, "the rival has towns to be mistaken about (%d)" % towns.size())
	var men := []
	for i in range(8): men.append(w.spawn_unit("soldier", home.root.position + Vector3(30 + i * 3, 0, 30), 1))
	w.diplomacy.set_flag(w.diplomacy.war, 0, 1, true)
	print("  ", spy._succeed("deception", 1, ""))
	ok(rings.luring.has(1), "it believes the plans: you choose the town")
	var post: Dictionary = rings._far_first(1)[0]
	if post.key == "hq": post = rings._far_first(1)[1]
	var goes: int = rings.lure(1, post)
	ok(goes > 0 and men.any(func(u): return u.target != null), "its idle troops march there (%d)" % goes)
	var Command := preload("res://scripts/ai_command.gd")
	ok(is_same(Command.threatened(w, 1), post), "and its guard expects you there")
	var back: Dictionary = JSON.parse_string(JSON.stringify(rings.capture()))
	rings.restore(back)
	ok(is_same(rings.believes(1), post), "a save keeps what it believes")
	rings.lured[1].until = w.game_time
	ok(rings.believes(1) == null, "three minutes later it knows better")
	print("REFITS_DECEPTION %s: %d passed, %d failed" % ["PASS" if failed == 0 else "FAIL", passed, failed])
	quit(0 if failed == 0 else 1)

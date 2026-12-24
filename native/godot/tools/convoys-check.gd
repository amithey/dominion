extends SceneTree
## Supply lorries: they drive the road in wartime, feed the town, can be ambushed and guarded (convoys.gd).
var passed := 0
var failed := 0
var w: Node = null

func ok(cond: bool, msg: String) -> void:
	if cond: passed += 1
	else: failed += 1
	print(("ok   " if cond else "FAIL ") + msg)

func _initialize() -> void:
	call_deferred("_run")

func ticks(n: int) -> void:
	for i in range(n): await physics_frame

func _run() -> void:
	seed(5)
	set_meta("match_config", {"map": "island", "players": 2, "nation": 0, "style": "sandbox"})
	change_scene_to_file("res://world.tscn")
	for _i in range(40000):
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true and current_scene.get("menu") != null:
			w = current_scene
			break
	w.start_match("normal")
	if w.menu.get("_root") != null: w.menu._root.hide()
	paused = false
	preload("res://tools/test_kit.gd").quiet(w)
	await process_frame
	var c = w.convoys
	var L = w.logistics
	for u in w.units: u.node.queue_free()
	w.units.clear()
	# A village some way off, joined to the capital by road.
	var hq: Dictionary = w.buildings.filter(func(b): return b.owner == 0 and b.key == "hq")[0]
	var h0: Vector2i = L.world_hex(hq.root.position)
	var town: Dictionary = {}
	for reach in [7, 8, 6, 9, 5]:
		for q in range(-reach, reach + 1):
			for r in range(-reach, reach + 1):
				var h := h0 + Vector2i(q, r)
				if not town.is_empty() or L.hex_distance(h0, h) != reach: continue
				var p: Vector3 = L.hex_center(h)
				if not w.open_ground(p): continue
				if w.buildings.any(func(b): return b.root.position.distance_to(p) < 22.0): continue
				var route: Array = L.plan(h0, h, 0, "road")
				if route.size() < reach or route.size() > reach + 4: continue
				if not L.build(route, "road", 0): continue
				town = w.place_building("villageCenter", p, 0, true)
				town.built = true
				town.progress = 1.0
	ok(not town.is_empty(), "a village stands at the end of a road")
	if town.is_empty():
		quit(1)
		return
	w.rebuild_walk_grid()
	L.update_supply()
	ok(town.supplied, "it is supplied")
	await ticks(60 * 15)
	ok(c.lorries().is_empty(), "no lorries drive in peacetime")
	w.diplomacy.declare_war(0, 1)
	await ticks(30 * 25)
	ok(c.lorries(0).size() == 1, "at war a lorry sets out")
	var lorry: Dictionary = c.lorries(0)[0]
	w.economy.recalculate()
	ok(w.economy.pop_used == 0, "it takes no room in the army")
	var before: int = c.delivered
	await ticks(30 * 60)
	ok(c.delivered > before, "it reaches the town")

	# Three lorries lost: the town is cut off; one that gets through restores it.
	for k in range(3):
		var l: Dictionary = c.send(town)
		l.last_by = 1
		w.kill(l)
	await ticks(40)
	ok(c.store(town) == 0 and not town.supplied, "three lost lorries starve the town")
	ok(L.reachable[0].has(L.world_hex(town.root.position)), "though the road is whole")
	await ticks(30 * 75)
	ok(town.supplied and c.store(town) >= 1, "the next one through restores it")

	# An ambush on a rival's lorry pays.
	var prey: Dictionary = c.send(town)
	prey.owner = 1
	prey.last_by = 0
	var cash: float = w.economy.res.money
	w.kill(prey)
	ok(w.economy.res.money >= cash + 80.0, "an ambush takes part of the load")

	# Guards.
	for u in w.units:
		if u.has("convoy") and not u.dead: w.convoys.Future.stow(w, u)
	town.store = 3
	town.next_lorry = 999.0
	var run: Dictionary = c.send(town)
	var guard: Dictionary = w.spawn_unit("ifv" if w.unit_defs.has("ifv") else "apc", run.node.position + Vector3(6, 0, 6), 0)
	ok(c.order_escort([guard], run) == 1 and guard.has("escort"), "troops take up the escort")
	var worst := 0.0
	for k in range(12):
		await ticks(30)
		if not run.dead: worst = maxf(worst, guard.node.position.distance_to(run.node.position))
	ok(worst < 45.0, "and stay with the lorry (%.0f m at most)" % worst)

	# A rival's raiding party.
	for u in w.units:
		if u.owner > 0 and not u.dead: w.convoys.Future.stow(w, u)
	var rival: Dictionary = w.ai.nations[0]
	for k in range(3):
		w.spawn_unit("tank", hq.root.position + Vector3(-30 - k * 5, 0, 30), rival.id)
	ok(c.raid(rival, run).is_empty() and c.raid(rival, run).size() == 0, "a rival with few troops keeps them at home")
	for k in range(3):
		w.spawn_unit("tank", hq.root.position + Vector3(-30 - k * 5, 0, 38), rival.id)
	var party: Array = c.raid(rival, run)
	ok(party.size() == 3 and party.all(func(u): return u.target != null), "a stronger one sends a party against the road")
	for u in w.units:
		if u.owner == rival.id: w.convoys.Future.stow(w, u)

	# Saves.
	var file = JSON.parse_string(JSON.stringify(w.saves.capture()))
	town.store = 2
	file.convoys = JSON.parse_string(JSON.stringify(c.capture()))
	var out: int = c.lorries().size()
	ok(file.units.filter(func(u): return u.key == "supplyTruck").is_empty(), "lorries are not saved as army units")
	w.saves.restore(file)
	var again: Array = w.buildings.filter(func(b): return b.key == "villageCenter" and b.owner == 0)
	ok(again.size() == 1 and c.store(again[0]) == 2 and w.convoys.lorries().size() == out, "stores and lorries come back from a save")
	ok(w.units.any(func(u): return u.has("escort")), "and the escort")
	w.order_move(w.units.filter(func(u): return u.has("escort")), hq.root.position if is_instance_valid(hq.root) else Vector3.ZERO)
	ok(not w.units.any(func(u): return u.has("escort")), "a new order ends the escort")
	print("CONVOYS %s (%d ok, %d failed)" % ["PASS" if failed == 0 else "FAIL", passed, failed])
	quit(0 if failed == 0 else 1)

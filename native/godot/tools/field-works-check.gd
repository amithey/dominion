extends SceneTree
## Troops go into what they dug, and take down what they built (fortifications.gd, field_works.gd), by the mouse and by orders.
var passed := 0
var failed := 0
var w: Node

func _initialize() -> void: call_deferred("run")

func ok(good: bool, what: String) -> void:
	if good: passed += 1
	else: failed += 1
	print(("ok   " if good else "FAIL ") + what)

func seconds(s: float) -> void:
	var until: float = w.game_time + s
	while w.game_time < until: await process_frame

func until(what: Callable, most: float) -> bool:
	var end: float = w.game_time + most
	while w.game_time < end:
		if what.call(): return true
		await process_frame
	return what.call()

func mouse(at: Vector2, pressed: bool, button := MOUSE_BUTTON_LEFT) -> void:
	var e := InputEventMouseButton.new()
	e.position = at
	e.button_index = button
	e.pressed = pressed
	w._unhandled_input(e)

func click(at: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	mouse(at, true, button)
	mouse(at, false, button)

func on_screen(p: Vector3) -> Vector2: return w.camera.unproject_position(Vector3(p.x, w.height_at(p.x, p.z), p.z))

func look(at: Vector3) -> void:
	w.cam_focus = at; w.cam_dist = 70.0; w.cam_dist_target = 70.0
	w.update_camera(1.0)

func choose(list: Array) -> void:
	for u in w.units: u.selected = false
	for u in list: u.selected = true

func squads(n: int, at: Vector3, key := "soldier") -> Array:
	var out := []
	for i in range(n): out.append(w.spawn_unit(key, at + Vector3(i * 3.5, 0, 0), 0))
	return out

func inside(u: Dictionary) -> bool: return u.get("garrisoned_in") != null

func run() -> void:
	set_meta("match_config", {"map": "island", "players": 2, "nation": 0, "style": "sandbox"})
	change_scene_to_file("res://world.tscn")
	for i in range(40000):
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true and current_scene.get("menu") != null:
			w = current_scene
			break
	w.start_match("easy")
	w.menu.close()
	w.saves.autosave_every = 0
	paused = false
	Engine.time_scale = 4.0
	seed(7)
	var spot: Vector3 = w.start
	for tries in range(6000):
		var p: Vector3 = w.start + Vector3(randf_range(-260, 260), 0, randf_range(-260, 260))
		var good: bool = w.height_at(p.x, p.z) > 2.0
		for d in [Vector3.ZERO, Vector3(14, 0, 0), Vector3(-14, 0, 0), Vector3(0, 0, 12), Vector3(0, 0, -12), Vector3(30, 0, 0), Vector3(-26, 0, 0), Vector3(0, 0, 26)]:
			good = good and w.open_ground(p + d) and w.buildings.all(func(b): return b.root.position.distance_to(p + d) > 28.0) and w.deposits.all(func(b): return b.pos.distance_to(p + d) > 14.0)
		if good:
			spot = p
			break
	var forts = w.fortifications
	var works = w.field_works
	var money: Dictionary = w.economy.res
	money.money = 5000.0
	look(spot)

	# --- three squads dig, and each has a stretch of its own
	var men := squads(3, spot + Vector3(-3, 0, -3))
	ok(forts.order_dig(men, "trench") == 3, "three squads dig three stretches")
	ok(await until(func(): return men.all(inside), 40.0), "when it is dug they go in by themselves")
	var trench: Array = forts.entries.duplicate()
	ok(trench.all(func(e): return forts.holders(e).size() == 1), "one squad to a stretch: %s" % str(trench.map(func(e): return forts.holders(e).size())))
	await seconds(2.0)
	var worst := 0.0
	for e in trench:
		var fwd := Vector3(sin(e.heading), 0, cos(e.heading))
		for i in range(9):
			var gap: Vector3 = forts.seat_at(e, i, 9) - e.pos
			worst = maxf(worst, absf(gap.dot(fwd)))
			if absf(gap.dot(Vector3(fwd.z, 0, -fwd.x))) > 3.3: worst = 99.0
	ok(worst < 0.95, "every man's place is on the floor between the banks (%.2f m from its middle)" % worst)
	ok(men.all(func(u): return u.node.position.distance_to(forts.seat_at(u.garrisoned_in, int(u.seat[0]), int(u.seat[1]))) < 0.4), "and the leaders walked to theirs")
	ok(men.all(func(u): return is_instance_valid(u.get("stance_mod")) and u.stance_mod.want > 0.9), "with no enemy near they keep low")

	# --- out, and in again with the right button
	w.order_move(men, spot + Vector3(22, 0, 0))
	await seconds(0.3)
	ok(not men.any(inside), "a march order takes them out")
	await until(func(): return men.all(func(u): return u.target == null), 25.0)
	choose(men)
	look(spot)   # (the pointer at the edge of the window may have moved the view meanwhile)
	works.show_marks(on_screen(trench[1].pos))
	ok(works._marks.size() > 0 and works._marks[0].visible and works._label.text.contains("go in"), "the mouse over a trench says that they can go in")
	click(on_screen(trench[1].pos), MOUSE_BUTTON_RIGHT)
	ok(await until(func(): return men.all(inside), 30.0) and trench.all(func(e): return forts.holders(e).size() == 1), "a right click sends all three in, side by side")
	var fourth: Dictionary = squads(1, spot + Vector3(0, 0, 9))[0]
	ok(forts.order_enter([fourth], trench[0]) == 0 and not inside(fourth), "a full trench takes no more")
	var teams := squads(2, spot + Vector3(0, 0, 26), "mortarTeam")
	var spare: Dictionary = forts._spawn(0, spot + Vector3(2, 0, 29), 0.0, "trench", true)
	forts.order_enter(teams, spare)
	ok(await until(func(): return teams.all(inside), 15.0) and forts.holders(spare).size() == 2, "two gun teams of four share a stretch")

	# --- the bunker
	var post: Vector3 = spot + Vector3(-22, 0, 0)
	var bunker: Dictionary = forts._spawn(0, post, 0.0, "dugout", true)
	forts.order_enter([fourth], bunker)
	ok(await until(func(): return inside(fourth) and not fourth.model.visible, 25.0), "in a bunker the men are out of sight")
	look(post)
	choose([])
	await process_frame
	click(on_screen(fourth.node.position) - Vector2(0, 6))
	ok(w.hud._field_work != null and w.hud._field_work.visible and is_same(w.hud._field_work.work, bunker), "a click on the bunker opens its card")
	w.hud._field_work._out.pressed.emit()
	ok(not inside(fourth) and fourth.model.visible, "Come out: they are out and in sight")

	# --- taking down, by the order and the mouse
	look(spot)
	choose(men)
	await process_frame
	w.hud._update_selection()
	ok(w.hud._commands["Take down"].visible and not w.hud._commands["Demolish"].visible, "troops have the order Take down")
	w.hud._commands["Take down"].pressed.emit()
	ok(w.order_mode == "clear", "the order waits for a place")
	works.show_marks(on_screen(trench[0].pos))
	ok(works._label.visible and works._label.text.contains("fighting trench") and works._label.text.contains("$10"), "the mouse names what will go and what comes back: %s" % works._label.text.replace("\n", " / "))
	var before: float = money.money
	click(on_screen(trench[0].pos))
	ok(w.order_mode == "" and men.all(func(u): return u.has("clearing")), "one click sends them")
	ok(not trench[0].dead, "it is work, not magic: the trench still stands")
	ok(await until(func(): return trench[0].dead, 20.0) and not trench[1].dead and not trench[2].dead, "that stretch is gone, and only that one")
	ok(money.money >= before + 9.0, "half its price came back")
	await seconds(0.5)
	ok(not men.any(func(u): return u.has("clearing") or u.has("clearing_on")), "the squads are free again")
	look(spot)
	w.field_works.begin()
	mouse(on_screen(trench[1].pos), true)
	mouse(on_screen(trench[2].pos), false)
	ok(await until(func(): return trench[1].dead and trench[2].dead, 40.0), "dragging across several takes them all down")

	# --- every kind, minefields too, and a worker can do it
	var worker: Dictionary = squads(1, spot, "worker")[0]
	var things := []
	for kind in ["hedgehog", "atDitch"]: things.append(forts._spawn(0, spot + Vector3(things.size() * 7.0, 0, 6), 0.0, kind, true))
	for kind in ["at", "ap"]: things.append(preload("res://scripts/war_tools.gd").lay_quiet(w, 0, spot + Vector3(-10 + things.size() * 5.0, 0, -8), kind))
	var foe: Dictionary = forts._spawn(1, spot + Vector3(4, 0, 10), 0.0, "hedgehog", true)
	ok(works.order([worker], things + [foe]) == 1, "a worker takes the order")
	ok(await until(func(): return things.all(func(x): return x.get("dead", false)), 90.0), "obstacles and both kinds of mines are cleared: %s" % str(things.map(func(x): return x.get("dead", false))))
	ok(preload("res://scripts/war_tools.gd").state(w).fields.is_empty(), "no mines are left")
	await seconds(0.3)
	works.order([worker], [foe])
	ok(not foe.dead and not worker.has("clearing"), "the enemy's are not theirs to take down")

	# --- another order stops it; with nobody chosen, the card calls the nearest; a save keeps it
	var last: Dictionary = forts._spawn(0, spot + Vector3(0, 0, -12), 0.0, "atDitch", true)
	works.order([worker], [last])
	w.order_move([worker], spot + Vector3(10, 0, 0))
	await seconds(1.0)
	ok(not worker.has("clearing") and not last.dead and not works.crew.any(func(u): return is_same(u, worker)), "a new order stops the work")
	choose([])
	look(last.pos)
	await process_frame
	click(on_screen(last.pos))
	ok(w.hud._field_work.visible and is_same(w.hud._field_work.work, last), "a click on a ditch opens its card")
	w.hud._field_work._take.pressed.emit()
	ok(w.units.any(func(u): return u.has("clearing")) and not w.hud._field_work.visible, "Take down on the card calls the nearest free hands")
	var kept = JSON.parse_string(JSON.stringify(w.saves.capture()))
	w.saves.restore(kept)
	await process_frame
	var again: Array = w.fortifications.entries.filter(func(e): return e.kind == "atDitch")
	ok(again.size() == 1 and w.units.any(func(u): return u.has("clearing") and is_same(u.clearing[0], again[0])), "a saved game goes on with the work")
	ok(await until(func(): return again[0].dead, 40.0), "and finishes it")
	print("FIELD_WORKS %s (%d passed)" % ["PASS" if failed == 0 else "FAIL %d" % failed, passed])
	quit(0 if failed == 0 else 1)

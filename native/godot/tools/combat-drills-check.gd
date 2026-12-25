extends SceneTree
## The battle level's squad orders (combat_drills.gd): positions, flanks, drills, fire orders, hulls, retreat, saves.
var passed := 0
var failed := 0
var w: Node
var d: RefCounted

func ok(cond: bool, msg: String) -> void:
	if cond: passed += 1
	else: failed += 1
	print(("ok   " if cond else "FAIL ") + msg)

func _initialize() -> void: call_deferred("_run")

func ticks(n: int) -> void:
	for i in range(n): await physics_frame

func flat_spot() -> Vector3:
	for ring in range(3, 30):
		for k in range(16):
			var p: Vector3 = w.start + Vector3(cos(k * TAU / 16.0), 0, sin(k * TAU / 16.0)) * ring * 8.0
			var clear := true
			for dx in range(-7, 8):
				for dz in range(-7, 8):
					var q := p + Vector3(dx * 5.0, 0, dz * 5.0)
					if not w.open_ground(q) or w.height_at(q.x, q.z) < 1.0: clear = false
			if clear and w.buildings.all(func(b): return b.root.position.distance_to(p) > 45.0): return p
	return w.start

func wipe() -> void:
	d.clear()
	w.field_command.clear()
	for u in w.units: u.node.queue_free()
	w.units.clear()
	w.soldiers.wounded.clear()

func squad(n: int, at: Vector3, owner: int, key := "soldier") -> Array:
	var out := []
	for i in range(n): out.append(w.spawn_unit(key, at + Vector3((i - n / 2.0) * 2.4, 0, 0), owner))
	return out

func _run() -> void:
	seed(7)
	set_meta("match_config", {"map": "island", "players": 2, "nation": 0, "style": "sandbox", "fog": false})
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
	d = w.drills
	w.diplomacy.declare_war(0, 1)
	w.economy.res.money = 50000.0
	var at := flat_spot()
	Engine.time_scale = 4.0

	# Positions behind a hull, on the side away from the enemy.
	wipe()
	var hull: Dictionary = w.spawn_unit("tank", at, 0)
	hull.dmg = 0.0
	var men := squad(2, at + Vector3(0, 0, -20), 0)
	var foe: Dictionary = w.spawn_unit("soldier", at + Vector3(0, 0, 30), 1)
	foe.dmg = 0.0
	var spots: Array = d.positions(men, at + Vector3(0, 0, -4))
	ok(spots.size() == 2 and spots.any(func(s): return s.quality == 2), "a place behind a hull is heavy cover")
	w.order_move(men, at + Vector3(0, 0, -4))
	ok(d.take_positions(men, at + Vector3(0, 0, -4)) >= 1, "a move order sends men to it")
	await ticks(200)
	var sheltered: Array = men.filter(func(u): return w.soldiers.in_cover(u))
	ok(not sheltered.is_empty(), "they reach it and stay")
	if not sheltered.is_empty():
		var u: Dictionary = sheltered[0]
		ok(w.soldiers.taken_mult(u, foe) < 0.45, "a wall between them stops most of the fire")
		var flanker: Dictionary = w.spawn_unit("soldier", u.node.position - u.cover.toward * 12.0, 1)
		flanker.dmg = 0.0
		ok(w.soldiers.taken_mult(u, flanker) > 0.99, "from behind it stops nothing")
		u.suppressed = 0.0
		w.soldiers.shot_at(foe, u)
		var front: float = u.suppressed
		u.suppressed = 0.0
		w.soldiers.shot_at(flanker, u)
		ok(u.suppressed > front * 1.9, "fire from the flank pins twice as fast")
	ok(d.state(men[0])[0] != "", "every unit has a state word (%s)" % d.state(men[0])[0])

	# Suppress.
	wipe()
	men = squad(4, at, 0)
	var foes := squad(2, at + Vector3(0, 0, 11), 1)
	for f in foes:
		f.dmg = 0.0
		f.max_hp = 9000.0
		f.hp = 9000.0
	ok(d.order("suppress", men, foes[0].node.position), "suppress is accepted")
	var worst := 0.0
	for i in range(60):
		await ticks(3)
		for f in foes: worst = maxf(worst, float(f.get("suppressed", 0.0)))
	ok(worst >= 0.55, "the place under fire is pinned (%.2f)" % worst)
	await ticks(500)
	ok(d.running.is_empty() and not men[0].has("suppressing"), "and the drill ends by itself")

	# Flank.
	wipe()
	men = squad(6, at + Vector3(0, 0, -25), 0)
	foes = squad(2, at, 1)
	for f in foes:
		f.dmg = 0.0
		f.max_hp = 9000.0
		f.hp = 9000.0
	var plan: Dictionary = d.plan("flank", men, at)
	ok(plan.ok and plan.base.size() == 3 and plan.movers.size() == 3 and plan.route.size() == 4, "a flank splits the squad and draws the way round")
	d.order("flank", men, at)
	var movers: Array = d.running[0].movers.duplicate()
	var side := 0.0
	for i in range(140):
		await ticks(6)
		for u in movers: side = maxf(side, absf(u.node.position.x - at.x))
		if movers.any(func(u): return u.enemy != null and u.target == null): break
	ok(side > 15.0, "the party goes round (%.0f m out)" % side)
	ok(movers.any(func(u): return u.enemy != null), "and attacks from there")

	# Bound, and an order that breaks it off.
	wipe()
	men = squad(4, at + Vector3(0, 0, -25), 0)
	d.order("bound", men, at + Vector3(0, 0, 25))
	await ticks(10)
	ok(d.running[0].movers.any(func(u): return u.target != null) and d.running[0].base.all(func(u): return u.target == null or u.attack_move), "one half moves, the other covers")
	for i in range(200):
		await ticks(6)
		if d.running.is_empty(): break
	ok(men.all(func(u): return u.node.position.distance_to(at + Vector3(0, 0, 25)) < 22.0), "bounding brings all of them there")
	d.order("bound", men, at)
	w.order_move(men, at + Vector3(10, 0, 0))
	await ticks(20)
	ok(d.running.is_empty() and not men[0].has("drill"), "a new order ends a drill")

	# Assault.
	wipe()
	men = squad(4, at + Vector3(0, 0, -22), 0)
	foes = squad(3, at, 1)
	for f in foes: f.dmg = 0.0
	var before := 0.0
	for f in foes: before += f.hp
	d.order("assault", men, at)
	ok(not w.field_command.clouds.is_empty(), "an assault begins with smoke")
	await ticks(420)
	var after := 0.0
	for f in foes: after += maxf(f.hp, 0.0)
	ok(after < before * 0.6 and men.any(func(u): return u.has("grenade_at")), "grenades and a rush take the position (%.0f of %.0f left)" % [after, before])

	# Breach an enemy building with a squad inside.
	wipe()
	var house: Dictionary = w.place_building("barracks", at, 1, true)
	var inside: Dictionary = w.spawn_unit("soldier", at + Vector3(9, 0, 0), 1)
	w.UrbanGarrison.enter(w, inside, house)
	ok(inside.get("garrison_building") != null, "(a squad holds the building)")
	men = squad(6, at + Vector3(0, 0, -22), 0)
	for u in men: u.max_hp = 600.0
	for u in men: u.hp = 600.0
	var breach: Dictionary = d.plan("breach", men, house.root.position)
	ok(d.order("breach", men, house.root.position), "breach accepts an enemy building (%s)" % breach.note)
	for i in range(300):
		await ticks(5)
		if house.has("cleared_by"): break
	ok(house.has("cleared_by") and inside.get("garrison_building") == null, "the building is cleared and its garrison thrown out")
	ok(not house.dead, "and still stands")
	ok(not d.order("breach", men, at + Vector3(60, 0, 0), true), "there is nothing to breach in a field")
	house.owner = 0
	w.destroy_building(house)

	# Fire orders.
	wipe()
	var a: Dictionary = w.spawn_unit("soldier", at, 0)
	foe = w.spawn_unit("soldier", at + Vector3(0, 0, float(a.range) * 0.9), 1)
	foe.dmg = 0.0
	d.set_fire([a], "ambush")
	await ticks(60)
	ok(a.enemy == null, "an ambush holds its fire at a distance")
	foe.node.position = at + Vector3(0, 0, float(a.range) * 0.45)
	await ticks(40)
	ok(a.enemy != null and d.damage_mult(a) > 1.9 or foe.dead or foe.hp < foe.max_hp, "and opens it close in, with a heavier first volley")
	d.set_fire([a], "return")
	foe = w.spawn_unit("soldier", at + Vector3(0, 0, float(a.range) * 0.8), 1) if foe.dead else foe   # (the ambush kills him now and then)
	foe.dmg = 0.0
	foe.hp = foe.max_hp
	foe.node.position = at + Vector3(0, 0, float(a.range) * 0.8)
	a.erase("last_hit")
	a.suppressed = 0.0
	await ticks(60)
	ok(a.enemy == null, "return fire waits to be fired upon")
	a.last_hit = w.game_time
	await ticks(30)
	ok(a.enemy != null, "then answers")

	# Broken parts, a crew that bails out, a hull taken over.
	wipe()
	var tank: Dictionary = w.spawn_unit("tank", at, 1)
	var reach: float = tank.range
	for i in range(400):
		if tank.has("optics_left"): break
		d.part_hit(tank, tank.max_hp * 0.1, {})
	ok(tank.has("optics_left") and tank.range < reach * 0.7, "a hit breaks the sights and shortens its reach")
	for i in range(200): d._mend(tank, 0.5)
	ok(not tank.has("optics_left") and is_equal_approx(tank.range, reach), "the crew mends them")
	tank.hp = tank.max_hp * 0.15
	for i in range(400):
		if tank.dead: break
		d.part_hit(tank, tank.max_hp * 0.1, {})
	await ticks(20)
	ok(d.derelicts.size() == 1 and not tank in w.units, "a crew bails out of a hull that is nearly gone")
	squad(2, at + Vector3(3, 0, 3), 0)
	await ticks(400)
	ok(d.derelicts.is_empty() and w.units.any(func(u): return u.key == "tank" and u.owner == 0), "infantry beside it takes it over")

	# Retreat.
	wipe()
	var home: Dictionary = w.buildings.filter(func(b): return b.owner == 0 and b.key == "hq")[0]
	a = w.spawn_unit("soldier", w.open_near_spot(home) if w.has_method("open_near_spot") else home.root.position + Vector3(0, 0, 40), 0)
	a.hp = a.max_hp * 0.3
	ok(d.retreat([a]) == 1 and d.state(a)[0] == "RETREATING", "a hurt squad retreats")
	var goal = a.target
	w.order_move([a], at)
	ok(a.target == goal, "and takes no orders on the way")
	for i in range(300):
		await ticks(6)
		if not a.has("retreating"): break
	ok(not a.has("retreating") and a.hp >= a.max_hp - 1.0, "it is made whole in town (%.0f of %.0f)" % [a.hp, a.max_hp])

	# Specialities and names, through a save.
	w.Vet.set_xp(a, a.max_hp * 1.2)
	ok(d.choices(a).size() == 2 and d.choose(a, "hunter") and d.choices(a).is_empty(), "a Veteran chooses one speciality")
	var sign: String = d.call_sign(a)
	d.set_fire([a], "ambush")
	var kept: Dictionary = JSON.parse_string(JSON.stringify(w.saves.capture()))
	w.saves.restore(kept)
	var again: Array = w.units.filter(func(u): return u.get("call_sign", "") == sign)
	ok(again.size() == 1 and w.drills.has_perk(again[0], "hunter") and again[0].get("fire_mode", "") == "ambush", "names, specialities and fire orders are saved")
	print("COMBAT_DRILLS %s (%d passed, %d failed)" % ["PASS" if failed == 0 else "FAIL", passed, failed])
	quit(0 if failed == 0 else 1)

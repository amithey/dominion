extends "res://tools/combat-drills-check.gd"
## The close detail of the battle level (close_quarters.gd): walls by side and floor, rounds, facing lines, a unit led by hand;
## and the trench-clearing drill (combat_drills.gd).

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
	w.towns.asleep = true
	w.politics.enabled = false
	w.economy.res.money = 50000.0
	w.diplomacy.declare_war(0, 1)
	d = w.drills
	d._think = 1.0e9
	Engine.time_scale = 1.0
	var q: RefCounted = w.quarters
	for u in w.units: u.node.queue_free()
	w.units.clear()
	var spot := flat_spot()
	await ticks(3)

	# --- walls
	var b: Dictionary = w.place_building("barracks", w.snap_to_hex(spot), 1, true)
	await ticks(3)
	var floors: int = q.floors_of(b)
	ok(floors >= 1 and q.sections(b).size() == 4, "a building stands in 4 sides of %d floors" % floors)
	var men := squad(3, b.root.position + Vector3(0, 0, 30), 1)
	for m in men: preload("res://scripts/urban_garrison.gd").enter(w, m, b)
	var shooter: Dictionary = squad(1, b.root.to_global(Vector3(0, 0, 40)), 0, "tank")[0]
	await ticks(24)
	ok(men.all(func(m): return m.has("post") and int(m.post[0]) == 0), "the garrison mans the side the enemy is on: %s" % str(men.map(func(m): return m.get("post"))))
	q.man_floor(b, "low")
	ok(men.all(func(m): return int(m.post[1]) == 0), "and the floor that is ordered")
	var whole: float = q.wall_cover(men[0], shooter)
	for i in range(30):
		if q.is_open(b, 0, 0): break
		q.struck(b, {"at": b.root.to_global(Vector3(0, 1.0, 8)), "normal": b.root.global_transform.basis * Vector3.BACK}, float(b.max_hp) * 0.03)
	ok(q.is_open(b, 0, 0) and not q.is_open(b, 2, 0), "hits on one side open that side only")
	men[0].post = [0, 0]
	ok(q.wall_cover(men[0], shooter) > whole + 0.2, "behind the hole the cover is gone: %.2f after %.2f" % [q.wall_cover(men[0], shooter), whole])
	ok(men[0].hp < men[0].max_hp, "whoever stood behind it is hurt")
	var team := squad(4, b.root.to_global(Vector3(0, 0, 20)), 0)
	var open_rate: float = d._breach_rate(team, b)
	b.sections[0][0] = 1.0
	ok(open_rate > d._breach_rate(team, b) * 1.4 or open_rate >= 25.0, "a way in: clearing goes faster through the hole")
	b.sections[0][0] = 0.0
	var before := float(b.hp)
	for i in range(30):
		if q.is_open(b, 1, 0): break
		q.struck(b, {"at": b.root.to_global(Vector3(8, 1.0, 0)), "normal": b.root.global_transform.basis * Vector3.RIGHT}, float(b.max_hp) * 0.03)
	ok(floors < 2 or b.get("corner_down", false) and b.hp < before and q.is_open(b, 0, floors - 1), "two open sides bring the corner between them down")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(q.keep_building(b)))
	b.erase("sections")
	q.put_back(b, saved)
	ok(q.is_open(b, 0, 0), "the walls are kept in a save")
	b.section_hp = b.hp
	b.hp = b.max_hp
	await ticks(24)
	ok(not b.has("sections"), "repairs close them")
	q.aim_wall([shooter], b, {"at": b.root.to_global(Vector3(2, 3, 6)), "normal": b.root.global_transform.basis * Vector3.BACK})
	ok(q.wall_aim(shooter, b, Vector3.ZERO).distance_to(b.root.to_global(Vector3(2, 3, 6))) < 0.1, "a gun fires at the piece of wall it was shown")
	w.order_move([shooter], shooter.node.position)
	ok(q.wall_aim(shooter, b, Vector3.ZERO) == Vector3.ZERO, "until its next order")
	wipe()
	w.destroy_building(b)
	await ticks(4)

	# --- rounds
	var tank: Dictionary = squad(1, spot, 0, "tank")[0]
	var foe: Dictionary = squad(1, spot + Vector3(0, 0, 200), 1, "tank")[0]
	var man: Dictionary = squad(1, spot + Vector3(9, 0, 200), 1)[0]
	tank.munition = "shell"
	ok(q.loads(tank).size() == 2 and q.loads(man).is_empty(), "a tank has rounds to choose from, a rifleman has not")
	ok(q.round_mult(tank, foe) == 1.0, "nothing chosen: nothing changes")
	q.next_round([tank])
	ok(q.round_name(tank) == "AP" and tank.reload >= 3.9 and q.round_mult(tank, foe) > 1.2 and q.round_mult(tank, man) < 0.7, "armour-piercing: more for tanks, less for men, and time to load")
	q.next_round([tank])
	ok(q.round_mult(tank, foe) < 0.7 and q.round_mult(tank, man) > 1.2, "high explosive the other way round")
	var gun: Dictionary = squad(1, spot + Vector3(20, 0, 0), 0, "artillery")[0]
	q.load_round(gun, "smoke")
	var hp := float(man.hp)
	w.field_command.clear()
	preload("res://scripts/firepower.gd").detonate(w, gun, "shell_arc", man.node.position, 100.0)
	ok(man.hp == hp and w.field_command.clouds.size() == 1, "a smoke round hides and hurts nobody")
	q.load_round(gun, "air")
	preload("res://scripts/firepower.gd").detonate(w, gun, "shell_arc", man.node.position, 20.0)
	ok(man.hp < hp or man.dead, "an airburst does hurt")
	wipe()

	# --- a line
	var line := squad(6, spot, 0)
	var n: int = q.order_line(line, spot + Vector3(-15, 0, 25), spot + Vector3(15, 0, 25))
	ok(n == 6 and line.all(func(u): return absf(u.target.z - (spot.z + 25.0)) < 7.0), "a line is drawn and everyone has a place on it")
	var xs: Array = line.map(func(u): return u.target.x)
	ok(xs.max() - xs.min() > 18.0, "spread along it: %.0f m" % (xs.max() - xs.min()))
	Engine.time_scale = 4.0
	await ticks(260)
	Engine.time_scale = 1.0
	ok(line.all(func(u): return u.target == null and absf(angle_difference(u.heading, 0.0)) < 0.2), "they stand and look away from where they came: %s" % str(line.map(func(u): return snappedf(u.heading, 0.1))))
	w.order_move([line[0]], spot)
	ok(not line[0].has("face"), "a new order lets go of the facing")
	wipe()

	# --- by hand
	var led: Dictionary = squad(1, spot, 0, "tank")[0]
	led.selected = true
	ok(q.take(led) and led.get("led", false), "one unit is taken into your own hands")
	var from: Vector3 = led.node.position
	q.pad = {"way": Vector3.RIGHT}
	await ticks(60)
	ok(led.node.position.x - from.x > 3.0, "it goes where it is pushed: %.1f m in 2 s" % (led.node.position.x - from.x))
	q.pad = {"fire": led.node.position + Vector3(20, 0, 0)}
	var shots: int = w.shots_fired
	led.reload = 0.0
	for i in range(240):
		if w.shots_fired > shots: break
		await physics_frame
	ok(w.shots_fired > shots, "it fires at bare ground when told to: reload %.1f, turret %.2f, enemy %s, led %s, money %d, gap %.1f, range %.1f, blind %s" % [led.reload, led.get("turret_yaw", 0.0), led.enemy != null, q.lead != null, w.economy.res.money, w.gap_to(led, led.enemy) if led.enemy != null else -1.0, led.range, w.field_command.blinded(led, led.enemy) if led.enemy != null else false])
	ok(q.reload_mult(led) < 1.0 and q.damage_mult(led) > 1.0, "it is better for it")
	w.order_move([led], spot)
	ok(q.lead == null and not led.has("led"), "any other order hands it back")
	wipe()

	# --- the trench
	for i in range(4): w.fortifications._spawn(1, spot + Vector3(i * 3.7, 0, 30), 0.0, "trench", true)
	var ditch: Array = w.fortifications.entries.filter(func(e): return int(e.owner) == 1)
	var defenders := squad(2, spot + Vector3(2, 0, 30), 1)
	for i in range(2): w.fortifications._seat_unit_immediately(defenders[i], ditch[i + 1])
	var party := squad(8, spot + Vector3(-6, 0, 0), 0)
	var mg: Dictionary = squad(1, spot + Vector3(6, 0, 0), 0, "machineGunTeam")[0]
	var p: Dictionary = d.plan("breach", party + [mg], ditch[2].pos)
	ok(p.ok and p.has("line") and p.line.size() == 4, "a trench is cleared from its end, stretch by stretch: %s" % p.note)
	ok(is_same(p.line[0], ditch[0]) or is_same(p.line[0], ditch[3]), "in at one end")
	ok(p.base.size() == 1 and is_same(p.base[0], mg), "the machine gun stays and fires ahead")
	ok(d.order("breach", party + [mg], ditch[2].pos), "the drill starts")
	Engine.time_scale = 4.0
	for i in range(900):
		await physics_frame
		if ditch.all(func(e): return e.dead or int(e.owner) == 0): break
	Engine.time_scale = 1.0
	ok(ditch.all(func(e): return e.dead or int(e.owner) == 0), "the trench is ours: %s" % str(ditch.map(func(e): return e.owner)))
	ok(party.any(func(u): return not u.dead), "%d of 8 are alive" % party.filter(func(u): return not u.dead).size())
	w.field_command.clear()
	await ticks(30)
	print("CLOSE_QUARTERS %s (%d passed)" % ["PASS" if failed == 0 else "FAIL %d" % failed, passed])
	quit(0 if failed == 0 else 1)

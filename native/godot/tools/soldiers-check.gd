extends SceneTree
## Soldiers look after themselves (soldiers.gd): cover, suppression, the wounded, surrender, saves.
## With "-- shots" (a display is needed) it saves pictures to build/soldiers-*.png.
var passed := 0
var failed := 0
var w: Node = null

func ok(cond: bool, msg: String) -> void:
	if cond: passed += 1
	else: failed += 1
	print(("ok   " if cond else "FAIL ") + msg)

func _initialize() -> void:
	call_deferred("_run")

func shot(name: String, at: Vector3, distance: float, from := Vector3(0.75, 0.35, 0.6)) -> void:
	if not "shots" in OS.get_cmdline_user_args():
		return
	var cam := Camera3D.new()
	cam.fov = 40
	w.add_child(cam)
	cam.current = true
	cam.look_at_from_position(at + from.normalized() * distance, at + Vector3(0, 0.7, 0))
	RenderingServer.render_loop_enabled = true
	for i in range(12): await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/soldiers-%s.png" % name)
	RenderingServer.render_loop_enabled = false
	w.camera.current = true
	cam.queue_free()

func ticks(n: int) -> void:
	for i in range(n): await physics_frame

func flat_spot() -> Vector3:
	for ring in range(3, 30):
		for k in range(16):
			var p: Vector3 = w.start + Vector3(cos(k * TAU / 16.0), 0, sin(k * TAU / 16.0)) * ring * 8.0
			var clear := true
			for dx in range(-3, 4):
				for dz in range(-3, 4):
					var q := p + Vector3(dx * 5.0, 0, dz * 5.0)
					if not w.open_ground(q) or w.height_at(q.x, q.z) < 1.0 or w.normal_at(q.x, q.z).y < 0.93: clear = false
			if clear and w.buildings.all(func(b): return b.root.position.distance_to(p) > 28.0):
				return p
	return w.start

func wipe() -> void:
	for u in w.units: u.node.queue_free()
	w.units.clear()
	w.soldiers.wounded.clear()

func _run() -> void:
	seed(7)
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
	if "shots" in OS.get_cmdline_user_args():
		RenderingServer.render_loop_enabled = false
		w.hud.hide()
		for n in w.find_children("*", "MultiMeshInstance3D", true, false): n.hide()
	preload("res://tools/test_kit.gd").quiet(w)
	await process_frame
	w.diplomacy.declare_war(0, 1)
	var s = w.soldiers
	var at := flat_spot()
	wipe()

	# Cover: a wreck beside a squad under fire.
	var hull: Dictionary = w.spawn_unit("tank", at + Vector3(0, 0, 5), 0)
	hull.dmg = 0.0
	var a: Dictionary = w.spawn_unit("soldier", at, 0)
	var foe: Dictionary = w.spawn_unit("soldier", at + Vector3(0, 0, 15), 1)
	a.range = 25.0
	foe.hp = 100000.0; foe.max_hp = 100000.0
	a.hp = 100000.0; a.max_hp = 100000.0
	foe.speed = 0.0
	w.order_attack([a], foe)
	a.forced = false
	await ticks(150)
	ok(a.get("cover") != null and s.in_cover(a), "a squad under fire goes behind the hull beside it")
	if a.get("cover") != null:
		ok(w.gap_to(a, foe) <= a.range, "and still has its shot")
		var behind: Dictionary = {"node": Node3D.new(), "owner": 1, "key": "soldier"}
		w.add_child(behind.node)
		behind.node.position = a.node.position - a.cover.toward * 10.0
		s.suppress(a, -1.0); a.suppressed = 0.0
		ok(s.taken_mult(a, foe) < 0.65 and s.taken_mult(a, behind) > 0.99, "cover stops fire from its side only")
		await ticks(20)
		await shot("cover", a.node.position, 7.0, a.cover.toward * -1.0 + Vector3(0.5, 0.35, 0))
	w.order_move([a], at + Vector3(-14, 0, 0))
	ok(a.get("cover") == null and a.target != null, "an order takes it out of cover")
	await ticks(200)
	ok(a.node.position.distance_to(at + Vector3(-14, 0, 0)) < 3.0, "and it goes where it was sent")
	wipe()

	# Suppression.
	var b: Dictionary = w.spawn_unit("soldier", at, 0)
	await ticks(2)
	s.burst(at + Vector3(1, 0, 0), 5.0, 1)
	s.burst(at + Vector3(1, 0, 0), 5.0, 1)
	ok(s.pinned(b), "shells bursting beside a squad pin it")
	s.burst(at, 5.0, 0)
	ok(s.aim_mult(b) < 1.0 and s.reload_mult(b) > 1.0, "a pinned squad shoots worse and slower")
	await ticks(14)
	b.suppressed = 1.0
	await shot("pinned", at, 6.0)
	await ticks(180)
	ok(not s.pinned(b), "it wears off when the fire stops")
	wipe()

	# The wounded: a comrade, then a medic.
	w.squads._tick = -9999.0   # (no replacements from the barracks beside them: squads.gd)
	for helper_key in ["soldier", "medic"]:
		var man: Dictionary = w.spawn_unit("rocketSoldier", at, 0)
		w.Vet.set_xp(man, 40.0)
		var mate: Dictionary = w.spawn_unit(helper_key, at + Vector3(12, 0, 0), 0)
		man.hp = 0.0
		w.kill(man)
		if not man.get("casualty", false): s.lay_down(man, 55.0)
		ok(man.dead and s.wounded.size() == 1, "a fallen man lies wounded")
		await ticks(50)
		await shot("wounded-" + helper_key, man.node.position, 7.0)
		var before: int = s.rescued
		await ticks(700)
		var back: Array = w.units.filter(func(u): return not u.dead and u.key == "rocketSoldier")
		ok(s.rescued == before + 1 and back.size() == 1, "a %s brings him back" % helper_key)
		if back.size() == 1:
			ok((back[0].hp < back[0].max_hp or helper_key == "medic") and float(back[0].get("xp", 0.0)) == 40.0, "hurt, with his experience")
		ok(not mate.has("helping") and w.units.filter(func(u): return u.dead).is_empty(), "nothing is left behind")
		wipe()
	var lone: Dictionary = w.spawn_unit("soldier", at, 0)
	w.kill(lone)
	if not lone.get("casualty", false): s.lay_down(lone, 55.0)
	s.wounded[0].left = 0.5
	await ticks(60)
	ok(s.wounded.is_empty() and not lone.get("casualty", false), "unreached, he dies")
	wipe()

	# An ordered helper drops the rescue and obeys.
	var hurt: Dictionary = w.spawn_unit("soldier", at, 0)
	var busy: Dictionary = w.spawn_unit("soldier", at + Vector3(14, 0, 0), 0)
	w.kill(hurt)
	if not hurt.get("casualty", false): s.lay_down(hurt, 55.0)
	await ticks(40)
	ok(busy.has("helping"), "the nearest comrade goes to him")
	w.order_move([busy], at + Vector3(14, 0, 14))
	ok(not busy.has("helping") and s.wounded[0].helper == null, "an order comes first")
	wipe()

	# Surrender, prisoners, their exchange.
	var last: Dictionary = w.spawn_unit("soldier", at, 1)
	for k in range(3): w.spawn_unit("soldier", at + Vector3(5, 0, k * 2 - 2), 0).dmg = 0.001
	await ticks(3)
	last.hp = last.max_hp * 0.2
	last.dmg = 0.0
	for k in range(200):
		last.suppressed = 1.0
		await physics_frame
		if last.dead: break
	ok(last.get("captive", false) and s.held_by(0, 1) == 1, "surrounded, hurt and pinned, a squad surrenders")
	await ticks(10)
	await shot("captive", at, 7.0)
	var home: int = s.exchange(0, 1)
	ok(home == 1 and s.held_by(0, 1) == 0, "prisoners go home in an exchange")
	wipe()

	# Saves.
	var kept: Dictionary = w.spawn_unit("soldier", at, 0)
	w.kill(kept)
	if not kept.get("casualty", false): s.lay_down(kept, 55.0)
	s._captured(0, 1, at)
	var file = JSON.parse_string(JSON.stringify(w.saves.capture()))
	w.saves.restore(file) if w.saves.has_method("restore") else null
	ok(file.soldiers.wounded.size() == 1, "the wounded are saved")
	s = w.soldiers
	s.restore(file.soldiers)
	ok(s.wounded.size() == 1 and s.wounded[0].unit.dead and s.held_by(0, 1) == 1, "and restored, with the prisoners")
	print("SOLDIERS %s (%d ok, %d failed)" % ["PASS" if failed == 0 else "FAIL", passed, failed])
	quit(0 if failed == 0 else 1)

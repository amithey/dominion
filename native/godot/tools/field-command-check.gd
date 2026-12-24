extends SceneTree
## Groups, routes, smoke, falling back, facing and broken tracks (field_command.gd). "-- shots": pictures in build/.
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

func spot(p: Vector3) -> Node3D:
	var n := Node3D.new()
	w.add_child(n)
	n.position = p
	return n

func wipe() -> void:
	for u in w.units: u.node.queue_free()
	w.units.clear()
	w.soldiers.wounded.clear()
	w.field_command.clear()

func flat_spot() -> Vector3:
	for ring in range(4, 30):
		for k in range(16):
			var p: Vector3 = w.start + Vector3(cos(k * TAU / 16.0), 0, sin(k * TAU / 16.0)) * ring * 8.0
			var clear := true
			for dx in range(-5, 6):
				for dz in range(-5, 6):
					var q := p + Vector3(dx * 6.0, 0, dz * 6.0)
					if not w.open_ground(q) or w.height_at(q.x, q.z) < 1.0: clear = false
			if clear: return p
	return w.start

func press(code: int, ctrl := false) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.pressed = true
	e.ctrl_pressed = ctrl
	w._input(e)

func _run() -> void:
	seed(11)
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
	RenderingServer.render_loop_enabled = false
	preload("res://tools/test_kit.gd").quiet(w)
	await process_frame
	w.diplomacy.declare_war(0, 1)
	var c = w.field_command
	var at := flat_spot()
	wipe()

	# Groups.
	var a: Dictionary = w.spawn_unit("soldier", at, 0)
	var b: Dictionary = w.spawn_unit("tank", at + Vector3(10, 0, 0), 0)
	var foreign: Dictionary = w.spawn_unit("tank", at + Vector3(-40, 0, 0), 1)
	foreign.dmg = 0.0
	a.selected = true
	b.selected = true
	press(KEY_3, true)
	a.selected = false
	b.selected = false
	ok(c.members(3).size() == 2, "Ctrl + 3 makes a group")
	press(KEY_3)
	ok(a.selected and b.selected and a.ring.visible and not foreign.selected, "3 selects it")
	c.assign(4, [a])
	ok(c.members(3).size() == 1 and c.members(4).size() == 1, "a unit belongs to one group")
	ok(c.select(9) == 0 and a.selected, "an empty group changes nothing")

	# A route.
	c.add_leg([a], at + Vector3(0, 0, 10), false)
	c.add_leg([a], at + Vector3(12, 0, 10), false)
	ok(a.target != null and a.legs.size() == 1, "legs queue up")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(w.saves.capture()))
	var rows: Array = saved.units.filter(func(u): return u.key == "soldier" and int(u.owner) == 0)
	ok(rows[0].legs.size() == 1 and int(rows[0].group) == 4, "groups and routes are saved")
	await ticks(240)
	ok(w.flat_distance(a, {"node": spot(at + Vector3(12, 0, 10))}) < 3.0 and not a.has("legs"), "the route is walked to its end")
	c.add_leg([a], at, false)
	c.add_leg([a], at + Vector3(0, 0, 10), false)
	press(KEY_H)
	w.order_move([a], at + Vector3(5, 0, 5))
	ok(not a.has("legs"), "a plain order replaces the route")
	wipe()

	# Smoke.
	var t1: Dictionary = w.spawn_unit("tank", at, 0)
	var t2: Dictionary = w.spawn_unit("tank", at + Vector3(0, 0, 16), 1)
	for t in [t1, t2]:
		t.hp = 100000.0
		t.max_hp = 100000.0
		t.speed = 0.0
	await ticks(60)
	ok(t1.enemy != null and t2.enemy != null, "two tanks fight")
	ok(c.smoke([t1]) == 1 and c.smoke([t1]) == 0, "smoke goes up once, then reloads")
	await ticks(60)
	ok(c.blinded(t2, t1) and c.blinded(t1, t2), "smoke hides them from each other")
	var before: float = t1.hp
	await ticks(90)
	ok(t1.hp >= before - 1.0, "and no aimed round comes through")
	if "shots" in OS.get_cmdline_user_args():
		w.hud.hide()
		for n in w.find_children("*", "MultiMeshInstance3D", true, false): n.hide()
		RenderingServer.render_loop_enabled = true
		var cam := Camera3D.new()
		w.add_child(cam)
		cam.current = true
		cam.look_at_from_position(at + Vector3(34, 20, 6), at + Vector3(0, 2, 8))
		c.screen(at + Vector3(0, 0, 8))
		for i in range(60): await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://build/field-smoke.png")
		w.camera.current = true
		RenderingServer.render_loop_enabled = false
	await ticks(420)
	ok(c.clouds.is_empty(), "it clears")
	await ticks(150)
	ok(t1.hp < before or t2.hp < 100000.0, "and the fight goes on")
	wipe()

	# Facing.
	var hull: Dictionary = w.spawn_unit("tank", at, 0)
	hull.heading = 0.0
	var gun: Dictionary = {"key": "tank", "owner": 1, "node": Node3D.new(), "munition": "shell"}
	w.add_child(gun.node)
	gun.node.position = at + Vector3(0, 0, 20)
	var front: float = c.facing_mult(hull, gun)
	gun.node.position = at + Vector3(20, 0, 0)
	var side: float = c.facing_mult(hull, gun)
	gun.node.position = at + Vector3(0, 0, -20)
	var rear: float = c.facing_mult(hull, gun)
	gun.munition = "atgm"
	ok(front < 1.0 and side > 1.0 and rear > side and c.facing_mult(hull, gun) == 1.0, "front, flank and rear; a top attack goes over all of them")

	# Tracks.
	w.order_move([hull], at + Vector3(0, 0, 25))
	await ticks(60)
	c.break_track(hull)
	hull.last_hit = w.game_time
	var stood: Vector3 = hull.node.position
	await ticks(60)
	ok(hull.node.position.distance_to(stood) < 0.5 and hull.target != null, "a broken track stops it, its orders kept")
	hull.last_hit = -100.0
	hull.track_left = 1.0
	await ticks(300)
	ok(not hull.has("track_left") and w.flat_distance(hull, {"node": spot(at + Vector3(0, 0, 25))}) < 5.0, "mended, it goes on")
	wipe()

	# Falling back.
	var squad := []
	for k in range(4):
		squad.append(w.spawn_unit("soldier" if k < 2 else "tank", at + Vector3(k * 7.0 - 10.0, 0, 0), 0))
	var foe: Dictionary = w.spawn_unit("tank", at + Vector3(0, 0, 45), 1)
	foe.dmg = 0.0
	foe.speed = 0.0
	foe.hp = 100000.0
	await ticks(3)
	ok(c.fall_back(squad) == 4 and not c.clouds.is_empty(), "the group falls back behind smoke")
	var movers: int = squad.filter(func(u): return u.target != null).size()
	ok(movers == 2, "half moves while half stays")
	await ticks(1500)
	var gone := INF
	for u in squad: gone = minf(gone, u.node.position.distance_to(foe.node.position))
	ok(gone > 75.0 and c.withdrawals.is_empty(), "everyone ends further from the enemy (%.0f m)" % gone)
	print("FIELD_COMMAND %s (%d ok, %d failed)" % ["PASS" if failed == 0 else "FAIL", passed, failed])
	quit(0 if failed == 0 else 1)

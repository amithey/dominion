extends SceneTree
## Buildings break where they are hit (scripts/building_wounds.gd): a round aimed at a building lands on its wall, the hole
## opens there and not elsewhere, pieces fly out of it and come to rest on the ground, bullets chip before they break
## through, more hits widen or add holes up to the limit, repairs close them, a save keeps them, and a destroyed building
## comes down into a heap. The damage a building takes is what it was without any of this.
var errors: Array[String] = []
var passed := 0
var w: Node

func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	print(("ok   " if ok else "FAIL ") + label)
	if ok: passed += 1
	else: errors.append(label)

func flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

func spawn(key: String, at: Vector3, owner: int) -> Dictionary:
	var b: Dictionary = w.place_building(key, at, owner, true)
	b.supplied = true
	return b

func gun(at: Vector3) -> Dictionary:
	var n := Node3D.new()
	w.add_child(n)
	n.global_position = at
	return {"owner": 1, "node": n, "key": "tank", "vehicle": true, "dead": false, "dmg": 60.0}

func run() -> void:
	seed(11)
	set_meta("match_config", {"map": "island", "players": 2, "nation": 0, "opening": "light", "style": "sandbox"})
	change_scene_to_file("res://world.tscn")
	for i in range(40000):
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true and current_scene.get("menu") != null:
			w = current_scene
			break
	w.start_match("easy"); w.menu.close(); w.saves.autosave_every = 0
	preload("res://tools/test_kit.gd").quiet(w)
	w.set_physics_process(false)
	w.ai.set_physics_process(false)
	for node in [w.effects, w.effects.debris, w.wounds]: node.set_physics_process(false)
	w.diplomacy.declare_war(0, 1)
	var W: Node = w.wounds
	var F := preload("res://scripts/firepower.gd")
	var hq: Dictionary = w.buildings.filter(func(b): return b.owner == 0 and b.key == "hq")[0]
	var hex: Vector2i = w.logistics.world_hex(hq.root.position) + Vector2i(5, -3)
	var keys := ["cityHall", "apartments", "cottage", "warehouse", "bank", "barracks"]
	var town: Array = []
	for i in range(keys.size()):
		town.append(spawn(keys[i], w.logistics.hex_center(hex + Vector2i((i % 3) * 2, (i / 3) * 2)), 0))
	await process_frame

	# ---- a round meets the wall that faces the gun
	var on_wall := 0
	var tries := 0
	var inside := true
	for b in town:
		for k in range(12):
			var a := TAU * k / 12.0
			var from: Vector3 = b.root.global_position + Vector3(cos(a), 0, sin(a)) * 60.0 + Vector3.UP * 1.8
			var mark: Vector3 = W.aim(b, from)
			tries += 1
			var line: Dictionary = W.meet(b, from, mark - from)
			if line.is_empty() or from.distance_to(line.at) > from.distance_to(mark) - 2.0: on_wall += 1   # nothing of the building in the way
			if not W.holds(b, mark): inside = false
	check(on_wall >= tries * 0.9, "a round is aimed at a wall it can reach from the gun (%d of %d)" % [on_wall, tries])
	check(inside, "and always on the building itself, so it counts as a hit")

	# ---- the hole is where the round struck, and only there
	var hall: Dictionary = town[0]
	var shooter := gun(hall.root.global_position + Vector3(50, 1.8, 0))
	var hp0: float = hall.hp
	var alive0: int = w.effects.debris.alive()
	var mark: Vector3 = W.aim(hall, shooter.node.global_position)
	F.detonate(w, shooter, "shell", mark, 60.0)
	check(hall.wounds.size() == 1, "a tank shell opens one hole")
	var hole: Vector3 = hall.root.to_global(hall.wounds[0].at)
	check(hole.distance_to(mark) < 3.0, "it is where the shell struck (%.1f m from the mark)" % hole.distance_to(mark))
	check(hall.wounds[0].normal.dot(Vector3.RIGHT) > -0.1, "on a face turned to the gun, or over it")
	check(w.effects.debris.alive() >= alive0 + 8, "pieces fly out of it (%d)" % (w.effects.debris.alive() - alive0))
	check(not shooter.has("hit_at") and not shooter.has("hit_dir"), "and the gun forgets the spot: its next target is not struck there")
	W.step(0.01)
	var dressed: Array = hall._wounded
	check(dressed.size() >= 1 and dressed.size() <= W.walls(hall).size(), "only the parts it touched wear the broken skin (%d of %d)" % [dressed.size(), W.walls(hall).size()])
	check(absf((hp0 - hall.hp) - 60.0 * w.effectiveness(shooter, hall)) < 60.0, "the building lost what a shell takes (%.0f)" % (hp0 - hall.hp))

	# ---- the pieces fall and lie on the ground
	var D: Node = w.effects.debris
	for i in range(240):
		D._physics_process(1.0 / 30.0)
		W.step(1.0 / 30.0)
	var buried := 0
	var floating := 0
	for i in range(D.POOL):
		if D._age[i] < 0.0: continue
		var p: Vector3 = D._pos[i]
		if p.y < w.height_at(p.x, p.z) - 0.1: buried += 1
		if D._spin[i] != 0.0: floating += 1
	check(D.alive() > 5 and buried == 0 and floating <= 2, "after eight seconds %d pieces lie at its foot (%d under the ground, %d still moving)" % [D.alive(), buried, floating])

	# ---- bullets
	var home: Dictionary = town[2]
	var rifle := gun(home.root.global_position + Vector3(0, 1.4, 40))
	rifle.munition = "bullet"
	rifle.key = "soldier"
	var at: Vector3 = W.aim(home, rifle.node.global_position)
	rifle.hit_at = at
	rifle.hit_dir = at - rifle.node.global_position
	w.damage(home, home.max_hp * 0.01, rifle)
	check(home.get("wounds", []).is_empty(), "a burst of rifle fire chips the wall")
	for i in range(30): w.damage(home, home.max_hp * 0.01, rifle)
	check(home.get("wounds", []).size() >= 1 and home.wounds[0].r < 1.0, "sustained fire breaks a small hole")

	# ---- many hits
	var block: Dictionary = town[1]
	for i in range(30):
		block.hp = block.max_hp * 0.7
		var g := gun(block.root.global_position + Vector3(cos(i), 0.03, sin(i)) * 50.0)
		F.detonate(w, g, "missile", W.aim(block, g.node.global_position), 20.0)
		g.node.free()
	check(block.wounds.size() <= W.MAX_WOUNDS and block.wounds.size() >= 3, "thirty missiles leave %d holes, no more than are drawn" % block.wounds.size())
	check(block.wounds.all(func(x): return x.r <= W.MAX_RADIUS + 0.01), "and none grows without end")

	# ---- a save keeps them; repairs close them
	var saved: Array = JSON.parse_string(JSON.stringify(W.state(block)))
	var first: Vector3 = block.wounds[0].at
	W.restore(block, saved, float(block.wound_deficit))
	check(block.wounds.size() == saved.size() and (block.wounds[0].at as Vector3).distance_to(first) < 0.01, "a save keeps every hole in its place")
	W.restore(block, [[1, 2], "x", [0, 0, 0, 0, 1, 0, 1.0, "cheese"]], 0.0)
	check(block.wounds.is_empty(), "a damaged save opens none")
	W.step(0.01)
	hall.hp = hall.max_hp
	W.mended(hall)
	check(hall.wounds.is_empty() and hall._wounded.is_empty(), "a repaired building is whole again")
	var clean := true
	for mi in W.walls(hall):
		for s in range(mi.mesh.get_surface_count()):
			var worn := mi.get_surface_override_material(s) as ShaderMaterial
			if worn != null and worn.shader == W.SHADER: clean = false       # weathered walls wear a shader of their own
	check(clean, "in its own materials")

	# ---- it comes down
	F.detonate(w, gun(town[4].root.global_position + Vector3(40, 2, 0)), "bomb", town[4].root.global_position + Vector3.UP * 2.0, 100000.0)
	var bank: Dictionary = town[4]
	check(bank.dead and bank.has("_ruin") and bank.root.get_node_or_null("Heap") != null, "a destroyed building starts to come down")
	var top0: float = bank._ruin.x
	for i in range(150):
		W.step(1.0 / 30.0)
		D._physics_process(1.0 / 30.0)
	check(bank._ruin.x < top0 - 2.0 and W._falling.is_empty() and bank.root.get_node("Heap").scale.y > 0.5, "and ends as broken walls %.1f m high over a heap" % (bank._ruin.x - bank.root.global_position.y))

	# ---- cost
	var t0 := Time.get_ticks_usec()
	for i in range(200): W.aim(town[5], town[5].root.global_position + Vector3(40, 2, i * 0.1))
	var aim_us := (Time.get_ticks_usec() - t0) / 200.0
	t0 = Time.get_ticks_usec()
	var g2 := gun(town[5].root.global_position + Vector3(40, 2, 0))
	for i in range(20): F.detonate(w, g2, "shell", W.aim(town[5], g2.node.global_position), 1.0)
	print("COST aim %.0f us, shell on a building %.0f us" % [aim_us, (Time.get_ticks_usec() - t0) / 20.0])
	check(aim_us < 4000.0, "aiming at a wall is cheap (%.0f us)" % aim_us)

	if errors.is_empty(): print("BUILDING_WOUNDS PASS: %d checks" % passed)
	else: print("BUILDING_WOUNDS FAIL: %s" % "; ".join(errors))
	quit(0 if errors.is_empty() else 1)

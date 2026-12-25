extends SceneTree
## How units carry themselves, after Defilade: a vehicle backs up to a mark behind it, turns with weight, runs its tracks against
## each other when it pivots, rolls to a halt; a lorry shunts instead of spinning; a turret stays on its target while the hull
## turns; a helicopter slides round its target with its nose on it; an aeroplane dives on its own; a ship loses her way slowly.
## Run: Godot --headless --path native/godot --script res://tools/movement-feel-check.gd
const DT := 1.0 / 30.0
var w: Node
var errors: Array[String] = []
var passed := 0

func _initialize() -> void: call_deferred("run")

func check(ok: bool, label: String) -> void:
	print(("ok   " if ok else "FAIL ") + label)
	if ok: passed += 1
	else: errors.append(label)

func step(n := 1) -> void:
	for i in range(n):
		w._physics_process(DT)
		w.effects._physics_process(DT)

func flat(a: Vector3, b: Vector3) -> float: return Vector2(a.x - b.x, a.z - b.z).length()

func remove(u: Dictionary) -> void:
	w.units.erase(u)
	u.node.queue_free()

## Open, level, dry ground `room` metres round.
func open_field(room: float) -> Vector3:
	var best: Vector3 = w.start
	var least := INF
	for gx in range(-12, 13):
		for gz in range(-12, 13):
			var c: Vector3 = w.start + Vector3(gx * 22.0, 0, gz * 22.0)
			var lo := INF
			var hi := -INF
			var ok := true
			for i in range(16):
				for r in [0.0, room * 0.5, room]:
					var p: Vector3 = c + Vector3(cos(i * TAU / 16.0), 0, sin(i * TAU / 16.0)) * r
					var y: float = w.height_at(p.x, p.z)
					ok = ok and y > float(w.map.seaLevel) + 1.0 and w.open_ground(p)
					lo = minf(lo, y); hi = maxf(hi, y)
			if ok and hi - lo < least:
				least = hi - lo
				best = Vector3(c.x, w.height_at(c.x, c.z), c.z)
	return best

func put(key: String, at: Vector3, owner := 0) -> Dictionary:
	var u: Dictionary = w.spawn_unit(key, Vector3(at.x, w.height_at(at.x, at.z), at.z), owner)
	u.heading = 0.0
	step(5)
	return u

func run() -> void:
	set_meta("match_config", {"map": "island", "players": 2, "nation": 0, "opening": "light", "style": "sandbox"})
	change_scene_to_file("res://world.tscn")
	for i in range(40000):
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true and current_scene.get("menu") != null:
			w = current_scene
			break
	w.start_match("easy")
	w.menu.close()
	preload("res://tools/test_kit.gd").quiet(w)
	w.ai.set_physics_process(false)
	w.set_physics_process(false)
	w.effects.set_physics_process(false)
	w.economy.grant_test_resources()
	var field := open_field(45.0)
	w.cam_focus = field; w.cam_dist = 25.0; w.cam_dist_target = 25.0; w.cam_ground = INF; w.update_camera(1.0)

	# ------------------------------------------------------------ backing up
	var tank := put("tank", field)
	var from: Vector3 = tank.node.position
	w.order_move([tank], from + Vector3(0, 0, -12))
	var turned := 0.0
	for i in range(300):
		step()
		turned = maxf(turned, absf(angle_difference(0.0, tank.heading)))
		if tank.target == null and float(tank.cur_speed) == 0.0: break
	check(turned < 0.3 and flat(tank.node.position, from + Vector3(0, 0, -12)) < 1.0, "a tank backs up to a mark 12 m behind it, its front where it was (turned %.2f rad, %.1f m off)" % [turned, flat(tank.node.position, from + Vector3(0, 0, -12))])
	# far behind it, no enemy: it turns round; with an enemy before it, it backs away
	from = tank.node.position
	var h0: float = tank.heading
	w.order_move([tank], from + Vector3(0, 0, -32))
	var peak := 0.0
	var spin_l := 0.0
	var spin_r := 0.0
	for i in range(420):
		var u0: float = tank.get("track_u", 0.0)
		var u1: float = tank.get("track_u2", 0.0)
		step()
		peak = maxf(peak, absf(float(tank.yaw_rate)))
		if float(tank.cur_speed) < 0.1 and absf(float(tank.yaw_rate)) > 0.4:
			spin_l += angle_difference(u0 * TAU, float(tank.get("track_u", 0.0)) * TAU)
			spin_r += angle_difference(u1 * TAU, float(tank.get("track_u2", 0.0)) * TAU)
		if tank.target == null and float(tank.cur_speed) == 0.0: break
	check(absf(angle_difference(tank.heading, h0 + PI)) < 0.4, "to a mark 32 m behind it, with no enemy near, it turns round and drives")
	check(peak > 0.7 and peak <= 1.02, "a battle tank comes round at its own weight (%.2f rad/s)" % peak)
	if tank.tracks.size() >= 2:
		check(spin_l * spin_r < 0.0 and absf(spin_l) > 0.1, "its tracks run against each other as it turns on the spot (%.1f and %.1f)" % [spin_l, spin_r])
	remove(tank)
	w.diplomacy.declare_war(0, 1)
	tank = put("tank", field)
	var foe := put("tank", field + Vector3(0, 0, 36), 1)
	foe.hp = 1.0e7; foe.dmg = 0.0
	tank.hp = 1.0e7
	from = tank.node.position
	w.order_move([tank], from + Vector3(0, 0, -34))
	turned = 0.0
	for i in range(420):
		step()
		turned = maxf(turned, absf(angle_difference(0.0, tank.heading)))
		if tank.target == null and float(tank.cur_speed) == 0.0: break
	check(turned < 0.6 and flat(tank.node.position, from) > 30.0, "with an enemy before it, it backs away 34 m with its front to him (turned %.2f rad)" % turned)

	# ------------------------------------------------------------ the turret stays on its target while the hull turns
	tank.node.position = field
	tank.heading = 0.0
	tank.enemy = foe
	tank.forced = true
	step(60)
	var worst := 0.0
	for i in range(60):
		tank.heading = wrapf(float(tank.heading) + 0.8 * DT, -PI, PI)   # the hull is turned under it
		tank.enemy = foe
		step()
		var bearing := atan2(foe.node.position.x - tank.node.position.x, foe.node.position.z - tank.node.position.z)
		worst = maxf(worst, absf(angle_difference(float(tank.heading) + float(tank.turret_yaw), bearing)))
	check(worst < 0.1, "the gun stays on its target while the hull turns under it (%.3f rad at worst)" % worst)
	remove(tank)

	# ------------------------------------------------------------ rolling to a halt
	tank = put("tank", field + Vector3(0, 0, -30))
	foe.node.position = field + Vector3(0, 0, 400)
	w.order_move([tank], field + Vector3(0, 0, 20))
	step(120)
	var v0: float = tank.cur_speed
	var stop_at: Vector3 = tank.node.position
	w.field_command.stop([tank])
	tank.enemy = null
	var t_stop := 0
	while float(tank.cur_speed) > 0.0 and t_stop < 200:
		step(); t_stop += 1
	var rolled := flat(tank.node.position, stop_at)
	check(v0 > 3.0 and rolled > 0.8 and rolled < 5.0 and t_stop > 10, "told to stop at %.1f m/s, it rolls %.1f m over %.1f s" % [v0, rolled, t_stop * DT])
	remove(tank)

	# ------------------------------------------------------------ a lorry shunts
	var lorry := put("supplyTruck", field)
	var mark: Vector3 = field + Vector3(0, 0, -30)
	w.order_move([lorry], mark)
	var backed := false
	var standing_spin := 0.0
	var t_round := -1.0
	for i in range(700):
		step()
		backed = backed or float(lorry.get("gear", 1.0)) < 0.0
		if float(lorry.cur_speed) < 0.1: standing_spin = maxf(standing_spin, absf(float(lorry.yaw_rate)))
		if t_round < 0.0 and absf(angle_difference(lorry.heading, PI)) < 0.6: t_round = i * DT
		if lorry.target == null and float(lorry.cur_speed) == 0.0: break
	check(backed and standing_spin < 0.75, "a lorry shunts to come about; it does not spin where it stands (%.2f rad/s standing)" % standing_spin)
	check(t_round > 0.0 and t_round < 12.0 and flat(lorry.node.position, mark) < 1.6, "and it gets there (round in %.1f s, %.1f m off)" % [t_round, flat(lorry.node.position, mark)])
	remove(lorry)

	# ------------------------------------------------------------ men
	var men: Array = []
	for i in range(6): men.append(put("soldier", field + Vector3(i * 2.3, 0, 0)))
	w.order_move(men, field + Vector3(4, 0, 26))
	var first := -1
	var last := -1
	var lean := 0.0
	for i in range(240):
		step()
		var off: int = men.filter(func(m): return float(m.get("cur_speed", 0.0)) > 0.5).size()
		if first < 0 and off > 0: first = i
		if last < 0 and off == men.size(): last = i
		for m in men: lean = maxf(lean, Vector2(m.get("lean", Vector2.ZERO)).length())
	check(last - first >= 3 and last < 25, "a squad is off man after man (%.2f s from first to last)" % ((last - first) * DT))
	check(lean > 0.05 and men.all(func(m): return m.target == null and Vector2(m.lean) == Vector2.ZERO), "men lean into their run and stand straight when they arrive (%.2f rad)" % lean)
	for m in men: remove(m)

	# ------------------------------------------------------------ a helicopter in a fight
	foe.node.position = Vector3(field.x, w.height_at(field.x, field.z), field.z)
	foe.target = null
	var heli := put("helicopter", field + Vector3(0, 0, -16))
	heli.air_state = "ready"; heli.sortie_left = 9999.0; heli.ammo = 999; heli.hp = 1.0e7; heli.strafe_hp = 1.0e7
	heli.enemy = foe
	heli.forced = true
	step(90)
	var path := 0.0
	var off_nose := 0.0
	var far := 0.0
	var fired0: int = w.shots_fired
	var prev: Vector3 = heli.node.position
	for i in range(450):
		heli.enemy = foe
		step()
		path += flat(heli.node.position, prev)
		prev = heli.node.position
		far = maxf(far, flat(prev, foe.node.position))
		if i > 30: off_nose = maxf(off_nose, absf(angle_difference(heli.heading, atan2(foe.node.position.x - prev.x, foe.node.position.z - prev.z))))
	check(path > 20.0 and far <= float(heli.range), "a helicopter slides round its target (%.0f m in 15 s), never out of reach (%.0f of %.0f m)" % [path, far, float(heli.range)])
	check(off_nose < 0.7 and w.shots_fired > fired0, "with its nose on it, firing (%.2f rad off at worst, %d shots)" % [off_nose, w.shots_fired - fired0])
	remove(heli)

	# ------------------------------------------------------------ an attack dive
	var jet := put("jet", field + Vector3(0, 0, -160))
	jet.air_state = "ready"; jet.sortie_left = 9999.0; jet.ammo = 999
	jet.enemy = foe; jet.forced = true
	var low := INF
	var high := -INF
	for i in range(700):
		if jet.dead: break
		jet.enemy = foe
		step()
		var over: float = jet.node.position.y - maxf(w.height_at(jet.node.position.x, jet.node.position.z), float(w.map.seaLevel))
		low = minf(low, over); high = maxf(high, over)
	check(low < float(jet.altitude) - 2.0 and low > 12.0, "an aeroplane comes down on its target (%.1f m over the ground at the lowest, %.0f m cruising)" % [low, float(jet.altitude)])
	remove(jet)

	# ------------------------------------------------------------ a ship loses her way
	var sea = w.water_near(w.start, 320, 3.0)
	if sea != null:
		var ship: Dictionary = w.spawn_unit("gunboat", sea, 0)
		var out: Vector3 = sea - w.start
		out.y = 0.0
		ship.heading = atan2(out.x, out.z)
		w.order_move([ship], sea + out.normalized() * 150.0)
		step(150)
		var knots: float = ship.sailing_speed
		ship.target = null
		var where: Vector3 = ship.node.position
		step(1)
		var after: float = ship.sailing_speed
		step(300)
		check(knots > 1.0 and after > knots * 0.9 and flat(ship.node.position, where) > 1.0 and float(ship.sailing_speed) < 0.1, "a ship glides on when her engines stop (%.1f m from %.1f m/s)" % [flat(ship.node.position, where), knots])
	print("MOVEMENT_FEEL %d passed, %d failed" % [passed, errors.size()])
	for e in errors: print("  FAILED: " + e)
	print("MOVEMENT_FEEL_CHECK %s" % ("PASS" if errors.is_empty() else "FAIL"))
	quit(0 if errors.is_empty() else 1)

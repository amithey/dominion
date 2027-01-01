extends SceneTree
## Soldiers and hulls as bodies (squad_figures.gd, gait.gd, motion.gd, running_gear.gd): the men of a squad follow in the leader's tracks, keep
## off hulls, trees and each other, leap aside, lie down under fire and get up, are thrown by a blast and land; a leader walks when he
## goes slowly; a tank killed on the move rolls on; a hull pushes trees over and leaves boulders standing; wheels keep to the ground.
## Run: Godot --headless --path native/godot --script res://tools/squad-motion-check.gd
const DT := 1.0 / 30.0
var w: Node
var f: Node
var errors: Array[String] = []
var passed := 0
var fastest := 0.0             # the longest step any man on his feet took, as a speed
var closest := INF

func _initialize() -> void: call_deferred("run")

func check(ok: bool, label: String) -> void:
	print(("ok   " if ok else "FAIL ") + label)
	if ok: passed += 1
	else: errors.append(label)

func flat(a: Vector3, b: Vector3) -> float: return Vector2(a.x - b.x, a.z - b.z).length()

## The world and the men `n` steps on. `each` sees every step.
func step(n := 1, each := Callable()) -> void:
	for i in range(n):
		w._physics_process(DT)
		w.effects._physics_process(DT)
		f._turn += 1
		f._step = DT
		for u in w.units:
			if not u.has("squad") or u.dead: continue
			var was := {}
			for m in u.get("mates", []): was[m] = m.pos
			f._squad(u, DT, 20.0)
			for m in u.get("mates", []):
				if was.has(m) and not m.air: fastest = maxf(fastest, flat(m.pos, was[m]) / DT)
		f._fallen(DT, Transform3D.IDENTITY)
		if each.is_valid(): each.call()

func put(key: String, at: Vector3, heading := 0.0, owner := 0) -> Dictionary:
	var u: Dictionary = w.spawn_unit(key, Vector3(at.x, w.height_at(at.x, at.z), at.z), owner)
	u.heading = heading
	w.place_on_ground(u, u.node.position)
	return u

func clear() -> void:
	for u in w.units.duplicate(): u.node.queue_free()
	w.units.clear()
	f.fallen.clear()

func inside(m, hull: Dictionary) -> float:
	var rel: Vector3 = m.pos - hull.node.position
	var way := Vector3(sin(hull.heading), 0, cos(hull.heading))
	return Vector2(rel.dot(way) / 3.5, rel.dot(Vector3(way.z, 0, -way.x)) / 1.7).length()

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

func run() -> void:
	seed(5)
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
	w.diplomacy.declare_war(0, 1)
	f = w.squads.figures
	f.set_process(false)
	f.on = true
	f.drawing = false
	var field := open_field(40.0)
	clear()

	# On the march, and round a corner.
	var squad := put("soldier", field + Vector3(0, 0, -20))
	step(5)
	check(squad.get("mates", []).size() == int(squad.squad) - 1, "a squad of %d has its men about the leader" % int(squad.squad))
	var track := PackedVector3Array()
	var off_track := [0.0]
	var longest := [0.0]
	w.order_move([squad], field + Vector3(0, 0, 8))
	var watch := func():
		track.append(squad.node.position)
		for m in squad.mates:
			longest[0] = maxf(longest[0], flat(m.pos, squad.node.position))
			for o in squad.mates:
				if o != m and squad.cur_speed > 3.0: closest = minf(closest, flat(m.pos, o.pos))
	step(75, watch)
	w.order_move([squad], field + Vector3(24, 0, 2))
	step(30, watch)
	step(60, func():
		watch.call()
		for m in squad.mates:
			var near := INF
			for p in track: near = minf(near, flat(p, m.pos))
			off_track[0] = maxf(off_track[0], near))
	check(off_track[0] < 2.6, "round a corner the men keep to the leader's own tracks (%.1f m off at worst)" % off_track[0])
	check(longest[0] < 14.0, "nobody is left behind on the march (%.1f m at worst)" % longest[0])
	check(closest > 0.35, "men do not run through each other (%.2f m at the closest)" % closest)
	check(fastest < 11.0, "nobody jumps from place to place (%.1f m/s at most)" % fastest)
	step(150)
	check(squad.mates.all(func(m): return flat(m.pos, squad.node.position) < 6.5 and m.pace < 0.3), "when he halts they come up and stand")
	var watched := {}
	for m in squad.mates: watched[int(round(wrapf(m.yaw, -PI, PI) / (PI * 0.5)))] = true
	check(watched.size() >= 3, "and keep watch to every side")

	# A parked tank in the way, and one that drives at them.
	clear()
	squad = put("soldier", field + Vector3(0, 0, -16))
	var parked := put("tank", field + Vector3(1, 0, 0), 0.7)
	w.order_move([squad], field + Vector3(0, 0, 14))
	var through := [INF]
	step(240, func():
		for m in squad.mates: through[0] = minf(through[0], inside(m, parked)))
	check(through[0] > 0.72, "they go round a parked tank, not through it (%.2f of its hull at the nearest)" % through[0])
	clear()
	squad = put("soldier", field + Vector3(0, 0, 0), PI * 0.5)
	step(60)
	var driver := put("tank", field + Vector3(0, 0, -24), 0.0)
	w.order_move([driver], field + Vector3(0, 0, 22))
	var run_over := [INF]
	step(300, func():
		for m in squad.mates: run_over[0] = minf(run_over[0], inside(m, driver)))
	check(run_over[0] > 0.6, "they leap out of a tank's way (%.2f)" % run_over[0])

	# Under fire in the open, and after it.
	clear()
	squad = put("soldier", field)
	step(20)
	for i in range(60):
		squad.suppressed = 1.0
		step()
	check(squad.mates.all(func(m): return m.down >= 1.0) and squad.get("prone", 0.0) >= 1.0, "pinned in the open, the whole squad lies down, its leader too")
	squad.suppressed = 0.0
	step(75)
	check(squad.mates.all(func(m): return m.down <= 0.0) and not squad.has("prone"), "and gets up when the fire lifts")
	check(squad.clip in [squad.idle_clip, squad._gaits.idle_scan], "the leader stands as before (%s)" % squad.clip)

	# A shell among them.
	squad.hp = 1.0e5; squad.max_hp = 1.0e5
	var hit: Vector3 = squad.mates[0].pos + Vector3(0.8, 0, 0)
	w.Motion.shove(squad, hit, 0.9)
	step()
	check(squad.mates[0].air, "a shell throws the man beside it into the air")
	var high := [0.0]
	step(75, func():
		for m in squad.mates: high[0] = maxf(high[0], m.pos.y - w.height_at(m.pos.x, m.pos.z)))
	check(high[0] > 0.5 and high[0] < 6.0 and not squad.mates.any(func(m): return m.air), "up to %.1f m, and down again" % high[0])
	step(120)
	check(squad.mates.all(func(m): return m.down <= 0.0 and flat(m.pos, squad.node.position) < 6.5), "the living get up and come back")
	hit = squad.node.position + Vector3(2, 0, 0)
	w.kill(squad)
	w.Motion.shove(squad, hit, 1.0)
	step()
	check(f.fallen.size() == 8 and f.fallen.any(func(d): return d.man.air), "a squad wiped out by a shell is thrown about by it (%d of 8 men)" % f.fallen.filter(func(d): return d.man.air).size())
	step(90)
	check(not squad.has("fling") and absf(squad.node.position.y - w.height_at(squad.node.position.x, squad.node.position.z)) < 0.1 and not f.fallen.any(func(d): return d.man.air), "and all of them come to rest on the ground")

	# Going slowly he walks.
	clear()
	squad = put("soldier", field + Vector3(0, 0, -10))
	w.order_move([squad], field + Vector3(0, 0, 14))
	squad.pace = 1.6
	step(60)
	check(squad.clip == squad._gaits.walk_gun, "at 1.6 m/s the leader walks")
	squad.pace = INF
	step(40)
	check(squad.clip == squad.run_clip, "and at full speed he runs")

	# A tank killed on the move.
	clear()
	var tank := put("tank", field + Vector3(0, 0, -20))
	w.order_move([tank], field + Vector3(0, 0, 20))
	step(150)
	var speed: float = tank.cur_speed
	var from: Vector3 = tank.node.position
	w.kill(tank)
	step(120)
	var rolled := flat(tank.node.position, from)
	check(rolled > 0.8 and rolled < 9.0 and not tank.has("coasting"), "a tank killed at %.1f m/s rolls on %.1f m and stops" % [speed, rolled])

	# Trees and boulders.
	clear()
	var trees: Array = w.tree_parts.keys().filter(func(k): return not w.tree_parts[k].is_empty() and w.tree_parts[k][0][0].get_meta("stands", "") == "tree")
	trees.sort_custom(func(a, b): return a.distance_to(Vector2(field.x, field.z)) < b.distance_to(Vector2(field.x, field.z)))
	var felled := false
	for k in trees:
		var c := Vector3(k.x, 0, k.y)
		if not w.open_ground(c) or not w.clear_line(c - Vector3(0, 0, 14), c + Vector3(0, 0, 14)) or not w.open_ground(c - Vector3(0, 0, 14)) or not w.open_ground(c + Vector3(0, 0, 14)): continue
		tank = put("tank", c - Vector3(0, 0, 14))
		w.order_move([tank], c + Vector3(0, 0, 14))
		var fell := [false]
		step(420, func(): fell[0] = fell[0] or w.effects.blasts._falling.any(func(e): return e.key == k))
		check(fell[0] and w.effects.blasts._down.has(k) and w.effects.blasts._falling.is_empty(), "a tank pushes over the tree it drives into")   # (without a renderer the tree's own place is not kept)
		check(flat(tank.node.position, c + Vector3(0, 0, 14)) < 3.0, "and gets where it was sent (%.1f m off)" % flat(tank.node.position, c + Vector3(0, 0, 14)))
		felled = true
		break
	check(felled, "a tree was found to drive into")
	for k in w.tree_parts:
		if not w.tree_parts[k].is_empty() and w.tree_parts[k][0][0].get_meta("stands", "") == "stone":
			check(not w.effects.blasts.push_over(w, k, Vector3.BACK), "a boulder stays where it is")
			break

	# Wheels on rough ground.
	clear()
	var lorry := put("supplyTruck", field + Vector3(-18, 0, 0), PI * 0.5)
	lorry.detail = true
	w.order_move([lorry], field + Vector3(20, 0, 3))
	var least := [INF]
	var most := [-INF]
	step(200, func():
		lorry.detail = true
		for p in w.RunningGear._parts(lorry).wheels:
			if p.size() > 6:
				least[0] = minf(least[0], p[6]); most[0] = maxf(most[0], p[6]))
	check(most[0] <= 0.1301 and least[0] >= -0.1301 and most[0] - least[0] > 0.01, "a lorry's wheels work on their springs (%.2f to %.2f m)" % [least[0], most[0]])
	print("SQUAD_MOTION %d passed, %d failed" % [passed, errors.size()])
	print("SQUAD_MOTION_CHECK " + ("PASS" if errors.is_empty() else "FAIL"))
	quit(0 if errors.is_empty() else 1)

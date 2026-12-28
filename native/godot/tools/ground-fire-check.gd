extends SceneTree
## Fire at a place on the ground, for every unit that may be ordered to: each one shoots, and the match goes on meanwhile.
## (The place had no "key", so the first unit in reach stopped every step of the match with an error.)
const Kit := preload("res://tools/test_kit.gd")
var w: Node
var errors: Array[String] = []
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	print("ok   " if ok else "FAIL ", label)
	if not ok: errors.append(label)

func run() -> void:
	seed(7)
	change_scene_to_file("res://world.tscn")
	for i in 6000:
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true and current_scene.get("menu") != null: break
	w = current_scene
	w.start_match("easy")
	w.menu.close()
	Kit.quiet(w)
	w.economy.grant_test_resources()
	var ground: Array = w.unit_defs.keys().filter(func(k): return not k in w.AIR and not k in w.NAVAL)
	var tried := 0
	for key in ground:
		var u: Dictionary = w.spawn_unit(key, w.land_point(w.start + Vector3(40, 0, 30), 30.0), 0)
		if not w.can_bombard(u):
			w.kill(u)
			continue
		tried += 1
		var at: Vector3 = u.node.position + Vector3(0, 0, clampf(float(u.range) * 0.6, 8.0, 60.0))
		at.y = w.height_at(at.x, at.z)
		w.order_bombard([u], at)
		var before := float(w.game_time)
		var shots := int(w.shots_fired)
		for i in 240:
			await physics_frame
			if int(w.shots_fired) > shots: break
		if int(w.shots_fired) == shots: print("     no shot: order %s enemy %s time %.1f reload %.1f moving %s" % [u.has("ground_attack"), u.enemy != null, float(w.game_time) - before, u.reload, u.moving])
		check(u.has("ground_attack") and int(w.shots_fired) > shots and float(w.game_time) > before, "%s fires at the ground %d m away" % [key, int(at.distance_to(u.node.position))])
		for i in 20: await physics_frame
		w.order_stop([u]) if w.has_method("order_stop") else w.order_move([u], u.node.position)
		w.kill(u)
	check(tried >= 5, "%d kinds of unit were tried" % tried)
	for e in errors: print("  FAILED: " + e)
	print("GROUND_FIRE %s" % ("PASS" if errors.is_empty() else "FAIL"))
	quit(0 if errors.is_empty() else 1)

extends SceneTree
## Films how units move, for a before-and-after: a tank told to a place behind it with an enemy in front, a lorry coming about,
## a mixed group setting off, a helicopter in a fight; squads on the march round a parked tank (march), in a fight (fight), under
## shells (shells), tanks through a wood (wood) and hit on the move (wreck);
## a jet and a helicopter shot down (crash), a tank with a wreck in its way (push), ships going down (sink), a building shot away from one side (fall). Frames go to build/<folder>/<clip>-<n>.jpg, 15 a second.
## xvfb-run -a -s "-screen 0 960x540x24" godot --path . --rendering-driver opengl3 --resolution 960x540 --fixed-fps 15 --script res://tools/movement-film.gd -- <folder> [clip ...]
var w: Node
var folder := "res://build/movement"
var ground: Vector3

func _initialize() -> void: call_deferred("run")

func film(clip: String, seconds: float, at: Callable, dist: float, pitch: float, yaw: float) -> void:
	for i in range(int(seconds * 15.0)):
		await process_frame
		var c: Vector3 = at.call()
		w.cam_focus = c; w.cam_dist = dist; w.cam_dist_target = dist
		w.camera.look_at_from_position(c + Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * dist, c)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg(folder + "/%s-%03d.jpg" % [clip, i], 0.9)
	print("clip ", clip, " ", Time.get_ticks_msec() / 1000.0)

func put(key: String, off: Vector3, heading: float, owner := 0) -> Dictionary:
	var at := ground + off
	at.y = w.height_at(at.x, at.z)
	var u: Dictionary = w.spawn_unit(key, at, owner)
	u.heading = heading
	u.hp = 1.0e6; u.max_hp = 1.0e6
	w.place_on_ground(u, at)
	u.node.reset_physics_interpolation()
	return u

func clear() -> void:
	for u in w.units.duplicate():
		u.node.queue_free()
	w.units.clear()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0: folder = "res://build/" + args[0].validate_filename()
	var clips: Array = args.slice(1) if args.size() > 1 else ["back", "lorry", "group", "heli"]
	DirAccess.make_dir_recursive_absolute(folder)
	seed(412)
	set_meta("match_config", {"map": "island", "players": 2, "nation": 0, "style": "sandbox"})
	change_scene_to_file("res://world.tscn")
	for i in range(15000):
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true: break
	w = current_scene
	w.start_match("easy")
	w.menu.close()
	preload("res://tools/test_kit.gd").quiet(w)
	w.ai.set_physics_process(false)
	w.set_process(false)
	w.economy.grant_test_resources()
	w.hud.hide()
	w.info_layer.hide()
	w.diplomacy.declare_war(0, 1)
	# A clear summer noon, and the grass mown: one is to see the men.
	var noon := 230.0
	for t in range(230, 280):
		if preload("res://scripts/daylight.gd").sun(t, Vector3.ZERO).x > preload("res://scripts/daylight.gd").sun(noon, Vector3.ZERO).x: noon = t
	w.game_time = noon
	for g in w.grass_nodes: g.hide()
	for d in w.find_children("*", "Label3D", true, false) + w.find_children("*", "Sprite3D", true, false): d.hide()
	for n in w.find_children("*", "MultiMeshInstance3D", true, false):
		if not w.squads.is_ancestor_of(n) and n.multimesh != null and n.multimesh.mesh != null and n.multimesh.mesh.get_aabb().size.y > 1.6 and not "wood" in clips: n.visible = false
	var best := INF
	for gx in range(-10, 11):
		for gz in range(-10, 11):
			var c: Vector3 = w.start + Vector3(gx * 22.0, 0, gz * 22.0)
			var lo := INF
			var hi := -INF
			var ok := true
			for i in range(12):
				for r in [0.0, 20.0, 40.0]:
					var p: Vector3 = c + Vector3(cos(i * TAU / 12.0), 0, sin(i * TAU / 12.0)) * r
					var y: float = w.height_at(p.x, p.z)
					ok = ok and y > float(w.map.seaLevel) + 1.0 and w.open_ground(p)
					lo = minf(lo, y); hi = maxf(hi, y)
			if ok and hi - lo < best:
				best = hi - lo
				ground = Vector3(c.x, w.height_at(c.x, c.z), c.z)
	w.units.duplicate().map(func(u): u.node.visible = false)
	clear()
	print("ready ", Time.get_ticks_msec() / 1000.0)
	for clip in clips:
		clear()
		match clip:
			"back":
				var t := put("tank", Vector3.ZERO, 0.0)
				var foe := put("tank", Vector3(0, 0, 34), PI, 1)
				foe.dmg = 0.0
				await film(clip, 0.7, func(): return ground + Vector3(0, 1, -5), 30.0, 0.8, 1.1)
				w.order_move([t], ground + Vector3(3, 0, -16))
				var from: String = clip + "b"
				await film(from, 8.0, func(): return ground + Vector3(0, 1, -5), 30.0, 0.8, 1.1)
			"lorry":
				var l := put("supplyTruck", Vector3.ZERO, 0.0)
				w.order_move([l], ground + Vector3(2, 0, -24))
				await film(clip, 8.0, func(): return ground + Vector3(0, 1, -4), 26.0, 0.8, 1.1)
			"group":
				var men := []
				for i in range(3): men.append(put(["tank", "ifv", "tank"][i], Vector3(i * 9.0 - 9.0, 0, 2), 0.7))
				for i in range(8): men.append(put("soldier", Vector3((i % 4) * 3.0 - 5.0, 0, -7.0 - (i / 4) * 3.0), 0.0))
				w.order_move(men, ground + Vector3(4, 0, 26))
				await film(clip, 9.0, func(): return ground + Vector3(2, 1, 9), 40.0, 0.8, 0.9)
			"heli":
				var foe := put("apc", Vector3.ZERO, 0.0, 1)
				foe.dmg = 0.0
				var h := put("helicopter", Vector3(-6, 0, -30), 0.0)
				h.air_state = "ready"; h.sortie_left = 9999.0; h.ammo = 999
				w.order_attack([h], foe)
				await film(clip, 12.0, func(): return ground + Vector3(0, 9, -5), 46.0, 0.6, 1.1)
			"march":
				put("tank", Vector3(1, 0, 6), 0.5)
				var men := [put("soldier", Vector3(-4, 0, -14), 0.0), put("soldier", Vector3(6, 0, -16), 0.0)]
				w.order_move(men, ground + Vector3(2, 0, 12))
				await film(clip, 6.5, func(): return ground + Vector3(0, 1, -1), 22.0, 0.6, 1.0)
				w.order_move(men, ground + Vector3(-14, 0, 2))
				await film(clip + "b", 6.5, func(): return ground + Vector3(-5, 1, 5), 22.0, 0.6, 1.0)
			"fight":
				var a := put("soldier", Vector3(-3, 0, -10), 0.0)
				var b := put("soldier", Vector3(2, 0, 7), PI, 1)
				for u in [a, b]: u.hp = u.max_hp
				for u in [a, b]: u.dmg = 0.0
				w.order_attack([a], b)
				b.enemy = a
				var at := func(): return ground + Vector3(0, 1, -2)
				await film(clip, 3.0, at, 19.0, 0.5, 1.3)
				for i in range(6):
					w.damage(b, b.max_hp / 9.5, a)
					w.damage(a, a.max_hp / 12.0, b)
					w.soldiers.suppress(b, 0.5)
					await film(clip + str(i), 0.9, at, 19.0, 0.5, 1.3)
			"shells":
				var gun := put("artillery", Vector3(0, 0, -60), 0.0, 1)
				gun.dmg = 0.0
				var men := [put("soldier", Vector3(-3, 0, -8), 0.0), put("soldier", Vector3(4, 0, -9), 0.0)]
				for u in men: u.max_hp = 90.0
				for u in men: u.hp = 90.0
				w.order_move(men, ground + Vector3(0, 0, 14))
				var at := func(): return ground + Vector3(0, 1, 1)
				await film(clip, 1.6, at, 22.0, 0.55, 1.2)
				for i in range(4):
					var hit: Vector3 = men[i % 2].node.position + Vector3([2.5, -2.0, 1.0, 1.5][i], 0, [-3.0, 2.0, 1.0, -1.0][i])
					w.effects.blast("shell", hit, 1.1, {"on_ground": true})
					for u in men:
						if u.dead: continue
						w.damage(u, 26.0, gun)
						w.Motion.shove(u, hit, 0.85)
					await film(clip + str(i), 1.9, at, 22.0, 0.55, 1.2)
			"wood":
				var best_wood := Vector3.ZERO
				var least := 99
				var trees: Array = w.tree_parts.keys().filter(func(k): return not w.tree_parts[k].is_empty() and w.tree_parts[k][0][0].mesh.get_aabb().size.y > 3.0 and Vector2(k.x - ground.x, k.y - ground.z).length() < 260.0)
				for k in trees:
					var c := Vector3(k.x, w.height_at(k.x, k.y), k.y + 2.0)
					if not w.open_ground(c) or not w.clear_line(c - Vector3(0, 0, 18), c + Vector3(0, 0, 18)): continue
					var struck := 0
					var round_it := 0
					for other in trees:
						if absf(other.x - k.x) < 1.6 and absf(other.y - k.y) < 12.0: struck += 1
						elif absf(other.x - k.x) < 14.0 and absf(other.y - k.y) < 16.0: round_it += 1
					if struck >= 2 and round_it < least:
						least = round_it
						best_wood = c
				ground = best_wood
				print("trees round it: ", least)
				var t := [put("tank", Vector3(0, 0, -20), 0.0)]
				w.order_move(t, ground + Vector3(0, 0, 18))
				await film(clip, 9.0, func(): return ground + Vector3(0, 2, 0), 30.0, 0.5, 1.0)
			"wreck":
				var t := [put("tank", Vector3(-3, 0, -16), 0.0), put("ifv", Vector3(5, 0, -18), 0.0)]
				w.order_move(t, ground + Vector3(0, 0, 22))
				var at := func(): return ground + Vector3(0, 1, 0)
				await film(clip, 3.2, at, 30.0, 0.7, 1.1)
				t[0].hp = 1.0
				w.kill(t[0])
				await film(clip + "b", 1.2, at, 30.0, 0.7, 1.1)
				w.kill(t[1])
				await film(clip + "c", 3.0, at, 30.0, 0.7, 1.1)
			"crash":
				for key in ["jet", "helicopter"]:
					var u := put(key, Vector3(-6 if key == "jet" else 0, 0, -48 if key == "jet" else -14), 0.0)
					u.air_state = "ready"; u.sortie_left = 9999.0
					w.order_move([u], ground + Vector3(0, 0, 200))
					for i in range(18 if key == "jet" else 14): await process_frame
					w.kill(u)
					var eye := [u.node.position]
					await film(clip + key, 5.5, func():
						if is_instance_valid(u.node): eye[0] = eye[0].lerp(Vector3(u.node.position.x, maxf(u.node.position.y * 0.6, ground.y), u.node.position.z), 0.5)
						return eye[0], 36.0, 0.5, 1.2)
					clear()
			"push":
				var hulk := put("supplyTruck", Vector3(0.6, 0, 0), 0.5, 1)
				w.kill(hulk)
				var t := [put("tank", Vector3(0, 0, -15), 0.0)]
				w.order_move(t, ground + Vector3(0, 0, 18))
				await film(clip, 7.0, func(): return ground + Vector3(0, 1, 1), 22.0, 0.6, 1.1)
			"sink":
				var sea = w.water_near(w.start, 320, 3.0)
				var ships := []
				for i in range(3):
					var s: Dictionary = w.spawn_unit("gunboat", sea + Vector3((i - 1) * 15.0, 0, 0), 0)
					s.heading = 0.3; s.phase = [0.5, 1.5, 2.5][i] / 7.0
					w.place_on_ground(s, s.node.position)
					s.node.reset_physics_interpolation()
					ships.append(s)
				for i in range(8): await process_frame
				for s in ships: w.kill(s)
				await film(clip, 11.0, func(): return sea + Vector3(0, 1, 0), 42.0, 0.45, 0.3)
			"fall":
				var b: Dictionary = w.place_building("barracks", ground, 1, true)
				var gun := put("tank", Vector3(24, 0, 2), -PI * 0.5)
				for i in range(6): await process_frame
				var at := func(): return ground + Vector3(3, 2, 0)
				for i in range(5):
					var hit: Vector3 = ground + Vector3(3.0, 2.0 + (i % 3) * 1.3, (i - 2) * 1.6)
					hit.y += w.height_at(hit.x, hit.z) - ground.y
					preload("res://scripts/firepower.gd").detonate(w, gun, "shell", hit, float(b.max_hp) * 0.15 / maxf(w.effectiveness(gun, b), 0.01))
					await film(clip + str(i), 0.5, at, 28.0, 0.5, 1.0)
				if not b.dead: w.damage(b, 1.0e7, gun)
				await film(clip + "x", 4.0, at, 28.0, 0.5, 1.0)
	quit()

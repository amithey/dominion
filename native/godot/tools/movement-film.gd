extends SceneTree
## Films how units move, for a before-and-after: a tank told to a place behind it with an enemy in front, a lorry coming about,
## a mixed group setting off, a helicopter in a fight. Frames go to build/<folder>/<clip>-<n>.jpg, 15 a second.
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
	for n in w.find_children("*", "MultiMeshInstance3D", true, false):
		if n.multimesh != null and n.multimesh.mesh != null and n.multimesh.mesh.get_aabb().size.y > 1.6: n.visible = false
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
	quit()

extends SceneTree
## The forces in a real match: armour and infantry driven across the land, then in a fight, from the strategy camera and close to.
## godot --path . --rendering-driver opengl3 --script res://tools/unit-battle-views.gd -- <folder> [map]   (needs a display)
var w: Node
var folder := "res://build/unit-battle"

func _initialize() -> void: call_deferred("run")

func shot(name: String, at: Vector3, dist: float, pitch: float, yaw: float) -> void:
	w.cam_focus = at
	w.cam_dist = dist
	w.cam_dist_target = dist
	w.trails._show()
	var eye := at + Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * dist
	w.camera.look_at_from_position(eye, at)
	for i in range(3): await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(folder + "/%s.jpg" % name, 0.92)
	print("shot ", name)

func sim(seconds: float) -> void:
	for i in range(int(seconds * 20.0)):
		w._physics_process(0.05)
		w.trails._process(0.05)

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0: folder = "res://build/" + args[0].validate_filename()
	DirAccess.make_dir_recursive_absolute(folder)
	seed(412)
	set_meta("match_config", {"map": args[1] if args.size() > 1 else "island", "players": 3, "nation": 0})
	change_scene_to_file("res://world.tscn")
	for i in range(15000):
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true: break
	w = current_scene
	print("world ready ", Time.get_ticks_msec() / 1000.0)
	w.set_physics_process(false)
	w.set_process(false)
	w.photo.previous = {"layers": []}
	w.photo.hide_overlays()
	w.hud.hide()
	w.info_layer.hide()
	if w.menu != null: w.menu.visible = false
	# Trees stand in the way, and OpenGL draws them without their colours.
	for n in w.find_children("*", "MultiMeshInstance3D", true, false):
		if n.multimesh != null and n.multimesh.mesh != null and n.multimesh.mesh.get_aabb().size.y > 1.6: n.visible = false
	# A level, open stretch of land near the capital.
	var spot: Vector3 = w.start
	var best := -INF
	for k in range(600):
		var p: Vector3 = w.start + Vector3(randf_range(-190, 190), 0, randf_range(-190, 190))
		var worst := 1.0
		for b in w.buildings:
			if b.root.position.distance_to(p) < 62.0: worst = -2.0
		for d in [Vector3.ZERO, Vector3(11, 0, 6), Vector3(22, 0, 0), Vector3(33, 0, 0), Vector3(-22, 0, 0), Vector3(0, 0, 22), Vector3(0, 0, -22), Vector3(45, 0, 0)]:
			var q: Vector3 = p + d
			if w.height_at(q.x, q.z) < w.map.seaLevel + 1.5 or not w.open_ground(q): worst = -1.0
			worst = minf(worst, w.normal_at(q.x, q.z).y)
		if worst > best:
			best = worst
			spot = p
	spot.y = w.height_at(spot.x, spot.z)
	var mine := []
	for k in range(4):
		mine.append(w.spawn_unit(["tank", "apc", "tank", "ifv"][k], spot + Vector3(-20, 0, k * 6.5 - 10), 0))
	for k in range(9):
		mine.append(w.spawn_unit(["soldier", "machineGunTeam", "rocketSoldier", "soldier", "medic"][k % 5], spot + Vector3(-13 - (k % 2) * 3, 0, k * 2.4 - 10), 0))
	for u in mine: u.heading = PI * 0.5
	for u in mine: w.order_move([u], u.node.position + Vector3(27, 0, 0))
	sim(6.0)
	await shot("advance", spot + Vector3(-4, 0, 0), 46.0, 0.86, 0.35)
	await shot("advance-close", mine[0].node.position + Vector3(0, 1, 2), 16.0, 0.6, 0.9)
	await shot("infantry", mine[6].node.position + Vector3(0, 1, 0), 12.0, 0.6, 0.6)
	var foes := []
	for k in range(4):
		foes.append(w.spawn_unit(["tank", "ifv", "soldier", "soldier"][k], spot + Vector3(38, 0, k * 6 - 9), 1))
	w.ai.declare_war(1, false)
	mine[1].hp = mine[1].max_hp * 0.3
	mine[2].hp = mine[2].max_hp * 0.55
	for u in mine:
		if u.dmg > 0: w.order_attack([u], foes[0])
	sim(2.5)
	await shot("fight", spot + Vector3(16, 0, 0), 52.0, 0.86, 0.35)
	await shot("fight-close", mine[1].node.position + Vector3(0, 1, 2), 18.0, 0.62, 0.7)
	print("trail tiles ", w.trails.tiles.size())
	quit(0)

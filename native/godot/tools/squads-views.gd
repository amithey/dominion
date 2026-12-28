extends SceneTree
## Pictures of squads (squads.gd): standing, on the march, in a fight, after losses and from the usual height of play
## (build/squad-*.png), and what drawing them costs. Needs a real renderer:
## VK_ICD_FILENAMES=... xvfb-run -a -s "-screen 0 1600x900x24" godot --path . --rendering-driver vulkan --resolution 1600x900 --script res://tools/squads-views.gd
var w: Node
var cam: Camera3D

func _initialize() -> void: call_deferred("run")

func shot(name: String, at: Vector3, distance: float, pitch: float, yaw: float) -> void:
	if cam == null:
		cam = Camera3D.new()
		cam.fov = 40
		cam.far = 2000.0
		w.add_child(cam)
	cam.current = true
	cam.look_at_from_position(at + Vector3(sin(yaw), 0, cos(yaw)) * distance + Vector3(0, 1.1 + pitch * distance, 0), at + Vector3(0, 1.0, 0))
	for i in range(6): await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/squad-%s.png" % name)
	print("%s: %d men drawn, %d draws" % [name, w.squads.figures.drawn, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])

func seconds(s: float) -> void:
	var until: float = w.game_time + s
	while w.game_time < until: await process_frame

func run() -> void:
	set_meta("match_config", {"map": "island", "players": 2, "nation": 0, "style": "sandbox"})
	change_scene_to_file("res://world.tscn")
	for i in range(40000):
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true and current_scene.get("menu") != null:
			w = current_scene
			break
	w.start_match("easy")
	w.menu.close()
	w.saves.autosave_every = 0
	w.hud.hide()
	paused = false
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build"))
	seed(7)
	var spot: Vector3 = w.start
	for tries in range(3000):
		var p: Vector3 = w.start + Vector3(randf_range(-220, 220), 0, randf_range(-220, 220))
		var good: bool = w.height_at(p.x, p.z) > 2.0
		for d in [Vector3.ZERO, Vector3(12, 0, 0), Vector3(-12, 0, 0), Vector3(0, 0, 12), Vector3(0, 0, -12), Vector3(30, 0, 0), Vector3(45, 0, 0)]:
			good = good and w.open_ground(p + d) and w.normal_at(p.x + d.x, p.z + d.z).y > 0.97 and w.buildings.all(func(b): return b.root.position.distance_to(p + d) > 26.0)
		if good:
			spot = p
			break
	for n in w.find_children("*", "MultiMeshInstance3D", true, false) + w.find_children("*", "Sprite3D", true, false) + w.find_children("*", "Label3D", true, false):
		if not w.squads.is_ancestor_of(n): n.visible = false   # trees, grass and map marks out of the way
	spot.y = w.height_at(spot.x, spot.z)
	var rifles: Dictionary = w.spawn_unit("soldier", spot, 0)
	rifles.heading = PI * 0.5
	var started := Time.get_ticks_msec()
	await shot("rifle-squad", spot, 13.0, 0.28, 1.0)
	print("first look (models baked): %d ms" % (Time.get_ticks_msec() - started))
	await shot("rifle-squad-close", spot, 6.0, 0.1, 1.9)
	var others := []
	var row := 0
	for key in ["machineGunTeam", "mortarTeam", "sniper", "commando", "atgmTeam", "medic"]:
		var u: Dictionary = w.spawn_unit(key, spot + Vector3(-8, 0, row * 6.0 - 15.0), 0)
		u.heading = PI * 0.5
		others.append(u)
		row += 1
	await shot("teams", spot + Vector3(-7, 0, 0), 26.0, 0.45, PI * 0.5)
	w.order_move([rifles], spot + Vector3(28, 0, 0))
	await seconds(1.8)
	await shot("march", rifles.node.position, 13.0, 0.3, 0.4)
	await seconds(4.0)
	w.ai.declare_war(1, false)
	var foe: Dictionary = w.spawn_unit("soldier", rifles.node.position + Vector3(13, 0, 2), 1)
	w.order_attack([rifles], foe)
	await seconds(1.5)
	await shot("fight", rifles.node.position + Vector3(3, 0, 0), 15.0, 0.3, -0.5)
	rifles.hp = rifles.max_hp * 0.5
	await seconds(1.6)
	await shot("losses", rifles.node.position, 12.0, 0.4, -0.7)
	for i in range(8): w.spawn_unit("soldier", spot + Vector3(i % 4 * 9 - 14, 0, 12 + i / 4 * 8), 0)
	await shot("from-above", spot + Vector3(4, 0, 4), 62.0, 0.8, 0.3)
	# What the men cost: the same view with and without them.
	for shown in [true, false]:
		w.squads.figures.on = shown
		if not shown:
			for b in w.squads.figures._batches.values(): b.mm.visible_instance_count = 0
		for i in range(3): await process_frame
		var t := Time.get_ticks_usec()
		for i in range(12): await process_frame
		print("%s: %.1f ms a frame" % ["with the men" if shown else "leaders only", (Time.get_ticks_usec() - t) / 12000.0])
	quit()

extends SceneTree
## Pictures of blocs, treaties, mediation and the calls of peacetime.
## xvfb-run godot --fixed-fps 60 --rendering-driver opengl3 --path . --script res://tools/geopolitics-views.gd [-- panels|map]   (to build/geo-*.png)
var w: Node
func _initialize() -> void: call_deferred("run")
func still(frames: int) -> void:
	RenderingServer.render_loop_enabled = false
	for i in range(frames): await process_frame
func shot(name: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in range(5): await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/geo-%s.png" % name)
	print("SHOT ", name)
func look(at: Vector3, dist: float) -> void:
	w.cam_focus = at
	w.cam_dist_target = dist
	w.cam_dist = dist
	await still(60)
func page(tab: String) -> void:
	w.hud.toggle_panel("diplomacy", true)
	w.hud._panels.diplomacy_tab = tab
	w.hud.refresh_side()
	await still(20)
func camp(m: Dictionary, n: int) -> void:
	w.missions.accept(m)
	for i in range(n):
		var key: String = ["soldier", "apc", "soldier", "supplyTruck"][i % 4]
		var u: Dictionary = w.spawn_unit(key, w.land_point(w.missions.spot(m) + Vector3(-11 + i * 7, 0, 9 - (i % 2) * 2), 6.0), 0)
		u.heading = 0.6 * i
	w.missions._live(m, 1.0)
	m.held = float(w.missions.KINDS[m.kind][2]) * 0.4
	w.missions._sign(m)
func run() -> void:
	var what: String = OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else "all"
	DirAccess.make_dir_recursive_absolute("res://build")
	seed(5)
	root.size = Vector2i(1600, 900)
	set_meta("match_config", {"map": "continent", "players": 4, "nation": 0, "fog": false, "rivals": [4, 5, 6]})
	change_scene_to_file("res://world.tscn")
	for i in range(40000):
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true and current_scene.get("menu") != null: break
	RenderingServer.render_loop_enabled = false   # (drawn only for a picture; needs --fixed-fps; the world waits for drawn frames while it loads)
	w = current_scene
	w.edge_scroll = false
	w.start_match("normal")
	if w.menu != null and w.menu.get("_root") != null: w.menu._root.hide()
	paused = false
	w.set_physics_process(false)
	w.ai.set_physics_process(false)
	w.diplomacy.set_process(false)
	w.game_time = 1560.0
	w.economy.res.money = 8200.0
	w.standoffs.influence[0] = 62.0
	w.standoffs.credibility[0] = 66.0
	for n in w.hud.find_children("*", "Control", true, false):
		if n.name == "BeginnerGuide" or (n.get_script() != null and n.get_script().resource_path.ends_with("beginner_guide.gd")): n.hide()
	var d: Node = w.diplomacy
	for p in [[0, 1, 46.0], [0, 2, 34.0], [1, 2, 38.0], [0, 3, 12.0], [2, 3, 42.0], [1, 3, -20.0]]: d.set_score(p[0], p[1], p[2])
	var M: RefCounted = w.missions
	var struck: Dictionary = M.strike(2)
	w.disputes.note(3, 1, "border", w.towns.name_of(w.ai.hq(1)))
	w.disputes.of(1, 3).heat = 58.0
	if what != "map":
		w.blocs.found(0, "defence", [1, 2])
		w.blocs.found(3, "trade", [2])
		w.blocs._live(w.blocs.of(0, "defence"))
		await page("blocs")
		await shot("blocs")
		w.blocs.of(0, "defence").meets = 0.0
		w.blocs._live(w.blocs.of(0, "defence"))
		await page("blocs")
		await shot("meeting")
		await page("peace")
		await shot("peace")
		w.hud._win_scroll.scroll_vertical = 620
		await shot("peace-2")
		w.accords.convene(2, "arms")
		await page("peace")
		w.hud._win_scroll.scroll_vertical = 560
		await shot("conference")
		w.hud.close_windows()
	if what != "panels":
		if not struck.is_empty():
			camp(struck, 4)
			await look(M.spot(struck), 46.0)
			await shot("relief")
			await look(M.spot(struck), 120.0)
			await shot("relief-far")
		var at: Vector3 = w.land_point(w.ai.hq(0).root.position + Vector3(60, 0, 40), 40.0)
		var m: Dictionary = M._add("buffer", at, 1, "the border", "the border", 3)
		camp(m, 4)
		await look(at, 42.0)
		await shot("buffer")
	quit(0)

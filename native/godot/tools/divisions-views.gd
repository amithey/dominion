extends SceneTree
## Pictures of divisions and their commanders: units selected, the choice of a commander, the division formed, the list, the region view.
## xvfb-run godot --fixed-fps 60 --rendering-driver opengl3 --path . --script res://tools/divisions-views.gd   (to build/divisions-*.png)
var w: Node
func _initialize() -> void: call_deferred("run")
func still(frames: int) -> void:
	RenderingServer.render_loop_enabled = false
	for i in range(frames): await process_frame
	RenderingServer.render_loop_enabled = true
func shot(name: String) -> void:
	for i in range(5): await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/divisions-%s.png" % name)
	print("SHOT ", name)
func group(branch: String, traits: Array, men: Array) -> Dictionary:
	for u in w.units: u.selected = false
	for u in men: u.selected = true
	w.generals.hire(0, branch)
	for u in men: u.selected = false
	var g: Dictionary = w.generals.of(0, branch)[-1]
	g.traits = traits
	return g
func run() -> void:
	DirAccess.make_dir_recursive_absolute("res://build")
	seed(5)
	root.size = Vector2i(1600, 900)
	set_meta("match_config", {"map": "continent", "players": 4, "nation": 0, "fog": false, "rivals": [4, 5, 6]})
	change_scene_to_file("res://world.tscn")
	for i in range(15000):
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true: break
	w = current_scene
	w.edge_scroll = false
	w.start_match("normal")
	if w.menu != null and w.menu.get("_root") != null: w.menu._root.hide()
	paused = false
	w.set_physics_process(false)
	w.ai.set_physics_process(false)
	w.diplomacy.set_process(false)
	w.game_time = 1300.0
	w.generals._offer()
	for n in w.hud.find_children("*", "Control", true, false):
		if n.name == "BeginnerGuide" or (n.get_script() != null and n.get_script().resource_path.ends_with("beginner_guide.gd")): n.hide()
	w.hud.show()
	w.economy.res.money = 60000.0
	var field: Vector3 = w.start + Vector3(26, 0, 30)
	var men := []
	for i in range(9):
		var p: Vector3 = field + Vector3(i % 3 * 7, 0, i / 3 * 7)
		p.y = w.height_at(p.x, p.z)
		men.append(w.spawn_unit(["tank", "tank", "apc"][i % 3], p, 0))
	w.place_building("airfield", w.start + Vector3(-44, 0, 44), 0, true)
	group("air", ["airpower", "ace"], range(4).map(func(i): return w.spawn_unit("jet", w.start + Vector3(-44 + i * 6, 0, 60), 0)))
	var sea := Vector3.INF
	for r in range(60, 600, 10):
		for k in range(24):
			var p: Vector3 = w.start + Vector3(cos(k * TAU / 24.0), 0, sin(k * TAU / 24.0)) * r
			if sea == Vector3.INF and w.height_at(p.x, p.z) < -6.0: sea = p
	group("sea", ["admiral", "hunter"], ["carrier", "destroyer", "destroyer", "submarine"].map(func(k): return w.spawn_unit(k, sea, 0)))
	w.economy.res.money = 6400.0
	w.cam_focus = field
	w.cam_dist_target = 60.0
	w.cam_dist = 60.0
	for u in w.units:
		u.selected = men.any(func(m): return is_same(m, u))
		u.ring.visible = u.selected
	await still(60)
	await shot("1-select")
	w.hud._division_button.pressed.emit()
	await still(30)
	await shot("2-choose")
	w.generals.candidates.land[0].traits = ["spearhead", "fortress"]
	print(w.generals.form("land", men, {"candidate": 0}).said)
	w.hud.refresh_side()
	await still(30)
	await shot("3-formed")
	w.hud._panels.defence_tab = "command"
	w.hud.refresh_side()
	await still(10)
	await shot("4-high-command")
	w.hud._show_side("")
	await still(30)
	await shot("5-card")
	w.world_view.go_to(1)
	w.cam_dist = w.cam_dist_target
	await still(60)
	await shot("6-region")
	quit(0)

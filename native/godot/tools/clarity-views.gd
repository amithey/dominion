extends SceneTree
## Pictures of the clearer game (CLARITY-2026-12-28.md), 1920x1080:
##   godot --path . --script res://tools/clarity-views.gd -- [folder]
const Kit := preload("res://tools/test_kit.gd")
var out := "user://clarity"
var w: Node
var hud: Node

func _initialize() -> void: call_deferred("_run")

func frames(n: int) -> void:
	for i in range(n): await process_frame

func shot(name: String) -> void:
	hud._refresh = 1.0
	RenderingServer.render_loop_enabled = true
	await frames(5)
	root.get_texture().get_image().save_jpg("%s/%s.jpg" % [out, name], 0.9)
	RenderingServer.render_loop_enabled = false
	print("shot ", name)

func look(at: Vector3, dist: float) -> void:
	w.cam_focus = at
	w.cam_dist = dist
	w.cam_dist_target = dist
	await frames(12)

func _run() -> void:
	seed(4)
	for a in OS.get_cmdline_user_args(): out = a
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	set_meta("match_config", {"map": "island", "players": 4, "nation": 0, "style": "standard", "fog": true, "opening": "light", "country": true, "progression": true})
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://beginner_guide.cfg"))
	change_scene_to_file("res://world.tscn")
	for i in range(15000):
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true: break
	RenderingServer.render_loop_enabled = false
	w = current_scene
	w.start_match("normal")
	if w.menu != null and w.menu.get("_root") != null: w.menu.close()
	hud = w.hud
	hud.show()
	w.edge_scroll = false
	Kit.quiet(w, ["levels", "support", "defcon", "sitrep"])
	hud.close_windows()
	await create_timer(3.0).timeout
	await look(w.start, 95.0)
	hud.start_guide(true)
	await frames(10)
	await shot("1-first-minute")
	if is_instance_valid(hud._guide): hud._guide.close()
	w.disputes.note(1, 0, "spy")
	w.disputes.quarrels[w.disputes.key(0, 1)].heat = 80.0
	var spot: Vector3 = w.start
	for ring in range(4, 20):
		for k in range(8):
			var p: Vector3 = w.start + Vector3(cos(k * PI / 4.0), 0, sin(k * PI / 4.0)) * ring * 8.0
			if spot == w.start and w.open_ground(p) and w.buildings.all(func(b): return b.root.position.distance_to(p) > 30.0): spot = p
	var men := [w.spawn_unit("tank", spot + Vector3(9, 0, 0), 0), w.spawn_unit("soldier", spot, 0), w.spawn_unit("soldier", spot + Vector3(4, 0, 3), 0)]
	for u in w.units: u.selected = u in men
	hud._update_panel()
	await look(spot, 70.0)
	hud.zoom_ui.battle.open_tray("fortify")
	await frames(10)
	await shot("2-six-orders")
	hud.zoom_ui.battle.open_tray("")
	for u in w.units: u.selected = false
	hud._update_panel()
	hud.zoom_ui.battle.roster.fold(false)
	await look(w.start, 95.0)
	hud.why("money", hud._chips.money[2])
	await frames(6)
	await shot("3-why-money")
	hud._why.close()
	hud.zoom_ui.battle.roster.fold(true)
	await look(w.start, 330.0)
	await shot("4-region")
	await look(w.start, w.max_zoom())
	await shot("5-world")
	quit()

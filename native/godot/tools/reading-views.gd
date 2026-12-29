extends SceneTree
## Pictures of every window with text in it, to judge how it reads (READING-2026-12-29.md):
##   godot --path . --resolution 1920x1080 --script res://tools/reading-views.gd -- [folder] [name of one picture...]
const Kit := preload("res://tools/test_kit.gd")
var out := "user://reading"
var only: Array = []
var w: Node
var hud: Node

func _initialize() -> void: call_deferred("_run")

func frames(n: int) -> void:
	for i in range(n): await process_frame

func shot(name: String, open: Callable, dist := 95.0) -> void:
	if not only.is_empty() and not name in only: return
	hud.close_windows()
	w.cam_dist = dist
	w.cam_dist_target = dist
	await frames(4)
	open.call()
	await frames(14)
	# (drawn frames are slow without a graphics card: only the last few of each picture are drawn)
	RenderingServer.render_loop_enabled = true
	await frames(4)
	root.get_texture().get_image().save_jpg("%s/%s.jpg" % [out, name], 0.9)
	RenderingServer.render_loop_enabled = false
	print("shot ", name)

func _run() -> void:
	seed(4)
	var args := Array(OS.get_cmdline_user_args())
	if not args.is_empty(): out = args[0]
	only = args.slice(1)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	set_meta("match_config", {"map": "island", "players": 4, "nation": 0, "style": "standard", "fog": true, "opening": "light", "country": true, "progression": true})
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
	w.all_screens = true
	if is_instance_valid(hud._guide): hud._guide.close()
	Kit.quiet(w, ["levels", "support", "defcon", "sitrep"])
	await create_timer(3.0).timeout
	w.cam_focus = w.start
	w.politics.set_budget("army", 1)
	w.politics.set_budget("research", 1)
	await shot("build", func(): hud.set_production_open(true))
	hud.set_production_open(false)
	await shot("cabinet", func(): hud.toggle_cabinet())
	for t in ["budget", "regions", "works"]:
		await shot("works-" + t, func(): hud.open_works(t))
	for m in ["market", "diplomacy", "territory", "defence", "intel", "un"]:
		await shot(m, func(): hud.toggle_panel(m, true))
	await shot("research", func(): hud.toggle_research())
	await shot("why", func(): hud.why("money", hud._chips.money[2]))
	for p in ["power", "budget"]:
		await shot("government-" + p, func():
			hud.zoom_ui.state.page = p
			hud.zoom_ui.soon(), w.max_zoom())
	quit()

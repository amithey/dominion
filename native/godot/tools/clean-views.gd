extends SceneTree
## Pictures of the clean screen (CLEAN-SCREEN-2027-01-01.md), at the size of the window:
##   godot --path . --resolution 1920x1080 --script res://tools/clean-views.gd -- [folder] [name of one picture...]
const Kit := preload("res://tools/test_kit.gd")
var out := "user://clean"
var only: Array = []
var w: Node
var hud: Node

func _initialize() -> void: call_deferred("_run")

func frames(n: int) -> void:
	for i in range(n): await process_frame

func shot(name: String, dist: float, open: Callable, wait := 14) -> void:
	if not only.is_empty() and not name in only: return
	hud.close_windows()
	for u in w.units: u.selected = false
	w.select_building(null)
	w.cam_focus = w.start
	w.cam_dist = dist
	w.cam_dist_target = dist
	await frames(8)
	if wait > 5: hud.zoom_ui.sign_._left = 0.0
	open.call()
	await frames(wait)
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
	w.disputes.note(1, 0, "spy")
	w.disputes.quarrels[w.disputes.key(0, 1)].heat = 80.0
	hud.notice("China is close to war with you. You caught their spies. Talk to them now (Diplomacy, G), or make your army ready.")
	var men: Array = w.units.filter(func(u): return u.owner == 0 and not u.dead and u.key != "worker").slice(0, 3)
	var hall = w.towns.halls().filter(func(b): return b.owner == 0)[0]
	var far: float = w.max_zoom()
	await shot("battle", 95.0, func(): pass)
	await shot("battle-units", 95.0, func(): for u in men: u.selected = true)
	await shot("region", 330.0, func(): pass)
	await shot("region-sign", 330.0, func(): hud.zoom_ui.sign_.enter(1), 3)
	await shot("region-town", 330.0, func(): w.select_building(hall))
	await shot("world", far, func(): pass)
	await shot("world-sign", far, func(): hud.zoom_ui.sign_.enter(2), 3)
	await shot("world-nation", far, func(): w.world_view.pick_nation(1, true))
	await shot("world-open", far, func(): hud.zoom_ui.state.desk.fold(false))
	await shot("clear-view", 330.0, func(): hud.toggle_clear_view())
	if hud.clear_view: hud.toggle_clear_view()
	for m in ["diplomacy", "intel", "works", "defence"]: await shot(m, 95.0, func(): hud.toggle_panel(m, true))
	await shot("overview", 95.0, func(): hud.toggle_cabinet())
	await shot("research", 95.0, func(): hud.toggle_research())
	await shot("companies", 95.0, func(): hud.open_works("companies"))
	await shot("ministers", far, func():
		hud.zoom_ui.state.page = "cabinet"
		hud.zoom_ui.state.desk.fold(false))
	var fleet := [w.spawn_unit("destroyer", w.start + Vector3(30, 0, 40), 0), w.spawn_unit("tank", w.start + Vector3(20, 0, 40), 0), w.spawn_unit("helicopter", w.start + Vector3(25, 0, 44), 0)]
	await shot("chosen", 95.0, func(): for u in fleet: u.selected = true)
	quit()

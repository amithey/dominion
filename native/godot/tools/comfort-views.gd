extends SceneTree
## Pictures of the New Game terms, the keys page, and the match with larger text, larger panels and the colour-blind colours.
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --rendering-driver opengl3 --resolution 1920x1080 --script res://tools/comfort-views.gd -- /tmp/cv
var w: Node
var out := "/tmp/cv"
func _initialize() -> void: call_deferred("run")
func shot(name: String) -> void:
	RenderingServer.render_loop_enabled = false
	for i in range(8): await process_frame
	RenderingServer.render_loop_enabled = true
	for i in range(3): await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(out + "/" + name + ".jpg", 0.88)
func run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty(): out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	set_meta("match_config", {"map": "continent", "players": 4, "nation": 0, "style": "standard", "opening": "light", "progression": true, "country": true})
	change_scene_to_file("res://world.tscn")
	for i in range(40000):
		RenderingServer.render_loop_enabled = false
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true and current_scene.get("menu") != null:
			w = current_scene
			break
	if w.menu.get("_root") == null: w.menu.setup(w)
	w.menu.setup_options.merge({"era": 2, "wealth": "rich", "blocs": "two"}, true)
	w.menu.open_main()
	w.menu.open_new_game()
	await shot("new-game")
	w.menu.settings_tab = "controls"
	w.menu.open_settings()
	await shot("keys")
	w.menu.settings_tab = "graphics"
	w.menu.open_settings()
	await process_frame
	w.menu._scroll.scroll_vertical = 700
	await shot("graphics")
	w.start_match("normal"); w.menu.close(); w.saves.autosave_every = 0
	w.hud.toggle_panel("works", true)
	await shot("plain")
	w.text_scale = 1.3; w.apply_text_scale()
	await shot("text-130")
	w.text_scale = 1.0; w.apply_text_scale()
	w.ui_scale = 1.2; w.apply_ui_scale()
	await shot("panels-120")
	w.ui_scale = 1.0; w.apply_ui_scale()
	w.menu.sight.show_kind(2)
	await shot("green-weak")
	quit()

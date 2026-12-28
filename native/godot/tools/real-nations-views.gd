extends SceneTree
## Pictures of what the New Game screen says a nation has and lacks (native/REAL-NATIONS-2026-12-28.md).
## xvfb-run godot --fixed-fps 60 --rendering-driver opengl3 --path . --script res://tools/real-nations-views.gd [-- ethiopia iran ...]   (to build/real-*.png)
var w: Node
func _initialize() -> void: call_deferred("run")
func run() -> void:
	var ids: Array = Array(OS.get_cmdline_user_args())
	if ids.is_empty(): ids = ["ethiopia"]
	var all: Array = preload("res://scripts/factions.gd").IDS
	set_meta("match_config", {"map": "island", "players": 4, "nation": all.find(ids[0]), "style": "standard"})
	change_scene_to_file("res://world.tscn")
	for i in range(4000):
		await process_frame
		if current_scene != null and current_scene.get("menu") != null and current_scene.get("nav_ready") == true:
			w = current_scene
			break
	if w.menu.get("_root") == null: w.menu.setup(w)
	w.menu.open_main()
	for id in ids:
		w.menu.setup_options.nation = all.find(id)
		w.menu.open_new_game()
		RenderingServer.render_loop_enabled = false   # waits are not drawn (needs --fixed-fps)
		for i in range(60): await process_frame
		var stack: Control = w.menu._panel.find_child("NationalProfile", true, false)
		stack.get_child(0).button_pressed = true
		for i in range(30): await process_frame
		w.menu._scroll.scroll_vertical = int(stack.global_position.y - w.menu._scroll.global_position.y)
		for i in range(5): await process_frame
		RenderingServer.render_loop_enabled = true
		for i in range(3): await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://build/real-%s.png" % id)
		print("SHOT ", id)
	quit(0)

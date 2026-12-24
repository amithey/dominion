extends SceneTree
## Screenshots of the wheel zoom from the battlefield to the whole world, saved to build/zoom-<map>-*.png.
## xvfb-run godot --rendering-driver opengl3 --path . --script res://tools/world-zoom-views.gd -- europe 8
var w: Node
func _initialize() -> void: call_deferred("run")
func shot(name: String) -> void:
	for i in range(4): await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/zoom-%s.png" % name)
	print("SHOT %s dist %.0f draw calls %d fps %.1f" % [name, w.cam_dist, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), Engine.get_frames_per_second()])
func run() -> void:
	DirAccess.make_dir_recursive_absolute("res://build")
	var args := OS.get_cmdline_user_args()
	var map := args[0] if args.size() else "europe"
	seed(5)
	root.size = Vector2i(1600, 900)
	set_meta("match_config", {"map": map, "players": int(args[1]) if args.size() > 1 else 8, "nation": 0, "fog": true})
	change_scene_to_file("res://world.tscn")
	for i in range(15000):
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true: break
	w = current_scene
	w.edge_scroll = false
	w.start_match("normal")
	if w.menu != null and w.menu.get("_root") != null: w.menu._root.hide()
	w.hud.show()
	w.set_physics_process(false)
	var d: Node = w.diplomacy
	d.set_flag(d.war, 0, 2, true)
	d.set_flag(d.alliance, 0, 1, true)
	d.set_score(0, 1, 70.0)
	if d.n > 4: d.set_flag(d.war, 1, 4, true)
	for n in w.hud.find_children("*", "Control", true, false):
		if n.name == "BeginnerGuide" or (n.get_script() != null and n.get_script().resource_path.ends_with("beginner_guide.gd")): n.hide()
	w.cam_focus = w.start
	for step in [["1-field", 90.0], ["2-theatre", 420.0], ["3-region", 900.0], ["4-world", 9999.0]]:
		if args.size() > 2 and not step[0].contains(args[2]): continue   # only the stage named
		w.cam_dist_target = minf(step[1], w.max_zoom() if w.has_method("max_zoom") else 520.0)
		w.cam_dist = w.cam_dist_target
		await shot(map + "-" + step[0])
	if w.get("world_view") != null and w.world_view != null:
		w.world_view.pick_nation(2)
		await shot(map + "-5-nation")
	quit(0)

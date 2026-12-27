extends SceneTree
## Pictures of the High Command window.
## xvfb-run godot --fixed-fps 60 --rendering-driver opengl3 --path . --script res://tools/high-command-views.gd   (to build/command-*.png)
var w: Node
func _initialize() -> void: call_deferred("run")
func still(frames: int) -> void:
	RenderingServer.render_loop_enabled = false
	for i in range(frames): await process_frame
	RenderingServer.render_loop_enabled = true
func shot(name: String) -> void:
	for i in range(5): await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/command-%s.png" % name)
	print("SHOT ", name)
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
	w.staff._offer()
	for n in w.hud.find_children("*", "Control", true, false):
		if n.name == "BeginnerGuide" or (n.get_script() != null and n.get_script().resource_path.ends_with("beginner_guide.gd")): n.hide()
	w.hud.show()
	w.economy.res.money = 6400.0
	w.cam_dist_target = 90.0
	w.cam_dist = 90.0
	w.hud.toggle_panel("defence", true)
	await still(60)
	await shot("1-candidates")
	w.staff.appoint("chief", 0)
	w.staff.appoint("land", 1)
	w.staff.appoint("air", 1)
	w.game_time += 70.0
	w.staff.appoint("supply", 2)
	w.staff.refresh()
	w.diplomacy.declare_war(1, 0)
	w.espionage.intel[1] = 55.0
	w.hud.refresh_side()
	await still(60)
	await shot("2-in-office")
	w.hud._win_scroll.scroll_vertical = 6000
	await still(20)
	await shot("3-rivals")
	w.hud._show_side("")
	w.hud.choose("MILITARY OPERATION", "One aim, a place and three minutes, and no declaration of war.\n\n" + w.operations.case_text(0, 2), [["Not now", "", func(): pass]])
	await still(20)
	await shot("4-advice")
	quit(0)

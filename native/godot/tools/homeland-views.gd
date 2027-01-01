extends SceneTree
## Pictures of the country a nation starts with (homeland.gd): the whole of it, its capital, a city, a village and a road
## between them (build/homeland-TAG/*.png), with draw counts.
##   godot --path . --rendering-driver vulkan --script res://tools/homeland-views.gd -- TAG [map] [nation index] [views] [players] [game time] [start: country|city|scratch]
var w: Node
func _initialize() -> void: call_deferred("run")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var arg := func(i: int, other: String) -> String: return args[i] if args.size() > i else other
	var folder := "res://build/homeland-" + str(arg.call(0, "preview")).validate_filename()
	DirAccess.make_dir_recursive_absolute(folder)
	seed(412)
	set_meta("match_config", {"map": arg.call(1, "continent"), "players": int(arg.call(4, "4")), "nation": int(arg.call(2, "0")), "opening": "light", "start": arg.call(6, "country"), "fog": false})
	RenderingServer.render_loop_enabled = false
	change_scene_to_file("res://world.tscn")
	for i in 2000000:
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true and current_scene.get("menu") != null: break
	w = current_scene
	if w.photo == null:
		if w.menu.get("_root") == null: w.menu.setup(w)
		w.start_match("normal")
		w.menu._root.hide()
		preload("res://tools/test_kit.gd").quiet(w)
		for i in 5: await process_frame
	w.set_physics_process(false)
	w.set_process(false)
	w.photo.previous = {"layers": []}
	w.photo.hide_overlays()
	w.hud.hide()
	w.info_layer.hide()
	if args.size() > 5:
		w.game_time = float(args[5])
		w.set_process(true)
		for i in 4: await process_frame
		w.set_process(false)
		preload("res://scripts/building_models.gd").set_window_glow_scale(lerpf(1.0, 2.35, w.weather.night))
	RenderingServer.render_loop_enabled = true
	var of := func(key: String) -> Array: return w.buildings.filter(func(b): return b.owner == 0 and b.key == key).map(func(b): return b.root.position)
	var hq: Vector3 = of.call("hq")[0]
	var city: Vector3 = (of.call("cityCenter") + [hq])[0]
	var villages: Array = of.call("villageCenter") + [hq, hq]
	var middle := Vector3.ZERO
	for p in villages + [hq, city]: middle += p / (villages.size() + 2.0)   # (with one city, all of these are the capital)
	var views := {"country": [middle, 420.0, 1.15, 0.0], "wide": [hq, 260.0, 0.95, 0.0], "capital": [hq, 130.0, 0.85, 0.6], "capital-low": [hq, 60.0, 0.55, 2.2], "city": [city, 95.0, 0.8, 0.5], "city-low": [city, 45.0, 0.5, 2.2],
		"village": [villages[0], 75.0, 0.75, 0.7], "village-low": [villages[0], 38.0, 0.45, 2.4], "village2": [villages[1], 75.0, 0.75, 0.7]}
	var only: PackedStringArray = str(arg.call(3, "all")).split(",")
	for key in views:
		if only[0] != "all" and key not in only: continue
		var v: Array = views[key]
		w.cam_focus = v[0]
		w.cam_dist = v[1]
		w.cam_dist_target = v[1]
		w.cam_pitch = v[2]
		w.cam_yaw = v[3]
		w.cam_ground = INF
		w.update_camera(1.0)
		for i in 4: await process_frame
		await RenderingServer.frame_post_draw
		print("VIEW ", key, " draws ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), " primitives ", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		root.get_texture().get_image().save_jpg(folder + "/" + key + ".jpg", 0.9)
	quit()

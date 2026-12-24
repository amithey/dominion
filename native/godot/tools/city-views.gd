extends SceneTree
## A grown city, seen from the camera heights of real play, to judge whether it reads as one town
## (build/city-TAG/*.png, with frame times and draw counts).
##   godot --path . --rendering-driver vulkan --script res://tools/city-views.gd -- TAG [map] [nation index] [views] [game time]
var w: Node
const KINDS := ["housing", "residential", "apartments", "cottage", "market", "school", "residential", "hospital", "housing", "park", "luxuryVillas",
	"library", "workerHouse", "bank", "apartments", "worship", "residential", "policeStation", "cottage", "warehouse", "workerHouse", "housing", "farm", "powerPlant"]

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var tag := args[0].validate_filename() if args.size() else "preview"
	var folder := "res://build/city-" + tag
	DirAccess.make_dir_recursive_absolute(folder)
	seed(412)
	set_meta("match_config", {"map": args[1] if args.size() > 1 else "island", "players": 2, "nation": int(args[2]) if args.size() > 2 else 0})
	RenderingServer.render_loop_enabled = false      # (nothing to see before the match stands)
	change_scene_to_file("res://world.tscn")
	for i in 15000:
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true:
			break
	RenderingServer.render_loop_enabled = true
	w = current_scene
	w.set_physics_process(false)
	w.set_process(false)
	w.photo.previous = {"layers": []}
	w.photo.hide_overlays()
	w.hud.hide()
	w.info_layer.hide()
	var home: Vector2i = w.logistics.world_hex(w.start)
	var spots := []
	for q in range(-3, 4):
		for r in range(-3, 4):
			var h := home + Vector2i(q, r)
			if w.logistics.hex_distance(home, h) <= 3 and not w.district_hex.has(h):
				spots.append(h)
	spots.sort_custom(func(a, b):
		var da: int = w.logistics.hex_distance(home, a)
		var db: int = w.logistics.hex_distance(home, b)
		return da < db if da != db else (a.x < b.x if a.x != b.x else a.y < b.y))
	var k := 0
	var before := Time.get_ticks_usec()
	for h in spots:
		var at: Vector3 = w.logistics.hex_center(h)
		var why: String = w.site_problem("housing", at, 0)
		if (why != "" and not why.begins_with("Too close to")) or k >= KINDS.size():
			continue
		w.place_building(KINDS[k], at, 0, true)
		k += 1
	w.refresh_streets()
	print("CITY built ", k, " districts in ms ", (Time.get_ticks_usec() - before) / 1000.0)
	if args.size() > 4:
		w.game_time = float(args[4])
		w.set_process(true)
		for i in 4:
			await process_frame
		w.set_process(false)
		# (as ambience.gd does it in a running match)
		preload("res://scripts/building_models.gd").set_window_glow_scale(lerpf(1.0, 2.35, w.weather.night))
	var c: Vector3 = w.logistics.hex_center(home)
	var views := {"high": [c, 150.0, 0.95, 0.5], "play": [c, 85.0, 0.8, 0.84], "low": [c + Vector3(14, 0, 18), 46.0, 0.5, 2.3], "street": [c + Vector3(20, 0, 6), 30.0, 0.42, 3.6]}
	var only := args[3].split(",") if args.size() > 3 and args[3] != "all" else PackedStringArray()
	for key in views:
		if not only.is_empty() and key not in only:
			continue
		var v: Array = views[key]
		w.cam_focus = v[0]
		w.cam_dist = v[1]
		w.cam_dist_target = v[1]
		w.cam_pitch = v[2]
		w.cam_yaw = v[3]
		w.cam_ground = INF
		w.update_camera(1.0)
		for i in 5:
			await process_frame
		var begin := Time.get_ticks_usec()
		for i in 8:
			await process_frame
		await RenderingServer.frame_post_draw
		print("VIEW ", key, " ms ", (Time.get_ticks_usec() - begin) / 8000.0, " draws ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			" primitives ", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		root.get_texture().get_image().save_png(folder + "/" + key + ".png")
	quit()

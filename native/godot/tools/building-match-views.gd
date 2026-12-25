extends SceneTree
## The buildings a player places, standing in a real match on their own ground (build/match-TAG/*.jpg): a base of military
## and industrial districts beside the capital. About two minutes.
##   xvfb-run godot --path . --rendering-driver vulkan --script res://tools/building-match-views.gd -- TAG [map] [nation] [game time]
var w: Node
const KINDS := ["barracks", "tankFactory", "commandCenter", "powerPlant", "oilRefinery", "chipFab", "samSite", "ammoDepot", "warehouse", "nuclearReactor",
	"solarFarm", "waterTreatment", "foodDepot", "farm", "airfield", "helipad", "missileSilo", "specialLab", "bunker", "aiDataCenter"]

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var folder := "res://build/match-" + (args[0].validate_filename() if args.size() else "preview")
	DirAccess.make_dir_recursive_absolute(folder)
	seed(412)
	set_meta("match_config", {"map": args[1] if args.size() > 1 else "island", "players": 2, "nation": int(args[2]) if args.size() > 2 else 0})
	RenderingServer.render_loop_enabled = false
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
	for q in range(-4, 5):
		for r in range(-4, 5):
			var h := home + Vector2i(q, r)
			if w.logistics.hex_distance(home, h) <= 4 and not w.district_hex.has(h):
				spots.append(h)
	spots.sort_custom(func(a, b):
		var da: int = w.logistics.hex_distance(home, a)
		var db: int = w.logistics.hex_distance(home, b)
		return da < db if da != db else (a.x < b.x if a.x != b.x else a.y < b.y))
	var stood := {}
	for key in KINDS:
		for h in spots:
			var at: Vector3 = w.logistics.hex_center(h)
			var why: String = w.site_problem("housing", at, 0)
			if (why != "" and not why.begins_with("Too close to")) or w.district_hex.has(h):
				continue
			w.place_building(key, at, 0, true)
			stood[key] = at
			spots.erase(h)
			break
	w.refresh_streets()
	print("BASE of ", stood.size())
	if args.size() > 3:
		w.game_time = float(args[3])
	var c: Vector3 = w.logistics.hex_center(home)
	var views := {"base": [c, 95.0, 0.85, 0.5], "side": [c, 70.0, 0.62, 3.6]}
	for key in ["barracks", "tankFactory", "oilRefinery", "chipFab", "powerPlant", "ammoDepot"]:
		if stood.has(key): views[key] = [stood[key], 40.0, 0.62, 0.45]
	for key in views:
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
		for i in 5:
			await process_frame
		await RenderingServer.frame_post_draw
		print("VIEW ", key, " ms ", (Time.get_ticks_usec() - begin) / 5000.0, " draws ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		root.get_texture().get_image().save_jpg(folder + "/" + key + ".jpg", 0.93)
	print("MATCH_VIEWS DONE")
	quit()

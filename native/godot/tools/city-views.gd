extends SceneTree
## A grown city, seen from the camera heights of real play, to judge whether it reads as one town
## (build/city-TAG/*.png, with frame times and draw counts).
##   godot --path . --rendering-driver vulkan --script res://tools/city-views.gd -- TAG [map] [nation index] [views] [game time] [scene]
## scene: war (blocks at different stages of ruin), mend (the same town being rebuilt), rise (new blocks going up),
## held (the enemy holds the near half of the town).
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
	if args.size() > 5:
		RenderingServer.render_loop_enabled = false
		await stage(args[5])
		RenderingServer.render_loop_enabled = true
	var c: Vector3 = w.logistics.hex_center(home)
	var views := {"high": [c, 150.0, 0.95, 0.5], "play": [c, 85.0, 0.8, 0.84], "low": [c + Vector3(14, 0, 18), 46.0, 0.5, 2.3], "street": [c + Vector3(20, 0, 6), 30.0, 0.42, 3.6]}
	var near: Array = w.buildings.filter(func(b): return b.owner == 0 and b.key in ["residential", "housing"])
	if not near.is_empty():
		views["close"] = [near[1 % near.size()].root.position, 33.0, 0.62, 2.3]        # one block, from over the roofs across the street
		views["behind"] = [near[0].root.position, 33.0, 0.62, 5.2]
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

func stage(scene: String) -> void:
	if w.wounds == null:                               # (a match that has not been started has none yet)
		w.wounds = preload("res://scripts/building_wounds.gd").new(w)
		w.add_child(w.wounds)
	if w.houses == null:
		w.houses = preload("res://scripts/houses.gd").new(w)
		w.add_child(w.houses)
	var towns: RefCounted = w.towns if w.towns != null else preload("res://scripts/towns.gd").new(w)
	var blocks: Array = w.buildings.filter(func(b): return b.owner == 0 and preload("res://scripts/houses.gd").of(b).size() > 1)
	var shares := [0.55, 0.3, 0.75, 0.45, 0.9, 0.2, 0.62]
	for i in range(blocks.size()):
		var b: Dictionary = blocks[i]
		match scene:
			"war", "mend":
				b.hp = float(b.max_hp) * shares[i % shares.size()]
				if scene == "war" and i % 3 == 0: b.fire = 0.7
				w.houses.settle(b)
				preload("res://scripts/building_fires.gd").sync_damage_state(w, b)
			"held":
				if i % 2 == 0: towns.blocks.take(b, 1)
			"rise":
				var at: Vector3 = b.root.position
				var key: String = b.key
				w.buildings.erase(b)
				w.district_hex.erase(b.hex)
				b.root.queue_free()
				await process_frame
				var site: Dictionary = w.place_building(key, at, 0, false)
				site.progress = [0.45, 0.62, 0.3, 0.8, 0.55][i % 5]
				site.builders = 2
	w.refresh_streets()
	for i in range(30):
		await process_frame
		w.houses.step(0.15)
	if scene == "mend":
		for i in range(blocks.size()):
			var b: Dictionary = blocks[i]
			b.hp += float(b.max_hp) * 0.04
			w.houses.settle(b)
	for i in range(6): await process_frame

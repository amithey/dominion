extends SceneTree
## What a grown match costs to draw and to run: a town, a base and a battle of 160 on one map, seen from the heights of real
## play, at each graphics level. For every view: frame time, the draw calls and triangles of the picture and of the shadows, and
## the renderer's own CPU time; then, once, which scripts take the time between frames. Draw calls, triangles and script times
## carry over to any computer; frame times on a software renderer only rank the views.
##   xvfb-run godot --path . --rendering-driver vulkan --resolution 1280x800 --script res://tools/speed-census.gd -- TAG [levels] [parts] [views] [map] [1920x1080] [country]
## levels: a comma list of graphics levels, or all. country: each nation starts with its standing cities and villages. parts=1 adds the cost of the trees, grass, shadows... one by one.
## Writes build/speed-TAG/*.jpg and prints the table.
const TOWN := ["housing", "residential", "apartments", "cottage", "market", "school", "residential", "hospital", "housing", "park", "luxuryVillas",
	"library", "workerHouse", "bank", "apartments", "worship", "residential", "policeStation", "cottage", "warehouse"]
const BASE := ["barracks", "tankFactory", "commandCenter", "powerPlant", "oilRefinery", "chipFab", "samSite", "ammoDepot", "warehouse", "nuclearReactor",
	"solarFarm", "waterTreatment", "foodDepot", "farm", "airfield", "helipad", "missileSilo", "specialLab", "bunker", "university"]
class QuietMenu extends "res://scripts/menu.gd":
	func load_settings() -> void: world.apply_ui_scale()
	func save_settings() -> void: pass
var w: Node
var folder := ""

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var tag := args[0].validate_filename() if args.size() else "now"
	folder = "res://build/speed-" + tag
	DirAccess.make_dir_recursive_absolute(folder)
	seed(412)
	set_meta("match_config", {"map": args[4] if args.size() > 4 else "island", "players": 4, "nation": 0, "style": "standard", "country": args.size() > 6 and args[6] == "country"})
	var drawn := DisplayServer.get_name() != "headless"
	RenderingServer.render_loop_enabled = false
	change_scene_to_file("res://world.tscn")
	for i in 40000:
		await process_frame
		if current_scene != null and current_scene.get("menu") != null and current_scene.get("nav_ready") == true:
			w = current_scene
			break
	var old = w.menu
	w.menu = QuietMenu.new()
	w.add_child(w.menu)
	w.menu.setup(w)
	old.queue_free()
	w.menu.set_fullscreen(false)
	root.size = Vector2i(int(args[5].get_slice("x", 0)), int(args[5].get_slice("x", 1))) if args.size() > 5 else Vector2i(1280, 800)
	w.start_match("normal")
	w.menu.close()
	w.saves.autosave_every = 0
	w.edge_scroll = false
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var home: Vector2i = w.logistics.world_hex(w.start)
	var spots := []
	for q in range(-6, 7):
		for r in range(-6, 7):
			var h := home + Vector2i(q, r)
			if w.logistics.hex_distance(home, h) <= 6 and not w.district_hex.has(h): spots.append(h)
	spots.sort_custom(func(a, b):
		var da: int = w.logistics.hex_distance(home, a)
		var db: int = w.logistics.hex_distance(home, b)
		return da < db if da != db else (a.x < b.x if a.x != b.x else a.y < b.y))
	var plan := []
	for i in TOWN.size(): plan.append_array([TOWN[i], BASE[i]])
	var base_at := Vector3.ZERO
	var k := 0
	for h in spots:
		var at: Vector3 = w.logistics.hex_center(h)
		var why: String = w.site_problem("housing", at, 0)
		if k >= plan.size(): break
		if (why != "" and not why.begins_with("Too close to")) or w.district_hex.has(h): continue
		w.place_building(plan[k], at, 0, true)
		if plan[k] == "powerPlant": base_at = at
		k += 1
	w.refresh_streets()
	var c: Vector3 = w.logistics.hex_center(home)
	var field: Vector3 = w.land_point(c + Vector3(70, 0, 40), 40.0)
	var ours: Array = w.spawn_group(field + Vector3(-18, 0, 0), 0, 60, 20)
	var theirs: Array = w.spawn_group(field + Vector3(18, 0, 0), 1, 60, 20)
	w.diplomacy.declare_war(0, 1)
	w.order_move(ours, field + Vector3(10, 0, 0), true)
	w.order_move(theirs, field + Vector3(-10, 0, 0), true)
	print("SPEED stands: %d buildings, %d units" % [w.buildings.size(), w.units.size()])
	var views := {"town": [c, 85.0, 0.8, 0.84], "street": [c + Vector3(20, 0, 6), 34.0, 0.45, 3.6], "base": [base_at, 70.0, 0.75, 0.5],
		"battle": [field, 60.0, 0.7, 0.6], "theatre": [c, 330.0, 1.05, 0.5]}
	for i in 90: await physics_frame
	if drawn:
		RenderingServer.render_loop_enabled = true
		var levels: Array = ["ultra", "high", "balanced", "low", "minimum"]
		if args.size() > 1 and args[1] != "all": levels = Array(args[1].split(","))
		var only := args[3].split(",") if args.size() > 3 and args[3] != "all" else PackedStringArray()
		w.set_physics_process(false)
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
		print("SPEED %-10s %-9s %-11s %8s %8s %8s %8s %8s %10s %10s" % ["view", "level", "without", "frame", "gpu", "cpu", "draws", "shadowd", "tris", "shadowtris"])
		for level in levels:
			w.quality = level
			w.apply_quality()
			for key in views:
				if not only.is_empty() and key not in only: continue
				look(views[key])
				await measure(key, level, "", 3)
				root.get_texture().get_image().save_jpg("%s/%s-%s.jpg" % [folder, key, level], 0.92)
				if args.size() > 2 and args[2] == "1":
					for part in parts():
						part[1].call(false)
						await measure(key, level, part[0], 2)
						part[1].call(true)
		w.set_physics_process(true)
	look(views.battle)
	await scripts()
	print("SPEED DONE")
	quit()

func look(v: Array) -> void:
	w.cam_focus = v[0]
	w.cam_dist = v[1]
	w.cam_dist_target = v[1]
	w.cam_pitch = v[2]
	w.cam_yaw = v[3]
	w.cam_ground = INF
	w.update_camera(1.0)

func parts() -> Array:
	return [["trees", func(on): for n in w.tree_nodes: n.visible = on],
		["grass", func(on): for n in w.grass_nodes: n.visible = on],
		["terrain", func(on): w.terrain_node.visible = on],
		["sea", func(on): w.sea_node.visible = on],
		["buildings", func(on): for b in w.buildings: b.root.visible = on],
		["units", func(on): for u in w.units: u.node.visible = on],
		["effects", func(on): w.effects.visible = on],
		["shadows", func(on): w.sun.shadow_enabled = on],
		["hud", func(on): w.hud.visible = on; w.info_layer.visible = on]]

func measure(view: String, level: String, without: String, frames: int) -> void:
	for i in 2: await process_frame
	var rid := root.get_viewport_rid()
	var info := func(type, what): return RenderingServer.viewport_get_render_info(rid, type, what)
	var gpu := 0.0
	var cpu := 0.0
	var t0 := Time.get_ticks_usec()
	var shown := 0
	while shown < frames or Time.get_ticks_usec() - t0 < 700000:      # a fast card needs more than a few frames for a fair mean
		await process_frame
		shown += 1
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid)
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(rid)
	var ms := (Time.get_ticks_usec() - t0) / 1000.0 / shown
	await RenderingServer.frame_post_draw
	var R := RenderingServer
	print("SPEED %-10s %-9s %-11s %8.1f %8.1f %8.2f %8d %8d %10d %10d" % [view, level, without, ms, gpu / shown, cpu / shown,
		info.call(R.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, R.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME), info.call(R.VIEWPORT_RENDER_INFO_TYPE_SHADOW, R.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
		info.call(R.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, R.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME), info.call(R.VIEWPORT_RENDER_INFO_TYPE_SHADOW, R.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)])

## Which scripts take the time: every node's own _process and _physics_process, timed by hand over 90 steps of the battle.
func scripts() -> void:
	var nodes: Array = []
	var stack: Array = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		if n.get_script() != null and n != w and (n.is_processing() or n.is_physics_processing()): nodes.append([n, n.is_processing(), n.is_physics_processing()])
	nodes.append([w, true, true])
	for e in nodes:
		e[0].set_process(false)
		e[0].set_physics_process(false)
	w.profiling = true
	w.prof.clear()
	w.prof_frames = 0
	var cost := {}
	var worst := {}
	const STEPS := 300
	for i in STEPS:
		for e in nodes:
			if not is_instance_valid(e[0]): continue
			var name: String = e[0].get_script().resource_path.get_file()
			for pass_index in 2:
				if not e[1 + pass_index]: continue
				var t0 := Time.get_ticks_usec()
				if pass_index == 0: e[0]._process(1.0 / 30.0)
				else: e[0]._physics_process(1.0 / 30.0)
				var key: String = name + ("  frame" if pass_index == 0 else "  step")
				var took := (Time.get_ticks_usec() - t0) / 1000.0
				cost[key] = float(cost.get(key, 0.0)) + took / STEPS
				if i > 0: worst[key] = maxf(worst.get(key, 0.0), took)
		if i % 10 == 9: await process_frame
	var keys: Array = cost.keys()
	keys.sort_custom(func(a, b): return cost[a] > cost[b])
	for key in keys.slice(0, 24): print("SCRIPT %-36s %7.3f ms" % [key, cost[key]])
	keys.sort_custom(func(a, b): return worst.get(a, 0.0) > worst.get(b, 0.0))
	for key in keys.slice(0, 12): print("LONGEST %-36s %7.2f ms" % [key, worst.get(key, 0.0)])
	print("PROFILE " + w.profile_report().replace(", ", "\n  "))
	w.profiling = false

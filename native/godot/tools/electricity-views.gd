extends SceneTree
## Pictures of the electricity of a country (power_grid.gd): lines between the towns, a city in the dark beside one that
## has light, the card of a dark city, and the lens of roads and lines (build/electricity-TAG/*.jpg).
##   godot --path . --rendering-driver vulkan --script res://tools/electricity-views.gd -- TAG [map] [nation index] [views]
var w: Node
var folder := ""
func _initialize() -> void: call_deferred("run")

func shot(name: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 6: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(folder + "/" + name + ".jpg", 0.92)
	print("VIEW ", name)
	RenderingServer.render_loop_enabled = false

func look(at: Vector3, dist: float, yaw: float, pitch := 0.0) -> void:
	w.cam_focus = at
	w.cam_ground = INF
	w.cam_dist = dist
	w.cam_dist_target = dist
	w.cam_yaw = yaw
	if pitch != 0.0: w.cam_pitch = pitch
	for i in 20: await process_frame

func count() -> void:
	for i in range(3):
		w.homefront._update_power_and_casualties(0.5)
		w.economy.recalculate()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var arg := func(i: int, other: String) -> String: return args[i] if args.size() > i else other
	folder = "res://build/electricity-" + str(arg.call(0, "preview")).validate_filename()
	DirAccess.make_dir_recursive_absolute(folder)
	var only: PackedStringArray = str(arg.call(3, "lines,card,lens,night")).split(",")
	seed(412)
	set_meta("match_config", {"map": arg.call(1, "continent"), "players": 4, "nation": int(arg.call(2, "0")), "opening": "light", "country": true, "fog": false, "progression": true})
	RenderingServer.render_loop_enabled = false
	change_scene_to_file("res://world.tscn")
	for i in 2000000:
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true and current_scene.get("menu") != null: break
	w = current_scene
	if w.menu.get("_root") == null: w.menu.setup(w)
	w.start_match("normal")
	w.menu._root.hide()
	preload("res://tools/test_kit.gd").quiet(w, ["levels"])
	for i in 5: await process_frame
	w.logistics.update_supply()
	if w.hud.get("_guide") != null: w.hud._guide.hide()
	var g: Node = w.power_grid
	print("MESH ", g._pylons.multimesh.mesh.surface_get_format(0), " ", g._wires.multimesh.mesh.surface_get_format(0))
	count()
	g.redraw()
	w.set_physics_process(false)
	var towns: Array = w.towns.halls(0)
	var capital: Dictionary = towns[0]
	var cities: Array = towns.filter(func(b): return b.key == "cityCenter")
	var city: Dictionary = cities[0] if not cities.is_empty() else towns[1]
	# the pylon farthest from any house
	var best := Vector3.ZERO
	var along := Vector3.FORWARD
	var far := -1.0
	for i in range(g._pylons.multimesh.visible_instance_count):
		var t: Transform3D = g._pylons.multimesh.get_instance_transform(i)
		if t.origin.distance_to(capital.root.position) > 260.0: continue
		var near := 1e9
		for b in w.buildings: near = minf(near, b.root.position.distance_to(t.origin))
		if near > far:
			far = near
			best = t.origin
			along = t.basis.z
	if "lines" in only:
		await look(best, 60.0, atan2(along.x, along.z) + 0.7, 0.45)
		await shot("lines")
		await look(best, 150.0, atan2(along.x, along.z) + 0.4, 0.8)
		await shot("lines-wide")
	# One city cut off for three minutes.
	city.power_since = -999.0
	for k in g.lines.keys():
		var e = g.lines[k]
		if e.owner == 0 and (g.foot(e.a).distance_to(city.root.position) < 45.0 or g.foot(e.b).distance_to(city.root.position) < 45.0): e.hp = 0.0
	g._version += 1
	w.game_time += 200.0
	count()
	g.redraw()
	print("CITY ", g.state(city), " CAPITAL ", g.state(capital))
	if "card" in only:
		w.select_building(city)
		await look(city.root.position, 70.0, 0.5)
		await shot("card")
		w.select_building(null)
	if "lens" in only:
		w.map_lenses.set_mode(3)
		await look(city.root.position, 260.0, 0.0)
		await shot("lens")
		w.map_lenses.set_mode(0)
	if "night" in only:
		var D := preload("res://scripts/daylight.gd")
		while D.light(D.dial(w.game_time), w.climate).night < 0.95 and w.game_time < 4000.0: w.game_time += 2.0
		preload("res://scripts/building_models.gd").set_window_glow_scale(2.35)
		count()
		await look(city.root.position, 80.0, 0.5, 0.75)
		for i in 30: await process_frame
		await shot("night-dark")
		for e in g.lines.values(): e.hp = g.HP
		g._version += 1
		count()
		for i in 30: await process_frame
		await shot("night-lit")
	quit()

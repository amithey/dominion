extends SceneTree
## Pictures of the country as it is governed: the flags, the Regions tab, budget day, a town's card and the world view by
## day and by night with people on the move (build/regions-TAG/*.jpg).
##   godot --path . --rendering-driver vulkan --script res://tools/regions-views.gd -- TAG [map] [nation index] [views]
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

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var arg := func(i: int, other: String) -> String: return args[i] if args.size() > i else other
	folder = "res://build/regions-" + str(arg.call(0, "preview")).validate_filename()
	DirAccess.make_dir_recursive_absolute(folder)
	var only: PackedStringArray = str(arg.call(3, "flags,panel,budget,town,world,night")).split(",")
	seed(412)
	if "flags" in only:
		var sheet := Control.new()
		root.add_child(sheet)
		var back := ColorRect.new()
		back.color = Color("20262a")
		back.set_anchors_preset(Control.PRESET_FULL_RECT)
		sheet.add_child(back)
		var ids: Array = load("res://scripts/gazetteer.gd").PLACES.keys()
		for i in range(ids.size()):
			var pic := TextureRect.new()
			pic.texture = load("res://scripts/flags.gd").texture(ids[i])
			pic.position = Vector2(30 + (i % 8) * 150, 30 + (i / 8) * 150)
			sheet.add_child(pic)
			var word := Label.new()
			word.text = ids[i]
			word.position = pic.position + Vector2(0, 68)
			sheet.add_child(word)
		await shot("flags")
		sheet.queue_free()
		if only.size() == 1:
			quit()
			return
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
	# Half a year of government, with one village shelled at the end of it.
	var hit: Dictionary = w.towns.halls(0).filter(func(b): return b.key == "villageCenter")[0]
	for i in range(100):
		w.game_time += 4.0
		w.economy.recalculate()
		w.economy.tick()
		if i > 88: hit.last_hit = w.game_time
		w.townsfolk.settle(4.0)
		for k in range(4): w.regions.update(1.0)
		w.update_construction(4.0)
	paused = false
	w.set_physics_process(false)
	if "panel" in only:
		w.hud.open_works("regions")
		await shot("panel")
		w.hud.toggle_panel("works")
	if "budget" in only:
		w.regions.budget_day()
		await shot("budget")
	if "town" in only:
		w.select_building(w.towns.halls(0)[1])
		w.world_view.go_to(1)
		for i in 60: await process_frame
		await shot("town")
		w.select_building(null)
	if "world" in only or "night" in only:
		w.world_view.go_to(2)
		w.cam_dist = w.cam_dist_target
		for i in 24: await process_frame
		if "world" in only: await shot("world")
	if "night" in only:
		while preload("res://scripts/daylight.gd").light(preload("res://scripts/daylight.gd").dial(w.game_time), w.climate).night < 0.95 and w.game_time < 3000.0: w.game_time += 2.0
		for i in 8: await process_frame
		w.world_view._clock += 0.4
		w.world_view.queue_redraw()
		await shot("night")
	quit()

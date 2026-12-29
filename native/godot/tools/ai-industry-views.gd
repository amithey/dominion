extends SceneTree
## Pictures of the AI industry's pages for one nation: the road from chip to product, and the weapons with AI.
## xvfb-run -s "-screen 0 1600x900x24" godot --fixed-fps 60 --rendering-driver opengl3 --path . --script res://tools/ai-industry-views.gd [-- iran]
## (to build/ai-industry-<nation>-<page>.png)
func _initialize() -> void: call_deferred("run")
func run() -> void:
	var ids: Array = Array(OS.get_cmdline_user_args())
	if ids.is_empty(): ids = ["usa"]
	var all: Array = preload("res://scripts/factions.gd").IDS
	set_meta("match_config", {"map": "island", "players": 4, "nation": all.find(ids[0]), "style": "standard"})
	change_scene_to_file("res://world.tscn")
	var w: Node = null
	for i in range(4000):
		await process_frame
		if current_scene != null and current_scene.get("menu") != null and current_scene.get("nav_ready") == true:
			w = current_scene
			break
	if w.menu.get("_root") == null: w.menu.setup(w)
	RenderingServer.render_loop_enabled = false   # waits are not drawn (needs --fixed-fps; only after nav_ready, or loading hangs)
	w.start_match("easy")
	w.menu.close()
	root.size = Vector2i(1600, 900)
	preload("res://tools/test_kit.gd").quiet(w, ["directorate"])
	for i in range(20): await process_frame
	w.set_physics_process(false)
	w.ai.set_physics_process(false)
	if is_instance_valid(w.hud._guide): w.hud._guide.queue_free(); w.hud._guide = null
	for res in w.economy.res: w.economy.res[res] = 5000.0
	var a = w.directorate
	for i in range(3): w.place_building("aiDataCenter", w.test_site("aiDataCenter", w.start + Vector3(40 + i * 20, 0, 40)), 0, true)
	for key in ["machineLearning", "militaryAI"]: w.research.progress[key].stage = 3
	var id: String = ids[0]
	a.industry.restore({})
	a._row(0).level = mini(3, a.AIData.ceiling(w, 0))
	a._refresh(0)
	a.industry.stock[0] = 14.0
	for key in a.industry.rows(0):
		if a.industry.fit(0, key).begins_with("AI fitted"): break
	for i in range(400): a.effects.second()
	a.effects.count("relations", 6.0)
	a.effects.set_focus("science")
	w.hud.toggle_panel("defence", true)   # makes hud._panels
	w.hud._panels.defence_tab = "ai"
	for page in ["overview", "foreign", "weapons", "applications", "compute"]:
		a.ui_tab = "overview" if page == "foreign" else page
		a.ui_area = "foreign" if page == "foreign" else ""
		w.hud.toggle_panel("defence", true)
		w.hud.refresh_side()
		for i in range(8): await process_frame
		RenderingServer.render_loop_enabled = true
		for i in range(3): await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://build/ai-industry-%s-%s.png" % [id, page])
		RenderingServer.render_loop_enabled = false
		print("SHOT ", id, " ", page)
	quit(0)

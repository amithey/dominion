extends SceneTree
## Pictures of the great works in a match, of one being built, of a town rebuilt and of the National Works window.
## xvfb-run godot --fixed-fps 60 --rendering-driver opengl3 --path . --script res://tools/late-game-views.gd [-- works [workRail ...]|window|nation 24]   (to build/late-*.png)
const Works := preload("res://scripts/great_works.gd")
var w: Node
func _initialize() -> void: call_deferred("run")
## Waits are not drawn (needs --fixed-fps; a drawn frame costs a second on a machine without a graphics card).
func still(frames: int) -> void:
	RenderingServer.render_loop_enabled = false
	for i in range(frames): await process_frame
	RenderingServer.render_loop_enabled = true
func shot(name: String) -> void:
	for i in range(5): await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/late-%s.png" % name)
	print("SHOT ", name)
func look(at: Vector3, dist: float) -> void:
	w.cam_focus = at
	w.cam_dist_target = dist
	w.cam_dist = dist
	await still(60)
func lay(key: String, built := true, id := 0) -> Dictionary:
	var at = w.ai.find_spot({"id": id}, w.ai.hq(id), key if not Works.is_work(key) or not w.works.plan(id, key).is_empty() else "school")
	if at == null:
		print("no spot for ", key)
		return {}
	var b: Dictionary = w.place_building(key, at, id, built)
	if Works.is_work(key):
		w.works.begun(b, 1500.0)
		var r: Dictionary = w.works.book(id, key)
		r.over = 0.42
		if built: r.merge({"stage": 4, "bought": 4, "done": true, "told": true, "paid": w.works.cost(id, key) * 1.42}, true)
	return b
func run() -> void:
	var what: String = OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else "all"
	DirAccess.make_dir_recursive_absolute("res://build")
	seed(5)
	root.size = Vector2i(1600, 900)
	set_meta("match_config", {"map": "continent", "players": 4, "nation": int(OS.get_cmdline_user_args()[1]) if what == "nation" else 0, "fog": false, "rivals": [0, 16, 1] if what == "nation" else [4, 5, 6]})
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
	w.game_time = 2160.0 + 60.0
	w.research.era = 5
	for n in w.hud.find_children("*", "Control", true, false):
		if n.name == "BeginnerGuide" or (n.get_script() != null and n.get_script().resource_path.ends_with("beginner_guide.gd")): n.hide()
	if what == "nation": w.economy.set_process(false)
	if what == "nation":   # one country's own list, its budget and its loans (24: Ethiopia)
		w.economy.res.money = 9400.0
		w.economy.rates.money = 38.0
		w.works.rate = 0.2
		w.works.fund[0] = 3150.0
		var mine: Array = w.works.list(0)
		var first := lay(mine[0])
		w.works._owe(0, mine[0], 2100.0)
		var second := lay(mine[1], false)
		w.works._owe(0, mine[1], 1500.0)
		if not second.is_empty():
			second.progress = 0.4
			w.works.book(0, mine[1]).merge({"stage": 1, "bought": 2, "paid": 3400.0}, true)
		for id in range(1, 4): lay(w.works.list(id)[0], true, id)
		w.refresh_streets()
		w.works.update(1.1)
		w.economy.recalculate()
		w.economy.rates.money = 38.0
		await look(first.root.position, 60.0)
		w.hud.open_works("works")
		for i in range(10): await process_frame
		await still(60)
		await shot("nation-1")
		for i in range(1, 4):
			w.hud._win_scroll.scroll_vertical = 700 * i
			await shot("nation-%d" % (i + 1))
		quit(0)
		return
	var built := {}
	for key in ["workRail", "market", "school", "cottage", "residential", "hospital", "bank", "farm"] + Works.WORKS.keys():
		if Works.is_work(key) and what == "works" and OS.get_cmdline_user_args().size() > 1 and not key in OS.get_cmdline_user_args(): continue
		if not built.has(key): built[key] = lay(key, key != "workFusion")
	w.refresh_streets()
	w.economy.res.money = 24600.0
	if what in ["all", "works"]:
		w.hud.hide()
		for key in Works.WORKS:
			if built.get(key, {}).is_empty(): continue
			if key == "workFusion":
				built[key].progress = 0.62
				built[key].builders = 1
			await look(built[key].root.position, 46.0)
			await shot("work-" + key)
		w.hud.show()
	if what in ["all", "window"]:
		w.hud.show()
		w.destroy_building(built.school)
		w.destroy_building(built.cottage)
		if not built.workShield.is_empty(): w.destroy_building(built.workShield)
		var r: Dictionary = w.works.book(0, "workFusion")
		r.merge({"stage": 2, "bought": 3, "told": true, "paid": 8900.0}, true)
		built.workFusion.progress = 0.62
		w.diplomacy.set_score(0, 1, 62.0)
		w.diplomacy.declare_war(2, 3)
		lay("workSpaceport", true, 1)
		var theirs := lay("market", true, 1)
		w.destroy_building(theirs)
		w.aid.standing(0, 1, 150)
		w.game_time += 30.0
		await look(built.workCapital.root.position, 90.0)
		for tab in ["works", "rebuild", "aid"]:
			w.hud.open_works(tab)
			for i in range(14 if tab == "works" else 2): await process_frame   # (a picture of a building is drawn a frame)
			await still(60)
			await shot("window-" + tab)
		w.hud.open_works("works")
		await still(20)
		w.hud._win_scroll.scroll_vertical = 900
		await shot("window-works-2")
	quit(0)

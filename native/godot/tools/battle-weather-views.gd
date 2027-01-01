extends SceneTree
## Pictures of the report at the end, and of night and mud on a unit's card (FOURTEEN-2027-01.md), 1600x900:
##   godot --path . --script res://tools/battle-weather-views.gd -- [folder]
const Daylight := preload("res://scripts/daylight.gd")
var out := "user://battle-weather"
var w: Node

func _initialize() -> void: call_deferred("_run")

func shot(name: String) -> void:
	w.hud._refresh = 1.0
	RenderingServer.render_loop_enabled = true
	for i in range(5): await process_frame
	root.get_texture().get_image().save_jpg("%s/%s.jpg" % [out, name], 0.9)
	RenderingServer.render_loop_enabled = false
	print("shot ", name)

func _run() -> void:
	seed(4)
	for a in OS.get_cmdline_user_args(): out = a
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	set_meta("match_config", {"map": "island", "players": 4, "nation": 0, "style": "standard", "fog": true, "country": true})
	change_scene_to_file("res://world.tscn")
	for i in range(15000):
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true: break
	RenderingServer.render_loop_enabled = false
	w = current_scene
	w.start_match("normal")
	if w.menu != null and w.menu.get("_root") != null: w.menu.close()
	preload("res://tools/test_kit.gd").quiet(w, ["weather", "generals"])
	w.hud.close_windows()
	w.climate = Vector3(0.2, 0.9, 0.2)
	w.game_time = Daylight.seconds(322.0)
	w.conditions.read()
	var men := [w.spawn_unit("tank", w.start + Vector3(24, 0, 40), 0), w.spawn_unit("apc", w.start + Vector3(32, 0, 40), 0)]
	for u in men: u.selected = true
	w.cam_focus = w.start + Vector3(28, 0, 40); w.cam_dist = 60.0; w.cam_dist_target = 60.0
	for i in range(20): await process_frame
	await shot("1-card")
	w.stats.series.clear()
	w.game_time = 300.0
	# A match worth a report: figures that rise and fall, a war, towns.
	for i in range(70):
		w.game_time += 20.0
		w.stats.release()
		for id in range(4):
			for m in ["gdp", "military", "land", "tech"]:
				var s: Dictionary = w.stats.series[id][m].back()
				s.real = maxf(1.0, float(s.real) * (1.0 + 0.022 * i * (1.0 - 0.28 * id)) * (0.55 if id == 2 and i > 45 else 1.0) + (i * 2.0 if m == "military" else 0.0))
	var c: RefCounted = w.chronicle
	c.moments.clear()
	for m in [[412, "era", "You entered the Industrial Era."], [890, "war", "China declared war on you."], [1034, "battle", "A great battle: you lost 9, the enemy 21."], [1215, "town", "You took Lanzhou from China."],
			[1290, "peace", "You and China made peace."], [1422, "war", "You declared war on Germany."], [1580, "capital", "You took Berlin from Germany."], [1582, "fallen", "Germany fell."]]:
		c.moments.append({"t": m[0], "kind": m[1], "text": m[2], "mine": true})
	c.tally = {0: {"units": 38, "buildings": 12, "killed": 81, "razed": 30, "taken": 2, "towns_lost": 0}, 1: {"units": 44, "buildings": 18, "killed": 25, "razed": 9, "taken": 0, "towns_lost": 1}, 2: {"units": 37, "buildings": 21, "killed": 13, "razed": 3, "taken": 0, "towns_lost": 1}}
	w.game_over = "victory"
	w.hud.show_end("VICTORY", "A dominance victory. You maintained control of the land.")
	await shot("2-report")
	quit()

extends SceneTree
## The graphics levels: which one a computer starts on, that every level is complete and can be undone, that a slow game drops
## a level (and only when the graphics card is the reason), that the choice is saved, and that older settings carry over.
##   godot --headless --path . --script res://tools/graphics-levels-check.gd      (prints GRAPHICS LEVELS PASS)
const Levels := preload("res://scripts/graphics_levels.gd")
var errors: Array[String] = []
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	print("ok " if ok else "FAIL ", label)
	if not ok: errors.append(label)

func picture(w: Node) -> Array:
	var tile: Node = w.terrain_tiles[0]
	return [root.msaa_3d, root.screen_space_aa, root.scaling_3d_mode, root.scaling_3d_scale, root.mesh_lod_threshold, w.env.glow_enabled, w.env.ssao_enabled,
		w.env.ssil_enabled, w.env.sky, w.sun.directional_shadow_mode, w.sun.directional_shadow_max_distance, tile.cast_shadow, w.terrain_node.material_override.shader,
		w.grass_nodes[0].visible, [w.grass_nodes[0].visibility_range_end, w.grass_nodes[0].multimesh.visible_instance_count] if w.grass_nodes[0].visible else [], w.tree_nodes[0].visibility_range_end]

func run() -> void:
	var discrete := RenderingDevice.DEVICE_TYPE_DISCRETE_GPU
	var shared := RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU
	for row in [[discrete, "NVIDIA GeForce RTX 3060", "high"], [discrete, "Intel(R) Arc(TM) A770 Graphics", "high"], [discrete, "Radeon RX Vega 64", "high"],
		[shared, "Intel(R) Iris(R) Xe Graphics", "balanced"], [shared, "AMD Radeon(TM) Graphics", "balanced"], [shared, "Intel(R) UHD Graphics 620", "low"],
		[shared, "Intel(R) HD Graphics 4000", "low"], [RenderingDevice.DEVICE_TYPE_OTHER, "Intel(R) UHD Graphics", "low"], [RenderingDevice.DEVICE_TYPE_CPU, "llvmpipe (LLVM 19)", "minimum"],
		[RenderingDevice.DEVICE_TYPE_OTHER, "", "high"]]:
		check(Levels.guess(row[0], row[1]) == row[2], "'%s' starts on %s" % [row[1], row[2]])
	check(is_equal_approx(Levels.scale_for("high", Vector2i(1920, 1080)), 1.0) and Levels.scale_for("high", Vector2i(3840, 2160)) < 0.7, "High is sharp on a 1080p screen and saves on a 4K one")
	check(is_equal_approx(Levels.scale_for("balanced", Vector2i(1920, 1080)), 0.77), "Balanced draws 77% on a 1080p screen")

	change_scene_to_file("res://world.tscn")
	var w: Node
	for i in range(3000):
		await process_frame
		if current_scene != null and current_scene.get("menu") != null and current_scene.get("nav_ready") == true:
			w = current_scene
			if w.menu.get("_root") == null: w.menu.setup(w)
			break
	var m: Node = w.menu
	var auto: Node = w.auto_graphics
	var backup := FileAccess.get_file_as_string(m.SETTINGS) if FileAccess.file_exists(m.SETTINGS) else ""
	check(not auto.allowed(), "tools and checks keep the level they ask for")
	check(w.quality == "high", "a tool starts on High")

	var first := {}
	for level in ["ultra", "high", "balanced", "low", "minimum"]:
		w.quality = level
		w.apply_quality()
		first[level] = picture(w)
	var differ := true
	for i in range(1, Levels.ORDER.size()):
		if first[Levels.ORDER[i]] == first[Levels.ORDER[i - 1]]: differ = false
	check(differ, "every level differs from the next")
	var undone := true
	for level in ["minimum", "ultra", "low", "high", "balanced", "minimum", "high"]:
		w.quality = level
		w.apply_quality()
		if picture(w) != first[level]:
			undone = false
			print("  ", level, " ", picture(w), " was ", first[level])
	check(undone, "every level comes back exactly the same from any other")
	check(Levels.sparse({}.get("none")) == false and not Levels.sparse(w), "High is not sparse")
	w.quality = "minimum"
	check(Levels.sparse(w), "Minimum is sparse, like Low")

	# The automatic choice, fed readings by hand.
	var set_to := func(level: String):
		auto.on = true
		auto.barred = ""
		auto.level = level
		w.quality = level
		w.apply_quality()
		auto.restart()
	set_to.call("high")
	auto.reading(16.0, 9.0); auto.reading(33.0, 30.0)
	check(w.quality == "high", "one slow reading changes nothing")
	auto.reading(33.0, 30.0)
	check(w.quality == "balanced" and auto.level == "balanced" and auto.barred == "high", "a card that stays slow drops a level")
	for i in 60: auto.reading(10.0, 3.0)
	check(auto.level == "balanced", "a level found too slow is not tried again")
	set_to.call("high")
	for i in 4: auto.reading(70.0, 68.0)
	check(Levels.rank(w.quality) <= Levels.rank("low"), "a very slow game drops two levels at once")
	set_to.call("high")
	for i in 5: auto.reading(40.0, 6.0)
	check(w.quality == "high", "a game slowed by its own sums keeps its picture")
	set_to.call("balanced")
	for i in 12: auto.reading(16.6, 3.0)
	check(w.quality == "balanced" and auto.level == "high", "a card with time to spare gets a level more in the next match, not in this one")
	Engine.max_fps = 30
	set_to.call("high")
	for i in 5: auto.reading(33.4, 25.0)
	check(w.quality == "high", "a 30-frame limit is not slowness")
	Engine.max_fps = 0

	# Saved and loaded.
	set_to.call("low")
	auto.barred = "balanced"
	m.save_settings()
	auto.on = false; auto.level = ""; auto.barred = ""
	m.load_settings()
	check(auto.on and auto.level == "low" and auto.barred == "balanced", "what was learned about this computer is saved")
	auto.on = false
	w.quality = "minimum"
	m.save_settings()
	auto.on = true
	w.quality = "high"
	m.load_settings()
	check(not auto.on and w.quality == "minimum", "a level picked by hand is saved and stays")
	var cfg := ConfigFile.new()
	cfg.set_value("graphics", "quality", "low")
	cfg.save(m.SETTINGS)
	m.load_settings()
	check(not auto.on and w.quality == "low", "settings of an older version keep the level the player picked")
	cfg.set_value("graphics", "quality", Levels.old_guess())
	cfg.save(m.SETTINGS)
	m.load_settings()
	check(auto.on, "settings that nobody had touched turn automatic")
	m._reset_settings()
	check(auto.on and w.quality == Levels.here(), "Defaults returns to the automatic choice")
	m.settings_tab = "graphics"
	m.open_settings()
	var names := []
	for b in m._panel.find_children("*", "Button", true, false): names.append(b.text)
	check(Levels.NAMES.values().all(func(n): return n in names), "the settings offer all five levels")

	if backup != "":
		var f := FileAccess.open(m.SETTINGS, FileAccess.WRITE)
		f.store_string(backup)
		f.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(m.SETTINGS))
	print("GRAPHICS LEVELS PASS" if errors.is_empty() else "GRAPHICS LEVELS FAIL: " + str(errors))
	quit(0 if errors.is_empty() else 1)

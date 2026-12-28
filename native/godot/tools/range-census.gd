extends SceneTree
## Prints every unit's range in the game and the real range it stands for (scripts/real_scale.gd), nation by nation:
##   godot --headless --path native/godot --script res://tools/range-census.gd -- [nation id]
const Scale := preload("res://scripts/real_scale.gd")
func _initialize() -> void: call_deferred("run")
func run() -> void:
	set_meta("match_config", {"map": "island", "players": 3, "nation": 0})
	change_scene_to_file("res://world.tscn")
	var w: Node = null
	for i in range(40000):
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true and current_scene.get("menu") != null:
			w = current_scene
			break
	w.start_match("easy"); w.menu.close()
	var keys: Array = w.unit_defs.keys()
	keys.sort_custom(func(a, b): return float(w.unit_defs[a].range) < float(w.unit_defs[b].range))
	for key in keys:
		var d: Dictionary = w.unit_defs[key]
		print("U %-20s %-34s range %6.1f = %8.1f km  aggro %5.1f speed %5.1f dmg %5.1f cd %4.1f %s" % [key, str(d.name).left(34), float(d.range), Scale.km(float(d.range)), float(d.get("aggro", 0)), float(d.speed), float(d.dmg), float(d.cooldown), preload("res://scripts/firepower.gd").weapon_of(w, key)])
	for key in w.missiles.types():
		var d: Dictionary = w.missiles.def_of(key)
		print("M %-20s %-30s speed %5.1f radius %4.1f dmg %5.0f arc %s %s" % [key, d.name, float(d.speed), float(d.radius), float(d.dmg), d.get("arc", false), w.missiles.category(key)])
	quit(0)

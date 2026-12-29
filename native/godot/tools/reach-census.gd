extends SceneTree
## Which rival capitals lie within reach of your home, map by map: for conventional missiles by range and for aircraft by
## combat radius (scripts/real_scale.gd). Prints how far the capitals stand and what share each range covers.
##   godot --headless --path native/godot --script res://tools/reach-census.gd -- [map ...]
const Scale := preload("res://scripts/real_scale.gd")
func _initialize() -> void: call_deferred("run")
func run() -> void:
	var maps: Array = Array(OS.get_cmdline_user_args())
	if maps.is_empty(): maps = ["small", "island", "continent", "highlands", "steppe", "pangaea", "middle_east", "europe", "old_world"]
	for map in maps:
		set_meta("match_config", {"map": map, "players": 10, "nation": 0})
		change_scene_to_file("res://world.tscn")
		var w: Node = null
		for i in range(60000):
			await process_frame
			if current_scene != null and current_scene.get("nav_ready") == true and current_scene.get("menu") != null and current_scene != w:
				w = current_scene
				break
		var hqs: Array = w.buildings.filter(func(b): return b.key == "hq")
		var gaps := []
		for a in hqs:
			for b in hqs:
				if int(a.owner) < int(b.owner): gaps.append(a.node.position.distance_to(b.node.position))
		gaps.sort()
		var out := "%-12s size %4d, %2d capitals, apart %4d / %4d / %4d m (nearest, middle, farthest); within reach:" % [map, int(preload("res://scripts/map_generator.gd").MAPS.get(map, {"size": 640}).size), hqs.size(), gaps[0], gaps[gaps.size() / 2], gaps[-1]]
		for km in [300, 500, 1000, 1600, 2000]:
			out += "  %d km %d%%" % [km, roundi(100.0 * gaps.filter(func(g): return g <= Scale.metres(km)).size() / gaps.size())]
		print(out)
	quit(0)

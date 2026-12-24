extends SceneTree
## Leaving the largest map in the middle of joining its walk map again must not cost the next match its ground.
var errors := 0
func _initialize() -> void: run.call_deferred()
func check(ok: bool, text: String) -> void:
	print(("ok   " if ok else "FAIL ") + text)
	if not ok: errors += 1
func load_map(key: String) -> Node:
	set_meta("match_config", {"map": key, "players": 4, "nation": 0, "fog": false})
	var last := current_scene
	change_scene_to_file("res://world.tscn")
	for i in range(40000):
		await process_frame
		if current_scene != null and current_scene != last and current_scene.get("nav_ready") == true: return current_scene
	return null
func run() -> void:
	for wait in [0, 2, 12]:
		var w: Node = await load_map("old_world")
		check(w != null, "The Old World loads")
		if w == null: break
		check(NavigationServer3D.map_get_use_async_iterations(w.walk_map), "its walk map is joined off the main thread")
		for i in range(20): await physics_frame
		var at: Vector3 = w.start + Vector3(0, 0, 60)
		w.place_building("farm", at, 0, true)
		w.close_navigation(at, 12.0)
		for i in range(wait): await physics_frame
		var next: Node = await load_map("small")
		check(next != null, "a small map loads %d frames after a building on it" % wait)
		if next == null: break
		check(not next.path_between(next.start + Vector3(30, 0, 0), next.start + Vector3(0, 0, 40)).is_empty(), "and routes are found there")
	print("MAP_CHANGE PASS" if errors == 0 else "MAP_CHANGE FAIL")
	quit(0 if errors == 0 else 1)

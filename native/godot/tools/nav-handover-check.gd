extends SceneTree
## Leaving a huge map while its walk map is still being joined on a worker thread must not stop the next match
## from loading (world.gd, _exit_tree): the engine then waited for ever for a job nobody collected.
var w: Node
var bad := 0
func _initialize() -> void: call_deferred("run")
func load_map(key: String) -> bool:
	set_meta("match_config", {"map": key, "nation": 0, "players": 2, "fog": false})
	change_scene_to_file("res://world.tscn")
	w = null
	for i in range(20000):
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true:
			w = current_scene
			return true
		if current_scene != null and current_scene.get("menu") != null and i > 3000: break
	return false
func run() -> void:
	for wait in [4, 8, 16]:
		if not await load_map("old_world"):
			bad += 1; print("FAIL the huge map loads"); break
		w.rebuild_nav_mesh()   # what a new building sets off
		for i in range(wait): await physics_frame
		var t := Time.get_ticks_msec()
		var ok: bool = await load_map("small")
		print("%s the next match loads, left %d ticks after a rebuild (%d ms)" % ["ok  " if ok else "FAIL", wait, Time.get_ticks_msec() - t])
		if not ok:
			bad += 1; break
	print("NAV_HANDOVER %s" % ("PASS" if bad == 0 else "FAIL"))
	quit(bad)

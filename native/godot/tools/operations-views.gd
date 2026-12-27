extends SceneTree
## Pictures of the choice between an operation and a war, of an operation under way and of its card in World Affairs.
## xvfb-run godot --rendering-driver opengl3 --path . --script res://tools/operations-views.gd   (to build/operations-*.png)
var w: Node
func _initialize() -> void: call_deferred("run")
func shot(name: String) -> void:
	for i in range(6): await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/operations-%s.png" % name)
	print("SHOT ", name)
func press(text: String) -> void:
	for b in w.hud._letter_box.find_children("*", "Button", true, false):
		if b.text == text:
			b.pressed.emit()
			return
func run() -> void:
	DirAccess.make_dir_recursive_absolute("res://build")
	seed(5)
	root.size = Vector2i(1600, 900)
	set_meta("match_config", {"map": "continent", "players": 4, "nation": 0, "fog": false, "rivals": [4, 5, 6]})
	change_scene_to_file("res://world.tscn")
	for i in range(15000):
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true: break
	w = current_scene
	w.edge_scroll = false
	w.start_match("normal")
	if w.menu != null and w.menu.get("_root") != null: w.menu._root.hide()
	w.hud.show()
	paused = false
	w.set_physics_process(false)
	w.ai.set_physics_process(false)
	w.diplomacy.set_process(false)
	w.game_time = 1500.0
	for n in w.hud.find_children("*", "Control", true, false):
		if n.name == "BeginnerGuide" or (n.get_script() != null and n.get_script().resource_path.ends_with("beginner_guide.gd")): n.hide()
	var ops: RefCounted = w.operations
	w.disputes.step(1.0)
	w.disputes.note(1, 0, "strike")
	w.disputes.of(0, 1).heat = 62.0
	var home: Vector3 = ops._home(1)
	var toward: Vector3 = (w.start - home).normalized()
	var b: Dictionary = w.place_building("barracks", w.divisions._ground(home + toward * 62.0), 1, true)
	var field: Dictionary = w.place_building("airfield", w.divisions._ground(home + toward.rotated(Vector3.UP, 0.9) * 90.0), 1, true)
	var tanks := []
	for i in range(8): tanks.append(w.spawn_unit("tank", w.divisions._ground(b.root.position + toward * 46.0 + toward.cross(Vector3.UP) * (i * 6.0 - 21.0)), 0))
	w.cells.groups.clear()
	w.cells.form(1)
	w.cam_focus = b.root.position
	w.cam_dist_target = 150.0
	w.cam_dist = 150.0
	w.engagement.authorize(1, func(): w.order_attack(tanks, b), {"at": b.root.position, "building": b, "target": str(b.def.name)})
	for i in range(40): await process_frame
	await shot("1-choice")
	press("Punitive strike")
	w.set_physics_process(true)
	for i in range(36): await process_frame
	w.set_physics_process(false)
	await shot("2-under-way")
	w.hud._letters.clear()
	if w.hud._letter_box != null:
		w.hud._letter_box.free()
		w.hud._letter_box = null
	if not ops.of(0, 1).is_empty():
		field = w.place_building("airfield", w.divisions._ground(b.root.position + toward.rotated(Vector3.UP, 1.5) * 105.0), 1, true)
		w.cam_focus = (b.root.position + field.root.position) * 0.5
		w.cam_dist_target = 260.0
		w.cam_dist = 260.0
		w.cam_pitch = 1.1
		w.engagement.authorize(1, func(): pass, {"at": field.root.position, "building": field, "target": str(field.def.name)})
		for i in range(30): await process_frame
		await shot("5-beyond")
		w.hud._letters.clear()
		w.hud._letter_box.free()
		w.hud._letter_box = null
	ops.restore({})
	var blow: Dictionary = ops.open(1, 0, "strike")
	if not blow.is_empty():
		w.hud._letters.clear()
		if w.hud._letter_box != null:
			w.hud._letter_box.free()
			w.hud._letter_box = null
		ops._ask_where(blow)
		for i in range(20): await process_frame
		await shot("6-where")
	ops.restore({})
	w.hud._letters.clear()
	if ops.of(0, 1).is_empty(): ops.open(0, 1, "zone")
	w.cam_dist_target = w.max_zoom() if w.has_method("max_zoom") else 9999.0
	w.cam_dist = w.cam_dist_target
	w.world_view.pick_nation(1)
	for i in range(30): await process_frame
	await shot("3-card")
	ops.end_between(0, 1)
	ops.rest.clear()
	w.hud._operation(1)
	await shot("4-aims")
	quit(0)

extends SceneTree
## Pictures of the building sites (construction.gd): one building from plan to finished, the placement preview turned
## three ways, a crew mending a damaged building and a defence line being drawn. Needs a display:
##   xvfb-run godot --rendering-driver opengl3 --path native/godot --script res://tools/construction-views.gd [-- --only=stages,ghost,town,repair,line --keys=barracks,bank]
## PNGs go to build/construction. With --stretch-only (an older checkout) it only takes the stages.
var w: Node
var out := "res://build/construction/"
var only: PackedStringArray = []
var keys: PackedStringArray = ["cityHall"]

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="): only = a.substr(7).split(",")
		if a.begins_with("--keys="): keys = a.substr(7).split(",")
	call_deferred("run")

func wants(part: String) -> bool:
	return only.is_empty() or part in only

func shot(name: String, warm := 12) -> void:
	for i in range(warm): await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(out + name + ".jpg", 0.92)
	print("shot ", name)

func look(at: Vector3, dist: float) -> void:
	w.cam_focus = at; w.cam_dist = dist; w.cam_dist_target = dist
	w.update_camera(1.0)

func spot(key: String, skip := 0) -> Variant:
	var hq: Vector3 = w.start
	var found := []
	for i in range(w.territory.owner_of.size()):
		if w.territory.owner_of[i] != 0: continue
		var p: Vector3 = w.territory.center(i)
		if w.site_problem(key, p, 0) == "": found.append(p)
	found.sort_custom(func(a, b): return a.distance_to(hq) < b.distance_to(hq))
	return found[skip] if skip < found.size() else null

func run() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	set_meta("match_config", {"map":"island","players":2,"nation":0,"opening":"light","style":"standard","progression":false,"fog":false})
	change_scene_to_file("res://world.tscn")
	for i in range(40000):
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true and current_scene.get("menu") != null: w = current_scene; break
	root.size = Vector2i(1280, 800)
	if w.menu._root == null: w.menu.setup(w)
	w.start_match("easy"); w.menu.close(); w.saves.autosave_every = 0
	w.economy.grant_test_resources()
	w.set_physics_process(false); w.ai.set_physics_process(false)
	w.hud.visible = false
	for i in range(20): await process_frame
	var fresh: bool = w.get("construction") != null
	if wants("stages"):
		for key in keys:
			var at = spot(key)
			if at == null: print("no site for ", key); continue
			var b: Dictionary = w.place_building(key, at, 0, false)
			b.builders = 2
			look(b.root.position + Vector3.UP * 3.0, 40)
			for p in [0.0, 0.05, 0.22, 0.45, 0.68, 0.84, 1.0]:
				b.progress = p
				if not fresh: b.model.scale.y = b.full_scale_y * lerpf(0.06, 1.0, p)
				if p >= 1.0: w.finish_building(b)
				await shot("stage-%s-%03d" % [key, int(p * 100)], 40 if p == 1.0 else 14)
			b.root.visible = false
			b.dead = true
	if fresh and wants("ghost"):
		var at = spot("barracks")
		w.begin_placement("barracks")
		w.set_process(false)
		look(at, 60)
		w.ghost.position = at
		for turn in [0, 1, 3]:
			w.construction.lay_ghost(w.ghost, turn)
			w.set_ghost_colour(w.Construction.GOOD if turn != 3 else w.Construction.BAD)
			await shot("ghost-%d" % turn)
		w.cancel_placement()
		w.set_process(true)
	if fresh and wants("repair"):
		var b: Dictionary = w.place_building("barracks", spot("barracks"), 0, true, 1)
		w.damage(b, b.max_hp * 0.5, {"owner": 1, "key": "tank", "dead": true})
		b.fire = 0.0; b.last_hit = -100.0
		var men: Array = w.units.filter(func(u): return u.key == "worker" and u.owner == 0)
		w.construction.order_repair(men.slice(0, 3), b)
		for i in range(men.size()):
			if i > 2: break
			w.place_on_ground(men[i], b.root.position + Vector3(9, 0, 0).rotated(Vector3.UP, 0.5 * i - 1.2)); men[i].target = null
		w.construction.update_repairs(1.0)
		look(b.root.position, 46)
		await shot("repair", 30)
	if fresh and wants("line"):
		var a = spot("farm", 4)
		look(a, 50)
		w.set_process(false)
		w.construction.preview_line(a + Vector3(-14, 0, 5), a + Vector3(13, 0, -4), "Trench", 20.0, 3.7, 3.8)
		await shot("line")
		w.construction.hide_line()
		w.set_process(true)
	print("CONSTRUCTION_VIEWS done")
	quit(0)

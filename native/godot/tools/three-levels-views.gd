extends SceneTree
## Screenshots of the three levels' interface in a staged match, saved to build/levels-*.png.
## xvfb-run godot --rendering-driver opengl3 --path . --script res://tools/three-levels-views.gd -- [map] [players] [stage] [width] [height]
var w: Node
var args: PackedStringArray

func _initialize() -> void: call_deferred("run")

func shot(name: String) -> void:
	w.hud._letters.clear()
	if w.hud._letter_box != null:
		w.hud._letter_box.queue_free()
		w.hud._letter_box = null
	w.hud._un_sessions.pending.clear()
	w.hud._un_sessions.invitation.hide()
	w.hud._un_sessions.set_process(false)
	w.hud.zoom_ui._process(0.3)
	w.hud._process(0.3)
	for i in range(14): await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/levels-%s.png" % name)
	print("SHOT ", name)

func wants(stage: String) -> bool:
	return args.size() < 3 or args[2] == "all" or stage.contains(args[2])

func land(from: Vector3, way: Vector3, least: float) -> Vector3:
	for ring in range(0, 30):
		for k in range(-4, 5):
			var p: Vector3 = from + way.rotated(Vector3.UP, k * 0.3) * (least + ring * 10.0)
			if w.open_ground(p): return Vector3(p.x, w.height_at(p.x, p.z), p.z)
	return from

func squad(keys: Array, at: Vector3, owner: int) -> Array:
	var out := []
	for i in range(keys.size()): out.append(w.spawn_unit(keys[i], at + Vector3((i % 5 - 2) * 3.4, 0, (i / 5) * 4.0), owner))
	return out

func view(at: Vector3, dist: float) -> void:
	w.cam_focus = Vector3(at.x, w.height_at(at.x, at.z), at.z)
	w.cam_dist = dist
	w.cam_dist_target = dist
	for i in range(4): await process_frame

func menus() -> void:
	if w.menu._root == null: w.menu.setup(w)
	w.menu._root.show()
	w.menu.open_pause()
	await shot("7-pause")
	w.menu.open_settings()
	await shot("7-settings")
	w.hud.hide()
	w.menu.open_main()
	await shot("7-main")

func run() -> void:
	DirAccess.make_dir_recursive_absolute("res://build")
	args = OS.get_cmdline_user_args()
	seed(5)
	root.size = Vector2i(int(args[3]) if args.size() > 3 else 1600, int(args[4]) if args.size() > 4 else 900)
	set_meta("match_config", {"map": args[0] if args.size() else "island", "players": int(args[1]) if args.size() > 1 else 4, "nation": 0, "style": "sandbox", "fog": false})
	change_scene_to_file("res://world.tscn")
	for i in range(15000):
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true: break
	w = current_scene
	w.edge_scroll = false
	w.start_match("normal")
	if w.menu != null and w.menu.get("_root") != null: w.menu._root.hide()
	w.hud.show()
	w.set_physics_process(false)
	for n in w.hud.find_children("*", "Control", true, false):
		if n.get_script() != null and n.get_script().resource_path.ends_with("beginner_guide.gd"): n.hide()
	var foe = w.world_view.capital(2)
	var way: Vector3 = (foe.root.position - w.start).normalized()
	w.diplomacy.declare_war(0, 2, "")
	w.game_time = 900.0
	var front := land(w.start, way, 75.0)
	var men := squad(["soldier", "soldier", "machineGunTeam", "soldier", "atgmTeam", "tank", "soldier", "sniper"], front, 0)
	var foes := squad(["soldier", "soldier", "machineGunTeam", "soldier"], land(front, way, 22.0), 2)
	front = land(w.start, way, 75.0)
	var second := squad(["tank", "tank", "ifv", "soldier", "soldier", "artillery"], land(w.start, way.rotated(Vector3.UP, 0.9), 100.0), 0)
	var target := land(front, way, 110.0)
	squad(["soldier", "tank", "soldier"], target, 2)
	for i in range(3): await process_frame
	men[2].suppressed = 1.0
	men[2].last_hit = w.game_time
	men[5].hp = men[5].max_hp * 0.3
	if wants("battle"):
		await view(front + way * 14.0, 58.0)
		w.hud._letters.clear()
		for u in men: u.selected = true
		for u in w.units: u.ring.visible = u.selected
		w.select_building(null)
		await shot("1-battle")
		w.hud.zoom_ui.battle.press("flank")
		w.hud.zoom_ui.ground.set_process(false)
		w.hud.zoom_ui.ground.preview(foes[0].node.position)
		w.hud.zoom_ui.ground.queue_redraw()
		await shot("1-battle-flank")
		w.order_mode = ""
		w.hud.zoom_ui.ground.look()
		w.hud.zoom_ui.ground.preview(front + way * 12.0)
		w.hud.zoom_ui.ground.queue_redraw()
		await shot("1-battle-cover")
		w.hud.zoom_ui.ground.set_process(true)
	if wants("theatre"):
		for u in w.units: u.selected = false
		var a: Dictionary = w.divisions.form(men, 0)
		var b: Dictionary = w.divisions.form(second, 0)
		w.divisions.command(a, "attack", target)
		a.prep = 0.12
		if not b.is_empty(): w.divisions.command(b, "encircle", target)
		w.hud.zoom_ui.theatre.choose(a)
		await view(front + way * 40.0, 380.0)
		await shot("2-theatre")
		var hall = w.world_view.capital(0)
		for u in w.units: u.selected = false
		w.hud.zoom_ui.theatre.picked = []
		var other = w.world_view.capital(3)
		if other != null:
			w.towns.capture_town(other, 0)
			w.hud._letters.clear()
			if w.hud._letter_box != null: w.hud._letter_box.queue_free(); w.hud._letter_box = null
			w.towns.of(other).resistance = 44.0
			w.select_building(other)
			await view(other.root.position, 330.0)
			await shot("2-theatre-town")
		else: w.select_building(hall)
	if wants("world"):
		w.select_building(null)
		w.politics.propose("welfare", 2)
		w.rings.gather(1, "a captured agent's papers")
		w.cam_dist_target = w.max_zoom()
		await view(Vector3.ZERO, w.max_zoom())
		await shot("3-world")
		w.hud.zoom_ui.state.page = "laws"
		w.hud.zoom_ui.state.open_law = "economy"
		w.hud.zoom_ui.state.file = "force"
		w.world_view.pick_nation(2)
		await shot("3-world-peace")
		w.hud.zoom_ui.state.page = "cabinet"
		w.hud.zoom_ui.state.open_role = "treasury"
		w.world_view.pick_nation(1)
		w.standoffs.influence[0] = 60.0
		w.standoffs.demand(1, ["reparations"])
		await shot("3-world-crisis")
	if args.size() > 2 and args[2] in ["screens", "menus", "all"]:
		w.standoffs.crisis = {}
		await view(w.start, 90.0)
		if args[2] == "menus":
			await menus()
			quit(0)
			return
		w.economy.grant_test_resources()
		w.hud.set_production_open(true)
		await shot("4-build")
		w.hud.set_production_open(false)
		for b in w.buildings:
			if b.owner == 0 and b.key == "barracks" and b.built:
				w.select_building(b)
				break
		await shot("4-train")
		w.select_building(null)
		for mode in ["diplomacy", "market", "intel", "defence", "un", "territory"]:
			w.hud.toggle_panel(mode, true)
			await shot("5-" + mode)
			w.hud._show_side("")
		w.hud.toggle_cabinet()
		await shot("6-cabinet")
		w.hud.toggle_cabinet()
		w.hud.toggle_research()
		await shot("6-research")
		w.hud.toggle_research()
		w.hud.toggle_log()
		await shot("6-log")
		w.hud.toggle_log()
		await menus()
	quit(0)

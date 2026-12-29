extends SceneTree
## What the hundred varied matches brought up (tools/hundred-matches.gd) stays mended:
## workers at a great work, ships sent to a lake, orders over the edge of the map, panels at the top centre and the matters' row.
const GreatWorks := preload("res://scripts/great_works.gd")
var passed := 0
var failed := 0
var w: Node

func _initialize() -> void: call_deferred("run")

func ok(good: bool, what: String) -> void:
	if good: passed += 1
	else: failed += 1
	print(("ok   " if good else "FAIL ") + what)

func seconds(s: float) -> void:
	var until: float = w.game_time + s
	while w.game_time < until: await process_frame

func run() -> void:
	set_meta("match_config", {"map": "island", "players": 2, "nation": 0, "style": "sandbox"})
	change_scene_to_file("res://world.tscn")
	for i in range(40000):
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true and current_scene.get("menu") != null:
			w = current_scene
			break
	w.start_match("easy")
	w.menu.close()
	w.saves.autosave_every = 0
	paused = false
	Engine.time_scale = 4.0
	seed(7)
	await workers()
	await edge()
	await ships()
	await top()
	await matters()
	await town_card()
	await windows()
	print("HUNDRED_FIXES %s: %d passed, %d failed" % ["PASS" if failed == 0 else "FAIL", passed, failed])
	quit(0 if failed == 0 else 1)

func workers() -> void:
	var spot: Vector3 = w.start + Vector3(60, 0, 0)
	for tries in range(4000):
		var p: Vector3 = w.start + Vector3(randf_range(-200, 200), 0, randf_range(-200, 200))
		if w.open_ground(p) and w.open_ground(p + Vector3(45, 0, 0)) and w.buildings.all(func(b): return b.root.position.distance_to(p) > 40.0 and b.root.position.distance_to(p + Vector3(45, 0, 0)) > 25.0):
			spot = p
			break
	var great: Dictionary = w.place_building("workRail", spot, 0, false)
	var man: Dictionary = w.spawn_unit("worker", spot + Vector3(12, 0, 12), 0)
	w.order_build([man], great)
	ok(man.build_site == null, "a worker is not sent to a great work, which has its own contractors")
	w.call_worker(great)
	ok(w.units.all(func(u): return u.build_site == null or not is_same(u.build_site, great)), "nor does the work call one")
	man.build_site = great   # as an older save can hold it
	await seconds(2.0)
	ok(man.build_site == null or not is_same(man.build_site, great), "a worker bound to one by an older save is free again")
	var hut: Dictionary = w.place_building("farm", spot + Vector3(45, 0, 0), 0, false)
	w.order_build([man], hut)
	var most: float = w.game_time + 150.0
	while w.game_time < most and not hut.built: await process_frame
	ok(hut.built, "and he builds an ordinary site beside it")

func edge() -> void:
	var half: float = float(w.map.mapSize) * 0.5
	var men := []
	for i in range(6): men.append(w.spawn_unit("soldier", w.start + Vector3(i * 3.0, 0, 20), 0))
	w.order_move(men, Vector3(half + 30.0, 0, w.start.z))
	ok(men.all(func(u): return u.target == null or absf(u.target.x) < half and absf(u.target.z) < half), "an order over the edge of the map ends inside it")

func ships() -> void:
	if w.naval_navigation == null:
		w.naval_navigation = preload("res://scripts/naval_navigation.gd").new()
		w.naval_navigation.setup(w)
	var nav = w.naval_navigation
	var from: Vector3 = nav.point(nav.open[0])
	var ship: Dictionary = w.spawn_unit("gunboat", from, 0)
	# A square of water walled off from the rest of the sea stands for the lake.
	var lake: Vector2i = nav.open[nav.open.size() / 2]
	for x in range(-2, 3):
		for y in range(-2, 3):
			var id := lake + Vector2i(x, y)
			if nav.grid.is_in_boundsv(id) and id != lake: nav.grid.set_point_solid(id, true)
	ship.target = nav.point(lake)
	ship.path = PackedVector3Array()
	ship.repath = 0.0
	await seconds(4.0)
	ok(ship.target == null, "a ship sent to water without a sea route says so and is free again")
	ship.target = from + Vector3(0, 0, 80) if w.is_water(from + Vector3(0, 0, 80)) else from + Vector3(80, 0, 0)
	await seconds(6.0)
	ok(ship.node.position.distance_to(from) > 3.0, "and sails where there is one")

func top() -> void:
	var hud = w.hud
	hud._guide.visible = true
	hud._paused_banner.visible = true
	hud.strategic.visible = true
	hud._stack_top()
	await process_frame
	hud._stack_top()
	var shown: Array = [hud.strategic, hud._guide, hud._paused_banner].filter(func(p): return p.is_visible_in_tree())
	var clear := shown.size() >= 2
	for i in range(1, shown.size()): clear = clear and shown[i].get_global_rect().position.y >= shown[i - 1].get_global_rect().end.y
	ok(clear, "the panels at the top centre stand one under the other (%d shown)" % shown.size())
	ok(hud._guide.get_index() > w.map_lenses.get_index(), "and the marks of the map do not lie over the guide")
	hud._paused_banner.visible = false
	hud.strategic.visible = false

func matters() -> void:
	var state = w.hud.zoom_ui.state
	for c in state._matters_row.get_children():
		state._matters_row.remove_child(c)
		c.queue_free()
	for i in range(4):
		var b := Button.new()
		b.text = "A matter with quite a long name, number %d" % i
		state._matters_row.add_child(b)
	state.matters.custom_minimum_size.x = 0.0
	state.trim_matters(500.0)
	var seen: int = state._matters_row.get_children().filter(func(c): return c.visible).size()
	ok(state.matters.get_combined_minimum_size().x <= 500.0 and seen >= 1 and seen < 4, "matters that find no room wait (%d of 4 shown)" % seen)
	state.trim_matters(5000.0)
	ok(state._matters_row.get_children().all(func(c): return c.visible), "and come back when there is room")
	state._matters_was = ""

func town_card() -> void:
	var theatre = w.hud.zoom_ui.theatre
	var root := Node3D.new()
	theatre.town = {"dead": false, "root": root, "owner": 0}
	root.free()
	theatre.sync_place(100.0, 600.0, 900.0)
	ok(theatre.town == null, "the card of a town from before a load closes")

func windows() -> void:
	var hud = w.hud
	var view: Vector2 = root.get_visible_rect().size
	var bad := PackedStringArray()
	for mode in ["un", "diplomacy", "ordnance", "territory", "market", "defence", "intel", "works"]:
		hud.toggle_panel(mode, true)
		for i in range(12): await process_frame
		if not hud._win.visible: continue
		var box: Rect2 = hud._win.get_global_rect()
		if box.end.y > view.y or box.size.y > hud._win.get_combined_minimum_size().y + 1.0: bad.append("%s %d of %d" % [mode, int(box.size.y), int(hud._win.get_combined_minimum_size().y)])
	ok(bad.is_empty(), "every window is as tall as what it holds, and on the screen %s" % ", ".join(bad))
	hud.close_windows()
	w.map_lenses.set_mode(2)
	hud._guide.visible = true
	await seconds(3.0)
	hud._stack_top()
	ok(not w.map_lenses._banner.visible or w.map_lenses._banner.get_global_rect().position.y >= hud._guide.get_global_rect().end.y, "the words of a lens stand under the guide")

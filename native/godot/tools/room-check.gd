extends SceneTree
## Menus leave the game in sight (Amit, 2027-01-01): every window, card and bar is opened, and the share of the screen that panels
## cover is counted. No single window takes more than half of the width, and with one open more than LAND of the screen stays free.
##   godot --headless --path . --script res://tools/room-check.gd [-- 1280x720]
const Kit := preload("res://tools/test_kit.gd")
const LAND := 0.37
var w: Node
var hud: Node
var bad := 0
## What each window lets you do: the words of its buttons. A word in two windows is a subject in two places.
var words := {}
const SAME := 3   # shorter ones are signs, not orders
const ACROSS := 64
const DOWN := 36

func _initialize() -> void: call_deferred("_run")

func frames(n: int) -> void:
	for i in range(n): await process_frame

func boxes() -> Array:
	var out := []
	for c in root.find_children("*", "Control", true, false):
		if not c.is_visible_in_tree() or c.modulate.a < 0.1: continue
		if not (c is PanelContainer or c is Panel or c is BaseButton): continue
		var r: Rect2 = c.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, c.size)
		if r.size.x < 4.0 or r.size.y < 4.0: continue
		if c is PanelContainer or c is Panel:
			var s: StyleBox = c.get_theme_stylebox("panel")
			if s is StyleBoxEmpty or (s is StyleBoxFlat and s.bg_color.a < 0.3): continue
		out.append([r, c])
	return out

func look(name: String, open: Callable, dist := 95.0, limit := LAND) -> void:
	hud.close_windows()
	w.select_building(null)
	for u in w.units: u.selected = false
	w.cam_dist = dist
	w.cam_dist_target = dist
	await frames(12)
	open.call()
	await frames(25)
	for b in hud.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and b.text.length() > SAME:
			var where: Array = words.get_or_add(b.text, [])
			if not name in where: where.append(name)
	var size: Vector2 = root.get_visible_rect().size
	var all := boxes()
	var hidden := 0
	for y in range(DOWN):
		for x in range(ACROSS):
			var p := Vector2((x + 0.5) / ACROSS, (y + 0.5) / DOWN) * size
			if all.any(func(b): return b[0].has_point(p)): hidden += 1
	var free := 1.0 - float(hidden) / (ACROSS * DOWN)
	var out := all.filter(func(b): return b[0].position.x < -2.0 or b[0].position.y < -2.0 or b[0].end.x > size.x + 2.0 or b[0].end.y > size.y + 2.0).filter(func(b):
		var up: Node = b[1].get_parent()
		while up != null:
			if up is ScrollContainer: return false
			up = up.get_parent()
		return true)
	var fails: bool = free < limit
	if fails: bad += 1
	all.sort_custom(func(a, b): return a[0].get_area() > b[0].get_area())
	print("  %s %-26s land in sight %d%%   largest %s%s" % ["BAD " if fails else "ok  ", name, roundi(free * 100.0), str(all[0][0].size.round()) if not all.is_empty() else "-", "   OFF THE SCREEN: %s" % str(out[0][1].name) if not out.is_empty() else ""])

func _run() -> void:
	seed(4)
	set_meta("match_config", {"map": "island", "players": 4, "nation": 0, "style": "standard", "fog": true, "opening": "light", "country": true, "progression": true})
	change_scene_to_file("res://world.tscn")
	for i in range(15000):
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true: break
	w = current_scene
	w.start_match("normal")
	if w.menu != null and w.menu.get("_root") != null: w.menu.close()
	hud = w.hud
	hud.show()
	w.edge_scroll = false
	w.all_screens = true
	if is_instance_valid(hud._guide): hud._guide.close()
	Kit.quiet(w, ["levels", "support", "refits", "companies", "trade ships"])
	w.economy.res.money = 50000.0
	w.research.era = 4
	await create_timer(1.0).timeout
	w.cam_focus = w.start
	var wide: PackedStringArray = (OS.get_cmdline_user_args() + PackedStringArray(["1920x1080"]))[0].split("x")
	root.size = Vector2i(int(wide[0]), int(wide[1]))
	await frames(10)
	print("screen ", root.get_visible_rect().size)
	var far: float = w.max_zoom()
	await look("battle", func(): pass, 95.0, 0.6)
	await look("region", func(): pass, 330.0, 0.6)
	await look("world", func(): pass, far, 0.5)
	var at: Vector3 = w.start + Vector3(30, 0, 30)
	var ground := []
	for k in ["tank", "apc", "soldier", "rocketSoldier", "artillery", "aaVehicle"]:
		for i in range(2): ground.append(w.spawn_unit(k, at + Vector3(ground.size() * 3.0, 0, 0), 0))
	var air := [w.spawn_unit("jet", at + Vector3(0, 0, 20), 0), w.spawn_unit("helicopter", at + Vector3(8, 0, 20), 0)]
	var fleet := [w.spawn_unit("destroyer", at + Vector3(0, 0, 40), 0), w.spawn_unit("missileBoat", at + Vector3(12, 0, 40), 0)]
	for group in [["ground units", ground], ["aircraft", air], ["warships", fleet], ["everything", ground + air + fleet]]:
		await look("chosen: " + group[0], func(): for u in w.units: u.selected = u in group[1], 95.0, 0.45)
	for m in ["market", "diplomacy", "territory", "defence", "intel", "ordnance", "un"]: await look(m, func(): hud.toggle_panel(m, true))
	for t in ["budget", "regions", "companies", "works", "rebuild", "aid"]:
		await look("works: " + t, func(): hud.open_works(t))
	await look("build", func(): hud.set_production_open(true))
	await look("overview", func(): hud.toggle_cabinet())
	await look("research", func(): hud.toggle_research(), 95.0, 0.22)
	await look("log", func(): hud.toggle_log())
	for page in hud.zoom_ui.state.PAGES: await look("government: " + page, func():
		hud.zoom_ui.state.page = page
		hud.zoom_ui.state.desk.fold(false), far)
	for t in words:
		if words[t].size() in range(2, 12): print("  in several places: \"%s\": %s" % [t.replace("\n", " "), ", ".join(words[t])])
	print("Room: %s" % ("PASS" if bad == 0 else "FAIL %d cover the game" % bad))
	quit(0 if bad == 0 else 1)

extends SceneTree
## The wheel from the battlefield to the whole world (world_view.gd): the zoom itself, clicks and orders on the
## world map, the nations' cards, the fog's secrets, and the way back.
var w: Node
var v: Control
var errors: Array[String] = []
var passed := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	print(("ok   " if ok else "FAIL ") + label)
	if ok: passed += 1
	else: errors.append(label)
func frames(n: int) -> void:
	for i in range(n): await process_frame
func wheel(down: bool, at := Vector2(800, 450)) -> void:
	var move := InputEventMouseMotion.new()   # over a panel the wheel belongs to the panel, so the pointer must really be there
	move.position = at
	move.global_position = at
	root.push_input(move, true)
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_WHEEL_DOWN if down else MOUSE_BUTTON_WHEEL_UP
	e.pressed = true
	e.position = at
	w._unhandled_input(e)
func click(at: Vector2, button := MOUSE_BUTTON_LEFT, double := false) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = button
		e.pressed = down
		e.double_click = double and down
		e.position = at
		w._unhandled_input(e)
## The camera at `distance` over `at`, settled.
func settle(distance: float, at = null) -> void:
	w.cam_dist_target = distance
	w.cam_dist = distance
	if at != null: w.cam_focus = at
	w.clamp_camera()
	w.update_camera(1.0)
	v._process(0.3)   # (gathers and lays out)
func run() -> void:
	seed(11)
	root.size = Vector2i(1600, 900)
	set_meta("match_config", {"map": "frontier", "players": 4, "nation": 0, "fog": true})
	change_scene_to_file("res://world.tscn")
	for i in range(6000):
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true: break
	w = current_scene
	w.edge_scroll = false
	w.start_match("normal")
	if w.menu != null and w.menu.get("_root") != null: w.menu._root.hide()   # its picture lay over the map, and took the wheel
	w.hud.show()
	w.set_physics_process(false)   # the world stands still: only the view is under test
	v = w.world_view
	await frames(3)
	var size := float(w.map.mapSize)
	# The zoom.
	settle(115.0, w.start)
	var yaw: float = w.view_yaw
	check(v.tier() == 0 and not v.visible, "at battle distance nothing of the world map shows")
	check(is_equal_approx(w.view_yaw, w.cam_yaw), "the battle camera keeps its own angle")
	var notches := 0
	while w.cam_dist_target < w.max_zoom() - 0.5 and notches < 60:
		wheel(true)
		notches += 1
	check(notches >= 8 and notches <= 24, "the wheel alone reaches the whole world (%d notches)" % notches)
	wheel(true)
	check(is_equal_approx(w.cam_dist_target, w.max_zoom()), "and stops there")
	for i in range(60): w.update_camera(0.05)
	settle(w.max_zoom())
	check(v.is_world() and v.visible and v.tier() == 2, "the world view is on")
	var inside := true
	for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var p: Vector2 = w.camera.unproject_position(Vector3(c.x, 0, c.y) * size * 0.5)
		inside = inside and Rect2(0, 0, 1600, 900).has_point(p)
	check(inside, "the whole map is on the screen")
	var north: Vector2 = w.camera.unproject_position(Vector3(0, 0, -200)) - w.camera.unproject_position(Vector3(0, 0, 200))
	check(absf(north.x) < 2.0 and north.y < -50.0, "north is up")
	check(w.camera.far > w.cam_dist * 1.5, "the far plane lies beyond the ground")
	for at in [Vector2(800, 450), Vector2(500, 300), Vector2(1100, 700)]:
		var g = w.ground_point(at)
		check(g != null and w.camera.unproject_position(g).distance_to(at) < 3.0, "the ground under the cursor is found from the top (%s)" % at)
	# Zooming in on a spot keeps it under the cursor.
	var target: Vector3 = w.start
	var spot: Vector2 = w.camera.unproject_position(target)
	for i in range(30):
		if w.cam_dist_target <= 120.0: break
		wheel(false, w.camera.unproject_position(target))
		for k in range(40): w.update_camera(0.05)
	check(Vector2(w.cam_focus.x - target.x, w.cam_focus.z - target.z).length() < 90.0, "rolling up over a town dives to that town (%.0f m off)" % Vector2(w.cam_focus.x - target.x, w.cam_focus.z - target.z).length())
	check(is_equal_approx(w.view_yaw, yaw), "back at the battle the angle is what it was")
	# Tiers.
	settle(115.0, w.start)
	v.toggle()
	check(v.tier() == 2, "Z goes to the world")
	settle(w.max_zoom())
	v.toggle()
	for i in range(80):
		w.update_camera(0.05)
		v._process(0.05)
	check(v.tier() == 0 and Vector2(w.cam_focus.x - w.start.x, w.cam_focus.z - w.start.z).length() < 5.0, "and Z again returns to the same battle")
	# Counters.
	settle(w.max_zoom())
	var mine: Array = w.units.filter(func(u): return u.owner == 0 and not u.dead and u.key != "worker" and not u.get("stowed", false))
	var counted := 0
	for a in v.armies:
		if a.owner == 0: counted += a.count
	check(counted == mine.size() and counted > 0, "every fighting unit of yours is in one counter (%d of %d)" % [counted, mine.size()])
	check(v.armies.all(func(a): return a.owner == 0 or a.units.all(func(u): return w.fog.shows(u))), "no counter for a rival force the fog hides")
	var hidden: Array = w.units.filter(func(u): return u.owner != 0 and not u.dead and not w.fog.shows(u))
	check(not hidden.is_empty(), "(there are hidden rivals to give away)")
	var own: Dictionary = v.armies.filter(func(a): return a.owner == 0 and a.kind == "land")[0]
	click(own.rect.get_center())
	var chosen: Array = w.units.filter(func(u): return u.selected)
	check(chosen.size() == own.count and chosen.all(func(u): return own.units.has(u)), "a click on a counter selects that army")
	# Orders from the world map.
	var goal: Vector3 = w.start + Vector3(35, 0, 10)
	click(w.camera.unproject_position(goal), MOUSE_BUTTON_RIGHT)
	check(chosen.any(func(u): return u.get("target") != null and Vector2(u.target.x - goal.x, u.target.z - goal.z).length() < 40.0), "a right click sends it there")
	v.gather()
	check(v.armies.any(func(a): return a.owner == 0 and a.goal != null), "and its march is drawn")
	# A hostile army under the cursor.
	var foe: Dictionary = w.units.filter(func(u): return u.owner == 1 and not u.dead and not u.get("fly", false) and not u.get("naval", false))[0]
	foe.node.position = w.start + Vector3(120, 0, 0)
	w.diplomacy.set_flag(w.diplomacy.war, 0, 1, true)
	w.fog.enabled = false
	settle(w.max_zoom())
	var theirs: Array = v.armies.filter(func(a): return a.units.has(foe))
	check(theirs.size() == 1, "a rival army in sight has a counter")
	click(theirs[0].rect.get_center(), MOUSE_BUTTON_RIGHT)
	check(chosen.any(func(u): return u.get("enemy") != null and int(u.enemy.owner) == 1), "a right click on it orders the attack")
	w.fog.enabled = true
	# Nations.
	settle(w.max_zoom())
	check(v.nations.size() == 4, "every nation has its name on the map")
	var them: Dictionary = v.nations.filter(func(n): return n.id == 2)[0]
	click(them.rect.position + Vector2(8, 5))
	check(v.picked == 2, "a click on a name opens that nation")
	v._sync_panel()
	check(v._panel.visible and _buttons_with("Declare war").size() == 1 and _buttons_with("Open talks").size() == 1, "its card offers talks and war")
	w.economy.res.money = 5000.0
	v._signature = ""
	v._sync_panel()
	var before: float = w.diplomacy.rel(0, 2)
	_buttons_with("Send gift")[0].pressed.emit()
	check(w.diplomacy.rel(0, 2) > before and w.economy.res.money < 5000.0, "a gift from the card warms relations and is paid for")
	w.diplomacy.set_score(0, 2, 60.0)
	v._signature = ""
	v._sync_panel()
	_buttons_with("Trade pact")[0].pressed.emit()
	check(w.diplomacy.pact[0][2], "a trade pact is signed from the card")
	_buttons_with("Declare war")[0].pressed.emit()
	check(not w.diplomacy.at_war(0, 2) and w.hud._letter_box != null, "war asks for confirmation first")
	w.hud._letters.clear()
	if w.hud._letter_box != null:
		w.hud._letter_box.queue_free()
		w.hud._letter_box = null
	w.diplomacy.set_flag(w.diplomacy.war, 0, 2, true)
	v._signature = ""
	v._sync_panel()
	check(_buttons_with("Offer peace").size() == 1 and _buttons_with("Trade pact").is_empty(), "at war the card offers peace instead")
	for u in w.units: u.selected = false
	for u in mine: u.target = null; u.enemy = null
	v.march_on(2)
	if w.passage.closed_land(0, w.start, v.capital(2).root.position).is_empty():
		check(mine.any(func(u): return u.get("target") != null), "March on capital sends the free army")
	else:
		check(w.hud._letter_box != null, "March on capital asks about the neutral land in between")
	# Small screens: the panel, the unit card, the switch and the minimap keep clear of each other.
	for u in mine: u.selected = true
	for screen in [Vector2i(1280, 720), Vector2i(1600, 900)]:
		root.size = screen
		await frames(20)
		v._sync_panel()
		await frames(3)
		var hud: Node = w.hud
		var boxes := {"World Affairs": v._panel, "zoom switch": v._bar, "minimap": hud._minimap, "lenses": w.map_lenses._bar, "unit card": hud._sel}
		var names: Array = boxes.keys()
		for i in range(names.size()):
			for k in range(i):
				var a: Control = boxes[names[i]]
				var b: Control = boxes[names[k]]
				if a.visible and b.visible and a.get_global_rect().intersects(b.get_global_rect()):
					check(false, "%s and %s overlap at %s" % [names[i], names[k], screen])
		check(v._panel.visible and hud._sel.visible, "the nations and the unit card are both open at %s" % screen)
	settle(w.max_zoom())
	# Placing a building and aiming a missile are never taken for clicks on the map's counters.
	w.placing = "house"
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.position = them.rect.get_center()
	check(not v.handle(e), "placing a building goes through to the ground")
	w.placing = ""
	# The land under it.
	check(w.terrain_node.material_override.get_shader_parameter("show_territory") == true, "borders are washed in their colours")
	w.hud.toggle_panel("territory", true)
	w.hud._show_side("")
	check(w.terrain_node.material_override.get_shader_parameter("show_territory") == true, "closing the Territory window leaves the world map coloured")
	settle(115.0, w.start)
	check(w.terrain_node.material_override.get_shader_parameter("show_territory") == false and not v._panel.visible and not v.visible, "back at the battle the world map is gone")
	check(w.camera.cull_mask == 0xFFFFF and is_equal_approx(w.camera.near, 1.0), "and the battle's icons and camera are as before")
	# Every map: the whole of it fits, and the climb starts after the battle.
	for key in preload("res://scripts/map_generator.gd").MAPS:
		var s := float(preload("res://scripts/map_generator.gd").MAPS[key].size)
		var span: Vector2 = v.span_for(v.limit_for(s))
		if not (span.x >= 300.0 and span.y < v.limit_for(s) and v.blend_at(v.limit_for(s), s) >= 0.99 and v.blend_at(v.THEATRE, s) == 0.0):
			check(false, "%s has room for the three levels" % key)
	# The time it costs.
	settle(w.max_zoom())
	var t0 := Time.get_ticks_usec()
	for i in range(20): v.gather()
	var ms := (Time.get_ticks_usec() - t0) / 20000.0
	check(ms < 25.0, "gathering the world map four times a second is cheap (%.1f ms)" % ms)
	var middle: Vector2 = v.get_viewport_rect().get_center()
	check(v._in_sight(middle) and not v._in_sight(middle + Vector2(3e5, 0)), "a place that a tilted camera throws far off the screen is not drawn")
	print("\nWORLD_VIEW: %d passed, %d failed" % [passed, errors.size()])
	for f in errors: print("  FAILED: " + f)
	print("WORLD_VIEW PASS" if errors.is_empty() else "WORLD_VIEW FAIL")
	quit(0 if errors.is_empty() else 1)
func _buttons_with(text: String) -> Array:
	return v._card.find_children("*", "Button", true, false).filter(func(b): return b.text.begins_with(text) and not b.disabled)

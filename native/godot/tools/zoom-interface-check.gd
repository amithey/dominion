extends SceneTree
## The interface of each zoom level: what shows where, that nothing covers anything else, and that every button of the new
## panels does what it says.
var passed := 0
var failed := 0
var w: Node
var ui: Node

func ok(cond: bool, msg: String) -> void:
	if cond: passed += 1
	else: failed += 1
	print(("ok   " if cond else "FAIL ") + msg)

func _initialize() -> void: call_deferred("_run")

func frames(n: int) -> void:
	for i in range(n): await process_frame

func rise(dist: float) -> void:
	w.cam_dist = dist
	w.cam_dist_target = dist
	ui._process(0.3)
	w.world_view._process(0.3)
	w.hud._refresh = 1.0
	w.hud._process(0.3)
	ui._process(0.3)
	await frames(3)
	ui._process(0.3)
	await frames(2)

func texts(node: Node) -> String:
	var out := PackedStringArray()
	for l in node.find_children("*", "Label", true, false) + node.find_children("*", "Button", true, false): out.append(l.text)
	return "|".join(out)

func press(node: Node, label: String) -> bool:
	for b in node.find_children("*", "Button", true, false):
		if b.text.contains(label) and not b.disabled:
			b.pressed.emit()
			ui._process(0.3)
			w.world_view._process(0.3)
			return true
	return false

func key(code: int) -> bool:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.pressed = true
	return ui.key(e)

func click(code: int, at: Vector3) -> bool:
	var e := InputEventMouseButton.new()
	e.button_index = code
	e.pressed = true
	e.position = w.camera.unproject_position(at)
	return ui.handle(e)

func clear_of_each_other(names: Dictionary) -> String:
	var view := Rect2(Vector2.ZERO, w.hud.get_viewport().get_visible_rect().size).grow(1.0)
	var keys := names.keys()
	for i in range(keys.size()):
		var a: Control = names[keys[i]]
		if not a.is_visible_in_tree(): continue
		if not view.encloses(a.get_global_rect()): return "%s leaves the screen %s" % [keys[i], a.get_global_rect()]
		for k in range(i + 1, keys.size()):
			var b: Control = names[keys[k]]
			if b.is_visible_in_tree() and a.get_global_rect().grow(-1.0).intersects(b.get_global_rect().grow(-1.0)): return "%s covers %s" % [keys[i], keys[k]]
	var last := 0.0
	for c in w.hud._chips.values() + w.hud._extra.values():
		var chip: Control = c[-1]
		if chip.is_visible_in_tree(): last = maxf(last, chip.get_global_rect().end.x)
	if last > w.hud.find_child("TimeControls", true, false).get_child(0).get_global_rect().position.x: return "the strip runs into the clock"
	return ""

## Where every figure of the strip and every key of the rail stands.
func standing() -> Dictionary:
	var out := {}
	for k in w.hud._chips: out[k] = w.hud._chips[k][2].get_global_rect()
	for k in w.hud._extra: if w.hud._extra[k][1].visible: out[k] = w.hud._extra[k][1].get_global_rect()
	for k in w.hud._screen_buttons: out["key " + k] = w.hud._screen_buttons[k].get_global_rect()
	return out

func boxes() -> Dictionary:
	var hud: Node = w.hud
	return {"what needs you": hud.needs, "roster": ui.battle.roster, "command bar": ui.battle.bar, "order of battle": ui.theatre.order_of_battle, "command table": ui.theatre.table, "place card": ui.theatre.place, "government desk": ui.state.desk,
		"unit card": hud._sel, "minimap": hud._minimap, "zoom switch": w.world_view._bar, "lenses": w.map_lenses._bar, "dossier": w.world_view._panel, "training list": hud._prod}

func drop_letters() -> void:
	w.hud._letters.clear()
	if w.hud._letter_box != null:
		w.hud._letter_box.queue_free()
		w.hud._letter_box = null

func _run() -> void:
	seed(4)
	root.size = Vector2i(1600, 900)
	set_meta("match_config", {"map": "island", "players": 4, "nation": 0, "style": "sandbox", "fog": false})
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
	ui = w.hud.zoom_ui
	ok(ui != null and ui.made(), "the interface is made with the match")
	w.cam_focus = w.start
	# --- the level follows the height, with some slack
	await rise(115.0)
	ok(ui.level == 0, "115 m is the battle level")
	await rise(247.0)
	ok(ui.level == 0, "just past the edge it is still the battle level (no flicker)")
	await rise(262.0)
	ok(ui.level == 1, "further up it is the theatre level")
	await rise(234.0)
	ok(ui.level == 1, "just back under the edge it is still the theatre level")
	await rise(200.0)
	ok(ui.level == 0, "and down it is the battle level again")
	# --- battle
	var men := []
	var spot: Vector3 = w.start
	for ring in range(4, 20):
		for k in range(8):
			var p: Vector3 = w.start + Vector3(cos(k * PI / 4.0), 0, sin(k * PI / 4.0)) * ring * 8.0
			if spot == w.start and w.open_ground(p) and w.buildings.all(func(b): return b.root.position.distance_to(p) > 45.0): spot = p
	for i in range(6): men.append(w.spawn_unit("soldier" if i < 5 else "tank", spot + Vector3((i % 3) * 3.0, 0, (i / 3) * 3.0), 0))
	for u in w.units: u.selected = false
	await rise(80.0)
	ok(ui.battle.roster.visible and not ui.battle.bar.visible, "battle: the roster shows; no command bar with nobody selected")
	ok(not ui.theatre.order_of_battle.visible and not ui.state.desk.visible, "and nothing of the other levels")
	var frame := standing()
	ok(w.hud._chips.values().all(func(c): return c[2].visible) and w.hud._screen_buttons.values().all(func(b): return b.visible), "the strip carries every store and the rail every screen")
	ok(ui.battle.roster.folded and ui.battle.roster.size.y < 60.0 and ui.battle.roster.size.x < 260.0, "the squads wait behind a small button (%s)" % ui.battle.roster.size)
	ui.battle.roster.fold(false)
	ui._process(0.3)
	ok(ui.battle.roster.size.y > 60.0 and ui.battle.roster.size.y < root.get_visible_rect().size.y * 0.5, "a click opens their list, and it leaves half the screen free (%s)" % ui.battle.roster.size)
	ui.battle.pick(men[0])
	ui._process(0.3)
	ok(men[0].selected and ui.battle.bar.visible, "a click in the roster selects the squad and brings the commands")
	ok(texts(ui.battle.roster).contains("COVER"), "the roster says what each is doing")
	men[1].suppressed = 1.0
	ui._process(0.3)
	ok(texts(ui.battle.roster).contains("PINNED"), "a pinned squad is marked")
	for u in men: u.selected = true
	ok(key(KEY_F) and w.order_mode == "drill:flank", "F arms the flank drill")
	w.hud.zoom_ui.ground.preview(spot + Vector3(30, 0, 0))
	ok(not ui.ground._plan.is_empty() and not ui.ground._plan.base.is_empty(), "its plan is ready to be drawn on the ground")
	key(KEY_F)
	ok(w.order_mode == "", "F again puts it away")
	ui.ground.preview(spot + Vector3(12, 0, 0))
	ok(ui.ground._spots.size() == 5, "with no drill armed, every soldier's place shows (%d)" % ui.ground._spots.size())
	var before := str(men[0].get("fire_mode", "free"))
	key(KEY_N)
	ok(str(men[0].get("fire_mode", "free")) != before, "N changes the rules of fire")
	await rise(80.0)
	var clash := clear_of_each_other(boxes())
	ok(clash == "", "battle: nothing covers anything%s" % (": " + clash if clash != "" else ""))
	var near: float = w.hud._minimap.magnification()
	var there: Vector3 = w.hud._minimap.to_world(w.hud._minimap.size * 0.5)
	ok(near > 1.0 and Vector2(there.x - w.cam_focus.x, there.z - w.cam_focus.z).length() < 1.0, "the small map shows the fight round the camera (x%.1f)" % near)
	key(KEY_P)
	ok(men.all(func(u): return u.has("retreating")), "P sends them all back to town")
	for u in men: u.erase("retreating")
	# --- theatre
	for u in w.units: u.selected = u in men
	await rise(330.0)
	ok(ui.theatre.order_of_battle.visible and not ui.battle.roster.visible, "theatre: the divisions take the squads' place")
	ok(ui.battle.bar.visible and not ui.battle._buttons.flank.visible and w.hud._commands["Attack-move"].is_visible_in_tree(), "troops outside a division keep their plain orders there, without the drills")
	ok(men[0].selected, "the selection stays")
	ok(standing() == frame, "the strip and the rail stand where they stood")
	ok(w.hud._minimap.magnification() == 1.0, "the small map shows the whole land again")
	ok(press(ui.theatre.order_of_battle, "Form division") and w.hud.side_mode == "defence" and w.divisions.of(0).is_empty(), "the list asks who commands the selected")
	ok(press(w.hud._side_rows, "No commander") and w.divisions.of(0).size() == 1 and w.hud.side_mode == "", "a division is formed from them, and the window makes way for its orders")
	await rise(330.0)
	ok(ui.theatre.table.visible and not ui.battle.bar.visible, "and the command table opens for it, in place of the orders")
	var d: Dictionary = w.divisions.of(0)[0]
	ok(not w.hud._sel.visible, "the unit card gives way to the division")
	clash = clear_of_each_other(boxes())
	ok(clash == "", "theatre: nothing covers anything%s" % (": " + clash if clash != "" else ""))
	w.cam_focus = spot
	await rise(330.0)
	ok(key(KEY_Q) and ui.theatre.aim == "attack", "Q asks where to attack")
	w.camera.global_position = spot + Vector3(0, 200, 120)
	w.camera.look_at(spot)
	ok(click(MOUSE_BUTTON_LEFT, spot + Vector3(20, 0, 10)) and d.plan.get("kind", "") == "attack" and ui.theatre.aim == "", "a click on the map makes the plan")
	ok(key(KEY_ENTER) and d.plan.is_empty() and d.order == "attack", "Enter executes it")
	key(KEY_E)
	click(MOUSE_BUTTON_RIGHT, spot)
	ok(ui.theatre.aim == "", "a right click takes an order back")
	key(KEY_N)
	ok(d.order == "reserve", "reserve is obeyed at once")
	var hq = w.world_view.capital(0)
	for u in w.units: u.selected = false
	ui.theatre.picked = []
	w.select_building(hq)
	await rise(330.0)
	ok(ui.theatre.place.visible and texts(ui.theatre.place).contains("Curfew"), "a town of yours opens its card")
	ok(press(ui.theatre.place, "Curfew") and w.towns.hall.has_decree(w.towns.of(hq), "curfew"), "a decree is given there")
	ok(not w.hud._prod.visible and press(ui.theatre.place, "Train") and w.hud._prod.visible, "its training list opens from the card")
	w.select_building(null)
	w.select_building(hq)
	await rise(330.0)
	clash = clear_of_each_other(boxes())
	ok(clash == "", "town: nothing covers anything%s" % (": " + clash if clash != "" else ""))
	var other = w.world_view.capital(2)
	w.select_building(other)
	await rise(330.0)
	ok(ui.theatre.place.visible and texts(ui.theatre.place).contains("Open talks"), "a rival's capital shows its card, with a way to talk")
	w.towns.capture_town(other, 0)
	drop_letters()
	w.select_building(other)
	await rise(330.0)
	ok(texts(ui.theatre.place).contains("Resistance") and press(ui.theatre.place, "Autonomy") and w.towns.of(other).policy == "autonomy", "an occupied town's policy is set there")
	w.select_building(null)
	ui.clicked(w.towns.provinces[0].at)
	ui._process(0.3)
	ok(ui.theatre.place.visible and texts(ui.theatre.place).contains("Held by"), "bare land shows its province")
	# --- world
	await rise(w.max_zoom())
	ok(ui.level == 2 and ui.state.desk.visible and not ui.theatre.order_of_battle.visible, "world: the government desk")
	ok(standing() == frame, "the strip and the rail have not moved at this level either")
	ok(texts(ui.state.desk).contains("Political support") and texts(ui.state.desk).contains("Political power"), "the government's figures stand on its desk, each with its name")
	ok(ui.state.desk.folded and ui.state.desk.size.y < 60.0, "the government waits behind its title: the land comes first")
	ui.state.desk.fold(false)
	await rise(w.max_zoom())
	clash = clear_of_each_other(boxes())
	ok(clash == "", "world: nothing covers anything%s" % (": " + clash if clash != "" else ""))
	w.politics.state[0].capital = 100.0
	ok(not texts(ui.state.desk).contains("Budget"), "money is decided in the Budget window only")
	press(ui.state.desk, "Laws")
	press(ui.state.desk, "Economy:")
	ok(press(ui.state.desk, "Propose war economy") and not w.politics.state[0].bill.is_empty(), "a bill goes to parliament")
	ok(texts(ui.state.desk).contains("Before parliament"), "and its readings stand on the Laws page")
	press(ui.state.desk, "Ministers")
	press(ui.state.desk, "Treasury")
	ok(press(ui.state.desk, "Trust them") and w.politics.delegated("treasury"), "a minister is trusted with the daily work")
	press(ui.state.desk, "Power")
	var mood: float = w.politics.state[0].push.army
	ok(press(ui.state.desk, "+") and float(w.politics.state[0].push.army) > mood, "a favour to a bloc")
	w.world_view.pick_nation(1)
	await rise(w.max_zoom())
	var panel: Control = w.world_view._panel
	ok(press(panel, "Demand") and texts(panel).contains("Reparations"), "the dossier's demands")
	w.standoffs.influence[0] = 80.0
	press(panel, "Reparations")
	ok(press(panel, "Open the crisis") and not w.standoffs.crisis.is_empty(), "a crisis is opened from it")
	ui._process(0.3)
	w.hud.needs.sync()
	ok(w.hud.needs.items.any(func(i): return i.key == "my_crisis"), "and its clock runs in What needs you")
	ok(press(panel, "Move troops") and w.standoffs.crisis.moved, "troops go to the border")
	w.standoffs.crisis = {}
	drop_letters()
	press(panel, "Pressure")
	ok(press(panel, "Sanctions") and float(w.standoffs.influence[0]) < 80.0, "sanctions")
	press(panel, "Talk")
	ok(not texts(panel).contains("Secrets") and press(panel, "Spy on it") and w.hud.side_mode == "intel" and w.hud.spy_target == 1, "spies are sent from Intelligence only: the card opens it at that nation")
	ok(texts(w.hud._side_rows).contains("Sources in") and texts(w.hud._side_rows).contains("Industry"), "with its sources there")
	w.hud.close_windows()
	await rise(w.max_zoom())
	w.diplomacy.declare_war(0, 1, "")
	w.world_view._signature = ""
	w.world_view._sync_panel()
	press(panel, "Peace")
	ok(texts(panel).contains("peace table"), "at war, demands become the peace table")
	clash = clear_of_each_other(boxes())
	ok(clash == "", "dossier: nothing covers anything%s" % (": " + clash if clash != "" else ""))
	# --- what needs you elsewhere
	w.towns.of(hq).by = 1
	w.towns.of(hq).held = 20.0
	ui._process(0.3)
	ok(not ui.asks[1].is_empty(), "a town that falls calls from the theatre button")
	ui.jump(1)
	ok(w.cam_dist_target < w.max_zoom() and w.world_view._fly != null, "and the button goes there")
	# --- one place for each thing, and a level that is plain to see
	w.hud.toggle_panel("diplomacy")
	ok(w.hud.side_mode == "" and w.world_view.folded, "G at the world level folds the list of nations; no second one opens")
	w.hud.toggle_panel("diplomacy")
	ok(not w.world_view.folded, "and opens it again")
	var span: Vector2 = w.world_view.span_for(w.max_zoom())
	var stood := []
	w.cam_dist_target = 90.0
	for i in range(60):
		w.cam_dist_target = minf(w.max_zoom(), w.world_view.step(w.cam_dist_target, w.cam_dist_target / 0.88))
		stood.append(w.cam_dist_target)
	for i in range(60):
		w.cam_dist_target = maxf(18.0, w.world_view.step(w.cam_dist_target, w.cam_dist_target * 0.88))
		stood.append(w.cam_dist_target)
	ok(stood.all(func(d): return not (d > 221.0 and d < 263.0) and not (d > span.x and d < span.y - 0.1)), "the wheel never stops between two levels")
	ok(stood.any(func(d): return d >= 263.0 and d <= span.x), "and does stop at the region")
	await rise(330.0)
	ok(ui.sign_.level == 1 and ui.sign_._plate.visible and w.world_view._where.text == "Region level", "a level says its name when you come to it, and over the switch")
	w.hud.needs._away.clear()
	await rise(w.max_zoom())
	w.hud.needs.sync()
	ok(w.hud.needs._rows.get_child_count() <= 1, "beside another card, What needs you shows the most urgent thing only")
	await rise(330.0)
	w.hud.toggle_clear_view()
	await rise(330.0)
	ok(not ui.theatre.order_of_battle.visible and not w.hud.needs.visible and w.hud._minimap.is_visible_in_tree(), "F7 leaves the land and the small map")
	w.hud.toggle_clear_view()
	# --- small screens
	for dims in [Vector2i(1280, 720), Vector2i(1366, 768), Vector2i(1920, 1080)]:
		root.size = dims
		await frames(4)
		for step in [90.0, 330.0, w.max_zoom()]:
			w.select_building(null)
			for u in w.units: u.selected = u in men and not u.dead
			await rise(step)
			await rise(step)
			clash = clear_of_each_other(boxes())
			ok(clash == "", "%dx%d at %d m: nothing covers anything%s" % [dims.x, dims.y, int(step), ": " + clash if clash != "" else ""])
	root.size = Vector2i(1600, 900)
	# --- politics off
	w.politics.enabled = false
	await rise(w.max_zoom())
	ok(texts(ui.state.desk).contains("switched off"), "with politics off the desk says so")
	print("ZOOM_INTERFACE PASS (%d passed)" % passed if failed == 0 else "ZOOM_INTERFACE FAIL (%d passed, %d failed)" % [passed, failed])
	quit(0 if failed == 0 else 1)

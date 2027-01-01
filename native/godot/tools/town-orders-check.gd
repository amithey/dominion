extends SceneTree
## Troops stand where they are sent, and a town falls only to an order (scripts/town_orders.gd): right clicks beside a city,
## in its streets and on its houses, Enter building, Take town, peace, a clash, a division's attack, rivals, land and saves.
## Headless: --script res://tools/town-orders-check.gd
var w: Node
var errors := 0
var passed := 0

func _initialize() -> void: call_deferred("run")

func ok(good: bool, what: String) -> void:
	print(("ok    " if good else "FAIL  ") + what)
	if good: passed += 1
	else: errors += 1

func wipe() -> void:
	w.drills.clear()
	w.divisions.clear()
	for u in w.units: u.node.queue_free()
	w.units.clear()

func squad(n: int, at: Vector3, owner: int, key := "soldier") -> Array:
	var out := []
	for i in range(n): out.append(w.spawn_unit(key, w.divisions._ground(at + Vector3((i % 6 - 3) * 2.6, 0, (i / 6) * 3.0)), owner))
	return out

func look(at: Vector3, dist := 90.0) -> void:
	w.cam_focus = Vector3(at.x, 0, at.z)
	w.cam_dist = dist
	w.cam_dist_target = dist
	w.cam_pitch = 1.0
	w.update_camera(1.0)

func click(at: Vector2, button: int) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = button
		e.pressed = down
		e.position = at
		e.global_position = at
		w._unhandled_input(e)

func pick(men: Array) -> void:
	w.select_building(null)
	for u in w.units: u.selected = men.any(func(m): return is_same(m, u))

func seconds(t: float) -> void:
	var until: float = w.game_time + t
	while w.game_time < until: await process_frame

func drop_letters() -> void:
	w.hud._letters.clear()
	if w.hud._letter_box != null:
		w.hud._letter_box.queue_free()
		w.hud._letter_box = null

func answer(label: String) -> bool:
	if w.hud._letter_box == null: return false
	for b in w.hud._letter_box.find_children("*", "Button", true, false):
		if b.text == label:
			b.pressed.emit()
			return true
	return false

## Open ground between `near` and `far` metres from the hall whose place on the screen is the ground itself.
func beside(hall: Dictionary, near: float, far: float) -> Vector3:
	for r in range(int(near), int(far), 2):
		for k in range(24):
			var p: Vector3 = hall.root.position + Vector3(cos(k * TAU / 24.0), 0, sin(k * TAU / 24.0)) * r
			if not w.open_ground(p): continue
			p.y = w.height_at(p.x, p.z)
			look(p)
			var s: Vector2 = w.camera.unproject_position(p)
			var back = w.ground_point(s)
			if back != null and back.distance_to(p) < 1.5 and w.struck_building(s) == null and w.building_under(s) != null: return p
	return Vector3.INF

func run() -> void:
	seed(4)
	set_meta("match_config", {"map": "island", "players": 3, "nation": 0, "style": "sandbox", "fog": false, "country": true})
	change_scene_to_file("res://world.tscn")
	for _i in range(40000):
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true and current_scene.get("menu") != null:
			w = current_scene
			break
	w.start_match("normal")
	if w.menu.get("_root") != null: w.menu._root.hide()
	paused = false
	preload("res://tools/test_kit.gd").quiet(w, ["levels"])
	w.ai.set_physics_process(false)   # (the rivals do nothing of their own here)
	await process_frame
	var t: RefCounted = w.towns
	var o: RefCounted = t.orders
	Engine.time_scale = 4.0
	drop_letters()
	wipe()

	print("== your own city")
	var cap: Dictionary = w.ai.hq(0)
	var spot := beside(cap, 12.0, 70.0)
	ok(spot != Vector3.INF, "there is a street beside a building, inside what used to count as the building")
	var men := squad(1, spot + Vector3(30, 0, 0), 0)
	pick(men)
	look(spot)
	click(w.camera.unproject_position(spot), MOUSE_BUTTON_RIGHT)
	drop_letters()
	ok(not men[0].has("garrison_order") and men[0].target != null, "a right click there is a march, not an order to go in")
	await seconds(25.0)
	ok(men[0].get("garrison_building") == null and men[0].node.visible and men[0].node.position.distance_to(spot) < 8.0, "he stands where he was sent (%.1f m off)" % men[0].node.position.distance_to(spot))
	look(cap.root.position)
	var roof: Vector2 = w.camera.unproject_position(w.wounds.bounds(cap).get_center())
	ok(is_same(w.struck_building(roof), cap), "the pointer on its walls is on the building")
	click(roof, MOUSE_BUTTON_RIGHT)
	ok(not men[0].has("garrison_order"), "not even a right click on the building itself sends him in")
	w.order_mode = "enter"
	click(roof, MOUSE_BUTTON_LEFT)
	ok(men[0].has("garrison_order") and w.order_mode == "", "Enter building does")
	await seconds(25.0)
	ok(is_same(men[0].get("garrison_building"), cap), "and in he goes")

	print("== a foreign city at peace")
	wipe()
	var foe: Dictionary = w.ai.hq(1)
	spot = beside(foe, 12.0, 60.0)
	men = squad(4, spot, 0)
	ok(not w.hostile(0, 1), "(peace)")
	pick(men)
	look(spot)
	click(w.camera.unproject_position(spot), MOUSE_BUTTON_RIGHT)
	ok(men.all(func(u): return u.get("enemy") == null) and w.hud._letters.all(func(l): return not str(l).contains("AUTHORIZE")), "a right click beside its houses is no attack")
	drop_letters()
	await seconds(60.0)
	ok(int(foe.owner) == 1 and t.taking(foe).is_empty() and t.blocks.held == 0, "a minute in its centre takes nothing")
	w.engagement.open(1)
	for i in range(80):
		t._siege(foe, 1.0)
		t.blocks.update(1.0)
	ok(w.hostile(0, 1) and int(foe.owner) == 1 and float(t.of(foe).held) <= 0.0 and t.blocks.held == 0, "nor does a border clash")
	w.engagement.operations.clear()
	drop_letters()
	o.request(men, foe)
	ok(not men[0].has("taking") and w.hud._letter_box != null, "Take town asks for a war first")
	ok(answer("Declare war and take it") and w.diplomacy.at_war(0, 1) and men.all(func(u): return u.get("taking", "") == t.key_of(foe)), "and then sends them")
	drop_letters()

	print("== in a war")
	var town: Dictionary = {}
	for b in t.halls(1):
		if b.key != "hq": town = b
	ok(not town.is_empty(), "it has a second town")
	wipe()
	spot = beside(town, 10.0, 24.0)
	men = squad(5, spot, 0)
	var cell: int = w.territory.cell_of(spot)
	var hold: float = w.territory.control[cell]
	for i in range(80):
		t._siege(town, 1.0)
		t.blocks.update(1.0)
		t._hold_provinces(1.0)
		if i % 4 == 0: w.territory.tick()
	ok(int(town.owner) == 1 and t.taking(town).is_empty() and t.blocks.held == 0, "troops that only stand in its centre take neither town nor block")
	ok(w.territory.owner_of[cell] == 1 and w.territory.control[cell] >= hold, "nor its land")
	ok(w.hud.notice_log.any(func(n): return str(n).contains("take nothing without an order")), "and you are told why")
	pick(men)
	look(town.root.position)
	w.hud._update_selection()
	ok(w.hud._commands["Take town"].visible, "near a foreign town the order is offered")
	w.order_mode = "take"
	click(w.camera.unproject_position(w.wounds.bounds(town).get_center()), MOUSE_BUTTON_LEFT)
	ok(men.all(func(u): return u.get("taking", "") == t.key_of(town)) and w.order_mode == "", "Take town and a click give it")
	t._siege(town, 1.0)
	ok(t.taking(town).get("by", -1) == 0, "the town begins to fall")
	var save: Dictionary = w.saves.capture()
	ok(save.units.filter(func(u): return u.orders.get("taking", "") == t.key_of(town)).size() == 5, "a save keeps the order")
	w.field_command.stop(men)
	ok(men.all(func(u): return not u.has("taking")), "Hold ends it")
	o.take(men, town)
	w.order_move(men, town.root.position + Vector3(150, 0, 0))
	ok(men.all(func(u): return not u.has("taking")), "so does marching away")
	o.take(men, town)
	for i in range(120):
		if int(town.owner) == 0: break
		await seconds(1.0)
	ok(int(town.owner) == 0, "held to the end it is yours")
	ok(men.all(func(u): return not u.has("taking")), "and the order is done")
	drop_letters()

	wipe()
	men = squad(4, beside(foe, 22.0, 60.0), 0)
	o.take(men, foe)
	var whole: float = foe.hp
	await seconds(20.0)
	ok(men.all(func(u): return u.has("taking")) and foe.hp >= whole, "troops sent to take a capital do not shoot it to pieces")

	print("== divisions and rivals")
	t.capture_town(town, 1)
	wipe()
	men = squad(5, spot, 0)
	var d: Dictionary = w.divisions.form(men, 0)
	w.divisions._carry(d, "defend", spot)
	ok(not men.any(func(u): return o.wants(u, town)), "a division told to defend beside it takes nothing")
	w.divisions._carry(d, "attack", town.root.position)
	ok(men.all(func(u): return o.wants(u, town)), "a division's attack on a town is an order to take it")
	wipe()
	var mine: Dictionary = w.ai.hq(0)
	men = squad(5, mine.root.position + Vector3(14, 0, 14), 1)
	t._siege(mine, 1.0)
	ok(t.taking(mine).is_empty(), "a rival's soldiers who happen to be in your capital take nothing either")
	w.order_move(men, mine.root.position, true)
	t._siege(mine, 1.0)
	ok(t.taking(mine).get("by", -1) == 1, "sent there, they do")
	print("TOWN_ORDERS %s: %d passed, %d failed" % ["PASS" if errors == 0 else "FAIL", passed, errors])
	quit(0 if errors == 0 else 1)

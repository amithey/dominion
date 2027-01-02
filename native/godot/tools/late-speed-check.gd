extends SceneTree
## What keeps a late match smooth (native/FOURTEEN-2027-01.md, 14) must not change what happens in it: towns keep their buildings, ruins lie
## aside, an army sets off rank after rank, and a town's fields are laid out to the end.
var passed := 0
var failed := 0
var w: Node
func _initialize() -> void: call_deferred("run")

func ok(good: bool, what: String) -> void:
	if good: passed += 1
	else: failed += 1
	print(("ok   " if good else "FAIL ") + what)

func same_towns() -> bool:
	var towns: Dictionary = w.logistics.towns_by_owner()
	for b in w.buildings:
		if b.dead or b.def.get("settlement") != null: continue
		if not is_same(w.logistics.settlement_of(b, towns), w.logistics._settlement(b, towns)): return false
	return true

func run() -> void:
	seed(7)
	set_meta("match_config", {"map": "continent", "players": 4, "nation": 0, "style": "standard", "opening": "light", "progression": true, "country": true})
	change_scene_to_file("res://world.tscn")
	for i in range(40000):
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true and current_scene.get("menu") != null:
			w = current_scene
			break
	if w.menu.get("_root") == null: w.menu.setup(w)
	w.start_match("normal"); w.menu._root.hide(); w.saves.autosave_every = 0
	preload("res://tools/test_kit.gd").quiet(w, ["levels"])
	paused = true
	w.logistics.update_supply()

	# --- whose town a building belongs to
	ok(same_towns(), "each building's town is the one the long way finds")
	ok(same_towns(), "and again when it is only remembered")
	var village = null
	for b in w.buildings:
		if b.owner == 0 and b.key == "villageCenter": village = b
	village.owner = 1
	ok(same_towns(), "a town that changes hands loses its buildings to the next")
	village.owner = 0
	ok(same_towns(), "and has them again when it comes back")
	var link: Dictionary = {}
	for e in w.logistics.edges.values():
		if e.owner == 0: link = e
	var hp: float = link.hp
	link.hp = 0.0
	w.logistics.update_supply()
	ok(same_towns(), "a cut road is noticed")
	link.hp = hp
	w.logistics.update_supply()

	# --- ruins
	var house = null
	for b in w.buildings:
		if b.owner == 0 and b.key in ["cottage", "residential"]: house = b
	var at: Vector3 = house.root.position
	var key: String = house.key
	w.destroy_building(house)
	house.root.visible = true
	w._lay_old_ruins_aside()
	ok(w.buildings.any(func(b): return is_same(b, house)), "a fresh ruin is still looked after: it burns, it falls")
	w.game_time += w.RUIN_KEPT + 1.0
	w._lay_old_ruins_aside()
	ok(not w.buildings.any(func(b): return is_same(b, house)) and is_instance_valid(house.root) and house.root.visible, "an old one leaves the list and lies where it fell")
	ok(w.clear_ruins(key, at) == 1 and w.old_ruins.is_empty(), "building there again clears it away")

	# --- fields, strip by strip
	w.fields.refresh()
	village.erase("_fields")
	var frames := 1
	while w.fields.refresh(1) and frames < 400: frames += 1
	ok(frames > 8 and frames < 400 and village.root.get_node_or_null("Fields") != null, "a village's fields are laid out over several frames and are there at the end (%d)" % frames)

	# --- an army sets off
	var army := []
	for i in 30:
		var u: Dictionary = w.spawn_unit("rifle" if w.unit_defs.has("rifle") else w.unit_defs.keys()[1], w.buildings[0].root.position + Vector3(20 + (i % 6) * 2.5, 0, 20 + i / 6 * 2.5), 0)
		army.append(u)
	paused = false
	for i in 20: await physics_frame
	var before := army.map(func(u): return int(u.get("path_serial", 0)))
	w.order_move(army, w.buildings[0].root.position + Vector3(-60, 0, 60))
	await physics_frame
	await physics_frame
	var off := 0
	for i in army.size():
		if int(army[i].get("path_serial", 0)) > before[i]: off += 1
	ok(off > 0 and off <= w.ROUTES_A_STEP * 3, "the first ranks have their routes at once (%d)" % off)
	for i in 30: await physics_frame
	off = 0
	for i in army.size():
		if int(army[i].get("path_serial", 0)) > before[i] or army[i].target == null: off += 1
	ok(off == army.size(), "and a second later everybody has one (%d of %d)" % [off, army.size()])

	print("LATE_SPEED %s: %d passed, %d failed" % ["PASS" if failed == 0 else "FAIL", passed, failed])
	quit(0 if failed == 0 else 1)

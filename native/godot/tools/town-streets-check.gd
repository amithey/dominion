extends SceneTree
## A town is one network of streets (scripts/town.gd): neighbouring districts share the street between them, both know it, and
## it goes when a district does; blocks of homes come in two plans and are turned; trees, lamps and parked cars stand along the
## streets and never on the houses' side of the kerb; a unit's route through a town keeps to the streets and still ends where it
## was sent; and none of it draws on the war's random numbers.
var errors: Array[String] = []
var passed := 0
var w: Node

func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	print(("ok   " if ok else "FAIL ") + label)
	if ok: passed += 1
	else: errors.append(label)

## How far into a block the straight walk along `route` goes (metres past the house fronts; 0 when it stays on the streets).
func trespass(from: Vector3, route: PackedVector3Array) -> float:
	var worst := 0.0
	var a := from
	for p in route:
		var n := maxi(1, ceili(a.distance_to(p)))
		for k in range(n):
			var d: Array = w.town._depth(a.lerp(p, float(k) / n))
			if not d.is_empty():
				worst = maxf(worst, float(d[0]) - w.town.PAVEMENT)
		a = p
	return worst

func run() -> void:
	seed(5)
	set_meta("match_config", {"map": "island", "players": 2, "nation": 0, "opening": "light", "style": "sandbox"})
	change_scene_to_file("res://world.tscn")
	for i in range(40000):
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true and current_scene.get("menu") != null:
			w = current_scene
			break
	w.start_match("easy"); w.menu.close(); w.saves.autosave_every = 0
	preload("res://tools/test_kit.gd").quiet(w)
	w.set_physics_process(false)
	w.ai.set_physics_process(false)
	var T: Node = w.town
	var hq: Dictionary = w.buildings.filter(func(b): return b.owner == 0 and b.key == "hq")[0]
	var mid: Vector2i = w.logistics.world_hex(hq.root.position) + Vector2i(5, -3)
	var keys := ["housing", "residential", "apartments", "cottage", "housing", "residential", "school"]
	var town: Array = []
	seed(99)
	var expected := [randi(), randi()]
	seed(99)
	for i in range(keys.size()):
		var hex: Vector2i = mid if i == 0 else mid + T.SIDES[i - 1]
		town.append(w.place_building(keys[i], w.logistics.hex_center(hex), 0, true))
	w.refresh_streets()
	check([randi(), randi()] == expected, "building a town rolls none of the war's dice")

	# ---- the network
	var agree := true
	for b in town:
		for k in range(6):
			var near = w.district_hex.get(b.hex + T.SIDES[k])
			var mine: bool = (int(b.streets) >> (T.SHARED + k)) & 1 == 1
			var theirs: bool = near != null and (int(near.get("streets", 0)) >> (T.SHARED + (k + 3) % 6)) & 1 == 1
			if mine != theirs: agree = false
	check(town.all(func(b): return T.has_ring(b)), "every block of the town has a street round it")
	check((int(town[0].streets) >> T.SHARED) & 63 == 63, "the block in the middle shares all six")
	check(agree, "both sides of a street know it")

	# ---- the blocks
	var plans := {}
	var turns := {}
	for q in range(12):
		for r in range(12):
			var at: Vector3 = w.logistics.hex_center(Vector2i(q, r))
			plans[w.Districts.second_block("housing", at)] = true
			turns[w.Districts.block_turn("housing", at)] = true
	check(plans.size() == 2 and turns.size() == 6, "blocks of homes come in two plans and lie turned six ways")
	check(w.Districts.block_turn("school", Vector3(100, 0, 40)) == 0, "a school keeps its front where it was put")

	# ---- what stands along the streets
	var trees := 0
	var on_road := 0
	for b in town:
		var street: Node = b.root.get_node_or_null("Street")
		if street == null: continue
		for node in street.find_children("*", "MultiMeshInstance3D", true, false):
			if node.visibility_range_begin > 0.0 or node.visibility_range_end != 120.0: continue
			for i in range(node.multimesh.instance_count):
				var p: Vector3 = b.root.global_position + node.multimesh.get_instance_transform(i).origin
				var d: Array = T._depth(p)
				trees += 1
				if not d.is_empty() and float(d[0]) < T.ROAD: on_road += 1
	check(trees > 40, "trees stand along the pavements and in the courtyards (%d)" % trees)
	check(on_road == 0, "and none on the carriageway (%d)" % on_road)
	T._clock = 0.0
	w.cam_focus = town[0].root.position
	for i in range(20):
		T._clock = 0.0
		T._process(0.05)
	check(T._cars.size() > 0 and T._cars.size() <= T.TRAFFIC.high, "cars drive round the blocks (%d)" % T._cars.size())

	# ---- units keep to the streets
	var centre: Vector3 = town[0].root.position
	var worst := 0.0
	var ends := true
	var reached := 0
	var begin := Time.get_ticks_usec()
	for k in range(12):
		var out := Vector3(cos(TAU * k / 12.0 + 0.2), 0, sin(TAU * k / 12.0 + 0.2)) * 42.0
		var from: Vector3 = centre + out
		var to: Vector3 = centre - out
		if not w.open_ground(from) or not w.open_ground(to): continue
		var route: PackedVector3Array = w.path_between(from, to)
		if route.is_empty(): continue
		reached += 1
		var in_block := trespass(from, route)
		if in_block > 1.2: print("     route ", k, " ", snappedf(in_block, 0.1), " ", route)
		worst = maxf(worst, in_block)
		if Vector2(route[-1].x - to.x, route[-1].z - to.z).length() > 4.0: ends = false
	var cost := (Time.get_ticks_usec() - begin) / 1000.0 / maxi(reached, 1)
	check(reached >= 6, "routes across the town are found (%d of 12)" % reached)
	check(worst < 1.2, "they keep to the streets (%.1f m past the house fronts at worst)" % worst)
	check(ends, "and end where the unit was sent")
	check(cost < 12.0, "at little cost (%.1f ms a route)" % cost)
	var aside: PackedVector3Array = T.along_streets(centre + Vector3(300, 0, 300), PackedVector3Array([centre + Vector3(320, 0, 300)]))
	check(aside.size() == 1, "a route outside a town is left alone")

	# ---- a district gone
	w.destroy_building(town[1])
	for i in range(3): await process_frame
	w.refresh_streets()
	check((int(town[0].streets) >> T.SHARED) & 1 == 0, "the street shared with a fallen block is no longer shared")
	print("TOWN_STREETS PASS (%d checks)" % passed if errors.is_empty() else "TOWN_STREETS FAIL: " + "; ".join(errors))
	quit(0 if errors.is_empty() else 1)

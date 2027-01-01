extends SceneTree
## A town in war and after it (scripts/houses.gd, town_blocks.gd, construction.gd): every block of homes is made of single
## houses; they fall one by one, the one that was hit first, and only their people lose their homes; repairs and the
## residents raise them again; new blocks go up house by house; enemy troops take a town block by block.
const Houses := preload("res://scripts/houses.gd")
const BModels := preload("res://scripts/building_models.gd")
var errors: Array[String] = []
var passed := 0
var w: Node

func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	print(("ok   " if ok else "FAIL ") + label)
	if ok: passed += 1
	else: errors.append(label)

func spawn(key: String, at: Vector3, owner: int, built := true) -> Dictionary:
	var b: Dictionary = w.place_building(key, at, owner, built)
	b.supplied = true
	return b

func hurt(b: Dictionary, share: float) -> void:
	b.hp = float(b.max_hp) * share
	w.houses.settle(b)
	for i in range(80): w.houses.step(0.1)
	w.wounds.step(0.1)

func run() -> void:
	seed(5)
	# ---- the models
	var few := []
	for key in {"cottage": 4, "residential": 10, "workerHouse": 15, "luxuryVillas": 3, "housing": 10, "apartments": 2, "villageCenter": 4}:
		for style in ["", "_med", "_asia", "_arab", "_us", "_india", "_africa"]:
			for plan in ["", "_b"]:
				var name: String = key + plan + style
				if not BModels.has_blender(name): continue
				var model := BModels.build_blender(name)
				var rows := Houses.read(model, model)
				var ids := {}
				for h in rows: ids[h.id] = true
				if rows.size() < (2 if plan == "_b" else {"cottage": 4, "residential": 10, "workerHouse": 15, "luxuryVillas": 3, "housing": 10, "apartments": 2, "villageCenter": 4}[key]) or ids.size() != rows.size(): few.append("%s %d" % [name, rows.size()])
				if style == "":                       # what the shaders read: the colours of the walls carry the same numbers
					var seen := {}
					for mi in model.find_children("*", "MeshInstance3D", true, false):
						for s in range(mi.mesh.get_surface_count()):
							var c = mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_COLOR]
							if c != null:
								for v in c: seen[roundi((1.0 - v.a) * 255.0 / 8.0)] = true
					seen.erase(0)
					if seen.size() != ids.size() or not seen.keys().all(func(i): return ids.has(i)): few.append("%s colours %s" % [name, str(seen.keys())])
				model.free()
	check(few.is_empty(), "every block of homes, in every style, names its houses, and its walls carry the same names %s" % str(few))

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
	for node in [w.effects, w.effects.debris, w.wounds, w.houses]: node.set_physics_process(false)
	w.politics.enabled = false
	w.towns.asleep = false
	w.diplomacy.declare_war(0, 1)
	var hq: Dictionary = w.buildings.filter(func(b): return b.owner == 0 and b.key == "hq")[0]
	var hex: Vector2i = w.logistics.world_hex(hq.root.position) + Vector2i(5, -3)
	var block := spawn("residential", w.logistics.hex_center(hex), 0)
	await process_frame

	# ---- falling
	var n := Houses.of(block).size()
	w.economy.recalculate()
	var homes0: float = w.economy.provided("civCap")
	check(n >= 10 and Houses.share(block) == 1.0, "a block of %d houses stands whole" % n)
	var victim: Dictionary = Houses.of(block)[4]
	w.houses.struck(block, Vector3(victim.at) + Vector3.UP * 2.0, 50.0)
	hurt(block, 0.80)
	check(block.fallen == [victim.id], "at four fifths of its strength one house is down: the one that was hit")
	check(Houses.gone(block, Vector3(victim.at) + Vector3.UP * 5.0) and not Houses.gone(block, Vector3(victim.at) + Vector3.UP * 0.4), "its upper floors are gone, its stump is not")
	check(block.root.has_node("HouseHeap%d" % victim.id), "it left a heap of rubble")
	var through := false
	for k in range(40):
		var a := TAU * k / 40.0
		var from: Vector3 = block.root.global_position + Vector3(cos(a), 0, sin(a)) * 50.0 + Vector3.UP * 4.5
		var hit: Dictionary = w.wounds.meet(block, from, Vector3(-cos(a), 0, -sin(a)))
		if not hit.is_empty() and Houses.gone(block, block.root.to_local(hit.at)): through = true
	check(not through, "shots pass through where it stood")
	hurt(block, 0.4)
	var half: int = block.fallen.size()
	check(half > 3 and half < n, "at two fifths %d of the %d are down" % [half, n])
	check(is_equal_approx(w.economy.provided("civCap"), homes0 - float(block.def.provides.civCap) * half / n), "and as many of its people have no home")
	hurt(block, 0.02)
	check(block.fallen.size() == Houses.most_of(n) and block.fallen.size() < n, "some walls stand until the block is destroyed (%d of %d down)" % [block.fallen.size(), n])

	# ---- a saved game
	var saved: Array = w.houses.state(block)
	var kept := spawn("residential", w.logistics.hex_center(hex + Vector2i(2, 0)), 0)
	kept.hp = float(kept.max_hp) * 0.02
	w.houses.restore(kept, saved)
	check(kept.fallen == saved, "a save keeps which houses are down")
	w.houses.restore(kept, [999, "x", 3, 3])
	check(kept.fallen.size() <= Houses.most_of(n), "and a damaged one breaks nothing")

	# ---- mending
	block.last_hit = -100.0
	hurt(block, 0.30)
	var again: int = block.fallen.size()
	check(again < Houses.most_of(n), "repairs raise the last to fall first")
	hurt(block, 0.33)
	var up: int = block.fallen[-1]
	check(block._cuts[up] < 0.0 or Houses.threshold(block.fallen.size(), n) > 0.32, "the next one is rising inside its scaffolding")
	block.supplied = true
	block.fire = 0.0
	w.game_time = 500.0
	var hp0: float = block.hp
	w.houses._residents(20.0)
	check(block.hp > hp0, "in peace the residents mend their block")
	block.last_hit = w.game_time - 5.0
	hp0 = block.hp
	w.houses._residents(20.0)
	check(block.hp == hp0, "but not under fire")
	hurt(block, 1.0)
	check(block.fallen.is_empty() and Houses.share(block) == 1.0 and block._cuts.count(0.0) == Houses.COUNT, "a mended block is whole again")
	await process_frame
	check(not block.root.get_children().any(func(c): return str(c.name).begins_with("HouseHeap")) and block.get("_house_kits", {}).is_empty(), "with neither rubble nor scaffolding left")
	hurt(block, 0.5)
	w.destroy_building(block)
	for i in range(60): w.wounds.step(0.1); w.houses.step(0.1)
	check(block.dead and block.has("_ruin"), "a destroyed block comes down whole")

	# ---- building
	var site := spawn("housing", w.logistics.hex_center(hex + Vector2i(0, 2)), 0, false)
	var s: Dictionary = w.construction.site_of(site)
	var orders := []
	for p in [0.12, 0.5, 0.9]:
		w.construction._level(s, p)
		var m: ShaderMaterial = s.mats.values()[0]
		var cuts: PackedFloat32Array = m.get_shader_parameter("house_cut")
		orders.append([s.turns.filter(func(h): return cuts[h.id] > 9999.0).size(), s.turns.filter(func(h): return cuts[h.id] < -9999.0).size()])
	check(orders[0][0] == 0 and orders[0][1] > orders[0][0] and orders[1][0] >= 3 and orders[1][1] >= 3 and orders[2][1] == 0, "a new block goes up house by house: raised and not begun at 12, 50 and 90%%: %s" % str(orders))
	w.construction.finish(site)
	site.built = true

	# ---- taking a town block by block
	var T: RefCounted = w.towns
	var foe: Dictionary = w.buildings.filter(func(b): return b.owner == 1 and b.key == "hq")[0]
	for u in w.units:
		if not u.dead and u.owner == 1: w.kill(u)
	var home: Vector2i = w.logistics.world_hex(foe.root.position)
	var blocks := []
	for d in [Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2), Vector2i(2, -2), Vector2i(-2, 2)]:
		if w.district_hex.has(home + d): blocks.append(w.district_hex[home + d])
		elif w.open_ground(w.logistics.hex_center(home + d)): blocks.append(spawn("residential", w.logistics.hex_center(home + d), 1))
	blocks = blocks.filter(T.blocks.is_block)
	check(blocks.size() >= 2, "the enemy's town has blocks (%d)" % blocks.size())
	var mine: Dictionary = blocks[0]
	T.of(foe)
	var man: Dictionary = w.spawn_unit("soldier", mine.root.position + Vector3(9, 0, 0), 0)
	T.blocks.update(4.0)
	check(not mine.has("holding"), "troops that only stand beside a block take nothing")
	T.orders.mark([man], foe)
	T.blocks.update(4.0)
	check(T.holder_of(mine) < 0 and mine.has("holding"), "ordered to take the town, troops beside a block begin to take it")
	T.blocks.update(4.0)
	T.blocks.update(4.0)
	check(T.holder_of(mine) == 0 and mine.owner == 1, "alone for ten seconds they hold it; the town is still the enemy's")
	check(T.output(mine) == 0.0, "it works for nobody")
	check(mine.root.has_node("BlockHeld") and mine.root.has_node("BlockHeld/Sheets"), "their flag is on it and white sheets hang from its windows")
	check(T.blocks.pace(foe, 0) > 1.0 and T.blocks.pace(foe, 1) == 1.0, "and the hall will fall sooner")
	var data: Dictionary = T.blocks.capture()
	T.blocks.release(mine)
	T.blocks.restore(data)
	check(T.holder_of(mine) == 0, "a save keeps it")
	var guard: Dictionary = w.spawn_unit("soldier", mine.root.position - Vector3(9, 0, 0), 1)
	for i in range(5): T.blocks.update(4.0)
	check(T.holder_of(mine) == 0, "while both are in its streets nothing changes")
	w.kill(man)
	for i in range(4): T.blocks.update(4.0)
	check(T.holder_of(mine) < 0 and not mine.root.has_node("BlockHeld"), "its own troops win it back")
	w.kill(guard)
	T.blocks.take(mine, 0)
	T.capture_town(foe, 0)
	check(mine.owner == 0 and T.holder_of(mine) < 0, "when the hall falls the blocks go with it")
	print("TOWN_WAR %s: %d passed, %d failed" % ["PASS" if errors.is_empty() else "FAIL", passed, errors.size()])
	quit(0 if errors.is_empty() else 1)

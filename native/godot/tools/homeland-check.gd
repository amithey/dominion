extends SceneTree
## The country a nation starts with (homeland.gd), on several maps:
## - every nation has a capital, a city and villages under their own names, apart from each other and off the deposits;
## - every town is joined to its capital by road and every quarter is supplied; no soldier stands inside a quarter;
## - nations with unequal land start with countries of a like size;
## - the purse, the larder and the first eras are no easier than a colony's; a save brings all of it back;
## - the usual start is one small city: one hall a nation, every quarter beside it, alike for all, and no easier a start;
## - "from scratch" and the modes start as before, and what is founded later gets a real name too.
##   godot --headless --path . --script res://tools/homeland-check.gd
var errors: Array[String] = []
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	print("ok " if ok else "FAIL ", label)
	if not ok: errors.append(label)
func boot(config: Dictionary) -> Node:
	set_meta("match_config", config)
	change_scene_to_file("res://world.tscn")
	for i in range(4000):
		await process_frame
		if current_scene != null and current_scene.get("menu") != null and current_scene.get("nav_ready") == true:
			var w: Node = current_scene
			if w.menu.get("_root") == null: w.menu.setup(w)
			w.start_match("normal")
			w.menu._root.hide()
			preload("res://tools/test_kit.gd").quiet(w, ["levels"])
			return w
	return null

func config(map: String, players: int, nation: int, more := {}) -> Dictionary:
	var out := {"map": map, "players": players, "nation": nation, "style": "standard", "opening": "light", "progression": true, "country": true}
	out.merge(more, true)
	return out

func survey(w: Node, label: String) -> void:
	var halls: Array = w.towns.halls()
	var sizes := []
	var names := {}
	var close := 0
	var bare := []
	for o in range(w.map.nations.size()):
		var own: Array = halls.filter(func(b): return b.owner == o)
		var count := func(key: String) -> int: return own.filter(func(b): return b.key == key).size()
		if count.call("hq") != 1 or count.call("cityCenter") + count.call("villageCenter") < 2: bare.append(w.map.nations[o].name)
		sizes.append(w.buildings.filter(func(b): return b.owner == o).size())
		var places: Dictionary = w.homeland.Gazetteer.PLACES[w.map.nations[o].id]
		var real: Array = (places.cities + places.villages).map(func(p): return str(p[0]))
		for b in own:
			var name: String = w.towns.name_of(b)
			names[name] = int(names.get(name, 0)) + 1
			if not name in real: bare.append(name)
	for a in halls:
		for b in halls:
			if a.root.get_instance_id() < b.root.get_instance_id() and Vector2(a.root.position.x - b.root.position.x, a.root.position.z - b.root.position.z).length() < 70.0: close += 1
	check(bare.is_empty(), "%s: every nation has a capital and two towns or more, all with real names %s" % [label, bare])
	check(names.values().max() == 1, "%s: no two towns share a name" % label)
	check(close == 0, "%s: halls stand 70 m apart (%d do not)" % [label, close])
	check(float(sizes.max()) <= float(sizes.min()) * 1.75 + 2.0, "%s: countries of a like size %s" % [label, sizes])
	w.logistics.update_supply()
	check(w.buildings.all(func(b): return b.get("supplied", true)), "%s: every quarter is linked to its capital" % label)
	w.homefront._update_power_and_casualties(0.5)
	check(not w.buildings.any(func(b): return b.get("blackout", false)), "%s: the old country has its own power" % label)
	w.homefront.power_supply.clear()   # (a colony has the same municipal power: the era goals below are read as at the start)
	check(w.buildings.all(func(b): return w.deposit_near(b.root.position, 6.0) == null), "%s: no quarter covers a deposit" % label)
	var inside := 0
	for u in w.units:
		var b = w.district_hex.get(w.logistics.world_hex(u.node.position))
		if b != null and b.get("inherited", false) and not b.key in ["hq"] and not u.get("fly", false) and Vector2(u.node.position.x - b.root.position.x, u.node.position.z - b.root.position.z).length() < 6.0: inside += 1
	check(inside == 0, "%s: no unit starts inside a quarter (%d do)" % [label, inside])

## The start with one city.
func one_city(w: Node, label: String) -> void:
	var sizes := []
	var halls := []
	var apart := 0
	for o in range(w.map.nations.size()):
		var own: Array = w.buildings.filter(func(b): return b.owner == o)
		sizes.append(own.size())
		halls.append(w.towns.halls(o).size())
		# One block: every quarter touches the city, hex by hex, and none lies more than two hexes from its hall.
		var hexes: Array = own.map(func(b): return w.logistics.world_hex(b.root.position))
		var home: Vector2i = hexes[own.find_custom(func(b): return b.key == "hq")]
		var joined := [home]
		for h in joined:   # (grows as it is walked)
			for d in w.logistics.DIRECTIONS:
				if h + d in hexes and not h + d in joined: joined.append(h + d)
		if joined.size() != hexes.size() or hexes.any(func(h): return w.logistics.hex_distance(home, h) > 2): apart += 1
	check(halls.all(func(n): return n == 1), "%s: every nation has one city and no other town %s" % [label, halls])
	check(sizes.min() == 4 and sizes.max() == 4, "%s: a hall, two rows of homes and a farm for everyone %s" % [label, sizes])
	check(apart == 0, "%s: each city is one block (%d are not)" % [label, apart])
	w.logistics.update_supply()
	check(w.buildings.all(func(b): return b.get("supplied", true)), "%s: every quarter is linked to its hall" % label)
	check(w.buildings.all(func(b): return w.deposit_near(b.root.position, 6.0) == null), "%s: no quarter covers a deposit" % label)
	for i in range(3): w.economy.tick()
	print("   money %.2f food %.2f people %d of %d happiness %d" % [w.economy.rates.money, w.economy.rates.food, w.economy.civilians, w.economy.civ_cap, w.economy.happiness])
	check(w.economy.rates.money > 0.3 and w.economy.rates.money < 4.5, "%s: a small city's purse ($%.1f a second)" % [label, w.economy.rates.money])
	check(w.economy.rates.food > -0.5, "%s: it feeds itself (%.1f a second)" % [label, w.economy.rates.food])
	check(w.regions.rate() == 0.0, "%s: nothing goes to regions it does not have" % label)
	w.homefront._update_power_and_casualties(0.5)
	check(not w.buildings.any(func(b): return b.get("blackout", false)), "%s: the lights are on" % label)
	# The way on is open: the first buildings can be paid for and have ground to stand on.
	for key in ["barracks", "market", "farm", "cottage"]:
		var cost: Dictionary = w.building_defs[key].cost
		check(cost.keys().all(func(k): return float(w.economy.res.get(k, 0.0)) >= float(cost[k])) and preload("res://scripts/progression.gd").building_blocked(w, 0, key) == "", "%s: a %s can be paid for at once" % [label, key])
	var hall: Vector2i = w.logistics.world_hex(w.towns.halls(0)[0].root.position)
	var free := 0
	for q in range(-4, 5):
		for r in range(-4, 5):
			if w.site_problem("cottage", w.logistics.hex_center(hall + Vector2i(q, r)), 0) == "": free += 1
	check(free >= 8, "%s: there is ground of its own to grow on (%d hexes)" % [label, free])
	w.homefront.power_supply.clear()
	for era in [1, 2, 3]:
		var met: Array = w.research.era_requirements(era).filter(func(r): return r[1] >= r[2])
		check(met.is_empty(), "%s: the start meets no goal of era %d %s" % [label, era, met])

func cities() -> void:
	var w: Node
	for m in [["island", 4, 0], ["atolls", 4, 8], ["europe", 6, 25]]:
		w = await boot(config(m[0], m[1], m[2], {"start": "city"}))
		one_city(w, "one city, " + m[0])
	check(w.match_config.get("start") == "city" and not w.match_config.has("country"), "the match remembers how it began")
	check(w.menu.setup_options.start == "city", "and the next campaign offers the same")
	var n: int = w.buildings.size()
	w.saves.restore(JSON.parse_string(JSON.stringify(w.saves.capture())))
	for i in range(3): await process_frame
	check(w.buildings.size() == n and w.buildings.all(func(b): return b.get("inherited", false)), "a save brings the city back")
	var Setup = w.MatchSetup
	check(Setup.normalize({"country": true}).get("country") == true, "a save from before keeps its whole country")
	check(not Setup.normalize({"start": "city", "style": "defence"}).has("start"), "the defence mode has no city to found")
	check(Setup.normalize({"start": "scratch", "country": true}) == Setup.normalize({}), "from scratch wins over an old choice")

func run() -> void:
	var w: Node
	await cities()
	if OS.get_environment("ONLY") == "city":
		print("HOMELAND CHECK ", "OK" if errors.is_empty() else "FAILED: %s" % [errors])
		quit(0 if errors.is_empty() else 1)
		return
	for m in [["island", 4, 0], ["small", 4, 11], ["atolls", 4, 8], ["europe", 6, 25]]:
		if OS.get_environment("QUICK") != "": break
		w = await boot(config(m[0], m[1], m[2]))
		survey(w, m[0])
	w = await boot(config("continent", 4, 5))
	survey(w, "continent")
	for i in range(3): w.economy.tick()
	var eco: Node = w.economy
	check(eco.civilians > 300.0 and eco.civilians < eco.civ_cap, "people live in it (%d of %d)" % [eco.civilians, eco.civ_cap])
	check(eco.rates.money > 1.0 and eco.rates.money < 4.5, "the purse is a young government's ($%.1f a second after $%.1f of running costs)" % [eco.rates.money, eco.running])
	check(eco.rates.food > -1.5, "the farms feed it (%.1f a second)" % eco.rates.food)
	check(eco.happiness < 80.0, "its people take their homes for granted (happiness %d)" % eco.happiness)
	for era in [1, 2, 3]:
		var met: Array = w.research.era_requirements(era).filter(func(r): return r[1] >= r[2])
		check(met.is_empty(), "the start meets no goal of era %d %s" % [era, met])
	# Later towns.
	var town: Dictionary = {}
	for h in w.homeland._lands({0: w.towns.halls(0).filter(func(b): return b.key == "hq")[0]})[0]:
		var at: Vector3 = w.logistics.hex_center(h)
		if w.site_problem("villageCenter", at, 0) == "":
			town = w.place_building("villageCenter", at, 0, true)
			break
	check(not town.is_empty(), "there is room for another village")
	if not town.is_empty():
		var pool: Array = w.homeland.Gazetteer.PLACES.india.villages.map(func(p): return str(p[0]))
		check(w.towns.name_of(town) in pool, "a village founded later has a real name (%s)" % w.towns.name_of(town))
	# A save.
	var before := {"n": w.buildings.size(), "old": w.buildings.filter(func(b): return b.get("inherited", false)).size(), "cap": eco.civ_cap, "goals": str(w.research.era_requirements(2)),
		"names": w.towns.halls().map(func(b): return w.towns.name_of(b)), "edges": w.logistics.edges.size()}
	w.logistics.update_supply()
	eco.recalculate()
	before.cap = eco.civ_cap
	var data: Dictionary = JSON.parse_string(JSON.stringify(w.saves.capture()))
	w.saves.restore(data)
	for i in range(3): await process_frame
	w.logistics.update_supply()
	w.economy.recalculate()
	check(w.buildings.size() == before.n and w.buildings.filter(func(b): return b.get("inherited", false)).size() == before.old, "a save keeps what was inherited")
	check(is_equal_approx(w.economy.civ_cap, before.cap), "and its homes (%d, %d)" % [w.economy.civ_cap, before.cap])
	check(str(w.research.era_requirements(2)) == before.goals, "and the goals of the eras")
	check(w.towns.halls().map(func(b): return w.towns.name_of(b)) == before.names and w.logistics.edges.size() == before.edges, "and its names and roads")
	# As before.
	w = await boot(config("continent", 4, 5, {"country": false}))
	check(w.buildings.size() <= 10 and w.homeland.began.is_empty(), "from scratch: one town hall and its first quarters")
	check(w.towns.name_of(w.towns.halls(0)[0]) == "New Delhi", "its capital has its real name")
	check(not w.MatchSetup.normalize({"country": true, "style": "defence"}).has("country"), "the defence mode has no country to run")
	print("HOMELAND CHECK ", "OK" if errors.is_empty() else "FAILED: %s" % [errors])
	quit(0 if errors.is_empty() else 1)

extends SceneTree
## Electricity (power_grid.gd): a country that begins with a grid, a new town without one, lines cut and mended, shortage,
## fuel by nation, solar by night, what a dark city loses, the rivals, old and new saves.
##   godot --headless --path . --script res://tools/electricity-check.gd
var w: Node
var g: Node
var failed := 0

func _initialize() -> void: run.call_deferred()

func ok(yes: bool, what: String) -> void:
	if not yes: failed += 1
	print("ok   " if yes else "FAIL ", what)

func boot(more := {}) -> void:
	var c := {"map": "continent", "players": 3, "nation": 0, "style": "standard", "opening": "light", "progression": true, "fog": false}
	c.merge(more, true)
	set_meta("match_config", c)
	change_scene_to_file("res://world.tscn")
	await process_frame
	for i in range(8000):
		await process_frame
		if current_scene != null and current_scene.get("menu") != null and current_scene.get("nav_ready") == true: break
	w = current_scene
	if w.menu.get("_root") == null: w.menu.setup(w)
	w.start_match("normal")
	w.menu._root.hide()
	preload("res://tools/test_kit.gd").quiet(w, ["levels"])
	w.set_physics_process(false)
	w.ai.set_physics_process(false)
	w.logistics.set_physics_process(false)
	w.economy.set_process(false)
	g = w.power_grid

func count() -> void:
	w.logistics.update_supply()
	w.homefront._update_power_and_casualties(0.5)

func hq(o: int) -> Dictionary: return w.buildings.filter(func(b): return b.owner == o and b.key == "hq")[0]

## The nearest hex to `from`, `least` links away or more, where `key` may stand.
func place(key: String, from: Vector3, least: int, owner := 0) -> Dictionary:
	var c: Vector2i = w.logistics.world_hex(from)
	for ring in range(least, least + 8):
		for q in range(-ring, ring + 1):
			for r in range(-ring, ring + 1):
				var h := c + Vector2i(q, r)
				if w.logistics.hex_distance(c, h) != ring or w.district_hex.has(h): continue
				var at: Vector3 = w.logistics.hex_center(h)
				if g.ground(h) != 1 or w.deposit_near(at, 14.0) != null: continue
				if w.logistics.DIRECTIONS.any(func(d): return g.ground(h + d) < 1): continue
				return w.place_building(key, at, owner, true)
	return {}

func run() -> void:
	seed(5)
	await boot({"country": true})
	# ---- a country that stands has a grid
	count()
	var halls: Array = w.towns.halls(0)
	ok(halls.size() >= 3 and g.nets[0].size() == 1, "the towns of a standing country hang on one grid (%d towns, %d lines)" % [halls.size(), g.lines.size()])
	ok(not w.buildings.any(func(b): return b.get("blackout", false)), "and nobody is in the dark")
	for e in g.lines.values():
		if e.owner == 0: e.hp = 0.0
	g._version += 1
	w.economy.tick()
	var before: float = w.economy.rates.money
	var mood: float = w.economy.happiness
	count()
	w.economy.tick()
	w.economy.tick()
	var city: Dictionary = halls.filter(func(b): return b.key == "cityCenter")[0]
	var village: Dictionary = halls.filter(func(b): return b.key == "villageCenter")[0]
	ok(g.state(hq(0)) == "on", "every line cut: the capital keeps its old station")
	ok(float(city.power) == 0.0 and g.state(city) in ["site", "dark"] or g.state(city) == "site", "a city beyond it: %s" % g.state(city))
	w.game_time += g.GRACE + 1.0
	count()
	w.economy.tick()
	w.economy.tick()
	ok(g.state(city) == "dark" and float(city.power) == 0.0 and city.blackout, "goes dark and stands still")
	ok(float(village.power) == g.BY_LAMPLIGHT, "a village goes on at half")
	ok(w.economy.rates.money < before, "less tax comes in: %.2f, was %.2f" % [w.economy.rates.money, before])
	ok(w.economy.happiness < mood, "and people are unhappy: %d, was %d" % [w.economy.happiness, mood])
	ok(w.economy.dark_unrest() > 0.0, "(%d for homes without electricity)" % w.economy.dark_unrest())
	var factory: Dictionary = place("tankFactory", city.root.position, 1)
	count()
	ok(float(factory.power) == 0.0, "its factories stop")
	factory.queue.append("tank")
	factory.queue_prog = 0.0
	w.update_training(1.0)
	ok(float(factory.queue_prog) == 0.0, "no tank is built in the dark")
	# ---- what needs you, and one press
	var needs: Array = w.hud.needs.wants()
	ok(needs.any(func(n): return n.key == "power"), "the list of what needs you says so")
	w.economy.res.money = 5000.0
	w.economy.res.iron = 300.0
	var offer: Dictionary = g.offer(city)
	ok(offer.route.size() > 1 and offer.cost.money < 5.0 * offer.route.size(), "mending costs half: $%d for %d links" % [offer.cost.money, offer.route.size() - 1])
	root.size = Vector2i(1600, 900)
	w.world_view.go_to(1)
	w.cam_dist = w.cam_dist_target
	w.select_building(city)
	for i in 40: await process_frame
	w.hud.zoom_ui._process(0.3)
	ok(w.hud.zoom_ui.theatre.place.visible and w.hud.zoom_ui.theatre.place.find_children("*", "Button", true, false).any(func(n): return n.text.begins_with("Power line · $") and not n.disabled), "the card of the town at the Region level sells the line")
	w.select_building(null)
	w.world_view.go_to(0)
	var said: String = g.connect_town(city)
	count()
	ok(g.state(city) == "on" and float(factory.power) == 1.0, "the line is mended and the lights come on: %s" % said)
	w.update_training(1.0)
	ok(float(factory.queue_prog) > 0.0, "the factory works again")
	# ---- shells
	var target: Dictionary = {}
	for e in g.lines.values():
		if e.owner == 0 and e.hp > 0.0 and g._pylon_in(e.a): target = e
	ok(not target.is_empty(), "pylons stand between the towns")
	w.logistics.damage_at(g.foot(target.a), 9.0, 120.0, true)
	ok(target.hp <= 0.0, "a shell beside a pylon brings it down")
	# ---- saved and loaded
	var kept: Array = JSON.parse_string(JSON.stringify(g.capture()))
	var broken: int = g.lines.values().filter(func(e): return e.hp <= 0.0).size()
	g.restore(kept)
	ok(g.lines.size() == kept.size() and g.lines.values().filter(func(e): return e.hp <= 0.0).size() == broken, "lines are saved, the fallen ones too (%d of %d)" % [broken, kept.size()])
	g.restore(null)
	count()
	ok(g.nets[0].size() == 1, "a game saved before there were lines has its towns joined")
	# ---- shortage
	for i in range(14): place("apartments", hq(0).root.position, 2)
	count()
	var net: Dictionary = g.nets[0][0]
	ok(net.share < 1.0 and not net.dark, "the capital's old station is not enough for a growing country: %d of %d MW" % [net.supply, net.demand])
	var homes: Dictionary = w.buildings.filter(func(b): return b.owner == 0 and b.key == "apartments" and not b.get("inherited", false))[0]
	ok(float(homes.power) < 1.0 and float(homes.power) >= 0.35, "districts take turns: %d%%" % roundi(homes.power * 100.0))
	ok(float(hq(0).power) == 1.0 or net.share < 0.62, "the government keeps its light")
	# ---- the same country, in every nation's own way
	var was: float = net.supply
	var plant: Dictionary = place("powerPlant", village.root.position, 1)
	count()
	net = g.nets[0][0]
	ok(absf(net.supply - was - 140.0) < 1.0, "a power station in a village feeds the whole grid: +%d MW" % (net.supply - was))
	ok(g.fuel(w, 0) == "gas", "an American one burns gas")
	w.economy.res.gas = 200.0
	w.economy.tick()
	ok(w.economy.ledger.get("gas", []).any(func(r): return r[0] == "Your power stations burn it"), "from the store")
	w.economy.res.gas = 0.0
	w.economy.tick()
	ok(w.economy.ledger.get("money", []).any(func(r): return "bought for your power stations" in r[0]) and not g.dry_tanks, "or bought, when the store is empty")
	w.economy.res.money = -50.0
	w.economy.tick()
	count()
	ok(g.dry_tanks and float(plant.mw) == 0.0, "and with no money either it stands still")
	w.economy.res.money = 9000.0
	w.economy.res.gas = 200.0
	w.economy.tick()
	w.map.nations[0].id = "ethiopia"
	ok(g.fuel(w, 0) == "hydro" and g.output("powerPlant", 0) <= 120.0 and not preload("res://scripts/national_variants.gd").builds(w, 0, "nuclearReactor"), "Ethiopia's run on water, and it has no reactor")
	w.game_time = 720.0 * 1.5
	ok(is_equal_approx(g.output("powerPlant", 0), 90.0), "with less in the dry summer")
	w.map.nations[0].id = "usa"
	var D := preload("res://scripts/daylight.gd")
	w.night_enabled = true
	w.game_time = D.seconds(D.MIDNIGHT)
	var night: float = g.output("solarFarm", 0)
	w.game_time = D.seconds(D.MIDNIGHT + 90.0)
	ok(night < g.output("solarFarm", 0), "the sun does not shine at night: %d and %d MW" % [night, g.output("solarFarm", 0)])
	var ids: Array = preload("res://scripts/homeland.gd").Gazetteer.PLACES.keys()
	ok(ids.all(func(id): return g.FUEL.has(id)), "every nation has its fuel: missing %s" % [ids.filter(func(id): return not g.FUEL.has(id))])
	# ---- rivals
	var foe: Dictionary = w.ai.nations[0]
	for e in g.lines.values():
		if e.owner == foe.id: e.hp = 0.0
	w.game_time += 200.0
	count()
	var dark: int = w.towns.halls(foe.id).filter(func(h): return g.state(h) == "dark").size()
	ok(dark > 0 and g.income_mult(foe.id) < 1.0, "a rival's towns go dark as yours do (%d), and it earns %d%%" % [dark, roundi(g.income_mult(foe.id) * 100.0)])
	foe.money = 9000.0
	for i in range(60):
		w.game_time += 31.0
		if g.connect_isolated(foe.id): count()
	ok(not w.towns.halls(foe.id).any(func(h): return g.state(h) == "dark"), "it mends its lines")
	for i in range(14): place("apartments", hq(foe.id).root.position, 2, foe.id)
	foe.tech = 4.0
	w.research.era = 3
	count()
	ok(g.wanted(foe.id) in ["powerPlant", "nuclearReactor", "solarFarm"] and w.ai.pick_building(foe) == g.wanted(foe.id), "and builds a power station when it runs short: %s" % g.wanted(foe.id))
	# ---- a town that changes hands
	g.changed_hands(w.logistics.world_hex(city.root.position), 3, 0, foe.id)
	ok(g.lines.values().any(func(e): return e.owner == foe.id and w.logistics.hex_distance(e.a, w.logistics.world_hex(city.root.position)) <= 3), "the lines of a town go with it")
	# ---- a nation that begins with a town hall
	await boot({"country": false})
	w.economy.res.money = 5000.0
	w.economy.res.iron = 500.0
	w.game_time = 300.0
	var new_town: Dictionary = place("villageCenter", hq(0).root.position, 6)
	count()
	ok(g.state(new_town) == "site" and float(new_town.power) == 1.0, "a new village lives on the builders' generators")
	w.game_time += g.GRACE + 1.0
	count()
	ok(g.state(new_town) == "dark", "and is dark when they leave")
	ok(g.connect_town(new_town).begins_with("Power line built"), "one press builds the line")
	count()
	ok(g.state(new_town) == "on", "and it has light")
	g.redraw()
	ok(g._pylons.multimesh.visible_instance_count > 0 and g._wires.multimesh.visible_instance_count > 0, "%d pylons, %d spans" % [g._pylons.multimesh.visible_instance_count, g._wires.multimesh.visible_instance_count])
	print("ELECTRICITY ", "PASS" if failed == 0 else "FAIL (%d)" % failed)
	quit(0 if failed == 0 else 1)

extends SceneTree
## Rival nations grow as states: over fifteen minutes of a standard match each
## founds new villages and cities (not a capital with one village), keeps
## building, and never stalls on a building it has no room for.
var errors: Array[String] = []
var passed := 0
var w: Node
const DT := 0.5
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	print(("ok   " if ok else "FAIL ") + label)
	if ok: passed += 1
	else: errors.append(label)

func settlements(owner: int) -> Dictionary:
	var out := {"hq": 0, "cityCenter": 0, "villageCenter": 0}
	for b in w.buildings:
		if b.owner == owner and not b.dead and b.key in out:
			out[b.key] += 1
	return out

## Restocking at the market must not eat the money a nation saves for its next building (it once did: every resource
## bought every ten seconds, and a nation that wanted a shipyard or a helipad never built anything again).
func saving_check() -> void:
	var trading: Array = w.ai.nations.filter(func(x): return w.buildings.any(func(b): return b.owner == x.id and b.key == "market" and b.built and not b.dead and b.get("supplied", true)))
	var n: Dictionary = w.ai.nations[0] if trading.is_empty() else trading[0]
	if trading.is_empty():   # no rival has a working market this time: give one to the first
		var market: Dictionary = w.place_building("market", w.ai.find_spot(n, w.ai.hq(n.id), "market"), n.id, true)
		market.supplied = true
	n.planned_building = "helipad"
	var price: float = w.ai.saving_for(n)
	for level in [50.0, 10.0]:
		var stock := {}
		for resource in w.market.cfg.price: stock[resource] = level
		w.market.ai_stock[str(n.id)] = stock
		n.money = price - 50.0
		w.market.trade_ai()
		if level > w.market.RIVAL_BARE: check(n.money >= price - 50.0, "%s keeps its savings for a helipad while its stocks are only low (%d of %d)" % [n.name, int(n.money), int(price)])
		else: check(n.money < price - 50.0, "%s still buys what it has almost run out of" % n.name)
	n.erase("planned_building")

func run() -> void:
	var map: String = OS.get_environment("EXPANSION_MAP") if OS.get_environment("EXPANSION_MAP") != "" else "island"
	set_meta("match_config", {"map": map, "players": 4, "nation": 0, "style": "standard"})
	change_scene_to_file("res://world.tscn")
	for i in range(40000):
		await process_frame
		if current_scene != null and current_scene.get("menu") != null and current_scene.get("nav_ready") == true:
			w = current_scene
			break
	if w.menu.get("_root") == null: w.menu.setup(w)
	w.start_match("easy")
	w.menu._root.hide()
	for i in range(5): await physics_frame
	w.set_physics_process(false)
	w.effects.set_physics_process(false)
	w.ai.set_physics_process(false)
	var start := {}
	for n in w.ai.nations: start[n.id] = w.buildings.filter(func(b): return b.owner == n.id and not b.dead).size()
	var minutes := 15
	var seen := {}       # nation -> [buildings ever placed, when the last one was]
	var longest := {}    # nation -> its longest time without starting a building, in seconds
	var clock := 0.0
	for n in w.ai.nations:
		seen[n.id] = [int(start[n.id]), 0.0]
		longest[n.id] = 0.0
	for m in range(minutes):
		var t := 0.0
		while t < 60.0:
			w.game_time += DT
			w.ai._physics_process(DT)
			for node in [w.economy, w.research, w.territory, w.diplomacy, w.market]:
				node._process(DT)
			t += DT
			clock += DT
			for n in w.ai.nations:
				var owned: int = w.buildings.filter(func(b): return b.owner == n.id and not b.dead).size()
				if owned > int(seen[n.id][0]): seen[n.id][1] = clock
				seen[n.id][0] = owned
				longest[n.id] = maxf(longest[n.id], clock - float(seen[n.id][1]))
		var line := PackedStringArray()
		for n in w.ai.nations:
			var s := settlements(n.id)
			line.append("%s %d+%d+%d/%d" % [n.name.split(" ")[0], s.hq, s.cityCenter, s.villageCenter, w.buildings.filter(func(b): return b.owner == n.id and not b.dead).size()])
		print("minute %2d  %s" % [m + 1, "   ".join(line)])
	for n in w.ai.nations:
		var s := settlements(n.id)
		var towns: int = s.cityCenter + s.villageCenter
		var total: int = w.buildings.filter(func(b): return b.owner == n.id and not b.dead).size()
		# It founds a town for every seven buildings or so (ai.pick_building); the newest may still be to come.
		check(towns >= maxi(2, (total + 2) / 7 - 1) and s.cityCenter >= 1, "%s founds new towns in %d minutes: %d cities and %d villages besides its capital" % [n.name, minutes, s.cityCenter, s.villageCenter])
		var developed := false
		for district in w.buildings:
			if district.owner != n.id or district.dead or not district.built or district.def.get("settlement") != null: continue
			var town = w.logistics.settlement_of(district)
			if town != null and town.key != "hq":
				developed = true
				break
		check(developed, "%s completes districts belonging to a town beyond the capital" % n.name)
		check(total >= int(start[n.id]) + 17, "%s keeps building (%d -> %d buildings)" % [n.name, int(start[n.id]), total])
		check(longest[n.id] <= 240.0, "%s never stalls: its longest time without a new building was %d s" % [n.name, int(longest[n.id])])
	saving_check()
	# Their towns are laid out in order, each nation in its own style (city_planner.gd).
	var Planner = load("res://scripts/city_planner.gd")
	var orders := {}
	for n in w.ai.nations:
		var o: Dictionary = Planner.order_of(w, n.id)
		orders[n.id] = o
		print("  %s (%s): %d districts, %d%% in their zone, %.2f rows off the avenue, %d%% on even rows" % [n.name, Planner.style_of(w, n.id), o.districts, roundi(o.zoned * 100), o.off_axis, roundi(o.rows * 100)])
		check(o.zoned >= 0.6, "%s builds by zones: %d%% of its districts in their ring (civic heart, homes, industry, farms, army)" % [n.name, roundi(o.zoned * 100)])
	var axial: Array = w.ai.nations.filter(func(n): return Planner.style_of(w, n.id) == "axial")
	var other: Array = w.ai.nations.filter(func(n): return Planner.style_of(w, n.id) in ["compact", "organic"])
	if not axial.is_empty() and not other.is_empty():
		check(orders[axial[0].id].off_axis < orders[other[0].id].off_axis, "%s draws its towns out along an avenue (%.2f off it) more than %s (%.2f)" % [axial[0].name, orders[axial[0].id].off_axis, other[0].name, orders[other[0].id].off_axis])
	print("\nAI_EXPANSION: %d passed, %d failed" % [passed, errors.size()])
	for f in errors: print("  FAILED: " + f)
	print("AI_EXPANSION PASS" if errors.is_empty() else "AI_EXPANSION FAIL")
	quit(0 if errors.is_empty() else 1)

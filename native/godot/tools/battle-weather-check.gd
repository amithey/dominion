extends SceneTree
## Night, weather and mud in a fight (conditions.gd), standing air patrols (air_stations.gd), the report at the end (chronicle.gd, end_report.gd).
const Daylight := preload("res://scripts/daylight.gd")
var passed := 0
var failed := 0
var w: Node

func _initialize() -> void: call_deferred("run")

func ok(good: bool, what: String) -> void:
	if good: passed += 1
	else: failed += 1
	print(("ok   " if good else "FAIL ") + what)

func until(what: Callable, most: float) -> bool:
	var end: float = w.game_time + most
	while w.game_time < end:
		if what.call(): return true
		await process_frame
	return what.call()

func at(mark: float) -> void:
	w.game_time = Daylight.seconds(mark)
	w.conditions.read()
	for u in w.units:
		for k in ["_sm_until", "_ground_until"]: u.erase(k)

func texts(node: Node, out := []) -> Array:
	for c in node.get_children():
		if c is Label or c is Button: out.append(c.text)
		texts(c, out)
	return out

func run() -> void:
	seed(5)
	set_meta("match_config", {"map": "island", "players": 3, "nation": 0, "style": "sandbox"})
	change_scene_to_file("res://world.tscn")
	for i in range(40000):
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true and current_scene.get("menu") != null:
			w = current_scene
			break
	w.start_match("easy"); w.menu.close(); w.saves.autosave_every = 0
	preload("res://tools/test_kit.gd").quiet(w, ["weather", "fog"])
	w.fog.enabled = true
	var c: RefCounted = w.conditions
	var hq: Dictionary = w.buildings.filter(func(b): return b.owner == 0 and b.key == "hq")[0]
	var spot: Vector3 = w.nearest_walkable(hq.root.position + Vector3(0, 0, 45)) if w.has_method("nearest_walkable") else hq.root.position + Vector3(0, 0, 45)
	var squad: Dictionary = w.spawn_unit("soldier", spot, 0)
	var tank: Dictionary = w.spawn_unit("tank", spot + Vector3(6, 0, 0), 0)
	var poor: Dictionary = w.spawn_unit("soldier", spot + Vector3(0, 0, 200), 1)
	c._eyes = {0: 1.0, 1: 0.0}

	# --- sight
	at(232.0)   # a summer noon
	ok(c.night < 0.05 and is_equal_approx(c.sight_mult(tank), 1.0) or c.fog > 0.0, "a clear noon takes nothing (night %.2f, sight %.2f)" % [c.night, c.sight_mult(tank)])
	var day: float = w.fog.sight_of(poor)
	at(142.0 + 180.0)
	ok(c.night > 0.9, "midnight is dark (%.2f)" % c.night)
	var rich_eye: float = c.sight_mult(squad)
	var poor_eye: float = c.sight_mult(poor)
	ok(rich_eye > poor_eye + 0.2 and poor_eye < 0.65 and poor_eye >= c.WORST, "night: a rich army sees %.2f, a poor one %.2f" % [rich_eye, poor_eye])
	ok(c.sight_mult(tank) > rich_eye, "a tank sees better than a man at night (%.2f)" % c.sight_mult(tank))
	ok(w.fog.sight_of(poor) < day * 0.7, "the fog of war knows it: %.0f m by day, %.0f by night" % [day, w.fog.sight_of(poor)])
	w.night_enabled = false
	c.read()
	ok(is_zero_approx(c.night), "no night lighting, no night in battle")
	w.night_enabled = true

	# --- ground
	w.climate = Vector3(0.2, 0.9, 0.2)
	at(55.0 + float(int(w.map.get("mapSeed", 7)) * 17 % 23))
	ok(c.mud > 0.6 and c.rain > 0.6, "a spring shower leaves mud (%.2f, rain %.2f)" % [c.mud, c.rain])
	ok(c.off_road("wheels") < c.off_road("foot") and c.off_road("wheels") < 0.85, "wheels suffer most: %.2f, men %.2f, tracks %.2f" % [c.off_road("wheels"), c.off_road("foot"), c.off_road("tracks")])
	ok(c.pace_mult(squad) < 0.95 or w.drills.on_road(squad.node.position), "the squad is slower in it (%.2f)" % c.pace_mult(squad))
	var goal := spot + Vector3(18, 0, 0)
	w.order_move([squad], goal)
	await until(func(): return float(squad.get("cur_speed", 0.0)) > 1.0, 4.0)
	ok(float(squad.get("cur_speed", 0.0)) > 0.5, "and still marches")

	# --- storms
	at(620.0)
	ok(c.snow > 0.6, "deep winter lies under snow (%.2f)" % c.snow)
	at(97.0 + float(int(w.map.get("mapSeed", 7)) * 17 % 23))
	ok(c.gale and c.gale_name() == "thunderstorm", "the heaviest storm of the year")
	var heli: Dictionary = {"key": "helicopter"}
	ok(c.grounded(heli) != "" and c.grounded({"key": "jet"}) == "" and c.passes_in() < 200.0, "helicopters wait, jets do not: %s" % c.grounded(heli))
	for u in w.units: u.selected = is_same(u, squad)
	ok("Mud" in c.line([squad]), "the card says it: " + c.line([squad]))

	# --- a standing patrol
	at(232.0)
	var field: Dictionary = w.place_building("airfield", Vector3(spot.x + 60, w.height_at(spot.x + 60, spot.z + 40), spot.z + 40), 0, true)
	if true:
		var jets := []
		for i in range(3):
			var j: Dictionary = w.spawn_unit("jet", field.root.position, 0)
			w.AirOperations.park_new(w, j, field)
			jets.append(j)
		w.economy.res.oil = 99999.0
		var over: Vector3 = spot + Vector3(-40, 0, 30)
		w.order_patrol(jets, over)
		ok(jets.all(func(j): return j.has("station")) and jets.filter(func(j): return j.has("patrol")).size() == 2, "three jets hold a station, two go first")
		ok(await until(func(): return jets.any(func(j): return j.has("patrol") and bool(j.patrol.on_station)), 60.0), "one is on station")
		ok("Standing patrol" in w.stations.line(jets), w.stations.line(jets))
		var kept = JSON.parse_string(JSON.stringify(w.saves.capture()))
		ok(kept.units.filter(func(u): return u.get("station") != null).size() == 3, "a save keeps the station")
		for j in jets:
			if j.has("patrol"): j.patrol.remaining = minf(float(j.patrol.remaining), 3.0)
		var reserve: Array = jets.filter(func(j): return not j.has("patrol"))
		ok(await until(func(): return reserve.all(func(j): return j.has("patrol")), 30.0), "the third relieves those who are nearly done")
		# an intruder
		w.diplomacy.declare_war(1, 0)
		for j in jets: if j.has("patrol"): j.patrol.remaining = 200.0
		await until(func(): return jets.any(func(j): return j.has("patrol") and bool(j.patrol.on_station)), 60.0)
		var guest: Dictionary = w.spawn_unit("drone", over + Vector3(15, 0, 10), 1)
		guest.hp = 30.0
		ok(await until(func(): return jets.any(func(j): return j.get("enemy") != null), 20.0), "they go after an intruder")
		ok(await until(func(): return guest.dead, 60.0), "and bring it down")
		ok(await until(func(): return jets.any(func(j): return j.has("patrol")), 30.0), "then the watch goes on")
		w.order_move([jets[0]], over + Vector3(50, 0, 0))
		ok(not jets[0].has("station") and jets[1].has("station"), "another order takes one off it")
		ok(w.stations.end(jets) == 2 and not jets[1].has("station"), "End patrol calls in the rest")

	# --- the report
	ok(w.chronicle.moments.any(func(m): return m.kind == "war") and int(w.chronicle.of(1).units) >= 1, "the war and the loss are written down")
	w.chronicle.note("town", "You took Testville from India.")
	for i in range(5): w.stats.release(); w.game_time += 20.0
	w.hud.show_end("VICTORY", "A test victory.")
	await process_frame
	await process_frame
	var box: Control = w.hud._end_box
	var said := texts(box)
	ok("Turning points" in said and "Economy" in said and "You took Testville from India." in said and "Main menu" in said, "the end tells how it went")
	ok(box.size.y <= w.get_viewport().get_visible_rect().size.y and box.get_global_rect().position.y >= 0.0, "and fits the screen (%s in %s)" % [box.size, w.get_viewport().get_visible_rect().size])
	box.find_child("Line_land", true, false).pressed.emit()
	w.hud.close_end()
	var data = JSON.parse_string(JSON.stringify(w.chronicle.capture()))
	w.chronicle.restore(data)
	ok(w.chronicle.moments.size() >= 2 and w.chronicle.tally.has(1), "a save keeps it")
	print("BATTLE_WEATHER %s (%d passed)" % ["PASS" if failed == 0 else "FAIL %d" % failed, passed])
	quit(0 if failed == 0 else 1)

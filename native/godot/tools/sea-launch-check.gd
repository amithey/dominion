extends SceneTree
## Which ships fire a nuclear or a hypersonic missile, nation by nation (scripts/sea_launch.gd).

const Kit := preload("res://tools/test_kit.gd")
const Sea := preload("res://scripts/sea_launch.gd")
const SHIPS := ["nuclearSub", "submarine", "destroyer", "asFrigate", "corvette", "aegisCruiser"]
const STRATEGIC := ["hypersonic", "nuke", "hydrogenBomb", "mirv", "nuclearEmp", "tacticalNuke", "nuclearCruise", "neutronBomb", "nuclearGlide", "burevestnik"]
## Today, before Future Arsenal and before the Yasen-M: nation -> ship -> what it fires, of STRATEGIC.
const LIFE := {
	"usa": {"nuclearSub": ["nuke", "hydrogenBomb", "mirv", "nuclearEmp", "tacticalNuke"]},
	"uk": {"nuclearSub": ["nuke", "hydrogenBomb", "mirv", "nuclearEmp", "tacticalNuke"]},
	"france": {"nuclearSub": ["nuke", "hydrogenBomb", "mirv", "nuclearEmp"]},
	"russia": {"nuclearSub": ["nuke", "hydrogenBomb", "mirv", "nuclearEmp"], "submarine": ["tacticalNuke", "nuclearCruise"], "destroyer": ["tacticalNuke", "nuclearCruise"],
		"asFrigate": ["hypersonic", "tacticalNuke", "nuclearCruise"], "corvette": ["tacticalNuke", "nuclearCruise"]},
	"china": {"nuclearSub": ["nuke", "hydrogenBomb", "nuclearEmp"], "destroyer": ["hypersonic"], "submarine": ["hypersonic"]},
	"india": {"nuclearSub": ["nuke", "hydrogenBomb", "nuclearEmp"]},
	"israel": {"submarine": ["tacticalNuke", "nuclearCruise"]},
	"pakistan": {}, "japan": {}, "iran": {}, "germany": {}, "turkiye": {}, "south_korea": {},
	"north_korea": {"destroyer": ["tacticalNuke"], "corvette": ["tacticalNuke"]},
}
const LATER := {"usa": ["submarine", ["hypersonic", "nuclearCruise"]], "japan": ["submarine", ["hypersonic"]], "pakistan": ["submarine", ["tacticalNuke", "nuclearCruise"]],
	"north_korea": ["submarine", ["nuke", "tacticalNuke"]], "china": ["nuclearSub", ["nuke", "hydrogenBomb", "mirv", "nuclearEmp"]]}

var w: Node
var errors: Array = []
var passed := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, text: String) -> void:
	if ok: passed += 1
	else: errors.append(text)
	print(("ok   " if ok else "FAIL ") + text)

func run() -> void:
	set_meta("match_config", {"map": "island", "players": 3, "nation": 0})
	change_scene_to_file("res://world.tscn")
	while current_scene == null or current_scene.get("nav_ready") != true: await process_frame
	w = current_scene
	w.start_match("easy")
	paused = true
	w.saves.autosave_every = 0
	Kit.quiet(w)
	var ms: Node = w.missiles
	var own: Dictionary = w.map.nations[0]
	var sea: Vector3 = w.water_near(w.start, 300)
	var fleet := {}
	for key in SHIPS: fleet[key] = w.spawn_unit(key, sea + Vector3(6 * fleet.size(), 0, 0), 0)
	w.research.progress[load(Sea.Catalog).PROGRAM] = {"stage": 0}
	w.research._recompute()
	var fires := func(ship: Dictionary) -> Array: return STRATEGIC.filter(func(key): return ms.platforms_for(key).any(func(p): return is_same(p, ship)))

	# ---- the table, asked through the launchers themselves
	for id in LIFE:
		own.id = id
		var wrong := []
		for key in SHIPS:
			var got: Array = fires.call(fleet[key])
			if got != STRATEGIC.filter(func(k): return k in LIFE[id].get(key, [])): wrong.append("%s: %s" % [key, got])
		check(wrong.is_empty(), "%s: each ship fires what it fires in life %s" % [id, wrong])

	# ---- by name, and with what: no ship is promised that the nation does not have
	own.id = "china"
	print("     ", ms.launchers_text("hypersonic"), " | ", Sea.line(w, "hypersonic"))
	check(ms.launchers_text("hypersonic").contains("Type 055 (YJ-20)") and ms.launchers_text("hypersonic").contains("Type 039C (YJ-19)"), "the weapon names the ships and their missile")
	check(is_equal_approx(ms.km_from("hypersonic", fleet.destroyer), 1500.0) and ms.km_from("hypersonic", fleet.submarine) < 1500.0, "each with the reach of its own missile")
	own.id = "usa"
	print("     ", Sea.line(w, "hypersonic"))
	check(Sea.line(w, "hypersonic").contains("none of your ships") and Sea.line(w, "hypersonic").contains("After Future Arsenal"), "what is only on order is said to be so")
	own.id = "germany"
	check(not ms.launchers_text("hypersonic").contains("at sea") and not ms._can_sea_carry("hypersonic", 0), "a nation without one is told of none, and its shipyard takes none")

	# ---- on order: after Future Arsenal
	w.research.progress[load(Sea.Catalog).PROGRAM] = {"stage": 3}
	w.research._recompute()
	for id in LATER:
		own.id = id
		check(fires.call(fleet[LATER[id][0]]) == LATER[id][1], "%s after Future Arsenal: %s fires %s" % [id, LATER[id][0], fires.call(fleet[LATER[id][0]])])

	# ---- Zircon: the frigate now, a Yasen-M when there is one, never a Kilo
	own.id = "russia"
	check(ms.storage_slots(fleet.asFrigate) == 1 and ms.has_local_storage(fleet.asFrigate), "a Gorshkov frigate has a place for it")
	w.research.progress["yasenM"] = {"stage": 3}
	w.research._recompute()
	var yasen: Dictionary = w.spawn_unit("submarine", sea + Vector3(0, 0, 12), 0)
	check("hypersonic" in fires.call(yasen) and not "hypersonic" in fires.call(fleet.submarine) and str(w.unit_defs.submarine.name) == "Yasen-M", "a Yasen-M fires Zircon, the Kilo beside her does not")
	own.id = "usa"
	check(ms.storage_slots(fleet.asFrigate) == 0 and not ms.has_local_storage(fleet.asFrigate), "an escort frigate of another nation stays an escort")

	# ---- loaded at the shipyard, fired from the sea
	own.id = "china"
	var port: Dictionary = w.place_building("shipyard", sea, 0, true)
	port.supplied = true
	ms._manifest(port)["hypersonic"] = 2
	check(ms.start_transfer(port, fleet.corvette, "hypersonic") != "", "a corvette takes no hypersonic missile aboard")
	var refused: String = ms.start_transfer(port, fleet.submarine, "hypersonic")
	check(refused == "", "a Type 039C does (%s)" % refused)
	ms._update_transfers(120.0)
	check(ms.local_count(fleet.submarine, "hypersonic") == 1, "it is aboard")
	ms.flying.clear()
	w.research.progress["ballisticTech"] = {"stage": 3}
	w.research._recompute()
	var shot: Dictionary = ms.launch_from("hypersonic", w.start, 0, fleet.submarine)
	check(not shot.has("error") and ms.flying.size() == 1, "and she fires it from the sea (%s)" % shot.get("error", ""))

	# ---- rivals by the same table
	var theirs: Dictionary = w.spawn_unit("destroyer", sea + Vector3(0, 0, 24), 1)
	w.map.nations[1].id = "china"
	check(ms.platforms_for("hypersonic", 1).any(func(p): return is_same(p, theirs)), "a Chinese rival's Type 055 fires it")
	w.map.nations[1].id = "usa"
	check(not ms.platforms_for("hypersonic", 1).any(func(p): return is_same(p, theirs)), "an American rival's destroyer does not")

	# ---- a save from before: what a ship no longer fires is not lost
	ms._manifest(fleet.corvette).merge({"nuke": 1, "cruise": 1})
	var had := int(ms.unassigned.get("nuke", 0))
	ms.restore(JSON.parse_string(JSON.stringify(ms.capture())))
	check(int(ms.unassigned.get("nuke", 0)) == had + 1 and ms.local_count(fleet.corvette, "nuke") == 0 and ms.local_count(fleet.corvette, "cruise") == 1, "an older save's warhead on a corvette waits for a place")
	print("SEA_LAUNCH_CHECK %s (%d passed, %d failed)" % ["PASS" if errors.is_empty() else "FAIL", passed, errors.size()])
	quit(0 if errors.is_empty() else 1)

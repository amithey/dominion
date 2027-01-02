extends SceneTree
## Money and people of a growing nation (BALANCE-2027-01-01.md): services grow with income, a young nation fills its empty homes, a
## supply line cut for a moment does not make half the people vanish, and rival armies grow with their industry.
##   godot --headless --path . --script res://tools/young-nation-check.gd
const Kit := preload("res://tools/test_kit.gd")
var w: Node
var good := 0
var bad := 0

func _initialize() -> void: call_deferred("_run")

func check(ok: bool, words: String) -> void:
	if ok: good += 1
	else: bad += 1
	print(("ok   " if ok else "FAIL ") + words)

func _run() -> void:
	seed(4)
	set_meta("match_config", {"map": "island", "players": 4, "nation": 0, "style": "standard", "opening": "light", "start": "city", "progression": true})
	change_scene_to_file("res://world.tscn")
	for i in range(15000):
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true: break
	w = current_scene
	w.start_match("hard")
	if w.menu != null and w.menu.get("_root") != null: w.menu.close()
	Kit.quiet(w)
	paused = true
	var e: Node = w.economy
	check(e.grown(30.0) == 0.0, "a small income pays nothing for services")
	check(100.0 - e.grown(100.0) > 70.0 and 400.0 - e.grown(400.0) < 140.0 and 400.0 - e.grown(400.0) > 200.0 - e.grown(200.0), "a large one pays much, and more taxes still leave more")
	check(e.newcomers(200.0, 800.0, 70.0) > 0.4 and e.newcomers(200.0, 800.0, 40.0) == 0.0 and e.newcomers(1600.0, 3000.0, 90.0) == 0.0 and e.newcomers(300.0, 300.0, 90.0) == 0.0,
		"people move to empty homes of a young nation, not to an unhappy, a full or a grown one")
	e.res.food = 200.0
	for i in range(4): e.tick()
	var words: Array = e.ledger.get("citizens", []).map(func(l): return l[0])
	check(words.has("People move into your empty homes"), "the card of the people says so")
	# Every building out of supply for ten seconds, then joined again.
	e.recalculate()
	e.civilians = e.civ_cap * 0.98
	var before: float = e.civilians
	var cut: Array = w.buildings.filter(func(b): return b.owner == 0 and float(b.def.provides.get("civCap", 0.0)) > 0.0)
	for i in range(10):
		for b in cut: b.supplied = false
		e.res.food = 200.0
		e.tick()
	check(e.civ_cap < before * 0.95 and e.civilians > before * 0.94, "ten seconds without supply: %d of %d people are still here (homes for %d)" % [int(e.civilians), int(before), int(e.civ_cap)])
	for b in cut: b.supplied = true
	# A rival's army.
	var n: Dictionary = w.ai.nations[0]
	n.tech = 2.0
	var small: int = w.ai.most_army(n)
	n.tech = 8.0
	check(w.ai.most_army(n) > small * 1.4, "a hard rival's army grows with its industry: %d, then %d" % [small, w.ai.most_army(n)])
	n.level = "easy"
	var calm: int = w.ai.most_army(n)
	n.tech = 2.0
	check(w.ai.most_army(n) == calm, "an easy one's does not")
	print("YOUNG_NATION %s: %d passed, %d failed" % ["PASS" if bad == 0 else "FAIL", good, bad])
	quit(0 if bad == 0 else 1)

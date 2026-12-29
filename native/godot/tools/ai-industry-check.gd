extends SceneTree
## The AI industry (ai_industry.gd, ai_weapons_data.gd): chips by nation, AI systems as the end product, the weapons of each
## nation that carry AI and those that never do, services and exports that take systems, rivals, saves and the screen.
const F := preload("res://scripts/factions.gd")
const Industry := preload("res://scripts/ai_industry.gd")
const Weapons := preload("res://scripts/ai_weapons_data.gd")
const AIData := preload("res://scripts/ai_data.gd")
const Real := preload("res://scripts/real_nations.gd")
const Catalog := preload("res://scripts/arsenal_catalog.gd")
var fails := 0
var checks := 0
var w: Node
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1
	if ok: return
	fails += 1
	print("FAIL ", label)
func sit(seat: int, id: String) -> void:
	w.map.nations[seat]["id"] = id
	w.map.nations[seat].erase("units")
	if seat == 0: Real.fit(w)
	w.directorate.industry.restore({})
func run() -> void:
	set_meta("match_config", {"map": "island", "players": 4, "nation": 0, "style": "standard"})
	change_scene_to_file("res://world.tscn")
	for i in range(40000):
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true and current_scene.get("menu") != null:
			w = current_scene
			break
	w.start_match("easy")
	w.menu.close()
	for i in range(3): await physics_frame
	w.set_physics_process(false)
	w.ai.set_physics_process(false)
	preload("res://tools/test_kit.gd").quiet(w, ["directorate"])
	var a = w.directorate
	var ind = a.industry
	var d: Node = w.diplomacy

	# ---- the data: every nation, and nothing fitted that the nation does not have
	for id in F.IDS:
		sit(0, id)
		check(Industry.SUPPLY.has(id), id + " has a source of chips")
		check(str(Industry.supply_row(id)[2]) == "" or str(Industry.supply_row(id)[2]) in F.IDS, id + "'s supplier is a nation")
		for key in Weapons.of(id):
			var row: Array = Weapons.of(id)[key]
			var f: Dictionary = Weapons.FUNCTIONS[row[0]]
			check(row[1] in ["own", "bought", "trial"] and str(row[2]) != "", "%s %s is complete" % [id, key])
			if key == "wingman": check(id in Real.UNCREWED_WINGMEN and AIData.beyond(w, 0, "collaborativeCombatAircraft") == "", id + " may research its uncrewed wingman")
			else: check(w.unit_allowed(0, key) or Catalog.unit_programme(w, 0, key), "%s has the weapon %s" % [id, key])
			if row[1] == "bought": check(row.size() == 4 and row[3] in F.IDS and row[3] != id, "%s %s has a seller" % [id, key])
			else: check(AIData.ceiling(w, 0) >= 2, "%s can reach a level that makes AI for its %s" % [id, key])
			if row[1] == "trial": check(w.research.shown(Catalog.PROGRAM) and Real.dead_end(w, Catalog.PROGRAM) == "", id + " can finish the programme its trials wait for")
		for key in ["collaborativeCombatAircraft"]: check(w.research.shown(key) == (id in Real.UNCREWED_WINGMEN), id + ": uncrewed wingmen only with a programme")
		var facts: Dictionary = Real.facts(id)
		check(facts.lacks.has("Weapons with AI in service") == Weapons.names(id, ["own", "bought"]).is_empty(), id + ": the selection screen agrees")
		var shown: String = str(Weapons.of(id)) + str(Industry.supply_row(id))
		check(RegEx.create_from_string("\\b(19|20)\\d\\d\\b").search(shown) == null, id + ": no years in the game's text")
	for id in ["iraq", "syria", "afghanistan", "yemen", "sudan", "south_sudan", "nigeria", "houthis"]: check(Weapons.of(id).is_empty(), id + " has no weapon with AI")
	for row in [["sudan", "aiTargetingSupport"], ["brazil", "aiUnderseaSensing"], ["saudi", "aiTargetingSupport"]]:
		sit(0, row[0])
		check(AIData.beyond(w, 0, row[1]) != "", "%s has no programme %s" % row)
	sit(0, "usa")
	check(AIData.beyond(w, 0, "aiTargetingSupport") == "", "the United States has one")

	# ---- chips
	for i in range(1, 4): sit(i, ["russia", "china", "saudi"][i - 1])
	for i in range(4):
		for j in range(4):
			if i != j:
				d.set_flag(d.war, i, j, false)
				d.change(i, j, -d.rel(i, j))
	check(ind.chips(0) == 1.0 and ind.chips(1) == 0.5 and ind.chips(2) == 0.75 and ind.chips(3) == 0.85, "chips by nation")
	d.change(0, 3, -50.0)
	check(ind.cut_off(3) and ind.chips(3) < 0.5, "a quarrel with the seller stops a licence")
	d.change(0, 3, 50.0)
	check(not ind.cut_off(3), "and peace restores it")
	d.set_flag(d.war, 1, 2, true)
	check(ind.chips(1) < 0.5, "a war with China costs Russia its last source")
	d.set_flag(d.war, 1, 2, false)
	check(a.control_blocked(1).contains("barred"), "no export controls on a nation already barred")

	# ---- the product
	for k in ["machineLearning", "militaryAI"]: w.research.progress[k].stage = 3
	w.research._recompute()
	a._row(0).level = 2
	a._refresh(0)
	a.st[0].rate = 3.0
	for p in a.POOLS: a.alloc[p] = 0.0
	a.alloc.products = 50.0
	a.alloc.frontier = 50.0
	check(is_equal_approx(ind.making(0), 1.5), "half the compute makes AI systems while the rest trains")
	a._row(0).level = 3
	check(is_equal_approx(ind.making(0), 3.0), "with nothing left to train, all of it does")
	for i in range(40): ind.second(0)
	check(ind.systems(0) == 10, "120 compute make 10 systems (%d)" % ind.systems(0))
	for i in range(400): ind.second(0)
	check(ind.systems(0) == int(ind.STORE) and ind.making(0) == 0.0, "and the store has a limit")

	# ---- weapons
	for res in w.economy.res: w.economy.res[res] = 100000.0
	var gun := {"owner": 0, "key": "loiterer"}
	var plain: float = a.damage_mult(gun)
	var jam: float = a.jam_factor(0, "loiterer")
	a._row(0).doctrine = "on"
	check(not a.seeks(gun), "a drone without AI inside waits for its pilot, whatever the rules")
	ind.stock[0] = 3.0
	check(ind.blocked(0, "loiterer").contains("AI systems"), "not enough systems")
	ind.stock[0] = 10.0
	var cash: float = w.economy.res.money
	check(ind.fit(0, "loiterer").begins_with("AI fitted") and ind.systems(0) == 6 and cash - w.economy.res.money == 500.0, "fitting takes money and systems")
	check(a.seeks(gun) and a.damage_mult(gun) > plain + 0.1 and a.jam_factor(0, "loiterer") < 0.7 * jam, "and the drone finds its target, hits harder and resists jamming")
	check(ind.blocked(0, "loiterer") == "Already fitted." and ind.blocked(0, "gunship") != "", "once only, and only where it exists in reality")
	check(ind.blocked(0, "tank").contains("Future Arsenal"), "what is on trial waits for its programme")
	check(ind.blocked(0, "wingman").contains("Collaborative"), "the wingman waits for its discovery")
	var rifle := {"owner": 0, "key": "soldier"}
	plain = a.damage_mult(rifle)
	check(ind.price(0, "soldier")[1] == 0 and ind.fit(0, "soldier").begins_with("AI fitted") and a.damage_mult(rifle) > plain, "a bought sight costs money alone")
	sit(0, "israel")
	ind.stock[0] = 40.0
	w.research._recompute()
	var threat := {"owner": 1, "type": "cruise"}
	var odds: float = preload("res://scripts/modern_warfare.gd").intercept_chance(w, "samLauncher", threat, 0)
	ind.fit(0, "samLauncher")
	check(odds > 0.0 and preload("res://scripts/modern_warfare.gd").intercept_chance(w, "samLauncher", threat, 0) > odds, "AI in an air-defence battery stops more")
	# A poor nation buys abroad, unless the seller is an enemy.
	sit(0, "ethiopia")
	sit(1, "turkiye")
	a._row(0).level = 0
	check(ind.blocked(0, "akinci") == "", "Ethiopia buys its drones' AI without an AI level (%s)" % ind.blocked(0, "akinci"))
	d.set_flag(d.war, 0, 1, true)
	check(ind.blocked(0, "akinci").contains("will not sell"), "but not from an enemy")
	d.set_flag(d.war, 0, 1, false)
	ind.fit(0, "akinci")
	d.set_flag(d.war, 0, 1, true)
	ind._refresh(0)
	check(is_equal_approx(ind.strength(0, "akinci", "seek"), 0.4), "and an enemy stops supporting what it sold")
	d.set_flag(d.war, 0, 1, false)

	# ---- services and sales take systems
	sit(0, "usa")
	a._row(0).level = 3
	var apps = a.applications
	for key in apps.Data.PROGRAMS: w.research.progress[apps.Data.PROGRAMS[key].research].stage = 3
	for key in ["school", "aiDataCenter"]: w.place_building(key, w.test_site(key, w.start + Vector3(50, 0, 50)), 0, true)
	a._refresh(0)
	apps.row(0, "administration").validated = true
	check(apps.commission_blocked(0, "administration").contains("AI systems"), "a service needs systems to run on")
	ind.stock[0] = 2.0
	check(apps.commission(0, "administration").contains("commissioned") and ind.systems(0) == 0, "and takes them (%s)" % apps.commission_blocked(0, "administration"))

	# ---- rivals
	sit(1, "russia")
	var rival: Dictionary = w.ai.nations.filter(func(n): return int(n.id) == 1)[0]
	rival.money = 5000.0
	rival.tech = 7.0
	a._row(1).level = 3
	ind.stock[1] = 20.0
	ind.rivals()
	check(ind.fitted.get(1, {}).size() == 1 and rival.money < 5000.0, "a rival fits its weapons, one at a time")

	# ---- saves
	ind.stock[0] = 7.0
	ind.fit(0, "soldier")
	var snap: Dictionary = JSON.parse_string(JSON.stringify(a.capture()))
	ind.restore({})
	check(ind.systems(0) == 0 and not ind.is_fitted(0, "soldier"), "(cleared)")
	a.restore(snap)
	check(ind.systems(0) == 7 and ind.is_fitted(0, "soldier") and ind.strength(0, "soldier", "aim") > 0.0 and ind.fitted[1].size() == 1, "a save keeps systems and fitted weapons")
	var old: Dictionary = snap.duplicate(true)
	old.erase("industry")
	old.alloc.erase("products")
	a.restore(old)
	check(ind.fitted.is_empty() and a.alloc.products == 0.0, "an older save opens without them and keeps its split")
	a.restore(snap)

	# ---- the screen
	w.hud.toggle_panel("defence", true)
	w.hud._panels.defence_tab = "ai"
	for page in [["overview", "4. The product, AI systems: 7"], ["weapons", "Weapons with AI"]]:
		a.ui_tab = page[0]
		w.hud.refresh_side()
		await process_frame
		var texts: Array = w.hud._side_rows.find_children("*", "Label", true, false).map(func(x): return x.text)
		check(texts.any(func(t): return page[1] in t), "the page %s" % page[0])
	print("AI_INDUSTRY %s checks=%d fails=%d" % ["PASS" if fails == 0 else "FAIL", checks, fails])
	quit(0 if fails == 0 else 1)

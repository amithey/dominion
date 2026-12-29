extends SceneTree
## What AI does for a country in five fields, the main effort, the gift, the next step and the page (ai_effects.gd).
## godot --headless --path . --script res://tools/ai-effects-check.gd
var checks := 0
var fails := 0
func check(ok: bool, text: String) -> void:
	checks += 1
	if ok: return
	fails += 1
	print("FAILED: ", text)
func _initialize() -> void: call_deferred("run")
func labels(w: Node) -> String:
	return "\n".join(PackedStringArray(w.hud._side_rows.find_children("*", "Label", true, false).map(func(l): return l.text)))
func run() -> void:
	set_meta("match_config", {"map": "island", "players": 4, "nation": 0, "style": "standard"})
	change_scene_to_file("res://world.tscn")
	var w: Node = null
	for i in range(4000):
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true and current_scene.get("menu") != null:
			w = current_scene
			break
	w.start_match("easy")
	preload("res://tools/test_kit.gd").quiet(w, ["directorate"])
	w.set_physics_process(false)
	w.ai.set_physics_process(false)
	w.economy.set_process(false)
	w.research.set_process(false)
	w.diplomacy.set_process(false)
	w.all_screens = true
	var a = w.directorate
	var fx = a.effects
	for k in w.economy.res: w.economy.res[k] = 90000.0
	a.st[0].level = 0
	check(fx.AREAS.all(func(k): return fx.now(k) == "" and fx.then(k) != ""), "before AI each field says what level 1 would give")
	check(fx.next_step().get("research", "") == "machineLearning", "the first step is the research")
	w.research.progress["machineLearning"].stage = 3
	check(fx.next_step().get("button", "") == "Build an AI Data Centre", "then the data centre")
	for i in range(8): w.place_building("aiDataCenter", w.test_site("aiDataCenter", w.start + Vector3(40 + i * 14, 0, 40)), 0, true)
	a._refresh(0)
	check(fx.next_step().text.begins_with("Your AI is learning"), "then it learns by itself")

	# ---- the five fields
	a.st[0].level = 2
	a._refresh(0)
	check(fx.AREAS.all(func(k): return fx.now(k) != ""), "at level 2 every field gets something")
	var study: float = a.bonuses().researchPct
	check(fx.set_focus("science") != "" and is_equal_approx(a.bonuses().researchPct, study * 1.5), "the main effort gives half as much again")
	check(fx.set_focus("army") != "" and fx.focus[0] == "science", "and cannot move at once")
	w.game_time += 100.0
	var hit: float = a.damage_mult({"owner": 0, "key": "soldier"})
	fx.set_focus("army")
	check(hit > 1.0 and a.damage_mult({"owner": 0, "key": "soldier"}) > hit, "the army: every weapon hits harder")
	w.diplomacy.set_flag(w.diplomacy.war, 0, 1, false)
	w.diplomacy.set_score(0, 1, 0.0)
	w.diplomacy.gift(1)
	check(w.diplomacy.rel(0, 1) > 9.5 and float(fx.did.relations) > 0.5, "foreign policy: a gift warms relations more")
	w.diplomacy.set_score(0, 1, 0.0)
	w.diplomacy.change(0, 1, -10.0)
	check(is_equal_approx(w.diplomacy.rel(0, 1), -10.0), "a step that cools them counts as before")
	if w.politics.enabled:
		var liked: float = w.politics.approval(0)
		w.politics.state[0].capital = 10.0
		w.politics._live(0, 10.0)
		var gained: float = w.politics.state[0].capital - 10.0
		a.st[0].level = 0
		a._refresh(0)
		w.politics.state[0].capital = 10.0
		w.politics._live(0, 10.0)
		check(liked > w.politics.approval(0) and gained > w.politics.state[0].capital - 10.0, "politics: support and political power")
		a.st[0].level = 2
		a._refresh(0)
	check(fx.design(0, "air") > 0.1 and fx.design(0, "economy") == 0.0, "new weapons are developed sooner, farms are not")
	fx.did.erase("stopped")
	fx.rolled(0, "samSite", 0.6, 0.59)
	fx.rolled(0, "samSite", 0.6, 0.1)
	fx.rolled(0, "samSite", 0.6, 0.9)
	check(float(fx.did.get("stopped", 0.0)) == 1.0, "only the missile that AI made the difference for is counted")
	for i in range(120): fx.second()
	check(float(fx.did.money) > 0.0 and fx.so_far("home").contains("earned"), "the money it earns is counted")

	# ---- the gift
	a.industry.stock[0] = 2.0
	check(fx.share_blocked(1) != "", "a gift needs systems")
	a.industry.stock[0] = 20.0
	w.diplomacy.set_score(0, 1, 0.0)
	fx.share(1)
	check(a.industry.systems(0) == 17 and w.diplomacy.rel(0, 1) >= 12.0 and fx.share_blocked(1) != "", "it costs three, warms relations and waits")

	# ---- a service in one press
	var apps = a.applications
	var p: Dictionary = apps.Data.PROGRAMS.revenue
	w.research.progress[p.research].stage = 3
	w.place_building("bank", w.test_site("bank", w.start + Vector3(-40, 0, 40)), 0, true)
	apps.launch("revenue")
	check(apps.projects.get(0, "") == "revenue", "one press starts the tests")
	apps.row(0, "revenue").work = float(p.work)
	apps.update()
	check(bool(apps.row(0, "revenue").enabled), "and the service opens by itself")

	# ---- rivals, saves
	w.diplomacy.set_flag(w.diplomacy.war, 0, 2, true)
	fx.rivals()
	check(fx.focus[2] == "army", "a rival at war puts AI into its army")
	var snap: Dictionary = JSON.parse_string(JSON.stringify(a.capture()))
	fx.focus.clear()
	fx.did.clear()
	a.restore(snap)
	check(fx.focus[0] == "army" and float(fx.did.stopped) == 1.0, "a save keeps the main effort and the count")
	snap.erase("effects")
	a.restore(snap)
	check(fx.focus.is_empty() and fx.did.is_empty(), "an older save opens without them")

	# ---- the page and the list
	check(w.hud.needs != null and w.hud.needs.wants().any(func(i): return i.key == "ai_focus"), "the list asks for the main effort") if w.hud.get("needs") != null else null
	w.hud.toggle_panel("defence", true)
	w.hud._panels.defence_tab = "ai"
	for page in ["overview", "weapons", "applications", "compute", "operations", "doctrine", "agi", "rivals"]:
		a.ui_tab = page
		w.hud.refresh_side()
		await process_frame
		var all := labels(w)
		check(all.length() > 60, "the page %s draws" % page)
		if page == "overview": check(fx.AREAS.all(func(k): return all.contains(fx.NAMES[k])) and all.contains("Next: "), "the first page shows the five fields and the next step")
	for area in apps.get_script().get_script_constant_map().Data.PROGRAMS:
		check(preload("res://scripts/ai_applications_panel.gd").GROUPS.values().any(func(g): return area in g), "%s stands under a field" % area)
	print("AI_EFFECTS %s checks=%d fails=%d" % ["PASS" if fails == 0 else "FAIL", checks, fails])
	quit(0 if fails == 0 else 1)

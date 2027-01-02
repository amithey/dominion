extends SceneTree
## Starting era, wealth and blocs (start_terms.gd); own keys (keys.gd), text size (text_size.gd), colours for the colour-blind (colour_sight.gd).
const Keys := preload("res://scripts/keys.gd")
const Terms := preload("res://scripts/start_terms.gd")
const Setup := preload("res://scripts/match_setup.gd")
const Sight := preload("res://scripts/colour_sight.gd")
const TextSize := preload("res://scripts/text_size.gd")
var passed := 0
var failed := 0
var w: Node

func _initialize() -> void: call_deferred("run")

func ok(good: bool, what: String) -> void:
	if good: passed += 1
	else: failed += 1
	print(("ok   " if good else "FAIL ") + what)

func press(code: int) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code as Key
	e.keycode = code as Key
	e.pressed = true
	w._input(e)

func run() -> void:
	seed(5)
	var base := {"map": "continent", "players": 4, "nation": 0, "style": "standard"}
	ok(Setup.normalize(base) == Setup.normalize(base.merged({"era": 0, "wealth": "normal", "blocs": "open"})), "the usual terms leave a match as it was")
	var two: Dictionary = Setup.normalize(base.merged({"players": 2, "blocs": "two"}, true))
	ok(not two.has("blocs"), "two nations make no blocs")
	ok(not Setup.normalize(base.merged({"era": "x", "wealth": 7, "blocs": []})).has("era"), "nonsense falls away")
	set_meta("match_config", base.merged({"opening": "light", "progression": true, "country": true, "era": 2, "wealth": "rich", "blocs": "two"}))
	change_scene_to_file("res://world.tscn")
	for i in range(40000):
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true and current_scene.get("menu") != null:
			w = current_scene
			break
	if w.menu.get("_root") == null: w.menu.setup(w)
	Keys.reset()
	var money: float = w.economy.res.money
	w.start_match("normal"); w.menu._root.hide(); w.saves.autosave_every = 0
	ok(w.economy.res.money == money + 5000.0 and w.ai.nations.all(func(n): return n.money >= 5400.0), "every nation is richer by the same (%.0f to %.0f, rivals %s)" % [money, w.economy.res.money, str(w.ai.nations.map(func(n): return roundi(n.money)))])
	preload("res://tools/test_kit.gd").quiet(w, ["levels"])
	paused = true

	# --- the start
	var d: Node = w.diplomacy
	ok(w.research.era == 2 and w.research.done(w.research.discoveries.keys().filter(func(k): return w.research.era_of(k) == 0)[0]), "the match begins in the Urban era, knowing what came before")
	ok(not w.research.done(w.research.discoveries.keys().filter(func(k): return w.research.era_of(k) == 2)[0]), "but not what belongs to it")
	ok(w.ai.nations.all(func(n): return n.tech >= 4.0), "the rivals too")
	ok(d.allied(0, 2) and d.allied(1, 3) and not d.allied(0, 1), "two blocs stand")
	ok(w.blocs.objection({"kind": "defence", "members": [0]}, 0, 1) != "" and not 1 in w.blocs.partners(0, "defence"), "and no defence pact is signed between them")
	d.set_score(0, 1, 90.0)
	ok(d.rel(0, 1) <= 35.0 and d.propose_alliance(1).contains("other bloc"), "no friendship across them")
	d.declare_war(0, 2)
	ok(not d.at_war(0, 2), "no war within one")
	d.declare_war(0, 1)
	ok(d.at_war(0, 3) and d.at_war(2, 1) and d.at_war(2, 3) and d.allied(0, 2), "a war with one is a war with its bloc, and yours stands with you")
	for id in range(1, 4): d.make_peace(0, id)
	for a in [1, 3]: d.make_peace(2, a)
	d.declare_war(1, 2)
	ok(d.at_war(3, 2) and not d.at_war(0, 1), "you are asked, not dragged in")
	for b in w.buildings:
		if b.key == "hq" and int(b.owner) in [1, 3]: b.dead = true
	ok(Terms.won(w), "the match is won when the other bloc has no capital left")
	for b in w.buildings:
		if b.key == "hq" and int(b.owner) in [1, 3]: b.dead = false
	var kept: Dictionary = Setup.normalize(JSON.parse_string(JSON.stringify(w.match_config)))
	ok(kept.era == 2 and kept.wealth == "rich" and kept.blocs == "two", "a save keeps the terms")

	# --- keys
	w.hud.close_windows()
	ok(Keys.bind(KEY_M, KEY_ESCAPE) != "", "Esc keeps its meaning")
	Keys.bind(KEY_M, KEY_Y)
	ok(Keys.of(KEY_M) == KEY_Y and Keys.of(KEY_Y) == KEY_M, "two keys change places")
	press(KEY_Y)
	ok(w.hud.side_mode == "market", "the new key opens the market")
	w.hud.close_windows()
	Keys.bind(KEY_M, KEY_PERIOD)
	ok(Keys.of(KEY_Y) == KEY_M and Keys.read(_event(KEY_Y)).physical_keycode == KEY_NONE, "a key left without an action does nothing")
	ok(tr("World market (M): buy") == "World market (Period): buy" and tr("M") == "Period", "words on the screen follow (%s)" % tr("World market (M): buy"))
	ok(tr("Nothing (really)") == "Nothing (really)", "and the rest stays")
	var saved: Dictionary = Keys.chosen.duplicate()
	Keys.reset()
	ok(tr("M") == "M" and Keys.read(_event(KEY_M)).physical_keycode == KEY_M, "the standard keys come back")
	Keys.take(saved)
	ok(Keys.of(KEY_M) == KEY_PERIOD, "saved keys are taken")
	Keys.take({KEY_M: KEY_B})
	ok(Keys.chosen.is_empty(), "a file that gives one key to two actions is not")
	w.menu._root.show()
	w.menu.settings_tab = "controls"
	w.menu.open_settings()
	var grid: Node = w.menu._panel.find_child("OwnKeys", true, false)
	ok(grid != null and grid.get_child_count() == Keys.ACTIONS.size() * 2, "the settings list them all")

	# --- text and colours
	var l := Label.new()
	l.add_theme_font_size_override("font_size", 15)
	w.hud.add_child(l)
	TextSize.apply(w, 1.2)
	ok(l.get_theme_font_size("font_size") == 18, "words grow")
	var later := Label.new()
	later.add_theme_font_size_override("font_size", 10)
	w.hud.add_child(later)
	await process_frame
	ok(later.get_theme_font_size("font_size") == 12, "also those made later")
	TextSize.apply(w, 1.1)
	TextSize.apply(w, 1.0)
	ok(l.get_theme_font_size("font_size") == 15, "and come back to what they were")
	Sight.kind = 2
	var nations := [{"color": "#00aa00"}, {"color": "#aa0000"}, {"color": "#00aa44"}]
	preload("res://scripts/colour_separation.gd").separate(nations)
	ok(nations[0].color == Sight.PALETTE[0] and nations[1].color == Sight.PALETTE[1], "nations wear colours every eye can tell apart")
	Sight.kind = 0
	print("TERMS_KEYS %s: %d passed, %d failed" % ["PASS" if failed == 0 else "FAIL", passed, failed])
	quit(0 if failed == 0 else 1)

func _event(code: int) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code as Key
	return e

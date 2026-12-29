extends SceneTree
## The game explains itself (CLARITY-2026-12-28.md): the frame that never moves, the list of what needs the player, six orders
## with the rest in trays, "why?" for every figure, the screens that open during a campaign, plain words and the first steps.
const Kit := preload("res://tools/test_kit.gd")
var passed := 0
var failed := 0
var w: Node
var hud: Node
var ui: Node

func ok(cond: bool, msg: String) -> void:
	if cond: passed += 1
	else: failed += 1
	print(("ok   " if cond else "FAIL ") + msg)

func _initialize() -> void: call_deferred("_run")

func frames(n: int) -> void:
	for i in range(n): await process_frame

func settle() -> void:
	hud._refresh = 1.0
	hud._process(0.3)
	ui._process(0.3)
	hud.needs.sync()
	await frames(3)

func rise(dist: float) -> void:
	w.cam_dist = dist
	w.cam_dist_target = dist
	ui._process(0.3)
	w.world_view._process(0.3)
	await settle()

func standing() -> Dictionary:
	var out := {}
	for k in hud._chips: out[k] = hud._chips[k][2].get_global_rect()
	for k in hud._extra: if hud._extra[k][1].visible: out[k] = hud._extra[k][1].get_global_rect()
	for k in hud._screen_buttons: if hud._screen_buttons[k].visible: out["key " + k] = hud._screen_buttons[k].get_global_rect()
	return out

func texts(node: Node) -> String:
	var out := PackedStringArray()
	for l in node.find_children("*", "Label", true, false) + node.find_children("*", "Button", true, false): out.append(l.text)
	return "|".join(out)

func need(key: String) -> Dictionary:
	for i in hud.needs.wants(): if i.key == key: return i
	return {}

func pick(list: Array) -> void:
	w.select_building(null)
	for u in w.units: u.selected = u in list
	hud._update_panel()

func _run() -> void:
	seed(4)
	root.size = Vector2i(1600, 900)
	set_meta("match_config", {"map": "island", "players": 4, "nation": 0, "style": "standard", "fog": false, "opening": "light", "country": true, "progression": true})
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://beginner_guide.cfg"))
	change_scene_to_file("res://world.tscn")
	for i in range(15000):
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true: break
	w = current_scene
	w.start_match("normal")
	if w.menu != null and w.menu.get("_root") != null: w.menu._root.hide()
	hud = w.hud
	hud.show()
	Kit.quiet(w, ["levels", "support", "defcon"])
	w.set_physics_process(false)
	ui = hud.zoom_ui
	w.cam_focus = w.start
	w.economy.tick()
	w.all_screens = false
	hud.openings.reset()
	await rise(90.0)

	print("== the frame never moves")
	var frame := standing()
	for word in ["Money", "Food", "Iron", "Oil", "Silicon", "Uranium", "Gas", "Army", "People"]:
		var chip: Array = (hud._chips.values() + hud._extra.values()).filter(func(c): return c[-1].find_child("Word", true, false).text == word)
		ok(chip.size() == 1 and chip[0][-1].is_visible_in_tree(), "%s has its name beside the figure" % word)
	for step in [330.0, w.max_zoom()]:
		await rise(step)
		ok(standing() == frame, "at %d m every figure and every key stands where it stood" % int(step))
	await rise(90.0)
	hud.set_production_open(true)
	await settle()
	ok(standing() == frame, "nor does the build list move them")
	hud.set_production_open(false)
	var money: float = w.economy.res.money
	for amount in [0.0, 87.0, 4321.0, 98765.0, 2345678.0]:
		for key in w.economy.res: w.economy.res[key] = amount
		w.economy.rates.money = -amount * 0.01
		await settle()
		ok(standing() == frame and hud._chips.uranium[2].visible, "stores of %d change no place, and an empty one stays" % int(amount))
	for key in w.economy.res: w.economy.res[key] = 300.0
	w.economy.res.money = maxf(money, 2000.0)
	w.economy.tick()
	for dims in [Vector2i(1024, 720), Vector2i(1280, 720), Vector2i(1366, 768), Vector2i(1920, 1080)]:
		root.size = dims
		await frames(3)
		await settle()
		var edge: float = hud.find_child("TimeControls", true, false).get_child(0).get_global_rect().position.x
		var last := 0.0
		for c in hud._chips.values() + hud._extra.values(): if c[-1].is_visible_in_tree(): last = maxf(last, c[-1].get_global_rect().end.x)
		if hud.strip.more.visible: last = maxf(last, hud.strip.more.get_global_rect().end.x)
		var cut: Array = hud._chips.values().filter(func(c): return c[0].get_global_rect().end.x > c[-1].get_global_rect().end.x + 1.0)
		ok(last <= edge and cut.is_empty(), "%d wide: the strip ends at %d, the clock begins at %d, and no figure is cut" % [dims.x, int(last), int(edge)])
	root.size = Vector2i(1600, 900)
	await frames(3)

	print("== the squads")
	ok(ui.battle.roster.folded and ui.battle.roster.size.y < 60.0, "their list waits behind a button (%s)" % ui.battle.roster.size)

	print("== what needs you")
	for u in w.units:
		if u.owner == 0 and u.key == "worker":
			u.build_site = null
			u.target = null
			u.build_queue = []
	await settle()
	ok(hud.needs.visible and hud.needs._rows.get_child_count() <= 3 and hud.needs._rows.get_child_count() > 0, "at most three things (%d of %d)" % [hud.needs._rows.get_child_count(), hud.needs.items.size()])
	var workers := need("workers")
	ok(not workers.is_empty() and workers.text.contains("nothing to do"), "idle workers are named: \"%s\"" % workers.get("text", ""))
	var site: Dictionary = w.place_building("market", w.test_site("market", w.start), 0, false)
	workers.do.call()
	ok(w.units.any(func(u): return u.owner == 0 and u.key == "worker" and is_same(u.build_site, site)), "\"Put them to work\" sends them to an unfinished building")
	for u in w.units: if u.key == "worker": u.build_site = null
	site.built = true
	site.progress = 1.0
	hud.needs.press("workers") if not hud.needs.items.filter(func(i): return i.key == "workers").is_empty() else hud.put_idle_to_work()
	ok(hud.prod_open, "with nothing to finish it opens the build list")
	hud.set_production_open(false)
	var study := need("research")
	ok(not study.is_empty() and study.text.begins_with("No research is running."), "\"%s\"" % study.get("text", ""))
	study.do.call()
	ok(hud._rs != null and hud._rs.visible, "\"Pick a discovery\" opens the research tree")
	hud.toggle_research()
	var q: RefCounted = w.disputes
	for i in range(3): q.note(1, 0, "spy")
	q.quarrels[q.key(0, 1)].heat = 80.0
	q.quarrels[q.key(0, 1)].causes = {"spy": {"by": 0, "weight": 22.0, "until": w.game_time + 500.0, "at": "", "since": w.game_time}}
	var quarrel := need("quarrel1")
	ok(quarrel.get("text", "") == "%s is close to war with you. They caught your spies." % w.diplomacy.name_of(1), "a quarrel says what happened: \"%s\"" % quarrel.get("text", ""))
	quarrel.do.call()
	ok(is_instance_valid(hud._diplomatic_contact_screen) and hud._diplomatic_contact_screen.is_visible_in_tree(), "\"%s\" opens the talks" % quarrel.button)
	hud._diplomatic_contact_screen.hide()
	for kind in q.DEEDS.keys() + q.STANDING.keys():
		for by in [0, 1, -1]:
			q.quarrels[q.key(0, 1)].causes = {kind: {"by": by, "weight": 20.0, "until": w.game_time + 500.0, "at": "", "since": 0.0}}
			var said: String = q.why(0, 1)
			if said.length() < 8 or said.contains("%") or not said.ends_with("."): ok(false, "no sentence for %s by %d: \"%s\"" % [kind, by, said])
	q.quarrels[q.key(0, 1)].heat = 5.0
	w.economy.res.food = 20.0
	w.economy.rates.food = -1.0
	ok(need("food").text.contains("0:20"), "\"%s\"" % need("food").text)
	hud.needs.sync()
	ok(hud.needs._shown[0].key == "food", "what cannot wait stands first")
	hud.needs.put_away("food")
	ok(hud.needs._shown.all(func(i): return i.key != "food"), "the cross puts it away for some minutes")
	w.economy.res.food = 300.0
	w.economy.tick()

	print("== six orders")
	var spot: Vector3 = w.start
	for ring in range(4, 20):
		for k in range(8):
			var p: Vector3 = w.start + Vector3(cos(k * PI / 4.0), 0, sin(k * PI / 4.0)) * ring * 8.0
			if spot == w.start and w.open_ground(p) and w.buildings.all(func(b): return b.root.position.distance_to(p) > 40.0): spot = p
	var men := [w.spawn_unit("soldier", spot, 0), w.spawn_unit("soldier", spot + Vector3(3, 0, 0), 0), w.spawn_unit("tank", spot + Vector3(8, 0, 0), 0)]
	pick(men)
	await rise(80.0)
	var main: Array = ui.battle._orders.get_children().filter(func(b): return b.visible)
	ok(main.size() == 6, "six orders for a mixed group: %s" % ", ".join(PackedStringArray(main.map(func(b): return b.text))))
	ok(ui.battle._trays.values().all(func(t): return not t.visible), "nothing else until a tray is opened")
	var all := []
	for tray in ["leave", "fortify", "more"]:
		ui.battle._main[tray].pressed.emit()
		await settle()
		var inside: Array = ui.battle._trays[tray].get_children().filter(func(b): return b.is_visible_in_tree())
		all += inside.map(func(b): return b.text)
		ok(inside.size() > 1 and inside.all(func(b): return Rect2(Vector2.ZERO, Vector2(1600, 900)).encloses(b.get_global_rect())), "%s: %s" % [tray, ", ".join(PackedStringArray(inside.map(func(b): return b.text)))])
	ok(all.size() >= 16, "every other order is one click away (%d)" % all.size())
	ok(ui.battle._trays.values().filter(func(t): return t.visible).size() == 1, "one tray at a time")
	ui.battle.open_tray("")
	hud._commands["Attack-move"].pressed.emit()
	ok(w.order_mode == "attack", "Attack asks for a place")
	w.order_mode = ""
	w.order_move(men, spot + Vector3(30, 0, 0))
	ui.battle._main.hold.pressed.emit()
	ok(men.all(func(u): return u.target == null), "Hold stops them")
	w.soldiers.screens_at(spot, 0, 40.0)
	ui.battle._main.cover.pressed.emit()
	ok(men[2].target == null, "Take cover moves the infantry only")
	ok(w.drills.take_cover([men[2]]) == 0, "and a tank alone has none to take")
	for key in [[KEY_Q, "suppress"], [KEY_E, "bound"], [KEY_F, "flank"], [KEY_R, "assault"], [KEY_C, "breach"]]:
		w.order_mode = ""
		ui.battle.key(key[0])
		ok(w.order_mode == "drill:" + key[1], "%s still arms its drill" % OS.get_keycode_string(key[0]))
	w.order_mode = ""
	var worker: Array = w.units.filter(func(u): return u.owner == 0 and u.key == "worker").slice(0, 1)
	pick(worker)
	await settle()
	ok(ui.battle.bar.visible and not hud._commands["Attack-move"].visible and ui.battle._main.fortify.visible, "a worker is offered what a worker can do")
	var hq = w.world_view.capital(0)
	w.select_building(site)
	site.hp = site.max_hp * 0.5
	await settle()
	ok(not ui.battle.bar.visible and hud._commands["Demolish"].is_visible_in_tree() and hud._commands["Repair"].is_visible_in_tree(), "a building keeps Repair and Demolish on its card")
	pick(men)
	await settle()
	ui.battle.open_tray("fortify")
	ok(hud._commands["Take down"].get_parent() == ui.battle._trays.fortify and hud._commands["Repair"].get_parent() == ui.battle._trays.more, "the troops have Take down with Fortify, and Repair again")
	pick([])
	await settle()

	print("== why?")
	for key in w.economy.RESOURCES:
		var c: Dictionary = hud._why.figures.explain(key)
		var sum := 0.0
		for p in c.parts: sum += float(p[1])
		ok(absf(sum - float(w.economy.rates[key])) < 0.03 and c.parts.all(func(p): return p[0] != "Everything else"), "%s: %d parts add up to %.2f" % [c.title, c.parts.size(), sum])
	var happy: Dictionary = hud._why.figures.explain("happiness")
	var total := 0.0
	for p in happy.parts: total += float(p[1])
	ok(absf(clampf(total, 0.0, 100.0) - w.economy.happiness) < 0.6, "Happiness: %d parts add up to %.1f (shown %.1f)" % [happy.parts.size(), total, w.economy.happiness])
	w.research.tick(1.0)
	var points: Dictionary = hud._why.figures.explain("research")
	total = 0.0
	for p in points.parts: total += float(p[1])
	ok(absf(total - w.research.rate) < 0.03, "Research: %.2f of %.2f" % [total, w.research.rate])
	var held: Dictionary = hud._why.figures.explain("approval")
	total = 0.0
	for p in held.parts: total += float(p[1])
	ok(absf(total - w.politics.approval(0)) < 0.1, "Political support: %.1f of %.1f" % [total, w.politics.approval(0)])
	for key in ["army", "citizens", "support", "defcon", "land", "missiles", "capital", "influence", "credibility", "election"]:
		var c: Dictionary = hud._why.figures.explain(key)
		ok(not c.is_empty() and str(c.about).length() > 20 and c.title != "", "%s: %s, %s" % [key, c.get("title", ""), c.get("value", "")])
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	hud._chips.food[2].gui_input.emit(click)
	await frames(3)
	ok(hud._why.visible and texts(hud._why).contains("Your people eat"), "a click on Food opens its card under it")
	ok(Rect2(Vector2.ZERO, Vector2(1600, 900)).encloses(hud._why.get_global_rect()), "on the screen (%s)" % hud._why.get_global_rect())
	hud.close_windows()
	ok(not hud._why.visible, "Esc closes it")
	root.size = Vector2i(1280, 720)
	await frames(3)
	await settle()
	ok(hud.strip.more.visible, "a small screen keeps the rest under More")
	hud.why("", hud.strip.more)
	await frames(2)
	ok(hud.strip.hidden().all(func(k): return texts(hud._why).contains(hud.strip.NATION.filter(func(n): return n[0] == k)[0][2])), "and More lists them all: %s" % ", ".join(PackedStringArray(hud.strip.hidden())))
	hud._why.close()
	root.size = Vector2i(1600, 900)
	await frames(3)

	print("== screens that open")
	var o: RefCounted = hud.openings
	var told := []
	ok(not hud._screen_buttons.intel.visible or w.economy.standing("intelAgency") > 0, "Intelligence is not in the rail on the first day")
	if not o.open("intel"):
		hud.toggle_panel("intel")
		ok(hud.side_mode != "intel", "and its key says when it opens")
	hud.toggle_panel("defence", true)
	ok(not texts(hud._side_rows).contains("Nuclear|") and texts(hud._side_rows).contains("Opens later"), "Defence says what is still to come")
	hud.close_windows()
	var before := standing()
	o._started = true
	w.research.era = 1
	o.update(9.0)
	await settle()
	ok(hud._screen_buttons.intel.visible, "it joins the rail in the Regional Era")
	var after := standing()
	ok(before.keys().all(func(k): return after[k] == before[k]), "and nothing else moved")
	var said: Array = w.sitrep.events.filter(func(e): return str(e.text).begins_with("New screen: Intelligence")) if w.sitrep != null else []
	ok(not said.is_empty(), "one line says so")
	w.research.era = 0
	o.reset()
	w.all_screens = true
	ok(o.SCREENS.keys().all(func(k): return o.open(k)), "the setting shows everything from the start")
	w.all_screens = false

	print("== first steps")
	hud.start_guide(true)
	var guide: Node = hud._guide
	ok(guide.steps.size() == 8 and guide.steps[0][0] == "See what you live on", "a standing country begins with what it has")
	ok(guide.steps.all(func(s): return not str(s[1]).contains("top bar")), "and is sent to the left edge, where the buttons are")
	guide._take_action()
	guide._process(1.0)
	ok(guide.step == 1 and hud._why.visible, "the first button opens the card on money")
	hud._why.close()
	guide._take_action()
	ok(hud.prod_open, "the second one opens the build list")
	hud.set_production_open(false)
	var new_one: Dictionary = w.place_building("farm", w.test_site("farm", w.start), 0, false)
	guide._process(1.0)
	ok(guide.step == 2, "a new site is noticed")
	new_one.built = true
	guide._process(1.0)
	w.research.queue.append(w.research.discoveries.keys().filter(func(k): return w.research.available(k))[0])
	guide._process(1.0)
	ok(guide.step == 4, "and so are a finished building and a discovery (step %d)" % guide.step)
	guide._take_action()
	guide._process(1.0)
	ok(guide.step == 5 and not hud._selected_units().is_empty(), "a squad is shown and chosen")
	guide.close()
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://beginner_guide.cfg"))
	print("CLARITY PASS (%d passed)" % passed if failed == 0 else "CLARITY FAIL (%d passed, %d failed)" % [passed, failed])
	quit(0 if failed == 0 else 1)

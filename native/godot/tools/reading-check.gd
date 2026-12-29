extends SceneTree
## Text, budget and wheel (READING-2026-12-29.md):
##   godot --headless --path . --script res://tools/reading-check.gd
const UI := preload("res://scripts/ui_theme.gd")
const Budget := preload("res://scripts/budget.gd")
var w: Node
var ui: Node
var checked := 0
var failed := 0

func _initialize() -> void:
	root.size = Vector2i(1280, 800)
	seed(4)
	set_meta("match_config", {"map": "island", "players": 4, "nation": 0, "style": "standard", "fog": false, "opening": "light", "country": true, "progression": true})
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://beginner_guide.cfg"))
	change_scene_to_file("res://world.tscn")
	_run.call_deferred()

func ok(good: bool, words: String) -> void:
	checked += 1
	if not good:
		failed += 1
		print("FAIL: ", words)

func wait(n := 4) -> void:
	for i in n: await process_frame

func shown(node: Node, kind: String) -> Array:
	return node.find_children("*", kind, true, false).filter(func(c): return c.is_visible_in_tree())

func press(at: Node, name: String) -> bool:
	var b: Button = at.find_child(name, true, false)
	if b == null or b.disabled: return false
	b.pressed.emit()
	return true

func wheel(at: Vector2, button := MOUSE_BUTTON_WHEEL_DOWN) -> void:
	var move := InputEventMouseMotion.new()
	move.position = at
	move.global_position = at
	root.push_input(move, true)
	await wait(2)
	for i in 12:
		for down in [true, false]:
			var e := InputEventMouseButton.new()
			e.button_index = button
			e.position = at
			e.global_position = at
			e.pressed = down
			root.push_input(e, true)
	await wait(2)

func _run() -> void:
	for i in 15000:
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true: break
	w = current_scene
	w.start_match("normal")
	if w.menu != null and w.menu.get("_root") != null: w.menu._root.hide()
	ui = w.hud
	ui.show()
	w.all_screens = true
	await wait(60)
	await _sums()
	print("sums done")
	await _choices()
	print("choices done")
	await _wheel()
	print("wheel done")
	await _text()
	print("READING_CHECK %s: %d checked, %d failed" % ["PASS" if failed == 0 else "FAIL", checked, failed])
	quit(0 if failed == 0 else 1)

# ---------------------------------------------------------------- the money adds up

func _sums() -> void:
	var sum := 0.0
	for l in Budget.lines(w): sum += float(l[1])
	ok(absf(sum - Budget.net(w)) < 0.03, "the lines add up to what is left (%.3f and %.3f)" % [sum, Budget.net(w)])
	# What the budget says is what the treasury does: nothing is bought, so half a minute of it must agree.
	w.politics.set_budget("army", 1)
	w.politics.set_budget("research", 1)
	w.politics.state[0].debt = 500.0
	w.works.rate = 0.1
	w.economy.res.money = 2000.0
	w.espionage.scandal_until = w.espionage.clock + 600.0
	w.towns.of(w.towns.halls(0)[0]).decrees["market"] = w.game_time + 600.0
	await process_frame
	paused = false
	w.set_speed(4.0)
	var from: float = w.game_time
	var money: float = w.economy.res.money
	var said := 0.0
	var last := from
	var stop := Engine.get_process_frames() + 20000
	while w.game_time - from < 30.0 and Engine.get_process_frames() < stop:
		var rate := Budget.net(w)
		await process_frame
		said += rate * (w.game_time - last)
		last = w.game_time
	var did: float = w.economy.res.money - money
	w.set_speed(1.0)
	ok(w.game_time - from >= 30.0, "half a minute was played (%.1f)" % (w.game_time - from))
	ok(absf(did - said) < maxf(6.0, absf(said) * 0.15), "half a minute: the budget said %.1f and the treasury moved %.1f" % [said, did])
	ok(Budget.net(w) < float(w.economy.rates.money), "what the state spends is taken off the income")
	ui.strip.refresh()
	ok(ui._chips.money[1].text.contains("%.1f" % absf(Budget.net(w))) or absf(Budget.net(w)) >= 100.0, "the strip shows what is left (%s, %.2f)" % [ui._chips.money[1].text, Budget.net(w)])
	for words in ["Paying back your debt", "The spy scandal", "Your orders in the towns"]:
		ok(Budget.lines(w).any(func(l): return l[0] == words), "the budget names: " + words)
	w.politics.state[0].debt = 0.0
	w.espionage.scandal_until = 0.0
	w.works.rate = 0.0

# ---------------------------------------------------------------- the screen

func _choices() -> void:
	ui.open_works("budget")
	await wait(6)
	var side: Node = ui._side_rows
	ok(side.find_child("Sums", true, false) != null and side.find_child("Choices", true, false) != null, "the budget opens")
	for key in ["taxes", "army", "welfare", "infrastructure", "research", "intelligence", "aid", "regions"]:
		ok(side.find_child("Choice_" + key, true, false) != null, "one row for " + key)
	w.politics.set_budget("army", 0)
	ui.refresh_side()
	await wait(6)
	var before := Budget.net(w)
	ok(press(ui._side_rows.find_child("Choice_army", true, false), "More") and int(w.politics.state[0].budget.army) == 1, "+ spends more on the army")
	ok(Budget.net(w) < before - 0.1, "and less is left")
	await wait(6)
	ok(press(ui._side_rows.find_child("Choice_taxes", true, false), "More") and w.economy.tax_policy == "Levy", "+ raises the taxes")
	await wait(6)
	var share: float = w.regions.rate()
	ok(press(ui._side_rows.find_child("Choice_regions", true, false), "Less") and w.regions.rate() < share, "- gives the regions less")
	w.economy.tax_policy = "Standard"
	for l in w.politics.BUDGET: w.politics.set_budget(l, 2)
	var poor := Budget.net(w)
	ok(poor < 0.0, "everything at the most costs more than comes in")
	var did := Budget.balance(w)
	ok(Budget.net(w) > poor and did.begins_with("Done"), "the state spends less when asked: " + did)
	for l in w.politics.BUDGET: w.politics.set_budget(l, 0)

# ---------------------------------------------------------------- the wheel

func _wheel() -> void:
	ui.open_works("budget")
	await wait(8)
	var list: Control = ui._side_rows
	while not list is ScrollContainer: list = list.get_parent()
	list.scroll_vertical = 100000
	await wait()
	var zoom: float = w.cam_dist_target
	await wheel(list.get_global_rect().get_center())
	ok(is_equal_approx(w.cam_dist_target, zoom), "a list at its end keeps the wheel to itself")
	await wheel(list.get_global_rect().position + Vector2(60, -20))
	ok(is_equal_approx(w.cam_dist_target, zoom), "so does the title of a window")
	ui._show_side("")
	await wait()
	var free := Vector2(560, 560)
	await wheel(free)
	ok(not is_equal_approx(w.cam_dist_target, zoom), "over the map the wheel still zooms")
	await wheel(free, MOUSE_BUTTON_WHEEL_UP)

# ---------------------------------------------------------------- the letters

func _text() -> void:
	for pair in [["WORLD NEWS: refugees flee", "World news: refugees flee"], ["CRISIS WITH France", "Crisis with France"], ["UN SECURITY COUNCIL: a vote", "UN Security Council: a vote"],
			["MAN SV", "MAN SV"], ["HIMARS", "HIMARS"], ["KM-SAM II and Patriot", "KM-SAM II and Patriot"], ["NO MONEY", "No money"]]:
		ok(UI.calm(pair[0]) == pair[1], "%s reads %s" % [pair[0], UI.calm(pair[0])])
	for size in [Vector2i(1024, 768), Vector2i(1280, 720), Vector2i(1920, 1080)]:
		root.size = size
		await wait(6)
		for page in ["", "works", "market", "diplomacy", "territory", "defence", "intel", "un"]:
			if page == "works": ui.open_works("budget")
			elif page != "": ui.toggle_panel(page, true)
			await wait(6)
			for l: Label in shown(ui, "Label"):
				if l.text.strip_edges() == "" or l.name == "Key": continue
				var px: int = l.get_theme_font_size("font_size")
				if px < 13: ok(false, "%s: \"%s\" is set in %d" % [page, l.text.left(40), px])
			for b: Button in shown(ui, "Button"):
				if b.text == "" or b.icon != null: continue
				var need: float = b.get_theme_font("font").get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, b.get_theme_font_size("font_size")).x
				if b.autowrap_mode == TextServer.AUTOWRAP_OFF and need > b.size.x + 1.0: ok(false, "%s at %s: \"%s\" is cut (%d of %d)" % [page, size, b.text, b.size.x, need])
			var screen: Rect2 = root.get_visible_rect()
			if page != "":
				var win: Control = ui._side_rows
				while win != null and not win is PanelContainer: win = win.get_parent() as Control
				if win != null: ok(screen.encloses(win.get_global_rect()), "%s at %s stays on the screen" % [page, size])
			checked += 1
		ui._show_side("")

extends Control
## The Cabinet (Tab, or the Cabinet button): the whole state at a glance, as a
## head of government sees it at the morning briefing. Each ministry has a
## large tile in its own colour (ui_theme.gd MINISTRY): the Treasury, the
## People, the Armed Forces, Research, Foreign Affairs, Territory,
## Intelligence and the National Power. A tile's button opens its ministry.
## Figures refresh every half second while the Cabinet is open.

const Budget := preload("res://scripts/budget.gd")
const BudgetPanel := preload("res://scripts/budget_panel.gd")
const Live := preload("res://scripts/live.gd")
const UI := preload("res://scripts/ui_theme.gd")
const Gallery := preload("res://scripts/leader_gallery.gd")
const Factions := preload("res://scripts/factions.gd")
var hud: Node
var world: Node
var _grid: GridContainer
var _head: HBoxContainer
var _refresh := 0.0

## A small chart of a figure over the last minutes (hud.history), in a ministry's colour.
class Sparkline extends Control:
	var points: Array = []
	var colour := Color.WHITE
	func _draw() -> void:
		var w := size.x
		var h := size.y
		draw_rect(Rect2(Vector2.ZERO, size), Color("181b1b"))
		for tick in range(1, 4):
			var y := h * float(tick) / 4.0
			draw_line(Vector2(0, y), Vector2(w, y), Color(colour, 0.12), 1.0)
		if points.size() < 2:
			draw_string(ThemeDB.fallback_font, Vector2(8, h * 0.6), "Charting… a point every 5 s", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 1, 1, 0.4))
			return
		var lo: float = points.min()
		var hi: float = points.max()
		if hi - lo < 0.001:
			hi = lo + 1.0
		var line := PackedVector2Array()
		for i in range(points.size()):
			line.append(Vector2(w * i / float(points.size() - 1), h - 4.0 - (h - 8.0) * (float(points[i]) - lo) / (hi - lo)))
		var area := line.duplicate()
		area.append(Vector2(w, h))
		area.append(Vector2(0, h))
		draw_colored_polygon(area, Color(colour, 0.18))
		draw_polyline(line, colour, 2.0, true)
		draw_circle(line[line.size() - 1], 3.5, colour)

## The chart of `key` from the HUD's history, with its span.
func _spark(parent: Control, key: String, accent: Color, caption: String) -> void:
	var points: Array = hud.history.get(key, [])
	var chart := Sparkline.new()
	chart.name = "Chart_" + key
	chart.points = points.duplicate()
	chart.colour = accent.lightened(0.2)
	chart.custom_minimum_size = Vector2(0, 46)
	chart.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(chart)
	_label(parent, "%s, the last %d min" % [caption, maxi(1, ceili(points.size() * 5.0 / 60.0))], 11, UI.MUTED)

func setup(hud_node: Node) -> void:
	hud = hud_node
	world = hud.world
	name = "Cabinet"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	shade.color = Color(0.045, 0.050, 0.050, 0.985)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 36)
	margin.add_theme_constant_override("margin_right", 52)   # clear of the scroll bar
	margin.add_theme_constant_override("margin_top", 64)
	margin.add_theme_constant_override("margin_bottom", 24)
	add_child(margin)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	margin.add_child(scroll)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 18)
	scroll.add_child(column)
	_head = HBoxContainer.new()
	_head.add_theme_constant_override("separation", 18)
	column.add_child(_head)
	_grid = GridContainer.new()
	_grid.add_theme_constant_override("h_separation", 16)
	_grid.add_theme_constant_override("v_separation", 16)
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_child(_grid)
	visible = false

func open() -> void:
	visible = true
	refresh()

func close() -> void:
	visible = false

func _process(delta: float) -> void:
	if not visible:
		return
	_refresh += delta
	if _refresh >= 0.5:
		_refresh = 0.0
		refresh()

# ---------------------------------------------------------------- building blocks

func _label(parent: Control, text: String, size := 15, colour := UI.TEXT, serif := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", UI.px(size))
	l.add_theme_color_override("font_color", colour)
	if serif: l.add_theme_font_override("font", UI.serif(600))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

## A ministry's tile: a raised plate with a band of its colour across the top.
func _tile(key: String, title: String, icon: String, action_text: String, action: Callable) -> VBoxContainer:
	var accent: Color = UI.ministry(key)
	var tile := PanelContainer.new()
	tile.name = "Tile_" + key
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile.custom_minimum_size = Vector2(330, 250)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(Color("272d2c"), 0.97)
	style.border_color = accent
	style.border_width_top = 6
	style.border_width_left = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.set_corner_radius_all(2)
	style.shadow_color = Color(0, 0, 0, 0.45)
	style.shadow_size = 10
	style.content_margin_left = 18
	style.content_margin_right = 18
	style.content_margin_top = 14
	style.content_margin_bottom = 14
	tile.add_theme_stylebox_override("panel", style)
	_grid.add_child(tile)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	tile.add_child(col)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	col.add_child(top)
	var badge := PanelContainer.new()
	var round := StyleBoxFlat.new()
	round.bg_color = Color(accent, 0.22)
	round.border_color = accent
	round.set_border_width_all(2)
	round.set_corner_radius_all(2)
	round.set_content_margin_all(7)
	badge.add_theme_stylebox_override("panel", round)
	top.add_child(badge)
	var pic := TextureRect.new()
	pic.texture = UI.icon(icon)
	pic.custom_minimum_size = Vector2(26, 26)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.modulate = accent.lightened(0.25)
	badge.add_child(pic)
	var t := _label(top, UI.caps(title), 19 if title.length() <= 12 else 16, accent.lightened(0.35), true)
	t.autowrap_mode = TextServer.AUTOWRAP_OFF
	t.clip_text = true
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if action_text != "":
		var b := Button.new()
		b.name = "Open_" + key
		b.text = action_text + "  ›"
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 15)
		b.add_theme_color_override("font_color", accent.lightened(0.45))
		b.add_theme_stylebox_override("normal", UI.box(Color(accent, 0.16), Color(accent, 0.7), 1, 6, 8.0))
		b.add_theme_stylebox_override("hover", UI.box(Color(accent, 0.32), accent.lightened(0.3), 1, 6, 8.0))
		b.add_theme_stylebox_override("pressed", UI.box(Color(accent, 0.45), accent.lightened(0.3), 1, 6, 8.0))
		b.pressed.connect(func():
			close()
			action.call())
		top.add_child(b)
	return col

## A large figure with its caption beneath.
func _figure(parent: Control, value: String, caption: String, colour := UI.CREAM) -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", -2)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(box)
	var v := _label(box, value, 30, colour, true)
	v.autowrap_mode = TextServer.AUTOWRAP_OFF
	_label(box, caption, 12, UI.MUTED)

func _figures(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)
	return row

## A labelled gauge: `value` of `most` in `colour`.
## A click on a figure says what it is made of (why_card.gd).
func _asks_why(what: Control, key: String) -> void:
	what.mouse_filter = Control.MOUSE_FILTER_STOP
	what.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	what.tooltip_text = "Click: what is it made of?"
	what.gui_input.connect(func(event):
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT: hud.why(key, what))

const WHY := {"Food": "food", "Iron": "iron", "Oil": "oil", "Silicon": "silicon", "Gas": "gas", "Happiness": "happiness", "Housing": "citizens", "War support": "support"}

func _gauge(parent: Control, caption: String, value: float, most: float, colour: Color, text := "") -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	if WHY.has(caption): _asks_why(row, WHY[caption])
	var c := _label(row, caption, 13, UI.TEXT)
	c.custom_minimum_size = Vector2(92, 0)
	c.autowrap_mode = TextServer.AUTOWRAP_OFF
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.max_value = maxf(most, 0.001)
	bar.value = clampf(value, 0.0, bar.max_value)
	bar.custom_minimum_size = Vector2(0, 12)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color("181b1b")
	bg.set_corner_radius_all(1)
	var fill := StyleBoxFlat.new()
	fill.bg_color = colour
	fill.set_corner_radius_all(1)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)
	row.add_child(bar)
	var n := _label(row, text if text != "" else "%d / %d" % [int(value), int(most)], 13, UI.CREAM)
	n.custom_minimum_size = Vector2(96, 0)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	n.autowrap_mode = TextServer.AUTOWRAP_OFF

func _rate(v: float) -> String:
	return "%s%.1f/s" % ["+" if v >= 0.0 else "", v]

# ---------------------------------------------------------------- the briefing

func refresh() -> void:
	if world == null or world.economy == null:
		return
	var shown := [_head, _grid]
	_head = Live.page(_head)
	_grid = Live.page(_grid)
	var width: float = get_viewport().get_visible_rect().size.x
	_grid.columns = 4 if width >= 1500.0 else (3 if width >= 1100.0 else 2)
	_header()
	_treasury()
	_people()
	_civil_policy()
	_civil_affairs()
	_world()   # world news: the crises that reach your economy
	_victory()   # paths to victory
	_forces()
	_research()
	_foreign()
	_territory()
	_intelligence()
	_power()
	shown[1].columns = _grid.columns
	Live.turn(shown[0], _head)
	Live.turn(shown[1], _grid)
	_head = shown[0]
	_grid = shown[1]

func _header() -> void:
	var me: Dictionary = world.map.nations[0]
	var colour := Color(str(me.get("color", "#cdb584")))
	var frame := PanelContainer.new()
	var ring := StyleBoxFlat.new()
	ring.bg_color = Color("181b1b")
	ring.border_color = colour
	ring.set_border_width_all(3)
	ring.set_corner_radius_all(2)
	ring.set_content_margin_all(3)
	frame.add_theme_stylebox_override("panel", ring)
	_head.add_child(frame)
	var face := TextureRect.new()
	face.custom_minimum_size = Vector2(112, 112)
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var leader: String = str(me.get("people", {}).get("president", ""))
	face.texture = Gallery.face(leader, 1.0)
	frame.add_child(face)
	var names := VBoxContainer.new()
	names.add_theme_constant_override("separation", 2)
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_head.add_child(names)
	_label(names, "The Cabinet", 14, UI.GOLD, true)
	var n := _label(names, str(me.get("name", "")).split(" · ")[0], 40, colour.lightened(0.35), true)
	n.autowrap_mode = TextServer.AUTOWRAP_OFF
	_label(names, leader, 17, UI.CREAM)
	var r: Node = world.research
	if r != null:
		_label(names, "%s  ·  year %d  ·  %s" % [r.eras[r.era].name, preload("res://scripts/daylight.gd").year(world.game_time), preload("res://scripts/daylight.gd").season_name(world.game_time)], 14, UI.MUTED)
	var eco: Node = world.economy
	var chips := HBoxContainer.new()
	chips.add_theme_constant_override("separation", 12)
	chips.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_head.add_child(chips)
	for c in [["Treasury", "$" + hud.compact_number(eco.res.get("money", 0.0)), "economy"], ["Income", BudgetPanel.dollars(Budget.net(world)), "economy"],
			["Happiness", "%d%%" % int(eco.happiness), "people"], ["Army", "%d / %d" % [eco.pop_used, eco.pop_cap], "military"]]:
		var chip := PanelContainer.new()
		chip.add_theme_stylebox_override("panel", UI.box(Color(UI.ministry(c[2]), 0.14), Color(UI.ministry(c[2]), 0.75), 1, 8, 12.0))
		chips.add_child(chip)
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", -2)
		chip.add_child(box)
		var v := _label(box, c[1], 26, UI.CREAM, true)
		v.autowrap_mode = TextServer.AUTOWRAP_OFF
		var cap := _label(box, c[0], 12, UI.ministry(c[2]).lightened(0.3))
		cap.autowrap_mode = TextServer.AUTOWRAP_OFF
		_asks_why(chip, {"Treasury": "money", "Income": "money", "Happiness": "happiness", "Army": "army"}[c[0]])
	var shut := Button.new()
	shut.name = "CloseCabinet"
	shut.text = "Close  (Tab)"
	shut.focus_mode = Control.FOCUS_NONE
	shut.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	shut.custom_minimum_size = Vector2(120, 44)
	shut.pressed.connect(close)
	_head.add_child(shut)

func _treasury() -> void:
	var eco: Node = world.economy
	var col := _tile("economy", "Treasury", "money", "World market", func(): hud.toggle_panel("market", true))
	var row := _figures(col)
	_figure(row, "$" + hud.compact_number(eco.res.get("money", 0.0)), "in the treasury", UI.ministry("economy").lightened(0.4))
	var rate: float = Budget.net(world)
	_figure(row, BudgetPanel.dollars(rate), "left each second", UI.GOOD if rate >= 0.0 else UI.BAD)
	_spark(col, "money", UI.ministry("economy"), "Treasury")
	for r in [["food", "Food", Color("8fd16a")], ["iron", "Iron", Color("a9b8c8")], ["oil", "Oil", Color("4fb3a8")], ["silicon", "Silicon", Color("7fd3f0")], ["gas", "Gas", Color("f0a65a")]]:
		var cap: float = float(eco.caps.get(r[0], 0.0))
		if cap > 0.0:
			_gauge(col, r[1], float(eco.res.get(r[0], 0.0)), cap, r[2], "%s  %s" % [hud.compact_number(eco.res.get(r[0], 0.0)), _rate(eco.rates.get(r[0], 0.0))])

func _civil_policy() -> void:
	var eco: Node = world.economy
	var col := _tile("civil_policy", "Taxes and programmes", "citizens", "Budget", func():
		close()
		hud.open_works("budget"))
	_label(col, "Taxes", 16, UI.CREAM, true)
	var row := HFlowContainer.new()
	col.add_child(row)
	for policy: String in eco.TAX_POLICIES:
		var button := Button.new()
		button.text = Budget.TAXES[policy]
		button.toggle_mode = true
		button.button_pressed = eco.tax_policy == policy
		button.pressed.connect(func():
			eco.tax_policy = policy
			refresh())
		row.add_child(button)
	_label(col, "Low taxes: a fifth less money, happiness +8. High taxes: a quarter more money, happiness -10.", 13, UI.TEXT)
	_label(col, "Paid once", 16, UI.CREAM, true)
	if eco.programme_left > 0:
		_label(col, "%s: %d seconds left. %s" % [eco.civil_programme, eco.programme_left, eco.CIVIL_PROGRAMMES[eco.civil_programme].effect], 14, UI.TEXT)
		return
	_label(col, "One at a time. You pay when it starts, and it works for three minutes.", 13, UI.TEXT)
	for programme: String in eco.CIVIL_PROGRAMMES:
		var plan: Dictionary = eco.CIVIL_PROGRAMMES[programme]
		var button := Button.new()
		button.text = "%s · $%d" % [programme, plan.cost]
		button.disabled = eco.res.money < plan.cost
		button.pressed.connect(func():
			if eco.fund_programme(programme): refresh())
		col.add_child(button)
		_label(col, plan.effect, 13, UI.MUTED)

var civil_page := "Trade"
var civil_partner := 1
var civil_town := 0
var civil_lot := 20
var civil_guarantee := false
var civil_feedback := ""

func _choice(parent: Control, title: String, action: Callable) -> void:
	var button := Button.new()
	button.text = title
	button.pressed.connect(func():
		var result = action.call()
		civil_feedback = result if result is String else ""
		refresh())
	parent.add_child(button)

func _civil_affairs() -> void:
	var civil = world.economy.civil
	var col := _tile("civil_affairs", "Trade deals and towns", "citizens", "", Callable())
	var tabs := HFlowContainer.new()
	col.add_child(tabs)
	for page in ["Trade", "Towns", "Cooperation", "Reserves"]:
		_choice(tabs, page, func(): civil_page = page)
	if civil_page in ["Trade", "Cooperation"]:
		var partners := range(1, world.diplomacy.n).filter(func(i): return not world.diplomacy.defeated(i))
		if partners.is_empty():
			_label(col, "No foreign partners remain.")
			return
		if civil_partner not in partners: civil_partner = partners[0]
		_choice(col, "Partner: %s  ›" % world.diplomacy.name_of(civil_partner), func(): civil_partner = partners[(partners.find(civil_partner) + 1) % partners.size()])
	match civil_page:
		"Trade":
			if civil.contract.is_empty():
				var foreign: Dictionary = civil.active_contract(civil_partner)
				if not foreign.is_empty():
					_label(col, "%s is shipping food to %s. Delivered %d of 3 lots." % [world.diplomacy.name_of(int(foreign.seller)), world.diplomacy.name_of(int(foreign.buyer)), int(foreign.sent)])
				else:
					if civil.has_offer(civil_partner, "Food"):
						_choice(col, "Import 3 x 20 food for $%d total" % (3 * civil.price_per_lot(civil_partner, 20, civil_partner)), func(): return civil.sign(civil_partner, 20, true, true))
					_choice(col, "Shipment size: %d food  ›" % civil_lot, func(): civil_lot = 40 if civil_lot == 20 else 20)
					_choice(col, "Protect 60 food at home: %s" % ("Yes" if civil_guarantee else "No"), func(): civil_guarantee = not civil_guarantee)
					var votes: Array = civil.votes(civil_partner, civil_lot, civil_guarantee)
					_label(col, "Parliament: %d/3 in favour (%s). Two votes pass. Growers want a supplied farm, merchants a trade pact, households surplus stocks or a domestic guarantee." % [votes.size(), ", ".join(votes) if not votes.is_empty() else "none"], 13)
					_label(col, "Three lots at $%d each. First delivery paid on signing, then one every 40s. Final deadline 140s." % civil.price_per_lot(civil_partner, civil_lot), 13)
					_choice(col, "Submit supply agreement", func(): return civil.sign(civil_partner, civil_lot, civil_guarantee))
			else:
				var c: Dictionary = civil.contract
				_label(col, "%s with %s: %d/3 lots delivered. Each lot %d food for $%d. Deadline in %ds. Domestic floor %d." % ["Import" if c.get("seller", 0) != 0 else "Export", world.diplomacy.name_of(int(c.partner)), c.sent, c.lot, c.payment, maxi(0, ceili(c.deadline - world.game_time)), civil.export_floor(int(c.get("seller", 0)))], 14)
				if not c.extended and c.get("seller", 0) == 0: _choice(col, "Request 60s extension (−3 relations)", func(): return civil.extend_deadline())
				elif not c.extended and c.get("extension_requested", false): _choice(col, "Grant partner a 60s extension (-3 relations)", func(): return civil.extend_deadline())
		"Towns":
			var towns: Array = world.buildings.filter(func(b): return b.owner == 0 and b.built and not b.dead and b.def.get("settlement") != null)
			if not towns.is_empty():
				civil_town = posmod(civil_town, towns.size())
				var town: Dictionary = towns[civil_town]
				var hex: Vector2i = world.logistics.world_hex(town.root.position)
				_choice(col, "%s · hex %d, %d  ›" % [town.def.name, hex.x, hex.y], func(): civil_town = (civil_town + 1) % towns.size())
				_label(col, "One permanent investment per town. Housing adds room for 80 residents. A coastal harbour adds the trade berths of one port.", 13)
				if town.has("local_improvement"): _label(col, "Completed: " + str(town.local_improvement))
				else:
					for kind: String in civil.LOCAL_COST:
						var cost: Dictionary = civil.LOCAL_COST[kind]
						_choice(col, "%s · $%d + %d iron" % [kind, cost.money, cost.iron], func(): return civil.improve(town, kind))
		"Cooperation":
			_label(col, "Requires peace, a trade pact and +20 relations. Both treasuries contribute equally; you supply the iron.", 13)
			_label(col, "University: +1 research a second for you and faster research for your partner. Power grid: +30 MW each. Both operate while the pact holds.", 13)
			for kind: String in civil.JOINT_COST:
				var cost: Dictionary = civil.JOINT_COST[kind]
				if kind in civil.projects.get(str(civil_partner), []): _label(col, "%s · commissioned" % kind)
				else: _choice(col, "%s · $%d + %d iron" % [("Partner proposes " if civil.has_offer(civil_partner, kind) else "") + kind, cost.money, cost.iron], func(): return civil.commission(civil_partner, kind))
			_choice(col, "Survey capital-to-capital railway", func(): return _survey_rail(civil_partner))
		"Reserves":
			_label(col, "Emergency granary: %d / 120 food. Stored grain is kept out of trade and released automatically when ordinary stocks run out." % civil.reserve, 14)
			_choice(col, "Store 20 food", func(): return civil.store_food())
			_choice(col, "Release up to 20", func(): return "Released %.1f food." % civil.release_food(20))
			var food_rate := float(world.economy.rates.get("food", 0))
			if food_rate < 0:
				_label(col, "At current consumption, stocks and reserves cover about %d seconds." % floori((world.economy.res.food + civil.reserve) / -food_rate), 13)
	var note: String = civil_feedback if civil_feedback != "" else civil.last_report
	if note != "": _label(col, note, 13, UI.MUTED)

func _survey_rail(id: int) -> String:
	var civil = world.economy.civil
	var quote: Dictionary = civil.rail_quote(id)
	if quote.is_empty(): return "No land corridor between these capitals."
	if quote.money <= 0: return "These capitals already have a complete rail corridor."
	close()
	var share := floori(quote.money * 0.5)
	hud.ask("Your share is $%d and %d iron. %s pays $%d. Build the railway?" % [quote.money - share, quote.iron, world.diplomacy.name_of(id), share],
		func(): hud.notice(civil.commission(id, "Railway", quote)), func(): pass, "JOINT RAILWAY")
	return ""

func _people() -> void:
	var eco: Node = world.economy
	var col := _tile("people", "The People", "citizens", "Capital", func():
		for b in world.buildings:
			if b.owner == 0 and b.key == "hq" and not b.dead:
				world.select_building(b)
				break)
	var row := _figures(col)
	_figure(row, hud.compact_number(eco.civilians), "citizens, room for %s" % hud.compact_number(eco.civ_cap))
	_figure(row, _rate(eco.rates.get("food", 0.0)), "food", UI.GOOD if eco.rates.get("food", 0.0) >= 0.0 else UI.BAD)
	_spark(col, "citizens", UI.ministry("people"), "Citizens")
	_gauge(col, "Happiness", eco.happiness, 100.0, Color("f0c25a") if eco.happiness >= 50.0 else UI.BAD, "%d%%" % int(eco.happiness))
	_gauge(col, "Health", eco.health, 100.0, Color("6ad0a0") if eco.health >= 50.0 else UI.BAD, "%d%%" % int(eco.health))
	_gauge(col, "Housing", eco.civilians, eco.civ_cap, UI.ministry("people"))
	var front = world.get("support")
	if front != null:
		var mood: String = front.tier(0)
		_gauge(col, "War support", front.value(0), 100.0, UI.GOOD if mood == "Rallied" else (Color("f0c25a") if mood in ["Steady", "Weary"] else UI.BAD), "%d%%  %s" % [roundi(front.value(0)), mood])

func _forces() -> void:
	var eco: Node = world.economy
	var col := _tile("military", "Armed Forces", "army", "Build", func(): hud.set_production_open(true))
	var mine: Array = world.units.filter(func(u): return u.owner == 0 and not u.dead and u.key != "worker")
	var counts := {"Infantry": 0, "Armour": 0, "Aircraft": 0, "Warships": 0}
	for u in mine:
		if u.get("fly", false): counts.Aircraft += 1
		elif u.get("naval", false): counts.Warships += 1
		elif u.get("vehicle", false): counts.Armour += 1
		else: counts.Infantry += 1
	var row := _figures(col)
	_figure(row, str(mine.size()), "units in service")
	var wars: Array = []
	for i in range(1, world.diplomacy.n):
		if world.diplomacy.at_war(0, i) and not world.diplomacy.defeated(i): wars.append(world.diplomacy.name_of(i).split(" · ")[0])
	_figure(row, str(wars.size()), "at war" if wars.size() != 1 else "war", UI.BAD if not wars.is_empty() else UI.GOOD)
	_spark(col, "army", UI.ministry("military"), "Units in service")
	_gauge(col, "Manpower", eco.pop_used, eco.pop_cap, UI.ministry("military"))
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 14)
	col.add_child(line)
	for k in counts:
		var c := _label(line, "%s %d" % [k, counts[k]], 13, UI.TEXT)
		c.autowrap_mode = TextServer.AUTOWRAP_OFF
	if not wars.is_empty():
		_label(col, "At war with " + ", ".join(PackedStringArray(wars)), 13, UI.BAD)

func _research() -> void:
	var r: Node = world.research
	if r == null: return
	var col := _tile("research", "Research", "research", "Research tree", func(): hud.toggle_research())
	var row := _figures(col)
	_figure(row, str(r.completed_count()), "discoveries made", UI.ministry("research").lightened(0.4))
	_figure(row, "+%.1f" % r.rate, "points a second")
	_label(col, "Now: " + (r.status_of(r.queue[0]) if not r.queue.is_empty() else "nothing in development"), 13, UI.CREAM)
	_spark(col, "research", UI.ministry("research"), "Discoveries")
	if r.era + 1 < r.eras.size():
		_label(col, "Towards the %s:" % r.eras[r.era + 1].name, 13, UI.MUTED)
		for need in r.era_requirements(r.era + 1).slice(0, 3):
			_gauge(col, str(need[0]), float(need[1]), float(need[2]), UI.ministry("research"), ("%d%%" % int(float(need[1]) * 100.0)) if float(need[2]) <= 1.0 else "")
	else:
		_label(col, "The last era is reached.", 13, UI.GOOD)

func _foreign() -> void:
	var d: Node = world.diplomacy
	var col := _tile("diplomacy", "Foreign Affairs", "diplomacy", "Diplomacy", func(): hud.toggle_panel("diplomacy", true))
	for i in range(1, d.n):
		if d.defeated(i): continue
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		col.add_child(row)
		var dot := ColorRect.new()
		dot.color = Color(world.map.nations[i].color)
		dot.custom_minimum_size = Vector2(12, 12)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(dot)
		var name := _label(row, d.name_of(i).split(" · ")[0], 14, UI.CREAM)
		name.custom_minimum_size = Vector2(120, 0)
		name.autowrap_mode = TextServer.AUTOWRAP_OFF
		name.clip_text = true
		name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name.tooltip_text = name.text
		name.mouse_filter = Control.MOUSE_FILTER_PASS
		var score: float = d.rel(0, i)
		var tag := "WAR" if d.at_war(0, i) else ("ALLY" if d.allied(0, i) else ("PACT" if d.pact[0][i] else ""))
		var tone: Color = UI.BAD if tag == "WAR" else (UI.GOOD if score >= 25.0 else (UI.MUTED if score > -25.0 else Color("e0a05f")))
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.min_value = -100.0
		bar.max_value = 100.0
		bar.value = score
		bar.custom_minimum_size = Vector2(0, 10)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color("181b1b")
		bg.set_corner_radius_all(1)
		var fill := StyleBoxFlat.new()
		fill.bg_color = tone
		fill.set_corner_radius_all(1)
		bar.add_theme_stylebox_override("background", bg)
		bar.add_theme_stylebox_override("fill", fill)
		row.add_child(bar)
		var n := _label(row, ("%s  " % tag if tag != "" else "") + "%+d" % int(score), 13, tone)
		n.custom_minimum_size = Vector2(76, 0)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		n.autowrap_mode = TextServer.AUTOWRAP_OFF

func _territory() -> void:
	var t: Node = world.territory
	if t == null: return
	var col := _tile("territory", "Territory", "land", "Borders", func(): hud.toggle_panel("territory", true))
	var cells: int = int(t.yields(0).cells)
	var share: float = float(cells) / maxf(float(t.land_cells()), 1.0)
	var row := _figures(col)
	_figure(row, str(cells), "hexes held", UI.ministry("territory").lightened(0.4))
	_figure(row, "%d%%" % roundi(share * 100.0), "of the land")
	var towns: int = world.buildings.filter(func(b): return b.owner == 0 and not b.dead and b.key in ["hq", "cityCenter", "villageCenter"]).size()
	_label(col, "%d settlement%s" % [towns, "" if towns == 1 else "s"], 14, UI.CREAM)
	var others := []
	for i in range(1, world.diplomacy.n):
		others.append([int(t.yields(i).cells), i])
	others.sort_custom(func(a, b): return a[0] > b[0])
	for o in others.slice(0, 3):
		_gauge(col, world.diplomacy.name_of(o[1]).split(" · ")[0], float(o[0]), float(maxi(cells, others[0][0])), Color(world.map.nations[o[1]].color), str(o[0]))

func _intelligence() -> void:
	var e: Node = world.espionage
	if e == null: return
	var col := _tile("intel", "Intelligence", "intel", "Intelligence", func(): hud.toggle_panel("intel", true))
	var row := _figures(col)
	_figure(row, str(e.agents.size()), "agents", UI.ministry("intel").lightened(0.4))
	_figure(row, str(e.missions.size()), "operations under way")
	var best := []
	for k in e.network:
		best.append([float(e.network[k]), int(k)])
	best.sort_custom(func(a, b): return a[0] > b[0])
	for b in best.slice(0, 3):
		if b[1] >= 0 and b[1] < world.diplomacy.n:
			_gauge(col, world.diplomacy.name_of(b[1]).split(" · ")[0], b[0], 100.0, UI.ministry("intel"), "network %d" % int(b[0]))
	if not e.reports.is_empty():
		_label(col, "Latest: " + str(e.reports[0].get("text", "")).substr(0, 110), 12, UI.MUTED)

func _power() -> void:
	var Powers := preload("res://scripts/faction_powers.gd")
	var p: Dictionary = Powers.power_of(world, 0)
	if p.is_empty(): return
	var col := _tile("cabinet", "National Power", "sovereign", "Use it", func(): hud.toggle_panel("diplomacy", true))
	_label(col, str(p.get("name", "")), 24, UI.ministry("cabinet").lightened(0.3), true)
	_label(col, str(p.get("desc", "")), 13, UI.TEXT)
	var wait: float = Powers.ready_in(world, 0)
	_label(col, "Ready" if wait <= 0.0 else "Ready in %ds" % int(ceil(wait)), 15, UI.GOOD if wait <= 0.0 else UI.MUTED)
	for q in Powers.Policies.list(world):
		if q.by == 0: _label(col, "In force: %s%s" % [q.name, " (%s)" % world.diplomacy.name_of(q.at) if q.at >= 0 else ""], 13, UI.GOLD)

## World news: each event in force (world_events.gd), why, and what it does to you.
func _world() -> void:
	var news = world.get("events")
	var crises: Array = world.crisis.describe(0) if world.get("crisis") != null and world.crisis != null else []   # your own crises (crisis.gd)
	if news == null and crises.is_empty(): return
	var col := _tile("world", "World News", "market", "World market", func(): hud.toggle_panel("market", true))
	var lines: Array = news.summary() if news != null else []
	for c in crises:
		_label(col, "CRISIS: " + str(c.title), 17, UI.BAD, true)
		_label(col, str(c.text), 13, UI.TEXT)
	if lines.is_empty():
		if crises.is_empty():
			_label(col, "Calm: no crisis moves the markets.", 15, UI.MUTED)
		return
	for e in lines:
		_label(col, str(e.name), 17, UI.CREAM, true)
		_label(col, "Because %s. %s" % [str(e.cause), str(e.prices)], 13, UI.TEXT)
		if float(e.you) != 0.0:
			_label(col, "Your income %+d%%" % roundi(float(e.you) * 100.0), 13, UI.GOOD if float(e.you) > 0.0 else UI.BAD)
		elif str(e.why) != "":
			_label(col, str(e.why), 12, UI.MUTED)

## Paths to victory (victory.gd): where you stand, and the rival nearest each.
func _victory() -> void:
	var v = world.get("victory")
	if v == null: return
	var col := _tile("victory", "Paths to Victory", "sovereign", "Territory", func(): hud.toggle_panel("territory", true))
	for row in v.standings():
		_label(col, str(row.path), 17, UI.CREAM, true)
		_label(col, "You: " + str(row.you), 13, UI.TEXT)
		if str(row.rival) != "":
			_label(col, "Leading rival: " + str(row.rival), 13, UI.MUTED)

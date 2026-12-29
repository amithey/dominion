extends RefCounted
## The strip of figures along the top (CLARITY-2026-12-28.md). The same figures stand in the same places at every zoom level:
## a word over every number, every chip as wide as it will ever need to be, and a store that is empty says 0 instead of leaving.
## Only the width of the screen decides how many fit; the rest wait under More. A click on a figure says what it is made of
## (why_card.gd).

const UI := preload("res://scripts/ui_theme.gd")
const Budget := preload("res://scripts/budget.gd")
const RESERVED := 413.0       # the speed buttons, the era and the margins
const FACE := 44.0
const GAP := 4
const MORE := 46.0
const STORES := {"money": "Money", "food": "Food", "iron": "Iron", "oil": "Oil", "silicon": "Silicon", "uranium": "Uranium", "gas": "Gas"}
const STORE_W := 84.0
const STORE_NARROW := 58.0    # without the rate beside the stock
## [key, icon, word, width]. The first two always stand; the others by the width of the screen, in this order.
const NATION := [["army", "army", "Army", 78.0], ["citizens", "citizens", "People", 88.0],
	["happiness", "happiness", "Happiness", 88.0], ["research", "research", "Research", 88.0], ["support", "support", "War support", 98.0],
	["defcon", "defcon", "Nuclear alert", 106.0], ["land", "land", "Land", 60.0], ["missiles", "missile", "Missiles", 72.0]]
const ALWAYS := 2

var hud: Node
var world: Node
var more: Control
var _width := -1.0
var _shown := {}              # figure -> whether this width of screen has room for it

func _init(hud_node: Node) -> void:
	hud = hud_node
	world = hud.world

func build(row: HBoxContainer) -> void:
	row.add_theme_constant_override("separation", GAP)
	for key in STORES:
		var chip := _chip(row, key, key, STORES[key], STORE_W)
		var line: HBoxContainer = chip.get_meta("line")
		var rate: Label = hud._text("", 13, UI.MUTED)
		rate.add_theme_font_size_override("font_size", 13)
		rate.size_flags_vertical = Control.SIZE_SHRINK_END
		line.add_child(rate)
		hud._chips[key] = [line.get_child(0), rate, chip]
	for n in NATION:
		var chip := _chip(row, n[0], n[1], n[2], n[3])
		hud._extra[n[0]] = [chip.get_meta("line").get_child(0), chip]
	more = _chip(row, "", "menu", "More", MORE)
	more.get_meta("line").get_child(0).text = "···"
	more.tooltip_text = "The figures this screen has no room for"
	fit()

## A silhouette, a small word and under it the figure. It keeps its width whatever it says.
func _chip(row: Node, key: String, icon: String, word: String, width: float) -> Control:
	var chip := HBoxContainer.new()
	chip.name = "Figure_" + (key if key != "" else "more")
	chip.custom_minimum_size.x = width
	chip.clip_contents = true
	chip.add_theme_constant_override("separation", 3)
	chip.mouse_filter = Control.MOUSE_FILTER_STOP
	chip.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if key != "":
		var picture: TextureRect = hud._icon(icon, 18)
		picture.modulate = UI.RESOURCE_TINT.get(key, UI.CREAM)
		chip.add_child(picture)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", -5)
	stack.alignment = BoxContainer.ALIGNMENT_CENTER
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_child(stack)
	var name_line: Label = hud._text(word, 13, UI.MUTED)
	name_line.add_theme_font_size_override("font_size", 13)
	name_line.name = "Word"
	stack.add_child(name_line)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 3)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(line)
	line.add_child(hud._figure("", 16))
	chip.set_meta("line", line)
	chip.gui_input.connect(func(event):
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT: hud.why(key, chip))
	row.add_child(chip)
	return chip

## Which figures this width of screen has room for. The level, the selection and the open windows never matter here.
func fit() -> void:
	var view: float = hud.get_viewport().get_visible_rect().size.x
	if is_equal_approx(view, _width): return
	_width = view
	var room := view - RESERVED - FACE
	var first := 0.0
	for i in range(ALWAYS): first += float(NATION[i][3]) + GAP
	var rates: bool = STORES.size() * (STORE_W + GAP) + first <= room
	for key in STORES:
		hud._chips[key][1].visible = rates
		hud._chips[key][2].custom_minimum_size.x = STORE_W if rates else STORE_NARROW
		hud._chips[key][2].find_child("Word", true, false).add_theme_font_override("font", UI.font(400) if rates else UI.narrow(500))   # a small screen: the narrow letters, not smaller ones
	room -= STORES.size() * ((STORE_W if rates else STORE_NARROW) + GAP) + first
	var rest := 0.0
	for i in range(ALWAYS, NATION.size()): rest += float(NATION[i][3]) + GAP
	var all := rest <= room
	if not all: room -= MORE + GAP
	var full := false
	for i in range(NATION.size()):
		var fits := i < ALWAYS or all
		if not fits and not full:
			room -= float(NATION[i][3]) + GAP
			full = room < 0.0
			fits = not full
		_shown[NATION[i][0]] = fits
		hud._extra[NATION[i][0]][1].visible = fits
	more.visible = not all

func has_room(key: String) -> bool:
	return bool(_shown.get(key, true))

## The figures that wait under More.
func hidden() -> Array:
	return NATION.filter(func(n): return not has_room(n[0])).map(func(n): return n[0])

static func rate_text(rate: float) -> String:
	if absf(rate) < 0.05: return "0"
	var sign := "+" if rate > 0.0 else "-"
	var size := absf(rate)
	return sign + ("%.1f" % size if size < 10.0 else ("%d" % roundi(size) if size < 1000.0 else "%.1fk" % (size / 1000.0)))

func refresh() -> void:
	fit()
	var e: Node = hud.economy
	for r in hud.RESOURCES:
		var key: String = r[0]
		var parts: Array = hud._chips[key]
		var rate: float = e.rates.get(key, 0.0) if key != "money" else Budget.net(world)   # (what is left after everything is paid)
		var have: float = e.res.get(key, 0.0)
		var cap: float = float(e.caps.get(key, INF)) if key != "money" else INF
		var none := have < 0.5 and absf(rate) < 0.01
		parts[0].text = hud.compact_number(have)
		_ink(parts[0], Color("f0b25a") if have >= cap * 0.9 else (UI.MUTED if none else UI.CREAM))
		parts[1].text = rate_text(rate)
		_ink(parts[1], UI.GOOD if rate >= 0.05 else (UI.BAD if rate <= -0.05 else UI.MUTED))
		parts[2].tooltip_text = "%s\nStock %d%s, %s%.1f per second. Click: why?" % [r[2], int(have), (" of %d" % int(cap)) if cap < INF else "", "+" if rate >= 0.0 else "", rate]
	_say("army", "%d/%d" % [e.pop_used, e.pop_cap], UI.BAD if e.pop_used >= e.pop_cap else UI.CREAM, "Soldiers against the housing for them. Click: why?")
	_say("citizens", "%s/%s" % [hud.compact_number(int(e.civilians)), hud.compact_number(int(e.civ_cap))], UI.CREAM, "Your people against the homes they have. Click: why?")
	_say("happiness", "%d%%" % roundi(e.happiness), UI.CREAM if e.happiness >= 45.0 else UI.BAD, "How content your people are with their lives. Below 45 their number stops growing. Click: why?")
	if world.research: _say("research", "%s %s" % [hud.compact_number(world.research.points), rate_text(world.research.rate)], UI.CREAM, "Research points and what comes in each second. Click: why?")
	if world.territory: _say("land", str(world.territory.yields(0).cells), UI.CREAM, "Hexes of land you hold. Click: why?")
	if world.support != null:
		var mood: String = world.support.tier(0)
		_say("support", "%d%%" % roundi(world.support.value(0)), UI.GOOD if mood == "Rallied" else (UI.CREAM if mood == "Steady" else (Color("e8b26a") if mood == "Weary" else UI.BAD)),
			"How far your people back the war: %s. Click: why?" % mood.to_lower())
	if world.get("defcon") != null:
		var level: int = world.defcon.level()
		_say("defcon", world.defcon.word(level), [Color("ff5a4a"), Color("ff5a4a"), Color("f08a4b"), Color("e8c66a"), Color("9fd0e8"), UI.CREAM][level],
			"The world's nuclear alert: %s (DEFCON %d). %s Click: why?" % [world.defcon.WORDS[level], level, world.defcon.DESC[level]])
	var m = world.missiles
	if m != null: _say("missiles", "%d/%d" % [m.stored("conventional", true), m.capacity()], UI.CREAM if m.capacity() > 0 else UI.MUTED, "Missiles in store against the room for them. Click: why?")

func _say(key: String, text: String, colour: Color, tip: String) -> void:
	var parts: Array = hud._extra[key]
	parts[0].text = text
	_ink(parts[0], colour)
	parts[1].tooltip_text = tip

func _ink(l: Label, colour: Color) -> void:
	if not l.has_theme_color_override("font_color") or l.get_theme_color("font_color") != colour: l.add_theme_color_override("font_color", colour)

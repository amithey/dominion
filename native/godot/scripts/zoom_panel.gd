extends PanelContainer
## A panel of the interface that belongs to one zoom level (zoom_interface.gd): a titled column of rows that scrolls when the
## screen is short, rebuilt only when what it shows has changed. The levels' panels extend it.

const UI := preload("res://scripts/ui_theme.gd")
const Live := preload("res://scripts/live.gd")
const GAP := 12.0

var world: Node
var hud: Node
var width := 300.0
var right := false          # stands on the right edge
var tier := 0               # the zoom level it belongs to, for the colour of its captions
var rows: VBoxContainer     # where the rows are written: on a spare page until fit() carries them over (live.gd)
var _real: VBoxContainer
var folded := false         # only its title shows: a click on it opens the rows
var said := ""              # the last answer to a button, shown at the foot
var _scroll: ScrollContainer
var _title: Label
var _arrow: Label
var _signature := ""

func setup(hud_node: Node, title: String, ministry := "diplomacy") -> void:
	hud = hud_node
	world = hud.world
	visible = false
	add_theme_stylebox_override("panel", UI.plate(Color(UI.PANEL_TOP, 0.95), Color(UI.PANEL_LOW, 0.95), UI.TRIM, 0.0, UI.LIFT, Color(0, 0, 0, 0), 0, 8))
	hud.add_child(self)
	hud._windows.obstacles.append(self)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	add_child(column)
	var head := PanelContainer.new()
	head.add_theme_stylebox_override("panel", UI.ministry_band(ministry))
	column.add_child(head)
	var line_ := HBoxContainer.new()
	line_.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(line_)
	_title = label(line_, title, 18, UI.BRIGHT)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_arrow = label(line_, "", 16, UI.MUTED)
	head.mouse_filter = Control.MOUSE_FILTER_STOP
	head.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	head.tooltip_text = "Click to open or fold this list"
	head.gui_input.connect(func(event):
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			fold(not folded)
			accept_event())
	_title.add_theme_font_override("font", UI.serif())
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(_scroll)
	var pad := MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]: pad.add_theme_constant_override("margin_" + side, 8)
	_scroll.add_child(pad)
	rows = VBoxContainer.new()
	rows.add_theme_constant_override("separation", 5)
	pad.add_child(rows)
	_real = rows

func title(text: String, colour := UI.BRIGHT) -> void:
	_title.text = text
	_title.add_theme_color_override("font_color", colour)
	_arrow.text = "▸" if folded else "▾"

func fold(shut: bool) -> void:
	folded = shut
	_signature = ""
	if hud.zoom_ui != null: hud.zoom_ui.soon()

## True when the rows must be written again. Never under a held mouse button: the button would lose its click.
func stale(signature) -> bool:
	var s := str(signature) + said
	if s == _signature or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT): return false
	_signature = s
	rows = Live.page(_real)
	return true

## The page that was written becomes what is seen.
func _turn() -> void:
	if rows == _real: return
	Live.turn(_real, rows)
	rows = _real

## Between `top` and `bottom` of the screen, as tall as the rows need.
func fit(top: float, bottom: float) -> void:
	_turn()
	var view := get_viewport_rect().size
	_scroll.visible = not folded
	if folded:
		_title.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		custom_minimum_size.x = 0.0
		reset_size()
		position = Vector2(view.x - size.x - GAP if right else UI.LEFT, top)
		return
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	custom_minimum_size.x = width
	_scroll.custom_minimum_size.y = clampf(rows.get_combined_minimum_size().y + 16.0, 40.0, maxf(60.0, bottom - top - 44.0))
	reset_size()
	size.x = width
	position = Vector2(view.x - width - GAP if right else UI.LEFT, top)

# ---------------------------------------------------------------- the pieces

func label(parent: Node, text: String, px := 13, colour := UI.TEXT, wrap := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", UI.px(px))
	l.add_theme_color_override("font_color", colour)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(l)
	return l

func caption(text: String) -> void:
	var l := label(rows, text, 14, UI.ACCENTS[tier])
	l.add_theme_font_override("font", UI.serif())

## A row of tabs, a silhouette and a word each: [[icon, word, chosen, what a click does], ...]
func tabs(parent: Node, list: Array) -> void:
	var h := line(parent, 3)
	for t in list:
		var b := UI.tile(Button.new(), t[0], t[1], "", Vector2(56, 50), 22)
		b.toggle_mode = true
		b.button_pressed = t[2]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var action: Callable = t[3]
		b.pressed.connect(func():
			action.call()
			_signature = ""
			if hud.zoom_ui != null: hud.zoom_ui.soon())
		h.add_child(b)

func line(parent: Node, gap := 5) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", gap)
	parent.add_child(h)
	return h

func grid(columns := 2) -> GridContainer:
	var g := GridContainer.new()
	g.columns = columns
	g.add_theme_constant_override("h_separation", 4)
	g.add_theme_constant_override("v_separation", 4)
	rows.add_child(g)
	return g

## A labelled figure at both ends of a line.
func pair(name: String, value: String, colour := UI.CREAM, tip := "") -> HBoxContainer:
	var h := line(rows)
	h.tooltip_text = tip
	h.mouse_filter = Control.MOUSE_FILTER_PASS
	label(h, name, 13, UI.MUTED).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label(h, value, 13, colour)
	return h

func bar(parent: Node, share: float, colour: Color, height := 6.0) -> Control:
	var back := ColorRect.new()
	back.color = Color(UI.INK, 0.8)
	back.custom_minimum_size = Vector2(40, height)
	back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(back)
	var fill := ColorRect.new()
	fill.color = colour
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fill.anchor_right = clampf(share, 0.0, 1.0)
	fill.anchor_bottom = 1.0
	back.add_child(fill)
	return back

func gauge(name: String, value: float, colour := Color(0, 0, 0, 0), tip := "", of := 100.0) -> void:
	var h := line(rows)
	h.tooltip_text = tip
	h.mouse_filter = Control.MOUSE_FILTER_PASS
	label(h, name, 13, UI.MUTED).custom_minimum_size.x = 104
	bar(h, value / of, colour if colour.a > 0.0 else tone(value / of))
	var v := label(h, "%d" % roundi(value), 13, UI.CREAM)
	v.custom_minimum_size.x = 28
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

static func tone(share: float) -> Color:
	return UI.GOOD if share >= 0.6 else (UI.GOLD if share >= 0.35 else UI.BAD)

## A button. `reason` says why it cannot be pressed; an answer the action returns is shown at the foot.
func button(parent: Node, text: String, action: Callable, tip := "", reason := "", lit := false, colour := UI.TEXT) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 28)
	b.clip_text = true
	b.add_theme_font_override("font", UI.serif())
	b.add_theme_font_size_override("font_size", 15)
	b.add_theme_color_override("font_color", UI.BRIGHT if lit else colour)
	if lit:
		var on := UI.lit("border", 1.0, 2, 4.0, UI.KEY_TOP)
		on.border_width_left = 4
		b.add_theme_stylebox_override("normal", on)
	else:
		b.add_theme_stylebox_override("normal", UI.box(UI.KEY_LOW, UI.EDGE, 1, 2, 4.0))
	b.add_theme_stylebox_override("disabled", UI.box(UI.BG, Color(UI.EDGE, 0.5), 1, 2, 4.0))
	b.disabled = reason != ""
	b.tooltip_text = tip if reason == "" else ("%s\n%s" % [tip, reason] if tip != "" else reason)
	b.pressed.connect(func():
		var answer = action.call()
		if answer is String:
			said = answer
			if answer != "": hud.notice(answer)
		_signature = ""
		if hud.zoom_ui != null: hud.zoom_ui.soon())
	parent.add_child(b)
	return b

func foot() -> void:
	if said != "": label(rows, said, 12, UI.GOLD, true)

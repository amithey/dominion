extends PanelContainer
## "Why?" for a figure of the strip, the Cabinet or the government (figures.gd): what raises it, what lowers it, what it comes
## to and what can be done. It hangs under the figure that was clicked; the same figure, the cross or Esc puts it away.
## With no figure (the strip's More) it lists the ones a narrow screen has no room for.

const UI := preload("res://scripts/ui_theme.gd")
const Figures := preload("res://scripts/figures.gd")
const WIDTH := 330.0
const EVERY := 0.5
const LINES := 7             # the parts beyond this many are added up in one line

var hud: Node
var figures: RefCounted
var key := ""
var _anchor: Control
var _rows: VBoxContainer
var _scroll: ScrollContainer
var _signature := ""
var _tick := 0.0

func setup(hud_node: Node) -> void:
	hud = hud_node
	figures = Figures.new(hud)
	name = "WhyCard"
	visible = false
	z_index = 5
	custom_minimum_size.x = WIDTH
	add_theme_stylebox_override("panel", UI.plate(Color(UI.PANEL_TOP, 0.98), Color(UI.PANEL_LOW, 0.98), UI.GOLD, 10.0, UI.LIFT, Color(0, 0, 0, 0), 0, 8))
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	_rows = VBoxContainer.new()
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 4)
	_scroll.add_child(_rows)

func open(which: String, under: Control = null) -> void:
	if visible and which == key and (under == null or under == _anchor):
		close()
		return
	key = which
	if under != null or not visible: _anchor = under
	_signature = ""
	refresh()
	visible = true
	get_parent().move_child(self, -1)
	_place()

func close() -> void:
	visible = false

func _process(delta: float) -> void:
	if not visible: return
	_place()
	_tick += delta / maxf(Engine.time_scale, 0.001)
	if _tick < EVERY or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT): return
	_tick = 0.0
	refresh()

func _place() -> void:
	var view := get_viewport_rect().size
	_scroll.custom_minimum_size.y = minf(_rows.get_combined_minimum_size().y, view.y - UI.TOP - 40.0)
	reset_size()
	var at := Vector2(view.x * 0.5 - size.x * 0.5, UI.TOP)
	if is_instance_valid(_anchor) and _anchor.is_visible_in_tree():
		var r := _anchor.get_global_rect()
		at = Vector2(r.position.x, r.end.y + 8.0) if r.end.y < view.y * 0.5 else Vector2(r.end.x + 10.0, r.position.y - size.y * 0.5)
	position = Vector2(clampf(at.x, UI.LEFT, maxf(UI.LEFT, view.x - size.x - 12.0)), clampf(at.y, UI.TOP, maxf(UI.TOP, view.y - size.y - 12.0)))

func refresh() -> void:
	var c: Dictionary = figures.explain(key) if key != "" else {}
	var sign: String = "%s %s" % [c.get("value", ""), [c.get("parts"), c.get("aside"), c.get("sum"), c.get("do", []).map(func(d): return [d[0], d[3]])]] if key != "" \
		else str(hud.strip.hidden().map(func(k): return hud._extra[k][0].text))
	if sign == _signature: return
	_signature = sign
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	if key == "": _list()
	else: _write(c)

func _label(parent: Node, text: String, px := 13, colour := UI.TEXT, wrap := false) -> Label:
	var l: Label = hud._text(text, px, colour)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = WIDTH - 24.0
	parent.add_child(l)
	return l

func _head(title: String, value: String) -> void:
	var head := HBoxContainer.new()
	_rows.add_child(head)
	var name_line := _label(head, title, 18, UI.GOLD)
	name_line.add_theme_font_override("font", UI.serif())
	name_line.uppercase = true
	name_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(head, value, 18, UI.BRIGHT).add_theme_font_override("font", UI.serif())
	var shut := Button.new()
	shut.text = "×"
	shut.name = "WhyClose"
	shut.focus_mode = Control.FOCUS_NONE
	shut.custom_minimum_size = Vector2(28, 26)
	shut.tooltip_text = "Close (Esc)"
	shut.pressed.connect(close)
	head.add_child(shut)

func _pair(words: String, value: String, colour: Color, px := 14) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	_rows.add_child(h)
	var l := _label(h, words, px, UI.TEXT)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.size_flags_stretch_ratio = 1.6
	var v := _label(h, value, px, colour)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	if value.length() > 16:
		v.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL

func _caption(text: String) -> void:
	var l := _label(_rows, text, 13, UI.MUTED)
	l.uppercase = true
	l.add_theme_font_override("font", UI.serif())

func _side(parts: Array, title: String, colour: Color) -> void:
	if parts.is_empty(): return
	_caption(title)
	parts.sort_custom(func(a, b): return absf(float(a[1])) > absf(float(b[1])))
	for i in range(mini(parts.size(), LINES)): _pair(parts[i][0], parts[i][2], colour)
	if parts.size() > LINES: _label(_rows, "and %d smaller ones" % (parts.size() - LINES), 13, UI.MUTED)

func _write(c: Dictionary) -> void:
	if c.is_empty():
		_head("No figure", "")
		return
	_head(c.title, c.value)
	_label(_rows, c.about, 13, UI.MUTED, true)
	_side(c.parts.filter(func(p): return float(p[1]) > 0.0), "What raises it", UI.GOOD)
	_side(c.parts.filter(func(p): return float(p[1]) < 0.0), "What lowers it", UI.BAD)
	if c.sum != "":
		_rows.add_child(HSeparator.new())
		_pair("Together", c.sum, UI.BRIGHT, 15)
	for a in c.aside: _pair(a[0], a[1], UI.CREAM, 13)
	if c.do.is_empty(): return
	_caption("What you can do")
	for d in c.do:
		var b := Button.new()
		b.text = d[0]
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size.y = 30
		b.disabled = d[3] != ""
		b.tooltip_text = d[3] if d[3] != "" else d[2]
		b.set_meta("action_help", b.tooltip_text if b.tooltip_text != "" else d[0])
		if d[3] != "": b.text = "%s · %s" % [d[0], str(d[3]).to_lower()]
		var action: Callable = d[1]
		b.pressed.connect(func():
			var was := key
			action.call()
			if key == was: close())
		_rows.add_child(b)

func _list() -> void:
	_head("More figures", "")
	_label(_rows, "This screen has no room for these in the strip. Click one to see what it is made of.", 13, UI.MUTED, true)
	for k in hud.strip.hidden():
		var word: String = hud.strip.NATION.filter(func(n): return n[0] == k)[0][2]
		var b := Button.new()
		b.text = "%s   %s" % [word, hud._extra[k][0].text]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_NONE
		b.set_meta("action_help", "What %s is made of" % word.to_lower())
		b.tooltip_text = "What %s is made of" % word.to_lower()
		b.pressed.connect(func(): open(k))
		_rows.add_child(b)

extends RefCounted
## Live figures without flicker (CLEAN-SCREEN-2027-01-01.md). A window used to throw all its rows away and make new ones several
## times a second: the button under the mouse lost its light and its click, its hint vanished, an open list shut.
##
## Now the rows are written on a spare page that nobody sees, and only what differs is carried over: a figure, a colour, a
## button that may or may not be pressed. What stands on the screen stays the same node. The spare page lives until the next
## time, for the buttons' actions may speak of its nodes.
##
##   var page := Live.page(rows)      # a hidden twin of `rows`
##   ... write the new rows into `page` ...
##   Live.turn(rows, page)            # `rows` now says what `page` says
##
## Two words a builder can leave on a node: meta "whole" (always replaced, never patched) and meta "keep" (left alone while its
## value stays the same: a part that opens and shuts by itself).

const COMMON := ["visible", "tooltip_text", "custom_minimum_size", "size_flags_horizontal", "size_flags_vertical", "size_flags_stretch_ratio", "modulate",
	"self_modulate", "mouse_filter", "mouse_default_cursor_shape", "theme_type_variation", "focus_mode", "clip_contents"]
const PLACE := ["anchor_left", "anchor_top", "anchor_right", "anchor_bottom", "offset_left", "offset_top", "offset_right", "offset_bottom"]
const LABEL := ["text", "autowrap_mode", "clip_text", "text_overrun_behavior", "horizontal_alignment", "vertical_alignment", "max_lines_visible"]
const BUTTON := ["text", "icon", "disabled", "toggle_mode", "flat", "clip_text", "alignment", "expand_icon", "icon_alignment", "vertical_icon_alignment", "autowrap_mode", "text_overrun_behavior"]
const RANGE := ["min_value", "max_value", "step", "value"]
const PICTURE := ["texture", "expand_mode", "stretch_mode", "flip_h", "flip_v"]
const COLOURS := ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_disabled_color", "font_outline_color", "icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_hover_pressed_color", "icon_disabled_color"]
const CONSTANTS := ["separation", "h_separation", "v_separation", "margin_left", "margin_right", "margin_top", "margin_bottom", "icon_max_width", "outline_size", "line_spacing"]
const BOXES := ["panel", "normal", "hover", "pressed", "hover_pressed", "disabled", "focus", "background", "fill"]

## A hidden page beside `rows`, the same kind of container and as wide, to write the new rows on.
static func page(rows: Control) -> Control:
	var old = rows.get_meta("live_page") if rows.has_meta("live_page") else null
	if is_instance_valid(old):
		old.get_parent().remove_child(old)
		old.queue_free()
	var fresh: Control = ClassDB.instantiate(rows.get_class())
	fresh.visible = false
	fresh.name = "SparePage"
	if fresh is GridContainer: fresh.columns = rows.columns
	var host := rows.get_tree().root.get_node_or_null("LivePages")
	if host == null:
		host = Node.new()
		host.name = "LivePages"
		rows.get_tree().root.add_child(host)
	host.add_child(fresh)
	rows.set_meta("live_page", fresh)
	if not rows.has_meta("live_bound"):
		rows.set_meta("live_bound", true)
		rows.tree_exiting.connect(func():
			var spare = rows.get_meta("live_page") if rows.has_meta("live_page") else null
			if is_instance_valid(spare): spare.queue_free())
	return fresh

## Carries `fresh` over to `rows`. Returns which node on the screen now stands for which node of the page.
static func turn(rows: Control, fresh: Control) -> Dictionary:
	var stands := {}
	_children(rows, fresh, stands)
	return stands

static func _children(old: Node, fresh: Node, stands: Dictionary) -> void:
	var was: Array = old.get_children()
	var now: Array = fresh.get_children()
	var at := 0
	for i in range(now.size()):
		var n: Node = now[i]
		# A row that is gone must not make every row after it change places: look a little ahead for its like.
		var found := -1
		for k in range(at, mini(at + 6, was.size())):
			if _alike(was[k], n):
				found = k
				break
		if found < 0:
			fresh.remove_child(n)
			old.add_child(n)
			old.move_child(n, i)
			continue
		for k in range(at, found): _drop(old, was[k])
		at = found + 1
		stands[n] = was[found]
		if n.has_meta("keep"): continue   # (it has opened or shut itself since)
		_copy(was[found], n)
		_children(was[found], n, stands)
	for k in range(at, was.size()): _drop(old, was[k])

static func _drop(parent: Node, child: Node) -> void:
	parent.remove_child(child)
	child.queue_free()

## The same kind of thing, which may stay and take over new words. A node that draws itself is always replaced whole.
static func _alike(a: Node, b: Node) -> bool:
	if a.get_class() != b.get_class() or a.get_script() != null or b.get_script() != null: return false
	if a.is_queued_for_deletion() or not a is Control: return false
	if a.get_meta("keep", "") != b.get_meta("keep", ""): return false
	if _named(a) != _named(b) or a.has_meta("whole") or b.has_meta("whole"): return false
	if not a.draw.get_connections().is_empty() or not b.draw.get_connections().is_empty(): return false
	if a is OptionButton:
		if a.item_count != b.item_count: return false
		for i in range(a.item_count):
			if a.get_item_text(i) != b.get_item_text(i) or a.get_item_id(i) != b.get_item_id(i): return false
	if a is Button and a.text != b.text and a.get_child_count() != b.get_child_count(): return false
	return true

static func _named(n: Node) -> String:
	var s := str(n.name)
	return "" if s.begins_with("@") or s == n.get_class() else s

static func _carry(a: Object, b: Object, keys: Array) -> void:
	for k in keys:
		var v = b.get(k)
		if a.get(k) != v: a.set(k, v)

static func _copy(a: Control, b: Control) -> void:
	_carry(a, b, COMMON)
	if a is Label: _carry(a, b, LABEL)
	elif a is OptionButton:
		if a.selected != b.selected and not a.get_popup().visible: a.select(b.selected)
		if a.disabled != b.disabled: a.disabled = b.disabled
	elif a is Button:
		_carry(a, b, BUTTON)
		if a.button_pressed != b.button_pressed: a.set_pressed_no_signal(b.button_pressed)
	elif a is Range:
		for k in RANGE:
			if not is_equal_approx(a.get(k), b.get(k)):
				if k == "value": a.set_value_no_signal(b.value)
				else: a.set(k, b.get(k))
		if a is ProgressBar: a.show_percentage = b.show_percentage
		a.queue_redraw()
	elif a is TextureRect: _carry(a, b, PICTURE)
	elif a is ColorRect:
		if a.color != b.color: a.color = b.color
	elif a is LineEdit:
		if a.text != b.text and not a.has_focus(): a.text = b.text
	elif a is BoxContainer:
		if a.alignment != b.alignment: a.alignment = b.alignment
	elif a is GridContainer:
		if a.columns != b.columns: a.columns = b.columns
	if not a.get_parent() is Container: _carry(a, b, PLACE)
	for m in b.get_meta_list():
		if not str(m).begins_with("live_"): a.set_meta(m, b.get_meta(m))
	_look(a, b)
	_actions(a, b)

static func _look(a: Control, b: Control) -> void:
	for k in COLOURS:
		if b.has_theme_color_override(k):
			var c := b.get_theme_color(k)
			if not a.has_theme_color_override(k) or a.get_theme_color(k) != c: a.add_theme_color_override(k, c)
		elif a.has_theme_color_override(k): a.remove_theme_color_override(k)
	if b is Container:
		for k in CONSTANTS:
			if b.has_theme_constant_override(k):
				var n := b.get_theme_constant(k)
				if not a.has_theme_constant_override(k) or a.get_theme_constant(k) != n: a.add_theme_constant_override(k, n)
			elif a.has_theme_constant_override(k): a.remove_theme_constant_override(k)
	if b.has_theme_font_size_override("font_size"):
		var s := b.get_theme_font_size("font_size")
		if not a.has_theme_font_size_override("font_size") or a.get_theme_font_size("font_size") != s: a.add_theme_font_size_override("font_size", s)
	elif a.has_theme_font_size_override("font_size"): a.remove_theme_font_size_override("font_size")
	if b.has_theme_font_override("font"):
		var f := b.get_theme_font("font")
		if not a.has_theme_font_override("font") or a.get_theme_font("font") != f: a.add_theme_font_override("font", f)
	elif a.has_theme_font_override("font"): a.remove_theme_font_override("font")
	for k in BOXES:
		if b.has_theme_stylebox_override(k):
			var box := b.get_theme_stylebox(k)
			if not a.has_theme_stylebox_override(k) or not _same(a.get_theme_stylebox(k), box): a.add_theme_stylebox_override(k, box)
		elif a.has_theme_stylebox_override(k): a.remove_theme_stylebox_override(k)

static func _same(a: StyleBox, b: StyleBox) -> bool:
	if a == b: return true
	if not a is StyleBoxFlat or not b is StyleBoxFlat: return false
	return a.bg_color == b.bg_color and a.border_color == b.border_color and a.border_width_left == b.border_width_left and a.border_width_top == b.border_width_top \
		and a.content_margin_left == b.content_margin_left and a.content_margin_top == b.content_margin_top and a.corner_radius_top_left == b.corner_radius_top_left

## What a click does now: the page's own actions, for they know the newest figures.
static func _actions(a: Control, b: Control) -> void:
	var list := ["gui_input"]
	if a is BaseButton: list += ["pressed", "toggled"]
	if a is OptionButton: list.append("item_selected")
	if a is Range: list.append("value_changed")
	if a is LineEdit: list += ["text_changed", "text_submitted"]
	for s in list:
		var mine := _custom(a, s)
		var theirs := _custom(b, s)
		if mine.is_empty() and theirs.is_empty(): continue
		for c in mine: a.disconnect(s, c)
		for c in theirs: a.connect(s, c)

## The actions written in scripts, not the engine's own.
static func _custom(n: Control, s: String) -> Array:
	var out: Array = []
	for c in n.get_signal_connection_list(s):
		if c.callable.is_custom() or c.callable.get_object() != null and c.callable.get_object().get_script() != null: out.append(c.callable)
	return out

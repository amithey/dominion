extends Control
## The notification dock: where everything that happens to you is shown, on the right edge under the command
## bar, out of the way of the map. A message is a round icon, coloured by how urgent it is; hold the cursor on it
## and a card opens to its left with the words; click and you are taken to the place (or to the right window); right
## click puts it away. Urgent ones open their card by themselves for a few seconds and then fold into the icon,
## and every one stays until it is old or you have dealt with it, so none is missed. The same messages are in
## the Log (L). One icon stands for one subject (news_desk.gd): what belongs to the same subject joins its icon,
## and the card lists the latest of it, each line a way to its place. Above the icons the dock also carries the cards that must stay open: the UN invitation and the
## live alerts (sitrep_view.gd), which put themselves into `column`.
const UI := preload("res://scripts/ui_theme.gd")
const NewsDesk := preload("res://scripts/news_desk.gd")
const MAX_CHIPS := 8
const WIDE := 420.0              # the column: what needs you, invitations, live alerts
const LIFE := {"crit": 75.0, "warn": 50.0, "info": 28.0}
const LINES := 5                 # a card lists this many of its messages, newest first
const OPEN_FOR := 7.0            # an urgent card stays open by itself this long
const ICONS := {"warning": "intel", "enemy": "defence", "attack": "defence", "loss": "army", "kill": "defence",
	"war": "diplomacy", "un": "un", "econ": "market", "done": "build", "world": "log"}
const TITLES := {"warning": "Intelligence", "enemy": "Enemy sighted", "attack": "Under attack", "loss": "Lost",
	"kill": "Destroyed", "war": "Diplomacy", "un": "United Nations", "econ": "Economy", "done": "Done", "world": "News"}
const SEVERITY := {"crit": Color("f0674f"), "warn": Color("e6a63e"), "info": Color("d9b45f")}

var hud: Node
var world: Node
var column: VBoxContainer      # cards that stay open (the UN invitation, live alerts)
var strip: VBoxContainer       # the icons
var entries: Array = []        # oldest first: {key, cat, sev, title, text, at, born, count, items, chip, badge}
var _card: PanelContainer = null
var _card_for: Dictionary = {}
var _card_until := 0.0         # a card opened by itself stays until then
var _waiting: Array = []       # urgent entries whose card opens when the open one has had its time
var _over_card := false
var _clock := 0.0
var _place_tick := 0.0

func setup(hud_node: Node) -> void:
	hud = hud_node
	world = hud.world
	name = "NotificationDock"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	column = VBoxContainer.new()
	column.name = "DockColumn"
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 6)
	add_child(column)
	strip = VBoxContainer.new()
	strip.name = "DockStrip"
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_theme_constant_override("separation", 6)
	strip.alignment = BoxContainer.ALIGNMENT_BEGIN
	add_child(strip)
	_place()

## The width free on the right edge: between the open windows on the left and the Build catalogue on the right.
func space() -> float:
	if not is_inside_tree():
		return 0.0
	var right := get_viewport_rect().size.x - 12.0
	if hud._prod != null and hud._prod.visible:
		right = minf(right, hud._prod.get_global_rect().position.x - 10.0)
	if hud.zoom_ui != null: right = minf(right, hud.zoom_ui.right_edge())
	var left := 0.0
	for n in [hud._win, hud._cabinet, hud._rs]:
		if n != null and n.visible:
			left = maxf(left, n.get_global_rect().end.x + 10.0)
	return right - left

## Keeps the dock on the right edge, left of the Build catalogue when that is open, and out of the way of any
## window on the left: with less than a card's width free only the icons show, with less than an icon's, nothing.
func _place() -> void:
	if not is_inside_tree():
		return
	var size_now := get_viewport_rect().size
	var right := size_now.x - 12.0
	if hud._prod != null and hud._prod.visible:
		right = minf(right, hud._prod.get_global_rect().position.x - 10.0)
	if hud.zoom_ui != null: right = minf(right, hud.zoom_ui.right_edge())   # a town's card or a nation's dossier
	var free := space()
	column.visible = free >= (WIDE if hud.needs == null or not hud.needs.tight else 300.0)
	strip.visible = free >= 56.0
	if _card != null and free < 56.0:
		_card.visible = false
	var top := UI.TOP
	column.anchor_left = 0.0
	column.anchor_right = 0.0
	column.anchor_top = 0.0
	column.anchor_bottom = 0.0
	var wide := WIDE if hud.needs == null or not hud.needs.tight else 200.0
	column.position = Vector2(right - wide, top)
	column.size = Vector2(wide, 0.0)
	strip.anchor_left = 0.0
	strip.anchor_right = 0.0
	var cards_height: float = column.get_combined_minimum_size().y if column.visible else 0.0
	strip.position = Vector2(right - 46.0, top + cards_height + (8.0 if cards_height > 0.0 else 0.0))
	if _card != null and _card.visible:
		_position_card()

# ---------------------------------------------------------------- posting

## One message. `key` is its subject: what comes under the same one joins the icon that is there, which gets a count
## and moves to the top. `alert`: the card opens by itself. The same words again (with other figures) replace their line.
func post(key: String, cat: String, sev: String, text: String, at := Vector3.INF, title := "", alert := false) -> void:
	var e: Dictionary = {}
	for x in entries:
		if x.key == key: e = x
	if e.is_empty():
		e = {"key": key, "cat": cat, "sev": sev, "title": title, "text": text, "at": at, "born": _clock, "count": 0, "items": []}
		e.chip = _make_chip(e)
		strip.add_child(e.chip)
	entries.erase(e)
	entries.append(e)
	strip.move_child(e.chip, 0)
	var kind := NewsDesk.kind(text)
	var item := {"kind": kind, "text": text, "at": at, "born": _clock, "sev": sev, "times": 1, "clock": float(world.game_time) if world != null else 0.0}
	for old in e.items:
		if old.kind == kind and old.at.is_equal_approx(at):
			item.times = int(old.times) + 1
			e.items.erase(old)
			break
	e.items.append(item)
	e.text = text
	e.at = at
	e.born = _clock
	e.count = int(e.count) + 1
	_tidy(e)
	while entries.size() > MAX_CHIPS:
		var victim: Dictionary = entries[0]
		for c in entries:
			if _rank(c.sev) < _rank(victim.sev): victim = c   # the least urgent, and of those the oldest, goes first
		_remove(victim)
	if alert and hud.needs != null:
		hud.needs.sync()
		if hud.needs.says(text): alert = false   # "What needs you" says it, with a button: the icon is enough
	if alert and e in entries:
		if _card != null and _card.visible and _card_for != e and _clock < _card_until:
			if not e in _waiting: _waiting.append(e)   # one urgent card does not push another off before it is read
		else: _open_card(e, OPEN_FOR)
	elif _card_for == e and _card != null and _card.visible: _fill_card(e)

## An entry is as urgent as the most urgent message it still holds; each message leaves when it is old.
func _tidy(e: Dictionary) -> void:
	e.items = e.items.filter(func(i): return _clock - float(i.born) <= float(LIFE.get(i.sev, 28.0)))
	var sev := "info"
	for i in e.items:
		if _rank(i.sev) > _rank(sev): sev = i.sev
	e.sev = sev
	_style(e)
	e.count = 0
	for i in e.items: e.count += int(i.times)
	_badge(e)

func _rank(sev: String) -> int:
	return {"info": 0, "warn": 1, "crit": 2}.get(sev, 0)

func _make_chip(e: Dictionary) -> PanelContainer:
	var chip := PanelContainer.new()
	chip.custom_minimum_size = Vector2(46, 46)
	chip.mouse_filter = Control.MOUSE_FILTER_STOP
	chip.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var icon: TextureRect = hud._icon(NewsDesk.ICONS.get(e.key, ICONS.get(e.cat, "log")), 24)
	icon.modulate = UI.BRIGHT
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chip.add_child(icon)
	var badge := Label.new()
	badge.name = "Count"
	badge.add_theme_font_size_override("font_size", 14)
	badge.add_theme_color_override("font_color", UI.INK)
	badge.add_theme_stylebox_override("normal", UI.box(UI.GOLD, Color(0, 0, 0, 0), 0, 8, 2.0))
	badge.size_flags_horizontal = Control.SIZE_SHRINK_END   # in the corner: a container stretches its children, and the count hid the icon
	badge.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	badge.visible = false
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_child(badge)
	e.badge = badge
	e.chip = chip
	_style(e)
	chip.mouse_entered.connect(func(): _open_card(e, 0.0))
	chip.mouse_exited.connect(func(): _later_close(e))
	chip.gui_input.connect(func(event):
		if event is InputEventMouseButton and event.pressed:
			if event.button_index == MOUSE_BUTTON_LEFT: _activate(e)
			elif event.button_index == MOUSE_BUTTON_RIGHT: _remove(e))
	return chip

func _style(e: Dictionary) -> void:
	var colour: Color = SEVERITY.get(e.sev, UI.GOLD)
	var s := UI.box(Color(UI.PANEL_LOW, 0.97), UI.EDGE, 1, 2, 0.0, 4)
	s.border_width_left = 4
	s.border_color = colour
	e.chip.add_theme_stylebox_override("panel", s)

func _badge(e: Dictionary) -> void:
	var n := int(e.count)
	e.badge.visible = n > 1
	e.badge.text = str(mini(n, 99))

# ---------------------------------------------------------------- the card beside an icon

func _open_card(e: Dictionary, hold: float) -> void:
	_card_for = e
	_card_until = _clock + hold
	_waiting.erase(e)
	if _card == null:
		_card = PanelContainer.new()
		_card.name = "DockCard"
		_card.mouse_filter = Control.MOUSE_FILTER_STOP
		_card.mouse_entered.connect(func(): _over_card = true)
		_card.mouse_exited.connect(func():
			_over_card = false
			_later_close(_card_for))
		add_child(_card)
	_fill_card(e)

func _fill_card(e: Dictionary) -> void:
	for c in _card.get_children(): c.queue_free()
	var colour: Color = SEVERITY.get(e.sev, UI.GOLD)
	var s := UI.plate(Color(UI.PANEL_TOP, 0.98), Color(UI.PANEL_LOW, 0.98), UI.GOLD, 12.0, UI.LIFT, Color(0, 0, 0, 0), 0, 6, colour, 4)
	_card.add_theme_stylebox_override("panel", s)
	_card.custom_minimum_size = Vector2(300, 0)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 4)
	_card.add_child(body)
	var title := Label.new()
	title.text = str(e.title) if str(e.title) != "" else str(TITLES.get(e.cat, "News"))
	title.add_theme_font_override("font", UI.serif(600))
	title.add_theme_font_size_override("font_size", 17)
	title.add_theme_color_override("font_color", UI.GOLD)
	body.add_child(title)
	var items: Array = e.items.duplicate()
	items.reverse()
	for i in range(mini(items.size(), LINES)): body.add_child(_line(e, items[i], i == 0))
	if items.size() > LINES:
		body.add_child(_words("%d more in the Log (L)" % (items.size() - LINES), 12, UI.MUTED))
	var go: String = "Click a line: go there" if items.size() > 1 and items.any(func(i): return i.at != Vector3.INF) else ("Click: go there" if e.at != Vector3.INF else "Click: open")
	body.add_child(_words(go + "   ·   Right-click: dismiss", 12, UI.MUTED))
	_card.reset_size()
	_card.visible = true
	_position_card.call_deferred()

func _words(text: String, size_px: int, colour: Color) -> Label:
	var l := Label.new()
	l.text = preload("res://scripts/ui_theme.gd").calm(text)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(276, 0)
	l.add_theme_font_size_override("font_size", UI.px(size_px))
	l.add_theme_color_override("font_color", colour)
	return l

## One message of a card: the newest in full, the older ones smaller; one with a place takes you there.
func _line(e: Dictionary, item: Dictionary, newest: bool) -> Label:
	var l := _words(str(item.text) + ("   ×%d" % int(item.times) if int(item.times) > 1 else ""), 15 if newest else 13, UI.CREAM if newest else UI.TEXT)
	if not newest: l.max_lines_visible = 2
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	l.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	l.gui_input.connect(func(event):
		if event is InputEventMouseButton and event.pressed:
			if event.button_index == MOUSE_BUTTON_RIGHT: _remove(e)
			elif event.button_index == MOUSE_BUTTON_LEFT:
				if item.at != Vector3.INF: _look(item.at)
				else: _activate(e))
	return l

func _look(at: Vector3) -> void:
	world.cam_focus = Vector3(at.x, world.cam_focus.y, at.z)
	world.clamp_camera()

func _position_card() -> void:
	if not is_inside_tree() or _card == null or _card_for.is_empty() or not is_instance_valid(_card_for.chip):
		return
	_card.reset_size()
	var chip: Control = _card_for.chip
	var at := chip.global_position - global_position
	_card.position = Vector2(at.x - _card.size.x - 8.0, clampf(at.y, 4.0, maxf(4.0, get_viewport_rect().size.y - _card.size.y - (UI.FOOT + 8.0 if at.x + chip.size.x > get_viewport_rect().size.x - 240.0 else 4.0))))

func _later_close(e: Dictionary) -> void:
	await get_tree().create_timer(0.2).timeout
	if _card != null and _card_for == e and not _over_card and _clock >= _card_until:
		_card.visible = false
		_card_for = {}

# ---------------------------------------------------------------- acting on a message

func _activate(e: Dictionary) -> void:
	if e.at != Vector3.INF:
		_look(e.at)
	else:
		match str(e.cat):
			"war", "un": hud.toggle_panel("diplomacy", true)
			"econ": hud.toggle_panel("market", true)
			"warning", "enemy": hud.toggle_panel("intel", true)
			_: hud.toggle_log()
	_remove(e)

func _remove(e: Dictionary) -> void:
	entries.erase(e)
	_waiting.erase(e)
	if is_instance_valid(e.chip):
		e.chip.queue_free()
	if _card_for == e and _card != null:
		_card.visible = false
		_card_for = {}

func _process(delta: float) -> void:
	_clock += delta
	_place()   # every frame: it is a few comparisons, and a window opening must not be covered for even a moment
	for e in entries.duplicate():
		var hovered: bool = _card_for == e and _card != null and _card.visible
		if hovered: continue
		if e.items.any(func(i): return _clock - float(i.born) > float(LIFE.get(i.sev, 28.0))): _tidy(e)
		if e.items.is_empty(): _remove(e)
	if _card != null and _card.visible and _card_until > 0.0 and _clock >= _card_until and not _over_card:
		var chip: Control = _card_for.get("chip") if not _card_for.is_empty() else null
		if chip == null or not chip.get_global_rect().has_point(get_global_mouse_position()):
			_card.visible = false
			_card_for = {}
			_card_until = 0.0
	if not _waiting.is_empty() and (_card == null or not _card.visible):
		_open_card(_waiting[0], OPEN_FOR)

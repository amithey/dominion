extends Control
## The research tree: one row per branch, one column per era. Each discovery is
## a card showing its three development stages as pips; lines run from each
## prerequisite to what it opens. Colours: complete (green), in development
## (gold), in the queue (blue outline), available (slate), locked by era or a
## prerequisite (dark). Clicking a card selects it for the details pane.

signal picked(key: String)

const UI := preload("res://scripts/ui_theme.gd")
var COL_W := 196.0          # fit the viewport, with scrolling below readable widths
var CARD_W := 176.0
const CARD_H := 68.0
const GAP := 8.0
const LEFT := 116.0
const TOP := 34.0
const TITLE_SIZE := 14
const STATE_SIZE := 12

var research: Node
var colours := {}   # branch -> colour (hud.gd BRANCH_COLOURS)
var selected := ""
var _cards := {}   # key -> Rect2
var _row_top := {}
var _row_h := {}
var _surfaces := {}

func card_surface(fill: Color, border: Color, emphasized: bool) -> StyleBoxFlat:
	var key := "%s:%s:%s" % [fill.to_html(), border.to_html(), emphasized]
	if not _surfaces.has(key):
		var surface := StyleBoxFlat.new()
		surface.bg_color = fill
		surface.border_color = border
		surface.set_border_width_all(2 if emphasized else 1)
		surface.set_corner_radius_all(2)
		surface.shadow_color = Color(0, 0, 0, 0.28)
		surface.shadow_size = 3
		surface.shadow_offset = Vector2(0, 2)
		_surfaces[key] = surface
	return _surfaces[key]

func setup(r: Node) -> void:
	research = r
	tooltip_text = " "  # enables _get_tooltip
	layout()

## Fit all eras where possible; keep readable cards on narrower viewports.
func fit(width: float) -> void:
	COL_W = clampf((width - LEFT - 6.0) / maxf(research.eras.size(), 1), 144.0, 220.0)
	CARD_W = COL_W - 10.0
	layout()

func layout() -> void:
	_cards.clear()
	var y := TOP
	for branch in research.BRANCHES:
		var tallest := 1
		var per_era := {}
		for key in research.discoveries:
			if research.def_of(key).branch != branch or not research.shown(key):
				continue
			var e: int = research.era_of(key)
			per_era[e] = per_era.get(e, 0) + 1
			var slot: int = per_era[e] - 1
			_cards[key] = Rect2(LEFT + e * COL_W + (COL_W - CARD_W) * 0.5, y + slot * (CARD_H + GAP), CARD_W, CARD_H)
			tallest = maxi(tallest, per_era[e])
		_row_top[branch] = y
		_row_h[branch] = tallest * (CARD_H + GAP)
		y += tallest * (CARD_H + GAP) + 10.0
	custom_minimum_size = Vector2(LEFT + research.eras.size() * COL_W + 10.0, y + 6.0)
	queue_redraw()

## Hovering a card gives its full name, description and current state.
func _get_tooltip(at: Vector2) -> String:
	for key in _cards:
		if _cards[key].has_point(at):
			var stage: int = research.stage_of(key)
			var why: String = research.blocker(key)
			var state: String = "Complete" if stage >= 3 else (why if why != "" else ("Stage %d of 3" % (stage + 1)))
			return "%s
%s
%s" % [research.def_of(key).name, state, research.desc_of(key)]
	return ""

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		for key in _cards:
			if _cards[key].has_point(event.position):
				selected = key
				picked.emit(key)
				queue_redraw()
				accept_event()
				return

## Keep full words on two readable lines; the tooltip retains the full title.
func card_title(text: String, font: Font) -> String:
	var lines := PackedStringArray([""])
	for word in text.split(" "):
		var candidate := (lines[-1] + " " + word).strip_edges()
		if lines[-1] != "" and font.get_string_size(candidate, HORIZONTAL_ALIGNMENT_LEFT, -1, TITLE_SIZE).x > CARD_W - 24:
			lines.append(word)
		else:
			lines[-1] = candidate
	var truncated := lines.size() > 2
	lines.resize(mini(2, lines.size()))
	for i in range(lines.size()):
		var suffix := "…" if truncated and i == lines.size() - 1 else ""
		if font.get_string_size(lines[i] + suffix, HORIZONTAL_ALIGNMENT_LEFT, -1, TITLE_SIZE).x > CARD_W - 24:
			suffix = "…"
			while lines[i].length() > 0 and font.get_string_size(lines[i] + suffix, HORIZONTAL_ALIGNMENT_LEFT, -1, TITLE_SIZE).x > CARD_W - 24:
				lines[i] = lines[i].substr(0, lines[i].length() - 1).strip_edges()
		lines[i] += suffix
	return "\n".join(lines)

func active_card() -> String:
	return research.active_item()

func _draw() -> void:
	if research == null:
		return
	var font := get_theme_default_font()
	# Era columns: the current era highlighted, later ones dimmed.
	for e in range(research.eras.size()):
		var x := LEFT + e * COL_W
		var current: bool = e == research.era
		draw_rect(Rect2(x + 2, 0, COL_W - 4, size.y), Color(1, 1, 1, 0.05 if current else (0.02 if e < research.era else 0.0)))
		var title: String = research.eras[e].name
		draw_string(font, Vector2(x + 6, 20), title, HORIZONTAL_ALIGNMENT_LEFT, COL_W - 10, 14,
			UI.BRIGHT if current else (Color("9fb3a2") if e < research.era else Color("6d7a80")))
	# Branch labels and row separators.
	for branch in research.BRANCHES:
		var y: float = _row_top[branch]
		draw_line(Vector2(6, y - 5), Vector2(size.x - 6, y - 5), Color(1, 1, 1, 0.07))
		var tint: Color = colours.get(branch, Color("c9d2d6"))
		draw_rect(Rect2(6, y + 4, 3, 18), tint)
		draw_string(font, Vector2(14, y + 18), research.BRANCH_NAMES[branch], HORIZONTAL_ALIGNMENT_LEFT, LEFT - 18, 13, tint.lightened(0.35))
	# Prerequisite lines under the cards.
	for key in _cards:
		var need = research.def_of(key).get("reqDiscovery")
		if need == null or not _cards.has(need):
			continue
		var a: Rect2 = _cards[need]
		var b: Rect2 = _cards[key]
		var from := Vector2(a.end.x, a.get_center().y)
		var to := Vector2(b.position.x, b.get_center().y)
		if b.position.x <= a.position.x:  # same era: drop down from the card
			from = Vector2(a.get_center().x, a.end.y)
			to = Vector2(b.get_center().x, b.position.y)
		var mid := (from.x + to.x) * 0.5
		var colour := Color("7fbf7a") if research.done(need) else Color(1, 1, 1, 0.22)
		draw_polyline(PackedVector2Array([from, Vector2(mid, from.y), Vector2(mid, to.y), to]), colour, 2.0)
	# Cards. A blocked first project must not masquerade as the active one.
	var active_key := active_card()
	for key in _cards:
		var r: Rect2 = _cards[key]
		var stage: int = research.stage_of(key)
		var active: bool = active_key == key
		var queued: bool = key in research.queue
		var why: String = research.blocker(key)
		var fill := Color("333b39")
		if stage >= 3:
			fill = Color("27553a")
		elif active or stage > 0:
			fill = Color("5f4a1c")
		elif why == "" or why.contains(" needs a "):
			fill = Color("343b3a")
		else:
			fill = Color("1f2423")
		var border := Color("f2dfa9") if key == selected else (Color("7fb7e8") if queued else Color("4f5a59"))
		draw_style_box(card_surface(fill, border, key == selected or queued), r)
		# A hairline of light along the top edge, as on every plate.
		draw_line(r.position + Vector2(1, 1), Vector2(r.end.x - 1, r.position.y + 1), Color(1, 1, 1, 0.10), 1.0)
		var locked: bool = stage == 0 and why != "" and not why.contains(" needs a ")
		# The branch's colour down the left edge.
		draw_rect(Rect2(r.position + Vector2(1, 1), Vector2(4, r.size.y - 2)), Color(colours.get(research.def_of(key).branch, Color("83734f")), 0.45 if locked else 1.0))
		draw_multiline_string(font, r.position + Vector2(10, 18), card_title(research.def_of(key).name, font), HORIZONTAL_ALIGNMENT_LEFT, CARD_W - 24, TITLE_SIZE, 2,
			Color("a1afbf") if locked else Color("eef2f3"))
		var state: String = "Done" if stage >= 3 else ("Locked" if locked else ("%d/3" % stage if stage > 0 else ""))
		if state != "":
			draw_string(font, Vector2(r.end.x - 50, r.position.y + 58), state, HORIZONTAL_ALIGNMENT_RIGHT, 46, STATE_SIZE,
				Color("8fd18a") if stage >= 3 else (Color("a1afbf") if locked else Color("e3c15a")))
		# Three development stages as pips, the current one filling up.
		for s in range(3):
			var pw: float = (CARD_W - 60.0) / 3.0
			var pip := Rect2(r.position + Vector2(10 + s * (pw + 3.0), 50), Vector2(pw, 7))
			draw_rect(pip, Color(0, 0, 0, 0.35))
			if s < stage:
				draw_rect(pip, Color("8fd18a"))
			elif s == stage and stage < 3:
				var work: float = research.progress[key].work
				var need: float = research.stage_points(key, s)
				if work > 0.0:
					draw_rect(Rect2(pip.position, Vector2(pip.size.x * clampf(work / need, 0.0, 1.0), pip.size.y)), Color("e3c15a"))
		if queued:
			draw_circle(Vector2(r.end.x - 10, r.position.y + 10), 8.0, Color("7fb7e8"))
			draw_string(font, Vector2(r.end.x - 18, r.position.y + 14), str(research.queue.find(key) + 1), HORIZONTAL_ALIGNMENT_CENTER, 16, 11, Color("161a19"))

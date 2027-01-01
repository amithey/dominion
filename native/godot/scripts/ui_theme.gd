extends RefCounted
## The one look of the whole game: graphite plates, square corners, hairlines, plain open letters and white silhouettes. The three
## zoom levels share every shape and differ in a single thing, the light on them: field green over the battle, map blue over the
## theatre, state gold over the world (`set_level`). Whatever is chosen, open or armed is filled with that colour.

# ---------------------------------------------------------------- palette
const INK := Color("0b0e0f")
const BG := Color("14191a")
const BG_2 := Color("1d2425")
const LIFT := Color(1, 1, 1, 0.0)
const TRIM := Color("56615f")
const GOLD := Color("dcb158")
const BRIGHT := Color("f6f4ec")
const CREAM := Color("eae8df")
const TEXT := Color("e6e7e1")
const MUTED := Color("b7c0bd")
const GOOD := Color("8fcf7e")
const BAD := Color("f0826a")
const PANEL_TOP := Color("191f20")
const PANEL_LOW := Color("14191a")
const BAND_TOP := Color("232b2c")
const BAND_LOW := Color("1e2526")
const KEY_TOP := Color("2b3435")
const KEY_LOW := Color("212829")
const EDGE := Color("3b4645")          # the hairline round a plate

# The frame every screen shares: the strip above, the rail of screens down the left, the map in the lower right corner.
const STRIP := 46.0
const RAIL := 66.0
const LEFT := RAIL + 10.0              # where panels on the left begin
const TOP := STRIP + 10.0              # and where they hang from
const FOOT := 326.0                    # the height the map and its switches take at the lower right

# ---------------------------------------------------------------- the light of a level
const ACCENTS := [Color("b4c75f"), Color("62b5e2"), Color("dcb158")]
const SHADES := [Color(0.97, 1.03, 0.94), Color(0.90, 1.0, 1.13), Color(1.10, 1.0, 0.90)]
static var level := 2
static var _live: Array = []           # [weakref(stylebox), its graphite or null, the part that wears the accent, its alpha]

static func accent() -> Color:
	return ACCENTS[level]

## The colour a graphite plate takes at this level; any other colour stays as it is.
static func shade(c: Color) -> Color:
	if c.v > 0.36 or c.s > 0.24: return c
	var t: Color = SHADES[level]
	return Color(c.r * t.r, c.g * t.g, c.b * t.b, c.a)

static func set_level(to: int) -> void:
	if to == level: return
	level = to
	# Every change to a style of the shared theme tells every control on every screen to lay itself out again; done one by one that
	# froze the game for more than half a second each time the wheel crossed a level. So the styles change in silence and the
	# theme speaks once; a style that only one control wears tells that control.
	var base := ThemeDB.get_default_theme()
	var shared := {}
	for type in base.get_stylebox_type_list():
		for name in base.get_stylebox_list(type): shared[base.get_stylebox(name, type)] = true
	var kept := []
	for e in _live:
		var s: StyleBoxFlat = e[0].get_ref()
		if s == null: continue
		var old := [s.bg_color, s.border_color]
		s.set_block_signals(true)
		_dress(s, e)
		s.set_block_signals(false)
		if not shared.has(s) and old != [s.bg_color, s.border_color]: s.emit_changed()
		kept.append(e)
	_live = kept
	base.emit_changed()

static func _dress(s: StyleBoxFlat, e: Array) -> void:
	if e[1] != null: s.bg_color = shade(e[1])
	if "bg" in e[2]: s.bg_color = Color(accent(), e[3])
	if "border" in e[2]: s.border_color = Color(accent(), e[3])

static func _keep(s: StyleBoxFlat, graphite, part := "", alpha := 1.0) -> StyleBoxFlat:
	var e := [weakref(s), graphite, part, alpha]
	_dress(s, e)
	_live.append(e)
	if _live.size() > 6000: _live = _live.filter(func(x): return x[0].get_ref() != null)
	return s

## A plate in the level's light: "bg" fills it, "border" edges it.
static func lit(part: String, alpha := 1.0, radius := 2, margin := 6.0, ground = null) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(margin)
	if ground != null: s.bg_color = ground
	if "border" in part: s.set_border_width_all(1)
	return _keep(s, ground, part, alpha)

## Kept for what needs a colour of its own on a list or a chart: never on the frame.
const MINISTRY := {
	"economy": Color("dcb158"), "market": Color("dcb158"), "research": Color("8fb6ea"),
	"diplomacy": Color("8fb6ea"), "intel": Color("9cc7c0"), "territory": Color("a9c68f"), "works": Color("dcb158"), "capital": Color("dcb158"), "defence": Color("e2a28a"), "ordnance": Color("e2a28a"), "un": Color("8ebfdc"),
	"land": Color("a9c68f"), "military": Color("e2a28a"), "build": Color("dcb158"),
	"people": Color("a9c68f"), "cabinet": Color("dcb158"), "menu": GOLD,
}
## Each resource's colour wherever its silhouette stands.
const RESOURCE_TINT := {
	"money": GOLD, "food": Color("b2d497"), "iron": Color("b2c5d8"), "oil": Color("d8b18d"),
	"silicon": Color("8ecadf"), "uranium": Color("c2d98e"), "gas": Color("b5b6e7"),
}

static func ministry(key: String) -> Color:
	return MINISTRY.get(key, GOLD)

## An order, a screen or a drill: a silhouette over one or two short words, its key in the corner. One shape for all of them.
static func tile(b: Button, icon_name: String, words: String, key := "", px := Vector2(66, 54), glyph := 24) -> Button:
	b.text = words
	b.icon = icon(icon_name)
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	b.custom_minimum_size = px
	b.focus_mode = Control.FOCUS_NONE
	b.clip_text = true
	b.add_theme_constant_override("icon_max_width", glyph)
	b.add_theme_constant_override("h_separation", 0)
	b.add_theme_font_override("font", narrow())
	b.add_theme_font_size_override("font_size", 15)
	tile_look(b)
	if key != "":
		var k := Label.new()
		k.name = "Key"
		k.text = key
		k.add_theme_font_override("font", serif(600))
		k.add_theme_font_size_override("font_size", 14)
		k.add_theme_color_override("font_color", Color(MUTED, 0.9))
		k.mouse_filter = Control.MOUSE_FILTER_IGNORE
		k.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		k.position = Vector2(5, 1)
		b.add_child(k)
	return b

static func tile_look(b: Button, warn := false) -> void:
	var ink: Color = BAD if warn else TEXT
	for state in ["normal", "hover", "disabled"]:
		var s := box({"normal": KEY_LOW, "hover": KEY_TOP, "disabled": BG}[state], EDGE, 1, 2, 3.0)
		s.content_margin_top = 5
		s.content_margin_bottom = 2
		if state == "hover": _keep(s, KEY_TOP, "border", 0.9)
		b.add_theme_stylebox_override(state, s)
	for state in ["pressed", "hover_pressed"]:
		var s := lit("bg", 1.0, 2, 3.0)
		s.content_margin_top = 5
		s.content_margin_bottom = 2
		b.add_theme_stylebox_override(state, s)
		b.add_theme_color_override("font_%s_color" % state, INK)
		b.add_theme_color_override("icon_%s_color" % state, INK)
	b.add_theme_color_override("font_color", ink)
	b.add_theme_color_override("font_hover_color", BRIGHT)
	b.add_theme_color_override("font_disabled_color", Color("9aa5a2"))
	b.add_theme_color_override("icon_normal_color", ink)
	b.add_theme_color_override("icon_hover_color", BRIGHT)
	b.add_theme_color_override("icon_disabled_color", Color("69736f"))

## A screen's button in the rail: bare until the pointer or its screen lights it.
static func ministry_button(b: Button, _key: String) -> void:
	tile_look(b)
	b.add_theme_stylebox_override("normal", box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0, 3.0))
	b.add_theme_color_override("font_color", MUTED)
	b.add_theme_color_override("icon_normal_color", CREAM)

## A tab inside a window: the open one filled with the level's colour.
static func ministry_tab(b: Button, _key: String) -> void:
	tile_look(b)
	b.add_theme_font_override("font", serif(600))
	b.add_theme_font_size_override("font_size", 16)

## A window's title band: a bar of the level's colour down its left.
static func ministry_band(_key: String) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.border_width_left = 4
	s.content_margin_left = 12
	s.content_margin_right = 8
	s.content_margin_top = 6
	s.content_margin_bottom = 6
	return _keep(s, BAND_TOP, "border")


# ---------------------------------------------------------------- fonts

const BODY_FONTS := {400: "FiraSans-Regular", 500: "FiraSans-Medium", 600: "FiraSans-SemiBold"}
static var _font_cache := {}

## The body face: Fira Sans (bundled, open licence), a humanist sans that stays clear at 12-14 px. Weight picks the
## file: 400 regular, 500 medium, 600 and up semibold. Windows' own fonts fill in any glyph it lacks.
static func font(weight := 400) -> Font:
	var w := 600 if weight >= 600 else (500 if weight >= 500 else 400)
	var key := "body%d" % w
	if _font_cache.has(key):
		return _font_cache[key]
	var path := "res://ui/fonts/%s.ttf" % BODY_FONTS[w]
	var made: Font
	if ResourceLoader.exists(path):
		var file: FontFile = load(path)
		# Grayscale: with LCD antialiasing and hinting, a hyphen or minus sign vanished at 12-13 px.
		file.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		file.hinting = TextServer.HINTING_LIGHT
		file.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
		made = FontVariation.new()
		made.base_font = file
		made.fallbacks = [_system_font(w)]
	else:
		made = _system_font(w)   # the files are missing: the old look rather than none
	_font_cache[key] = made
	return made

static func _system_font(weight: int) -> SystemFont:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Segoe UI", "Arial"])
	f.font_weight = weight
	f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	f.hinting = TextServer.HINTING_LIGHT
	return f

## The size words are really set in. What the screens ask for as small print comes out large enough to read at a glance.
static func px(size: int) -> int:
	return 13 if size <= 11 else (14 if size == 12 else (15 if size <= 14 else (16 if size == 15 else size)))

## The face of titles, tabs and buttons: the same open letters as the text, only heavier (READING-2026-12-29.md).
static func serif(weight := 600, _spacing := 1) -> Font:
	return font(600 if weight >= 600 else 500)

## Barlow Condensed (bundled, open licence), only where a word must fit a narrow tile: the rail, the order tiles, the strip's figures.
static func narrow(weight := 600, spacing := 0) -> Font:
	var key := "head%d/%d" % [600 if weight >= 600 else 500, spacing]
	if _font_cache.has(key):
		return _font_cache[key]
	var path := "res://ui/fonts/BarlowCondensed-%s.ttf" % ("SemiBold" if weight >= 600 else "Medium")
	var made: Font
	if ResourceLoader.exists(path):
		var file: FontFile = load(path)
		file.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		file.hinting = TextServer.HINTING_LIGHT
		var v := FontVariation.new()
		v.base_font = file
		v.spacing_glyph = spacing
		v.fallbacks = [font(600)]
		made = v
	else:
		made = font(weight)
	_font_cache[key] = made
	return made

## Keep titles readable as written; letterspaced() is available for short marks.
static func caps(text: String) -> String:
	return text

## Shouted words said plainly: "WORLD NEWS: refugees flee" reads "World news: refugees flee", "CRISIS WITH France" reads "Crisis
## with France". Only a run of capitals at the head of a text; names of weapons and short marks (UN, HIMARS, MIM-104) stay.
const MARKS := ["UN", "US", "USA", "UK", "AI", "AGI", "EU", "NPT", "IAEA", "DEFCON", "ICBM", "SLBM", "NATO", "II", "III"]
const PLAIN := ["THE", "NEW", "NOW", "NO", "YOUR", "OUT", "RED", "TOWN"]
static func calm(text: String) -> String:
	if text.length() < 5 or text.to_upper().substr(0, 3) != text.substr(0, 3): return text
	var words := text.split(" ")
	var run := []
	var known := false
	for i in words.size():
		var bare := ""
		var letters := true
		for c in words[i]:
			if c.to_lower() != c.to_upper():
				bare += c
				if c != c.to_upper(): letters = false
			elif c >= "0" and c <= "9" and bare != "": letters = false
			elif c == "-" or c == "%": letters = false
		if not letters: break
		if bare == "": continue
		run.append(i)
		if bare.length() >= 5 and not bare in MARKS or bare in PLAIN: known = true
		if words[i].ends_with(":"): break
	if not known or run.size() < (1 if words.size() == 1 and text.length() >= 7 else 2): return text
	var first := true
	for i in run:
		var bare := words[i].rstrip(":,.;'")
		if not bare in MARKS: words[i] = words[i].to_lower() if not first else words[i].left(1) + words[i].substr(1).to_lower()
		first = false
	return " ".join(words).replace("security council", "Security Council").replace("general assembly", "General Assembly")

static func letterspaced(text: String) -> String:
	var upper := text.to_upper()
	var out := ""
	for i in range(upper.length()):
		var c := upper[i]
		out += "  " if c == " " else c
		if i < upper.length() - 1 and c != " " and upper[i + 1] != " ":
			out += " "
	return out

# ---------------------------------------------------------------- plates

## A plate as a stylebox: the two body colours, the frame, and the room the
## content needs inside it.
## (The situation room draws it flat: one colour, a hairline frame, soft
## corners, a rule or an accent bar where asked, a soft shadow for a window.)
static func plate(top: Color, bottom: Color, border := Color(0, 0, 0, 0), margin := 10.0, _bevel := LIFT, rule := Color(0, 0, 0, 0), rule_px := 0, shadow := 0, accent_ := Color(0, 0, 0, 0), accent_px := 0) -> StyleBox:
	var s := StyleBoxFlat.new()
	s.bg_color = top.lerp(bottom, 0.35)
	s.anti_aliasing = true
	s.set_corner_radius_all(2)
	if border.a > 0.0:
		s.border_color = EDGE if border.s < 0.35 or border.v < 0.6 else Color(border, 0.9)
		s.set_border_width_all(1)
	if rule_px > 0 and rule.a > 0.0:
		s.border_width_bottom = clampi(rule_px, 1, 3)
		s.border_color = rule
	if accent_px > 0 and accent_.a > 0.0:
		s.border_width_left = clampi(accent_px, 2, 4)
		s.border_color = accent_
	if shadow > 0:
		s.shadow_size = clampi(shadow, 0, 10)
		s.shadow_color = Color(0, 0, 0, 0.45)
		s.shadow_offset = Vector2(0, 2)
	s.set_content_margin_all(margin)
	return _keep(s, s.bg_color)

## The band across the head of a panel: light at the top, dark at the bottom,
## closed by a gold rule. The title of the panel sits on it.
static func band(margin := 10.0, _top := BAND_TOP, _bottom := BAND_LOW, _rule := GOLD, _rule_px := 1) -> StyleBox:
	var s := ministry_band("")
	s.content_margin_top = margin * 0.75
	s.content_margin_bottom = margin * 0.75
	return s

## A trough: the sunken dark ground that a list, a picture or a bar sits in.
static func inset(margin := 6.0, radius := 2) -> StyleBoxFlat:
	return box(INK, Color(EDGE, 0.8), 1, radius, margin)

## A flat box, kept for the small parts — pills, rings, meters, rounded icon
## buttons — that want one colour and a round corner rather than a plate.
static func box(bg: Color, border: Color, width := 1, radius := 6, margin := 10.0, shadow := 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(width)
	s.set_corner_radius_all(radius if radius >= 12 else mini(radius, 2))
	s.set_content_margin_all(margin)
	s.anti_aliasing = true
	if shadow > 0:
		s.shadow_size = shadow
		s.shadow_color = Color(0, 0, 0, 0.45)
		s.shadow_offset = Vector2(0, 2)
	return _keep(s, bg) if bg.a > 0.0 and bg.v <= 0.36 and bg.s <= 0.24 else s

# ---------------------------------------------------------------- the theme

static func build() -> Theme:
	var t := Theme.new()
	t.default_font = font(400)
	t.default_font_size = 16
	var bold := font(600)
	var heading := serif(600)
	# Panels: a navy plate in a bronze frame, standing off the battlefield on
	# its own shadow.
	var panel := plate(Color(PANEL_TOP, 0.97), Color(PANEL_LOW, 0.97), TRIM, 12.0, LIFT, Color(0, 0, 0, 0), 0, 7)
	t.set_stylebox("panel", "PanelContainer", panel)
	t.set_stylebox("panel", "Panel", panel)
	# Every push button: a flat key with a hairline; the level's colour round it under the pointer, and filling it while it is on.
	_buttons(t, "Button", 9.0)
	t.set_font("font", "Button", bold)
	t.set_font_size("font_size", "Button", 15)
	# Drop-downs follow the buttons, but an open one stays readable rather
	# than turning gold.
	for kind in ["OptionButton", "MenuButton"]:
		for state in ["normal", "hover", "disabled", "focus"]:
			t.set_stylebox(state, kind, t.get_stylebox(state, "Button"))
		t.set_stylebox("pressed", kind, lit("border", 1.0, 2, 9.0, KEY_TOP))
		t.set_color("font_color", kind, CREAM)
		t.set_color("font_hover_color", kind, BRIGHT)
		t.set_color("font_pressed_color", kind, BRIGHT)
	t.set_stylebox("panel", "PopupMenu", plate(BAND_TOP, PANEL_LOW, TRIM, 6.0, LIFT, Color(0, 0, 0, 0), 0, 7))
	t.set_stylebox("hover", "PopupMenu", lit("bg", 1.0, 2, 4.0))
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", BRIGHT)
	t.set_color("font_disabled_color", "PopupMenu", MUTED)
	t.set_constant("v_separation", "PopupMenu", 12)
	t.set_constant("h_separation", "PopupMenu", 12)
	# Sliders and fields: the same brass over a sunken trough.
	t.set_stylebox("slider", "HSlider", inset(3.0, 3))
	t.set_stylebox("grabber_area", "HSlider", box(TRIM, TRIM, 0, 3, 3.0))
	t.set_stylebox("grabber_area_highlight", "HSlider", box(GOLD, GOLD, 0, 3, 3.0))
	t.set_stylebox("normal", "LineEdit", inset(9.0, 2))
	t.set_stylebox("focus", "LineEdit", box(Color(0, 0, 0, 0), BRIGHT, 1, 2, 0.0))
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("caret_color", "LineEdit", GOLD)
	t.set_color("selection_color", "LineEdit", Color("4a5654"))
	for kind in ["CheckButton", "CheckBox"]:
		t.set_color("font_color", kind, TEXT)
		t.set_color("font_hover_color", kind, BRIGHT)
		t.set_stylebox("focus", kind, box(Color(0, 0, 0, 0), BRIGHT, 1, 2, 3.0))
	var separator := box(Color(TRIM, 0.45), Color.TRANSPARENT, 0, 0, 0.0)
	separator.content_margin_left = 1
	separator.content_margin_top = 1
	t.set_stylebox("separator", "VSeparator", separator)
	t.set_stylebox("separator", "HSeparator", separator)
	# Text.
	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_outline_color", "Label", Color(0, 0, 0, 0.7))
	# Progress bars: a sunken trough with a struck-gold fill.
	t.set_stylebox("background", "ProgressBar", inset(0.0, 2))
	t.set_stylebox("fill", "ProgressBar", lit("bg", 1.0, 1, 0.0))
	t.set_color("font_color", "ProgressBar", CREAM)
	t.set_color("font_outline_color", "ProgressBar", Color(0, 0, 0, 0.8))
	t.set_constant("outline_size", "ProgressBar", 3)
	# Tooltips.
	t.set_stylebox("panel", "TooltipPanel", plate(BAND_TOP, INK, TRIM, 9.0, LIFT, Color(0, 0, 0, 0), 0, 6))
	t.set_color("font_color", "TooltipLabel", TEXT)
	t.set_font_size("font_size", "TooltipLabel", 15)
	# Slim scroll bars.
	for kind in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", kind, box(Color(0, 0, 0, 0.35), Color(0, 0, 0, 0), 0, 3, 2.0))
		t.set_stylebox("grabber", kind, box(Color("4d5856"), Color(0, 0, 0, 0), 0, 3, 2.0))
		t.set_stylebox("grabber_highlight", kind, box(TRIM, Color(0, 0, 0, 0), 0, 3, 2.0))
		t.set_stylebox("grabber_pressed", kind, box(GOLD, Color(0, 0, 0, 0), 0, 3, 2.0))
	# Headings use the same family at a stronger weight.
	t.add_type("HeaderLabel")
	t.set_type_variation("HeaderLabel", "Label")
	t.set_font("font", "HeaderLabel", heading)
	t.set_font_size("font_size", "HeaderLabel", 22)
	t.set_color("font_color", "HeaderLabel", CREAM)
	t.add_type("TabButton")
	t.set_type_variation("TabButton", "Button")
	_buttons(t, "TabButton", 6.0)
	t.set_font("font", "TabButton", heading)
	t.set_font_size("font_size", "TabButton", 15)
	t.set_color("font_color", "TabButton", MUTED)
	# A row in a list carries its own light labels, so the chosen one is edged, not filled.
	t.add_type("RowButton")
	t.set_type_variation("RowButton", "Button")
	_buttons(t, "RowButton", 6.0)
	for state in ["pressed", "hover_pressed"]:
		var row_on := lit("border", 1.0, 2, 6.0, KEY_TOP)
		row_on.border_width_left = 4
		t.set_stylebox(state, "RowButton", row_on)
		t.set_color("font_%s_color" % state, "RowButton", BRIGHT)
		t.set_color("icon_%s_color" % state, "RowButton", BRIGHT)
	# Search and editable fields follow the same quiet inset treatment.
	t.set_stylebox("normal", "LineEdit", plate(INK, BG, Color(TRIM, 0.45), 6.0))
	t.set_stylebox("focus", "LineEdit", box(Color(0, 0, 0, 0), GOLD, 1, 6, 5.0))
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("font_placeholder_color", "LineEdit", MUTED)
	t.set_color("caret_color", "LineEdit", BRIGHT)
	t.set_color("selection_color", "LineEdit", Color("4a5654"))
	t.set_stylebox("panel", "TooltipPanel", plate(BAND_TOP, INK, TRIM, 9.0, LIFT, Color.TRANSPARENT, 0, 6))
	t.set_stylebox("hover", "PopupMenu", lit("bg", 1.0, 2, 4.0))
	t.set_color("font_hover_color", "PopupMenu", INK)
	t.set_stylebox("grabber", "VScrollBar", box(TRIM, Color.TRANSPARENT, 0, 2, 2.0))
	t.set_stylebox("grabber", "HScrollBar", box(TRIM, Color.TRANSPARENT, 0, 2, 2.0))
	return t

static func _buttons(t: Theme, kind: String, margin: float) -> void:
	t.set_stylebox("normal", kind, box(KEY_LOW, EDGE, 1, 2, margin))
	t.set_stylebox("hover", kind, lit("border", 0.9, 2, margin, KEY_TOP))
	t.set_stylebox("disabled", kind, box(BG, Color(EDGE, 0.6), 1, 2, margin))
	t.set_stylebox("focus", kind, box(Color.TRANSPARENT, BRIGHT, 1, 2, 0.0))
	for state in ["pressed", "hover_pressed"]:
		t.set_stylebox(state, kind, lit("bg", 1.0, 2, margin))
		t.set_color("font_%s_color" % state, kind, INK)
		t.set_color("icon_%s_color" % state, kind, INK)
	t.set_color("font_color", kind, TEXT)
	t.set_color("font_hover_color", kind, BRIGHT)
	t.set_color("font_disabled_color", kind, Color("9aa5a2"))
	t.set_color("icon_normal_color", kind, CREAM)
	t.set_color("icon_hover_color", kind, BRIGHT)
	t.set_color("icon_disabled_color", kind, Color("69736f"))

## Merges the look into Godot's default theme, which every Control falls back
## to wherever it sits (CanvasLayers do not pass a window's theme down).
static func install() -> void:
	var t := build()
	var base := ThemeDB.get_default_theme()
	base.merge_with(t)
	base.default_font = t.default_font
	base.default_font_size = t.default_font_size
	ThemeDB.fallback_font = t.default_font
	ThemeDB.fallback_font_size = t.default_font_size

## A white silhouette (ui/icons/README.md); null for a name that has none.
static var _icons := {}   # held: a picture that only a _draw() uses would be freed before the frame is drawn

static func icon(name: String) -> Texture2D:
	if not _icons.has(name):
		var path := "res://ui/icons/%s.svg" % name
		_icons[name] = load(path) if ResourceLoader.exists(path) else null
	return _icons[name]

extends Control
## Which of the three levels you are in (CLEAN-SCREEN-2027-01-01.md): a line in the level's colour round the land at all times,
## and, on coming to a level, its name and what you are there, for two seconds (longer the first time in a match).

const UI := preload("res://scripts/ui_theme.gd")
const LEVELS := [["battle", "Battle", "You lead squads. Choose units and order them one by one."],
	["theatre", "Region", "You are a general. Order divisions, and hold towns and provinces."],
	["world", "World", "You lead the nation. Govern, and deal with the other nations."]]
const STAY := 2.0
const FIRST := 4.5

var hud: Node
var level := 0
var _met := {}
var _left := 0.0
var _plate: PanelContainer
var _icon: TextureRect
var _name: Label
var _words: Label

func setup(hud_node: Node) -> void:
	hud = hud_node
	name = "LevelSign"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plate = PanelContainer.new()
	_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plate.visible = false
	add_child(_plate)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plate.add_child(row)
	_icon = hud._icon("battle", 52)
	_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_icon)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(column)
	_name = hud._text("", 30, UI.BRIGHT, true)
	_name.add_theme_font_size_override("font_size", 32)
	column.add_child(_name)
	_words = hud._text("", 16, UI.CREAM)
	column.add_child(_words)

## The level the match opens at: no word said, for the first minute has enough of them.
func show_level(to: int) -> void:
	level = to
	_met[to] = true
	queue_redraw()

func enter(to: int) -> void:
	level = to
	queue_redraw()
	_icon.texture = UI.icon(LEVELS[to][0])
	_icon.modulate = UI.ACCENTS[to]
	_name.text = LEVELS[to][1]
	_name.add_theme_color_override("font_color", UI.ACCENTS[to].lightened(0.35))
	_words.text = LEVELS[to][2]
	_plate.add_theme_stylebox_override("panel", UI.box(Color(UI.PANEL_LOW, 0.94), UI.ACCENTS[to], 2, 3, 16.0))
	_plate.reset_size()
	_left = STAY if _met.has(to) else FIRST
	_met[to] = true
	_plate.visible = true
	_process(0.0)

func _process(delta: float) -> void:
	if not _plate.visible: return
	_left -= delta / maxf(Engine.time_scale, 0.001)
	if _left <= 0.0 or hud.zoom_ui.covered():
		_plate.visible = false
		return
	_plate.modulate.a = clampf(_left / 0.4, 0.0, 1.0)
	var view := get_viewport_rect().size
	_plate.position = Vector2((view.x + UI.RAIL - _plate.size.x) * 0.5, view.y * 0.62)

func _draw() -> void:
	var c: Color = UI.ACCENTS[level]
	var view := get_viewport_rect().size
	draw_rect(Rect2(UI.RAIL, UI.STRIP, view.x - UI.RAIL, 3.0), c)
	draw_rect(Rect2(UI.RAIL, UI.STRIP, 3.0, view.y - UI.STRIP), c)
	draw_rect(Rect2(view.x - 3.0, UI.STRIP, 3.0, view.y - UI.STRIP), c)
	draw_rect(Rect2(UI.RAIL, view.y - 3.0, view.x - UI.RAIL, 3.0), c)

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED: queue_redraw()

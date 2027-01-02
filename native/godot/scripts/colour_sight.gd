extends CanvasLayer
## Colours for the colour-blind (native/FOURTEEN-2027-01.md, 12): the picture's colours are moved so that what one kind of eye cannot
## tell apart differs in a colour it can (daltonisation). It lies over everything, menus included, and costs nothing while it is off.
## With it on, the nations of a new or loaded match wear a palette that every eye can tell apart (colour_separation.gd).

const KINDS := [["Off", 0], ["Red weak", 1], ["Green weak", 2], ["Blue weak", 3]]
## Okabe and Ito's palette, without black.
const PALETTE := ["#0072b2", "#e69f00", "#56b4e9", "#d55e00", "#f0e442", "#009e73", "#cc79a7", "#f0f0f0"]

static var kind := -1          # -1: not read yet
var _sheet: ColorRect

static func wanted() -> int:
	if kind < 0:
		var cfg := ConfigFile.new()
		kind = clampi(int(cfg.get_value("graphics", "colour_sight", 0)), 0, 3) if cfg.load("user://settings.cfg") == OK else 0
	return kind

func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	show_kind(wanted())

func show_kind(value: int) -> void:
	kind = clampi(value, 0, 3)
	visible = kind > 0
	if kind == 0:
		if _sheet != null: _sheet.queue_free()
		_sheet = null
		return
	if _sheet == null:
		_sheet = ColorRect.new()
		_sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
		_sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/colour_sight.gdshader")
		_sheet.material = m
		add_child(_sheet)
	_sheet.material.set_shader_parameter("kind", kind)

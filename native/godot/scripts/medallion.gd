## The picture on a unit's or building's card: a square on its owner's colour, with a bar of that colour along its foot.
## Put the picture (a TextureRect) in as the first child; the bar is drawn by a child added here, so it always sits on top.
extends Control

const UI := preload("res://scripts/ui_theme.gd")

var tint := Color("2d3635"):   # the owner's colour
	set(value):
		tint = value
		queue_redraw()

class Frame extends Control:
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	func _draw() -> void:
		draw_rect(Rect2(Vector2(0.5, 0.5), size - Vector2.ONE), UI.EDGE, false, 1.0)
		draw_rect(Rect2(0, size.y - 4.0, size.x, 4.0), get_parent().tint.lightened(0.25))

func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(Frame.new())

func set_tint(colour: Color) -> void:
	tint = colour
	for c in get_children(): c.queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), UI.INK.lerp(tint, 0.45))

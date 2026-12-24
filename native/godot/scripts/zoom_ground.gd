extends Control
## What the interface draws on the land itself: at the battle level where each soldier will find cover, how a drill will run and
## which way its men are covered; at the theatre level the divisions, their plans and the plans a source has shown you; and the
## ring of a town that is being taken. Under every panel, never in the way of the mouse.

const UI := preload("res://scripts/ui_theme.gd")
const COVER := {2: Color("7ee08a"), 1: Color("f0d35e"), 0: Color("e8ecec"), -1: Color("ff6b55")}
const PREVIEW_MEN := 24

var world: Node
var ui: Node
var _tick := 0.0
var _spots: Array = []
var _plan := {}
var _at := Vector3.INF

func setup(interface: Node) -> void:
	ui = interface
	world = ui.world
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _process(delta: float) -> void:
	_tick -= delta / maxf(Engine.time_scale, 0.001)
	if _tick <= 0.0:
		_tick = 0.1
		look()
	queue_redraw()   # (it moves with the camera)

## Reads the mouse ten times a second: the cover at the place under it, or the armed drill's plan.
func look() -> void:
	_spots = []
	_plan = {}
	_at = Vector3.INF
	if world.camera == null or ui.level > 1 or not world.hud.visible or world.photo != null and world.photo.active: return
	if ui.level == 1 and ui.theatre.aim == "": return
	if get_viewport().gui_get_hovered_control() != null or world.dragging: return
	if ui.level == 0 and world.placing != "": return
	var spot = world.ground_point(get_viewport().get_mouse_position())
	if spot != null: preview(spot)

func preview(spot: Vector3) -> void:
	_at = spot
	if ui.level != 0: return
	var men: Array = ui.battle.chosen()
	if men.is_empty(): return
	var mode: String = str(world.order_mode)
	if mode.begins_with("drill:"): _plan = world.drills.plan(mode.substr(6), men, spot)
	elif mode == "": _spots = world.drills.positions(men.slice(0, PREVIEW_MEN), spot)

func _screen(p: Vector3) -> Vector2:
	return Vector2.INF if world.camera.is_position_behind(p) else world.camera.unproject_position(p)

func _up(p: Vector3, lift := 0.3) -> Vector3:
	return Vector3(p.x, maxf(world.height_at(p.x, p.z), 0.0) + lift, p.z)

func ring(at: Vector3, radius: float, colour: Color, width := 2.0, share := 1.0) -> void:
	var points := PackedVector2Array()
	var steps := 40
	for i in range(int(steps * share) + 1):
		var a := -PI * 0.5 + TAU * i / steps
		var s := _screen(_up(at + Vector3(cos(a), 0, sin(a)) * radius))
		if s == Vector2.INF: return
		points.append(s)
	if points.size() > 1: draw_polyline(points, colour, width, true)

## An arrow laid on the land along `route`.
func arrow(route: Array, colour: Color, width := 5.0, dashed := false) -> void:
	var points := PackedVector2Array()
	for i in range(route.size() - 1):
		for k in range(9 if i == route.size() - 2 else 8):
			var s := _screen(_up((route[i] as Vector3).lerp(route[i + 1], k / 8.0)))
			if s == Vector2.INF: return
			points.append(s)
	if points.size() < 2: return
	if dashed: _dashes(points, colour, width)
	else:
		draw_polyline(points, Color(0, 0, 0, colour.a * 0.45), width + 3.0, true)
		draw_polyline(points, colour, width, true)
	var tip := points[-1]
	var back := (tip - points[-3 if points.size() > 2 else 0]).normalized()
	if back == Vector2.ZERO: return
	var wide := Vector2(-back.y, back.x) * (width * 1.6 + 3.0)
	var head := tip + back * (width * 1.8 + 4.0)
	draw_colored_polygon(PackedVector2Array([head, tip + wide - back * 3.0, tip - wide - back * 3.0]), colour)

## Dashes of even length on the screen, whatever the slope of the land under them.
func _dashes(points: PackedVector2Array, colour: Color, width: float) -> void:
	var view := Rect2(Vector2.ZERO, size).grow(40.0)
	var walked := 0.0
	for i in range(points.size() - 1):
		var a := points[i]
		var span := points[i + 1] - a
		var far := span.length()
		if far < 0.5 or far > 6000.0: continue
		var at := 0.0
		while at < far:
			var phase := fmod(walked + at, 26.0)
			var step := minf((16.0 if phase < 16.0 else 26.0) - phase + 0.01, far - at)
			if phase < 16.0 and view.has_point(a + span * (at / far)): draw_line(a + span * (at / far), a + span * ((at + step) / far), colour, width)
			at += step
		walked += far

func words(at: Vector2, text: String, colour: Color, px := 13) -> void:
	var font := UI.font(600)
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var box := Rect2(at - Vector2(w * 0.5 + 6.0, px + 3.0), Vector2(w + 12.0, px + 8.0))
	draw_rect(box, Color(UI.INK, 0.78))
	draw_string(font, at - Vector2(w * 0.5, 1.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, colour)

func _draw() -> void:
	if world == null or world.camera == null or world.photo != null and world.photo.active: return
	if ui.level < 2: _towns()
	if ui.level == 0: _battle()
	elif ui.level == 1: _theatre()

# ---------------------------------------------------------------- battle

func _battle() -> void:
	for s in _spots:
		var c: Color = COVER[int(s.quality)]
		var p := _screen(s.at + Vector3.UP * 0.2)
		if p == Vector2.INF: continue
		draw_circle(p, 6.0, Color(0, 0, 0, 0.45))
		draw_circle(p, 4.5, c)
		if s.quality <= 0: continue
		# The arc he is covered from: ninety degrees toward the danger.
		var fan := PackedVector2Array([p])
		for k in range(7):
			var dir: Vector3 = (s.toward as Vector3).rotated(Vector3.UP, deg_to_rad(-45.0 + k * 15.0))
			var q := _screen(s.at + dir * 2.6 + Vector3.UP * 0.2)
			if q == Vector2.INF: break
			fan.append(q)
		if fan.size() == 8: draw_colored_polygon(fan, Color(c, 0.22))
	for r in world.drills.running:
		if int(r.owner) == 0: _drill(r, 0.45)
	if not _plan.is_empty(): _drill(_plan, 0.95)
	for u in world.units:
		if not u.selected or u.dead or u.owner != 0 or not u.has("suppressing"): continue
		var from := _screen(u.node.position + Vector3.UP * 1.4)
		var to := _screen(_up(u.suppressing.at))
		if from != Vector2.INF and to != Vector2.INF: draw_dashed_line(from, to, Color("ffb45e", 0.4), 1.5, 8.0)

func _drill(p: Dictionary, strength: float) -> void:
	var good := Color("7fd4ff", strength) if p.get("ok", true) else Color("ff6b55", strength)
	if p.route.size() > 1:
		if p.kind == "suppress":
			var from := _screen(_up(p.route[0], 1.0))
			var to := _screen(_up(p.at))
			if from != Vector2.INF and to != Vector2.INF: draw_dashed_line(from, to, Color("ffb45e", strength), 3.0, 12.0)
		else: arrow(Array(p.route), good, 5.0)
	ring(p.at, 6.0 if p.kind != "suppress" else 8.0, Color("ffb45e", strength) if p.kind == "suppress" else good, 2.5)
	if strength > 0.9:
		for group in [[p.base, Color("ffb45e")], [p.movers, Color("7fd4ff")]]:
			for u in group[0]:
				if not u.dead: ring(u.node.position, 1.5, group[1], 2.0)
		var at := _screen(_up(p.at, 1.0))
		if at != Vector2.INF: words((at - Vector2(0, 26)).clamp(Vector2(300, 150), size - Vector2(300, 150)), "%s: %s" % [world.drills.DRILLS[p.kind][0], p.note], UI.BRIGHT if p.get("ok", true) else UI.BAD)

# ---------------------------------------------------------------- towns, at the battle and the theatre level

func _towns() -> void:
	var t: RefCounted = world.towns
	if not t.enabled(): return
	var font_px := 14 if ui.level == 1 else 13
	for b in t.halls():
		if b.owner != 0 and world.fog != null and not world.fog.shows(b): continue
		var siege: Dictionary = t.taking(b)
		if ui.level == 0 and siege.is_empty(): continue
		var r: Dictionary = t.of(b)
		var at := _screen(b.root.position + Vector3.UP * (34.0 if ui.level == 1 else 22.0))
		if at == Vector2.INF or not Rect2(Vector2.ZERO, size).has_point(at): continue
		var tint := Color(world.map.nations[b.owner].color).lightened(0.35)
		if not siege.is_empty():
			var by := Color(world.map.nations[siege.by].color).lightened(0.3)
			ring(b.root.position, t.CENTRE, Color(1, 1, 1, 0.35), 2.0)
			ring(b.root.position, t.CENTRE, by, 6.0, siege.share)
			words(at, "%s · %s in %d s" % [r.name, "yours" if siege.by == 0 else "falls to %s" % world.diplomacy.name_of(siege.by), ceili(siege.left)], UI.GOOD if siege.by == 0 else UI.BAD, 15)
			continue
		words(at, r.name + (" · occupied" if t.occupied(b) else ""), tint, font_px)
		if t.occupied(b) and float(r.resistance) >= 25.0: words(at + Vector2(0, 22), "Resistance %d" % roundi(r.resistance), UI.BAD, 12)

# ---------------------------------------------------------------- theatre

func _theatre() -> void:
	var dv: RefCounted = world.divisions
	for d in dv.all:
		if dv.members(d).is_empty(): continue
		var mine: bool = d.owner == 0
		if not mine and not (world.rings.sees_plans(int(d.owner)) and world.hostile(0, d.owner)): continue
		var from: Vector3 = dv.centre(d)
		var colour := Color("ffd36a") if mine else Color("ff6b55")
		var lit: bool = mine and int(d.id) in ui.theatre.picked
		if not d.plan.is_empty(): _plan_arrow(str(d.plan.kind), from, d.plan.at, Color(colour, 0.95 if lit or not mine else 0.6), true, "+%d%%" % roundi(d.prep * 100.0) if mine else "ENEMY PLAN")
		elif d.order in dv.OFFENSIVE + ["defend", "line"] and d.goal is Vector3 and from.distance_to(d.goal) > 18.0: _plan_arrow(str(d.order), from, d.goal, Color(colour, 0.75 if lit else 0.4), false, "")
		if mine: _badge(d, from, lit)
	if ui.theatre.aim != "" and _at != Vector3.INF:
		for d in ui.theatre.chosen(): _plan_arrow(ui.theatre.aim, dv.centre(d), _at, Color("7fd4ff", 0.95), true, "")
	var t: RefCounted = world.towns
	for p in t.provinces:
		if p.kind == "town": continue
		var at := _screen(_up(p.at))
		if at == Vector2.INF or not Rect2(Vector2.ZERO, size).has_point(at): continue
		var who: int = t.holder(p)
		if world.fog != null and world.fog.enabled and not world.fog.watches(p.at) and who != 0: continue
		draw_circle(at, 4.0, Color(world.map.nations[who].color).lightened(0.3) if who >= 0 else Color("c9d2d0"))
		draw_string(UI.font(500), at + Vector2(8, 4), p.name + (" · CUT OFF" if who == 0 and t.is_cut(0, int(p.cell)) else ""), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 1, 1, 0.62) if not (who == 0 and t.is_cut(0, int(p.cell))) else UI.BAD)

func _plan_arrow(kind: String, from: Vector3, to: Vector3, colour: Color, planned: bool, note: String) -> void:
	var dir := to - from
	dir.y = 0.0
	if dir.length() < 2.0: return
	dir = dir.normalized()
	var side := Vector3(-dir.z, 0, dir.x)
	match kind:
		"encircle":
			for s in [-1.0, 1.0]: arrow([from, to + side * s * 55.0, to + dir * 45.0 + side * s * 18.0], colour, 6.0, planned)
		"line":
			arrow([from, to], Color(colour, colour.a * 0.6), 3.0, planned)
			var a := _screen(_up(to + side * 40.0))
			var b := _screen(_up(to - side * 40.0))
			if a != Vector2.INF and b != Vector2.INF: draw_line(a, b, colour, 6.0, true)
		"defend":
			arrow([from, to], colour, 3.0, planned)
			ring(to, 16.0, colour, 4.0)
		_:
			arrow([from, to], colour, 9.0 if kind == "attack" else 5.0, planned)
	if note != "":
		var mid := _screen(_up(from.lerp(to, 0.5)))
		if mid != Vector2.INF: words(mid, note, UI.BRIGHT, 12)

## A division's plate on the map: its name, and a line for strength and one for organisation.
func _badge(d: Dictionary, at: Vector3, lit: bool) -> void:
	var s := _screen(_up(at, 8.0))
	if s == Vector2.INF: return
	var font := UI.font(600)
	var w := maxf(font.get_string_size(d.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 16.0, 90.0)
	var box := Rect2(s - Vector2(w * 0.5, 40.0), Vector2(w, 32.0))
	draw_rect(box, Color("1d4a58", 0.94) if lit else Color(UI.PANEL_LOW, 0.92))
	draw_rect(box, UI.GOLD if lit else UI.TRIM, false, 2.0 if lit else 1.0)
	draw_string(font, box.position + Vector2(8, 15), d.name, HORIZONTAL_ALIGNMENT_LEFT, w - 12.0, 13, UI.BRIGHT)
	var strength: float = world.divisions.strength(d)
	for k in range(2):
		var share: float = strength if k == 0 else float(d.org) / 100.0
		draw_rect(Rect2(box.position + Vector2(8, 20 + k * 5), Vector2(w - 16.0, 3)), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(box.position + Vector2(8, 20 + k * 5), Vector2((w - 16.0) * share, 3)), Color("8fd68d") if k == 0 else Color("7fd4ff"))

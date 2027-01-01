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
var _town = null         # the town the order Take town points at
var _walls = null        # the building whose sections are shown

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
	_walls = _studied()
	_town = null
	if world.camera == null or ui.level > 1 or not world.hud.visible or world.photo != null and world.photo.active: return
	if ui.level == 1 and ui.theatre.aim == "": return
	if get_viewport().gui_get_hovered_control() != null or world.dragging: return
	if ui.level == 0 and world.placing != "": return
	var spot = world.ground_point(get_viewport().get_mouse_position())
	if spot != null: preview(spot)

## The building whose walls matter now: the one your garrison holds and you look at, or the enemy's under the mouse.
func _studied() -> Variant:
	if world.camera == null or ui.level != 0 or world.wounds == null: return null
	var b = world.selected_building
	if b != null and not b.dead and b.built and (b.has("sections") or not (b.get("garrison", []) as Array).is_empty()): return b
	if get_viewport().gui_get_hovered_control() != null or world.dragging or world.placing != "" or ui.battle.chosen().is_empty(): return null
	b = world.building_under(get_viewport().get_mouse_position())
	return b if b != null and not b.dead and b.built and world.hostile(0, int(b.owner)) else null

func preview(spot: Vector3) -> void:
	_at = spot
	if ui.level != 0: return
	var men: Array = ui.battle.chosen()
	if men.is_empty(): return
	var mode: String = str(world.order_mode)
	if world.quarters.lead != null: return
	if mode == "take": _town = world.towns.orders.pointed(get_viewport().get_mouse_position())
	elif mode.begins_with("drill:"): _plan = world.drills.plan(mode.substr(6), men, spot)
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
	if ui.level > 0: _abroad()

# ---------------------------------------------------------------- battle

func _battle() -> void:
	if _walls != null and not _walls.dead: _sections(_walls)
	if not world.line_draw.is_empty() and world.line_draw.on: _line(world.line_draw)
	if world.quarters.lead != null: _led(world.quarters.lead)
	for s in _spots:
		if s.quality <= 0 and _spots.size() > 6: continue   # many men: only the places that cover are worth a mark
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
	if _town != null and not _town.dead and str(world.order_mode) == "take":
		ring(_town.root.position, world.towns.orders.centre_of(_town), Color("7fd4ff"), 4.0)
		var mark := _screen(_town.root.position + Vector3.UP * 22.0)
		if mark != Vector2.INF: words(mark, "Take %s" % world.towns.name_of(_town), UI.BRIGHT, 15)
	for u in world.units:
		if not u.selected or u.dead or u.owner != 0 or not u.has("suppressing"): continue
		var from := _screen(u.node.position + Vector3.UP * 1.4)
		var to := _screen(_up(u.suppressing.at))
		if from != Vector2.INF and to != Vector2.INF: draw_dashed_line(from, to, Color("ffb45e", 0.4), 1.5, 8.0)

## The walls of `b` toward the camera, piece by piece: what holds, what is shaken, what is open; and who stands behind.
func _sections(b: Dictionary) -> void:
	var q: RefCounted = world.quarters
	var floors: int = q.floors_of(b)
	var half: float = float(b.footprint) * 0.42
	var tall: float = maxf(world.wounds.bounds(b).size.y, q.FLOOR) / floors
	var aimed := []
	if world.hostile(0, int(b.owner)):
		var hit: Dictionary = q.wall_under(b, get_viewport().get_mouse_position())
		if not hit.is_empty(): aimed = q.section_at(b, hit.at, hit.normal)
	var men: Array = preload("res://scripts/urban_garrison.gd").occupants(b) if int(b.owner) == 0 else []
	for s in range(4):
		var out: Vector3 = Vector3.BACK.rotated(Vector3.UP, s * PI * 0.5)
		var along := Vector3(out.z, 0, -out.x)
		var middle: Vector3 = b.root.to_global(out * half)
		if (b.root.global_transform.basis * out).dot(world.camera.global_position - middle) <= 0.0: continue
		for f in range(floors):
			var quad := PackedVector2Array()
			for c in [[-1, 0], [1, 0], [1, 1], [-1, 1]]:
				var p := _screen(b.root.to_global(out * half + along * half * c[0] * 0.98 + Vector3.UP * tall * (f + c[1] * 0.96)))
				if p == Vector2.INF: return
				quad.append(p)
			var share: float = b.sections[s][f] if b.has("sections") else 1.0
			var tint: Color = UI.GOOD if share > 0.6 else (UI.GOLD if share > 0.0 else UI.BAD)
			var on: bool = aimed == [s, f]
			if share < 1.0 or on: draw_colored_polygon(quad, Color(tint, 0.42 if on else 0.24))
			quad.append(quad[0])
			draw_polyline(quad, Color(tint, 1.0 if on else 0.55), 2.5 if on else 1.2, true)
			var at := (quad[0] + quad[2]) * 0.5
			var inside: int = men.filter(func(u): return u.get("post", []) == [s, f]).size()
			if share <= 0.0: words(at, "OPEN", UI.BAD, 12)
			elif inside > 0: words(at, "%d" % inside, UI.BRIGHT, 13)
			elif on: words(at, "%s, floor %d · %d%%" % [q.SIDES[s].capitalize(), f + 1, ceili(share * 100.0)], UI.BRIGHT, 13)

## A line being drawn with the right button: where each will stand, and the way they will look.
func _line(d: Dictionary) -> void:
	var plan: Dictionary = world.quarters.line_places(d.men, d.from, d.to)
	var blue := Color("7fd4ff")
	var a := _screen(_up(d.from))
	var b := _screen(_up(d.to))
	if a != Vector2.INF and b != Vector2.INF: draw_line(a, b, Color(blue, 0.8), 2.0, true)
	for s in plan.slots:
		var p := _screen(_up(s.at))
		if p == Vector2.INF: continue
		draw_circle(p, 5.0 if s.unit.get("vehicle", false) else 3.5, blue)
	var middle: Vector3 = (d.from + d.to) * 0.5
	arrow([middle, middle + plan.facing * 9.0], blue, 5.0)

## The unit in your hands: its reach, the sight under the mouse and how far its next round is.
func _led(u: Dictionary) -> void:
	ring(u.node.position, float(u.range), Color(UI.accent(), 0.28), 1.5)
	var at: Vector2 = get_viewport().get_mouse_position()
	var far: bool = world.quarters.aim_at != Vector3.INF and u.node.position.distance_to(world.quarters.aim_at) > float(u.range)
	var tint: Color = UI.BAD if far else UI.BRIGHT
	for k in range(4):
		var dir := Vector2.RIGHT.rotated(k * PI * 0.5)
		draw_line(at + dir * 8.0, at + dir * 20.0, tint, 2.0, true)
	var ready := 1.0 - clampf(float(u.reload) / maxf(float(u.cooldown), 0.1), 0.0, 1.0)
	draw_arc(at, 24.0, -PI * 0.5, -PI * 0.5 + TAU * ready, 32, UI.GOOD if ready >= 1.0 else UI.GOLD, 3.0, true)
	if far: words(at + Vector2(0, 44), "Out of range", UI.BAD, 12)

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
				var feet := Vector2.INF if u.dead else _screen(_up(u.node.position))
				if feet != Vector2.INF: draw_circle(feet, 4.0, group[1])
		var at := _screen(_up(p.at, 1.0))
		if at != Vector2.INF: words((at - Vector2(0, 26)).clamp(Vector2(300, 150), size - Vector2(300, 150)), "%s: %s" % [world.drills.DRILLS[p.kind][0], p.note], UI.BRIGHT if p.get("ok", true) else UI.BAD)

# ---------------------------------------------------------------- towns, at the battle and the theatre level

func _towns() -> void:
	var t: RefCounted = world.towns
	if not t.enabled(): return
	var font_px := 14 if ui.level == 1 else 13
	if ui.level == 0:
		for b in world.buildings:            # the block somebody is taking just now, and how far they are
			if not b.has("holding") or b.dead or (b.owner != 0 and int(b.holding.by) != 0) or _screen(b.root.position) == Vector2.INF: continue
			ring(b.root.position, 11.0, Color(world.map.nations[int(b.holding.by)].color).lightened(0.3), 4.0, clampf(float(b.holding.t) / t.TownBlocks.TAKE, 0.05, 1.0))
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
		if t.blocks.held > 0:
			var streets: Dictionary = t.blocks.count(b)
			if streets.held > 0: words(at - Vector2(0, 20), "%d of %d blocks taken" % [streets.held, streets.all], UI.BAD if b.owner == 0 else UI.GOOD, 12)
		if t.occupied(b) and float(r.resistance) >= 25.0: words(at + Vector2(0, 22), "Resistance %d" % roundi(r.resistance), UI.BAD, 12)

# ---------------------------------------------------------------- theatre

func _theatre() -> void:
	var dv: RefCounted = world.divisions
	for d in dv.all:
		if d.has("lift"):
			_lift(d)
			continue
		if dv.members(d).is_empty(): continue
		var mine: bool = d.owner == 0 or d.has("joint")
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

## A division on its way by sea or air: the route left, and where it is.
func _lift(d: Dictionary) -> void:
	if d.owner != 0 and not d.has("joint"): return
	var l: Dictionary = d.lift
	var blue := Color("7fd4ff")
	if l.stage == "way": arrow([l.at] + (l.route if l.route.size() > 0 else [l.to]), Color(blue, 0.8), 4.0, true)
	else: arrow([l.gate, l.to], Color(blue, 0.5), 3.0, true)
	ring(l.to, 14.0, blue, 2.5)
	_badge(d, l.at if l.stage == "way" else world.divisions.centre(d), int(d.id) in ui.theatre.picked)

## Bases on foreign soil and the seas that are closed.
func _abroad() -> void:
	for b in world.reach.bases:
		if b.owner != 0 and b.host != 0 and world.fog != null and world.fog.enabled and not world.fog.watches(b.at): continue
		var at := _screen(_up(b.at, 10.0))
		if at == Vector2.INF: continue
		var tint := Color(world.map.nations[b.owner].color).lightened(0.35)
		draw_texture_rect(UI.icon("base"), Rect2(at - Vector2(11, 38), Vector2(22, 22)), false, tint)
		words(at, b.name, tint, 12)
	for b in world.reach.blockades:
		var mine: bool = b.by == 0
		var tint: Color = UI.accent() if mine else UI.BAD
		ring(b.at, world.reach.STATION, Color(tint, 0.35), 2.0)
		ring(b.at, world.reach.STATION, tint, 5.0, maxf(0.02, b.strength))
		var at := _screen(_up(b.at, 4.0))
		if at == Vector2.INF: continue
		draw_texture_rect(UI.icon("blockade"), Rect2(at - Vector2(13, 44), Vector2(26, 26)), false, tint)
		words(at + Vector2(0, 34), "Blockade of %s: %d%%" % [world.diplomacy.name_of(b.on) if b.on > 0 else "your coast", roundi(b.strength * 100.0)] if b.strength > 0.0 else "Ships are on their way", UI.BRIGHT, 13)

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
	draw_rect(box, Color("3c4543", 0.94) if lit else Color(UI.PANEL_LOW, 0.92))
	draw_rect(box, UI.GOLD if lit else UI.TRIM, false, 2.0 if lit else 1.0)
	draw_string(font, box.position + Vector2(8, 15), d.name, HORIZONTAL_ALIGNMENT_LEFT, w - 12.0, 13, UI.BRIGHT)
	var strength: float = world.divisions.strength(d)
	for k in range(2):
		var share: float = strength if k == 0 else float(d.org) / 100.0
		draw_rect(Rect2(box.position + Vector2(8, 20 + k * 5), Vector2(w - 16.0, 3)), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(box.position + Vector2(8, 20 + k * 5), Vector2((w - 16.0) * share, 3)), Color("8fd68d") if k == 0 else Color("7fd4ff"))

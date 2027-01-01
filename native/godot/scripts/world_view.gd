extends Control
## The far end of the mouse wheel: past the battlefield the camera climbs until the whole map is one political
## world. Three levels, one continuous zoom:
##   Battle    up to about 240 m: single soldiers and tanks, micro tactics.
##   Theatre   a front or a region; unit badges (unit_overlay.gd).
##   World     the whole map from almost straight above. Armies become counters that can be selected and given
##             orders, nations carry their names, borders are washed in their colours, wars and alliances are lines
##             between capitals, and the World Affairs panel deals with their governments.
## Wheel up dives to whatever is under the cursor; Z jumps between the battle and the world. The simulation is the
## same one throughout: nothing pauses and nothing is simplified when the view is far.
const Live := preload("res://scripts/live.gd")
const UI := preload("res://scripts/ui_theme.gd")
const Overlay := preload("res://scripts/unit_overlay.gd")
const THEATRE := 240.0          ## camera distance where the battle ends
const HIDE_LAYER := 20          ## render layer of what a world map has no room for (deposit icons, floating labels)
const GROUND_LAYER := 19        ## and of the land and the sea, all that is drawn from the very top
const EVERYTHING := 0xFFFFF
const TOP_PITCH := 1.38         ## almost straight down, so north to south reads like an atlas
const FOG_LIFT := 0.8          ## how much of the unexplored darkness a world map leaves out (the land's shape, never the troops on it)
const PANEL_W := 318.0
const WAR := Color("f0674f")
const ALLY := Color("8fd68d")
const TRADE := Color("d9b45f")
const TIERS := ["Battle", "Region", "World"]

var world: Node
var blend := 0.0                ## 0 the ordinary camera, 1 the world map
var armies: Array = []          ## {owner, kind, units, count, at, goal, fighting, hp, rect}
var nations: Array = []         ## {id, at, cells, rect}: nations with a place on the map
var battles: Array = []         ## centres of contested land
var picked := -1                ## the nation whose card is open
var _return_to := Vector3.INF   ## where the last battle view was
var _fly = null                 ## the point the camera is gliding to
var _fly_last := Vector3.INF
var _tick := 0.0
var _redraw := 0.0
var _clock := 0.0
var _last_eye := Transform3D.IDENTITY
var _lift_set := -1.0
var _exposure := -1.0           ## the battle camera's own exposure
var _bar: PanelContainer
var _buttons: Array[Button] = []
var _panel: PanelContainer
var _where: Label
var _clear_button: Button
var _list: VBoxContainer
var _title: Label
var folded := false
var _card: VBoxContainer
var _scroll: ScrollContainer
var _rows: MarginContainer
var _signature := ""
var _said := ""

func setup(world_node: Node, hud: Node) -> void:
	world = world_node
	name = "WorldView"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_bar(hud)
	_build_panel(hud)

# ---------------------------------------------------------------- the zoom

## The farthest the camera goes on a map `size` metres wide: all of it in view.
static func limit_for(size: float) -> float:
	return maxf(520.0, size * 1.42)

## Where the climb to the world view begins and ends, for a farthest distance `far`.
static func span_for(far: float) -> Vector2:
	var begin := clampf(far * 0.45, 300.0, 620.0)
	return Vector2(begin, maxf(begin + 120.0, far * 0.62))

static func blend_at(distance: float, size: float) -> float:
	var span := span_for(limit_for(size))
	return smoothstep(span.x, span.y, distance)

## 0 battle, 1 theatre, 2 world.
func tier() -> int:
	var d: float = world.cam_dist_target
	return 2 if blend_at(d, float(world.map.mapSize)) > 0.5 else (1 if d > THEATRE else 0)

func is_world() -> bool:
	return blend > 0.5

## One notch of the wheel from `from` toward `to`. Between two levels there is no standing: a notch that would end at the edge
## goes over it, so the player is always plainly in one of the three.
func step(from: float, to: float) -> float:
	var span := span_for(world.max_zoom())
	var up := to > from
	for edge in [Vector2(THEATRE * 0.92, THEATRE * 1.1), Vector2(span.x * 0.99, span.y)]:
		if to > edge.x and to < edge.y: return edge.y if up else edge.x
		if up and from <= edge.x and to >= edge.y or not up and from >= edge.y and to <= edge.x: return edge.y if up else edge.x
	return to

func go_to(level: int) -> void:
	if level > 0 and world.cam_dist_target <= THEATRE:
		_return_to = world.cam_focus
	match level:
		0:
			world.cam_dist_target = 115.0
			if _return_to != Vector3.INF and world.cam_dist > THEATRE:
				glide(_return_to)
		1:
			world.cam_dist_target = minf(420.0, span_for(world.max_zoom()).x * 0.99)
			if _return_to != Vector3.INF and is_world():
				glide(_return_to)
		2: world.cam_dist_target = world.max_zoom()

func toggle() -> void:
	go_to(0 if tier() == 2 else 2)

## Down to the battlefield at `at`.
func dive(at: Vector3) -> void:
	world.cam_dist_target = 115.0
	glide(at)

func glide(at: Vector3) -> void:
	_fly = Vector3(at.x, world.cam_focus.y, at.z)
	_fly_last = world.cam_focus

func _process(delta: float) -> void:
	if world == null or world.camera == null or world.map.is_empty():
		return
	var real: float = delta / maxf(Engine.time_scale, 0.001)
	_clock += real
	if world.cam_dist_target <= THEATRE and _fly == null:
		_return_to = world.cam_focus
	if _fly != null:
		# (any other movement of the camera, the player's above all, ends the glide)
		if world.cam_focus.distance_to(_fly_last) > 0.5 or world.cam_focus.distance_to(_fly) < 1.0:
			_fly = null
		else:
			world.cam_focus = world.cam_focus.lerp(_fly, 1.0 - exp(-real * 9.0))
			world.clamp_camera()
			_fly_last = world.cam_focus
	blend = blend_at(world.cam_dist, float(world.map.mapSize)) if not photographing() else 0.0
	_apply()
	var on: bool = blend > 0.25
	visible = on
	_tick -= real
	if _tick <= 0.0:
		_tick = 0.25
		_sync_bar()
		if on:
			gather()
			_layout()
		_sync_panel()
	if not on:
		return
	modulate.a = smoothstep(0.25, 0.5, blend)
	_redraw -= real
	if _redraw <= 0.0 or not world.camera.global_transform.is_equal_approx(_last_eye):
		_redraw = 0.1
		_last_eye = world.camera.global_transform
		queue_redraw()

func photographing() -> bool:
	return world.get("photo") != null and world.photo.active

## What the land itself does at the world level: borders washed in their colours, the unexplored land's shape
## faintly there, and no icons meant for a closer look.
func _apply() -> void:
	var lift := snappedf(blend * FOG_LIFT, 0.01)
	if lift != _lift_set:
		_lift_set = lift
		RenderingServer.global_shader_parameter_set("fog_lift", lift)
		# A map lit by a low sun reads dark from straight above: expose for the ground, as a satellite does.
		if not photographing() and world.env != null:
			if _exposure < 0.0:
				_exposure = world.env.tonemap_exposure
			world.env.tonemap_exposure = lerpf(_exposure, _exposure * 2.3, blend)
	# From high up a tree or a house is less than a pixel, yet all of them are in view at once: thousands of draw
	# calls for nothing. Only the land and the sea stay; towns and armies are drawn here as symbols.
	if blend > 0.6:
		for node in [world.terrain_node, world.sea_node]:
			for tile in node.get_children(): tile.set_layer_mask_value(GROUND_LAYER, true)
		world.camera.cull_mask = 1 << (GROUND_LAYER - 1)
	else:
		world.camera.cull_mask = EVERYTHING if blend < 0.35 else EVERYTHING & ~(1 << (HIDE_LAYER - 1))
	if world.territory != null:
		world.territory.set_world_view(blend > 0.35)

func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set("fog_lift", 0.0)

# ---------------------------------------------------------------- what is on the map

static func kind_of(u: Dictionary) -> String:
	return {"SEA": "sea", "AIR": "air"}.get(Overlay.role_of(u), "land")

## Armies as counters: units of one owner and arm that stand together. The grid they are filed by doubles with the
## height, so counters keep still while the view moves.
func gather() -> void:
	var cell: float = pow(2.0, roundf(log(maxf(world.cam_dist * 0.05, 16.0)) / log(2.0)))
	var bins := {}
	for u in world.units:
		if u.dead or u.get("stowed", false) or u.key == "worker" or not is_instance_valid(u.node):
			continue
		if int(u.owner) != 0 and world.fog != null and not world.fog.shows(u):
			continue
		var p: Vector3 = u.node.position
		var key := "%d %s %d %d" % [u.owner, kind_of(u), floori(p.x / cell), floori(p.z / cell)]
		if not bins.has(key):
			bins[key] = {"owner": int(u.owner), "kind": kind_of(u), "units": [], "sum": Vector3.ZERO}
		bins[key].units.append(u)
		bins[key].sum += p
	armies.clear()
	for b in bins.values():
		var at: Vector3 = b.sum / b.units.size()
		var home := {}
		for a in armies:
			if a.owner == b.owner and a.kind == b.kind and Vector2(a.at.x - at.x, a.at.z - at.z).length() < cell * 0.75:
				home = a
				break
		if home.is_empty():
			home = {"owner": b.owner, "kind": b.kind, "units": [], "at": at, "rect": Rect2()}
			armies.append(home)
		home.at = (home.at * home.units.size() + b.sum) / (home.units.size() + b.units.size())
		home.units.append_array(b.units)
	for a in armies:
		var hp := 0.0
		var most := 0.0
		var goal := Vector3.ZERO
		var going := 0
		a.fighting = false
		var roles := {}
		for u in a.units:
			hp += float(u.hp)
			most += float(u.max_hp)
			var role := Overlay.role_of(u)
			roles[role] = int(roles.get(role, 0)) + 1
			if u.get("enemy") != null and not u.enemy.get("dead", true):
				a.fighting = true
			if u.owner == 0 and u.get("target") != null:
				goal += u.target
				going += 1
		a.count = a.units.size()
		a.hp = clampf(hp / maxf(most, 1.0), 0.0, 1.0)
		a.goal = goal / going if going * 2 > a.count else null
		a.role = "INF"
		for role in roles:
			if int(roles[role]) > int(roles.get(a.role, 0)): a.role = role
	# Nations: the capital, or the middle of the land when it has spread.
	nations.clear()
	battles.clear()
	var t: Node = world.territory
	var cells := {}
	if t != null:
		for i in range(t.owner_of.size()):
			var o: int = t.owner_of[i]
			if o >= 0:
				cells[o] = int(cells.get(o, 0)) + 1
			if t.contested[i] and battles.size() < 40:
				var c: Vector3 = t.center(i)
				if (world.fog == null or world.fog.charted(c)) and not battles.any(func(b): return b.distance_to(c) < cell):
					battles.append(c)
	for id in range(world.map.nations.size()):
		var hq = capital(id)
		if hq == null or world.diplomacy.defeated(id):
			continue
		nations.append({"id": id, "at": hq.root.position, "cells": int(cells.get(id, 0)), "rect": Rect2(), "plate": Rect2()})
	if picked >= 0 and world.diplomacy.defeated(picked):
		picked = -1

func capital(id: int):
	for b in world.buildings:
		if b.owner == id and b.key == "hq" and not b.dead:
			return b
	return null

func colour_of(id: int) -> Color:
	return Color(world.map.nations[id].color).lightened(0.15)

# ---------------------------------------------------------------- drawing

func _on_screen(p: Vector3) -> Vector2:
	return world.camera.unproject_position(p)

## Near enough to the screen to be drawn. While the camera is still tilted, a place level with it lands a hundred thousand pixels
## away, where a small shape collapses and the renderer reports an error.
func _in_sight(p: Vector2) -> bool:
	return get_viewport_rect().grow(800.0).has_point(p)

func _draw() -> void:
	if world == null or world.camera == null or blend <= 0.25:
		return
	var font := ThemeDB.fallback_font
	_draw_relations()
	for b in battles:
		var p := _on_screen(b)
		var pulse := 0.5 + 0.5 * sin(_clock * 4.0 + b.x)
		draw_circle(p, 9.0 + 5.0 * pulse, Color(1.0, 0.45, 0.16, 0.16))
		draw_circle(p, 4.0 + 2.0 * pulse, Color(1.0, 0.62, 0.22, 0.6))
	_draw_life()
	var halls := []
	for b in world.buildings:
		if b.dead or b.key == "hq" or (world.fog != null and not world.fog.shows(b)):
			continue
		var p := _on_screen(b.root.position)
		if not b.key in ["cityCenter", "villageCenter"]:
			draw_rect(Rect2(p - Vector2(1.5, 1.5), Vector2(3, 3)), colour_of(b.owner).lightened(0.25))   # a town is the sum of its buildings
			continue
		# A town is as large as the people in it; a village that died is a hollow mark.
		var people: float = world.townsfolk.people_in(b) if world.get("townsfolk") != null else 60.0
		var s := clampf(2.0 + sqrt(people) * 0.2, 2.5, 7.0)
		halls.append([b, p, s])
		draw_rect(Rect2(p - Vector2(s, s), Vector2(s, s) * 2.0).grow(1.5), Color("141716"))
		draw_rect(Rect2(p - Vector2(s, s), Vector2(s, s) * 2.0), colour_of(b.owner), not (world.get("townsfolk") != null and world.townsfolk.empty(b)))
	# Missiles on their way, whoever fired them, if anyone of yours can see them.
	for m in world.missiles.flying if world.missiles != null else []:
		if m.get("node") != null and is_instance_valid(m.node) and m.node.is_visible_in_tree():
			var p := _on_screen(m.node.position)
			draw_circle(p, 7.0, Color(WAR, 0.3))
			draw_circle(p, 3.0, Color("ffd9a0"))
	for a in armies:
		if a.goal != null:
			_arrow(_on_screen(a.at), _on_screen(a.goal), UI.GOLD)
	_layout()
	_draw_names(halls)
	for n in nations:
		_draw_nation(n)
	for a in armies:
		_draw_army(a, font)

## The lights of the towns at night, seen from far above, and people on the move between them.
func _draw_life() -> void:
	if world.get("townsfolk") == null or not world.townsfolk.enabled(): return
	var dark := clampf(float(world.weather.night) if world.get("weather") != null else 0.0, 0.0, 1.0) * smoothstep(0.25, 0.8, blend)
	for b in world.towns.halls() if dark > 0.05 else []:
		if world.fog != null and not world.fog.shows(b): continue
		var p := _on_screen(b.root.position)
		var r := 5.0 + sqrt(world.townsfolk.people_in(b)) * 0.9
		for k in range(4): draw_circle(p, r * (1.0 - k * 0.22), Color(1.0, 0.76, 0.36, 0.13 * dark))
	for s in world.townsfolk.streams:
		if s.owner != 0 or (not s.fled and s.n < 0.12): continue
		var a := _on_screen(s.from)
		var b := _on_screen(s.to)
		var colour := Color("ff9a5c") if s.fled else Color("cfd8c0")
		draw_dashed_line(a, b, Color(colour, 0.35), 1.0, 5.0)
		for k in range(4): draw_circle(a.lerp(b, fposmod(_clock * 0.05 + k * 0.25, 1.0)), 2.4 if s.fled else 1.6, colour)

## Names of the towns, the largest first, where there is room for them.
func _draw_names(halls: Array) -> void:
	var taken: Array[Rect2] = []
	for n in nations: taken.append(n.plate)
	for a in armies: taken.append(a.rect)
	halls.sort_custom(func(a, b): return a[2] > b[2])
	var font := ThemeDB.fallback_font
	for h in halls:
		var size := 13 if h[0].key == "cityCenter" else 11
		var text: String = world.towns.name_of(h[0])
		var width: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		for at: Vector2 in [h[1] + Vector2(h[2] + 5.0, size * 0.36), h[1] + Vector2(-width - h[2] - 5.0, size * 0.36), h[1] + Vector2(-width * 0.5, h[2] + size + 2.0)]:
			var box := Rect2(at - Vector2(2, size), Vector2(width + 4.0, size + 4.0))
			if taken.any(func(r): return r.intersects(box)): continue
			taken.append(box)
			draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4, Color(0.05, 0.06, 0.06, 0.85))
			draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color("f6ecd4") if h[0].key == "cityCenter" else Color("d8d2c0"))
			break

func flag_of(id: int) -> Texture2D:
	return preload("res://scripts/flags.gd").texture(preload("res://scripts/factions.gd").identity(world, id))

## Lines between capitals: the open nation's wars and treaties, or your own.
func _draw_relations() -> void:
	var from := maxi(picked, 0)
	var d: Node = world.diplomacy
	var at := {}
	for n in nations: at[n.id] = _on_screen(n.at)
	if not at.has(from): return
	for id in at:
		if id == from: continue
		if d.at_war(from, id): _link(at[from], at[id], WAR, 2.5, 9.0)
		elif d.allied(from, id): _link(at[from], at[id], ALLY, 2.5, 0.0)
		elif d.pact[from][id]: _link(at[from], at[id], TRADE, 1.5, 4.0)

## A gently bowed line, dashed when `dash` is set.
func _link(a: Vector2, b: Vector2, colour: Color, width: float, dash: float) -> void:
	var side := (b - a).orthogonal() * 0.09
	var points := PackedVector2Array()
	for i in range(25):
		var t := i / 24.0
		points.append(a.lerp(b, t) + side * sin(t * PI))
	draw_polyline(points, Color(0, 0, 0, 0.35), width + 2.0, true)
	if dash <= 0.0:
		draw_polyline(points, Color(colour, 0.85), width, true)
		return
	for i in range(24):
		draw_dashed_line(points[i], points[i + 1], Color(colour, 0.9), width, dash, true, true)

func _arrow(a: Vector2, b: Vector2, colour: Color) -> void:
	if a.distance_to(b) < 26.0:
		return
	if not _in_sight(b):
		return
	var dir := (b - a).normalized()
	var tip := b - dir * 10.0
	draw_line(a, tip, Color(0, 0, 0, 0.45), 5.0, true)
	draw_line(a, tip, Color(colour, 0.9), 2.5, true)
	draw_colored_polygon(PackedVector2Array([b, tip + dir.orthogonal() * 6.0, tip - dir.orthogonal() * 6.0]), colour)

static func _name_size(n: Dictionary) -> int:
	return clampi(13 + int(sqrt(float(n.cells)) * 0.35), 14, 22)

## Where every name and counter stands on the screen, none over another: what is drawn and what is clicked.
func _layout() -> void:
	var placed: Array[Rect2] = []
	for n in nations:
		var p := _on_screen(n.at)
		var size := _name_size(n)
		var width: float = UI.narrow().get_string_size(str(world.map.nations[n.id].name).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		n.plate = _clear(Rect2(p + Vector2(-width * 0.5 - 10.0 - size * 0.9, -28.0 - size), Vector2(width + 20.0 + size * 1.8, size + 10.0)), placed, -1.0)
		n.rect = n.plate.merge(Rect2(p - Vector2(12, 12), Vector2(24, 24))) if n.plate.get_center().distance_to(p) < 60.0 else n.plate
	for n in nations:
		placed.append(Rect2(_on_screen(n.at) - Vector2(12, 12), Vector2(24, 24)))   # the capital's star stays in sight
	for a in armies:
		a.rect = _clear(Rect2(_on_screen(a.at) - Vector2(26, 12), Vector2(52, 24)), placed, 1.0)

## `box`, moved up (-1) or down (1) past the boxes already placed.
func _clear(box: Rect2, placed: Array[Rect2], way: float) -> Rect2:
	for tries in range(8):
		var clash := false
		for other in placed:
			if other.intersects(box):
				box.position.y = other.position.y - box.size.y - 3.0 if way < 0.0 else other.end.y + 3.0
				clash = true
		if not clash: break
	placed.append(box)
	return box

func _draw_nation(n: Dictionary) -> void:
	var p := _on_screen(n.at)
	if not _in_sight(p): return
	var colour := colour_of(n.id)
	var star := PackedVector2Array()
	for k in range(10):
		star.append(p + Vector2.from_angle(-PI / 2.0 + k * PI / 5.0) * (8.0 if k % 2 == 0 else 3.6))
	draw_circle(p, 11.0, Color("141716"))
	draw_arc(p, 11.0, 0.0, TAU, 28, colour, 2.0, true)
	draw_colored_polygon(star, Color("f7e3ab"))
	var serif: Font = UI.narrow()
	var text: String = str(world.map.nations[n.id].name).to_upper()
	var size := _name_size(n)
	var box: Rect2 = n.plate
	draw_rect(box, Color(UI.INK, 0.88))
	draw_rect(Rect2(box.position, Vector2(4.0, box.size.y)), colour)
	draw_rect(box, UI.GOLD if n.id == picked else Color(standing_colour(n.id), 0.8), false, 2.0 if n.id == picked else 1.0)
	var flag := flag_of(n.id)
	if flag != null: draw_texture_rect(flag, Rect2(box.position + Vector2(9.0, 5.0), Vector2(size * 1.5, size)), false)
	draw_string(serif, box.position + Vector2(11.0 + size * 1.8, size + 2.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color("f6ecd4"))

## An army counter as on a staff map: the arm's symbol in the owner's colour, how many, and its strength.
func _draw_army(a: Dictionary, font: Font) -> void:
	var p := _on_screen(a.at)
	if not _in_sight(p): return
	var box: Rect2 = a.rect
	var colour := colour_of(a.owner)
	var chosen: bool = a.owner == 0 and a.units.any(func(u): return u.selected)
	if box.get_center().distance_to(p) > 20.0:
		draw_line(p, box.get_center(), Color(colour, 0.7), 1.5, true)
	if a.fighting:
		draw_rect(box.grow(3.0 + 2.0 * sin(_clock * 6.0)), Color(1.0, 0.42, 0.18, 0.55), false, 2.0)
	draw_rect(box.grow(1.5), Color("141716"))
	draw_rect(box, colour.darkened(0.45))
	var sign := Rect2(box.position + Vector2(3, 3), Vector2(22, 14))
	draw_rect(sign, colour.lightened(0.45))
	var ink := Color("141716")
	var c := sign.get_center()
	match a.role:
		"INF":
			draw_line(sign.position, sign.end, ink, 1.5, true)
			draw_line(Vector2(sign.end.x, sign.position.y), Vector2(sign.position.x, sign.end.y), ink, 1.5, true)
		"ARM":
			draw_set_transform(c, 0.0, Vector2(1.7, 1.0))
			draw_arc(Vector2.ZERO, 4.4, 0.0, TAU, 20, ink, 1.3, true)
			draw_set_transform(Vector2.ZERO)
		"ART": draw_circle(c, 3.4, ink)
		"AA": draw_arc(c + Vector2(0, 5), 7.0, PI, TAU, 14, ink, 1.6, true)
		"AIR":
			draw_line(c - Vector2(8, 0), c + Vector2(8, 0), ink, 2.2, true)
			draw_line(c - Vector2(0, 5), c + Vector2(0, 5), ink, 1.6, true)
		"SEA":
			draw_colored_polygon(PackedVector2Array([c + Vector2(-8, 0), c + Vector2(8, 0), c + Vector2(5, 5), c + Vector2(-5, 5)]), ink)
			draw_line(c, c - Vector2(0, 5), ink, 1.6, true)
	draw_string(font, box.position + Vector2(28, 15), str(a.count), HORIZONTAL_ALIGNMENT_CENTER, 22, 13, Color.WHITE)
	var bar := Rect2(box.position + Vector2(3, 19), Vector2(box.size.x - 6.0, 2.5))
	draw_rect(bar, Color(0, 0, 0, 0.6))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * a.hp, bar.size.y)), UI.GOOD if a.hp > 0.5 else WAR)
	draw_rect(box, Color("ffe08a") if chosen else Color(0, 0, 0, 0.6), false, 2.0 if chosen else 1.0)

# ---------------------------------------------------------------- the mouse on the world map

func army_at(screen: Vector2) -> Dictionary:
	for i in range(armies.size() - 1, -1, -1):
		if armies[i].rect.grow(2.0).has_point(screen):
			return armies[i]
	return {}

func nation_at(screen: Vector2) -> int:
	for n in nations:
		if n.rect.has_point(screen):
			return n.id
	return -1

## Clicks on counters and names (world.gd asks here first). False: an ordinary click on the map, so box selection,
## move orders, missile targets and the rest work from the world view as they do on the battlefield.
func handle(event: InputEvent) -> bool:
	if not is_world() or not (event is InputEventMouseButton) or not event.pressed:
		return false
	if world.placing != "" or world.order_mode != "" or world.missile_aim != "" or world.transport_kind != "" or world.land_buyer != null \
			or world.landing_aim or world.pickup_aim or not world.payload_pick.is_empty() or (world.occupation != null and world.occupation.placing):
		return false
	var army := army_at(event.position)
	if event.button_index == MOUSE_BUTTON_LEFT:
		if event.double_click:
			var spot = army.at if not army.is_empty() else world.ground_point(event.position)
			if spot != null:
				dive(spot)
			return true
		if not army.is_empty() and army.owner == 0:
			select_army(army, event.shift_pressed)
			return true
		var id: int = army.owner if not army.is_empty() else nation_at(event.position)
		if id >= 0:
			pick_nation(id)
			return true
	elif event.button_index == MOUSE_BUTTON_RIGHT and not army.is_empty() and army.owner != 0:
		var mine: Array = world.units.filter(func(u): return u.selected and not u.dead and u.owner == 0 and u.dmg > 0.0)
		if mine.is_empty():
			return false
		world.engagement.authorize(army.owner, func(): attack_army(mine, army), {"at": army.at, "unit": army.units[0], "target": "its troops at the border"})
		return true
	return false

func select_army(army: Dictionary, add := false) -> void:
	for u in world.units:
		if not add: u.selected = false
	for u in army.units:
		if not u.dead: u.selected = true
	for u in world.units:
		u.ring.visible = u.selected
	world.select_building(null)

## Each of yours takes an enemy of that army it can hurt, spread over its ranks; the others go along.
func attack_army(mine: Array, army: Dictionary) -> void:
	var foes: Array = army.units.filter(func(u): return not u.dead)
	if foes.is_empty():
		return
	var idle := []
	for i in range(mine.size()):
		var u: Dictionary = mine[i]
		if u.dead: continue
		var sent := false
		for k in range(foes.size()):
			var foe: Dictionary = foes[(i + k) % foes.size()]
			if world.effectiveness(u, foe) > 0.01:
				world.order_attack([u], foe)
				sent = true
				break
		if not sent: idle.append(u)
	if not idle.is_empty():
		world.order_move(idle, army.at, true)

# ---------------------------------------------------------------- the switch beside the minimap

func _build_bar(hud: Node) -> void:
	_bar = PanelContainer.new()
	_bar.name = "ZoomBar"
	for side in ["anchor_left", "anchor_right", "anchor_top", "anchor_bottom"]:
		_bar.set(side, 1.0)
	_bar.offset_left = -220
	_bar.offset_right = -12
	_bar.offset_top = -UI.FOOT
	_bar.offset_bottom = -246
	_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN   # taller letters push it up, never over the lenses below
	_bar.add_theme_stylebox_override("panel", UI.plate(UI.PANEL_TOP, UI.PANEL_LOW, UI.TRIM, 2.0))
	hud.add_child(_bar)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	_bar.add_child(column)
	# Which level this is, in words, over the three keys that change it.
	var head := HBoxContainer.new()
	column.add_child(head)
	_where = _text(head, "", 17, UI.BRIGHT)
	_where.add_theme_font_override("font", UI.serif())
	_where.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_where.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_clear_button = Button.new()
	_clear_button.name = "ClearView"
	_clear_button.text = "F7"
	_clear_button.toggle_mode = true
	_clear_button.focus_mode = Control.FOCUS_NONE
	_clear_button.custom_minimum_size = Vector2(34, 26)
	_clear_button.add_theme_font_override("font", UI.narrow())
	_clear_button.tooltip_text = "Only the land (F7): the panels beside it step back until you press it again"
	_clear_button.pressed.connect(func(): hud.toggle_clear_view())
	head.add_child(_clear_button)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	column.add_child(row)
	var tips := ["Down to the battlefield: single units (Z, or roll the wheel up over a place)",
		"A whole region: your divisions, towns and provinces", "The whole world: armies, nations and politics (Z, or roll the wheel down)"]
	for i in range(3):
		var b := UI.tile(Button.new(), ["battle", "theatre", "world"][i], TIERS[i], "", Vector2(60, 40), 18)
		b.tooltip_text = tips[i]
		b.toggle_mode = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func(): hud.zoom_ui.jump(i) if hud.zoom_ui != null else go_to(i))
		row.add_child(b)
		_buttons.append(b)

func _sync_bar() -> void:
	for i in range(3): _buttons[i].set_pressed_no_signal(i == tier())
	_where.text = TIERS[tier()] + " level"

# ---------------------------------------------------------------- the nations, at the right of the world level

func fold(shut: bool) -> void:
	folded = shut
	_signature = ""
	_sync_panel()


func _build_panel(hud: Node) -> void:
	_panel = PanelContainer.new()
	_panel.name = "NationsPanel"
	_panel.offset_top = UI.TOP
	_panel.visible = false
	_panel.add_theme_stylebox_override("panel", UI.plate(Color(UI.PANEL_TOP, 0.95), Color(UI.PANEL_LOW, 0.95), UI.TRIM, 0.0, UI.LIFT, Color(0, 0, 0, 0), 0, 8))
	hud.add_child(_panel)
	hud._windows.obstacles.append(_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	_panel.add_child(column)
	var band := PanelContainer.new()
	band.add_theme_stylebox_override("panel", UI.ministry_band("diplomacy"))
	column.add_child(band)
	_title = _text(band, "Diplomacy ▾", 18, UI.BRIGHT)
	_title.add_theme_font_override("font", UI.serif())
	band.mouse_filter = Control.MOUSE_FILTER_STOP
	band.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	band.tooltip_text = "Click to open or fold (G)"
	band.gui_input.connect(func(event):
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT: fold(not folded))
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(_scroll)
	var body := MarginContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows = body
	for side in ["left", "right", "top", "bottom"]:
		body.add_theme_constant_override("margin_" + side, 8)
	_scroll.add_child(body)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 8)
	body.add_child(rows)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 2)
	rows.add_child(_list)
	_card = VBoxContainer.new()
	_card.add_theme_constant_override("separation", 5)
	rows.add_child(_card)

func _text(parent: Node, text: String, size := 13, colour := UI.TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", UI.px(size))
	l.add_theme_color_override("font_color", colour)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

func standing(id: int) -> String:
	var d: Node = world.diplomacy
	if id == 0: return "You"
	if d.defeated(id): return "Fallen"
	if d.at_war(0, id): return "At war"
	if d.allied(0, id): return "Ally"
	if d.nap[0][id]: return "Pact"
	if d.pact[0][id]: return "Trade"
	return "Peace"

func standing_colour(id: int) -> Color:
	return {"You": UI.GOLD, "At war": WAR, "Ally": ALLY, "Trade": TRADE, "Pact": Color("9fd0e8"), "Fallen": Color("71807d")}.get(standing(id), UI.MUTED)

func pick_nation(id: int, stay := false) -> void:
	picked = -1 if id == picked and not stay else id
	_said = ""
	again()
	if picked >= 0 and not stay: folded = false
	_sync_panel()
	queue_redraw()

func land_share(id: int) -> float:
	var t: Node = world.territory
	if t == null: return 0.0
	var held := 0
	for n in nations:
		if n.id == id: held = n.cells
	return 100.0 * held / maxf(float(t.land_cells()), 1.0)

func _sync_panel() -> void:
	var hud: Node = world.hud
	var covered: bool = (hud._win != null and hud._win.visible) or (hud._cabinet != null and hud._cabinet.visible) or (hud._rs != null and hud._rs.visible)
	_panel.visible = is_world() and not covered and not hud.clear_view
	if not _panel.visible:
		return
	_fit_panel()
	var d: Node = world.diplomacy
	var signature := card_signature(picked) + str(size.y, folded)
	# (not under a held mouse button: a rebuilt button would lose the click)
	if signature == _signature or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		return
	_signature = signature
	var shown := [_list, _card]
	_list = Live.page(_list)
	_card = Live.page(_card)
	for id in range(d.n):
		# With a card open only that nation, the wars and the allies stay listed: the dossier needs the room.
		if picked >= 0 and id != picked and not standing(id) in (["You", "At war", "Ally"] if d.n > 6 or picked == 0 else ["At war", "Ally"]):
			continue
		nation_row(id, _list)
	if picked >= 0: nation_card(picked, _card)
	Live.turn(shown[0], _list)
	Live.turn(shown[1], _card)
	_list = shown[0]
	_card = shown[1]
	_fit_panel()

## As tall as its rows, but never over the card of the units selected below it: then it scrolls.
func _fit_panel() -> void:
	_title.text = "Diplomacy " + ("▸" if folded else "▾")
	_scroll.visible = not folded
	var floor_y := get_viewport_rect().size.y - UI.FOOT - 10.0   # (the switch and the minimap below)
	_scroll.custom_minimum_size.y = clampf(_rows.get_combined_minimum_size().y, 60.0, maxf(60.0, floor_y - _panel.position.y - 48.0))
	_panel.reset_size()
	_panel.size.x = PANEL_W
	_panel.position.x = get_viewport_rect().size.x - _panel.size.x - 12.0   # the right side: the government desk stands on the left

func nation_row(id: int, into: Node, chosen := -2) -> void:
	var b := Button.new()
	b.name = "Nation%d" % id
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 26)
	b.tooltip_text = "Click for %s; the name on the map does the same" % world.map.nations[id].name
	b.theme_type_variation = "RowButton"
	b.toggle_mode = true
	b.button_pressed = id == (picked if chosen == -2 else chosen)
	b.pressed.connect(func(): pick_nation(id, chosen != -2))
	into.add_child(b)
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 6
	row.offset_right = -6
	row.add_theme_constant_override("separation", 7)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(row)
	var flag := ColorRect.new()
	flag.color = colour_of(id)
	flag.custom_minimum_size = Vector2(6, 16)
	flag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	flag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(flag)
	var picture := TextureRect.new()
	picture.texture = flag_of(id)
	picture.custom_minimum_size = Vector2(24, 16)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(picture)
	var name_label := _text(row, str(world.map.nations[id].name), 13, UI.BRIGHT)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_text(row, "%.0f%%" % land_share(id), 12, UI.MUTED).tooltip_text = "Share of the world's land"
	var word := _text(row, standing(id) if id == 0 or standing(id) == "Fallen" else "%s %+d" % [standing(id), roundi(world.diplomacy.rel(0, id))], 12, standing_colour(id))
	word.custom_minimum_size.x = 78
	word.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

## Your fighting land forces that could march now: those selected, else every one standing idle.
func sendable() -> Array:
	var able: Array = world.units.filter(func(u): return u.owner == 0 and not u.dead and u.dmg > 0.0 and u.key != "worker" \
		and not u.get("naval", false) and not u.get("fly", false) and not u.get("stowed", false) and u.get("garrisoned_in") == null)
	var chosen: Array = able.filter(func(u): return u.selected)
	return chosen if not chosen.is_empty() else able.filter(func(u): return u.get("target") == null and u.get("enemy") == null)

func march_on(id: int) -> void:
	var hq = capital(id)
	var army := sendable()
	if hq == null or army.is_empty():
		return
	var at: Vector3 = hq.root.position
	world.passage.check_order(army, at, func():
		world.order_move(army, at, true)
		world.towns.orders.mark(army, hq))

## One nation, in the panel of the world level and in the Diplomacy window alike: who leads it, how it stands with you and with
## the others, and everything you can do about it. There is no second card of a nation anywhere.
func nation_card(id: int, into: VBoxContainer) -> void:
	var d: Node = world.diplomacy
	var hud: Node = world.hud
	into.add_child(HSeparator.new())
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	into.add_child(top)
	top.add_child(hud._panels_ready()._portrait(id, 64))
	var who := VBoxContainer.new()
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.add_theme_constant_override("separation", 2)
	top.add_child(who)
	var head := _text(who, str(world.map.nations[id].name), 18, UI.BRIGHT)
	head.add_theme_font_override("font", UI.serif())
	_text(who, d.contacts.leader(id), 13, UI.MUTED)
	if id > 0:
		var client: bool = world.espionage.puppets.has(id)   # a puppet ruler (regime_change.gd)
		var patron: int = int(world.espionage.puppets[id].get("patron", 0)) if client else 0
		_text(who, standing(id) if not client else ("Your client state" if patron == 0 else "Client of %s" % d.name_of(patron)), 13, standing_colour(id) if not client else TRADE)
	if id > 0 and d.defeated(id): return
	if id > 0:
		var score: float = d.rel(0, id)
		hud._meter(into, score + 100.0, 200.0, Color("c0564a").lerp(Color("8a9396"), clampf((score + 100.0) / 100.0, 0.0, 1.0)) if score < 0.0 else Color("8a9396").lerp(Color("5fae63"), clampf(score / 100.0, 0.0, 1.0)), "%+d  ·  %s" % [int(score), hud._relation_word(score)])
	var wars := PackedStringArray()
	var friends := PackedStringArray()
	for other in range(d.n):
		if other == id or d.defeated(other): continue
		if d.at_war(id, other): wars.append("you" if other == 0 else d.name_of(other))
		elif d.allied(id, other): friends.append("you" if other == 0 else d.name_of(other))
	if not wars.is_empty(): _wrap(into, "At war with: " + ", ".join(wars), WAR)
	if not friends.is_empty(): _wrap(into, "Allied with: " + ", ".join(friends), ALLY)
	if id > 0 and world.disputes != null and world.disputes.enabled():
		var Doctrine := preload("res://scripts/national_doctrine.gd")
		for line in [["Abroad", Doctrine.of(world, id)], ["At home", Doctrine.home(world, id)]]:
			var policy := _text(into, "%s: %s" % [line[0], line[1].name], 13, UI.CREAM)
			policy.tooltip_text = line[1].words
			policy.mouse_filter = Control.MOUSE_FILTER_PASS
		if world.defcon != null and world.defcon.nuclear(id): _wrap(into, "The bomb: %s" % Doctrine.NUCLEAR_WORDS[int(world.politics.state[id].laws.nuclear)], UI.MUTED)
		if not d.at_war(0, id):
			var heat: float = world.disputes.heat(0, id)
			if heat >= 1.0: _wrap(into, world.disputes.state_text(id), WAR if heat >= world.disputes.TENSE else UI.GOLD)
	if id > 0 and world.operations != null:
		for o in [world.operations.of(0, id), world.operations.of(id, 0)]:
			if not o.is_empty(): _wrap(into, world.operations.line(o), UI.GOLD if int(o.by) == 0 else WAR)
	for fx in preload("res://scripts/faction_powers.gd").effects_on(world, id):   # sanctions and other measures in force against it
		_wrap(into, ("You: " if int(fx[1]) == 0 else "") + str(fx[0]), UI.BAD)
	var published: Array = world.stats.crises(id) if world.stats != null and world.get("crisis") != null else []   # (as published: a release late)
	if not published.is_empty(): _wrap(into, "In crisis: " + ", ".join(PackedStringArray(published.map(func(k): return str(world.crisis.KINDS[k].title)))), Color(0.95, 0.72, 0.4))
	var pages = hud.zoom_ui.state if hud.zoom_ui != null and hud.zoom_ui.made() else null
	if id > 0 and pages != null and world.politics.enabled:
		pages.tabs(into, id)   # talk, demands or peace terms, pressure, forces (zoom_world.gd)
		if pages.file != "talk":
			pages.dossier(into, id)
			if _said != "": _wrap(into, _said, UI.GOLD)
			return
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 5)
	grid.add_theme_constant_override("v_separation", 5)
	into.add_child(grid)
	if id > 0:
		var war: bool = d.at_war(0, id)
		_action(grid, "Open talks", func(): hud.open_diplomatic_contact(id), "", ALLY, "Every agreement is made there: peace, trade, non-aggression, alliance, passage for your troops, help")
		if not war and world.disputes != null and world.disputes.heat(0, id) >= 1.0:   # a quarrel comes first
			_action(grid, "Settle it (%d%%)" % roundi(world.disputes.talks_chance(id) * 100.0), func(): _say(world.disputes.talks(id)), world.disputes.talks_blocked(id), ALLY)
			_action(grid, "Give way $%d" % int(world.disputes.CONCESSION), func(): _say(world.disputes.concede(id)), "" if float(world.economy.res.get("money", 0.0)) >= world.disputes.CONCESSION else "Not enough money")
		if not war and world.aid != null and world.aid.enabled(): _action(grid, "Aid", func(): hud.open_works("aid"), "", UI.TEXT, "Money, weapons or rebuilding for this nation: Budget (N)")
		if hud.openings != null and hud.openings.open("intel"): _action(grid, "Spy on it", func(): hud.open_intel(id), "", UI.TEXT, "Sources, operations and evidence: Intelligence (I)")
		if not war and world.operations != null and world.operations.enabled():
			var ours: Dictionary = world.operations.of(0, id)
			if ours.is_empty(): _action(grid, "Operation…", func(): _say(hud._operation(id)), world.operations.blocked(0, id), UI.GOLD)
			else:
				_action(grid, "End operation", func(): _say(world.operations.stop(ours)), "", ALLY)
				_action(grid, "Go on 90 s", func(): _say(world.operations.extend(ours)), "" if int(ours.extended) < world.operations.EXTENSIONS else "Extended twice already", UI.GOLD)
		if not war: _action(grid, "Declare war", func(): _say(hud._declare(id)), "", WAR)
		if hud.zoom_ui != null and hud.zoom_ui.state != null and (pages == null or not world.politics.enabled): hud.zoom_ui.state._national_power(grid, id)
		if d.allied(0, id):
			for enemy in range(1, d.n):
				if d.at_war(0, enemy) and not d.at_war(id, enemy): _action(grid, "Call to war on %s" % d.name_of(enemy), func(): _say(str(d.request_joint_war(id, enemy))), "", WAR)
		var force := sendable().size()
		_action(grid, "March on capital (%d)" % force, func(): march_on(id), "" if force > 0 else "No land forces are free: select some or wait until they stand idle", WAR if war else UI.TEXT)
		if hud.openings != null and hud.openings.open("missile") and capital(id) != null:
			_action(grid, "Missile strike", func(): hud.open_strike(capital(id)), "", WAR if war else UI.TEXT)
	_action(grid, "Go there", func(): _visit(id))
	if _said != "": _wrap(into, _said, UI.GOLD)
	preload("res://scripts/nation_profile_view.gd").append_to(into, str(world.map.nations[id].get("id", "")), func(): if hud.side_mode == "diplomacy": hud._fit_window(hud._win_scroll.scroll_vertical))

func _wrap(parent: Node, text: String, colour: Color) -> void:
	_text(parent, text, 13, colour).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

## What a card says now: when this changes it is written again.
func card_signature(id: int) -> String:
	var hud: Node = world.hud
	var desk = hud.zoom_ui.state if hud.zoom_ui != null and hud.zoom_ui.made() else null
	var out: String = (desk.dossier_signature(id) if desk != null else "") + str([id, _said, sendable().size() if id > 0 else 0]) + (str(world.operations.list.filter(func(o): return id in [int(o.by), int(o.on)]).map(func(o): return [o.id, roundi(float(o.done) * 20.0), ceili(world.operations.left(o) / 5.0), roundi(float(o.over))]), world.operations.blocked(0, id) != "") if world.operations != null and id > 0 else "")
	if id > 0 and world.disputes != null: out += "%s %s" % [world.disputes.state_text(id), world.disputes.talks_blocked(id).left(12)]
	if id >= 0: out += str(preload("res://scripts/faction_powers.gd").effects_on(world, id).map(func(fx): return str(fx[0]).get_slice(" in ", 0)))
	for i in range(world.diplomacy.n): out += "|%s %d %.0f" % [standing(i), roundi(world.diplomacy.rel(0, i)) if i > 0 else 0, land_share(i)]
	return out

## The card is written again at once, wherever it stands.
func again() -> void:
	_signature = ""
	_tick = 0.0
	if world.hud.side_mode == "diplomacy": world.hud.refresh_side()

func _visit(id: int) -> void:
	var hq = capital(id)
	if hq != null: dive(hq.root.position)

func _say(message: String) -> void:
	_said = message
	if message != "": world.hud.notice(message)

func _action(parent: Node, text: String, action: Callable, reason := "", colour := UI.TEXT, tip := "") -> void:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(146, 30)
	b.add_theme_font_override("font", UI.serif())
	b.add_theme_font_size_override("font_size", 15)
	b.add_theme_color_override("font_color", colour)
	b.disabled = reason != ""
	b.tooltip_text = tip if reason == "" else reason
	b.pressed.connect(func():
		action.call()
		again())
	parent.add_child(b)

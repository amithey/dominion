extends Control
## Over the battlefield, under the panels: a ring on the ground round each selected unit of yours that shoots far (a
## howitzer, a rocket launcher, an air-defence battery, and for a carrier the reach of its air wing); over your transports, who is aboard ("6 ABOARD", a figure
## for each soldier: a load is never invisible); over the player's own units that
## stand idle for want of supplies, why: "NO FUEL", "NO AMMUNITION"
## (war_costs.gd sets unit.operating_shortage); over any unit in sight, its
## rank in gold chevrons (veterancy.gd) and a star for the commander of a battle group aboard
## (generals.gd). Health bars are health_overlay.gd's.

const FAR := 420.0            # beyond this camera distance no marker is drawn

var world: Node
var _elapsed := 0.0
var force_building_labels := false
var _last_alt := false
var _badge_styles: Dictionary = {}
var _widths: Dictionary = {}   # "size:text" -> pixel width (measuring text is slow; the labels repeat)
const ROLE_INDEX := {"W": 0, "SEA": 1, "AIR": 2, "ART": 3, "AA": 4, "ARM": 5, "INF": 6}

func text_width(font: Font, text: String, size: int) -> float:
	var key := "%d:%s" % [size, text]
	if not _widths.has(key):
		if _widths.size() > 400: _widths.clear()
		_widths[key] = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	return float(_widths[key])

func badge_style(selected: bool) -> StyleBoxFlat:
	if not _badge_styles.has(selected):
		_badge_styles[selected] = preload("res://scripts/ui_theme.gd").box(Color("2b3130"), Color("f0d690") if selected else Color("505c5a"), 1, 4, 0.0, 2)
	return _badge_styles[selected]

func setup(world_node: Node) -> void:
	world = world_node
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _process(delta: float) -> void:
	var alt_now: bool = force_building_labels or Input.is_key_pressed(KEY_ALT)
	if alt_now != _last_alt:
		_last_alt = alt_now
		queue_redraw()
	_elapsed += delta / maxf(Engine.time_scale, 0.001)
	if _elapsed >= 0.1 and world != null and world.camera != null:
		_elapsed = 0.0
		queue_redraw()

## Readable roles at strategy distance; shape and lettering supplement owner colour.
static func role_of(u: Dictionary) -> String:
	var key := str(u.get("key", ""))
	if key == "worker": return "W"
	if u.get("naval", false): return "SEA"
	if u.get("fly", false): return "AIR"
	if key in ["artillery", "mlrs", "himars", "tos1a", "k9", "heavyRocket", "mortarTeam", "towedHowitzer", "wheeledHowitzer"]: return "ART"
	if key in ["aaVehicle", "samLauncher", "manpads", "laserAD", "irisT", "abmLauncher", "saudiThaad", "hpmVehicle", "shortRangeSAM"]: return "AA"
	return "ARM" if u.get("vehicle", false) else "INF"

func role_markers() -> Array:
	var result := []
	if world == null or world.camera == null: return result
	var cam: Camera3D = world.camera
	var occupied := {}
	# Selected units win a crowded cell. Different roles/owners keep separate badges.
	for selected in [true, false]:
		for u in world.units:
			if bool(u.get("selected", false)) != selected or u.dead or u.get("stowed", false) or not u.node.visible: continue
			if world.get("fog") != null and not world.fog.shows(u): continue
			if u.has("division") and int(u.owner) == 0 and world.hud.zoom_ui.level == 1: continue   # (its division's plate stands for it)
			var at: Vector3 = u.node.get_global_transform_interpolated().origin + Vector3.UP * 3.5
			var distance := cam.global_position.distance_to(at)
			if distance > FAR or distance < 85.0 or cam.is_position_behind(at): continue
			var p := cam.unproject_position(at) + Vector2(0, -20)
			if not get_viewport_rect().has_point(p): continue
			var role := role_of(u)
			var cell: int = ((floori(p.x / 36.0) + 512) << 24) | ((floori(p.y / 26.0) + 512) << 14) | (int(u.owner) << 6) | int(ROLE_INDEX.get(role, 7))
			if occupied.has(cell):
				result[occupied[cell]].count += 1
				continue
			occupied[cell] = result.size()
			result.append({"at": p, "role": role, "owner": int(u.owner), "selected": selected, "count": 1})
	return result

var _lines: Dictionary = {}   # "size:text" -> a shaped TextLine (draw_string shapes its text on every call)

func _draw_label(font: Font, text: String, size: int, baseline: Vector2, colour: Color) -> void:
	var key := "%d:%s" % [size, text]
	if not _lines.has(key):
		if _lines.size() > 400: _lines.clear()
		var line := TextLine.new()
		line.add_string(text, font, size)
		_lines[key] = line
	var line: TextLine = _lines[key]
	line.draw(get_canvas_item(), baseline - Vector2(0, line.get_line_ascent()), colour)

## Badges that would overlap are stacked upward. Placed boxes are filed by
## screen cell, so a badge is tested only against its neighbours (testing every
## placed box made eighty badges cost ten times as much).
func _roles(font: Font, grid: Dictionary) -> void:
	var colours: Dictionary = {}
	for mark in role_markers():
		var text: String = mark.role + (" ×%d" % mark.count if mark.count > 1 else "")
		var width := text_width(font, text, 12) + 10
		var box := Rect2(mark.at - Vector2(width * 0.5, 9), Vector2(width, 18))
		for attempt in range(8):
			var clash := false
			var probe := box.grow(2)
			for cx in range(floori(probe.position.x / 48.0), floori(probe.end.x / 48.0) + 1):
				for cy in range(floori(probe.position.y / 24.0), floori(probe.end.y / 24.0) + 1):
					var here: Array = grid.get((cx + 64) * 4096 + cy + 64, [])
					for other in here:
						if other.grow(2).intersects(box):
							clash = true
							break
					if clash: break
				if clash: break
			if not clash: break
			box.position.y -= 21.0
		for cx in range(floori(box.position.x / 48.0), floori(box.end.x / 48.0) + 1):
			for cy in range(floori(box.position.y / 24.0), floori(box.end.y / 24.0) + 1):
				var k: int = (cx + 64) * 4096 + cy + 64
				if not grid.has(k): grid[k] = []
				grid[k].append(box)
		# (two plain rectangles: a rounded, bordered style box is tessellated on every
		# call and cost more than all the rest of the badge)
		var style := badge_style(mark.selected)
		draw_rect(box, style.border_color)
		draw_rect(box.grow(-1.0), style.bg_color)
		if not colours.has(mark.owner): colours[mark.owner] = Color(world.map.nations[mark.owner].color)
		draw_rect(Rect2(box.position, Vector2(3, 18)), colours[mark.owner])
		_draw_label(font, text, 12, box.position + Vector2(6, 13), Color("f5ecd8"))

static func shortage_text(reason: String) -> String:
	return {"fuel": "NO FUEL", "aviation fuel": "NO AVIATION FUEL", "ammunition budget": "NO AMMUNITION", "track": "TRACK BROKEN", "wheel": "WHEEL BROKEN"}.get(reason, reason.to_upper())

## A full district pad appears as soon as it is ordered. Explain what is
## still being built without requiring the player to select every site.
func construction_markers() -> Array:
	var out := []
	if world == null or world.camera == null: return out
	for b in world.buildings:
		if b.dead or b.built or b.owner != 0 or not b.root.is_visible_in_tree(): continue
		if world.get("fog") != null and not world.fog.shows(b): continue
		var at: Vector3 = b.root.position + Vector3.UP * 7.0
		if world.camera.is_position_behind(at) or world.camera.global_position.distance_to(at) > FAR: continue
		var screen: Vector2 = world.camera.unproject_position(at)
		if not get_viewport_rect().has_point(screen): continue
		var status := "BUILDING"
		if preload("res://scripts/great_works.gd").is_work(str(b.get("key", ""))):
			var r: Dictionary = world.works.book(0, b.key)
			status = "STOPPED" if r.get("hold", false) else ("WAITING FOR MONEY" if r.get("waiting", false) else "CONTRACTORS")
		elif int(b.get("builders", 0)) == 0 and not b.def.get("water", false):
			var assigned: bool = world.units.any(func(u): return not u.dead and is_same(u.get("build_site"), b))
			status = "WORKER EN ROUTE" if assigned else "NEEDS WORKER"
		out.append({"at":screen, "status":status, "progress":clampf(float(b.progress), 0.0, 1.0)})
	return out

func _construction(font: Font) -> void:
	for mark in construction_markers():
		var text := "%s · %d%%" % [mark.status, mini(99, floori(mark.progress * 100.0))]
		var width := text_width(font, text, 13) + 16.0
		var box := Rect2(mark.at - Vector2(width * 0.5, 20), Vector2(width, 24))
		var accent := Color("e89a78") if mark.status in ["NEEDS WORKER", "WAITING FOR MONEY", "STOPPED"] else Color("e8c66a")
		draw_rect(box.grow(1), Color("151818"))
		draw_rect(box, Color("242928"))
		draw_string(font, box.position + Vector2(8, 15), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, accent)
		draw_rect(Rect2(box.position + Vector2(0, 21), Vector2(width, 3)), Color("353d3c"))
		draw_rect(Rect2(box.position + Vector2(0, 21), Vector2(width * mark.progress, 3)), accent)

const RING_FROM := 36.0       # a unit whose weapon reaches this far (metres) shows its range when selected
const RING_MAX := 6           # at most this many rings at once

## The ground ring of one unit: `radius` metres round its position, as a polyline on the screen.
func _ring(u: Dictionary, radius: float, colour: Color, cam: Camera3D, view: Rect2) -> void:
	var centre: Vector3 = u.node.get_global_transform_interpolated().origin
	var points := PackedVector2Array()
	var steps := 72
	for i in range(steps + 1):
		var a := TAU * float(i) / float(steps)
		var p := Vector3(centre.x + cos(a) * radius, float(world.map.seaLevel) if u.get("naval", false) else world.height_at(centre.x + cos(a) * radius, centre.z + sin(a) * radius) + 0.3, centre.z + sin(a) * radius)
		if cam.is_position_behind(p):
			if points.size() > 1: draw_polyline(points, colour, 2.0, true)
			points = PackedVector2Array()
			continue
		points.append(cam.unproject_position(p))
	if points.size() > 1:
		draw_polyline(points, colour, 2.0, true)

func _rings(cam: Camera3D, view: Rect2) -> void:
	var drawn := 0
	for u in world.units:
		if drawn >= RING_MAX:
			return
		if u.dead or not bool(u.get("selected", false)) or int(u.owner) != 0 or u.get("stowed", false):
			continue
		if u.key == "carrier":
			_ring(u, preload("res://scripts/war_tools.gd").strike_reach(world, u), Color(0.45, 0.85, 1.0, 0.75), cam, view)   # the air wing's reach
			drawn += 1
		elif float(u.dmg) > 0.0 and float(u.range) >= RING_FROM and not u.get("fly", false):
			_ring(u, float(u.range), Color(0.95, 0.8, 0.4, 0.6), cam, view)
			drawn += 1

func _draw() -> void:
	if world == null or world.camera == null:
		return
	var cam: Camera3D = world.camera
	var view := get_viewport_rect()
	var font := ThemeDB.fallback_font
	var fog = world.get("fog")
	_rings(cam, view)
	var badge_grid: Dictionary = {}
	_roles(font, badge_grid)
	_garrisons(cam, view, font, badge_grid)
	if force_building_labels or Input.is_key_pressed(KEY_ALT):
		_building_labels(cam, view, font, fog, badge_grid)
	_construction(font)
	for u in world.units:
		# (cheap tests first: most units have neither rank nor shortage)
		var ranked: bool = int(u.get("rank", 0)) > 0 or u.has("general")
		var short: bool = int(u.owner) == 0 and (str(u.get("operating_shortage", "")) != "" or u.has("track_left"))
		var load_shown: bool = int(u.owner) == 0 and u.has("cargo") and (not (u.cargo as Array).is_empty() or u.get("selected", false))
		if not (ranked or short or load_shown) or u.dead or u.get("stowed", false) or not u.node.visible:
			continue
		if load_shown:
			_cargo(u, cam, view, font)
		if ranked:
			_insignia(u, cam, view, font, fog)
		if not short:
			continue
		var top: Vector3 = u.node.get_global_transform_interpolated().origin + Vector3.UP * (3.4 if u.get("vehicle", false) else 2.6)
		if cam.is_position_behind(top) or cam.global_position.distance_to(top) > FAR:
			continue
		var p := cam.unproject_position(top)
		if not view.has_point(p):
			continue
		var text := shortage_text(str(u.get("operating_shortage", "")) if not u.has("track_left") else preload("res://scripts/field_command.gd").broken_name(u).trim_prefix("broken "))
		var width := text_width(font, text, 11)
		var box := Rect2(p + Vector2(-width * 0.5 - 4, -54), Vector2(width + 8, 14))   # above role and health
		draw_rect(box, Color(0.35, 0.06, 0.05, 0.85))
		draw_string(font, box.position + Vector2(4, 11), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("ffd9cf"))

## Who is aboard one of your transports, large and green over it: a figure per soldier (up to eight),
## then the count; "EMPTY" over a selected empty one with its places.
func _cargo(u: Dictionary, cam: Camera3D, view: Rect2, font: Font) -> void:
	var top: Vector3 = u.node.get_global_transform_interpolated().origin + Vector3.UP * 5.0
	if cam.is_position_behind(top) or cam.global_position.distance_to(top) > FAR:
		return
	var p := cam.unproject_position(top) + Vector2(0, -44)
	if not view.has_point(p):
		return
	var cargo: Array = u.cargo
	var Air := preload("res://scripts/airlift.gd")
	var people := 0
	var vehicles := 0
	for c in cargo:
		if bool(world.unit_defs.get(str(c.key), {}).get("vehicle", false)) or int(c.get("places", 1)) > 1:
			vehicles += 1
		else:
			people += 1
	var text := "EMPTY · %d places" % Air.room(u) if cargo.is_empty() else ("%d ABOARD" % cargo.size() + (" · %d vehicle%s" % [vehicles, "" if vehicles == 1 else "s"] if vehicles > 0 else ""))
	var figures := mini(people, 8)
	var width := text_width(font, text, 14) + 14.0 + figures * 9.0 + (4.0 if figures > 0 else 0.0)
	var box := Rect2(p - Vector2(width * 0.5, 12), Vector2(width, 24))
	var green := Color("3f9d5a") if not cargo.is_empty() else Color("637a7d")
	draw_rect(box.grow(1), Color("151818"))
	draw_rect(box, Color(green, 0.92))
	var x := box.position.x + 8.0
	for i in range(figures):
		draw_circle(Vector2(x + 3.0, box.position.y + 7.0), 2.6, Color("f5ecd8"))
		draw_rect(Rect2(x + 0.5, box.position.y + 10.5, 5.0, 8.0), Color("f5ecd8"))
		x += 9.0
	if figures > 0:
		x += 4.0
	draw_string(font, Vector2(x, box.position.y + 17), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("ffffff"))

## Gold chevrons for a unit's rank, beside its health bar; a star and a name
## for the commander of a battle group aboard.
func _insignia(u: Dictionary, cam: Camera3D, view: Rect2, font: Font, fog) -> void:
	if fog != null and not fog.shows(u):
		return
	var top: Vector3 = u.node.get_global_transform_interpolated().origin + Vector3.UP * (3.4 if u.get("vehicle", false) else 2.6)
	if cam.is_position_behind(top) or cam.global_position.distance_to(top) > FAR * 0.6:
		return
	var p := cam.unproject_position(top)
	if not view.has_point(p):
		return
	var gold := Color("e8c66a")
	var r: int = int(u.get("rank", 0))
	for i in range(r):
		var y := p.y - 14.0 - i * 4.0
		var x := p.x + 27.0   # just right of the 40-pixel health bar
		draw_polyline(PackedVector2Array([Vector2(x - 5, y - 3), Vector2(x, y), Vector2(x + 5, y - 3)]), gold, 2.0)
	if u.has("general") and world.get("generals") != null and world.generals != null:
		var g = world.generals.general_of(u)
		if g != null:
			var star := PackedVector2Array()
			for k in range(10):
				var rad := 6.0 if k % 2 == 0 else 2.6
				var a := -PI / 2.0 + k * PI / 5.0
				star.append(p + Vector2(-33, -10) + Vector2(cos(a), sin(a)) * rad)
			draw_colored_polygon(star, gold)
			if int(u.owner) == 0:
				draw_string_outline(font, p + Vector2(-26, -24), g.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, 4, Color(0.05, 0.07, 0.07, 0.9))
				draw_string(font, p + Vector2(-26, -24), g.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, gold)

func _garrisons(cam: Camera3D, view: Rect2, font: Font, grid: Dictionary) -> void:
	for b in world.buildings:
		if b.dead or not b.built or int(b.owner) != 0:
			continue
		var gar: Array = b.get("garrison", [])
		if gar.is_empty():
			continue
		var top: Vector3 = b.root.position + Vector3.UP * 8.2
		if cam.is_position_behind(top) or cam.global_position.distance_to(top) > FAR:
			continue
		var p := cam.unproject_position(top)
		if not view.has_point(p):
			continue
		var text := "GARRISON ×%d" % gar.size()
		var width := text_width(font, text, 11) + 12.0
		var box := Rect2(p - Vector2(width * 0.5, 22.0), Vector2(width, 18.0))
		for cx in range(floori(box.position.x / 48.0), floori(box.end.x / 48.0) + 1):
			for cy in range(floori(box.position.y / 24.0), floori(box.end.y / 24.0) + 1):
				var k: int = (cx + 64) * 4096 + cy + 64
				if not grid.has(k): grid[k] = []
				grid[k].append(box)
		draw_rect(box.grow(1.0), Color("151818"))
		draw_rect(box, Color(0.20, 0.45, 0.34, 0.92))
		_draw_label(font, text, 11, box.position + Vector2(6.0, 13.0), Color("f5ecd8"))

static func _building_accent(key: String, def: Dictionary) -> Color:
	if key in ["hq", "cityCenter", "villageCenter"] or def.get("settlement") != null:
		return Color("f0c860")
	if key in ["fireStation", "hospital", "policeStation"]:
		return Color("e85242")
	if key in ["farm", "fishingWharf", "foodDepot", "cottage", "residential", "apartments", "luxuryVillas", "workerHouse", "housing", "park", "stadium"]:
		return Color("68c466")
	if key in ["powerPlant", "nuclearReactor", "oilRefinery", "solarFarm", "warehouse", "extractor", "mountainMine", "waterTreatment", "port", "railwayStation", "offshoreRig"]:
		return Color("e29c45")
	if def.get("cat", "") == "military" or key in ["barracks", "tankFactory", "airfield", "helipad", "forwardBase", "samSite", "bunker", "missileSilo", "ammoDepot", "commandCenter", "shipyard", "fusionCell", "strategicComplex"]:
		return Color("b8c668")
	return Color("64b8e8")

## Compact colour-coded district inspection labels shown only while holding Alt.
func _building_labels(cam: Camera3D, view: Rect2, font: Font, fog, grid: Dictionary) -> void:
	var items: Array = []
	for b in world.buildings:
		if b.dead or not b.built or b.root == null or not b.root.is_visible_in_tree():
			continue
		if fog != null and not fog.shows(b):
			continue
		var top: Vector3 = b.root.position + Vector3.UP * 8.5
		var dist := cam.global_position.distance_to(top)
		if cam.is_position_behind(top) or dist > FAR * 1.15:
			continue
		var p := cam.unproject_position(top)
		if not view.has_point(p):
			continue
		items.append({"b": b, "p": p, "dist": dist})
	items.sort_custom(func(a, b): return a.dist < b.dist)
	for item in items:
		var b: Dictionary = item.b
		var label := str(b.def.get("name", b.key))
		if float(b.get("fire", 0.0)) > 0.01:
			label += " [FIRE]"
		var width := text_width(font, label, 11) + 13.0
		var box := Rect2((item.p as Vector2) - Vector2(width * 0.5, 9.0), Vector2(width, 18.0))
		for attempt in range(8):
			var clash := false
			var probe := box.grow(2.0)
			for cx in range(floori(probe.position.x / 48.0), floori(probe.end.x / 48.0) + 1):
				for cy in range(floori(probe.position.y / 24.0), floori(probe.end.y / 24.0) + 1):
					for other in grid.get((cx + 64) * 4096 + cy + 64, []):
						if (other as Rect2).grow(2.0).intersects(box):
							clash = true
							break
					if clash: break
				if clash: break
			if not clash: break
			box.position.y -= 21.0
		for cx in range(floori(box.position.x / 48.0), floori(box.end.x / 48.0) + 1):
			for cy in range(floori(box.position.y / 24.0), floori(box.end.y / 24.0) + 1):
				var k: int = (cx + 64) * 4096 + cy + 64
				if not grid.has(k): grid[k] = []
				grid[k].append(box)
		var accent := _building_accent(str(b.key), b.def)
		draw_rect(box, Color(accent, 0.72))
		draw_rect(box.grow(-1.0), Color(0.06, 0.12, 0.14, 0.88))
		draw_rect(Rect2(box.position, Vector2(3.0, box.size.y)), accent)
		_draw_label(font, label, 11, box.position + Vector2(7.0, 13.0), Color("f4efe2"))

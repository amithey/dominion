extends PanelContainer
## The strip at the top of the field while strategic weapons are in play (nuclear_ops.gd). One line for each of:
##   aiming     whether the armed missile gets there, what it will do where the mouse points, how many to send, and for a
##              nuclear one the choice of an air or a ground burst
##   waiting    a strike whose missile is still on its way to the launcher (strikes.gd), with the button that calls it off
##   placing    what a silo, a battery or an airfield would reach from where the mouse holds it (site_reach.gd)
##   counting   a missile of yours whose crew is counting down, with the button that calls it off
##   incoming   a nuclear or special missile on its way to something of yours: whose, onto what, how long
## It also draws them on the ground: how far the fireball, the blast and the heat reach, where the fallout will drift,
## and where an incoming warhead will come down. Hidden when there is nothing to say.

const UI := preload("res://scripts/ui_theme.gd")
const Modern := preload("res://scripts/modern_warfare.gd")
const Site := preload("res://scripts/site_reach.gd")
const WIDTH := 560.0
const FIRE := Color(1.0, 0.36, 0.2, 0.95)
const BLAST := Color(1.0, 0.68, 0.24, 0.95)
const HEAT := Color(1.0, 0.86, 0.45, 0.6)
const ASH := Color(0.72, 0.8, 0.36, 0.5)
const SEGMENTS := 56

var hud: Node
var w: Node
var _rows: VBoxContainer
var _aim: HBoxContainer
var _aim_title: Label
var _aim_verdict: Label
var _aim_text: Label
var _place: Label
var _counts := {}             # how many -> its button
var salvo := 1                # how many leave at one click
var _mark := {}               # what the armed missile is pointed at: world.missile_mark
var _plan := {}               # and whether it gets there: strikes.plan
var _targets: Array = []      # the enemy buildings you see: [building, whether it is in reach]
var _air: Button
var _ground: Button
var _lines := {}              # "own:<id>" or "in:<id>" -> {row, label}
var _marks: MeshInstance3D
var _mesh := ImmediateMesh.new()
var _tick := 0.0
var _clock := 0.0
var _point = null             # where the mouse points on the ground

func setup(hud_node: Node) -> void:
	hud = hud_node
	w = hud.world
	name = "StrategicStrip"
	anchor_left = 0.5
	anchor_right = 0.5
	offset_left = -WIDTH * 0.5
	offset_right = WIDTH * 0.5
	offset_top = UI.TOP
	add_theme_stylebox_override("panel", UI.plate(Color(UI.PANEL_TOP, 0.94), Color(UI.PANEL_LOW, 0.94), UI.BAD, 8.0))
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 5)
	add_child(_rows)
	_aim = HBoxContainer.new()
	_aim.add_theme_constant_override("separation", 6)
	_rows.add_child(_aim)
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", 0)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_aim.add_child(words)
	_aim_title = hud._text("", 15, UI.CREAM, true)
	words.add_child(_aim_title)
	_aim_verdict = hud._text("", 15, UI.GOOD, true)
	words.add_child(_aim_verdict)
	_aim_text = hud._text("", 13, UI.TEXT)
	_aim_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_aim_text.custom_minimum_size.x = 330.0   # (at no width it would ask for a line per word)
	words.add_child(_aim_text)
	_air = _choice("Air burst", "Bursts high up: the blast reaches a quarter farther and little fallout comes down, but bunkers, silos and magazines take a third. B switches.", "air")
	_ground = _choice("Ground burst", "Bursts on the ground: a crater, hardened targets crushed, and the full fallout downwind. B switches.", "ground")
	for n in [1, 2, 4]:
		var b: Button = hud._button(_aim, "×%d" % n, func():
			salvo = n
			_refresh()
			return "")
		b.toggle_mode = true
		b.custom_minimum_size.x = 40.0
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.tooltip_text = "One click sends %s" % ("one" if n == 1 else "%d of them: more get past the defences" % n)
		_counts[n] = b
	_place = hud._text("", 14, UI.CREAM)
	_place.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_place.custom_minimum_size.x = 500.0
	_rows.add_child(_place)
	visible = false

func _choice(label: String, help: String, how: String) -> Button:
	var b: Button = hud._button(_aim, label, func():
		if w.wmd.ops.burst != how: w.wmd.ops.toggle_burst()
		_refresh()
		return "")
	b.tooltip_text = help
	b.toggle_mode = true
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return b

func _process(delta: float) -> void:
	if w == null or w.wmd == null or w.missiles == null or w.missiles.world == null:
		return
	_clock += delta
	_tick += delta
	if w.missile_aim != "" and get_viewport().gui_get_hovered_control() == null:
		_mark = w.missile_mark(get_viewport().get_mouse_position())
		_point = _mark.at
	elif w.missile_aim == "":
		_point = null
		_mark = {}
		_plan = {}
		_targets = []
		salvo = 1
	if _tick >= 0.15:
		_tick = 0.0
		_refresh()
	_draw_marks()

func _refresh() -> void:
	var ops = w.wmd.ops
	var key: String = w.missile_aim
	_aim.visible = key != ""
	if key != "":
		var pick: bool = ops.choosable(key)
		_air.visible = pick
		_ground.visible = pick
		_air.set_pressed_no_signal(ops.burst == "air")
		_ground.set_pressed_no_signal(ops.burst == "ground")
		var nuclear: bool = w.missiles.category(key) == "nuclear"
		if nuclear: salvo = 1
		for n in _counts:
			_counts[n].visible = not nuclear and w.missiles.strikes.stored(key) >= n and w.missiles.strikes.stored(key) > 1
			_counts[n].set_pressed_no_signal(salvo == n)
		_plan = w.missiles.strikes.plan(key, _point, w.missile_source)
		var on = _mark.get("building")
		_aim_title.text = "%s: %s" % [w.missiles.def_of(key).name, "click a target" if on == null else "%s of %s" % [on.def.name, w.diplomacy.name_of(int(on.owner)).get_slice(" · ", 0)]]
		_aim_verdict.visible = _point != null
		if _point != null:
			var said := verdict(key, _point, _plan)
			_aim_verdict.text = said[0]
			_aim_verdict.add_theme_color_override("font_color", said[1])
		_aim_text.text = forecast(key, _point) if _point != null else "Click a target on the map. Right click puts it away."
		_find_targets(key)
	_place.visible = w.placing != "" and w.ghost != null and Site.has(w.placing)
	if _place.visible: _place.text = Site.words(w, w.placing, w.ghost.position)
	var live := {}
	for o in w.missiles.strikes.orders:
		var id := "wait:%d" % int(o.id)
		live[id] = true
		var soon: int = w.missiles.strikes.eta(o)
		_line(id, "LOADING  ·  %s%s%s  ·  %s" % [w.missiles.def_of(o.key).name, " ×%d" % o.left if o.left > 1 else "", " for " + o.place if o.place != "" else "", "fires in about %d s" % soon if soon > 0 else "fires as soon as its launcher is ready"], UI.CREAM, "Call off", func():
			hud.notice(w.missiles.strikes.call_off(o))
			_refresh())
	for m in ops.counting():
		var id := "own:%d" % m.node.get_instance_id()
		live[id] = true
		_line(id, "LAUNCH IN %d s  ·  %s" % [ceili(-float(m.t)), w.missiles.def_of(m.type).name], UI.GOLD, "Call off", func(): hud.notice(ops.abort(m)))
	for m in ops.inbound():
		var id := "in:%d" % m.node.get_instance_id()
		live[id] = true
		_line(id, "INCOMING  ·  %s from %s  ·  %s  ·  %d s" % [w.missiles.def_of(m.type).name, w.diplomacy.name_of(int(m.owner)), _whose(m.to), ceili(ops.seconds_left(m))], UI.BAD, "Show", func(): hud.focus_position(m.to))
	for id in _lines.keys():
		if not live.has(id):
			_lines[id].row.queue_free()
			_lines.erase(id)
	visible = _aim.visible or _place.visible or not _lines.is_empty()
	if visible:
		size = Vector2(WIDTH, 0.0)   # (as tall as its lines)

func _line(id: String, text: String, colour: Color, label: String, action: Callable) -> void:
	if not _lines.has(id):
		var row := HBoxContainer.new()
		_rows.add_child(row)
		var words: Label = hud._text("", 15, colour, true)
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(words)
		hud._button(row, label, func():
			action.call()
			return "")
		_lines[id] = {"row": row, "label": words}
	_lines[id].label.text = text

func _whose(at: Vector3) -> String:
	var best := ""
	var near := 60.0
	for b in w.buildings:
		if b.dead or int(b.owner) != 0:
			continue
		var d := Vector2(b.root.position.x - at.x, b.root.position.z - at.z).length()
		if d < near:
			near = d
			best = "your " + str(b.def.name)
	return best if best != "" else "your troops"

## Whether it gets there, in one line, and the line's colour.
func verdict(key: String, at: Vector3, plan: Dictionary) -> Array:
	if int(plan.now) > 0:
		var secs := _flight(key, plan.from, at)
		return ["IN REACH  ·  %s" % ("the aircraft takes it there" if secs <= 0.0 else "lands in %d s" % roundi(secs)), UI.GOOD]
	if int(plan.later) > 0:
		return ["IN REACH  ·  loads first, leaves by itself in about %d s" % ceili(maxf(plan.wait, 1.0)), UI.GOLD]
	return ["TOO FAR FROM HERE" if plan.far else "CANNOT FIRE THERE", UI.BAD]

## Seconds in flight, the crew's count included; 0 for an aircraft, which carries it there first.
func _flight(key: String, from, at: Vector3) -> float:
	if from == null or from.get("fly", false): return 0.0
	var def: Dictionary = w.missiles.def_of(key)
	var far := Vector2(from.node.position.x - at.x, from.node.position.z - at.z).length()
	var time: float = clampf(far / float(def.speed) * 1.25, 4.5, 12.0) if def.get("arc", false) else far / float(def.speed) + 1.0
	return time + w.wmd.ops.count_for(key, from, false)

## The buildings of whoever you are fighting that you can see, and which of them it reaches: marked on the ground.
func _find_targets(key: String) -> void:
	_targets = []
	var ms: Node = w.missiles
	var from: Array = ([w.missile_source] if w.missile_source != null else ms.strikes._all(key)).filter(func(p): return not p.get("fly", false))
	for b in w.buildings:
		if b.dead or not w.hostile(0, int(b.owner)) or (w.fog != null and not w.fog.shows(b)): continue
		_targets.append([b, from.is_empty() or from.any(func(p): return ms.in_reach(key, p, b.node.position))])
		if _targets.size() >= 60: break

## What the armed missile would do at `at`, as far as you can see.
func forecast(key: String, at: Vector3) -> String:
	var ops = w.wmd.ops
	var ms: Node = w.missiles
	var how: String = ops.burst if ops.choosable(key) else "ground"
	var reach: float = ops.reach_of(key, how)
	var foes := [0, 0]
	var own := [0, 0]
	var others := {}
	for e in w.buildings + w.units:
		if e.dead or (w.fog != null and w.fog.enabled and int(e.owner) != 0 and not w.fog.shows_now(e)):
			continue
		if Vector2(e.node.position.x - at.x, e.node.position.z - at.z).length() > reach:
			continue
		var i := 0 if e.get("is_building", false) else 1
		if int(e.owner) == 0: own[i] += 1
		elif w.diplomacy.at_war(0, int(e.owner)): foes[i] += 1
		else: others[int(e.owner)] = true
	var out := PackedStringArray()
	out.append("Blast %d m" % roundi(reach))
	out.append("enemy: %d buildings, %d units" % foes)
	if own[0] + own[1] > 0:
		out.append("YOUR OWN: %d buildings, %d units" % own)
	for id in others:
		out.append("also hits %s" % w.diplomacy.name_of(id))
	var plan: Dictionary = _plan if not _plan.is_empty() and _point == at else ms.strikes.plan(key, at, w.missile_source)
	if int(plan.now) + int(plan.later) <= 0: return plan.why
	var from = plan.from
	if from != null and not from.get("fly", false):
		var far := Vector2(from.node.position.x - at.x, from.node.position.z - at.z).length()
		var km: float = ms.Data.missile_km(w, 0, key)
		out.append("%s away, it reaches %s" % [ms.Data.Scale.text(ms.Data.Scale.km(far)), "anywhere" if km >= ms.Data.INTERCONTINENTAL else ms.Data.Scale.text(km)])
	var stop := stopped(key, at)
	if stop > 0.0:
		out.append("air defences you see stop %d%%" % roundi(stop * 100.0))
	return "  ·  ".join(out)

## The chance that the air defences you can see round `at` stop missile `key`.
func stopped(key: String, at: Vector3) -> float:
	var through := 1.0
	var Data: GDScript = w.missiles.Data
	var m := {"type": key, "owner": 0, "path": Data.path_of(w, 0, key)}
	for d in Modern.defenders(w):
		if not w.hostile(int(d.owner), 0) or (w.fog != null and w.fog.enabled and not w.fog.shows_now(d.ent)):
			continue
		if Vector2(d.node.position.x - at.x, d.node.position.z - at.z).length() <= Data.defence_reach(w, int(d.owner), d.kind, Modern.class_of(m)):
			through *= 1.0 - Modern.intercept_chance(w, d.kind, m, int(d.owner))
	return 1.0 - through

# ---------------------------------------------------------------- on the ground

func _draw_marks() -> void:
	_mesh.clear_surfaces()
	if DisplayServer.get_name() == "headless" or not visible and w.selected_building == null:
		return
	if _marks == null:
		_marks = MeshInstance3D.new()
		_marks.mesh = _mesh
		_marks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.vertex_color_use_as_albedo = true
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.no_depth_test = true
		m.render_priority = 11
		_marks.material_override = m
		w.add_child(_marks)
	var ops = w.wmd.ops
	var pulse := 0.65 + 0.35 * sin(_clock * 6.0)
	var spots := []
	if w.missile_aim != "" and _point != null:
		spots.append([_point, w.missile_aim, ops.burst if ops.choosable(w.missile_aim) else "ground", 1.0])
	for m in ops.counting():
		spots.append([m.to, m.type, m.get("burst", "ground"), 0.6])
	for m in ops.inbound():
		spots.append([m.to, m.type, m.get("burst", "ground"), pulse])
	for o in w.missiles.strikes.orders:
		spots.append([o.target, o.key, "ground", 0.6])
	var site: Array = _sites()
	if spots.is_empty() and site.is_empty():
		return
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for s in spots:
		_spot(s[0], s[1], s[2], s[3])
	if w.missile_aim != "" and _point != null:
		_reaches(w.missile_aim, _point)
		var thick := clampf(w.cam_dist * 0.005, 0.35, 2.4)
		for t in _targets:
			if not t[0].dead: _ring(t[0].node.position, float(t[0].footprint) * 0.62 + thick, thick, Color(0.45, 0.95, 0.5, 0.95) if t[1] else Color(0.75, 0.75, 0.75, 0.45))
	for ring in site:
		_ring(ring[0], ring[1], clampf(w.cam_dist * 0.005, 0.35, 2.4), ring[2])
	_mesh.surface_end()

## The circles of the site you are placing, or of yours that is selected: [middle, metres, colour].
func _sites() -> Array:
	var key := ""
	var at := Vector3.ZERO
	if w.placing != "" and w.ghost != null:
		key = w.placing
		at = w.ghost.position
	elif w.missile_aim == "" and w.selected_building != null and not w.selected_building.dead and int(w.selected_building.owner) == 0:
		key = w.selected_building.key
		at = w.selected_building.root.position
	return Site.rings(w, key).filter(func(r): return is_finite(r.r)).map(func(r): return [at, float(r.r), r.colour]) if Site.has(key) else []

## How far the armed missile reaches from each launcher that has it ready, and the way from the nearest one to the target.
func _reaches(key: String, at: Vector3) -> void:
	var ms: Node = w.missiles
	var from: Array = ([w.missile_source] if w.missile_source != null else ms.strikes._all(key)).filter(func(p): return not p.get("fly", false))
	if from.is_empty():
		return
	from.sort_custom(func(a, b): return a.node.position.distance_squared_to(at) < b.node.position.distance_squared_to(at))
	var reach: float = ms.Data.reach(w, 0, key)
	var thick := clampf(w.cam_dist * 0.005, 0.35, 2.4)
	var tint := Color(0.4, 0.85, 1.0, 0.8) if ms.in_reach(key, from[0], at) else Color(1.0, 0.32, 0.25, 0.9)
	if is_finite(reach):
		for p in from.slice(0, 4):
			_ring(p.node.position, reach, thick, Color(tint, 0.75 if is_same(p, from[0]) else 0.3))
	var far: float = from[0].node.position.distance_to(at)
	for k in range(int(far / 9.0)):
		_bar(from[0].node.position.lerp(at, k * 9.0 / far), from[0].node.position.lerp(at, (k * 9.0 + 5.0) / far), thick, Color(tint, 0.6))

func _spot(at: Vector3, key: String, how: String, strength: float) -> void:
	var ops = w.wmd.ops
	var reach: float = ops.reach_of(key, how)
	var thick := clampf(w.cam_dist * 0.006, 0.35, 2.2)
	_ring(at, reach, thick, Color(BLAST, BLAST.a * strength))
	if w.missiles.category(key) == "nuclear" and float(w.missiles.def_of(key).get("dmg", 0.0)) > 0.0:
		_ring(at, reach * ops.FIREBALL, thick, Color(FIRE, FIRE.a * strength))
		_ring(at, reach * ops.HEAT, thick * 0.6, Color(HEAT, HEAT.a * strength))
		var ash: Array = w.wmd.FALLOUT.get(key, [])
		if not ash.is_empty():
			# The cloud drifts for two minutes (wmd.gd: update): from here to there.
			var drift: Vector3 = Vector3(w.wmd.wind.x, 0, w.wmd.wind.y) * 0.25 * 4.0 * minf(120.0, float(ash[1]) * (0.5 if how == "air" else 1.0))
			_drift(at, at + drift, float(w.missiles.def_of(key).radius) * float(ash[0]), Color(ASH, ASH.a * strength * (0.45 if how == "air" else 1.0)))
	for k in range(4):   # the cross at the point of aim
		var a := k * PI * 0.5
		var way := Vector3(cos(a), 0, sin(a))
		_bar(at + way * thick * 2.0, at + way * thick * 7.0, thick * 0.6, Color(FIRE, strength))

func _ring(at: Vector3, r: float, thick: float, c: Color) -> void:
	for i in range(SEGMENTS):
		var a := TAU * i / SEGMENTS
		var b := TAU * (i + 1) / SEGMENTS
		_bar(at + Vector3(cos(a), 0, sin(a)) * r, at + Vector3(cos(b), 0, sin(b)) * r, thick, c)

## The outline of a disc of radius `r` dragged from `a` to `b`, broken into dashes.
func _drift(a: Vector3, b: Vector3, r: float, c: Color) -> void:
	var way := Vector2(b.x - a.x, b.z - a.z)
	var turn := way.angle() if way.length() > 0.1 else 0.0
	var last := Vector3.INF
	for i in range(SEGMENTS + 1):
		var t := turn + PI * 0.5 + TAU * i / SEGMENTS
		var p: Vector3 = (a if i <= SEGMENTS / 2.0 else b) + Vector3(cos(t), 0, sin(t)) * r
		if last != Vector3.INF:
			var cuts := maxi(1, int(last.distance_to(p) / 5.0))
			for k in range(cuts):
				if (k + i) % 2 == 0 or cuts == 1 and i % 2 == 0:
					_bar(last.lerp(p, float(k) / cuts), last.lerp(p, float(k + 1) / cuts), 0.7, c)
		last = p

func _bar(a: Vector3, b: Vector3, thick: float, c: Color) -> void:
	var side := Vector3(-(b.z - a.z), 0, b.x - a.x).normalized() * thick * 0.5
	var pts := [a - side, a + side, b + side, b - side]
	for i in range(4):
		pts[i].y = maxf(w.height_at(pts[i].x, pts[i].z), float(w.map.seaLevel)) + 0.7
	for i in [0, 1, 2, 0, 2, 3]:
		_mesh.surface_set_color(c)
		_mesh.surface_add_vertex(pts[i])

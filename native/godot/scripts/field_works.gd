extends Node3D
## Taking down what your soldiers built: trenches, bunkers, hedgehogs, ditches (fortifications.gd) and your own minefields
## (war_tools.gd). The order goes to troops, who walk to each work in turn and undo it by hand; half its price comes back, and
## most of it if it was never finished. Also what the mouse shows over a work: which will go, and that troops can go in.
##
## A "work" is the entry itself: a fortification (it has "built") or a minefield (it has "charges").
const Forts := preload("res://scripts/fortifications.gd")
const Tools := preload("res://scripts/war_tools.gd")
const Squads := preload("res://scripts/squads.gd")
const REACH := 5.5               # metres from its middle at which a squad works on a trench or an obstacle
const MINE_REACH := 4.0
const MINE_TIME := 6.0           # seconds for one squad to lift a field
const TIME := 0.8                # of what the thing took to build
const MOST_HANDS := 3            # squads that quicken one work
const STROKE := 5.5              # metres from a dragged stroke within which a work is meant
const HELP := 200.0              # how far the nearest free squad is called from
const TRIES := 5
const TAKE := Color(1.0, 0.30, 0.20, 0.42)
const ENTER := Color(0.45, 0.95, 0.55, 0.30)
const PICKED := Color(1.0, 0.82, 0.35, 0.28)

var world: Node
var crew: Array = []             # units with orders to take something down: u.clearing = [works, the next one first]
var from = null                  # where a stroke of the "clear" order began
var picked = null                # the work whose card is open
var _marks: Array = []
var _label: Label3D
var _look := 0.0

## Makes the one of `w`, for a new match or a loaded one.
static func begin_match(w: Node) -> void:
	if w.field_works == null:
		w.field_works = load("res://scripts/field_works.gd").new()
		w.field_works.setup(w)
		w.add_child(w.field_works)
	w.field_works.clear_match()

func setup(world_node: Node) -> void:
	world = world_node
	name = "FieldWorks"
	top_level = true

func clear_match() -> void:
	for u in crew: _stop(u)
	crew.clear()
	from = null
	picked = null
	_mark([], TAKE, "")

# ---------------------------------------------------------------- the works

func all(owner := 0) -> Array:
	var out: Array = world.fortifications.entries.filter(func(e): return not e.dead and int(e.owner) == owner) if world.fortifications != null else []
	return out + Tools.state(world).fields.filter(func(f): return int(f.owner) == owner)

static func is_mine(work: Dictionary) -> bool:
	return work.has("charges")

static func at(work: Dictionary) -> Vector3:
	return work.at if is_mine(work) else work.pos

static func title(work: Dictionary) -> String:
	if is_mine(work): return "anti-personnel minefield" if work.get("kind", "at") == "ap" else "anti-tank minefield"
	return Forts._label(work.kind)

## What comes back for it.
static func refund(work: Dictionary) -> float:
	if is_mine(work): return Tools.MINE_COST * 0.5
	return Forts.cost_of(work.kind) * (0.5 if work.built else 0.85)

static func seconds(work: Dictionary) -> float:
	return MINE_TIME if is_mine(work) else float(Forts.BUILD_TIMES[work.kind]) * TIME * (1.0 if work.built else maxf(0.2, float(work.progress)))

static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

## The work at a point of the ground, or null. A trench before the minefield it lies in.
func at_point(point: Vector3, owner := 0) -> Variant:
	var best = null
	var nearest := INF
	for work in all(owner):
		var gap := _flat(at(work), point)
		var d := gap
		if is_mine(work):
			if gap > 6.5: continue
			d += 100.0
		elif not _covers(work, point): continue
		if d < nearest:
			nearest = d
			best = work
	return best

func _covers(work: Dictionary, point: Vector3) -> bool:
	var half := half_size(work)
	var gap: Vector3 = point - work.pos
	var fwd := Vector3(sin(work.heading), 0, cos(work.heading))
	return absf(gap.dot(Vector3(fwd.z, 0, -fwd.x))) < half.x + 0.5 and absf(gap.dot(fwd)) < half.z + 0.5

static func half_size(work: Dictionary) -> Vector3:
	return Vector3(3.5, 1.2, 2.8) if Forts.is_shelter(work.kind) else Vector3(2.4, 0.8, 2.0)

## The works a stroke from `a` to `b` goes over; a click takes the one under it.
func along(a: Vector3, b: Vector3, owner := 0) -> Array:
	if _flat(a, b) < 3.0:
		var one = at_point(b, owner)
		return [one] if one != null else []
	var p := Vector2(a.x, a.z)
	var q := Vector2(b.x, b.z)
	var out := all(owner).filter(func(work):
		var c := Vector2(at(work).x, at(work).z)
		return Geometry2D.get_closest_point_to_segment(c, p, q).distance_to(c) < STROKE)
	out.sort_custom(func(m, n): return _flat(at(m), a) < _flat(at(n), a))
	return out

# ---------------------------------------------------------------- the order

## Any soldiers, workers, and the engineers' vehicles.
static func able(u: Dictionary) -> bool:
	if u.dead or u.get("stowed", false) or u.get("fly", false) or u.get("naval", false): return false
	return not u.get("vehicle", false) or u.key in ["mineLayer", "mineClearer"]

## Sends `units` to take `works` down, sharing them out. Returns how many went.
func order(units: Array, works: Array) -> int:
	var hands: Array = units.filter(able)
	if hands.is_empty(): return 0
	works = works.filter(func(work): return not work.get("dead", false) and int(work.owner) == int(hands[0].owner))
	if hands.is_empty() or works.is_empty(): return 0
	for work in works:
		if not is_mine(work): world.fortifications.order_exit_all(work)
	for i in range(hands.size()):
		var u: Dictionary = hands[i]
		# Each starts at his own work and goes on to the rest, so that all are done and nobody stands idle.
		var first := i % works.size()
		var list: Array = works.slice(first) + works.slice(0, first)
		_give(u, list)
	if int(hands[0].owner) == 0 and world.hud != null:
		var back := 0.0
		for work in works: back += refund(work)
		world.hud.notice("Taking down %s: $%d comes back." % ["the " + title(works[0]) if works.size() == 1 else "%d field works" % works.size(), roundi(back)], at(works[0]))
	return hands.size()

func _give(u: Dictionary, list: Array) -> void:
	world.fortifications.exit_unit(u)
	if u.get("garrison_building") != null: world.UrbanGarrison.exit_unit(world, u, u.garrison_building)
	u.enemy = null
	world.order_move([u], at(list[0]))   # (this wipes any older order, this one's too)
	if _near(u, list[0]):
		u.target = null
		u.path = PackedVector3Array()
	u.clearing = list
	u.clearing_tries = 0
	if not crew.any(func(other): return is_same(other, u)): crew.append(u)

## Without troops chosen: the nearest squad or worker with nothing else to do.
func send_for(work: Dictionary) -> bool:
	var best = null
	var nearest := HELP
	for u in world.units:
		if int(u.owner) != int(work.owner) or not able(u) or u.get("target") != null or u.get("enemy") != null or u.has("clearing") or u.get("digging") != null: continue
		if u.get("garrison_building") != null or u.get("build_site") != null or u.get("repair_site") != null or u.has("convoy") or u.has("retreating"): continue
		if u.get("garrisoned_in") != null and not is_same(u.garrisoned_in, work): continue   # (they hold another position)
		var d := _flat(u.node.position, at(work))
		if d < nearest:
			nearest = d
			best = u
	if best == null:
		world.hud.notice("No free soldiers or workers within %d m to take it down. Select some and send them." % int(HELP))
		return false
	return order([best], [work]) > 0

func _near(u: Dictionary, work: Dictionary) -> bool:
	return _flat(u.node.position, at(work)) <= (MINE_REACH if is_mine(work) else REACH)

func _stop(u: Dictionary) -> void:
	for key in ["clearing", "clearing_on", "clearing_tries"]: u.erase(key)
	if not u.dead and u.get("work_clip", "") != "" and u.get("clip", "") == u.work_clip:
		u.clip = ""
		world.animate(u, false)

func update(delta: float) -> void:
	if crew.is_empty(): return
	var hands := []   # [work, squads on it]
	for i in range(crew.size() - 1, -1, -1):
		var u: Dictionary = crew[i]
		if u.dead or not u.has("clearing"):   # (another order erased it)
			_stop(u)
			crew.remove_at(i)
			continue
		while not u.clearing.is_empty() and (u.clearing[0].get("dead", false) or int(u.clearing[0].owner) != int(u.owner)):
			u.clearing.pop_front()
			u.clearing_tries = 0
		if u.clearing.is_empty():
			_stop(u)
			crew.remove_at(i)
			continue
		var work: Dictionary = u.clearing[0]
		if u.target != null and not _near(u, work):
			u.erase("clearing_on")
			continue   # on the way
		if not _near(u, work):
			var list: Array = u.clearing
			var tries := int(u.clearing_tries) + 1
			if tries > TRIES:
				if int(u.owner) == 0: world.hud.notice("Your troops cannot reach the %s." % title(work), at(work))
				_stop(u)
				crew.remove_at(i)
				continue
			world.order_move([u], at(work))
			u.clearing = list
			u.clearing_tries = tries
			continue
		u.target = null
		u.path = PackedVector3Array()
		if not is_same(u.get("clearing_on"), work):
			u.clearing_on = work
			u.heading = atan2(at(work).x - u.node.position.x, at(work).z - u.node.position.z)
			world.place_on_ground(u, u.node.position)
		if u.get("work_clip", "") != "" and u.clip != u.work_clip and u.enemy == null:
			u.player.play(u.work_clip, 0.2)
			u.player.speed_scale = 1.0
			u.clip = u.work_clip
		var row = null
		for h in hands:
			if is_same(h[0], work): row = h
		if row == null: hands.append([work, 1])
		else: row[1] += 1
	for h in hands:
		var work: Dictionary = h[0]
		work.undone = float(work.get("undone", 0.0)) + delta * mini(h[1], MOST_HANDS) / seconds(work)
		if work.undone >= 1.0: _gone(work)
		elif not is_mine(work): work.model.scale.y = lerpf(1.0 if work.built else lerpf(0.15, 1.0, work.progress), 0.1, work.undone)

func _gone(work: Dictionary) -> void:
	var back := refund(work)
	if is_mine(work): Tools._remove(Tools.state(world), work)
	else: world.fortifications.remove(work)
	if int(work.owner) == 0 and world.economy != null:
		world.economy.res.money = float(world.economy.res.get("money", 0.0)) + back
	if is_same(picked, work): picked = null

# ---------------------------------------------------------------- a save

func capture() -> Dictionary:
	var works := all(0)
	var living: Array = world.units.filter(func(u): return not u.dead)
	var out := []
	for i in range(living.size()):
		if not living[i].has("clearing"): continue
		var list := []
		for work in living[i].clearing:
			for k in range(works.size()):
				if is_same(works[k], work): list.append(k)
		out.append({"unit": i, "works": list})
	return {"crew": out, "undone": works.map(func(work): return float(work.get("undone", 0.0)))}

## After the units, the fortifications and the minefields are back, in the order they were saved in.
func restore(data: Dictionary) -> void:
	clear_match()
	var works := all(0)
	var living: Array = world.units.filter(func(u): return not u.dead)
	var undone: Array = data.get("undone", [])
	for i in range(mini(works.size(), undone.size())):
		if float(undone[i]) > 0.0: works[i].undone = float(undone[i])
	for row in data.get("crew", []):
		var list: Array = row.works.filter(func(k): return int(k) < works.size()).map(func(k): return works[int(k)])
		if int(row.unit) < living.size() and not list.is_empty() and int(living[int(row.unit)].owner) == 0: _give(living[int(row.unit)], list)

# ---------------------------------------------------------------- the mouse

func begin() -> void:
	world.order_mode = "" if world.order_mode == "clear" else "clear"
	world.def_line_start = null
	from = null
	if world.order_mode == "clear": world.hud.notice("Take down: click one of your trenches, obstacles or minefields, or drag across several. Right-click cancels.")

## A stroke of the order has ended at `point`: `units` go, or the nearest free squad does.
func finish(units: Array, point: Vector3) -> void:
	var works := along(from if from != null else point, point)
	from = null
	if works.is_empty():
		world.hud.notice("There is no field work of yours there.")
		return
	if order(units, works) == 0: send_for(works[0])

func _process(delta: float) -> void:
	_look -= delta / maxf(Engine.time_scale, 0.001)
	if _look > 0.0 or world.camera == null: return
	_look = 0.08
	show_marks(world.get_viewport().get_mouse_position())

## What the mouse at `screen` is told: the works a stroke would take, or that troops may go in here.
func show_marks(screen: Vector2) -> void:
	if picked != null and picked.get("dead", false): picked = null
	var clearing: bool = world.order_mode == "clear"
	if not clearing: from = null
	var troops: Array = [] if clearing or world.order_mode != "" or world.placing != "" or world.fortifications.entries.is_empty() else \
		world.units.filter(func(u): return u.selected and not u.dead and int(u.owner) == 0 and not u.vehicle and not u.get("fly", false) and not u.get("naval", false) and u.key != "worker")
	if clearing or not troops.is_empty():
		var point = world.ground_point(screen)
		if point != null and clearing:
			var works := along(from if from != null else point, point)
			var back := 0.0
			for work in works: back += refund(work)
			var words := "" if works.is_empty() else "Take down: %s\n$%d back" % [title(works[0]) if works.size() == 1 else "%d works" % works.size(), roundi(back)]
			_mark(works, TAKE, words)
			return
		if point != null:
			var shelter: Dictionary = world.fortifications.shelter_at(point, 0, 4.5)
			if not shelter.is_empty() and not troops.any(func(u): return is_same(u.get("garrisoned_in"), shelter)):
				var left := maxi(0, int(Forts.ROOM[shelter.kind]) - world.fortifications.places_taken(shelter))
				_mark([shelter], ENTER, "Right-click to go in\n%s" % ("room for %d men" % left if left > 0 else "full: the rest go to the next one"))
				return
	_mark([picked] if picked != null else [], PICKED, "")

func _mark(works: Array, ink: Color, words: String) -> void:
	while _marks.size() < works.size():
		var mi := MeshInstance3D.new()
		var skin := StandardMaterial3D.new()
		skin.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		skin.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mi.material_override = skin
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.mesh = BoxMesh.new()
		add_child(mi)
		_marks.append(mi)
	for i in range(_marks.size()):
		var mi: MeshInstance3D = _marks[i]
		mi.visible = i < works.size()
		if not mi.visible: continue
		var work: Dictionary = works[i]
		(mi.material_override as StandardMaterial3D).albedo_color = ink
		if is_mine(work):
			(mi.mesh as BoxMesh).size = Vector3(9.0, 0.8, 9.0)
			mi.transform = Transform3D(Basis.IDENTITY, at(work) + Vector3.UP * 0.4)
		else:
			var half := half_size(work)
			(mi.mesh as BoxMesh).size = half * 2.0
			mi.transform = Transform3D(work.node.basis, work.pos + Vector3.UP * half.y)
	if _label == null:
		_label = Label3D.new()
		_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_label.no_depth_test = true
		_label.fixed_size = true
		_label.pixel_size = 0.0011
		_label.font_size = 30
		_label.outline_size = 10
		add_child(_label)
	_label.visible = words != "" and not works.is_empty()
	if _label.visible:
		_label.text = words
		_label.position = at(works[-1]) + Vector3.UP * 7.0

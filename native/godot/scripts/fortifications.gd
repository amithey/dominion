extends RefCounted
## Field fortifications and battlefield obstacles:
##   trench    infantry fighting trench: each stretch has room for one squad (10 men), who stand in it; strong cover
##   dugout    forward earth-and-timber bunker: room for two squads (20 men), out of sight under its roof; heavy cover
##   hedgehog  steel Czech hedgehogs ("X" beams): blocks hostile vehicles & tanks
##   atDitch   excavated anti-tank ditch: blocks hostile vehicles & tanks; needs engineers to breach
##
## Friendly infantry can enter trenches/dugouts for protection and fire out, and exit on move orders.
## Troops take their own works down again: field_works.gd.
## Engineering vehicles (mineClearer) breach hostile hedgehogs and fill anti-tank ditches.

const TRENCH_COST := 20.0
const DUGOUT_COST := 45.0
const HEDGEHOG_COST := 15.0
const DITCH_COST := 25.0

const TRENCH_BUILD_TIME := 3.5
const DUGOUT_BUILD_TIME := 5.5
const HEDGEHOG_BUILD_TIME := 2.5
const DITCH_BUILD_TIME := 4.5

const TRENCH_REACH := 4.8
const DUGOUT_REACH := 5.5
const OBSTACLE_BLOCK_RADIUS := 4.0
const BREACH_REACH := 14.0
const BREACH_TIME := 3.5

const ROOM := {"trench": 10, "dugout": 20}   # men, not squads: a gun team of four leaves room for another
## The models are made to a man of 1.4 m and pieces of 4 m: at this size the bank covers a soldier (world.SOLDIER_HEIGHT) to the chest.
const SHELTER_SCALE := Vector3(1.7, 1.65, 1.7)
const STRETCH := 6.7             # metres from one trench or bunker of a line to the next
const OBSTACLE_STRETCH := 4.0
const WALK_IN := 4.5             # metres a second, to a man's own place in the trench
const SEAT_LOST := 8.0           # thrown this far from the middle of his shelter, he is out of it
const COSTS := {"trench": TRENCH_COST, "dugout": DUGOUT_COST, "hedgehog": HEDGEHOG_COST, "atDitch": DITCH_COST}
const BUILD_TIMES := {"trench": TRENCH_BUILD_TIME, "dugout": DUGOUT_BUILD_TIME, "hedgehog": HEDGEHOG_BUILD_TIME, "atDitch": DITCH_BUILD_TIME}
const MAX_HP := {"trench": 150.0, "dugout": 280.0, "hedgehog": 320.0, "atDitch": 460.0}
const OBSTACLES := ["hedgehog", "atDitch"]
const SHELTERS := ["trench", "dugout"]

const Squads := preload("res://scripts/squads.gd")
const BModels := preload("res://scripts/building_models.gd")

var world: Node
var entries: Array[Dictionary] = []
var _mats := {}

func setup(world_node: Node) -> void:
	world = world_node

func _mat(key: String, color: Color, rough := 0.95, metallic := 0.0) -> StandardMaterial3D:
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = rough
		m.metallic = metallic
		_mats[key] = m
	return _mats[key]

static func is_obstacle(kind: String) -> bool:
	return kind in OBSTACLES

static func is_shelter(kind: String) -> bool:
	return kind in SHELTERS

static func cost_of(kind: String) -> float:
	return float(COSTS.get(kind, TRENCH_COST))

static func _can_build(u: Dictionary, kind: String) -> bool:
	if u.dead or u.get("fly", false) or u.get("naval", false):
		return false
	if kind in ["hedgehog", "atDitch"]:
		return u.key == "worker" or u.key == "mineLayer" or (not u.vehicle and u.key != "worker")
	return not u.vehicle and u.key != "worker"

## Orders selected units to build a fortification or obstacle in an aligned row where they stand.
func order_dig(selected: Array, kind := "trench") -> int:
	var builders := selected.filter(func(u): return not u.dead and u.owner == 0 and _can_build(u, kind))
	if builders.is_empty():
		return 0
	var cost := cost_of(kind)
	var center := Vector3.ZERO
	var sin_sum := 0.0
	var cos_sum := 0.0
	for u in builders:
		center += u.node.position
		sin_sum += sin(float(u.heading))
		cos_sum += cos(float(u.heading))
	center /= float(builders.size())
	var avg_heading := atan2(sin_sum, cos_sum) if (absf(sin_sum) + absf(cos_sum)) > 0.01 else float(builders[0].heading)
	var fwd := Vector3(sin(avg_heading), 0.0, cos(avg_heading))
	var right := Vector3(fwd.z, 0.0, -fwd.x)
	var spacing := 3.4 if is_obstacle(kind) else STRETCH
	var desired_segments := maxi(3, builders.size())
	if is_shelter(kind):   # as many as it takes for every man to have a place
		var men := 0
		for u in builders: men += Squads.full(u)
		desired_segments = ceili(men / float(ROOM[kind]))
	var sites: Array[Dictionary] = []
	for i in range(desired_segments):
		if world.economy == null or float(world.economy.res.get("money", 0.0)) < cost:
			if sites.is_empty() and world.hud != null:
				world.hud.notice("Need $%d to build %s." % [int(cost), _label(kind)])
			break
		var offset := (float(i) - float(desired_segments - 1) * 0.5) * spacing
		var pos: Vector3 = center + right * offset
		pos.y = world.height_at(pos.x, pos.z)
		if pos.y < float(world.map.seaLevel) + 0.4:
			continue
		if _near_existing(pos, kind):
			var shifted: Vector3 = pos + fwd * (6.2 if is_shelter(kind) else 3.6)
			shifted.y = world.height_at(shifted.x, shifted.z)
			if shifted.y >= float(world.map.seaLevel) + 0.4 and not _near_existing(shifted, kind):
				pos = shifted
			else:
				continue
		world.economy.res.money -= cost
		var ent := _spawn(0, pos, avg_heading, kind, false)
		sites.append(ent)
	if sites.is_empty():
		return 0
	for i in range(builders.size()):
		var u: Dictionary = builders[i]
		exit_unit(u)
		if u.get("garrison_building") != null:
			preload("res://scripts/urban_garrison.gd").exit_unit(world, u, u.garrison_building)
		var site: Dictionary = sites[i % sites.size()]
		u.enemy = null
		if Vector2(u.node.position.x - site.pos.x, u.node.position.z - site.pos.z).length() <= 4.2:
			u.target = null
			u.path = PackedVector3Array()
			u.digging = site
		else:
			world.order_move([u], site.pos)
			u.digging_target = site
	if world.hud != null:
		world.hud.notice("Constructing %d %s in line." % [sites.size(), _label(kind)])
	return sites.size()

## Places a defensive line of `kind` from `start_pos` to `end_pos` and assigns selected builders.
func order_line(selected: Array, kind: String, start_pos: Vector3, end_pos: Vector3) -> int:
	var builders := selected.filter(func(u): return not u.dead and u.owner == 0 and _can_build(u, kind))
	if builders.is_empty():
		if world.hud != null:
			world.hud.notice("Select infantry or engineers to build a %s line." % _label(kind))
		return 0
	var flat_a := Vector2(start_pos.x, start_pos.z)
	var flat_b := Vector2(end_pos.x, end_pos.z)
	var dist := flat_a.distance_to(flat_b)
	var spacing := spacing_of(kind)
	var count := clampi(int(floorf(dist / spacing)) + 1, 1, 20)
	var dir := (flat_b - flat_a).normalized() if dist > 0.2 else Vector2(1, 0)
	# Segment width runs along local X; facing (front parapet) is local +Z, perpendicular to the line A -> B.
	var heading := atan2(dir.x, dir.y) + PI * 0.5
	var cost := cost_of(kind)
	var placed := 0
	var sites: Array[Dictionary] = []
	for i in range(count):
		var p2 := spot_on(flat_a, flat_b, i, count, kind)
		var pos := Vector3(p2.x, world.height_at(p2.x, p2.y), p2.y)
		if pos.y < float(world.map.seaLevel) + 0.4:
			continue
		if _near_existing(pos, kind):
			continue
		if world.economy == null or float(world.economy.res.get("money", 0.0)) < cost:
			if placed == 0 and world.hud != null:
				world.hud.notice("Need $%d per %s." % [int(cost), _label(kind)])
			break
		world.economy.res.money -= cost
		var ent := _spawn(0, pos, heading, kind, false)
		sites.append(ent)
		placed += 1
	if placed > 0:
		for i in range(builders.size()):
			var u: Dictionary = builders[i]
			exit_unit(u)
			if u.get("garrison_building") != null:
				preload("res://scripts/urban_garrison.gd").exit_unit(world, u, u.garrison_building)
			var site: Dictionary = sites[i % sites.size()]
			if Vector2(u.node.position.x - site.pos.x, u.node.position.z - site.pos.z).length() <= 4.2:
				u.target = null
				u.path = PackedVector3Array()
				u.digging = site
			else:
				world.order_move([u], site.pos)
				u.digging_target = site
		if world.hud != null:
			world.hud.notice("Defence line ordered: %d %s segments." % [placed, _label(kind)])
	return placed

## Piece `i` of `count` on the line. Trenches and bunkers join end to end about its middle; obstacles are spread over all of it.
static func spot_on(a: Vector2, b: Vector2, i: int, count: int, kind: String) -> Vector2:
	if count == 1: return a if is_obstacle(kind) else a.lerp(b, 0.5)
	if is_obstacle(kind): return a.lerp(b, float(i) / float(count - 1))
	return a.lerp(b, 0.5) + (b - a).normalized() * ((i - (count - 1) * 0.5) * STRETCH)

static func spacing_of(kind: String) -> float:
	return OBSTACLE_STRETCH if is_obstacle(kind) else STRETCH

func _near_existing(pos: Vector3, kind: String) -> bool:
	for e in entries:
		var min_gap := 5.8 if is_shelter(kind) and is_shelter(e.kind) else (4.0 if is_shelter(kind) or is_shelter(e.kind) else 2.5)
		if not e.dead and Vector2(e.pos.x - pos.x, e.pos.z - pos.z).length() < min_gap:
			return true
	return false

static func _label(kind: String) -> String:
	match kind:
		"dugout": return "forward bunker"
		"hedgehog": return "anti-tank hedgehog"
		"atDitch": return "anti-tank ditch"
		_: return "fighting trench"

## Returns a built friendly shelter near `world_pos` (for right-click garrisoning).
func shelter_at(world_pos: Vector3, owner_id: int, radius := 7.5) -> Dictionary:
	var best := {}
	var best_d := radius
	for e in entries:
		if e.dead or not e.built or int(e.owner) != owner_id or not is_shelter(e.kind):
			continue
		var d := Vector2(e.pos.x - world_pos.x, e.pos.z - world_pos.z).length()
		if d < best_d:
			best_d = d
			best = e
	return best

## Returns an unfinished friendly fortification near `world_pos` so right-clicking resumes digging.
func unbuilt_at(world_pos: Vector3, owner_id: int, radius := 7.0) -> Dictionary:
	var best := {}
	var best_d := radius
	for e in entries:
		if e.dead or e.built or int(e.owner) != owner_id:
			continue
		var d := Vector2(e.pos.x - world_pos.x, e.pos.z - world_pos.z).length()
		if d < best_d:
			best_d = d
			best = e
	return best

func order_resume_dig(selected: Array, ent: Dictionary) -> int:
	if ent.is_empty() or ent.dead or ent.built:
		return 0
	ent.erase("undone")
	var builders := selected.filter(func(u): return not u.dead and int(u.owner) == int(ent.owner) and _can_build(u, str(ent.kind)))
	for u in builders:
		exit_unit(u)
		if u.get("garrison_building") != null:
			preload("res://scripts/urban_garrison.gd").exit_unit(world, u, u.garrison_building)
		if Vector2(u.node.position.x - ent.pos.x, u.node.position.z - ent.pos.z).length() <= 4.2:
			u.target = null
			u.path = PackedVector3Array()
			u.digging = ent
		else:
			world.order_move([u], ent.pos)
			u.digging_target = ent
	return builders.size()

## Returns the nearest friendly built shelter with free room near `selected` infantry.
func nearest_open_shelter_for(selected: Array, radius := 28.0) -> Dictionary:
	var troops := selected.filter(func(u): return not u.dead and not u.vehicle and not u.get("fly", false) and not u.get("naval", false) and u.key != "worker")
	if troops.is_empty():
		return {}
	var center := Vector3.ZERO
	var owner_id := int(troops[0].owner)
	for u in troops:
		center += u.node.position
	center /= float(troops.size())
	var best := {}
	var best_d := radius
	for e in entries:
		if e.dead or not e.built or int(e.owner) != owner_id or not is_shelter(e.kind):
			continue
		if not troops.any(func(u): return fits(e, u)):
			continue
		var d := Vector2(e.pos.x - center.x, e.pos.z - center.z).length()
		if d < best_d:
			best_d = d
			best = e
	return best

## The squads inside `ent`.
func holders(ent: Dictionary) -> Array:
	var g: Array = ent.get("garrison", []).filter(func(u): return not u.dead and is_same(u.get("garrisoned_in"), ent))
	ent.garrison = g
	return g

## Places taken in `ent`: a squad keeps all of its own, for its replacements too.
func places_taken(ent: Dictionary) -> int:
	var men := 0
	for u in holders(ent): men += Squads.full(u)
	return men

static func _room_for(kind: String, taken: int, u: Dictionary) -> bool:
	return taken == 0 or taken + Squads.full(u) <= int(ROOM.get(kind, 0))   # (an empty one takes any squad)

func fits(ent: Dictionary, u: Dictionary) -> bool:
	return _room_for(ent.kind, places_taken(ent), u)

## Orders selected infantry to enter a friendly trench or forward bunker, automatically spilling over into adjacent friendly shelters in the same line.
func order_enter(selected: Array, ent: Dictionary) -> int:
	if ent.is_empty() or ent.dead or not ent.built or not is_shelter(ent.kind):
		return 0
	var shelters: Array[Dictionary] = [ent]
	for e in entries:
		if not is_same(e, ent) and not e.dead and e.built and int(e.owner) == int(ent.owner) and is_shelter(e.kind):
			if Vector2(e.pos.x - ent.pos.x, e.pos.z - ent.pos.z).length() <= 28.0:
				shelters.append(e)
	shelters.sort_custom(func(a, b): return Vector2(a.pos.x - ent.pos.x, a.pos.z - ent.pos.z).length() < Vector2(b.pos.x - ent.pos.x, b.pos.z - ent.pos.z).length())
	var places := PackedInt32Array()
	places.resize(shelters.size())
	for idx in range(shelters.size()):
		var s := shelters[idx]
		var taken := 0
		for u in holders(s):
			if not selected.any(func(sel): return is_same(sel, u)): taken += Squads.full(u)
		for other in world.units:
			if not other.dead and not selected.any(func(sel): return is_same(sel, other)) and is_same(other.get("entering_fort"), s):
				taken += Squads.full(other)
		places[idx] = taken
	var ordered := 0
	var left_out := 0
	for u in selected:
		if u.dead or u.owner != ent.owner or u.vehicle or u.get("fly", false) or u.get("naval", false) or u.key == "worker":
			continue
		var target_shelter := {}
		for idx in range(shelters.size()):
			var s := shelters[idx]
			if _room_for(s.kind, places[idx], u):
				target_shelter = s
				places[idx] += Squads.full(u)
				break
		if target_shelter.is_empty():
			left_out += 1
			continue
		exit_unit(u)
		if u.get("garrison_building") != null:
			preload("res://scripts/urban_garrison.gd").exit_unit(world, u, u.garrison_building)
		if Vector2(u.node.position.x - target_shelter.pos.x, u.node.position.z - target_shelter.pos.z).length() <= 4.8:
			_seat_unit_immediately(u, target_shelter)
		else:
			world.order_move([u], target_shelter.pos)
			u.entering_fort = target_shelter
		ordered += 1
	if ordered > 0 and world.hud != null:
		world.hud.notice("%d squad%s going into the %s.%s" % [ordered, "" if ordered == 1 else "s", _label(ent.kind), "" if left_out == 0 else " No room for %d more: dig another." % left_out])
	elif left_out > 0 and world.hud != null:
		world.hud.notice("The %s is full. Dig another beside it." % _label(ent.kind))
	return ordered

func _seat_unit_immediately(u: Dictionary, shelter: Dictionary) -> bool:
	if shelter.is_empty() or shelter.dead or not shelter.built or not is_shelter(shelter.kind):
		return false
	var g := holders(shelter)
	var already_in := g.any(func(x): return is_same(x, u))
	if not already_in and not fits(shelter, u):
		return false
	if not already_in:
		g.append(u)
	shelter.garrison = g
	u.garrisoned_in = shelter
	u.erase("entering_fort")
	u.erase("digging")
	u.erase("digging_target")
	u.target = null
	u.path = PackedVector3Array()
	_seat_garrison(shelter)
	_refresh_garrison_badge(shelter)
	return true

## Removes `unit` from whichever trench/dugout it is garrisoned in.
func exit_unit(unit: Dictionary) -> void:
	unit.erase("entering_fort")
	unit.erase("digging_target")
	var ent = unit.get("garrisoned_in")
	_come_out(unit)
	if ent != null and typeof(ent) == TYPE_DICTIONARY:
		var g: Array = ent.get("garrison", []).filter(func(x): return not is_same(x, unit))
		ent.garrison = g
		_seat_garrison(ent)   # the others spread out
		_refresh_garrison_badge(ent)

## Out of its shelter: on its feet and in sight again.
func _come_out(unit: Dictionary) -> void:
	for key in ["garrisoned_in", "seat", "settling"]: unit.erase(key)
	if unit.get("model") != null and is_instance_valid(unit.model): unit.model.visible = true

## Ejects all infantry from trenches/dugouts among `selected`.
func order_exit(selected: Array) -> int:
	var count := 0
	for u in selected:
		if u.get("garrisoned_in") != null:
			exit_unit(u)
			count += 1
	if count > 0 and world.hud != null:
		world.hud.notice("%d squad%s came out." % [count, "" if count == 1 else "s"])
	return count

## Everyone out of `ent`.
func order_exit_all(ent: Dictionary) -> void:
	for u in holders(ent).duplicate(): exit_unit(u)

func _spawn(owner_id: int, pos: Vector3, heading: float, kind: String, built: bool) -> Dictionary:
	pos.y = world.height_at(pos.x, pos.z)
	var root := Node3D.new()
	root.position = pos
	root.basis = _lie(pos, heading, 3.4 if is_shelter(kind) else 2.0)
	var model := Node3D.new()
	root.add_child(model)
	_build_mesh(model, kind)
	model.scale.y = 1.0 if built else 0.15
	world.add_child(root)
	var max_hp := float(MAX_HP.get(kind, 150.0))
	var ent := {
		"owner": owner_id,
		"pos": pos,
		"heading": heading,
		"kind": kind,
		"hp": max_hp,
		"max_hp": max_hp,
		"built": built,
		"progress": 1.0 if built else 0.05,
		"breaching": 0.0,
		"garrison": [],
		"dead": false,
		"node": root,
		"model": model,
		"badge": null,
	}
	entries.append(ent)
	return ent

## Along the ground: a piece this long would stand clear of a slope at one end.
func _lie(pos: Vector3, heading: float, half: float) -> Basis:
	var ahead := Vector3(sin(heading), 0, cos(heading))
	var side := Vector3(ahead.z, 0, -ahead.x)
	var rise := func(way: Vector3, reach: float) -> Vector3:
		var a := pos + way * reach
		var b := pos - way * reach
		return (way * reach * 2.0 + Vector3.UP * (world.height_at(a.x, a.z) - world.height_at(b.x, b.z))).normalized()
	var x: Vector3 = rise.call(side, half)
	var y: Vector3 = (rise.call(ahead, 1.5) as Vector3).cross(x).normalized()
	return Basis(x, y, x.cross(y))

func _build_mesh(holder: Node3D, kind: String) -> void:
	var parent := Node3D.new()
	if is_shelter(kind): parent.scale = SHELTER_SCALE
	holder.add_child(parent)
	if BModels.has_blender("fort_" + kind):
		parent.add_child(BModels.build_blender("fort_" + kind))   # tools/models/blender/build_fortification.py
		return
	var earth := _mat("earth", Color("4a3c2c"), 0.98)
	var pit := _mat("pit", Color("231d16"), 0.98)
	var sandbag := _mat("sandbag", Color("9c8b68"), 0.95)
	var wood := _mat("wood", Color("5b432c"), 0.92)
	var camo := _mat("camo", Color("445238"), 0.95)
	var steel := _mat("steel", Color("3f4347"), 0.55, 0.7)

	if kind == "hedgehog":
		# Three crossed steel I-beams (Czech hedgehog) at two positions across the segment
		for offset_x in [-1.05, 1.05]:
			var cluster := Node3D.new()
			cluster.position = Vector3(offset_x, 0.55, 0.0)
			parent.add_child(cluster)
			for rot in [Vector3(0.65, 0.0, 0.65), Vector3(-0.65, 0.4, 0.65), Vector3(0.65, -0.4, -0.65)]:
				var beam := MeshInstance3D.new()
				var box := BoxMesh.new()
				box.size = Vector3(0.18, 1.55, 0.18)
				beam.mesh = box
				beam.material_override = steel
				beam.rotation = rot
				beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				cluster.add_child(beam)
		return

	if kind == "atDitch":
		# Wide excavated anti-tank trench + steep spoil berm on the defender's side
		_box(parent, Vector3(4.6, 0.12, 2.3), Vector3(0, 0.03, 0), pit)
		_box(parent, Vector3(4.6, 0.48, 0.85), Vector3(0, 0.24, -1.35), earth)
		_box(parent, Vector3(4.6, 0.28, 0.55), Vector3(0, 0.14, 1.25), earth)
		return

	# Trench & forward bunker (dugout)
	_box(parent, Vector3(3.6, 0.08, 1.3), Vector3(0, 0.03, 0), pit)
	_box(parent, Vector3(3.2, 0.05, 0.7), Vector3(0, 0.08, 0), wood)
	_box(parent, Vector3(4.0, 0.38, 0.85), Vector3(0, 0.19, 0.95), earth)
	for sx in [-1.35, -0.45, 0.45, 1.35]:
		_box(parent, Vector3(0.82, 0.24, 0.42), Vector3(sx, 0.48, 0.88), sandbag)
	_box(parent, Vector3(3.8, 0.28, 0.65), Vector3(0, 0.14, -0.90), earth)

	if kind == "dugout":
		for sx in [-1.5, 1.5]:
			for sz in [-0.45, 0.45]:
				_box(parent, Vector3(0.16, 0.95, 0.16), Vector3(sx, 0.48, sz), wood)
		_box(parent, Vector3(3.5, 0.18, 1.65), Vector3(0, 1.02, 0.0), wood)
		_box(parent, Vector3(3.7, 0.26, 1.80), Vector3(0, 1.22, 0.0), earth)
		_box(parent, Vector3(3.85, 0.06, 1.95), Vector3(0, 1.37, 0.0), camo)

func _box(parent: Node3D, size: Vector3, at: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)

## The men in a bunker are out of sight: a count over its roof. In a trench one sees them.
func _refresh_garrison_badge(ent: Dictionary) -> void:
	if ent.dead or ent.kind != "dugout" or not is_instance_valid(ent.get("node")):
		return
	var men := 0
	for u in holders(ent): men += Squads.men(u)
	if men == 0:
		if ent.get("badge") != null and is_instance_valid(ent.badge):
			ent.badge.queue_free()
			ent.badge = null
		return
	if ent.get("badge") == null or not is_instance_valid(ent.badge):
		var lbl := Label3D.new()
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.font_size = 40
		lbl.outline_size = 12
		lbl.pixel_size = 0.02
		lbl.position = Vector3(0, 3.6, 0)
		lbl.modulate = Color(0.95, 0.92, 0.72)
		ent.node.add_child(lbl)
		ent.badge = lbl
	var words := "%d men" % men if men > 1 else "1 man"
	if ent.badge.text != words: ent.badge.text = words

# ---------------------------------------------------------------- a man's own place

## Place `i` of `count` in `ent`: two ranks along the floor of a trench, the first at the parapet.
func seat_at(ent: Dictionary, i: int, count: int) -> Vector3:
	var fwd := Vector3(sin(ent.heading), 0, cos(ent.heading))
	var right := Vector3(fwd.z, 0, -fwd.x)
	var front := ceili(count / 2.0) if count > 4 else count
	var row := i if i < front else i - front
	var many := front if i < front else count - front
	var step := minf(1.25, 5.6 / maxf(many, 1.0))
	var p: Vector3 = ent.pos + right * ((row - (many - 1) * 0.5) * step) + fwd * (0.42 if i < front else -0.52)
	p.y = world.height_at(p.x, p.z)
	return p

## The trench whose floor `u` and his men stand on, or the work they are busy with: {ent, first, count}, or {} (squad_figures.gd).
func ground_of(u: Dictionary) -> Dictionary:
	var ent = u.get("garrisoned_in")
	if ent != null and u.has("seat"): return {"ent": ent, "first": int(u.seat[0]), "count": int(u.seat[1])}
	ent = u.get("digging")
	if ent == null and u.get("clearing_on") != null and u.clearing_on.has("built"): ent = u.clearing_on
	return {"ent": ent, "first": 0, "count": Squads.full(u)} if ent != null else {}

## Takes a seated leader to his place on foot, and holds him there.
func _hold_seat(u: Dictionary, ent: Dictionary, delta: float) -> void:
	if ent.kind == "dugout":
		if u.model.visible and Vector2(u.node.position.x - ent.pos.x, u.node.position.z - ent.pos.z).length() < 1.2: u.model.visible = false
	var to: Vector3 = seat_at(ent, int(u.seat[0]), int(u.seat[1])) if ent.kind == "trench" else ent.pos
	var gap: Vector3 = to - u.node.position
	gap.y = 0.0
	if gap.length() < 0.12:
		if u.has("settling"):
			u.erase("settling")
			u.heading = ent.heading
			u.moving = false
			world.set_stance(u)
			world.place_on_ground(u, u.node.position)
		return
	u.settling = true
	u.moving = true
	if u.get("player") != null and u.clip != u.run_clip and u.run_clip != "":
		u.player.play(u.run_clip, 0.2)
		u.player.speed_scale = 1.0
		u.clip = u.run_clip
	u.heading = atan2(gap.x, gap.z)
	world.place_on_ground(u, u.node.position + gap.normalized() * minf(WALK_IN * delta, gap.length()))

func update(delta: float) -> void:
	if not entries.is_empty() and Engine.get_physics_frames() % 30 == 0:
		for e in entries: _refresh_garrison_badge(e)   # men fall, and others join
	for u in world.units:
		if u.dead:
			if u.get("garrisoned_in") != null:
				exit_unit(u)
			continue
		# Hostile ground vehicles hitting anti-tank obstacles take track/hull damage and are halted
		if u.get("vehicle", false) and not u.get("fly", false) and not u.get("naval", false) and str(u.get("key", "")) != "mineClearer":
			for i in range(entries.size() - 1, -1, -1):
				var obs := entries[i]
				if obs.dead or not obs.built or not is_obstacle(obs.kind) or not world.hostile(int(obs.owner), int(u.owner)):
					continue
				if _inside_obstacle_zone(obs, u.node.position, 5.2):
					u.cur_speed = 0.0
					if float(u.get("target_dist", 0.0)) >= 0.0:
						var contact_dps := 22.0 if obs.kind == "hedgehog" else 12.0
						world.damage(u, contact_dps * delta, {"owner": int(obs.owner), "key": obs.kind, "dead": true})
						obs.hp = float(obs.hp) - 6.0 * delta
						if obs.hp <= 0.0:
							_destroy(i)
					break
		# Handle unit walking to a defence-line site to start building it
		var dtarget = u.get("digging_target")
		if dtarget != null:
			if dtarget.dead or dtarget.built:
				var last_pos: Vector3 = dtarget.pos
				var last_kind: String = str(dtarget.kind)
				u.erase("digging_target")
				if not _assign_next_line_site(u, last_pos) and is_shelter(last_kind):
					var open_s := nearest_open_shelter_for([u], 24.0)
					if not open_s.is_empty():
						order_enter([u], open_s)
			elif Vector2(u.node.position.x - dtarget.pos.x, u.node.position.z - dtarget.pos.z).length() <= 4.2:
				u.target = null
				u.path = PackedVector3Array()
				u.digging = dtarget
				u.erase("digging_target")
		# Handle unit walking into a trench/dugout to garrison it
		var enter_ent = u.get("entering_fort")
		if enter_ent != null:
			if enter_ent.dead or not enter_ent.built:
				u.erase("entering_fort")
			elif Vector2(u.node.position.x - enter_ent.pos.x, u.node.position.z - enter_ent.pos.z).length() <= 4.6:
				if not _seat_unit_immediately(u, enter_ent):
					u.erase("entering_fort")
					var alt := nearest_open_shelter_for([u], 24.0)
					if not alt.is_empty():
						order_enter([u], alt)
		# Keep garrisoned units seated in their slot
		var g_ent = u.get("garrisoned_in")
		if g_ent != null:
			var dist_from_fort := Vector2(u.node.position.x - g_ent.pos.x, u.node.position.z - g_ent.pos.z).length()
			if g_ent.dead or u.target != null or dist_from_fort > SEAT_LOST:
				exit_unit(u)
			else:
				_hold_seat(u, g_ent, delta)
		# Progress active construction
		var ent = u.get("digging")
		if ent == null:
			continue
		if ent.dead or u.target != null or Vector2(u.node.position.x - ent.pos.x, u.node.position.z - ent.pos.z).length() > 4.8:
			u.erase("digging")
			continue
		if ent.built:
			var done_pos: Vector3 = ent.pos
			u.erase("digging")
			if not _assign_next_line_site(u, done_pos) and is_shelter(str(ent.kind)):
				if not _seat_unit_immediately(u, ent):
					var open_s := nearest_open_shelter_for([u], 24.0)
					if not open_s.is_empty():
						order_enter([u], open_s)
			continue
		var dur := float(BUILD_TIMES.get(ent.kind, TRENCH_BUILD_TIME))
		ent.progress = minf(1.0, float(ent.progress) + delta / dur)
		ent.model.scale.y = lerpf(0.15, 1.0, ent.progress)
		if ent.progress >= 1.0:
			ent.built = true
			ent.model.scale.y = 1.0
			u.erase("digging")
			# Move to the next unfinished segment in the same line if any; otherwise auto-enter completed shelter
			if not _assign_next_line_site(u, ent.pos) and is_shelter(str(ent.kind)):
				if not _seat_unit_immediately(u, ent):
					var open_s := nearest_open_shelter_for([u], 24.0)
					if not open_s.is_empty():
						order_enter([u], open_s)

func _assign_next_line_site(u: Dictionary, from_pos: Vector3) -> bool:
	var best := {}
	var best_score := INF
	for e in entries:
		if e.dead or e.built or int(e.owner) != int(u.owner) or not _can_build(u, str(e.kind)):
			continue
		var d := Vector2(e.pos.x - from_pos.x, e.pos.z - from_pos.z).length()
		if d > 36.0:
			continue
		var claimed := false
		for other in world.units:
			if not is_same(other, u) and not other.dead and int(other.owner) == int(u.owner):
				if is_same(other.get("digging"), e) or is_same(other.get("digging_target"), e):
					claimed = true
					break
		var score := d + (100.0 if claimed else 0.0)
		if score < best_score:
			best_score = score
			best = e
	if not best.is_empty():
		if Vector2(u.node.position.x - best.pos.x, u.node.position.z - best.pos.z).length() <= 4.2:
			u.target = null
			u.path = PackedVector3Array()
			u.digging = best
		else:
			world.order_move([u], best.pos)
			u.digging_target = best
		return true
	return false

## Shares out the places among the squads inside: [the leader's, how many there are].
func _seat_garrison(ent: Dictionary) -> void:
	var count := places_taken(ent)
	var first := 0
	for u in ent.garrison:
		u.seat = [first, count]
		first += Squads.full(u)

func _inside_obstacle_zone(e: Dictionary, p: Vector3, radius := OBSTACLE_BLOCK_RADIUS) -> bool:
	var dx := p.x - float(e.pos.x)
	var dz := p.z - float(e.pos.z)
	if Vector2(dx, dz).length() < radius:
		return true
	var h := float(e.heading)
	var s := sin(h)
	var c := cos(h)
	# Local X is right (c, -s), local Z is forward (s, c)
	var local_x := absf(dx * c - dz * s)
	var local_z := absf(dx * s + dz * c)
	return local_x < 2.75 and local_z < 2.25

## True if `next` is blocked for `unit` by a built hostile anti-tank obstacle (hedgehog / atDitch).
## Infantry, aircraft, ships, and mine-clearing vehicles can approach/pass.
func blocks_vehicle(unit: Dictionary, next: Vector3) -> bool:
	if not unit.get("vehicle", false) or unit.get("fly", false) or unit.get("naval", false):
		return false
	if str(unit.get("key", "")) == "mineClearer":
		return false
	var cur: Vector3 = unit.node.position
	for e in entries:
		if e.dead or not e.built or not is_obstacle(e.kind):
			continue
		if not world.hostile(int(e.owner), int(unit.owner)):
			continue
		if _inside_obstacle_zone(e, next, OBSTACLE_BLOCK_RADIUS):
			var d_next := Vector2(next.x - e.pos.x, next.z - e.pos.z).length()
			var d_cur := Vector2(cur.x - e.pos.x, cur.z - e.pos.z).length()
			if not _inside_obstacle_zone(e, cur, OBSTACLE_BLOCK_RADIUS) or d_next <= d_cur + 0.03:
				return true
	return false

## Engineering vehicles (`mineClearer`) breach nearby hostile hedgehogs and fill anti-tank ditches.
func breach_near(clearer: Dictionary, dt: float) -> void:
	var at: Vector3 = clearer.node.position
	for i in range(entries.size() - 1, -1, -1):
		var e := entries[i]
		if e.dead or not is_obstacle(e.kind):
			continue
		if not world.hostile(int(e.owner), int(clearer.owner)):
			continue
		if Vector2(e.pos.x - at.x, e.pos.z - at.z).length() > BREACH_REACH:
			continue
		e.breaching = float(e.get("breaching", 0.0)) + dt
		if float(e.breaching) >= BREACH_TIME:
			var kind_lbl := _label(e.kind)
			var pos: Vector3 = e.pos
			_destroy(i)
			if world.get("effects") != null:
				world.effects.explosion(pos + Vector3.UP * 0.6, 2.0, true)
			if int(clearer.owner) == 0 and world.hud != null:
				world.hud.notice("ENGINEERS: breached enemy %s." % kind_lbl, pos)
			elif int(e.owner) == 0 and world.hud != null:
				world.hud.notice("DEFENCE: enemy engineers breached your %s." % kind_lbl, pos)

## Cover multiplier for `target` from `source`: infantry inside or near a built trench/dugout
## take reduced damage from direct fire, artillery, and FPV blasts.
func cover(target: Dictionary, source: Dictionary) -> float:
	if target.get("is_building", false) or target.get("vehicle", false) or target.get("fly", false) or target.get("naval", false):
		return 1.0
	if source.get("pierce", false) or source.get("nuclear", false) or str(source.get("key", "")) == "missile":
		return 1.0
	if world != null and world.get("wmd") != null and world.wmd != null and world.wmd.flushed(target):
		return 1.0   # riot agents drive troops out of trenches and dugouts
	var is_indirect: bool = source.get("fly", false) or (source.has("key") and str(source.key) in ["artillery", "mlrs", "himars", "tos1a", "fpvTeam", "coastalDrone", "shaheenDrone", "mortarTeam", "towedHowitzer", "wheeledHowitzer", "k9", "heavyRocket", "railgunShip"])
	var g_ent = target.get("garrisoned_in")
	if g_ent != null and typeof(g_ent) == TYPE_DICTIONARY and not g_ent.dead and g_ent.built:
		var g_reach := (DUGOUT_REACH if g_ent.kind == "dugout" else TRENCH_REACH) + 1.5
		if Vector2(target.node.position.x - g_ent.pos.x, target.node.position.z - g_ent.pos.z).length() <= g_reach:
			if g_ent.kind == "dugout":
				return 0.32 if is_indirect else 0.25
			return 0.50 if is_indirect else 0.35
	var best := 1.0
	var pos: Vector3 = target.node.position
	for e in entries:
		if e.dead or not e.built or not is_shelter(e.kind) or int(e.owner) != int(target.owner):
			continue
		var reach := DUGOUT_REACH if e.kind == "dugout" else TRENCH_REACH
		if Vector2(pos.x - e.pos.x, pos.z - e.pos.z).length() <= reach:
			var mult := (0.45 if is_indirect else 0.38) if e.kind == "dugout" else (0.65 if is_indirect else 0.50)
			best = minf(best, mult)
	return best

## Splash damage from explosions can degrade and destroy field fortifications.
## Anti-tank ditches resist light/medium splash and require heavy explosives or engineers.
func splash(at: Vector3, radius: float, amount: float) -> void:
	for i in range(entries.size() - 1, -1, -1):
		var e := entries[i]
		if e.dead:
			continue
		var d := at.distance_to(e.pos)
		if d <= radius + 2.5:
			var falloff := clampf(1.0 - d / maxf(radius + 2.5, 1.0), 0.15, 1.0)
			var resist := 0.30 if e.kind == "atDitch" else (0.50 if e.kind == "hedgehog" else 0.65)
			e.hp -= amount * falloff * resist
			if e.hp <= 0.0:
				_destroy(i)

## Taken down by hand (field_works.gd).
func remove(ent: Dictionary) -> void:
	for i in range(entries.size()):
		if is_same(entries[i], ent):
			_destroy(i)
			return

func _destroy(idx: int) -> void:
	var e := entries[idx]
	e.dead = true
	for u in e.get("garrison", []).duplicate():
		if typeof(u) == TYPE_DICTIONARY:
			_come_out(u)
	if is_instance_valid(e.get("node")):
		e.node.queue_free()
	entries.remove_at(idx)

func export_state() -> Array:
	var out := []
	var by_node := {}
	for e in entries:
		if not e.dead:
			by_node[e.node] = out.size()
			out.append({
				"owner": e.owner,
				"pos": [e.pos.x, e.pos.y, e.pos.z],
				"heading": e.heading,
				"kind": e.kind,
				"hp": e.hp,
				"built": e.built,
				"progress": e.progress,
				"assignments": [],
			})
	var index := 0
	for u in world.units:
		if u.dead:
			continue
		for role in ["garrisoned_in", "digging", "digging_target", "entering_fort"]:
			var fort = u.get(role)
			if fort != null and not fort.dead and by_node.has(fort.node):
				out[by_node[fort.node]].assignments.append({"unit": index, "role": role})
		index += 1
	return out

func import_state(data: Array) -> void:
	for e in entries:
		for u in e.get("garrison", []).duplicate():
			if typeof(u) == TYPE_DICTIONARY:
				_come_out(u)
		if is_instance_valid(e.get("node")):
			e.node.queue_free()
	entries.clear()
	if world != null:
		for u in world.units:
			_come_out(u)
			u.erase("entering_fort")
			u.erase("digging")
			u.erase("digging_target")
	var units: Array = world.units.filter(func(u): return not u.dead) if world != null else []
	for row in data:
		var p: Array = row.get("pos", [0, 0, 0])
		var ent := _spawn(int(row.get("owner", 0)), Vector3(float(p[0]), float(p[1]), float(p[2])), float(row.get("heading", 0.0)), str(row.get("kind", "trench")), bool(row.get("built", true)))
		ent.hp = float(row.get("hp", ent.max_hp))
		ent.progress = float(row.get("progress", 1.0))
		ent.model.scale.y = 1.0 if ent.built else lerpf(0.15, 1.0, ent.progress)
		if row.has("assignments"):
			for assignment in row.assignments:
				var index := int(assignment.unit)
				if index < 0 or index >= units.size():
					continue
				var u: Dictionary = units[index]
				if int(u.owner) != int(ent.owner):
					continue
				match str(assignment.role):
					"garrisoned_in":
						_seat_unit_immediately(u, ent)
					"digging", "digging_target", "entering_fort":
						u[str(assignment.role)] = ent
			continue
		# Older saves only recorded the soldiers' positions. A marching unit
		# near a trench must keep its destination.
		if ent.built and is_shelter(ent.kind) and world != null:
			for u in world.units:
				if u.get("target") != null or u.dead or int(u.owner) != int(ent.owner) or u.vehicle or u.get("fly", false) or u.get("naval", false) or u.key == "worker":
					continue
				if u.get("garrisoned_in") != null or u.get("garrison_building") != null:
					continue
				if Vector2(u.node.position.x - ent.pos.x, u.node.position.z - ent.pos.z).length() <= 3.6:
					_seat_unit_immediately(u, ent)

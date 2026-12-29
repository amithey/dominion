extends Node3D
## Building sites: what a building looks like from the order to the last brick, after Defilade, where a plan is laid on
## the ground and the men and their digger then put the building up by hand.
##
##   the plan     the building drawn in light over a marked-out plot, until workers arrive (yours only)
##   earthworks   the plot is dug up; an excavator works beside the footings
##   the shell    bare concrete rises course by course inside scaffolding that keeps one lift ahead; a crane feeds it
##   finishing    the facade is finished from the roof down, the scaffolding struck behind it, the yard cleaned
##
## A block of homes (houses.gd) goes up house by house, round the block: people could move into the first while the last is
## still being dug.
##
## All of it follows b.progress alone, so workers, rivals' own building, loaded games and test tools need nothing else.
## The building's materials belong to this file only while it is unbuilt: finish() hands every one back.
## Also here: turning a building as it is placed, the preview of a defence line, and workers mending a damaged building.

const BModels := preload("res://scripts/building_models.gd")
const Houses := preload("res://scripts/houses.gd")
const PLAN := Color(0.45, 0.85, 1.0)
const GOOD := Color(0.16, 0.62, 1.0)      # (light blue: the hexes under it are already green)
const SWAP := Color(1.0, 0.75, 0.25)
const BAD := Color(1.0, 0.33, 0.26)
const DIG_END := 0.30          # share of the work after which the digger leaves
const SHELL := Vector2(0.08, 0.70)      # the walls rise over this share of the work
const FINISH := Vector2(0.72, 0.97)     # the facade is finished, roof first, over this one
const ONE_SHELL := 0.20        # and of a single house of a block: its walls rise over this share of the work,
const ONE_FINISH := 0.10       # and it is finished over this one
const LIFT := 2.0              # metres between two decks of scaffolding
const CELL := 1.5              # metres: the grid the building's outline is measured on
const SEEN := 330.0            # beyond this distance from the camera a site has no moving parts
const REPAIR_SEARCH := 60.0    # metres a worker looks for the next damaged building
## Buildings whose place on the hex is fixed: runways, quays and sown fields.
const FIXED := ["airfield", "helipad", "forwardBase", "port", "shipyard", "fishingWharf", "lighthouse", "farm"]
## Roles of a model that are its structure (not yards, vehicles, trees or signs).
const STRUCTURE := ["wall_concrete", "stone", "plaster", "brick", "cladding", "roof_slate", "roof_tile", "camo", "metal", "copper", "wood", "steel_dark"]
const OPENINGS := ["glass", "glow_window", "glow_warm", "glow_cyan", "glow_dim", "dark"]

static var _shape_cache := {}  # building model -> its outline (see outline_of)
static var _swaps := {}        # original material -> its construction version

var world: Node
var sites: Array = []          # {b, ...}: every unfinished building
var works: Array = []          # {b, scaffold}: finished buildings with workers mending them
var _clock := 0.0
var _rng := RandomNumberGenerator.new()   # its own dice: how a site looks must not change what happens in the war
var _repair_clock := 0.0
var _plan_material: ShaderMaterial
var _plot_material: ShaderMaterial
var _dirt_material: ShaderMaterial
var _pole_material: ShaderMaterial
var _line: Node3D = null

func _init(world_node: Node) -> void:
	world = world_node
	name = "Construction"
	_plan_material = ShaderMaterial.new()
	_plan_material.shader = preload("res://shaders/plan.gdshader")
	_plan_material.set_shader_parameter("ink", PLAN)
	_plan_material.set_shader_parameter("strength", 0.6)
	_plot_material = ShaderMaterial.new()
	_plot_material.shader = preload("res://shaders/plot.gdshader")
	_plot_material.set_shader_parameter("ink", PLAN)
	_dirt_material = ShaderMaterial.new()
	_dirt_material.shader = preload("res://shaders/dug_ground.gdshader")
	_dirt_material.set_shader_parameter("dirt_tex", load("res://assets/terrain/dirt_color.jpg"))
	_dirt_material.set_shader_parameter("noise_tex", world.noise_texture)
	_dirt_material.set_shader_parameter("hex_radius", float(world.logistics.radius))
	_dirt_material.render_priority = -1
	_pole_material = ShaderMaterial.new()
	_pole_material.shader = preload("res://shaders/construct.gdshader")
	_pole_material.set_shader_parameter("surface", 2)
	_pole_material.set_shader_parameter("roughness", 0.75)
	_pole_material.set_shader_parameter("noise_tex", world.noise_texture)

# ---------------------------------------------------------------- a site from first to last

static func can_turn(w: Node, key: String) -> bool:
	return w.is_district(key) and not key in FIXED

## Called for every new unfinished building (world.register_building).
func begin(b: Dictionary) -> void:
	var s := {"b": b, "shown": -1.0, "kit": null, "swapped": [], "mats": {}, "late": [], "phase": _rng.randf() * TAU, "run": 0.0}
	for mi in _meshes(b.model):
		_dress(mi, s)
	sites.append(s)
	_level(s, float(b.progress))

func _meshes(model: Node3D) -> Array:
	var out: Array = model.find_children("*", "MeshInstance3D", true, false)
	if model is MeshInstance3D: out.append(model)
	return out.filter(func(mi): return mi.mesh != null)

## Gives a mesh its construction materials and remembers the ones it had.
func _dress(mi: MeshInstance3D, s: Dictionary) -> void:
	if mi.material_override != null:
		var over := _swap(mi.material_override)
		if over == null:
			s.late.append(mi)      # (growing crops: sown when the yard is finished)
			return
		s.swapped.append([mi, -1, mi.material_override])
		mi.material_override = _own(s, over)
		return
	for i in range(mi.mesh.get_surface_count()):
		var made: Material = mi.mesh.surface_get_material(i) if mi.has_meta("architecture") else null
		var swap := _swap(mi.get_active_material(i), made.resource_name if made != null else "")
		if swap == null:
			continue
		s.swapped.append([mi, i, mi.get_surface_override_material(i)])
		mi.set_surface_override_material(i, _own(s, swap))

## A site's own copy of a material: its level is set on it (not per mesh: a match has more meshes than the renderer has
## room for per-instance parameters).
func _own(s: Dictionary, template: ShaderMaterial) -> ShaderMaterial:
	if not s.mats.has(template): s.mats[template] = template.duplicate()
	return s.mats[template]

## The construction version of a material; what is not structure or a window (`role`) waits for the finished yard.
func _swap(source: Material, role := "") -> ShaderMaterial:
	if source == null:
		return null
	source = BModels.plain(source)       # (new work has not weathered yet)
	if _swaps.has(source):
		return _swaps[source]
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/construct.gdshader")
	m.set_shader_parameter("noise_tex", world.noise_texture)
	m.set_shader_parameter("late", source is ShaderMaterial or (role != "" and not role in STRUCTURE and not role in OPENINGS))
	if source is BaseMaterial3D:
		m.set_shader_parameter("albedo", source.albedo_color)
		m.set_shader_parameter("uv_scale", source.uv1_scale)
		m.set_shader_parameter("uv_offset", source.uv1_offset)
		m.set_shader_parameter("roughness", source.roughness)
		m.set_shader_parameter("metallic", source.metallic)
		m.set_shader_parameter("vertex_tint", source.vertex_color_use_as_albedo)
		if source.albedo_texture != null: m.set_shader_parameter("albedo_tex", source.albedo_texture)
		if source.roughness_texture != null: m.set_shader_parameter("rough_tex", source.roughness_texture)
		if source.normal_enabled and source.normal_texture != null:
			m.set_shader_parameter("normal_tex", source.normal_texture)
			m.set_shader_parameter("normal_scale", source.normal_scale)
			m.set_shader_parameter("has_normal", true)
		if source.emission_enabled:
			var e: Color = source.emission.srgb_to_linear() * source.emission_energy_multiplier
			m.set_shader_parameter("glow", Vector3(e.r, e.g, e.b))
		m.set_shader_parameter("opening", source.emission_enabled or (source.roughness < 0.15 and source.albedo_texture == null))
	elif source is ShaderMaterial and source.shader == preload("res://shaders/props.gdshader"):
		m.set_shader_parameter("surface", 1)
	else:
		return null
	_swaps[source] = m
	return m

## Hands every material back; the building is as districts.gd made it. Called before b.built is set.
func finish(b: Dictionary) -> void:
	for i in range(sites.size() - 1, -1, -1):
		if is_same(sites[i].b, b):
			_close(sites[i], true)
			sites.remove_at(i)
			if b.root.is_visible_in_tree() and world.effects != null and _near(b.root.position):
				_dust(b.root.position + Vector3.UP * 0.8, b.footprint * 0.5, 26)
			return

func _close(s: Dictionary, restore: bool) -> void:
	if restore:
		for row in s.swapped:
			if not is_instance_valid(row[0]): continue
			if row[1] < 0: row[0].material_override = row[2]
			else: row[0].set_surface_override_material(row[1], row[2])
		for mi in s.late:
			if is_instance_valid(mi): mi.visible = true
	if s.kit != null and is_instance_valid(s.kit.node):
		s.kit.node.queue_free()
	s.kit = null

func site_of(b: Dictionary) -> Dictionary:
	for s in sites:
		if is_same(s.b, b): return s
	return {}

func _near(at: Vector3) -> bool:
	return world.camera != null and world.camera.global_position.distance_to(at) < SEEN

func _process(delta: float) -> void:
	if world.get("camera") == null:
		return
	_clock += delta
	for i in range(sites.size() - 1, -1, -1):
		var s: Dictionary = sites[i]
		var b: Dictionary = s.b
		if not is_instance_valid(b.root):
			sites.remove_at(i)
			continue
		if b.dead:
			# Little stood yet: an early site leaves dug ground, not the wreck of a whole building.
			if float(b.progress) < 0.45: b.model.visible = false
			_close(s, false)
			sites.remove_at(i)
			continue
		if b.built:
			_close(s, true)
			sites.remove_at(i)
			continue
		var p := clampf(float(b.progress), 0.0, 1.0)
		if absf(p - float(s.shown)) > 0.0015:
			_level(s, p)
		if b.root.is_visible_in_tree() and _near(b.root.position):
			if s.kit == null: _equip(s)
			_animate(s, p, delta)
	_update_works(delta)

## Sets how far a site has come: the level of the walls, the finished part and what goes with them.
func _level(s: Dictionary, p: float) -> void:
	s.shown = p
	var b: Dictionary = s.b
	var shape := _shape(b)
	var base: float = b.root.global_position.y if b.root.is_inside_tree() else b.root.position.y
	var cut := -10000.0
	if p > SHELL.x:
		cut = base + 0.25 + (shape.top + 0.5) * clampf(inverse_lerp(SHELL.x, SHELL.y, p), 0.0, 1.0)
		if p > SHELL.y:   # masts, chimneys and flags above the roof go up last
			cut = base + lerpf(shape.top + 0.75, shape.peak + 1.0, clampf(inverse_lerp(SHELL.y, 0.8, p), 0.0, 1.0))
	var finish_line := 10000.0
	if p > FINISH.x:
		finish_line = base + lerpf(shape.peak + 1.0, -1.5, clampf(inverse_lerp(FINISH.x, FINISH.y, p), 0.0, 1.0))
	s.cut = cut
	var houses: Array = shape.get("houses", [])
	if houses.size() > 1:
		_level_houses(s, p, base, houses)
	for m in s.mats.values():
		m.set_shader_parameter("cut_y", cut)
		m.set_shader_parameter("finish_y", finish_line)
	for mi in s.late:
		if is_instance_valid(mi): mi.visible = p > 0.85
	var kit = s.kit
	if kit == null:
		return
	kit.ink.set_shader_parameter("cut_y", cut)
	if kit.plot != null: kit.plot.material_override.set_shader_parameter("progress", p)
	if kit.dirt != null:
		kit.dirt.visible = p > 0.0
		kit.dirt.material_override.set_shader_parameter("cover", clampf(p / 0.06, 0.0, 1.0) * (1.0 - smoothstep(0.82, 1.0, p)))
	if kit.scaffold != null:
		kit.scaffold.visible = p > SHELL.x
		# One lift ahead of the walls; struck from the top once the facade under it is done.
		var top: float = floorf((cut - base) / LIFT + 1.6) * LIFT + 0.6
		if p > FINISH.x: top = minf(top, finish_line - base + 1.0)
		kit.scaffold.material_override.set_shader_parameter("cut_y", base + top)
	if kit.crane != null: kit.crane.visible = p > SHELL.x * 0.6 and p < 0.9
	if kit.yard != null: kit.yard.visible = p > 0.015 and p < 0.94
	if kit.digger != null: kit.digger.visible = p > 0.0 and p < DIG_END + 0.05

## Each house of a block has its own turn: they are begun one after another round the block.
func _level_houses(s: Dictionary, p: float, base: float, houses: Array) -> void:
	var b: Dictionary = s.b
	if not s.has("turns"):
		var first := fposmod(b.root.position.x * 0.31 + b.root.position.z * 0.17, TAU)
		var ring := houses.duplicate()
		ring.sort_custom(func(x, y): return fposmod(atan2(x.at.x, x.at.z) - first, TAU) < fposmod(atan2(y.at.x, y.at.z) - first, TAU))
		s.turns = ring
	var cuts := PackedFloat32Array()
	var finishes := PackedFloat32Array()
	var lifts := PackedFloat32Array()
	for row in [cuts, finishes, lifts]: row.resize(Houses.COUNT)
	var last := FINISH.y - ONE_SHELL - ONE_FINISH
	s.cut = -10000.0
	for i in range(s.turns.size()):
		var h: Dictionary = s.turns[i]
		var tall: float = float(h.h) * b.model.scale.y + 1.4
		var start := lerpf(SHELL.x, last, float(i) / float(s.turns.size() - 1))
		var up := clampf((p - start) / ONE_SHELL, 0.0, 1.0)
		var made := clampf((p - start - ONE_SHELL) / ONE_FINISH, 0.0, 1.0)
		cuts[h.id] = base + 0.25 + tall * up if up > 0.0 else -10000.0
		if up >= 1.0: cuts[h.id] = 10000.0
		finishes[h.id] = base + lerpf(tall + 0.5, -1.5, made) if made > 0.0 else 10000.0
		lifts[h.id] = -10000.0
		if p > start and made < 1.0:
			lifts[h.id] = base + minf(floorf(tall * up / LIFT + 1.6) * LIFT + 0.6, tall + 1.5 if made <= 0.0 else lerpf(tall + 1.0, 0.0, made))
		if up > 0.0 and up < 1.0: s.cut = maxf(s.cut, cuts[h.id])
	for m in s.mats.values():
		m.set_shader_parameter("by_house", true)
		m.set_shader_parameter("house_cut", cuts)
		m.set_shader_parameter("house_finish", finishes)
	if s.kit != null:
		s.kit.ink.set_shader_parameter("by_house", true)
		s.kit.ink.set_shader_parameter("house_cut", cuts)
		if s.kit.scaffold != null:
			s.kit.scaffold.material_override.set_shader_parameter("by_house", true)
			s.kit.scaffold.material_override.set_shader_parameter("house_cut", lifts)

# ---------------------------------------------------------------- the outline of a building

func _shape(b: Dictionary) -> Dictionary:
	if b.has("_outline"):
		return b._outline
	var id := "%s:%d:%s:%s" % [b.key, int(b.owner), b.get("block", false), preload("res://scripts/districts.gd").second_block(str(b.key), b.root.position)]
	if not _shape_cache.has(id):
		_shape_cache[id] = outline_of(b.model, str(b.key))
	b._outline = _shape_cache[id]
	return b._outline

## The mass of a building on a CELL grid in the model's own space: {cells: cell -> height, top, peak}. Fences, lamps,
## vehicles and trees in the yard are not part of it; the tallest thing (`peak`) may be.
func outline_of(model: Node3D, _key := "") -> Dictionary:
	var cells := {}
	var peak := 0.5
	var inverse := model.transform.affine_inverse() if model is MeshInstance3D else Transform3D.IDENTITY
	for mi in _meshes(model):
		var xf: Transform3D = Transform3D.IDENTITY if mi == model else BModels._local_transform(mi, model)
		xf = xf if mi != model else inverse * model.transform
		var bounds: AABB = xf * mi.get_aabb()
		peak = maxf(peak, bounds.end.y)
		if bounds.end.y < 1.8: continue
		for i in range(mi.mesh.get_surface_count()):
			var source: Material = mi.mesh.surface_get_material(i)
			if mi.has_meta("architecture") and source != null and not source.resource_name in STRUCTURE: continue
			if not mi.has_meta("architecture") and mi.material_override != null: continue
			var arrays: Array = mi.mesh.surface_get_arrays(i)
			var verts: PackedVector3Array = xf * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)
			var index = arrays[Mesh.ARRAY_INDEX]
			var count: int = index.size() if index != null else verts.size()
			for t in range(0, count - 2, 3):
				var a := verts[index[t]] if index != null else verts[t]
				var c := verts[index[t + 1]] if index != null else verts[t + 1]
				var d := verts[index[t + 2]] if index != null else verts[t + 2]
				var high := maxf(a.y, maxf(c.y, d.y))
				if high < 1.8: continue
				var x0 := minf(a.x, minf(c.x, d.x)); var x1 := maxf(a.x, maxf(c.x, d.x))
				var z0 := minf(a.z, minf(c.z, d.z)); var z1 := maxf(a.z, maxf(c.z, d.z))
				if x1 - x0 < 0.55 and z1 - z0 < 0.55: continue     # a rail, a post, a small fitting
				# (a long sloping triangle would fill its whole box: only faces that are square to the grid or small do)
				if (x1 - x0) * (z1 - z0) > 60.0 and absf((c - a).cross(d - a).normalized().y) < 0.3: continue
				for cx in range(floori((x0 + 0.1) / CELL), floori((x1 - 0.1) / CELL) + 1):
					for cz in range(floori((z0 + 0.1) / CELL), floori((z1 - 0.1) / CELL) + 1):
						var k := Vector2i(cx, cz)
						cells[k] = maxf(float(cells.get(k, 0.0)), high)
	# A lone cell is a mast or a gatepost, not a building.
	for k in cells.keys():
		var friends := 0
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if cells.has(k + d): friends += 1
		if friends == 0: cells.erase(k)
	var top := 0.0
	var heights: Array = cells.values()
	heights.sort()
	if not heights.is_empty(): top = heights[int((heights.size() - 1) * 0.94)]
	if top < 1.0: top = minf(peak, 6.0)
	var houses := Houses.read(model, model)
	return {"cells": cells, "top": top, "peak": maxf(peak, top), "houses": houses}

## Tube scaffolding round an outline: standards, ledgers, plank decks every LIFT, braces, a guard rail and netting on some
## bays. One vertex-coloured mesh; the shader shows it up to the lift the work has reached.
## `sparse` leaves gaps, for a building that is only being mended.
func scaffold_mesh(shape: Dictionary, sparse := false) -> ArrayMesh:
	var houses: Array = shape.get("houses", [])
	if houses.size() > 1:
		return houses_scaffold(houses, sparse)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bays := 0
	var cells: Dictionary = shape.cells
	var large := _large_blocks(cells)
	for k in cells:
		if not large.has(k): continue      # (sheds and gatehouses are put up without any)
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if cells.has(k + d): continue
			var height: float = minf(float(cells[k]), float(shape.top) + 0.4)
			if height < maxf(2.4, float(shape.top) * 0.55) or bays > 90: continue
			if sparse and posmod(floori(k.x / 2.0) * 5 + floori(k.y / 2.0) * 3 + d.x + d.y * 2, 5) > 1: continue
			bays += 1
			var n := Vector3(d.x, 0, d.y)
			var along := Vector3(-n.z, 0, n.x)
			var middle := Vector3((k.x + 0.5) * CELL, 0, (k.y + 0.5) * CELL) + n * CELL * 0.5
			_bay(st, middle, along, n, CELL, height, k)
	return st.commit() if bays > 0 else null

## The same along the street and yard fronts of a block's houses, each in its own (its alpha says whose it is:
## shaders/house.gdshaderinc).
func houses_scaffold(houses: Array, sparse := false) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bays := 0
	for h in houses:
		if float(h.h) < 2.4 or (sparse and posmod(int(h.id), 3) != 0): continue
		var count := maxi(1, roundi(float(h.w) / 1.7))
		var wide: float = float(h.w) / count
		for side in [1.0, -1.0]:
			var n := Vector3(0, 0, side).rotated(Vector3.UP, float(h.yaw))
			var along := Vector3(-n.z, 0, n.x)
			for i in range(count):
				bays += 1
				_bay(st, Vector3(h.at.x, 0, h.at.z) + n * float(h.d) * 0.5 + along * (i + 0.5 - count * 0.5) * wide, along, n, wide, float(h.h), Vector2i(int(h.id) * 3 + i, int(side)), 1.0 - int(h.id) * 8.0 / 255.0)
	return st.commit() if bays > 0 else null

## One bay of scaffolding, `width` along the wall from `middle`, `n` out of it.
func _bay(st: SurfaceTool, middle: Vector3, along: Vector3, n: Vector3, width: float, height: float, k: Vector2i, whose := 1.0) -> void:
	var tube := Color(0.74, 0.75, 0.74, whose)
	var clamp_tint := Color(0.86, 0.62, 0.22, whose)
	var out := 0.42
	var wide := 0.85
	var a := middle - along * width * 0.5
	var c := middle + along * width * 0.5
	var lifts := ceili(height / LIFT)
	var tall := lifts * LIFT + 1.0
	for p in [a, c]:
		_bar(st, p + n * (out + wide), p + n * (out + wide) + Vector3.UP * tall, 0.045, tube)
		_bar(st, p + n * out, p + n * out + Vector3.UP * (tall - 1.0), 0.04, tube)
	for l in range(1, lifts + 1):
		var y := Vector3.UP * l * LIFT
		_bar(st, a + n * (out + wide) + y, c + n * (out + wide) + y, 0.035, tube)
		_bar(st, a + n * (out + wide) + y + Vector3.UP * 0.95, c + n * (out + wide) + y + Vector3.UP * 0.95, 0.03, clamp_tint)
		_bar(st, a + n * out + y, a + n * (out + wide) + y, 0.035, tube)
		var wood := Color(0.80, 0.68, 0.50).darkened(fmod(absf(k.x * 3.7 + k.y * 1.9 + l), 1.0) * 0.28)
		wood.a = whose
		_slab(st, middle + n * (out + wide * 0.5) + y + Vector3.UP * 0.05, along * width * 0.5, n * wide * 0.46, 0.05, wood)
		if posmod(k.x + k.y + l, 3) == 0:
			_bar(st, a + n * (out + wide) + y - Vector3.UP * LIFT, c + n * (out + wide) + y, 0.03, tube)
		if posmod(k.x * 5 + k.y * 3 + l * 7, 13) < 2:   # debris netting
			_slab(st, middle + n * (out + wide + 0.05) + y - Vector3.UP * LIFT * 0.5, along * width * 0.49, Vector3.UP * LIFT * 0.48, 0.02, Color(0.36, 0.60, 0.52, whose))

## The cells that belong to a block of at least 40% the size of the largest one.
func _large_blocks(cells: Dictionary) -> Dictionary:
	var blocks := []
	var seen := {}
	for first in cells:
		if seen.has(first): continue
		var block := [first]
		seen[first] = true
		var i := 0
		while i < block.size():
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var n: Vector2i = block[i] + d
				if cells.has(n) and not seen.has(n):
					seen[n] = true
					block.append(n)
			i += 1
		blocks.append(block)
	var most := 0
	for block in blocks: most = maxi(most, block.size())
	var out := {}
	for block in blocks:
		if block.size() >= most * 0.4:
			for k in block: out[k] = true
	return out

func _bar(st: SurfaceTool, a: Vector3, b: Vector3, r: float, colour: Color) -> void:
	var up := (b - a).normalized()
	var side := up.cross(Vector3.RIGHT if absf(up.x) < 0.8 else Vector3.UP).normalized() * r
	var front := up.cross(side).normalized() * r
	var ring := [side, front, -side, -front]
	st.set_color(colour)
	for i in range(4):
		var p: Vector3 = ring[i]
		var q: Vector3 = ring[(i + 1) % 4]
		st.set_normal((p + q).normalized())
		for v in [a + p, b + p, a + q, b + p, b + q, a + q]: st.add_vertex(v)

func _slab(st: SurfaceTool, at: Vector3, u: Vector3, v: Vector3, half: float, colour: Color) -> void:
	var n := u.cross(v).normalized()
	st.set_color(colour)
	for s in [1.0, -1.0]:
		var o: Vector3 = at + n * half * s
		st.set_normal(n * s)
		var face := [o - u - v, o + u - v, o + u + v, o - u - v, o + u + v, o - u + v]
		if s > 0.0: face.reverse()     # (clockwise from outside: Godot's front)
		for p in face: st.add_vertex(p)
	for e in [[u, v], [-u, v], [v, u], [-v, u]]:
		var c: Vector3 = at + e[0]
		var edge: Vector3 = e[1]
		st.set_normal((e[0] as Vector3).normalized())
		var rim := [c - edge - n * half, c + edge - n * half, c + edge + n * half, c - edge - n * half, c + edge + n * half, c - edge + n * half]
		if edge.cross(n).dot(e[0]) > 0.0: rim.reverse()
		for p in rim: st.add_vertex(p)

# ---------------------------------------------------------------- what stands on the site

func _part(piece: String) -> Node3D:
	return BModels.build_blender(piece) if BModels.has_blender(piece) else null

## Puts the digger, the crane, the materials and the scaffolding on a site, the first time it is seen.
func _equip(s: Dictionary) -> void:
	var b: Dictionary = s.b
	var node := Node3D.new()
	b.root.add_child(node)
	var kit := {"node": node, "ink": _plan_material.duplicate(), "plan": [], "plot": null, "dirt": null, "scaffold": null, "crane": null, "yard": null, "digger": null, "dust": null, "sparks": null}
	s.kit = kit
	var wet: bool = b.def.get("water", false)
	var shape := _shape(b)
	var turned := Basis(Vector3.UP, b.model.rotation.y)
	if int(b.owner) == 0:
		var plan := Node3D.new()
		node.add_child(plan)
		for mi in _meshes(b.model):
			if mi in s.late or (mi.get_aabb().size.y < 0.4 and mi != b.model): continue
			var copy := MeshInstance3D.new()
			copy.mesh = mi.mesh
			copy.material_override = kit.ink
			copy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			copy.transform = b.model.transform if mi == b.model else b.model.transform * BModels._local_transform(mi, b.model)
			plan.add_child(copy)
			kit.plan.append(copy)
		if not wet:
			kit.plot = plot_mesh(b.root.position, plot_corners(b.key, b.footprint), _plot_material.duplicate())
			node.add_child(kit.plot)
	if not wet and not (shape.cells as Dictionary).is_empty():
		var mesh := scaffold_mesh(shape)
		if mesh != null:
			kit.scaffold = MeshInstance3D.new()
			kit.scaffold.mesh = mesh
			kit.scaffold.material_override = _pole_material.duplicate()
			kit.scaffold.transform = Transform3D(turned)
			node.add_child(kit.scaffold)
	if b.has("pad"):
		kit.dirt = MeshInstance3D.new()
		kit.dirt.mesh = b.pad.mesh
		kit.dirt.position = b.pad.position + Vector3.UP * 0.035
		kit.dirt.material_override = _dirt_material.duplicate()
		kit.dirt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(kit.dirt)
	if not wet:
		var free := _free_sides(shape, b)
		var reach: float = world.logistics.radius * 0.70 if b.has("pad") else b.footprint * 0.62 + 2.0
		kit.digger = _digger(node, _spot(b, free[0], reach), free[0] + PI)
		kit.yard = Node3D.new()
		node.add_child(kit.yard)
		for i in range(2 if b.has("pad") else 1):
			var pile := _part("site_yard_a" if i == 0 else "site_yard_b")
			if pile == null: continue
			pile.position = _spot(b, free[1 + i], reach)
			pile.rotation.y = free[1 + i]
			kit.yard.add_child(pile)
		if float(shape.top) > 4.2 and b.has("pad"):
			kit.crane = _crane(node, _spot(b, free[3], reach * 0.95), float(shape.top), kit)
	kit.dust = _puffs(node, Color(0.55, 0.47, 0.37, 0.34), 1.7, 14, 1.5)
	kit.sparks = _sparks(node)
	_level(s, float(s.shown))

func _spot(b: Dictionary, angle: float, reach: float) -> Vector3:
	var p := Vector3(sin(angle), 0, cos(angle)) * reach
	var ground: float = world.height_at(b.root.position.x + p.x, b.root.position.z + p.z) - b.root.position.y
	p.y = maxf(ground, 0.12) if b.has("pad") else ground
	return p

## The six sides of the plot, the emptiest first (radians, 0 = the +z side): where machines and materials can stand.
func _free_sides(shape: Dictionary, b: Dictionary) -> Array:
	var sides := []
	for k in range(6):
		var angle := TAU / 6.0 * k + TAU / 12.0
		var dir := Vector2(sin(angle - b.model.rotation.y), cos(angle - b.model.rotation.y))
		var full := 0.0
		for c in shape.cells:
			var p := Vector2((c.x + 0.5) * CELL, (c.y + 0.5) * CELL)
			if p.length() > 3.0 and p.normalized().dot(dir) > 0.87: full += p.length()
		sides.append([full + 0.01 * k, angle])
	sides.sort_custom(func(x, y): return x[0] < y[0])
	return sides.map(func(row): return row[1])

func _digger(parent: Node3D, at: Vector3, face: float) -> Node3D:
	var tracks := _part("site_digger_tracks")
	if tracks == null: return null
	tracks.position = at
	tracks.rotation.y = face
	var house := _part("site_digger_house")
	house.name = "House"
	house.position.y = 0.76
	tracks.add_child(house)
	var boom := _part("site_digger_boom")
	boom.name = "Boom"
	boom.position = Vector3(0.1, 0.55, 0.75)
	house.add_child(boom)
	var stick := _part("site_digger_stick")
	stick.name = "Stick"
	stick.position = Vector3(0, 1.55, 2.35)
	boom.add_child(stick)
	tracks.set_meta("home", at)
	tracks.set_meta("face", face)
	parent.add_child(tracks)
	return tracks

func _crane(parent: Node3D, at: Vector3, top: float, kit: Dictionary) -> Node3D:
	var foot := _part("site_crane_foot")
	if foot == null: return null
	foot.position = at
	var height := 0.3
	while height < top + 4.5:
		var mast := _part("site_crane_mast")
		mast.position.y = height
		foot.add_child(mast)
		height += 2.0
	var head := _part("site_crane_top")
	head.name = "Head"
	head.position.y = height
	foot.add_child(head)
	var load := _part("site_crane_load")
	load.name = "Load"
	head.add_child(load)
	var rope := MeshInstance3D.new()
	var line := CylinderMesh.new()
	line.top_radius = 0.025; line.bottom_radius = 0.025; line.height = 1.0; line.radial_segments = 5; line.rings = 1
	rope.mesh = line
	rope.material_override = BModels.blend_material("dark")
	rope.name = "Rope"
	head.add_child(rope)
	kit.crane_height = height
	kit.crane_face = atan2(-at.x, -at.z)
	parent.add_child(foot)
	return foot

## One material for the dust of every site and one for the sparks, kept for good: made and freed with each site, the graphics
## card built their programs anew every time a building was begun, and the game stood still for it.
static var _puff_look: StandardMaterial3D
static func puff_material() -> StandardMaterial3D:
	if _puff_look == null:
		_puff_look = StandardMaterial3D.new()
		_puff_look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_puff_look.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		_puff_look.vertex_color_use_as_albedo = true
		_puff_look.albedo_texture = preload("res://scripts/effects.gd").cloud_texture()
	return _puff_look

static var _spark_look: StandardMaterial3D
static func spark_material() -> StandardMaterial3D:
	if _spark_look == null:
		_spark_look = StandardMaterial3D.new()
		_spark_look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_spark_look.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		_spark_look.albedo_color = Color(1.0, 0.72, 0.3)
		_spark_look.emission_enabled = true
		_spark_look.emission = Color(1.0, 0.6, 0.2)
		_spark_look.emission_energy_multiplier = 3.0
	return _spark_look

func _puffs(parent: Node3D, colour: Color, size: float, amount: int, life: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	quad.material = puff_material()
	p.mesh = quad
	p.amount = amount
	p.lifetime = life
	p.emitting = false
	p.local_coords = false
	p.direction = Vector3.UP
	p.spread = 60.0
	p.gravity = Vector3(0.3, 0.25, 0.1)
	p.initial_velocity_min = 0.3
	p.initial_velocity_max = 1.1
	p.damping_min = 0.6
	p.damping_max = 1.0
	p.angle_max = 360.0
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.3
	var ramp := Gradient.new()
	ramp.set_color(0, Color(colour, 0.0))
	ramp.add_point(0.2, colour)
	ramp.set_color(ramp.get_point_count() - 1, Color(colour, 0.0))
	p.color_ramp = ramp
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(p)
	return p

func _sparks(parent: Node3D) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(0.07, 0.07)
	quad.material = spark_material()
	p.mesh = quad
	p.amount = 16
	p.lifetime = 0.55
	p.explosiveness = 0.25
	p.emitting = false
	p.local_coords = false
	p.direction = Vector3.UP
	p.spread = 70.0
	p.gravity = Vector3(0, -9.0, 0)
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 3.2
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(p)
	return p

## A single cloud of dust that removes itself: the last of the scaffolding coming down.
func _dust(at: Vector3, reach: float, amount: int) -> void:
	var p := _puffs(self, Color(0.62, 0.56, 0.48, 0.32), 2.6, amount, 1.9)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(reach, 0.4, reach)
	p.one_shot = true
	p.explosiveness = 0.85
	p.position = at
	p.emitting = true
	get_tree().create_timer(4.0).timeout.connect(p.queue_free)

## What is being done at this point of the work, in words (the selection card).
static func stage_name(p: float) -> String:
	if p <= 0.0: return "waiting for workers"
	if p < 0.12: return "digging the foundations"
	if p < SHELL.y: return "raising the walls"
	if p < FINISH.x + 0.06: return "roof and fittings"
	return "finishing the facade"

## Is anyone at work: a crew on site, or a rival's own building.
static func busy(b: Dictionary) -> bool:
	return int(b.get("builders", 0)) > 0 or b.get("ai_build", false)

func _animate(s: Dictionary, p: float, delta: float) -> void:
	var b: Dictionary = s.b
	var kit: Dictionary = s.kit
	var on := busy(b)
	if on: s.run += delta          # machines stop with the crew
	var t: float = s.run + s.phase
	if kit.digger != null and kit.digger.visible:
		_dig(kit.digger, t, clampf(inverse_lerp(DIG_END, DIG_END + 0.05, p), 0.0, 1.0))
	if kit.crane != null and kit.crane.visible:
		var head: Node3D = kit.crane.get_node("Head")
		head.rotation.y = kit.crane_face + sin(t * 0.23) * 0.75
		var out := 6.0 + sin(t * 0.31 + 1.0) * 2.4
		var level: float = clampf(float(s.cut) - b.root.global_position.y, 0.5, 40.0) + 2.4
		var drop: float = maxf(1.2, float(kit.crane_height) + kit.crane.position.y - level - (sin(t * 0.47) * 0.5 + 0.5) * 1.6)
		var load: Node3D = head.get_node("Load")
		load.position = Vector3(0, 0.45 - drop, out)
		load.rotation.y = sin(t * 0.7) * 0.4
		var rope: MeshInstance3D = head.get_node("Rope")
		rope.position = Vector3(0, 0.45 - drop * 0.5, out)
		rope.scale.y = drop
	var digging: bool = on and p < DIG_END and kit.digger != null
	kit.dust.emitting = digging and fposmod(t, 6.0) < 2.2
	if digging:
		kit.dust.position = kit.digger.position + Vector3(0, 0.3, 0) + Vector3(sin(kit.digger.rotation.y), 0, cos(kit.digger.rotation.y)) * 3.4
	# A welder's sparks up at the level being built, moving to another bay now and then.
	var welding: bool = on and p > 0.2 and p < 0.8 and fposmod(t * 0.7, 5.0) < 1.6
	if welding and not kit.sparks.emitting:
		var cells: Array = (_shape(b).cells as Dictionary).keys()
		if not cells.is_empty():
			var c: Vector2i = cells[_rng.randi() % cells.size()]
			var at := Vector3((c.x + 0.5) * CELL, 0, (c.y + 0.5) * CELL).rotated(Vector3.UP, b.model.rotation.y)
			at.y = minf(float(s.cut) - b.root.global_position.y, float(_shape(b).cells[c])) + 0.15
			kit.sparks.position = at
	kit.sparks.emitting = welding

## One stroke of the excavator in six seconds: reach, dig, lift, swing, tip and back. `leaving` drives it off the plot.
func _dig(digger: Node3D, t: float, leaving: float) -> void:
	var house: Node3D = digger.get_node("House")
	var boom: Node3D = house.get_node("Boom")
	var stick: Node3D = boom.get_node("Stick")
	# (boom and stick angles, swing) at each beat of the stroke
	const BEATS := [[0.52, -0.55, 0.0], [0.72, -0.1, 0.0], [0.62, 0.45, 0.0], [0.05, 0.55, 0.0], [0.0, 0.5, 1.5], [0.05, -0.45, 1.6], [0.1, -0.35, 0.1]]
	var u := fposmod(t, 6.0) / 6.0 * BEATS.size()
	var i := int(u)
	var f := smoothstep(0.0, 1.0, u - i)
	var a: Array = BEATS[i]
	var c: Array = BEATS[(i + 1) % BEATS.size()]
	if leaving > 0.0: a = BEATS[4]; c = BEATS[4]
	boom.rotation.x = lerpf(a[0], c[0], f)
	stick.rotation.x = lerpf(a[1], c[1], f)
	house.rotation.y = lerpf(a[2], c[2], f) * (1.0 - leaving)
	var home: Vector3 = digger.get_meta("home")
	digger.position = home * (1.0 + 0.55 * leaving)
	digger.position.y = home.y
	digger.rotation.y = float(digger.get_meta("face")) + PI * smoothstep(0.0, 0.3, leaving)

# ---------------------------------------------------------------- plots and plans

func plot_corners(key: String, footprint: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	if world.is_district(key):
		for k in range(6):
			var a := deg_to_rad(30.0 + 60.0 * k)
			out.append(Vector2(cos(a), sin(a)) * float(world.logistics.radius) * 0.93)
	else:
		var h := footprint * 0.56
		out = PackedVector2Array([Vector2(h, h), Vector2(-h, h), Vector2(-h, -h), Vector2(h, -h)])
	return out

## The marked edge of a plot at `at`, lying on the ground; with `front` an arrow shows which way the building faces.
func plot_mesh(at: Vector3, corners: PackedVector2Array, material: Material, front := INF) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := corners.size()
	var steps := 8
	var ground := func(p: Vector2) -> Vector3:
		return Vector3(p.x, maxf(world.height_at(at.x + p.x, at.z + p.y), float(world.map.seaLevel)) - at.y + 0.3, p.y)
	for k in range(n):
		for i in range(steps):
			var p := corners[k].lerp(corners[(k + 1) % n], float(i) / steps)
			var q := corners[k].lerp(corners[(k + 1) % n], float(i + 1) / steps)
			var u0 := (k + float(i) / steps) / n
			var u1 := (k + float(i + 1) / steps) / n
			var rows := [[p, u0, 0.0], [q, u1, 0.0], [q * 0.955, u1, 1.0], [p, u0, 0.0], [q * 0.955, u1, 1.0], [p * 0.955, u0, 1.0]]
			for row in rows:
				st.set_uv(Vector2(row[1], row[2]))
				st.add_vertex(ground.call(row[0]))
	if front != INF:
		var dir := Vector2(sin(front), cos(front))
		var side := Vector2(dir.y, -dir.x)
		var reach := corners[0].length()
		for j in range(2):
			var tip := dir * (reach * 1.1 + 1.5 - j * 1.1)
			for s in [1.0, -1.0]:
				var wing: Vector2 = tip - dir * 1.3 + side * 1.7 * s
				var rows := [[tip, 0.0], [wing, 0.0], [wing - dir * 0.75, 1.0], [tip, 0.0], [wing - dir * 0.75, 1.0], [tip - dir * 0.75, 1.0]]
				for row in rows:
					st.set_uv(Vector2(-1.0, row[1]))
					st.add_vertex(ground.call(row[0]))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

## The preview that follows the mouse: the building's own model as a plan, its plot and its front.
func make_ghost(key: String, at := Vector3.ZERO) -> Node3D:
	var ghost := Node3D.new()
	var body := Node3D.new()
	body.name = "Body"
	ghost.add_child(body)
	var d = world.districts
	if world.is_district(key) and key in d.BLENDER_MADE:
		d.owner = 0
		d.site = at
		d.main_building(key, body, world.footprint_of(key))
	else:
		body.add_child(world.building_model(key, 0, 0))
	var plan: ShaderMaterial = _plan_material.duplicate()
	plan.set_shader_parameter("strength", 2.4)
	var plot: ShaderMaterial = _plot_material.duplicate()
	for mi in body.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = plan
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ghost.set_meta("plan", plan)
	ghost.set_meta("plot", plot)
	ghost.set_meta("key", key)
	ghost.set_meta("block", world.districts.second_block(key, at))
	return ghost

func colour_ghost(ghost: Node3D, colour: Color) -> void:
	for id in ["plan", "plot"]:
		if ghost.has_meta(id): (ghost.get_meta(id) as ShaderMaterial).set_shader_parameter("ink", colour)

## Lays the preview at its place and turn; the plot is drawn again only when either changes.
func lay_ghost(ghost: Node3D, turn: int) -> void:
	if not ghost.has_meta("key"): return
	var key: String = ghost.get_meta("key")
	var body: Node3D = ghost.get_node("Body")
	var yaw := TAU / 6.0 * turn
	var stamp := "%.1f,%.1f,%d" % [ghost.position.x, ghost.position.z, turn]
	if ghost.get_meta("stamp", "") == stamp: return
	ghost.set_meta("stamp", stamp)
	if world.is_district(key) and world.districts.second_block(key, ghost.position) != ghost.get_meta("block", false):
		# Another of the two blocks stands on this hex: show that one.
		var other := make_ghost(key, ghost.position)
		var fresh: Node3D = other.get_node("Body")
		other.remove_child(fresh)
		for mi in fresh.find_children("*", "MeshInstance3D", true, false): mi.material_override = ghost.get_meta("plan")
		ghost.remove_child(body)
		body.queue_free()
		ghost.add_child(fresh)
		body = fresh
		ghost.set_meta("block", other.get_meta("block"))
		other.free()
	body.rotation.y = yaw + TAU / 6.0 * world.districts.block_turn(key, ghost.position)
	if world.is_district(key):
		body.position.y = world.districts.floor_height(ghost.position) - ghost.position.y
		if key in ["port", "shipyard", "fishingWharf"]:
			var sea = world.water_near(ghost.position)
			if sea != null: body.rotation.y = atan2(sea.x - ghost.position.x, sea.z - ghost.position.z)
	var old := ghost.get_node_or_null("Plot")
	if old != null:
		ghost.remove_child(old)
		old.queue_free()
	if world.building_defs.get(key, {}).get("water", false): return
	var plot := plot_mesh(ghost.position, plot_corners(key, world.footprint_of(key)), ghost.get_meta("plot"), yaw if can_turn(world, key) else INF)
	plot.name = "Plot"
	ghost.add_child(plot)

# ---------------------------------------------------------------- defence lines

## Shows the pieces a defence line from `from` to `to` would have (fortifications.gd places them the same way).
func preview_line(from: Vector3, to: Vector3, kind: String, cost: float, spacing: float, width: float, most := 20, piece := "") -> void:
	if _line == null:
		_line = Node3D.new()
		_line.top_level = true
		var pieces := MultiMeshInstance3D.new()
		pieces.name = "Pieces"
		pieces.multimesh = MultiMesh.new()
		pieces.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		pieces.multimesh.mesh = BoxMesh.new()
		var ink: ShaderMaterial = _plan_material.duplicate()
		ink.set_shader_parameter("strength", 1.7)
		pieces.material_override = ink
		pieces.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_line.add_child(pieces)
		var label := Label3D.new()
		label.name = "Label"
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.no_depth_test = true
		label.fixed_size = true
		label.pixel_size = 0.0011
		label.font_size = 30
		label.outline_size = 10
		_line.add_child(label)
		add_child(_line)
	var a := Vector2(from.x, from.z)
	var b := Vector2(to.x, to.z)
	var gap := a.distance_to(b)
	var count := clampi(int(floorf(gap / spacing)) + 1, 1, most)
	var dir := (b - a).normalized() if gap > 0.2 else Vector2(1, 0)
	var basis := Basis(Vector3.UP, atan2(dir.x, dir.y) + PI * 0.5)
	var money: float = world.economy.res.get("money", 0.0)
	var afford := count if cost <= 0.0 else mini(count, int(money / cost))
	var mm: MultiMesh = (_line.get_node("Pieces") as MultiMeshInstance3D).multimesh
	(mm.mesh as BoxMesh).size = Vector3(width, 0.9, 1.6)
	mm.instance_count = 20
	mm.visible_instance_count = afford
	for i in range(afford):
		var p: Vector2 = preload("res://scripts/fortifications.gd").spot_on(a, b, i, count, piece) if piece != "" else a.lerp(b, 0.0 if count == 1 else float(i) / float(count - 1))
		mm.set_instance_transform(i, Transform3D(basis, Vector3(p.x, world.height_at(p.x, p.y) + 0.45, p.y)))
	var short := afford < count
	((_line.get_node("Pieces") as MultiMeshInstance3D).material_override as ShaderMaterial).set_shader_parameter("ink", BAD if afford == 0 else (SWAP if short else GOOD))
	var label: Label3D = _line.get_node("Label")
	label.text = "%d × %s · $%d" % [count, kind, int(cost * count)] + ("\nmoney for %d" % afford if short else "")
	label.modulate = SWAP if short else Color(0.93, 1.0, 0.94)
	label.position = Vector3(to.x, world.height_at(to.x, to.z) + 3.2, to.z)
	_line.visible = true

func hide_line() -> void:
	if _line != null: _line.visible = false

# ---------------------------------------------------------------- mending by hand

static func needs_repair(b) -> bool:
	return b != null and b.get("is_building", false) and b.built and not b.dead and float(b.hp) < float(b.max_hp)

## Workers sent to a damaged building of yours: it is mended faster for each of them, inside scaffolding.
func order_repair(workers: Array, b: Dictionary) -> int:
	var crew: Array = workers.filter(func(u): return not u.dead and u.key == "worker" and u.owner == b.owner)
	for i in range(crew.size()):
		world.order_move([crew[i]], world.approach_point(b, crew[i].node.position, i))
		crew[i].repair_site = b      # (after the move order, which clears it)
		crew[i].repair_tries = 0
	if not crew.is_empty():
		b.repairing = true
		if b.owner == 0:
			world.hud.notice("%d worker%s sent to repair the %s." % [crew.size(), "" if crew.size() == 1 else "s", b.def.name])
	return crew.size()

## How much faster than the building's own staff the crew at `b` mends it (repairs.gd).
static func repair_rate(b: Dictionary) -> float:
	return 1.0 + mini(int(b.get("repair_crew", 0)), 4)

func _update_works(delta: float) -> void:
	for i in range(works.size() - 1, -1, -1):
		var job: Dictionary = works[i]
		if job.b.dead or int(job.b.get("repair_crew", 0)) == 0 or not is_instance_valid(job.b.root):
			if is_instance_valid(job.node): job.node.queue_free()
			works.remove_at(i)

## The crews' own clock (world.update_construction): who has arrived, who is done and what is next.
func update_repairs(delta: float) -> void:
	_repair_clock -= delta
	if _repair_clock > 0.0: return
	_repair_clock = 0.25
	var crews := []
	for u in world.units:
		var b = u.get("repair_site")
		if b == null: continue
		if u.dead or b.dead:
			u.erase("repair_site")
			continue
		if not needs_repair(b):
			u.erase("repair_site")
			u.clip = ""
			world.animate(u, false)
			var next = _next_damaged(u)
			if next != null: order_repair([u], next)
			continue
		if u.target != null: continue
		var at: Vector3 = b.root.position
		if Vector2(u.node.position.x - at.x, u.node.position.z - at.z).length() > 30.0:
			u.repair_tries = int(u.get("repair_tries", 0)) + 1
			if u.repair_tries > 5:
				u.erase("repair_site")
				if u.owner == 0: world.hud.notice("Workers cannot reach the %s to repair it." % b.def.name)
			else:
				var tries: int = u.repair_tries
				world.order_move([u], world.approach_point(b, u.node.position, tries))
				u.repair_site = b
				u.repair_tries = tries
			continue
		b.repairing = true
		if u.clip != u.work_clip and u.work_clip != "":
			u.player.play(u.work_clip, 0.2)
			u.player.speed_scale = 1.0
			u.clip = u.work_clip
		u.heading = atan2(at.x - u.node.position.x, at.z - u.node.position.z)
		world.place_on_ground(u, u.node.position)
		var row = null
		for c in crews:
			if is_same(c[0], b): row = c
		if row == null: crews.append([b, 1])
		else: row[1] += 1
	for job in works: job.b.repair_crew = 0
	for c in crews:
		c[0].repair_crew = c[1]
		if not works.any(func(job): return is_same(job.b, c[0])):
			works.append({"b": c[0], "node": _repair_scaffold(c[0])})

func _next_damaged(u: Dictionary):
	var best = null
	var best_d := REPAIR_SEARCH
	for b in world.buildings:
		if b.owner != u.owner or not needs_repair(b): continue
		var d: float = u.node.position.distance_to(b.root.position)
		if d < best_d:
			best_d = d
			best = b
	return best

## Scaffolding round one house of a block that is being raised again (houses.gd), and how high it has been put up.
func house_scaffold(b: Dictionary, id: int) -> Node3D:
	var mesh := houses_scaffold(_shape(b).get("houses", []).filter(func(h): return int(h.id) == id))
	if mesh == null: return null
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = _pole_material.duplicate()
	node.rotation.y = b.model.rotation.y
	b.root.add_child(node)
	return node

func raise_scaffold(node: MeshInstance3D, b: Dictionary, level: float) -> void:
	node.material_override.set_shader_parameter("cut_y", b.root.global_position.y + floorf(level / LIFT + 1.6) * LIFT + 0.6)

func _repair_scaffold(b: Dictionary) -> Node3D:
	var node := MeshInstance3D.new()
	var shape := _shape(b)
	var mesh := scaffold_mesh(shape, true) if not b.def.get("water", false) else null
	if mesh != null:
		node.mesh = mesh
		node.material_override = _pole_material.duplicate()
		node.rotation.y = b.model.rotation.y
	b.root.add_child(node)
	if mesh != null:
		node.material_override.set_shader_parameter("cut_y", node.global_position.y + float(shape.top) + 3.0)
	return node

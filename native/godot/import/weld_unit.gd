@tool
extends EditorScenePostImport
## Welds a unit's model as it is imported (set as the import script of assets/art/vehicles, aircraft, ships and blender/people): all
## that moves together becomes one mesh of one surface, with each vertex's material role in CUSTOM0.x (scripts/welded.gd). The nodes
## the game turns, slides or looks for keep their names and places; the far-off copy (LOD1), whose wheels never turn, welds them too.
const Welded := preload("res://scripts/welded.gd")
## What the game moves on its own: running_gear.gd, robot_legs.gd, craft.gd, world.gd (turret, gun, radar), war_tools.gd (deck planes), air_looks.gd (wheels that fold).
const TURNS := ["Turret", "Radar", "Rotor_Main", "Rotor_Tail", "Fenestron", "Propeller", "Track_", "Leg_", "Shin_", "DeckPlane", "Gear"]
const NEAR_ONLY := ["Hull", "Fuselage", "Gun", "Wheel_", "Sprocket_", "Idler_", "Roller_"]     # these stay still on the far-off copy
## Drawn in bands of two materials (craft_models.gd BANDED), one of them hidden: left as they are.
const LEAVE := ["loiterer", "shahed", "harop", "seaDrone"]
const SMOOTH_STEPS := 6                # how many coarser levels a welded surface keeps

var roles: Array
var failed := ""

func _post_import(scene: Node) -> Object:
	var file := get_source_file().get_file().get_basename()
	if file.get_slice("__", 0) in LEAVE:
		return scene
	var people := get_source_file().contains("/people/")
	roles = Welded.PEOPLE_ROLES if people else Welded.UNIT_ROLES
	if people:
		for rig in scene.find_children("*", "Skeleton3D", true, false):
			_weld_rig(rig, scene)
	else:
		for group in scene.get_children():
			if group is MeshInstance3D: _weld_one(group)             # the wreck: a single mesh of several materials
			elif group.name in ["LOD0", "LOD1"]: _weld_group(group, scene, group.name == "LOD0")
		_share_twins(scene)
	if failed != "":
		push_error("weld_unit: %s: %s" % [file, failed])
	return scene

func _is_pivot(node: Node, near: bool) -> bool:
	var name := str(node.name).trim_suffix("_LOD1")
	if name.ends_with("_Mesh"): return false
	for t in TURNS + (NEAR_ONLY if near else []):
		if name == t or (t.ends_with("_") and name.begins_with(t)) or (name.begins_with(t) and name.substr(t.length()).trim_prefix("_").is_valid_int()): return true
	return false

func _weld_group(group: Node3D, scene: Node, near: bool) -> void:
	var pivots := {group: []}
	_collect(group, group, Transform3D.IDENTITY, pivots, near)
	var keep := {}
	for node in group.find_children("*", "Node3D", true, false):
		if node.get_child_count() == 0 or pivots.has(node): keep[node] = true
	for pivot in pivots:
		var parts: Array = pivots[pivot]                             # [mesh instance, where it stands from the pivot]
		if parts.is_empty(): continue
		if parts.size() == 1:
			_weld_one(parts[0][0])
			continue
		var kept: MeshInstance3D = parts[0][0]
		for p in parts:
			if p[0].get_parent() == pivot:
				kept = p[0]                                          # its own mesh, not a fitting's
				break
		var meshes := parts.map(func(p): return [p[0].mesh, p[1]])
		var made := weld(meshes)
		if made == null: continue
		if kept.get_parent() != pivot:
			kept.owner = null
			kept.reparent(pivot, false)
			kept.owner = scene
		kept.transform = Transform3D.IDENTITY
		kept.mesh = made
		for p in parts:
			if p[0] != kept:
				p[0].get_parent().remove_child(p[0])
				p[0].free()
	_prune(group, keep)

func _collect(node: Node, pivot: Node3D, at: Transform3D, pivots: Dictionary, near: bool) -> void:
	for child in node.get_children():
		if not child is Node3D: continue
		var here: Transform3D = at * child.transform
		if _is_pivot(child, near):
			pivots[child] = []
			_collect(child, child, Transform3D.IDENTITY, pivots, near)
			continue
		if child is MeshInstance3D and child.mesh != null: pivots[pivot].append([child, here])
		_collect(child, pivot, here, pivots, near)

## Takes away the holders whose mesh has gone into another. `keep`: the markers, which never held anything (the muzzle, the waterline).
func _prune(node: Node, keep: Dictionary) -> void:
	for child in node.get_children():
		_prune(child, keep)
		if child.get_child_count() == 0 and not child is MeshInstance3D and not keep.has(child):
			node.remove_child(child)
			child.free()

func _weld_one(mi: MeshInstance3D) -> void:
	var made := weld([[mi.mesh, Transform3D.IDENTITY]])
	if made != null: mi.mesh = made

func _weld_rig(rig: Skeleton3D, scene: Node) -> void:
	var parts: Array = rig.get_children().filter(func(c): return c is MeshInstance3D and c.mesh != null and c.skin != null)
	if parts.size() < 2: return
	var kept: MeshInstance3D = parts[0]
	for p in parts:
		if p.transform != kept.transform or not _same_skin(p.skin, kept.skin):
			failed = "the parts of the figure do not share one skin"
			return
	var made := weld(parts.map(func(p): return [p.mesh, Transform3D.IDENTITY]))
	if made == null: return
	kept.mesh = made
	kept.name = "Figure"
	for p in parts.slice(1):
		rig.remove_child(p)
		p.free()

func _same_skin(a: Skin, b: Skin) -> bool:
	if a.get_bind_count() != b.get_bind_count(): return false
	for i in a.get_bind_count():
		if a.get_bind_bone(i) != b.get_bind_bone(i) or a.get_bind_name(i) != b.get_bind_name(i) or not a.get_bind_pose(i).is_equal_approx(b.get_bind_pose(i)): return false
	return true

## One mesh of one surface from [[mesh, transform], ...]; null (and `failed` set) when a surface cannot be taken in.
func weld(parts: Array) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var colours := PackedColorArray()
	var uvs := PackedVector2Array()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var marks := PackedByteArray()
	var pieces := []                                                 # [first vertex, full indices, [[edge length, indices], ...]]
	var packed := true
	for part in parts:
		var mesh: ArrayMesh = part[0]
		var at: Transform3D = part[1]
		var straight := at == Transform3D.IDENTITY
		var turn := at.basis.inverse().transposed()
		var mirrored := at.basis.determinant() < 0.0
		var grow := maxf(at.basis.x.length(), maxf(at.basis.y.length(), at.basis.z.length()))
		for s in mesh.get_surface_count():
			if mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES or mesh.get_blend_shape_count() > 0:
				failed = "a surface that is not plain triangles"
				return null
			var material := mesh.surface_get_material(s)
			var role := roles.find(material.resource_name if material != null else "paint")
			if role < 0:
				failed = "the role %s is not in scripts/welded.gd" % material.resource_name
				return null
			var a := mesh.surface_get_arrays(s)
			var data := RenderingServer.mesh_get_surface(mesh.get_rid(), s)
			packed = packed and bool(int(data.format) & RenderingServer.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
			var first := vertices.size()
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var count := v.size()
			var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
			if straight:
				vertices.append_array(v)
				normals.append_array(n)
			else:
				vertices.append_array(at * v)
				for i in count: normals.append((turn * n[i]).normalized())
			var t = a[Mesh.ARRAY_TANGENT]
			for i in count:
				var dir := (at.basis * Vector3(t[i * 4], t[i * 4 + 1], t[i * 4 + 2])).normalized() if t != null else normals[first + i].cross(Vector3(0.36, 0.48, 0.8)).normalized()
				tangents.append_array([dir.x, dir.y, dir.z, t[i * 4 + 3] if t != null else 1.0])
			var c = a[Mesh.ARRAY_COLOR]
			if c != null: colours.append_array(c)
			else:
				var white := PackedColorArray()
				white.resize(count)
				white.fill(Color.WHITE)
				colours.append_array(white)
			var uv = a[Mesh.ARRAY_TEX_UV]
			if uv != null: uvs.append_array(uv)
			else: uvs.resize(first + count)
			if a[Mesh.ARRAY_BONES] != null:
				bones.append_array(a[Mesh.ARRAY_BONES])
				weights.append_array(a[Mesh.ARRAY_WEIGHTS])
			var mark := PackedByteArray()
			mark.resize(count * 4)
			for i in count: mark[i * 4] = role
			marks.append_array(mark)
			var full := _shift(a[Mesh.ARRAY_INDEX], first, mirrored)
			var levels := []
			for l in data.get("lods", []):
				levels.append([float(l.edge_length) * grow, _shift(_indices(l.index_data, count), first, mirrored)])
			levels.sort_custom(func(x, y): return x[0] < y[0])
			pieces.append([full, levels])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_CUSTOM0] = marks
	if not bones.is_empty():
		if weights.size() != vertices.size() * 4:
			failed = "part of the figure has no bones"
			return null
		arrays[Mesh.ARRAY_BONES] = bones
		arrays[Mesh.ARRAY_WEIGHTS] = weights
	var all := PackedInt32Array()
	for p in pieces: all.append_array(p[0])
	arrays[Mesh.ARRAY_INDEX] = all
	var out := ArrayMesh.new()
	var flags: int = Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	if packed: flags |= Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], _levels(pieces, all.size()), flags)
	var stand_in := StandardMaterial3D.new()
	stand_in.resource_name = Welded.NAME
	stand_in.vertex_color_use_as_albedo = true
	out.surface_set_material(0, stand_in)
	if bones.is_empty():                                             # (a figure's shadow is drawn from its own bent vertices)
		out.shadow_mesh = _shadow(vertices, all, pieces, packed)
	return out

## The coarser levels of the whole, each piece at the level it would have shown by itself at that distance.
func _levels(pieces: Array, full: int) -> Dictionary:
	var steps := []
	for p in pieces:
		for l in p[1]: steps.append(l[0])
	steps.sort()
	var out := {}
	var last := 0.0
	var size := full
	while not steps.is_empty():
		var step: float = steps.pop_front()
		if not steps.is_empty() and steps[0] < step * 1.3: continue  # the next is almost as near: go straight to it
		if step <= last: continue
		var merged := PackedInt32Array()
		for p in pieces:
			var best: PackedInt32Array = p[0]
			for l in p[1]:
				if l[0] <= step and l[1].size() <= best.size(): best = l[1]
			merged.append_array(best)
		if merged.size() < size * 0.92 and not merged.is_empty():
			out[step] = merged
			size = merged.size()
			last = step
	while out.size() > SMOOTH_STEPS:                                 # thin the finest, which save the least
		out.erase(out.keys()[1])
	return out

## The same shape for the shadow and depth passes: positions only, each once.
func _shadow(vertices: PackedVector3Array, all: PackedInt32Array, pieces: Array, packed: bool) -> ArrayMesh:
	var place := {}
	var to := PackedInt32Array()
	to.resize(vertices.size())
	var v := PackedVector3Array()
	for i in vertices.size():
		if not place.has(vertices[i]):
			place[vertices[i]] = v.size()
			v.append(vertices[i])
		to[i] = place[vertices[i]]
	var moved := func(list: PackedInt32Array) -> PackedInt32Array:
		var out := list.duplicate()
		for i in out.size(): out[i] = to[list[i]]
		return out
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_INDEX] = moved.call(all)
	var levels := _levels(pieces, all.size())
	for k in levels: levels[k] = moved.call(levels[k])
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], levels, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES if packed else 0)
	return out

func _indices(data: PackedByteArray, vertex_count: int) -> PackedInt32Array:
	if vertex_count > 65535: return data.to_int32_array()
	var out := PackedInt32Array()
	out.resize(data.size() / 2)
	for i in out.size(): out[i] = data.decode_u16(i * 2)
	return out

func _shift(list: PackedInt32Array, by: int, mirrored: bool) -> PackedInt32Array:
	var out := list.duplicate()
	if by != 0:
		for i in out.size(): out[i] += by
	if mirrored:
		for i in range(0, out.size(), 3):
			var k := out[i]
			out[i] = out[i + 1]
			out[i + 1] = k
	return out

## Wheels are saved one by one though they are alike: they share one mesh, so that the renderer draws them together.
func _share_twins(scene: Node) -> void:
	var seen := []
	for mi in scene.find_children("*", "MeshInstance3D", true, false):
		var v: PackedVector3Array = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] if mi.mesh != null else PackedVector3Array()
		var found := false
		for s in seen:
			if s[1].size() != v.size() or not _alike(s[1], v): continue
			mi.mesh = s[0]
			found = true
			break
		if not found: seen.append([mi.mesh, v])

func _alike(a: PackedVector3Array, b: PackedVector3Array) -> bool:
	var step := maxi(a.size() / 97, 1)
	for i in range(0, a.size(), step):
		if a[i].distance_squared_to(b[i]) > 0.000004: return false
	return not a.is_empty()

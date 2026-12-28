extends Node3D
## The men of a squad around their leader (squads.gd), who is the unit's own model. Each keeps his own place on the ground: he
## runs after his slot in the formation, stops, kneels, fires, and lies where he fell. They are drawn many in one call: the clips
## of a soldier's model are baked once, frame by frame, into a texture (shaders/squad.gdshader), so sixty squads cost a
## few draws and not five hundred skeletons. Only squads near the camera and in its view have men at all.
const People := preload("res://scripts/people.gd")
const Prices := preload("res://scripts/prices.gd")
const FieldFinish := preload("res://scripts/field_finish.gd")
const Welded := preload("res://scripts/welded.gd")
const ROLES := 24              # rows of the palette in shaders/squad.gdshader
const SEE := 190.0             # metres from the camera
const NEAR := 42.0             # the full model within this, a coarser one beyond
const SHADOWS := 80.0
const WIDTH := 1024            # of the baked textures; the shader knows it too
## [clip, from (share of the clip), to, frames, kneeling]
const SHEET := [["run_gun", 0.0, 1.0, 16, false], ["idle_gun", 0.0, 1.0, 4, false], ["idle_shoot", 0.0, 1.0, 4, false],
	["idle_shoot", 0.0, 1.0, 4, true], ["idle_gun", 0.0, 1.0, 2, true], ["death", 0.0, 1.0, 12, false]]
const RUN := 0
const IDLE := 16
const SHOOT := 20
const KNEEL_SHOOT := 24
const KNEEL := 28
const DEATH := 30
const DEATH_FRAMES := 12
const LIE := 14.0              # seconds a fallen man lies before the ground takes him
## Who stands beside the leader of each kind of squad, in order (unit keys of people.gd); the last repeats.
const BESIDE := {
	"soldier": ["machineGunTeam", "soldier", "rocketSoldier", "soldier", "soldier", "soldier", "machineGunTeam", "soldier"],
	"commando": ["commando"], "ctsGolden": ["commando"], "sniper": ["scoutTeam"], "scoutTeam": ["scoutTeam", "soldier"], "medic": ["medic"],
	"rocketSoldier": ["soldier"], "machineGunTeam": ["soldier"], "mortarTeam": ["soldier"], "atgmTeam": ["soldier"],
}
## Places beside the leader, metres to the side and back: two loose ranks.
const SLOTS := [[1.7, -0.3], [-1.7, -0.2], [0.8, -2.3], [-0.9, -2.4], [3.3, -0.7], [-3.4, -0.6], [2.6, -2.6], [-2.5, -2.7], [0.1, -4.3], [1.9, -4.5]]

class Man:
	var pos := Vector3.ZERO
	var yaw := 0.0
	var key := "soldier"
	var place := 0
	var slot := Vector3.ZERO
	var tight := 1.0           # his place drawn in towards the leader, where a wall stands in it
	var phase := 0.0
	var odd := false
	var tone := 0.0
	var pace := 0.0

var w: Node
var on := true
var fallen: Array = []         # {man, owner, t, scale}
var drawn := 0
var _sheets := {}              # person key -> {near, far, places, normals, rows, parts}
var _batches := {}
var _turn := 0
var _baked_on := -1

func setup(world: Node) -> void:
	w = world
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	on = DisplayServer.get_name() != "headless"
	if on:   # a quarter of a second each: while the match loads, not in its first battle
		for key in ["soldier", "machineGunTeam", "rocketSoldier"]: _sheet(key)

func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if not on or camera == null: return
	_turn += 1
	for b in _batches.values(): b.n = 0
	drawn = 0
	var view: Transform3D = camera.global_transform.affine_inverse()
	var size: Vector2 = get_viewport().get_visible_rect().size
	var up: float = tan(deg_to_rad(camera.fov) * 0.5)
	var across: float = up * size.x / maxf(size.y, 1.0)
	var still: bool = w.match_stopped()
	for u in w.units:
		if not u.has("squad") or (u.dead and not u.get("captive", false)): continue
		if not u.node.visible or u.get("garrison_building") != null or u.get("stowed", false) or not u.model.visible:   # (inside a building or a bunker)
			if u.has("mates"): u.erase("mates")
			continue
		var from: Vector3 = view * u.node.position
		if from.z > 8.0 or -from.z > SEE or absf(from.x) > -from.z * across + 9.0 or absf(from.y) > -from.z * up + 9.0:
			continue
		_squad(u, 0.0 if still else delta, from.length())
	_fallen(0.0 if still else delta, view)
	for b in _batches.values():
		b.mm.visible_instance_count = b.n
		if b.shade == null: continue
		if b.n == 0:
			b.shade.visible_instance_count = 0
			continue
		if b.shade.instance_count != b.mm.instance_count: b.shade.instance_count = b.mm.instance_count
		b.shade.visible_instance_count = b.n
		b.shade.buffer = b.mm.buffer

func _squad(u: Dictionary, delta: float, far: float) -> void:
	var at: Vector3 = u.node.position
	var living: int = preload("res://scripts/squads.gd").men(u) if not u.dead else 1
	var men: Array = u.get("mates", [])
	if not u.has("mates") or (not men.is_empty() and w.game_time - float(u.get("mates_seen", 0.0)) > 1.0):
		men = _muster(u, living - 1)
	u.mates_seen = w.game_time
	while men.size() > living - 1 and not u.dead:
		_fall(u, men.pop_at(randi() % men.size()))
	while men.size() < living - 1:
		var new := _man(u, men)
		var door = u.get("joined_at")
		new.pos = at + ((door - at).normalized() * 6.0 if door != null and door.distance_to(at) > 6.0 else Vector3.ZERO)
		men.append(new)
	if men.is_empty(): return
	u.squad_yaw = lerp_angle(float(u.get("squad_yaw", u.heading)), float(u.heading), 1.0 - exp(-2.5 * delta))
	var turn := Basis(Vector3.UP, u.squad_yaw)
	var enemy = u.get("enemy")
	var fighting: bool = enemy != null and not enemy.get("dead", false) and is_instance_valid(enemy.get("node") if enemy.has("node") else null)
	var kneeling: bool = is_instance_valid(u.get("stance_mod")) and u.stance_mod.blend > 0.3
	var top: float = maxf(float(u.get("cur_speed", u.speed)), 3.0) * 1.35 + 1.0
	var scale_by: float = u.model.scale.y
	# In a trench, or busy at one, each man has his own place along it (fortifications.gd).
	var post: Dictionary = w.fortifications.ground_of(u) if w.fortifications != null else {}
	var stride: float = 1.0 / maxf(float(u.get("clip_speed", 3.2)), 0.5)
	for i in range(men.size()):
		var m: Man = men[i]
		var gap: Vector3
		if not post.is_empty():
			gap = w.fortifications.seat_at(post.ent, int(post.first) + 1 + i, int(post.count)) - m.pos
		elif (_turn + i * 5) % 24 == 0:
			m.tight = 1.0 if w.open_ground(at + turn * m.slot) else 0.3
		if post.is_empty(): gap = at + turn * (m.slot * m.tight) - m.pos
		gap.y = 0.0
		var d := gap.length()
		var pace := minf(d * 2.6, top) if d > (0.25 if m.pace > 0.1 else (0.9 if post.is_empty() else 0.35)) else 0.0
		m.pace = move_toward(m.pace, pace, 14.0 * delta)
		if d > 0.01 and m.pace > 0.0: m.pos += gap / d * minf(m.pace * delta, d)
		var face: float = u.heading
		if m.pace > 0.8: face = atan2(gap.x, gap.z)
		elif fighting: face = atan2(enemy.node.position.x - m.pos.x, enemy.node.position.z - m.pos.z)
		m.yaw = lerp_angle(m.yaw, face, 1.0 - exp(-9.0 * delta))
		m.pos.y = w.height_at(m.pos.x, m.pos.z)
		var a := 0.0
		var b := 0.0
		var mix_by := 0.0
		if m.pace > 0.8:
			m.phase = fposmod(m.phase + delta * m.pace * stride, 1.0)
			var f := m.phase * 16.0
			a = RUN + int(f) % 16; b = RUN + (int(f) + 1) % 16; mix_by = f - floorf(f)
		else:
			var low: bool = (not fighting) if not post.is_empty() else (kneeling or (fighting and m.odd))   # behind a parapet he stands to fire
			var first := (KNEEL_SHOOT if low else SHOOT) if fighting else (KNEEL if low else IDLE)
			var count := 4 if fighting or not low else 2
			m.phase = fposmod(m.phase + delta * (2.0 if fighting else 0.5), 1.0)
			var f := m.phase * count
			a = first + int(f) % count; b = first + (int(f) + 1) % count; mix_by = f - floorf(f)
		_draw(m, int(u.owner), far, scale_by, a, b, mix_by)

## The whole squad in its places, with nobody running up: when the camera comes to it.
func _muster(u: Dictionary, count: int) -> Array:
	var men := []
	for i in range(count): men.append(_man(u, men))
	u.mates = men
	u.squad_yaw = u.heading
	return men

func _man(u: Dictionary, men: Array) -> Man:
	var taken := {}
	for other in men: taken[other.place] = true
	var place := 0
	while taken.has(place): place += 1
	var m := Man.new()
	m.place = place
	var base: String = u.key if BESIDE.has(u.key) else preload("res://scripts/additional_factions.gd").base(u.key)
	var kinds: Array = BESIDE.get(base, [base if People.has(base) else "soldier"])
	m.key = kinds[mini(place, kinds.size() - 1)]
	var s: Array = SLOTS[place % SLOTS.size()]
	m.slot = Vector3(s[0] + randf_range(-0.3, 0.3), 0, s[1] + randf_range(-0.4, 0.4))
	m.pos = u.node.position + Basis(Vector3.UP, u.heading) * m.slot
	m.yaw = u.heading
	m.phase = randf()
	m.odd = place % 2 == 0
	m.tone = randf_range(-1.0, 1.0)
	return m

# ---------------------------------------------------------------- the fallen

func _fall(u: Dictionary, m: Man) -> void:
	if fallen.size() > 160: fallen.pop_front()
	fallen.append({"man": m, "owner": int(u.owner), "t": 0.0, "scale": u.model.scale.y})

func wiped_out(u: Dictionary) -> void:
	if not on or u.get("captive", false): return
	for m in u.get("mates", []): _fall(u, m)
	u.erase("mates")

func _fallen(delta: float, view: Transform3D) -> void:
	for i in range(fallen.size() - 1, -1, -1):
		var f: Dictionary = fallen[i]
		f.t += delta
		if f.t > LIE + 4.0:
			fallen.remove_at(i)
			continue
		var from: Vector3 = view * f.man.pos
		if from.z > 4.0 or -from.z > SEE: continue
		var at := minf(f.t / 1.5, 1.0) * (DEATH_FRAMES - 1)
		var sunk: float = maxf(0.0, f.t - LIE) * 0.3
		f.man.pos.y -= sunk
		_draw(f.man, f.owner, from.length(), f.scale, DEATH + int(at), DEATH + mini(int(at) + 1, DEATH_FRAMES - 1), at - floorf(at))
		f.man.pos.y += sunk

func muzzle(u: Dictionary, leader: Vector3, dir: Vector3) -> Vector3:
	if not on or not u.has("mates") or u.mates.is_empty() or w.game_time - float(u.get("mates_seen", -10.0)) > 0.5: return leader
	var i: int = randi() % (int(u.mates.size()) + 1)
	if i == u.mates.size() or u.mates[i].pace > 0.8: return leader
	return u.mates[i].pos + Vector3.UP * (1.0 if u.mates[i].odd and u.get("garrisoned_in") == null else 1.45) + dir * 0.75

# ---------------------------------------------------------------- drawing

func _draw(m: Man, owner: int, far: float, scale_by: float, a: float, b: float, mix_by: float) -> void:
	if not _sheets.has(m.key):
		if _baked_on == _turn: return   # one new kind of man a frame
		_baked_on = _turn
	var level := 0 if far < NEAR else (1 if far < SHADOWS else 2)
	var tag := "%s|%d|%d" % [m.key, owner, level]
	var batch: Dictionary = _batches.get(tag, {})
	if batch.is_empty():
		batch = _batch(m.key, owner, level)
		_batches[tag] = batch
	if batch.n >= batch.mm.instance_count:
		if batch.n >= 1024: return
		var kept: PackedFloat32Array = batch.mm.buffer
		batch.mm.instance_count = batch.n * 2   # (growing it empties it)
		kept.resize(batch.mm.instance_count * 16)
		batch.mm.buffer = kept
	batch.mm.set_instance_transform(batch.n, Transform3D(Basis(Vector3.UP, m.yaw).scaled(Vector3.ONE * scale_by), m.pos))
	batch.mm.set_instance_custom_data(batch.n, Color(a, b, mix_by, m.tone))
	batch.n += 1
	drawn += 1

func _batch(key: String, owner: int, level: int) -> Dictionary:
	var sheet := _sheet(key)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = sheet.near if level == 0 else sheet.far
	mm.instance_count = 32
	mm.visible_instance_count = 0
	mm.custom_aabb = AABB(Vector3(-8000, -200, -8000), Vector3(16000, 600, 16000))   # which men are in view is settled above
	var worn := _dress(key, owner, sheet)
	var shade: MultiMesh = null
	_stand(mm, worn, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	if level < 2:   # the shadow of a man needs far fewer triangles, and is drawn once more for every split of the sun's shadow
		shade = mm.duplicate()
		shade.mesh = sheet.shade
		_stand(shade, worn, GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY)
	return {"mm": mm, "shade": shade, "n": 0}

func _stand(mm: MultiMesh, worn: Material, shadow: GeometryInstance3D.ShadowCastingSetting) -> void:
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = worn
	node.cast_shadow = shadow
	add_child(node)

func _person(key: String, owner: int) -> Node3D:
	return w.dressed_person(key, owner, 0.0)

## The palette of one nation's `key`, read from the material the leader himself wears: a row for each role of the welded figure
## (welded.gd people_material; import/weld_unit.gd marks every vertex with its role).
func _dress(key: String, owner: int, sheet: Dictionary) -> ShaderMaterial:
	var person := _person(key, owner)
	var worn: ShaderMaterial = person.find_children("*", "MeshInstance3D", true, false)[0].get_surface_override_material(0)
	var paint: PackedColorArray = worn.get_shader_parameter("role_paint")
	var finish: PackedVector4Array = worn.get_shader_parameter("role_kind")
	var tone := PackedVector4Array()
	var nature := PackedVector4Array()
	tone.resize(ROLES)
	nature.resize(ROLES)
	for role in range(paint.size()):
		var c := paint[role].srgb_to_linear()
		var k := finish[role]
		tone[role] = Vector4(c.r, c.g, c.b, 1.0 if Welded.PEOPLE_ROLES[role] == "skin" else 0.0)
		nature[role] = Vector4(0.0, 0.0, 1.0 - k.y, k.x) if k.w > 1.5 else Vector4(1.0, k.x, k.y, 0.0)
	var out := ShaderMaterial.new()
	out.shader = preload("res://shaders/squad.gdshader")
	for name in ["camo_kind", "camo_b", "camo_c", "noise_tex", "soil"]:
		if worn.get_shader_parameter(name) != null: out.set_shader_parameter(name, worn.get_shader_parameter(name))
	person.free()
	out.set_shader_parameter("tone", tone)
	out.set_shader_parameter("nature", nature)
	out.set_shader_parameter("places", sheet.places)
	out.set_shader_parameter("normals", sheet.normals)
	out.set_shader_parameter("rows", sheet.rows)
	return out

## The model of `key` as one mesh, with every frame of its clips in two textures. Made once, the first time such a man is seen.
func _sheet(key: String) -> Dictionary:
	if _sheets.has(key): return _sheets[key]
	var person := _person(key, 0)
	add_child(person)
	var parts := person.find_children("*", "MeshInstance3D", true, false)
	var player: AnimationPlayer = person.find_children("*", "AnimationPlayer", true, false)[0]
	var rig: Skeleton3D = person.find_children("*", "Skeleton3D", true, false)[0]
	var kneel := preload("res://scripts/soldier_stance.gd").new()
	kneel.active = false
	rig.add_child(kneel)
	player.active = true
	var verts := 0
	var places := PackedVector3Array()
	var normals := PackedVector3Array()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	var rows := 0
	for row in SHEET:
		var clip: String = w.find_clip(player, [row[0]])
		var length: float = player.get_animation(clip).length
		var looped: bool = row[0] != "death"
		for i in range(row[3]):
			rig.reset_bone_poses()   # (the clips turn the bones and never move them: a kneel would stay)
			player.play(clip)
			player.seek(length * i / (row[3] if looped else row[3] - 1), true)
			if row[4]:
				kneel.want = 1.0
				kneel.blend = 1.0
				kneel._process_modification_with_delta(0.0)
			rig.force_update_all_bone_transforms()
			rig.notification(Skeleton3D.NOTIFICATION_UPDATE_SKELETON)   # the bake reads what the renderer was last told
			var at := PackedVector3Array()
			var up := PackedVector3Array()
			var first := arrays[Mesh.ARRAY_VERTEX] == null
			for mi in parts:
				var posed: ArrayMesh = mi.bake_mesh_from_current_skeleton_pose()
				var place := _within(mi, person)
				for s in range(posed.get_surface_count()):
					var a := posed.surface_get_arrays(s)
					if first: _join(arrays, a, mi.mesh.surface_get_arrays(s), at.size())
					at.append_array(place * (a[Mesh.ARRAY_VERTEX] as PackedVector3Array))
					up.append_array(Transform3D(place.basis.orthonormalized(), Vector3.ZERO) * (a[Mesh.ARRAY_NORMAL] as PackedVector3Array))
			if first:
				verts = at.size()
				rows = ceili(verts / float(WIDTH))
				arrays[Mesh.ARRAY_VERTEX] = at.duplicate()
				arrays[Mesh.ARRAY_NORMAL] = up.duplicate()
			at.resize(rows * WIDTH)
			up.resize(rows * WIDTH)
			places.append_array(at)
			normals.append_array(up)
	person.queue_free()
	remove_child(person)
	var sheet := {"rows": rows, "places": _texture(places), "normals": _texture(normals)}
	sheet.near = _mesh(arrays, arrays[Mesh.ARRAY_INDEX])
	sheet.far = _mesh(arrays, _coarse(arrays, 0.2))
	sheet.shade = _mesh(arrays, _coarse(arrays, 0.05))
	_sheets[key] = sheet
	return sheet

func _within(mi: Node3D, top: Node3D) -> Transform3D:
	# (a skinned part stands where its skeleton stands, whatever its own place)
	var t := Transform3D.IDENTITY
	var n: Node = mi.get_node(mi.skeleton) if mi is MeshInstance3D and mi.skin != null else mi
	while n != top:
		if n is Node3D: t = (n as Node3D).transform * t
		n = n.get_parent()
	return t

func _join(into: Array, a: Array, original: Array, first: int) -> void:
	var count: int = (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var uv = original[Mesh.ARRAY_TEX_UV] if original[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
	uv.resize(count)
	var colour = original[Mesh.ARRAY_COLOR]
	if colour == null:
		colour = PackedColorArray()
		colour.resize(count)
		colour.fill(Color.WHITE)
	var number := PackedVector2Array()
	number.resize(count)
	var marks: PackedByteArray = original[Mesh.ARRAY_CUSTOM0]   # the role each vertex wears (welded.gd)
	for i in range(count): number[i] = Vector2(marks[i * 4], first + i)
	var index := PackedInt32Array(a[Mesh.ARRAY_INDEX])
	for i in range(index.size()): index[i] += first
	for pair in [[Mesh.ARRAY_TEX_UV, uv], [Mesh.ARRAY_COLOR, colour], [Mesh.ARRAY_TEX_UV2, number], [Mesh.ARRAY_INDEX, index]]:
		if into[pair[0]] == null: into[pair[0]] = pair[1]
		else: into[pair[0]].append_array(pair[1])

func _mesh(arrays: Array, index: PackedInt32Array) -> ArrayMesh:
	var a := arrays.duplicate()
	a[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return mesh

## Fewer triangles, no less than `share` of them, over the same vertices, so that the same textures move them.
func _coarse(arrays: Array, share: float) -> PackedInt32Array:
	var tool := ImporterMesh.new()
	tool.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
	tool.generate_lods(60.0, 25.0, [])
	var whole: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var best := whole
	for i in range(tool.get_surface_lod_count(0)):
		var index := tool.get_surface_lod_indices(0, i)
		if index.size() < best.size() and index.size() >= whole.size() * share: best = index
	return best

func _texture(points: PackedVector3Array) -> ImageTexture:
	var image := Image.create_from_data(WIDTH, points.size() / WIDTH, false, Image.FORMAT_RGBF, points.to_byte_array())
	image.convert(Image.FORMAT_RGBAH)
	return ImageTexture.create_from_image(image)

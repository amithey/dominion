extends Node3D
## Terrain-conformal fading battle scars & impact craters (Track 4C).
## Heavy shell, bomb, and missile blasts leave a crater aligned to the hillside: a burnt
## floor, a raised lip of thrown earth and clods (fx_debris_pieces.glb, build_debris.py).
## It weathers, and at the end of SCAR_LIFETIME it settles back into the ground.
## Uses a fixed-size ring buffer (MAX_SCARS) so memory and node count stay bounded.

const MAX_SCARS := 56
const SCAR_LIFETIME := 115.0

var w: Node
var _pool: Array = []   # [{node, up, age, life}]
var _cursor := 0
var _soil: StandardMaterial3D

func _init(world: Node = null) -> void:
	w = world
	name = "BattleScars"

func _ready() -> void:
	_soil = StandardMaterial3D.new()
	_soil.vertex_color_use_as_albedo = true
	_soil.albedo_color = Color(0.42, 0.43, 0.42)
	_soil.albedo_texture = load("res://assets/art/materials/dirt_dry_albedo.png")
	_soil.uv1_triplanar = true
	_soil.uv1_world_triplanar = true
	_soil.uv1_scale = Vector3.ONE * 0.4
	_soil.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA   # its apron thins out into the ground
	_soil.roughness = 1.0

func add_crater(at: Vector3, blast_size: float) -> void:
	if w == null or blast_size < 1.35:
		return
	var gy: float = w.height_at(at.x, at.z)
	if w.get("map") != null and gy <= float(w.map.seaLevel) + 0.25:
		return
	var entry: Dictionary
	if _pool.size() < MAX_SCARS:
		entry = _create_scar_slot()
		_pool.append(entry)
	else:
		entry = _pool[_cursor]
		_cursor = (_cursor + 1) % MAX_SCARS

	var radius := clampf(blast_size * 1.18, 1.5, 7.5)
	var root: Node3D = entry.node
	var nrm: Vector3 = w.normal_at(at.x, at.z) if w.has_method("normal_at") else Vector3.UP
	var up := nrm.normalized()
	var right := up.cross(Vector3.FORWARD)
	if right.length() < 0.01:
		right = up.cross(Vector3.RIGHT)
	right = right.normalized()
	var fwd := right.cross(up).normalized()
	root.global_transform = Transform3D(Basis(right * radius, up * radius * 0.8, fwd * radius), Vector3(at.x, gy + 0.02, at.z))
	root.rotate_object_local(Vector3.UP, randf() * TAU)
	root.visible = true
	entry.age = 0.0
	entry.life = SCAR_LIFETIME * clampf(0.85 + blast_size * 0.12, 0.85, 1.45)
	entry.at = root.position
	entry.up = up
	entry.deep = radius * 0.3

func _create_scar_slot() -> Dictionary:
	var root := MeshInstance3D.new()
	root.mesh = preload("res://scripts/debris.gd").piece("crater")
	root.material_override = _soil
	root.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.visibility_range_end = 260.0
	root.visible = false
	add_child(root)
	return {"node": root, "age": 0.0, "life": SCAR_LIFETIME, "at": Vector3.ZERO, "up": Vector3.UP, "deep": 1.0}

func update(delta: float) -> void:
	for entry in _pool:
		var root: Node3D = entry.node
		if not root.visible:
			continue
		entry.age = float(entry.age) + delta
		var ratio := clampf(float(entry.age) / maxf(float(entry.life), 1.0), 0.0, 1.0)
		if ratio >= 1.0:
			root.visible = false
			continue
		root.position = Vector3(entry.at) - Vector3(entry.up) * float(entry.deep) * smoothstep(0.7, 1.0, ratio)

func clear() -> void:
	_cursor = 0
	for entry in _pool:
		var root: Node3D = entry.node
		if is_instance_valid(root):
			root.visible = false
		entry.age = 0.0

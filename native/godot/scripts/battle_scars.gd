extends Node3D
## A shallow relief laid over the terrain. The dark floor, broken lip and
## scattered soil share one surface, without changing paths or collision.
const MAX_SCARS := 56
const SCAR_LIFETIME := 115.0
const SECTORS := 32
# Distance, height above terrain (both in radii), exposed soil, coverage.
const PROFILE := [
	Vector4(0.31, 0.003, 0.06, 1.0),
	Vector4(0.49, 0.024, 0.22, 1.0),
	Vector4(0.66, 0.105, 0.59, 1.0),
	Vector4(0.76, 0.126, 0.97, 1.0),
	Vector4(0.92, 0.041, 0.70, 0.89),
	Vector4(1.10, 0.012, 0.78, 0.46),
	Vector4(1.39, 0.000, 0.73, 0.0)
]

var w: Node
var _pool: Array[Dictionary] = []
var _cursor := 0
var _material := ShaderMaterial.new()
var _rng := RandomNumberGenerator.new()

func _init(world: Node = null) -> void:
	w = world
	name = "BattleScars"

func _ready() -> void:
	_material.shader = preload("res://shaders/battle_scar.gdshader")
	if w != null and w.get("terrain_node") != null:
		var terrain: ShaderMaterial = w.terrain_node.material_override
		_material.set_shader_parameter("soil", terrain.get_shader_parameter("dirt_albedo"))
		_material.set_shader_parameter("noise_tex", terrain.get_shader_parameter("noise_tex"))

func add_crater(at: Vector3, blast_size: float) -> void:
	if w == null or blast_size < 1.35:
		return
	var gy: float = w.height_at(at.x, at.z)
	var sea: float = w.map.seaLevel if w.get("map") != null else -INF
	if gy <= sea + 0.25:
		return
	if _pool.size() < MAX_SCARS:
		var scar := MeshInstance3D.new()
		scar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		scar.material_override = _material
		add_child(scar)
		_pool.append({"node": scar, "age": 0.0, "life": 0.0})
	var entry := _pool[_cursor]
	_cursor = (_cursor + 1) % MAX_SCARS
	var radius := clampf(blast_size * 1.18, 1.5, 7.5)
	var node: MeshInstance3D = entry.node
	node.global_position = Vector3(at.x, gy, at.z)
	node.mesh = _relief(node.global_position, radius, sea)
	node.set_instance_shader_parameter("opacity", 1.0)
	node.reset_physics_interpolation()
	node.visible = true
	entry.age = 0.0
	entry.life = SCAR_LIFETIME * clampf(0.85 + blast_size * 0.12, 0.85, 1.45)

func _relief(center: Vector3, radius: float, sea: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(Color(0, 0, 0, 1))
	st.add_vertex(Vector3.UP * 0.04)
	var phase := _rng.randf() * TAU
	for i in range(SECTORS):
		var angle := phase + TAU * i / SECTORS
		var ray := Vector3(cos(angle), 0, sin(angle))
		var reach := radius * _rng.randf_range(0.91, 1.09) * (1.0 + 0.08 * cos(3.0 * angle + phase))
		var lip := radius * _rng.randf_range(0.48, 1.33)
		for band: Vector4 in PROFILE:
			var distance := band.x * reach
			if band.x > 1.0:
				distance *= _rng.randf_range(0.96, 1.18)
			var p := ray * distance
			var ground: float = w.height_at(center.x + p.x, center.z + p.z)
			var shore := smoothstep(sea, sea + 0.25, ground) if is_finite(sea) else 1.0
			p.y = ground - center.y + 0.04 + lip * band.y * _rng.randf_range(0.79, 1.19) * shore
			var soil := minf(1.0, band.z * _rng.randf_range(0.68, 1.2))
			st.set_color(Color(soil, 0, 0, band.w * shore))
			st.add_vertex(p)
	for i in range(SECTORS):
		var a := 1 + i * PROFILE.size()
		var b := 1 + ((i + 1) % SECTORS) * PROFILE.size()
		st.add_index(0)
		st.add_index(a)
		st.add_index(b)
		for j in range(PROFILE.size() - 1):
			st.add_index(a + j)
			st.add_index(a + j + 1)
			st.add_index(b + j + 1)
			st.add_index(a + j)
			st.add_index(b + j + 1)
			st.add_index(b + j)
	st.generate_normals()
	return st.commit()

func update(delta: float) -> void:
	for entry in _pool:
		var node: MeshInstance3D = entry.node
		if not node.visible:
			continue
		entry.age += delta
		var ratio: float = entry.age / entry.life
		if ratio >= 1.0:
			node.visible = false
		elif ratio > 0.55:
			node.set_instance_shader_parameter("opacity", 1.0 - smoothstep(0.55, 1.0, ratio))

func clear() -> void:
	_cursor = 0
	for entry in _pool:
		entry.node.visible = false
		entry.age = 0.0

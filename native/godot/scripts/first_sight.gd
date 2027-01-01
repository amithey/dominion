extends Node3D
## Everything the graphics card has to learn, learnt while the game loads.
## The first time a kind of picture is drawn (a shader or a set of material features, on a mesh with a given set of vertex data)
## the driver builds a program for it, and the frame waits. It throws a StandardMaterial3D's program away again when the last
## material with the same features is freed: dust that was made and freed with every building site was learnt anew at every site.
## So this puts one tiny triangle of every kind that only turns up during play under the map while the game loads, and keeps the
## materials for as long as the game runs.
## tools/first-sight-check.gd fails when something shows up in play that is neither here nor in the loaded world.

## The vertex data of a mesh, as surface_get_format() gives it: what the importer writes, and what the code builds.
const MODEL := 34896613407          # imported (compressed): position, normal, tangent, colour, uv, index
const MODEL_BARE := 34896613383     # imported: position, normal, tangent, index
const WELDED := 34359742495         # the same, merged while the game runs
const MOVING := 34896670847         # imported: the same as MODEL with the pivot and the motion of a moving part (bl_kit.py)
const CARVED := 34359738383         # position, normal, tangent, colour
const TINTED := 34359738391         # position, normal, tangent, uv
const BARE := 34359738375           # position, normal, tangent
const FLAT := 34359738385           # position, uv
const RELIEF := 34359742479         # position, normal, tangent, colour, index
const GROUND := 34359742473         # position, colour, index
const FRONT := 34359742481          # position, uv, index
const PRIMITIVE := 0                # a quad, a box, a cylinder: they all have the same

const SHADERS := [
	["plan", MODEL], ["plan", CARVED], ["plan", WELDED], ["plot", FLAT], ["dug_ground", BARE],
	["construct", MODEL], ["construct", CARVED], ["construct", WELDED],
	["building_wound", MODEL], ["building_wound", WELDED], ["building", WELDED],
	["building_moving", MOVING], ["flag", MOVING], ["plan", MOVING], ["construct", MOVING], ["building_wound", MOVING],
	["battle_scar", RELIEF], ["contamination", GROUND],
	["vehicle", MODEL], ["vehicle", CARVED], ["hidden", MODEL],
	["fx_volume", PRIMITIVE], ["fx_glare", PRIMITIVE], ["fx_blast", PRIMITIVE], ["fx_plume", PRIMITIVE], ["fx_jet", PRIMITIVE], ["fx_sheath", PRIMITIVE], ["fx_shockdome", PRIMITIVE], ["nuclear_cloud", PRIMITIVE], ["nuclear_front", FRONT],
]
## Kinds of StandardMaterial3D, as the features that set them apart from a new one. A texture is given as true.
const FEATURES := [
	[{}, MODEL], [{}, TINTED], [{}, WELDED],
	[{"vertex_color_use_as_albedo": true}, MODEL], [{"vertex_color_use_as_albedo": true}, MODEL_BARE], [{"vertex_color_use_as_albedo": true}, PRIMITIVE],
	[{"vertex_color_use_as_albedo": true, "texture_filter": 0}, MODEL],
	[{"cull_mode": 2}, PRIMITIVE],
	[{"cull_mode": 2, "vertex_color_use_as_albedo": true, "vertex_color_is_srgb": true}, CARVED],
	[{"cull_mode": 2, "vertex_color_use_as_albedo": true, "albedo_texture": true, "uv1_triplanar": true, "uv1_world_triplanar": true}, MODEL_BARE],
	[{"albedo_texture": true, "roughness_texture": true, "normal_enabled": true, "normal_texture": true, "uv1_triplanar": true}, PRIMITIVE],
	[{"emission_enabled": true}, MODEL_BARE], [{"emission_enabled": true}, MODEL],
	[{"transparency": 1}, PRIMITIVE],
	[{"transparency": 1, "shading_mode": 0, "vertex_color_use_as_albedo": true, "disable_receive_shadows": true, "billboard_mode": 3}, PRIMITIVE],   # smoke of a fire
	[{"transparency": 1, "shading_mode": 0, "blend_mode": 1}, PRIMITIVE],   # the flame of a big missile
]

static var _kept: Array[Material] = []
static var _meshes := {}

## A triangle too small to see with the vertex data of `format`.
static func _mesh(format: int) -> Mesh:
	if _meshes.has(format): return _meshes[format]
	var made: Mesh
	if format == PRIMITIVE:
		made = QuadMesh.new()
	else:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3(0, 0, 0.01), Vector3(0.01, 0, 0)])
		if format & Mesh.ARRAY_FORMAT_NORMAL: a[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP])
		if format & Mesh.ARRAY_FORMAT_TANGENT: a[Mesh.ARRAY_TANGENT] = PackedFloat32Array([1, 0, 0, 1, 1, 0, 0, 1, 1, 0, 0, 1])
		if format & Mesh.ARRAY_FORMAT_COLOR: a[Mesh.ARRAY_COLOR] = PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE])
		if format & Mesh.ARRAY_FORMAT_TEX_UV: a[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2.ZERO, Vector2.DOWN, Vector2.RIGHT])
		if format & Mesh.ARRAY_FORMAT_TEX_UV2: a[Mesh.ARRAY_TEX_UV2] = PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
		if format & Mesh.ARRAY_FORMAT_CUSTOM0: a[Mesh.ARRAY_CUSTOM0] = PackedFloat32Array([0, 1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0])
		if format & Mesh.ARRAY_FORMAT_INDEX: a[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2])
		made = ArrayMesh.new()
		made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, format & (Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES | (Mesh.ARRAY_FORMAT_CUSTOM_MASK << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)))
	_meshes[format] = made
	return made

static func _rows() -> Array:
	var rows := []
	var made := {}
	for r in SHADERS:
		if not made.has(r[0]):
			var m := ShaderMaterial.new()
			m.shader = load("res://shaders/%s.gdshader" % r[0])
			made[r[0]] = m
			_kept.append(m)
		rows.append([made[r[0]], r[1]])
	var blank := PlaceholderTexture2D.new()
	for r in FEATURES:
		var m := StandardMaterial3D.new()
		for f in r[0]: m.set(f, blank if f.ends_with("_texture") else r[0][f])
		_kept.append(m)
		rows.append([m, r[1]])
	rows.append([preload("res://scripts/construction.gd").puff_material(), PRIMITIVE])
	rows.append([preload("res://scripts/construction.gd").spark_material(), PRIMITIVE])
	return rows

## Shows one of everything under the map for a few frames. Called when the graphics level is set, so also when the game loads.
static func learn(world: Node3D) -> void:
	_kept.clear()
	var stage: Node3D = new()
	stage.name = "FirstSight"
	stage.position = Vector3(0, -400, 0)
	for r in _rows():
		var mi := MeshInstance3D.new()
		mi.mesh = _mesh(r[1])
		mi.material_override = r[0]
		stage.add_child(mi)
	for shape in [ParticleProcessMaterial.EMISSION_SHAPE_POINT, ParticleProcessMaterial.EMISSION_SHAPE_SPHERE, ParticleProcessMaterial.EMISSION_SHAPE_BOX]:
		var way := ParticleProcessMaterial.new()    # how the particles move is a program too
		way.emission_shape = shape
		way.color_ramp = GradientTexture1D.new()
		way.scale_curve = CurveTexture.new()
		_kept.append(way)
		var p := GPUParticles3D.new()
		p.process_material = way
		p.draw_pass_1 = _mesh(PRIMITIVE)
		p.material_override = preload("res://scripts/construction.gd").puff_material()
		p.amount = 1
		stage.add_child(p)
	# The first lamp of either kind makes the renderer build the shadow programs of everything for it, whether it casts any or not.
	for lamp in [OmniLight3D.new(), SpotLight3D.new()]:
		lamp.light_energy = 0.01
		stage.add_child(lamp)
	world.add_child(stage)

var _shown := 0
func _process(_delta: float) -> void:
	_shown += 1
	if _shown > 6: queue_free()

extends RefCounted
## The Blender-made buildings (assets/art/blender/*.glb, native/tools/models/blender): each primitive of a model is named by its role
## (stone, plaster, roof_slate, glass...) and dressed with the tileable PBR materials (assets/art/materials/*); the UVs are in metres,
## so a material tile keeps its real size on every wall and roof.

const MAT := "res://assets/art/materials/"
## The Blender-made buildings (assets/art/blender/*.glb, native/tools/models/blender): the same idea, with roles of their own
## (role -> [material set or "", metres one tile covers, roughness scale, metallic, colour, emission]); their parts carry a
## vertex colour that varies the bags, planks and crates, and the "banner" role takes the owner's colour.
const BLEND_DIR := "res://assets/art/blender/"
const BLEND_ROLES := {
	"wall_concrete": ["concrete_smooth", 3.0, 0.94, 0.0, Color(0.60, 0.58, 0.55), 0.0],
	"camo": ["camo_woodland", 3.0, 0.95, 0.0, Color(0.78, 0.80, 0.72), 0.0],
	"earth": ["dirt_dry", 2.5, 0.98, 0.0, Color(0.68, 0.60, 0.50), 0.0],
	"turf": ["grass_dry", 2.0, 0.95, 0.0, Color(0.68, 0.76, 0.56), 0.0],
	"gravel": ["gravel", 2.0, 0.96, 0.0, Color(0.46, 0.44, 0.40), 0.0],
	"asphalt": ["asphalt_worn", 3.0, 0.92, 0.0, Color(0.38, 0.39, 0.41), 0.0],
	"wood": ["wood_planks_weathered", 1.5, 0.92, 0.0, Color(0.88, 0.82, 0.74), 0.0],
	"metal": ["steel_painted_dark", 2.0, 0.62, 0.50, Color(1.08, 1.10, 1.14), 0.0],
	"steel_dark": ["steel_painted_dark", 2.0, 0.78, 0.45, Color(0.88, 0.90, 0.94), 0.0],
	"sandbag": ["sand_beach", 0.9, 0.96, 0.0, Color(0.76, 0.65, 0.47), 0.0],
	"net": ["camo_woodland", 2.0, 0.96, 0.0, Color(0.62, 0.68, 0.56), 0.0],
	"hazard": ["", 1.0, 0.82, 0.0, Color(0.84, 0.64, 0.12), 0.0],
	"dark": ["", 1.0, 0.95, 0.0, Color(0.03, 0.035, 0.04), 0.0],
	"glow_warm": ["", 1.0, 1.0, 0.0, Color(1.0, 0.85, 0.55), 1.9],
	"glow_red": ["", 1.0, 1.0, 0.0, Color(1.0, 0.25, 0.2), 2.2],
	"glow_green": ["", 1.0, 1.0, 0.0, Color(0.4, 1.0, 0.4), 1.8],
	"banner": ["", 1.0, 0.9, 0.0, Color.WHITE, 0.0],
	"stone": ["stone_ashlar_beige", 2.5, 0.92, 0.0, Color(0.82, 0.78, 0.71), 0.0],
	"plaster": ["plaster_cream", 3.0, 0.92, 0.0, Color(0.84, 0.80, 0.73), 0.0],
	"brick": ["brick_red", 2.0, 0.92, 0.0, Color(0.88, 0.80, 0.76), 0.0],
	"roof_slate": ["roof_slate", 2.0, 0.86, 0.0, Color(0.72, 0.73, 0.75), 0.0],
	"roof_tile": ["roof_tile_clay", 2.0, 0.90, 0.0, Color(0.66, 0.66, 0.66), 0.0],
	"copper": ["", 1.0, 0.80, 0.18, Color(0.30, 0.43, 0.37), 0.0],
	"gold": ["", 1.0, 0.34, 0.85, Color(0.88, 0.68, 0.22), 0.0],
	"cladding": ["concrete_smooth", 4.0, 0.68, 0.18, Color(0.76, 0.78, 0.81), 0.0],
	"glass": ["", 1.0, 0.07, 0.42, Color(0.30, 0.35, 0.38), 0.0],
	"glow_window": ["", 1.0, 0.10, 0.12, Color(0.068, 0.086, 0.105), 0.0],   # glass by day, a lit room at night (set_window_glow_scale)
	"glow_cyan": ["", 1.0, 1.0, 0.0, Color(0.75, 0.92, 1.0), 1.9],
	"glow_dim": ["", 1.0, 1.0, 0.0, Color(0.45, 0.75, 1.0), 0.9],
	"pavers": ["concrete_pavers", 2.0, 0.90, 0.0, Color(0.58, 0.55, 0.50), 0.0],
	"paint": ["", 1.0, 0.48, 0.22, Color(0.90, 0.90, 0.90), 0.0],
	"leaf": ["grass_dry", 0.7, 0.96, 0.0, Color(1.10, 1.30, 0.95), 0.0],
	"solar": ["", 1.0, 0.22, 0.55, Color(0.07, 0.12, 0.20), 0.0],
}
static var _cache := {}

const SHADER := preload("res://shaders/building.gdshader")
## How each role ages (shaders/weathering.gdshaderinc). A role that is not here (glass, lamps, flags) stays as it is.
const AGE := {
	"wall_concrete": {"grime": 0.80, "roofing": 1.0},
	"plaster": {"grime": 0.85, "roofing": 1.0},
	"stone": {"grime": 0.70, "roofing": 0.9},
	"brick": {"grime": 0.70},
	"cladding": {"grime": 0.50, "rust": 0.14, "seams": 1.0, "bleach": 0.5},
	"metal": {"grime": 0.50, "rust": 0.34},
	"steel_dark": {"grime": 0.50, "rust": 0.34},
	"paint": {"grime": 0.60, "rust": 0.34, "bleach": 1.0},
	"hazard": {"grime": 0.60, "rust": 0.45, "bleach": 0.8},
	"copper": {"grime": 0.85, "bleach": 0.8},
	"gold": {"grime": 0.30},
	"roof_slate": {"grime": 0.45, "moss": 0.55},
	"roof_tile": {"grime": 0.55, "moss": 0.65},
	"wood": {"grime": 0.65, "bleach": 0.5},
	"camo": {"grime": 0.45, "bleach": 0.4},
	"net": {"grime": 0.20},
	"sandbag": {"grime": 0.45},
	"earth": {"grime": 0.10},
	"turf": {"grime": 0.0},
	"leaf": {"grime": 0.0},
	"gravel": {"grime": 0.25},
	"asphalt": {"grime": 0.40},
	"pavers": {"grime": 0.45},
}
static var _noise: NoiseTexture2D

## The weathered version of a role's plain material; the plain one stays with it (plain) for whoever needs its colour and
## textures: the wounds, the fires and the building sites.
static func weathered(role: String, plain_material: Material) -> Material:
	if not AGE.has(role) or not plain_material is BaseMaterial3D:
		return plain_material
	var key := "w:" + role
	if _cache.has(key):
		return _cache[key]
	var m := ShaderMaterial.new()
	m.shader = SHADER
	copy_look(plain_material, m)
	age(role, m)
	m.set_meta("plain", plain_material)
	_cache[key] = m
	return m

## Parts that turn or swing (the model's own objects move_<role>, bl_kit.py): the material of their role, in motion.
const MOVING := preload("res://shaders/building_moving.gdshader")
static func moving(role: String) -> ShaderMaterial:
	var key := "m:" + role
	if not _cache.has(key):
		var m := ShaderMaterial.new()
		m.shader = MOVING
		var source: BaseMaterial3D = blend_material(role)
		copy_look(source, m)
		age(role, m)
		m.set_meta("plain", source)
		_cache[key] = m
	return _cache[key]

## The flags on a building's poles: the owner's own, where its picture is known (world.gd tells it for each colour of a match).
const FLAG := preload("res://shaders/flag.gdshader")
static var pictures := {}        # the owner's colour (html) -> its flag
static func flag(tint: Color) -> ShaderMaterial:
	var key := "b:banner" + tint.to_html()
	var picture: Texture2D = pictures.get(tint.to_html())
	if not _cache.has(key):
		var m := ShaderMaterial.new()
		m.shader = FLAG
		m.set_shader_parameter("albedo", tint)
		var cloth := StandardMaterial3D.new()      # as the building site and the ruin draw it
		cloth.albedo_color = tint
		cloth.roughness = 0.9
		cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.set_meta("plain", cloth)
		_cache[key] = m
	if picture != null and not _cache[key].get_shader_parameter("pictured"):
		_cache[key].set_shader_parameter("picture", picture)
		_cache[key].set_shader_parameter("pictured", true)
	return _cache[key]

## A flag for a pole the game itself puts up (world.add_flag): a sheet of this size flying along +x from the origin.
static var _sheet: ArrayMesh
static func flag_sheet(size: Vector2) -> ArrayMesh:
	if _sheet != null: return _sheet
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	var at := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var pole := PackedVector2Array()
	var way := PackedFloat32Array()
	var index := PackedInt32Array()
	for j in range(6):
		for i in range(11):
			at.append(Vector3(size.x * i / 10.0, size.y * (0.5 - j / 5.0), 0))
			n.append(Vector3.BACK)
			uv.append(Vector2(i / 10.0, j / 5.0))
			pole.append(Vector2.ZERO)
			way.append_array([0.0, 4.0 + (size.x + 8.0) / 16.0, 1.0, PI * 0.5])
			if i < 10 and j < 5:
				var k := j * 11 + i
				index.append_array([k, k + 1, k + 12, k, k + 12, k + 11])
	a[Mesh.ARRAY_VERTEX] = at
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_TEX_UV2] = pole
	a[Mesh.ARRAY_CUSTOM0] = way
	a[Mesh.ARRAY_INDEX] = index
	_sheet = ArrayMesh.new()
	_sheet.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return _sheet

static func plain(m: Material) -> Material:
	return m.get_meta("plain") if m is ShaderMaterial and m.has_meta("plain") else m

## Colour, textures and finish of a standard material, handed to a shader that names them alike.
static func copy_look(from: BaseMaterial3D, to: ShaderMaterial) -> void:
	to.set_shader_parameter("albedo", from.albedo_color)
	if from.albedo_texture != null:
		to.set_shader_parameter("texture_albedo", from.albedo_texture)
	if from.normal_enabled and from.normal_texture != null:
		to.set_shader_parameter("texture_normal", from.normal_texture)
		to.set_shader_parameter("normal_scale", from.normal_scale)
	if from.roughness_texture != null:
		to.set_shader_parameter("texture_roughness", from.roughness_texture)
	to.set_shader_parameter("uv1_scale", from.uv1_scale)
	to.set_shader_parameter("roughness", from.roughness)
	to.set_shader_parameter("metallic", from.metallic)

static func age(role: String, m: ShaderMaterial) -> void:
	if not AGE.has(role):
		return
	if _noise == null:
		_noise = NoiseTexture2D.new()
		_noise.width = 512
		_noise.height = 512
		_noise.seamless = true
		_noise.generate_mipmaps = true
		var layers := FastNoiseLite.new()
		layers.seed = 77
		layers.frequency = 0.018
		layers.fractal_octaves = 5
		_noise.noise = layers
	m.set_shader_parameter("aged", true)
	m.set_shader_parameter("age_noise", _noise)
	for what in AGE[role]:
		m.set_shader_parameter(what, AGE[role][what])

## The material of a Blender-model role.
static func blend_material(role: String, tint := Color.WHITE) -> Material:
	if role == "banner":
		return flag(tint)
	var key := "b:" + role
	if _cache.has(key):
		return _cache[key]
	var def: Array = BLEND_ROLES.get(role, ["concrete_smooth", 3.0, 0.92, 0.0, Color(0.62, 0.60, 0.57), 0.0])
	var m := StandardMaterial3D.new()
	if str(def[0]) != "":
		m.albedo_texture = load(MAT + "%s_albedo.png" % def[0])
		var normal = load(MAT + "%s_normal.png" % def[0]) if ResourceLoader.exists(MAT + "%s_normal.png" % def[0]) else null
		if normal != null:
			m.normal_enabled = true
			m.normal_texture = normal
			m.normal_scale = 0.8
		var rough = load(MAT + "%s_roughness.png" % def[0]) if ResourceLoader.exists(MAT + "%s_roughness.png" % def[0]) else null
		if rough != null:
			m.roughness_texture = rough
			m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		m.uv1_scale = Vector3(1.0 / float(def[1]), 1.0 / float(def[1]), 1.0)
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.roughness = float(def[2])
	m.metallic = float(def[3])
	m.albedo_color = def[4]
	m.vertex_color_use_as_albedo = true
	if float(def[5]) > 0.0:
		m.emission_enabled = true
		m.emission = def[4]
		m.emission_energy_multiplier = float(def[5])
	if role in ["glow_window", "glass"]:
		m.set_meta("window", true)            # a building that is hit loses its power: its copies of these stay dark
	if role == "glow_window":
		m.emission_enabled = true
		m.emission = Color(1.0, 0.72, 0.38)
		m.emission_energy_multiplier = _window_glow
	if role == "glass":
		# Offices, schools, halls: at night some of the rooms behind their glass are lit (the UVs are in metres: a cell is a room).
		m.emission_enabled = true
		m.emission = Color(1.0, 0.80, 0.52)
		m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		m.emission_texture = _rooms()
		m.emission_energy_multiplier = _window_glow * 0.8
		m.uv1_scale = Vector3(1.0 / (ROOMS * 1.9), 1.0 / (ROOMS * 2.8), 1.0)
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_cache[key] = m
	return m

const ROOMS := 16
static func _rooms() -> ImageTexture:
	var rng := RandomNumberGenerator.new()
	rng.seed = 311
	var image := Image.create(ROOMS, ROOMS, false, Image.FORMAT_RGB8)
	for x in range(ROOMS):
		for y in range(ROOMS):
			var light := rng.randf_range(0.55, 1.0) if rng.randf() < 0.38 else 0.0
			image.set_pixel(x, y, Color(light, light * rng.randf_range(0.92, 1.0), light * rng.randf_range(0.8, 1.15)))
	return ImageTexture.create_from_image(image)

const PROP_NO_SHADOW_ROLES := [
	"paint", "dark", "glow_window", "glow_warm", "glow_red", "glow_green", "glow_cyan", "glow_dim",
	"hazard", "sandbag", "banner", "glass", "pavers", "turf", "earth", "gravel", "asphalt", "solar",
]
const DETAIL_CULL_ROLES := ["glow_warm", "glow_red", "glow_green", "glow_cyan", "glow_dim", "hazard", "sandbag", "banner"]

## Dynamic window glow multiplier controlled by ambience.gd (1.0 in daylight, up to 2.6 at dusk/winter/crisis).
static var _window_glow := 0.0
static func set_window_glow_scale(scale: float) -> void:
	_window_glow = maxf(scale - 1.0, 0.0) * 1.1
	if _cache.get("b:glow_window") is StandardMaterial3D:
		_cache["b:glow_window"].emission_energy_multiplier = _window_glow
	if _cache.get("b:glass") is StandardMaterial3D:
		_cache["b:glass"].emission_energy_multiplier = _window_glow * 0.8
	for r in ["glow_warm", "glow_cyan", "glow_dim"]:
		var k: String = "b:" + r
		if _cache.has(k) and _cache[k] is StandardMaterial3D:
			var m := _cache[k] as StandardMaterial3D
			var base_e := float(BLEND_ROLES[r][5])
			m.emission_energy_multiplier = base_e * scale

## The red lamps on masts and chimneys: `power` times their light by day.
static func set_beacon(power: float) -> void:
	if _cache.get("b:glow_red") is StandardMaterial3D:
		_cache["b:glow_red"].emission_energy_multiplier = float(BLEND_ROLES.glow_red[5]) * power

## An instance of a Blender-made model, dressed; `owner_colour` colours its banner.
static func build_blender(model: String, owner_colour := Color.WHITE) -> Node3D:
	var scene: PackedScene = load(BLEND_DIR + model + ".glb")
	if scene == null:
		return null
	var root: Node3D = scene.instantiate()
	# Keep Godot's resource cache warm only while this model has live instances.
	# The instantiated nodes and material overrides remain independent.
	root.set_meta("_model_source", scene)
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = mi.mesh
		if mesh == null:
			continue
		var primary_role := ""
		for s in range(mesh.get_surface_count()):
			var src: Material = mesh.surface_get_material(s)
			var rname := src.resource_name if src != null else ""
			if primary_role == "":
				primary_role = rname
			var moves: bool = str(mi.name).begins_with("move_") and rname != "banner"
			mi.set_surface_override_material(s, moving(rname) if moves else weathered(rname, blend_material(rname, owner_colour)))
		var aabb: AABB = mi.get_aabb()
		var max_dim: float = maxf(aabb.size.x, maxf(aabb.size.y, aabb.size.z))
		if primary_role in PROP_NO_SHADOW_ROLES or aabb.size.y < 1.35 or max_dim < 2.6:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if max_dim > 0.01 and (max_dim < 2.8 or primary_role in DETAIL_CULL_ROLES):
			mi.visibility_range_end = 205.0
			mi.visibility_range_end_margin = 16.0
			mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		if str(mi.name).begins_with("move_"):
			mi.extra_cull_margin = 3.0              # (a turning radar leaves the box it was drawn in)
			if primary_role == "banner":
				mi.visibility_range_end = 320.0
		mi.set_meta("architecture", true)
	# Empty nodes Smoke_Industry_N / Smoke_Home_N at chimney tops become the markers ambience.gd looks for.
	var own := 0
	for node in root.find_children("Smoke_*", "Node3D", true, false):
		var industry: bool = str(node.name).begins_with("Smoke_Industry")
		var marker := Marker3D.new()
		marker.name = ("SmokeIndustry%d" if industry else "SmokeHome%d") % own
		root.add_child(marker)
		marker.transform = _local_transform(node, root)
		own += 1
	return root

static func has_blender(model: String) -> bool:
	return ResourceLoader.exists(BLEND_DIR + model + ".glb")

## A node's transform in `root`'s space (the model is not in the tree yet, so global_transform is not available).
static func _local_transform(node: Node3D, root: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var n: Node = node
	while n != null and n != root:
		if n is Node3D:
			t = (n as Node3D).transform * t
		n = n.get_parent()
	return t

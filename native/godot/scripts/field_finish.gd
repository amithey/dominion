extends RefCounted
## How each army's equipment looks in the field: the camouflage it paints on vehicles and helicopters and prints on uniforms, and the
## wear a unit shows as it takes damage. Patterns are drawn by shaders/camo.gdshaderinc. An army keeps its own paint whichever seat
## it plays; sides are told apart by the nation's colour on the recognition panels, sleeves and helmet bands, not by the paint.
enum {PLAIN, BLOTCH, BANDS, DIGITAL}

## scheme -> [pattern, ground coat, second colour, third colour]
const VEHICLES := {
	"nato": [BLOTCH, "484d30", "40301f", "1b1c18"],         # CARC green, brown and black
	"olive": [PLAIN, "484a2f", "484a2f", "484a2f"],
	"russian": [BANDS, "434629", "6f6142", "1f211a"],       # protective green with sand and black strokes
	"desert": [PLAIN, "746845", "746845", "746845"],
	"desert_brown": [BLOTCH, "877250", "5f472f", "474430"],
	"desert_bands": [BANDS, "877250", "58462e", "3c3c28"],
	"sinai": [PLAIN, "5e5843", "5e5843", "5e5843"],         # the grey-tan of the Israeli armoured corps
	"pla": [DIGITAL, "545236", "2e3020", "80704e"],
	"digital_green": [DIGITAL, "494c30", "2a2c1f", "6e6242"],
	"digital_desert": [DIGITAL, "85714f", "5f4d33", "45412f"],
	"jgsdf": [BLOTCH, "404528", "49371f", "3b2c1c"],        # two tones, green and brown
	"rok": [BLOTCH, "42472b", "4c3a24", "1c1d17"],
	"uk": [BLOTCH, "474a30", "21221c", "21221c"],           # green and black
	"steppe": [BANDS, "524f30", "2f301e", "6e6041"],
}
## Aircraft: [pattern, upper coat, second colour, third colour, underside]
const AIRCRAFT := {
	"ghost": [BLOTCH, "5e666d", "4c545c", "4c545c", "747c81"],            # two greys, darker over the back
	"nato_grey": [PLAIN, "586067", "586067", "586067", "6e777c"],
	"flanker": [BLOTCH, "5e6d78", "405262", "748188", "73828b"],          # blue-greys of the Russian fighter arm
	"pla_grey": [PLAIN, "687276", "687276", "687276", "7f888a"],
	"desert_air": [BLOTCH, "7a694d", "59442d", "4f5338", "717b81"],       # sand, brown and green over a pale grey belly
	"asia_minor": [BLOTCH, "7e6e4f", "4e4b32", "5b422b", "747e83"],
	"jungle": [BLOTCH, "424b32", "2f3927", "594c34", "707878"],
	"island_blue": [BLOTCH, "4f6271", "394a59", "394a59", "747f85"],
}
const AIRCRAFT_SCHEME := {
	"usa": "ghost", "blue": "ghost", "russia": "flanker", "ukraine": "flanker", "china": "pla_grey", "red": "pla_grey", "germany": "nato_grey",
	"green": "nato_grey", "uk": "nato_grey", "italy": "nato_grey", "netherlands": "ghost", "france": "nato_grey", "australia": "ghost",
	"south_korea": "ghost", "turkiye": "ghost", "india": "nato_grey", "pakistan": "ghost", "saudi": "nato_grey", "israel": "desert_air",
	"iran": "asia_minor", "gold": "asia_minor", "egypt": "desert_air", "japan": "island_blue", "indonesia": "island_blue", "brazil": "jungle",
	"north_korea": "jungle", "iraq": "asia_minor", "syria": "asia_minor", "ethiopia": "jungle", "sudan": "desert_air", "yemen": "asia_minor",
	"houthis": "asia_minor", "nigeria": "jungle", "south_sudan": "jungle", "afghanistan": "asia_minor",
}
const VEHICLE_SCHEME := {
	"usa": "desert", "blue": "desert", "china": "pla", "red": "pla", "germany": "nato", "green": "nato", "italy": "nato", "netherlands": "nato",
	"france": "nato", "iran": "desert_brown", "gold": "desert_brown", "russia": "russian", "india": "olive", "japan": "jgsdf", "turkiye": "olive",
	"israel": "sinai", "uk": "uk", "south_korea": "rok", "saudi": "desert", "brazil": "nato", "indonesia": "digital_green",
	"ukraine": "digital_green", "north_korea": "steppe", "egypt": "desert", "australia": "nato", "pakistan": "digital_desert",
	"iraq": "desert_brown", "syria": "desert_bands", "afghanistan": "desert", "yemen": "desert_bands", "houthis": "desert_brown",
	"ethiopia": "steppe", "nigeria": "olive", "sudan": "desert_brown", "south_sudan": "steppe",
}
## uniform -> [pattern, cloth, second colour, third colour, webbing]
const UNIFORMS := {
	"multicam": [BLOTCH, "85795a", "5a5e40", "4c3d2b", "6f664b"],
	"flecktarn": [BLOTCH, "5b6540", "2f3628", "4a3626", "474c36"],
	"emr": [DIGITAL, "5a6340", "343a28", "2a2620", "434733"],
	"pixel": [DIGITAL, "75755a", "49503a", "8b8263", "55573f"],
	"pla": [DIGITAL, "79744f", "46502f", "3a3022", "57573c"],
	"olive": [PLAIN, "5f6143", "5f6143", "5f6143", "4c4e38"],
	"woodland": [BLOTCH, "57603c", "33291d", "20211a", "43472f"],
	"desert": [BLOTCH, "a08c66", "7c6548", "8b7c5b", "796b4d"],
	"dpm": [BANDS, "6b6d47", "3d3324", "2a2d20", "4e503a"],
	"khaki": [PLAIN, "8d7d5a", "8d7d5a", "8d7d5a", "5d5540"],
}
const UNIFORM_OF := {
	"usa": "multicam", "blue": "multicam", "china": "pla", "red": "pla", "germany": "flecktarn", "green": "flecktarn", "italy": "woodland",
	"netherlands": "flecktarn", "france": "multicam", "iran": "desert", "gold": "desert", "russia": "emr", "india": "woodland", "japan": "flecktarn",
	"turkiye": "pixel", "israel": "olive", "uk": "multicam", "south_korea": "pixel", "saudi": "desert", "brazil": "woodland",
	"indonesia": "dpm", "ukraine": "pixel", "north_korea": "khaki", "egypt": "desert", "australia": "multicam", "pakistan": "desert",
	"iraq": "woodland", "syria": "woodland", "afghanistan": "khaki", "yemen": "khaki", "houthis": "khaki", "ethiopia": "woodland",
	"nigeria": "woodland", "sudan": "desert", "south_sudan": "olive",
}

static func _identity(w: Node, owner: int) -> String:
	return preload("res://scripts/factions.gd").identity(w, owner)

## The paint scheme of `owner`'s vehicles; a nation without one of its own takes one by its seat.
static func vehicle_scheme(w: Node, owner: int) -> Array:
	var id := _identity(w, owner)
	return VEHICLES[VEHICLE_SCHEME.get(id, ["nato", "desert_brown", "olive", "steppe"][posmod(owner, 4)])]

static func uniform_scheme(w: Node, owner: int) -> Array:
	var id := _identity(w, owner)
	return UNIFORMS[UNIFORM_OF.get(id, ["woodland", "desert", "pixel", "khaki"][posmod(owner, 4)])]

## The colour of the ground a vehicle carries on its plates: dark earth in green country, pale dust in dry.
static func soil(w: Node) -> Color:
	var climate = w.get("climate")
	var dry: float = clampf(climate.x, 0.0, 1.0) if climate is Vector3 else 0.4
	return Color("5a4e38").lerp(Color("a08c62"), smoothstep(0.3, 0.85, dry))

const ARMOUR_SHEET := "res://assets/art/materials/units/armour_plates.png"    # made by native/tools/textures/make_plate_detail.py
const AIRCRAFT_SHEET := "res://assets/art/materials/units/aircraft_skin.png"

## Gives a painted vehicle.gdshader surface its seams, bolts and hatches. `size`: the metres one sheet covers on the unit as the game
## scales it; `curve`: how tightly (1 / metres) a surface may bend and still carry them.
static func metalwork(m: ShaderMaterial, sheet: String, size: float, curve: float, strength := 1.0) -> void:
	m.set_shader_parameter("plate_tex", load(sheet))
	m.set_shader_parameter("plates", strength)
	m.set_shader_parameter("plate_size", size)
	m.set_shader_parameter("plate_curve", curve)

## Paints a vehicle.gdshader material as `owner`'s ground equipment. `coat` false: only the dirt (rubber, canvas, bare metal).
static func dress(m: ShaderMaterial, w: Node, owner: int, coat := true) -> void:
	m.set_shader_parameter("dust_color", soil(w))
	m.set_shader_parameter("dust_height", 1.25)
	if not coat:
		return
	metalwork(m, ARMOUR_SHEET, 2.4, 3.0)
	var scheme := vehicle_scheme(w, owner)
	m.set_shader_parameter("paint", Color(scheme[1]))
	m.set_shader_parameter("camo_kind", scheme[0])
	m.set_shader_parameter("camo_b", Color(scheme[2]))
	m.set_shader_parameter("camo_c", Color(scheme[3]))

## Helicopters wear their army's colours, a shade darker and without the mud.
static func dress_helicopter(m: ShaderMaterial, w: Node, owner: int) -> void:
	var scheme := vehicle_scheme(w, owner)
	m.set_shader_parameter("paint", Color(scheme[1]).darkened(0.22))
	m.set_shader_parameter("camo_kind", scheme[0])
	m.set_shader_parameter("camo_b", Color(scheme[2]).darkened(0.15))
	m.set_shader_parameter("camo_c", Color(scheme[3]).darkened(0.15))

## Sheet metal: panel lines and rivets, and the film the airflow draws back over them.
static func airframe(m: ShaderMaterial, streaks := 1.0) -> void:
	metalwork(m, AIRCRAFT_SHEET, 2.4, 2.6)
	m.set_shader_parameter("airflow", streaks)

## A combat jet in its air force's colours, pale underneath.
static func dress_jet(m: ShaderMaterial, w: Node, owner: int) -> void:
	var scheme: Array = AIRCRAFT[AIRCRAFT_SCHEME.get(_identity(w, owner), ["ghost", "asia_minor", "nato_grey", "flanker"][posmod(owner, 4)])]
	m.set_shader_parameter("paint", Color(scheme[1]))
	m.set_shader_parameter("camo_kind", scheme[0])
	m.set_shader_parameter("camo_scale", 0.7)
	m.set_shader_parameter("camo_b", Color(scheme[2]))
	m.set_shader_parameter("camo_c", Color(scheme[3]))
	m.set_shader_parameter("belly", 1.0)
	m.set_shader_parameter("belly_color", Color(scheme[4]))

## What people.gd needs to print `owner`'s uniform: the scheme, the ground's soil and the noise it is drawn from.
static func soldier_dress(w: Node, owner: int) -> Dictionary:
	var scheme := uniform_scheme(w, owner)
	var earth := soil(w)
	return {"id": "%s:%s:%d" % ["".join(scheme.slice(1)), earth.to_html(), w.noise_texture.get_instance_id()], "scheme": scheme, "soil": earth, "noise": w.noise_texture}

# ---------------------------------------------------------------- recognition panels

const PANELS := "res://data/recognition_panels.json"   # made by native/tools/models/find_panel_spots.py
static var _spots := {}
static var _panel_meshes := {}

## Lays the nation's cloth recognition panels on a vehicle's turret roof and rear deck, as armies mark their own for aircraft and
## gunners: what the strategy camera tells the sides by, now that the paint is each army's real one.
static func add_panels(file: String, base: Node3D, turret: Node3D, cloth: Material) -> void:
	if _spots.is_empty():
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(PANELS))
		_spots = parsed if parsed is Dictionary else {"none": {}}
	var here: Dictionary = _spots.get(file, {})
	for place in here:
		var parent: Node3D = turret if place == "turret" else base
		if parent == null:
			continue
		var s: Array = here[place]
		var size := Vector2(float(s[3]), float(s[4])) * 0.92
		if not _panel_meshes.has(size):
			var box := BoxMesh.new()
			box.size = Vector3(size.x, 0.024, size.y)
			_panel_meshes[size] = box
		var panel := MeshInstance3D.new()
		panel.name = "Panel_" + str(place).capitalize()
		panel.mesh = _panel_meshes[size]
		panel.material_override = cloth
		panel.position = Vector3(float(s[0]), float(s[1]), float(s[2]))
		panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		panel.visibility_range_end = 260.0
		parent.add_child(panel)

# ---------------------------------------------------------------- battle damage

const WEAR_STEPS := 8.0
const SMOKES_BELOW := 0.4      # share of its health below which a ground vehicle trails smoke
static var _smoke_process: ParticleProcessMaterial
static var _smoke_mesh: QuadMesh

## Soot and scars follow the unit's health, up and down (repairs clean it). Called for every living unit; it does something only when
## the damage crosses a step.
static func show_wear(unit: Dictionary) -> void:
	var share := clampf(1.0 - float(unit.hp) / maxf(float(unit.max_hp), 1.0), 0.0, 1.0)
	var step := int(share * WEAR_STEPS)
	if step == int(unit.get("wear_step", 0)):
		return
	unit.wear_step = step
	var worn := step / WEAR_STEPS
	for mesh_instance in unit.get("shadow_meshes", []):
		if is_instance_valid(mesh_instance):
			mesh_instance.set_instance_shader_parameter("battle_wear", worn)
	if unit.get("fly", false) or unit.get("naval", false):
		return
	var smoke = unit.get("wear_smoke")
	if share > 1.0 - SMOKES_BELOW:
		if not is_instance_valid(smoke):
			smoke = _make_smoke()
			unit.node.add_child(smoke)
			unit.wear_smoke = smoke
		smoke.emitting = true
		smoke.amount_ratio = clampf(remap(share, 1.0 - SMOKES_BELOW, 0.95, 0.35, 1.0), 0.35, 1.0)
	elif is_instance_valid(smoke):
		smoke.emitting = false

static func _make_smoke() -> GPUParticles3D:
	if _smoke_process == null:
		var p := ParticleProcessMaterial.new()
		p.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		p.emission_sphere_radius = 0.35
		p.direction = Vector3.UP
		p.spread = 12.0
		p.initial_velocity_min = 1.0
		p.initial_velocity_max = 1.9
		p.gravity = Vector3(0.35, 0.35, 0.1)
		p.damping_min = 0.1
		p.damping_max = 0.3
		p.angle_min = -180.0
		p.angle_max = 180.0
		p.angular_velocity_min = -18.0
		p.angular_velocity_max = 18.0
		p.scale_min = 0.7
		p.scale_max = 1.2
		var grow := Curve.new()
		grow.max_value = 3.0
		grow.add_point(Vector2(0.0, 0.45))
		grow.add_point(Vector2(1.0, 2.6))
		var grow_tex := CurveTexture.new()
		grow_tex.curve = grow
		p.scale_curve = grow_tex
		var fade := Gradient.new()
		fade.offsets = PackedFloat32Array([0.0, 0.12, 0.55, 1.0])
		fade.colors = PackedColorArray([Color(0.05, 0.045, 0.04, 0.0), Color(0.06, 0.055, 0.05, 0.62), Color(0.16, 0.15, 0.145, 0.34), Color(0.3, 0.29, 0.28, 0.0)])
		var fade_tex := GradientTexture1D.new()
		fade_tex.gradient = fade
		p.color_ramp = fade_tex
		_smoke_process = p
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_texture = preload("res://scripts/effects.gd").cloud_texture()
		mat.vertex_color_use_as_albedo = true
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_smoke_mesh = QuadMesh.new()
		_smoke_mesh.size = Vector2(1.5, 1.5)
		_smoke_mesh.material = mat
	var smoke := GPUParticles3D.new()
	smoke.amount = 26
	smoke.lifetime = 3.6
	smoke.local_coords = false
	smoke.process_material = _smoke_process
	smoke.draw_pass_1 = _smoke_mesh
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	smoke.position = Vector3(0.0, 1.7, -1.6)
	smoke.visibility_aabb = AABB(Vector3(-6, -2, -8), Vector3(14, 16, 16))
	return smoke

## A destroyed unit's own smoke gives way to the burning wreck.
static func stop_wear(unit: Dictionary) -> void:
	if is_instance_valid(unit.get("wear_smoke")):
		unit.wear_smoke.emitting = false

extends RefCounted
## Units drawn in few pieces. The models are made of many parts and materials (a tank: 130 surfaces, a soldier: 11), and each was a
## draw call of its own. On import (import/weld_unit.gd) everything that moves together is welded into one surface, and every
## vertex keeps the number of its material's role in CUSTOM0.x. Here a unit's separate role materials become the one material that
## carries them all; shaders/roles.gdshaderinc reads them back.
const NAME := "welded"                 # the resource name of a welded surface's stand-in material
## The order is what the imported models store: only add to the end, and reimport the models after any other change.
const UNIT_ROLES := ["paint", "metal_dark", "metal", "rubber", "dark", "glass", "markings", "wood", "canvas", "radome", "white", "deck", "hull_red"]
const PEOPLE_ROLES := ["uniform", "pants", "camo", "gear", "dark_uniform", "boot", "glove", "dark", "banner", "work_uniform", "hivis_orange",
	"hivis_yellow", "reflect", "skin", "hair", "metal", "wood", "red", "paint", "glass", "glow_cyan"]
const PLAIN := 2.0                     # role_kind.w above 1: a plain material (glass, skin), drawn without paint, dirt or cloth

static func _read(m: ShaderMaterial, name: String, fallback: Variant) -> Variant:
	var v = m.get_shader_parameter(name)
	return fallback if v == null else v

static func _plain(m: StandardMaterial3D) -> Array:
	return [m.albedo_color, Color(m.metallic, m.roughness, m.metallic_specular, PLAIN), m.emission_energy_multiplier if m.emission_enabled else 0.0]

static func _filled(out: ShaderMaterial, rows: Array) -> ShaderMaterial:
	var paint := PackedColorArray()
	var kind := PackedVector4Array()
	var glow := PackedFloat32Array()
	for row in rows:
		var k: Color = row[1]
		paint.append(row[0])
		kind.append(Vector4(k.r, k.g, k.b, k.a))
		glow.append(row[2])
	out.set_shader_parameter("by_role", true)
	out.set_shader_parameter("role_paint", paint)
	out.set_shader_parameter("role_kind", kind)
	out.set_shader_parameter("role_glow", glow)
	return out

## One material for a vehicle, ship or aircraft: `of` gives the material a role had on its own. The coat of "paint" (camouflage,
## plates, rust, the airflow's streaks) is the whole material's; role_kind.w says how much of the plates another role takes.
static func unit_material(of: Callable, tracks := false) -> ShaderMaterial:
	var coat: ShaderMaterial = of.call("paint")
	var out: ShaderMaterial = coat.duplicate()
	if tracks:
		out.shader = load("res://shaders/vehicle_tracks.gdshader")
	var full: float = _read(coat, "plates", 0.0)
	var rows := []
	for role in UNIT_ROLES:
		var m: Material = of.call(role)
		if m is StandardMaterial3D:
			rows.append(_plain(m))
			continue
		var s := m as ShaderMaterial
		var c: Color = _read(s, "paint", Color.WHITE)
		c.a = _read(s, "shade", 1.0)
		var share := 1.0 if role == "paint" else clampf(float(_read(s, "plates", 0.0)) / maxf(full, 0.001), 0.0, 0.94)
		rows.append([c, Color(_read(s, "metal", 0.0), _read(s, "field_wear", 1.0), 1.0 if _read(s, "cloth", false) else 0.0, share), 0.0])
	return _filled(out, rows)

## One material for a soldier. role_kind: how strongly the camouflage shows, shine, unused, plain.
static func people_material(of: Callable) -> ShaderMaterial:
	var cloth: Material = of.call("uniform")
	var out: ShaderMaterial
	if cloth is ShaderMaterial:
		out = cloth.duplicate()
	else:                                                            # no camouflage asked for: every role is plain
		out = ShaderMaterial.new()
		out.shader = load("res://shaders/soldier.gdshader")
	var rows := []
	for role in PEOPLE_ROLES:
		var m: Material = of.call(role)
		if m is StandardMaterial3D:
			rows.append(_plain(m))
			continue
		var s := m as ShaderMaterial
		rows.append([_read(s, "cloth", Color.WHITE), Color(_read(s, "printed", 0.0) if int(_read(s, "camo_kind", 0)) > 0 else 0.0, _read(s, "shine", 0.0), 0.0, 0.0), 0.0])
	return _filled(out, rows)

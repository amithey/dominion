extends RefCounted
## The foot soldiers and the workers, made and animated in Blender (native/tools/models/blender/build_infantry.py ->
## assets/art/blender/people/inf_<kind>.glb): ten people on one humanoid rig with the clips idle_gun, run_gun, idle_shoot, death and
## interact, the weapon held in both hands in every clip. Here they are matched to the game's unit keys and dressed per nation: the
## uniform and trousers in the nation's field colours, the shoulder patches in the flag colour, everything else as modelled.
const DIR := "res://assets/art/blender/people/"
## unit key -> model kind (national variants are looked up through their base unit by the caller)
const KIND := {"soldier": "rifleman", "sniper": "sniper", "commando": "commando", "rocketSoldier": "rocket", "atgmTeam": "atgm",
	"manpads": "manpads", "medic": "medic", "worker": "worker", "fpvTeam": "fpv", "scoutTeam": "scout", "machineGunTeam": "mg",
	"mortarTeam": "mortar", "recoillessTeam": "rcl"}
## The run clip was authored for this ground speed in the model's own metres.
const RUN_SPEED := 3.2
const HEAD_SCALE := 1.05
static var _cache := {}
const Welded := preload("res://scripts/welded.gd")

static func has(key: String) -> bool:
	return KIND.has(key) and ResourceLoader.exists(DIR + "inf_%s.glb" % KIND[key])

## The model for a unit key, dressed for `owner`'s colours (uniform, nation); null when there is none. `dress` (field_finish.gd
## soldier_dress) prints the army's camouflage on the cloth; without it the uniform is one colour.
static func build(key: String, uniform: Color, pants: Color, nation: Color, skin := Color(0.85, 0.66, 0.5), dress := {}) -> Node3D:
	if not has(key):
		return null
	var scene: PackedScene = load(DIR + "inf_%s.glb" % KIND[key])
	var root: Node3D = scene.instantiate()
	# Keep Godot's resource cache warm only while this model has live instances.
	# The instantiated nodes and material overrides remain independent.
	root.set_meta("_model_source", scene)
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (mi as MeshInstance3D).mesh
		for s in range(mesh.get_surface_count()):
			var src: Material = mesh.surface_get_material(s)
			var role := src.resource_name if src != null else ""
			(mi as MeshInstance3D).set_surface_override_material(s, whole(uniform, pants, nation, skin, dress) if role == Welded.NAME else material(role, uniform, pants, nation, skin, dress))
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		(mi as MeshInstance3D).extra_cull_margin = 1.0   # skinned: the rest-pose bounds are not where the limbs end up
	# Men of real proportions: the head is only a touch larger than life, and the nation's colour on the helmet band and both sleeves
	# tells one side from the other. The bone's own rest scale, so the clips (rotations only) keep it.
	for sk in root.find_children("*", "Skeleton3D", true, false):
		var head: int = (sk as Skeleton3D).find_bone("head")
		if head >= 0:
			(sk as Skeleton3D).set_bone_rest(head, Transform3D((sk as Skeleton3D).get_bone_rest(head).basis.scaled(Vector3.ONE * HEAD_SCALE), (sk as Skeleton3D).get_bone_rest(head).origin))
			(sk as Skeleton3D).reset_bone_pose(head)
	root.set_meta("people", true)
	return root

## The skin tone of a nation's people, by the region it belongs to (districts.home_style).
static func skin_for(style: String, variation: float) -> Color:
	var c: Color = {"euro": Color(0.86, 0.68, 0.55), "us": Color(0.84, 0.64, 0.5), "med": Color(0.74, 0.54, 0.4), "asia": Color(0.84, 0.66, 0.48),
		"arab": Color(0.7, 0.5, 0.36), "india": Color(0.56, 0.38, 0.27), "africa": Color(0.38, 0.25, 0.17)}.get(style, Color(0.85, 0.66, 0.5))
	return c.lightened(variation * 0.1) if variation > 0.0 else c.darkened(-variation * 0.12)

## Cloth and kit that take the army's print: role -> [how strongly it shows, shine].
const CLOTH := {"uniform": [1.0, 0.0], "pants": [1.0, 0.0], "camo": [1.0, 0.0], "gear": [0.35, 0.05], "dark_uniform": [0.0, 0.0],
	"boot": [0.0, 0.5], "glove": [0.0, 0.2], "dark": [0.0, 0.6], "banner": [0.0, 0.0],
	"work_uniform": [0.0, 0.0], "hivis_orange": [0.0, 0.1], "hivis_yellow": [0.0, 0.6], "reflect": [0.0, 0.6]}

static func _cloth(role: String, nation: Color, dress: Dictionary) -> Material:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/soldier.gdshader")
	m.set_shader_parameter("noise_tex", dress.noise)
	m.set_shader_parameter("soil", dress.soil)
	m.set_shader_parameter("printed", CLOTH[role][0])
	m.set_shader_parameter("shine", CLOTH[role][1])
	var scheme: Array = dress.scheme
	var c := Color(scheme[1])
	match role:
		"gear": c = Color(scheme[4])
		"dark_uniform": c = Color(0.105, 0.11, 0.115)
		"boot": c = Color(0.16, 0.125, 0.09)
		"glove": c = Color(0.13, 0.12, 0.1)
		"dark": c = Color(0.115, 0.115, 0.12)
		"banner": c = nation
		"work_uniform": c = Color(0.17, 0.2, 0.26)      # washed-out navy drill
		"hivis_orange": c = Color(0.86, 0.3, 0.07)
		"hivis_yellow": c = Color(0.8, 0.6, 0.1)
		"reflect": c = Color(0.66, 0.67, 0.62)
	m.set_shader_parameter("cloth", c)
	m.set_shader_parameter("camo_kind", scheme[0] if CLOTH[role][0] > 0.0 else 0)
	m.set_shader_parameter("camo_b", Color(scheme[2]))
	m.set_shader_parameter("camo_c", Color(scheme[3]))
	return m

## The one material of a figure whose parts were welded on import (welded.gd).
static func whole(uniform: Color, pants: Color, nation: Color, skin: Color, dress: Dictionary) -> Material:
	var key := "whole|%s|%s|%s|%s|%s" % [uniform.to_html(), pants.to_html(), nation.to_html(), skin.to_html(), dress.get("id", "")]
	if not _cache.has(key):
		_cache[key] = Welded.people_material(func(role): return material(role, uniform, pants, nation, skin, dress))
	return _cache[key]

static func material(role: String, uniform: Color, pants: Color, nation: Color, skin := Color(0.85, 0.66, 0.5), dress := {}) -> Material:
	var key := "%s|%s|%s|%s|%s|%s" % [role, uniform.to_html(), pants.to_html(), nation.to_html() if role == "banner" else "", skin.to_html() if role == "skin" else "", dress.get("id", "")]
	if _cache.has(key):
		return _cache[key]
	if not dress.is_empty() and CLOTH.has(role):
		_cache[key] = _cloth(role, nation, dress)
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = false
	m.roughness = 0.85
	var c := Color(0.5, 0.5, 0.5)
	match role:
		"uniform": c = uniform
		"pants": c = pants
		"dark_uniform": c = Color(0.1, 0.11, 0.12)
		"camo": c = Color(0.3, 0.36, 0.22)
		"work_uniform": c = Color(0.16, 0.26, 0.48)
		"gear": c = Color(0.24, 0.25, 0.19)
		"boot": c = Color(0.09, 0.075, 0.06)
		"glove": c = Color(0.12, 0.11, 0.1)
		"skin": c = skin.darkened(0.3) if not dress.is_empty() else skin   # weathered faces under a helmet, not lit masks
		"hair": c = Color(0.07, 0.05, 0.035)
		"metal":
			c = Color(0.2, 0.2, 0.21)
			m.metallic = 0.6
			m.roughness = 0.45
		"wood": c = Color(0.36, 0.22, 0.12)
		"dark": c = Color(0.03, 0.03, 0.035)
		"banner":
			c = nation
			m.vertex_color_use_as_albedo = false
		"hivis_orange":
			c = Color(1.0, 0.42, 0.04)
		"hivis_yellow":
			c = Color(0.95, 0.78, 0.04)
		"reflect":
			c = Color(0.8, 0.8, 0.7)
			m.roughness = 0.4
		"red": c = Color(0.7, 0.08, 0.08)
		"paint": c = Color(0.92, 0.92, 0.88)
		"glass":
			c = Color(0.1, 0.2, 0.26)
			m.roughness = 0.1
			m.metallic = 0.3
		"glow_cyan":
			c = Color(0.6, 0.9, 1.0)
			m.emission_enabled = true
			m.emission = c
			m.emission_energy_multiplier = 2.0
	m.albedo_color = c if role != "banner" else nation
	_cache[key] = m
	return m

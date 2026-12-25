extends RefCounted
## What crews strap to their vehicles: packs, tarpaulins, jerry cans, camouflage nets, spare track, and the commander standing in the open
## hatch until the shooting starts. The pieces come from native/tools/models/blender/build_stowage.py, the places on each model from
## find_stowage_spots.py; a vehicle's load is one mesh for its turret and one for its hull.
const KIT := "res://assets/art/vehicles/kit/stowage.glb"
const SPOTS := "res://data/stowage_spots.json"
const SEEN_TO := 80.0              # metres from the camera at which the load fades out
const QUIET := 12.0                # seconds without firing or being hit before the commander looks out again
const FIT := 0.7                   # health below which the crew stays buttoned up

static var _pieces := {}           # piece -> Mesh
static var _spots := {}
static var _loads := {}            # model file and part -> the welded mesh
static var _materials := {}

static func _read() -> void:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(SPOTS))
	_spots = parsed if parsed is Dictionary else {"none": {}}
	var scene: PackedScene = load(KIT)
	if scene == null:
		return
	var kit := scene.instantiate()
	for m in kit.find_children("*", "MeshInstance3D", true, false):
		_pieces[str(m.name)] = m.mesh
	kit.free()

static func _material(w: Node) -> ShaderMaterial:
	var earth: Color = preload("res://scripts/field_finish.gd").soil(w)
	var id := "%d:%s" % [w.noise_texture.get_instance_id(), earth.to_html()]
	if not _materials.has(id):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/vehicle.gdshader")
		m.set_shader_parameter("noise_tex", w.noise_texture)
		m.set_shader_parameter("paint", Color.WHITE)        # the pieces carry their own colours
		m.set_shader_parameter("dust_color", earth)
		m.set_shader_parameter("field_wear", 0.5)
		_materials[id] = m
	return _materials[id]

static func _show(mesh: Mesh, name: String, parent: Node3D, w: Node) -> MeshInstance3D:
	var out := MeshInstance3D.new()
	out.name = name
	out.mesh = mesh
	out.material_override = _material(w)
	out.visibility_range_end = SEEN_TO
	out.visibility_range_end_margin = 8.0
	out.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	parent.add_child(out)
	return out

## Loads a vehicle built from model `file`. Returns the commander, or null where there is none.
static func add(w: Node, file: String, base: Node3D, turret: Node3D) -> MeshInstance3D:
	if _spots.is_empty():
		_read()
	var here: Dictionary = _spots.get(file, {})
	var commander: MeshInstance3D = null
	for part in here:
		var parent: Node3D = turret if part == "turret" else base
		if parent == null:
			continue
		var id: String = file + "/" + part
		if not _loads.has(id):
			var tool := SurfaceTool.new()
			for s in here[part]:
				if _pieces.has(s[0]):
					tool.append_from(_pieces[s[0]], 0, Transform3D(Basis(Vector3.UP, int(s[4]) * PI / 2.0), Vector3(s[1], s[2], s[3])))
			_loads[id] = tool.commit()
		_show(_loads[id], "Stowage_" + str(part).capitalize(), parent, w)
		for s in here[part]:
			if s[0] == "Hatch" and _pieces.has("Commander"):
				commander = _show(_pieces["Commander"], "Commander", parent, w)
				commander.position = Vector3(s[1], float(s[2]) + 0.02, s[3])
	return commander

## The commander drops inside when the vehicle fires, is hit or is badly hurt, and comes up again once it is quiet.
static func watch(unit: Dictionary, now: float) -> void:
	var man = unit.get("commander")
	if man == null or not is_instance_valid(man):
		return
	var out: bool = now - maxf(float(unit.get("last_fire", -100.0)), float(unit.get("last_hit", -100.0))) > QUIET and float(unit.hp) > float(unit.max_hp) * FIT
	if man.visible != out:
		man.visible = out

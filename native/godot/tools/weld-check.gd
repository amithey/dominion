extends SceneTree
## Every unit model was welded on import (import/weld_unit.gd): one surface a mesh, no triangle lost on the way, the moving parts and
## markers still there under their names, each mesh with its coarser copy for the shadows. Reads the .glb files themselves to compare.
const Weld := preload("res://scripts/welded.gd")
const LEAVE := ["loiterer", "shahed", "harop", "seaDrone"]      # the two-material drones (craft_models.gd BANDED)
const KEEP := ["Turret", "Gun", "Radar", "Muzzle", "Hull_Bow", "Waterline", "Rotor_Main", "Rotor_Tail", "Fenestron", "Propeller", "Track_L", "Track_R", "Gear"]
var errors: Array[String] = []
var passed := 0
func check(ok: bool, label: String) -> void:
	print(("ok   " if ok else "FAIL ") + label)
	if ok: passed += 1
	else: errors.append(label)

func _initialize() -> void:
	for dir in ["res://assets/art/vehicles/", "res://assets/art/aircraft/", "res://assets/art/ships/", "res://assets/art/blender/people/"]:
		var bad := PackedStringArray()
		var files := 0
		var before := 0
		var after := 0
		for file in DirAccess.get_files_at(dir):
			if not file.ends_with(".glb"): continue
			files += 1
			var source := read_glb(dir + file)
			var scene: Node = load(dir + file).instantiate()
			var why := look(file, scene, source, dir.contains("people"))
			before += source.surfaces
			for mi in scene.find_children("*", "MeshInstance3D", true, false): after += mi.mesh.get_surface_count()
			if why != "": bad.append("%s (%s)" % [file, why])
			scene.free()
		check(bad.is_empty(), "%s: %d models welded, %d surfaces became %d%s" % [dir.trim_suffix("/").get_file(), files, before, after, "" if bad.is_empty() else "; wrong: " + ", ".join(bad.slice(0, 8))])
	print("WELD %d passed, %d failed" % [passed, errors.size()])
	print("WELD PASS" if errors.is_empty() else "WELD FAIL")
	quit(0 if errors.is_empty() else 1)

func look(file: String, scene: Node, source: Dictionary, people: bool) -> String:
	var whole: bool = file.get_slice("__", 0) in LEAVE
	var tris := 0
	for mi in scene.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count(): tris += mi.mesh.surface_get_array_index_len(s) / 3
		if whole: continue
		if mi.mesh.get_surface_count() != 1 or mi.mesh.surface_get_material(0).resource_name != Weld.NAME: return "%s is in %d pieces" % [mi.name, mi.mesh.get_surface_count()]
		# A bent figure casts its shadow from its own vertices: with a copy of other vertices it tears to pieces.
		if (mi.mesh.shadow_mesh == null) != people: return "%s: the wrong mesh for its shadow" % mi.name
	if people and scene.find_children("*", "MeshInstance3D", true, false).size() != 1: return "more than one mesh"
	if absf(tris - source.tris) > source.tris * 0.01 + 4: return "%d triangles of %d" % [tris, source.tris]
	for name in KEEP:
		if source.names.has(name) and scene.find_child(name, true, false) == null: return "lost its " + name
	return ""

## The triangles, surfaces and node names of a .glb, from the file itself.
func read_glb(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	f.seek(12)
	var length := f.get_32()
	f.get_32()
	var data: Dictionary = JSON.parse_string(f.get_buffer(length).get_string_from_utf8())
	var out := {"tris": 0, "surfaces": 0, "names": {}}
	for node in data.nodes:
		out.names[str(node.get("name", ""))] = true
		if not node.has("mesh"): continue
		for p in data.meshes[int(node.mesh)].primitives:
			out.surfaces += 1
			out.tris += int(data.accessors[int(p.indices if p.has("indices") else p.attributes.POSITION)].count) / 3
	return out

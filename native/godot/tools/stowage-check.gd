extends SceneTree
## The crews' kit (scripts/stowage.gd, data/stowage_spots.json): every listed model and piece exists, every load is welded into one mesh a
## part and rides on the turret or the hull, no piece stands on a recognition panel, and the commander ducks when the vehicle fires,
## is hit or is badly hurt, and looks out again when it is quiet.
const Stowage := preload("res://scripts/stowage.gd")
const Vehicles := preload("res://scripts/vehicle_models.gd")
var errors: Array[String] = []

class Stage extends Node3D:
	var noise_texture := NoiseTexture2D.new()
	var map := {"nations": [{"id": "usa", "name": "USA", "color": "#3377ff"}]}
	var climate := Vector3(0.35, 0.2, 0.3)

func _initialize() -> void: call_deferred("run")

func check(ok: bool, label: String) -> void:
	print(("ok   " if ok else "FAIL ") + label)
	if not ok: errors.append(label)

func run() -> void:
	var stage := Stage.new()
	root.add_child(stage)
	var spots: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Stowage.SPOTS))
	var panels: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/recognition_panels.json"))
	check(spots.size() > 150, "kit for %d models" % spots.size())
	var bad: Array[String] = []
	var commanders := 0
	for file in spots:
		var path := Vehicles.DIR + str(file) + ".glb"
		if not ResourceLoader.exists(path):
			bad.append(file + ": no such model")
			continue
		var built: Dictionary = Vehicles.build_file(stage, path, 0)
		for part in spots[file]:
			var load_node: Node = built.root.find_child("Stowage_" + str(part).capitalize(), true, false)
			if load_node == null or load_node.mesh.get_surface_count() != 1:
				bad.append("%s: its %s load is not one mesh" % [file, part])
			elif (part == "turret") != (load_node.get_parent() == built.turret):
				bad.append("%s: its %s load rides on the wrong part" % [file, part])
			for s in spots[file][part]:
				if not Stowage._pieces.has(s[0]):
					bad.append("%s: unknown piece %s" % [file, s[0]])
				var panel = panels.get(file, {}).get(part)
				if panel != null and absf(s[1] - panel[0]) < panel[3] * 0.5 and absf(s[3] - panel[2]) < panel[4] * 0.5:
					bad.append("%s: %s covers the panel" % [file, s[0]])
				commanders += int(s[0] == "Hatch")
		built.root.free()
	check(bad.is_empty(), "every load is in its place %s" % [bad.slice(0, 5)])
	check(commanders > 100, "%d commanders" % commanders)
	var man := Node3D.new()
	stage.add_child(man)
	var unit := {"commander": man, "hp": 100.0, "max_hp": 100.0}
	Stowage.watch(unit, 50.0)
	check(man.visible, "the commander looks out in peace")
	unit.last_fire = 50.0
	Stowage.watch(unit, 51.0)
	check(not man.visible, "ducks when the gun fires")
	Stowage.watch(unit, 50.0 + Stowage.QUIET + 1.0)
	check(man.visible, "comes up again when it is quiet")
	unit.last_hit = 70.0
	Stowage.watch(unit, 71.0)
	check(not man.visible, "ducks when hit")
	unit.hp = 40.0
	Stowage.watch(unit, 200.0)
	check(not man.visible, "stays inside a badly hurt vehicle")
	print("STOWAGE PASS" if errors.is_empty() else "STOWAGE FAIL %s" % [errors])
	quit(0 if errors.is_empty() else 1)

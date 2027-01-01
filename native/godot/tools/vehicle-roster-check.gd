extends SceneTree
## Every armoured-vehicle model of the roster (assets/art/vehicles/*.glb: tanks, carriers, fighting vehicles, scouts, recovery, mine and EW vehicles) works in the game the way the pilot does: both detail levels and
## the parts the game moves exist (Turret about Y, Gun with its Muzzle, wheels, the track meshes on the canonical loop), the muzzle is
## at the tip of a believable gun, the tank is a believable size on the ground facing +Z, wheels get a radius from their mesh, the
## burnt-out copy is there and every file's nation names find it: each nation's own tank has a file or is on the list of those still to come.
var errors: Array[String] = []
var passed := 0
var w: Node
const VM := preload("res://scripts/vehicle_models.gd")
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	if ok: passed += 1
	else:
		errors.append(label)
		print("FAIL " + label)

## The robots are smaller than anything with a crew, and the dog walks.
func robot(b: Dictionary, tag: String, wheeled: bool) -> void:
	var dog: bool = tag.begins_with("robotDog")
	check(b.limbs.size() == (8 if dog else 0), "%s: %d legs in both detail levels" % [tag, b.limbs.size()])
	check(dog or b.axles.size() >= (6 if wheeled else 10), "%s: %d wheels" % [tag, b.axles.size()])
	var lod0: Node3D = b.root.get_node_or_null("LOD0")
	check(lod0 != null and b.root.get_node_or_null("LOD1") != null, "%s: both detail levels" % tag)
	var box: AABB = w.model_bounds(lod0)
	check(absf(box.position.y) < 0.06 and box.size.z > 1.0 and box.size.z < 6.5 and box.size.y < 5.0, "%s: %.1f x %.1f x %.1f m on the ground" % [tag, box.size.x, box.size.y, box.size.z])
	check(b.wreck != null and not b.wreck.visible, "%s: a hidden burnt-out copy" % tag)
	if dog:
		var unit := {"limbs": b.limbs, "node": Node3D.new(), "dead": false}
		var swung := 0.0
		for i in 60:
			unit.node.position.z += 0.05
			preload("res://scripts/robot_legs.gd").walk(unit, 1.0 / 30.0)
			swung = maxf(swung, absf(b.limbs[0].leg.rotation.x))
		check(swung > 0.3, "%s: its legs swing as it walks (%.2f)" % [tag, swung])
		for i in 60: preload("res://scripts/robot_legs.gd").walk(unit, 1.0 / 30.0)
		check(absf(b.limbs[0].leg.rotation.x) < 0.01, "%s: and stand when it stops" % tag)
		unit.node.free()

func run() -> void:
	set_meta("match_config", {"map": "island", "players": 3, "nation": 0})
	change_scene_to_file("res://world.tscn")
	for i in range(40000):
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true and current_scene.get("menu") != null:
			w = current_scene
			break
	w.start_match("easy"); w.menu.close(); w.saves.autosave_every = 0
	preload("res://tools/test_kit.gd").quiet(w)
	w.set_physics_process(false)
	var dir := DirAccess.open("res://assets/art/vehicles")
	var files: Array = []
	for f in dir.get_files():
		if f.ends_with(".glb"): files.append(f)
	files.sort()
	for f in files:
		var path: String = "res://assets/art/vehicles/" + str(f)
		var b: Dictionary = VM.build_file(w, path, 0)
		var tag: String = str(f).get_basename()
		check(not b.is_empty(), "%s loads" % tag)
		if b.is_empty(): continue
		var is_tank: bool = tag.begins_with("tank__")
		check(b.turret == null or b.turret.get_meta("axis") == Vector3.UP, "%s: a turret, if any, turns about the vertical" % tag)
		check((b.turret != null) == (b.gun != null) or tag.begins_with("mine") or tag.begins_with("ewV"), "%s: a turret comes with a gun that can lift" % tag)
		check(float(b.muzzle) > (3.5 if is_tank else 0.3 if tag.begins_with("robotDog") else 0.7) and float(b.muzzle) < 8.5, "%s: muzzle %.1f m from the pivot" % [tag, float(b.muzzle)])
		var wheeled: bool = b.tracks.is_empty()
		if tag.begins_with("combatUGV") or tag.begins_with("logisticsUGV") or tag.begins_with("robotDog"):
			robot(b, tag, wheeled)
			b.root.free()
			continue
		check(b.axles.size() >= (14 if not wheeled else 4) and b.axles.size() <= 40, "%s: %d wheels, sprockets, idlers and rollers" % [tag, b.axles.size()])
		check(b.axles.all(func(a): return a.radius > 0.08 and a.radius < 0.8), "%s: every wheel has a believable radius (%.2f to %.2f m)" % [tag, b.axles.map(func(a): return a.radius).min(), b.axles.map(func(a): return a.radius).max()])
		check(wheeled or (b.tracks.size() >= 4 and float(b.track_loop) > 10.0 and float(b.track_loop) < 18.0), "%s: %s" % [tag, "wheeled, no tracks" if wheeled else "track pads on a %.1f m loop (%d meshes)" % [float(b.track_loop), b.tracks.size()]])
		var lod0: Node3D = b.root.get_node_or_null("LOD0")
		var lod1: Node3D = b.root.get_node_or_null("LOD1")
		check(lod0 != null and lod1 != null, "%s: both detail levels" % tag)
		if lod0 != null:
			var box: AABB = w.model_bounds(lod0)
			check(absf(box.position.y) < 0.06 and box.size.z > (8.8 if is_tank else 4.5) and box.size.z < 12.2 and box.size.x < 4.4 and box.size.y < 6.0 and box.size.y > 2.0, "%s: %.1f x %.1f x %.1f m on the ground" % [tag, box.size.x, box.size.y, box.size.z])
			if is_tank: check(box.end.z > absf(box.position.z) - 1.0, "%s: the gun points to +Z" % tag)
		check(b.wreck != null and not b.wreck.visible, "%s: a hidden burnt-out copy" % tag)
		b.root.free()
	# the nations: whose tank has a model
	var Factions := preload("res://scripts/factions.gd")
	var with_model := 0
	var without := []
	for id in Factions.IDS:
		w.map.nations[0]["id"] = id
		if not w.unit_allowed(0, "tank"): continue
		if VM.path_for(w, 0, "tank") != "": with_model += 1
		else: without.append(id)
	check(with_model >= 27, "%d nations field a tank that has a model" % with_model)
	# every unit key of the roster: which nations have a model
	var covered := {}
	for key in ["apc", "ifv", "heavyAPC", "bushmaster", "reconVehicle", "recoveryVehicle", "mineClearer", "mineLayer", "ewVehicle", "decoy", "combatUGV", "logisticsUGV", "robotDog"]:
		var have := 0
		var total := 0
		for id in Factions.IDS:
			w.map.nations[0]["id"] = id
			if not w.unit_allowed(0, key): continue
			total += 1
			if VM.path_for(w, 0, key) != "": have += 1
		covered[key] = "%d of %d" % [have, total]
		check(total == 0 or have * 10 >= total * 7, "%s: %d of %d nations that field it have a model" % [key, have, total])
	# and no unit that a nation fields is left without a model of its own, on land, at sea or in the air
	var bare := []
	for key in w.unit_defs:
		if key == "freighter": continue   # a merchant ship, fielded by nobody: its model is route_traffic.freighter_mesh
		for id in Factions.IDS:
			w.map.nations[0]["id"] = id
			if w.unit_allowed(0, key) and VM.path_for(w, 0, key) == "" and preload("res://scripts/craft_models.gd").path_for(w, 0, key) == "" and not preload("res://scripts/people.gd").has(preload("res://scripts/additional_factions.gd").BASE.get(key, key)):
				bare.append("%s of %s" % [key, id])
	check(bare.is_empty(), "every unit of every nation has a detailed model; without: %s" % [bare])
	print("COVERAGE ", covered)
	print("TANKS %d files, %d nations with a model, without: %s" % [files.size(), with_model, str(without)])
	print("VEHICLE_ROSTER %d passed, %d failed" % [passed, errors.size()])
	for e in errors: print("  FAILED: " + e)
	print("VEHICLE_ROSTER %s" % ("PASS" if errors.is_empty() else "FAIL"))
	quit(0 if errors.is_empty() else 1)

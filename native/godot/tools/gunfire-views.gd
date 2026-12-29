extends SceneTree
## Photographs every kind of fire in a real match (native/GUNFIRE.md): each scene puts shooters and a target on open
## ground, fires once and is photographed at fixed moments of the flight. The same ground and moments on every run, so
## two versions of the game can be compared picture by picture.
##   Godot --path native/godot --resolution 1280x720 [--rendering-driver opengl3] -s res://tools/gunfire-views.gd -- <folder> [scene ...]
## Writes build/<folder>/<scene>-<n>.jpg (needs a display; Forward+ works on a software Vulkan too).

## scene: shooters [key, x, z], target [key, x, z, height], seconds of the pictures, camera [distance, pitch, yaw, look x, height]
const SCENES := {
	"rifles":  [[["soldier", 0, -3], ["soldier", 0, 0], ["machineGunTeam", 0, 3], ["commando", 1, 5]], ["soldier", 13, 1, 0], [0.1, 0.25], [20, 0.5, 0.5, 6, 1]],
	"carriers": [[["apc", 0, -4], ["ifv", 0, 4]], ["apc", 24, 0, 0], [0.12, 0.3, 0.55], [30, 0.5, 0.5, 12, 1]],
	"tank":    [[["tank", 0, 0]], ["tank", 26, 2, 0], [0.04, 0.12, 0.2, 0.5], [30, 0.45, 0.45, 12, 1]],
	"wall":    [[["tank", 0, -4], ["ifv", 0, 5]], ["housing", 30, 0, 0], [0.2, 0.45, 0.9], [44, 0.5, 0.5, 18, 3]],
	"atgm":    [[["atgmTeam", 0, -2], ["rocketSoldier", 6, 3]], ["tank", 26, 0, 0], [0.12, 0.35, 0.55, 0.9], [32, 0.4, 0.4, 13, 2]],
	"mlrs":    [[["mlrs", 0, 0]], ["apc", 66, 0, 0], [0.4, 0.9, 1.5, 2.6], [78, 0.4, 0.35, 32, 6]],
	"howitzer": [[["artillery", 0, 0], ["mortarTeam", 6, 8]], ["apc", 44, 0, 0], [0.05, 0.4, 1.1, 1.5], [56, 0.4, 0.35, 20, 5]],
	"flak":    [[["aaVehicle", 0, 0]], ["helicopter", 34, 0, 16], [0.15, 0.35], [48, 0.2, 0.35, 17, 8]],
	"sam":     [[["samLauncher", 0, 0], ["manpads", 5, 6]], ["helicopter", 50, 0, 22], [0.2, 0.45, 0.7], [66, 0.2, 0.35, 24, 11]],
	"jet":     [[["jet", 0, 0, 20]], ["tank", 38, 0, 0], [0.15, 0.4, 0.7], [54, 0.3, 0.35, 18, 9]],
	"gunship": [[["gunship", 0, 0, 13]], ["apc", 26, 0, 0], [0.15, 0.35, 0.7], [40, 0.35, 0.35, 13, 6]],
	"bomber":  [[["bomber", 0, 0, 26]], ["apc", 9, 0, 0], [0.9, 1.9, 2.5], [50, 0.3, 0.35, 6, 10]],
	# Out of the silo (missiles.gd): the first word names the missile.
	"cruise":    [[["missile:cruise", 0, 0]], ["apc", 90, 0, 0], [0.35, 1.0, 1.9], [92, 0.3, 0.35, 34, 14]],
	"ballistic": [[["missile:ballistic", 0, 0]], ["apc", 90, 0, 0], [0.35, 0.9, 1.7], [120, 0.25, 0.35, 40, 26]],
	"hypersonic": [[["missile:hypersonic", 0, 0]], ["apc", 90, 0, 0], [0.3, 0.7, 1.2], [110, 0.25, 0.35, 40, 22]],
}

var w: Node
var folder := "res://build/gunfire"
const DT := 1.0 / 60.0

func _initialize() -> void: call_deferred("run")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0: folder = "res://build/" + args[0].validate_filename()
	DirAccess.make_dir_recursive_absolute(folder)
	seed(412)
	physics_interpolation = false
	set_meta("match_config", {"map": "island", "players": 3, "nation": 0})
	change_scene_to_file("res://world.tscn")
	for i in range(15000):
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true: break
	w = current_scene
	for n in [w, w.effects, w.ai, w.missiles]: n.set_physics_process(false)
	w.set_process(false)
	w.photo.previous = {"layers": []}
	w.photo.hide_overlays()
	w.hud.hide()
	w.info_layer.hide()
	if w.fog != null: w.fog.enabled = false
	if w.menu != null: w.menu.visible = false
	w.ai.declare_war(1, false)
	for n in w.find_children("*", "MultiMeshInstance3D", true, false):   # trees stand in the way
		if n.multimesh != null and n.multimesh.mesh != null and n.multimesh.mesh.get_aabb().size.y > 1.6 and n.multimesh.mesh.get_aabb().size.y < 100.0 and not w.effects.is_ancestor_of(n): n.visible = false
	w.game_time = preload("res://scripts/daylight.gd").seconds(215)   # about noon in early summer: no snow
	RenderingServer.global_shader_parameter_set("winter", w.climate.y * preload("res://scripts/ambience.gd").snow_at(w.game_time))
	w.weather.apply(215.0)
	if w.ambience != null: w.ambience._update_lighting_and_windows(0.0)
	seed(412)
	var spot := field()
	for u in w.units: u.node.visible = false
	var scenes: Array = args.slice(1) if args.size() > 1 else SCENES.keys()
	for name in scenes: await film(name, spot)
	print("GUNFIRE_VIEWS DONE")
	quit(0)

func field() -> Vector3:
	var spot: Vector3 = w.start
	var best := -INF
	for k in range(900):
		var p: Vector3 = w.start + Vector3(randf_range(-230, 230), 0, randf_range(-230, 230))
		var worst := 1.0
		for b in w.buildings:
			if b.root.position.distance_to(p + Vector3(20, 0, 0)) < 62.0: worst = -2.0
		var base: float = w.height_at(p.x, p.z)
		for d in [0, 10, 20, 30, 45, 66]:
			for z in [-8, 0, 8]:
				var h: float = w.height_at(p.x + d, p.z + z)
				if h < w.map.seaLevel + 1.0: worst = -1.0
				worst = minf(worst, 1.0 - absf(h - base) * 0.1)
		if worst > best:
			best = worst
			spot = p
	return spot

func film(name: String, spot: Vector3) -> void:
	var def: Array = SCENES[name]
	seed(77)
	var made := []
	var place := func(row: Array, owner: int) -> Dictionary:
		var at: Vector3 = spot + Vector3(float(row[1]), 0, float(row[2]))
		at.y = w.height_at(at.x, at.z) + (float(row[3]) if row.size() > 3 else 0.0)
		if w.building_defs.has(row[0]): return w.place_building(row[0], at, owner, true)
		var u: Dictionary = w.spawn_unit(row[0], at, owner)
		u.node.position = at
		u.heading = PI * 0.5 if owner == 0 else -PI * 0.5
		u.node.rotation.y = u.heading
		if u.get("air_state") != null: u.air_state = "ready"
		made.append(u)
		return u
	var target: Dictionary = place.call(def[1], 1)
	var guns := []
	var silo := []
	for row in def[0]:
		if str(row[0]).begins_with("missile:"): silo.append(str(row[0]).trim_prefix("missile:"))
		else: guns.append(place.call(row, 0))
	for u in guns:
		var gap: Vector3 = target.node.position - u.node.position
		if not u.get("fly", false): u.heading = atan2(gap.x, gap.z)
		u.node.rotation.y = u.heading
		u.turret_yaw = 0.0
	var c: Array = def[3]
	var look: Vector3 = spot + Vector3(float(c[3]), float(c[4]), 0)
	look.y = w.height_at(look.x, look.z) + float(c[4])
	w.cam_focus = look
	w.cam_dist = c[0]
	w.camera.look_at_from_position(look + Vector3(sin(c[2]) * cos(c[1]), sin(c[1]), cos(c[2]) * cos(c[1])) * float(c[0]), look)
	for i in range(3): await process_frame
	for u in guns:
		if not w.fire(u, target): print("  %s did not fire" % u.key)
	for key in silo:
		var from := spot
		from.y = w.height_at(spot.x, spot.z) + 1.0
		w.missiles.fly(key, from, target.node.position, 0)
	var t := 0.0
	var n := 0
	for when in def[2]:
		while t < float(when):
			w.effects._physics_process(DT)
			w.missiles._physics_process(DT)
			t += DT
			if fmod(t, 0.1) < DT: await process_frame   # the particles move on with the frames
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg("%s/%s-%d.jpg" % [folder, name, n], 0.93)
		n += 1
	print("shot ", name)
	for i in range(240): w.effects._physics_process(DT)
	w.effects.clear_projectiles()
	for m in w.missiles.flying: m.node.queue_free()
	w.missiles.flying.clear()
	for u in made:
		u.dead = true
		u.node.visible = false
	if target.get("is_building", false): target.root.visible = false

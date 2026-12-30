extends SceneTree
## Photographs missiles, warheads and interceptors in flight (native/MISSILES-2026-12-26.md). The camera follows the missile.
##   Godot --path native/godot --resolution 1280x720 -s res://tools/missiles-views.gd -- <folder> [scene ...]
## Writes build/<folder>/<scene>-<n>.jpg (needs a display; Forward+ works on a software Vulkan too).

## scene: missile, the nation that fires it, how far (m), [[share of the way, camera distance, pitch, yaw], ...], and the
## defender: [unit, nation, metres short of the target]; with a defender the pictures are taken so many seconds after its
## interceptor leaves, and the camera looks at the middle between the two.
const SCENES := {
	"cruise": ["cruise", "usa", 200, [[0.03, 26, 0.25, 0.5], [0.1, 30, 0.25, 0.5], [0.45, 24, 0.35, 0.6]]],
	"iskander": ["tactical", "russia", 170, [[0.06, 40, 0.15, 0.4], [0.3, 60, 0.1, 0.4], [0.82, 36, 0.1, 0.4]]],
	"ballistic": ["ballistic", "iran", 260, [[0.05, 46, 0.12, 0.4], [0.36, 60, 0.05, 0.4], [0.85, 32, 0.08, 0.4]]],
	"glider": ["hypersonic", "china", 260, [[0.1, 60, 0.12, 0.4], [0.24, 44, 0.12, 0.5], [0.6, 34, 0.12, 0.5], [0.85, 26, 0.3, 0.9]]],
	"brahmos": ["brahmos", "india", 200, [[0.07, 36, 0.2, 0.5], [0.5, 34, 0.1, 0.5]]],
	"harm": ["antiRadar", "usa", 120, [[0.15, 24, 0.15, 0.5]]],
	"patriot": ["ballistic", "iran", 260, [[0.2, 45, 0.12, 0.9], [0.7, 45, 0.1, 0.9], [-0.1, 60, 0.1, 0.4], [-0.6, 80, 0.1, 0.4], [-1.4, 100, 0.12, 0.4]], ["samLauncher", "usa", 8]],
	"thaad": ["ballistic", "iran", 260, [[0.6, 55, 0.12, 0.9], [-0.15, 90, 0.05, 0.4]], ["abmLauncher", "usa", 30]],
	"irondome": ["rockets", "iran", 80, [[0.25, 70, 0.15, 0.4], [0.7, 70, 0.15, 0.4], [1.0, 70, 0.15, 0.4], [1.4, 70, 0.15, 0.4]], ["aaVehicle", "israel", 14]],
}

var w: Node
var folder := "res://build/missiles"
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
	print("MISSILES_VIEWS DONE")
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
	w.game_time = preload("res://scripts/daylight.gd").seconds(215 + 720 * SCENES.keys().find(name))   # always about noon in early summer
	w.map.nations[0].id = def[1] if def.size() < 5 else def[4][1]
	w.map.nations[1].id = def[1]
	var from: Vector3 = spot + Vector3.UP * 2.0
	var to: Vector3 = spot + Vector3(float(def[2]), 0, 0)
	to.y = maxf(w.height_at(to.x, to.z), float(w.map.seaLevel))
	if def.size() > 4:   # (what is defended stands on the good ground, the missile comes from afar)
		to = spot
		from = spot + Vector3(float(def[2]), 3.0, 0)
		from.y = maxf(w.height_at(from.x, from.z), float(w.map.seaLevel)) + 3.0
	var guard := {}
	var m := {}
	if def.size() > 4:
		guard = w.spawn_unit(def[4][0], w.land_point(to + Vector3(float(def[4][2]), 0, 4), 12.0), 0)
		guard.heading = PI * 0.5
		guard.node.rotation.y = PI * 0.5
		w.research.progress.missileDefence.stage = 3
		w.research._recompute()
		w.economy.grant_test_resources()
	if def[0] == "rockets":
		w.place_building("housing", w.snap_to_hex(to), 0, true)
		for i in range(8): w.effects.projectile("rocket", from, to + Vector3(randf_range(-6, 6), 0, randf_range(-6, 6)), func(at): w.effects.explosion(at, 1.0, true), i * 0.12, null, Callable(), {"flight": "mlrs", "by": 1})
	else:
		m = w.missiles.fly(def[0], from, to, 1 if not guard.is_empty() else 0)
	var n := 0
	var t := 0.0
	var since := -1.0     # seconds after the first interceptor left
	var ended := -1.0     # and after the missile was destroyed or landed
	var focus: Vector3 = from
	for shot in def[3]:
		var wait := 0
		while wait < 1500:
			wait += 1
			var up: bool = m.is_empty() == false and w.missiles.is_flying(m)
			var done: bool = up and w.missiles.share(m, m.t) >= float(shot[0]) if guard.is_empty() else (since >= float(shot[0]) if float(shot[0]) >= 0.0 else ended >= -float(shot[0]))
			if def[0] == "rockets": done = since >= float(shot[0])
			if done: break
			w.effects._physics_process(DT)
			w.missiles._physics_process(DT)
			w.game_time += DT
			t += DT
			if since >= 0.0: since += DT
			elif not w.missiles.interceptors.shots.is_empty(): since = 0.0
			if up: focus = m.node.global_position
			elif ended >= 0.0: ended += DT
			elif not m.is_empty(): ended = 0.0
			if fmod(t, 0.1) < DT: await process_frame
		var look := focus
		if not w.missiles.interceptors.shots.is_empty():
			look = w.missiles.interceptors.shots[0].node.global_position if since < 0.9 and def[0] != "rockets" else (w.missiles.interceptors.shots[0].node.global_position + (focus if not m.is_empty() else w.missiles.interceptors.shots[0].to)) * 0.5
		w.cam_focus = look
		w.cam_dist = shot[1]
		var at: Vector3 = look + Vector3(sin(shot[3]) * cos(shot[2]), sin(shot[2]), cos(shot[3]) * cos(shot[2])) * float(shot[1])
		at.y = maxf(at.y, w.height_at(at.x, at.z) + 3.0)
		w.camera.look_at_from_position(at, look)
		for i in range(2): await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg("%s/%s-%d.jpg" % [folder, name, n], 0.93)
		n += 1
	print("shot ", name, " ", w.intercepts)
	w.intercepts.clear()
	for i in range(300):
		w.effects._physics_process(DT)
		w.missiles._physics_process(DT)
	w.effects.clear_projectiles()
	for x in w.missiles.flying: x.node.queue_free()
	w.missiles.flying.clear()
	w.missiles.interceptors.clear()
	if not guard.is_empty():   # (its wreck must not burn in the next scene)
		guard.node.position += Vector3(-400, 0, -400)
		w.kill(guard)

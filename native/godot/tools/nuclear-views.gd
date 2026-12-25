extends SceneTree
## Films nuclear and special weapons in a real match (windowed):
##   Godot --path native/godot --fixed-fps 4 -s res://tools/nuclear-views.gd -- --no-guide [store] [aim] [count] [launch] [burst] [aftermath] [convoy] [gas]
## Writes build/nuclear/<shot>-<n>.jpg.
var w: Node
var ms: Node
var ops
var shots: Array = []

func _initialize() -> void: call_deferred("run")

func look(at: Vector3, dist: float, pitch := 0.62, yaw := 0.7) -> void:
	w.cam_focus = Vector3(at.x, 0, at.z)
	var focus := at + Vector3.UP * dist * 0.1
	w.camera.look_at_from_position(focus + Vector3(cos(yaw) * cos(pitch), sin(pitch), sin(yaw) * cos(pitch)) * dist, focus)
	w.cam_dist = dist

func snap(name: String) -> void:
	for i in range(2): await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("res://build/nuclear/%s.jpg" % name, 0.9)
	print("SHOT ", name)

## Runs the weapons and what they show for `seconds`, with the rest of the match held still.
func play(seconds: float, each := 5) -> void:
	var left := seconds
	var step := 0
	while left > 0.0:
		var dt := minf(0.05, left)
		left -= dt
		w.game_time += dt
		ms._physics_process(dt)
		w.wmd.update(dt)
		w.effects.nuclear.step(dt)
		step += 1
		if step % each == 0: await process_frame   # (a quarter of a second to the frame: --fixed-fps 4)

func run() -> void:
	shots = Array(OS.get_cmdline_user_args()).filter(func(a): return not a.begins_with("--"))
	if shots.is_empty(): shots = ["store", "aim", "count", "launch", "burst", "aftermath", "convoy", "gas"]
	DirAccess.make_dir_recursive_absolute("res://build/nuclear")
	seed(7)
	root.size = Vector2i(1280, 720)
	set_meta("match_config", {"map": "island", "players": 3, "nation": 0, "style": "sandbox", "fog": false})
	change_scene_to_file("res://world.tscn")
	for i in range(40000):
		await process_frame
		if current_scene != null and current_scene.get("menu") != null and current_scene.get("nav_ready") == true:
			w = current_scene
			break
	if w.menu.get("_root") == null: w.menu.setup(w)
	w.start_match("easy")
	w.menu._root.hide()
	w.hud.show()
	w.set_physics_process(false)
	w.set_process(false)
	w.ai.set_physics_process(false)
	preload("res://tools/test_kit.gd").quiet(w, ["wmd", "defcon"])
	ms = w.missiles
	ms.set_physics_process(false)
	w.effects.nuclear.set_process(false)
	ops = w.wmd.ops
	w.diplomacy.declare_war(0, 1)
	for b in w.buildings.filter(func(x): return x.key == "samSite"): w.destroy_building(b)
	w.research.progress.nuclearProgram = {"stage": 3, "work": 0, "paid": false}
	w.defcon.posture[0] = 2
	var home: Vector3 = w.start
	var works: Dictionary = w.place_building("strategicComplex", w.test_site("strategicComplex", home + Vector3(60, 0, 40)), 0, true)
	var silo: Dictionary = w.place_building("missileSilo", w.test_site("missileSilo", works.root.position + Vector3(30, 0, 20)), 0, true)
	works.payload_owner = 0
	works.payloads = {"nuke": 1, "tacticalNuke": 1}
	silo.payload_owner = 0
	silo.payloads = {"nuke": 1, "tacticalNuke": 1, "mirv": 1, "hydrogenBomb": 1}
	ms._changed_logistics()
	var hq: Dictionary = w.buildings.filter(func(b): return b.owner == 1 and b.key == "hq")[0]
	var town: Vector3 = hq.root.position
	paused = false
	await play(1.2)
	w.hud._letters.clear()
	if w.hud._letter_box != null: w.hud._letter_box.queue_free()
	if "store" in shots:
		look((works.root.position + silo.root.position) * 0.5, 48.0)
		await snap("store-0")
		look(silo.root.position, 26.0, 0.5, 2.6)
		await snap("store-1")
	if "convoy" in shots:
		silo.payloads.erase("hydrogenBomb")   # (room for it)
		var why: String = ms.start_transfer(works, silo, "nuke")
		if why != "": print("NO CONVOY: ", why)
		if not ms.transfers.is_empty():
			var job: Dictionary = ms.transfers[0]
			job.leg_end = home + Vector3(0, 0, 90)
			await play(4.0)
			look(job.position, 38.0)
			await snap("convoy-0")
			ms.transfers.clear()
	if "aim" in shots:
		look(town, 150.0, 0.9)
		w.begin_missile("nuke", silo)
		w.hud.strategic._point = town + Vector3(5, 0, 5)
		w.hud.strategic.set_process(false)
		w.hud.strategic._refresh()
		w.hud.strategic._draw_marks()
		await snap("aim-0")
		w.hud.strategic.set_process(true)
		w.cancel_missile()
	if "count" in shots or "launch" in shots:
		ops.burst = "ground"
		ms.launch("nuke", town, silo)
		look(silo.root.position, 60.0, 0.32)
		await play(3.0)
		await snap("count-0")
		await play(5.6)
		await snap("launch-0")
		await play(0.9)
		await snap("launch-1")
		await play(1.0)
		look(silo.root.position, 110.0, 0.12)
		await snap("launch-2")
		for m in ms.flying: m.node.queue_free()
		ms.flying.clear()
	if "burst" in shots or "aftermath" in shots or "gas" in shots:
		w.hud.hide()
	if "burst" in shots:
		look(town + Vector3.UP * 16.0, 175.0, 0.42)
		ms.impact("nuke", town, 0, Vector3.INF, "ground", true)
		var n := 0
		for dt in [0.7, 0.8, 1.6, 3.0, 6.0, 14.0]:
			await play(dt)
			await snap("burst-%d" % n)
			n += 1
	if "aftermath" in shots:
		if not "burst" in shots:
			ms.impact("nuke", town, 0, Vector3.INF, "ground", true)
			await play(28.0)
		look(town, 85.0)
		await play(75.0, 150)
		await snap("aftermath-0")
		look(town, 170.0, 0.8)
		await snap("aftermath-1")
	if "gas" in shots:
		var at := home + Vector3(-30, 0, -50)
		at.y = w.height_at(at.x, at.z)
		w.wmd._zone("chemical", at, 22.0, 90.0, 1.0, 1, 0.5)
		look(at, 60.0)
		await play(3.0)
		await snap("gas-0")
	quit()

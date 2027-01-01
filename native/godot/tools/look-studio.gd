extends SceneTree
## A live studio for judging the look of the game: one match stays loaded, and every job file is carried out in it within seconds
## (booting a match for each picture takes minutes). Shaders are read again from disk before every job.
##   xvfb-run -s "-screen 0 1280x800x24" godot --path . --rendering-driver vulkan --script res://tools/look-studio.gd -- JOBDIR [map] [nation index] [country|city]
## Write JOBDIR/job.gd (it is removed when taken):  `extends RefCounted`, `func run(w, studio): await studio.shot("name", focus, dist, pitch, yaw, mark)`
## and wait for JOBDIR/done. Pictures land in JOBDIR/<name>.png. `mark` is the place on the year's dial (daylight.gd): 20 a spring
## morning, 100 spring, 270 midsummer, 328 a summer night, 630 midwinter.
const Daylight := preload("res://scripts/daylight.gd")
var w: Node
var folder := ""
var stamps := {}
var frames := 5

func _initialize() -> void: call_deferred("run")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	folder = args[0]
	seed(412)
	var config := {"map": args[1] if args.size() > 1 else "continent", "players": 3, "nation": int(args[2]) if args.size() > 2 else 0, "fog": false}
	if args.size() > 3 and args[3] == "country": config["country"] = true
	set_meta("match_config", config)
	RenderingServer.render_loop_enabled = false
	change_scene_to_file("res://world.tscn")
	while true:
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true and current_scene.get("menu") != null: break
	w = current_scene
	if w.photo == null:
		if w.menu.get("_root") == null: w.menu.setup(w)
		w.start_match("normal")
		w.menu._root.hide()
		preload("res://tools/test_kit.gd").quiet(w)
		for i in 5: await process_frame
	w.set_physics_process(false)
	w.set_process(false)
	w.photo.previous = {"layers": []}
	w.photo.hide_overlays()
	w.hud.hide()
	w.info_layer.hide()
	w.wildlife_enabled = true
	_fresh_shaders()
	_done("ready")
	while true:
		var job := folder + "/job.gd"
		if not FileAccess.file_exists(job):
			await process_frame
			OS.delay_msec(100)
			continue
		var script := GDScript.new()
		script.source_code = FileAccess.get_file_as_string(job)
		DirAccess.remove_absolute(job)
		if script.reload() == OK:
			_fresh_shaders()
			await script.new().run(w, self)
			_done("ok")
		else:
			_done("the job does not compile")

func _done(text: String) -> void:
	var f := FileAccess.open(folder + "/done", FileAccess.WRITE)
	f.store_string(text + "\n")
	f.close()

## Shaders changed on disk since the last job (the included files first: a shader is built anew when its include changes).
func _fresh_shaders() -> void:
	for pass_i in 2:
		for file in DirAccess.get_files_at("res://shaders"):
			if not file.ends_with(["gdshaderinc", "gdshader"][pass_i]): continue
			var path := "res://shaders/" + file
			var text := FileAccess.get_file_as_string(path)
			if stamps.get(path, "") == text: continue
			if stamps.has(path):
				load(path).code = text
				print("SHADER ", file)
			stamps[path] = text

func light(mark: float) -> void:
	var at := Daylight.seconds(mark)
	w.game_time = at
	RenderingServer.global_shader_parameter_set("winter", w.climate.y * preload("res://scripts/ambience.gd").snow_at(at))
	w.weather.apply(at)
	if w.ambience == null:        # (world.gd makes it on the first frame it plays)
		w.ambience = preload("res://scripts/ambience.gd").new(w)
		w.add_child(w.ambience)
	w.ambience.update(0.05)

func shot(name: String, focus: Vector3, dist := 80.0, pitch := 0.8, yaw := 0.6, mark := 100.0, then := Callable()) -> void:
	light(mark)
	w.cam_focus = focus
	w.cam_dist = dist
	w.cam_dist_target = dist
	w.cam_pitch = pitch
	w.cam_yaw = yaw
	w.cam_ground = INF
	w.update_camera(1.0)
	w.weather.position_particles()
	if then.is_valid(): then.call()
	RenderingServer.render_loop_enabled = true
	for i in frames: await process_frame
	var begin := Time.get_ticks_usec()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder + "/" + name + ".png")
	print("SHOT ", name, " ms ", (Time.get_ticks_usec() - begin) / 1000, " draws ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), " primitives ", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	RenderingServer.render_loop_enabled = false

## Where the player's first building of a kind stands.
func of(key: String, owner := 0) -> Vector3:
	for b in w.buildings:
		if b.key == key and b.owner == owner: return b.root.position
	return w.start

extends SceneTree
## What a step of a saved match costs at the speed of real play (full-game-playtest.gd save=1500,1850 makes the saves).
##   godot --headless --path . --script res://tools/step-profile.gd -- NAME [seconds]
class QuietMenu extends "res://scripts/menu.gd":
	func load_settings() -> void: world.apply_ui_scale()
	func save_settings() -> void: pass
var w: Node
func _initialize() -> void: call_deferred("run")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var seconds := float(args[1]) if args.size() > 1 else 40.0
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://build/audit/late-%s.json" % args[0]))
	set_meta("match_config", preload("res://scripts/match_setup.gd").normalize(data.get("match_config", {})))
	change_scene_to_file("res://world.tscn")
	for i in 40000:
		await process_frame
		if current_scene != null and current_scene.get("menu") != null and current_scene.get("nav_ready") == true: break
	w = current_scene
	var old = w.menu
	w.menu = QuietMenu.new(); w.add_child(w.menu); w.menu.setup(w); old.queue_free()
	w.start_match("normal")
	w.menu.close()
	w.saves.restore(data)
	w.saves.autosave_every = 0
	paused = false
	for i in 150: await physics_frame   # the first seconds build caches
	w.profiling = true
	w.prof.clear(); w.prof_worst.clear(); w.prof_frames = 0
	var t0 := Time.get_ticks_usec()
	var g0: float = w.game_time
	while w.game_time < g0 + seconds: await physics_frame
	var took := (Time.get_ticks_usec() - t0) / 1000.0
	print("STEP %s: %d units, %d buildings, %d steps for %.0f s of the match in %.0f s: %.1f ms a step (33 is all there is)" % [args[0], w.units.size(), w.buildings.size(), w.prof_frames, seconds, took / 1000.0, took / w.prof_frames])
	var keys: Array = w.prof.keys()
	keys.sort_custom(func(a, b): return w.prof[a] > w.prof[b])
	for k in keys.slice(0, 80): print("STEP  %-28s %7.2f ms   longest %6.0f ms" % [k, w.prof[k] / w.prof_frames / 1000.0, float(w.prof_worst.get(k, 0.0)) / 1000.0])
	quit()

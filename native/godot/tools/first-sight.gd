extends SceneTree
## What the graphics card must still learn in the middle of play: every new kind of picture (a unit, a building, an explosion, night, snow)
## can make the driver build a new program, and the game stops while it does. This shows things one after another for the first
## time and prints how many programs each cost at the moment of drawing (those stop the game) and in the background (those do not).
##   xvfb-run -s "-screen 0 640x400x24" godot --path . --rendering-driver vulkan --script res://tools/first-sight.gd -- [balanced] [units,blasts,...] [hq,market,...]
class QuietMenu extends "res://scripts/menu.gd":
	func load_settings() -> void: world.apply_ui_scale()
	func save_settings() -> void: pass
var w: Node
var total := {}
func _initialize() -> void: call_deferred("run")

func counts() -> Array:
	return [Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW), Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE),
		Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_MESH), Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION), Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_CANVAS)]

func show(group: String, name: String, what: Callable, frames := 3) -> void:
	var before := counts()
	var t := Time.get_ticks_msec()
	what.call()
	var acted := Time.get_ticks_msec() - t
	var longest := 0
	for i in frames:
		var f := Time.get_ticks_msec()
		await process_frame
		longest = maxi(longest, Time.get_ticks_msec() - f)
	var after := counts()
	var d := []
	for i in 5: d.append(int(after[i] - before[i]))
	var sum: Array = total.get_or_add(group, [0, 0, 0, 0, 0, 0])
	for i in 5: sum[i] += d[i]
	sum[5] += 1
	if d[0] + d[1] + d[2] + d[4] > 0 or acted > 60: print("FIRST %-9s %-24s draw %d surface %d mesh %d special %d canvas %d | call %d ms, longest frame %d ms" % [group, name, d[0], d[1], d[2], d[3], d[4], acted, longest])

func run() -> void:
	var args := OS.get_cmdline_user_args()
	seed(412)
	set_meta("match_config", {"map": "small", "players": 2, "nation": 0, "style": "standard", "country": true})
	change_scene_to_file("res://world.tscn")
	for i in 40000:
		await process_frame
		if current_scene != null and current_scene.get("menu") != null and current_scene.get("nav_ready") == true:
			w = current_scene
			break
	var old = w.menu
	w.menu = QuietMenu.new(); w.add_child(w.menu); w.menu.setup(w); old.queue_free()
	w.menu.set_fullscreen(false)
	w.quality = args[0] if args.size() > 0 else "balanced"
	w.apply_quality()
	w.start_match("normal")
	w.menu.close()
	w.saves.autosave_every = 0
	var only: PackedStringArray = args[1].split(",") if args.size() > 1 else PackedStringArray()
	var named: PackedStringArray = args[2].split(",") if args.size() > 2 else PackedStringArray()   # only these units or buildings
	var wants := func(g): return only.is_empty() or g in only
	for i in 12: await process_frame
	print("FIRST loaded: programs so far %s" % str(counts()))
	var at: Vector3 = w.land_point(w.start + Vector3(40, 0, 10), 20.0)
	w.cam_focus = at; w.cam_dist = 60.0; w.cam_dist_target = 60.0
	await show("camera", "a battle's height", func(): pass, 5)
	if wants.call("units"):
		for key in w.unit_defs:
			if not w.unit_allowed(0, key) or not (named.is_empty() or key in named): continue
			var made := []
			await show("units", key, func():
				var p: Vector3 = at if not w.unit_defs[key].get("naval", false) else (w.water_near(at, 320) if w.water_near(at, 320) != null else at)
				made.append(w.spawn_unit(key, p, 0)))
			if made.size() and made[0] is Dictionary and made[0].has("node"):
				made[0].node.position = at + Vector3(0, 3, 0)
				await show("units", key + " shown", func(): pass, 2)
				made[0].dead = true; made[0].node.visible = false
				w.units.erase(made[0]); made[0].node.queue_free()
	if wants.call("buildings"):
		for key in w.building_defs:
			if w.building_defs[key].get("onDeposit", false) or w.building_defs[key].get("water", false) or not (named.is_empty() or key in named): continue
			var b := []
			await show("buildings", key, func(): b.append(w.place_building(key, at, 0, false)))
			await show("buildings", key + " done", func(): b[0].progress = 1.0; w.finish_building(b[0]), 2)
			await show("buildings", key + " destroyed", func(): w.destroy_building(b[0]), 3)
			w.clear_ruins("housing", at)
	if wants.call("blasts"):
		for look in w.effects.blasts.LOOKS: await show("blasts", look, func(): w.effects.blasts.play(look, at, 2.0), 8)
	if wants.call("sky"):
		for hour in [0.0, 60.0, 90.0, 120.0, 170.0]:
			await show("sky", "second %d" % hour, func(): w.game_time += hour, 4)
	if wants.call("zoom"):
		for d in [120.0, 230.0, 400.0, 700.0, 1000.0]: await show("zoom", "%d m" % d, func(): w.cam_dist = d; w.cam_dist_target = d, 4)
	for g in total: print("FIRST TOTAL %-9s %d things: draw %d surface %d mesh %d special %d canvas %d" % [g, total[g][5], total[g][0], total[g][1], total[g][2], total[g][3], total[g][4]])
	quit()

extends SceneTree
## Records what a player hears of a staged fight, without music, to a WAV: the way to compare two versions by ear.
##   godot --headless --path native/godot --script res://tools/capture-battle-sound.gd -- <file.wav>
## The same half minute every time: rifles, machine guns, tanks and blasts close by, then the same from afar and from high up.
const Kit := preload("res://tools/audit_kit.gd")
const GUNS := preload("res://scripts/ordnance.gd").GUNS

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var k := Kit.new(self, "capture")
	var w: Node = await k.boot({"map":"island", "players":2, "nation":0}, "easy", false)
	if w == null:
		quit(k.finish())
		return
	seed(7)
	w.edge_scroll = false
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Music"), true)
	var at: Vector3 = w.start
	w.cam_focus = at
	w.cam_dist = 80.0
	w.cam_dist_target = 80.0
	await create_timer(1.0).timeout
	var tape := AudioEffectRecord.new()
	var slot := AudioServer.get_bus_effect_count(0)
	AudioServer.add_bus_effect(0, tape)
	tape.set_recording_active(true)
	var fx: Node = w.effects
	var plan := []
	# close: one of each, three times over, so that a sound that repeats is heard to repeat
	for i in 3:
		plan.append([0.3 + i * 0.8, "rifle", 14.0])
	for i in 3:
		plan.append([3.0 + i * 0.9, "mg", 18.0])
	for i in 3:
		plan.append([6.0 + i * 1.3, "tank", 25.0])
	for i in 4:
		plan.append([10.2 + i * 1.5, "boom", 25.0, [0.5, 1.0, 1.4, 2.6][i]])
	# a fight
	for i in 26:
		var t := 16.5 + i * 0.27
		plan.append([t, ["rifle", "mg", "tank", "carbine", "autocannon", "boom"][i % 6], 20.0 + (i * 37) % 70, 0.5 + (i % 3) * 0.6])
	# afar
	for i in 10:
		plan.append([25.5 + i * 0.6, ["rifle", "tank", "boom", "mg", "boom"][i % 5], 170.0 + (i * 23) % 60, 1.2 + (i % 2) * 1.2])
	var start := Time.get_ticks_msec()
	var next := 0
	while Time.get_ticks_msec() - start < 34500:
		var t := (Time.get_ticks_msec() - start) / 1000.0
		while next < plan.size() and plan[next][0] <= t:
			var p: Array = plan[next]
			next += 1
			var where: Vector3 = at + Vector3(cos(next * 2.1), 0, sin(next * 2.1)) * float(p[2])
			where.y = maxf(w.height_at(where.x, where.z), float(w.map.seaLevel)) + 1.0
			if p[1] == "boom":
				fx.explosion(where, float(p[3]), true)
			else:
				fx.gun_sound(GUNS[p[1]], where)
		await process_frame
	tape.set_recording_active(false)
	var clip := tape.get_recording()
	AudioServer.remove_bus_effect(0, slot)
	var out := OS.get_cmdline_user_args()
	k.expect(clip != null and clip.save_to_wav(out[0] if not out.is_empty() else "res://build/battle-sound.wav") == OK, "capture", "saved")
	quit(k.finish())

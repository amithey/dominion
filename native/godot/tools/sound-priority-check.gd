extends SceneTree
## Godot --headless --path native/godot -s res://tools/sound-priority-check.gd
const Kit := preload("res://tools/audit_kit.gd")
const Priority := preload("res://scripts/sound_priority.gd")

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var k := Kit.new(self, "masking")
	var w: Node = await k.boot({"map":"island", "players":2, "nation":0}, "easy", false)
	if w == null:
		quit(k.finish())
		return
	var au: Node = w.audio
	var mix = au.mix
	var focus: Vector3 = w.start
	w.cam_focus = focus
	w.cam_dist = 72
	w.quality = "balanced"
	w.wildlife_enabled = true
	au.follow(focus, w.camera, focus)
	au.reset_match()
	var bus := AudioServer.get_bus_index("Environment")
	var trim := AudioServer.get_bus_volume_db(bus)
	var was_muted := AudioServer.is_bus_mute(bus)
	AudioServer.set_bus_mute(bus, false)
	au.play("crow", focus, -14, 2.2)
	k.expect(mix.voices.size() == 1 and mix.voices[0].player.bus == "Environment", "animals", "positional bird uses environment channel")
	au.play("explosion", focus, 0, 3.0)
	mix.step(0.05, focus, 16, 0, 0)
	k.expect(mix.combat > 0.95 and mix.reduction("Wildlife") > 32, "near", "rapid onset")
	k.expect(mix.voices[0].player.volume_db < -23, "near", "already playing bird fades")
	k.expect(mix.reduction("Vehicles") < mix.reduction("Footsteps"), "near", "footsteps masked before engines")
	k.expect(mix.reduction("Interface") == 0 and mix.reduction("Notifications") == 0, "near", "feedback stays clear")
	au.play("impact", focus, -12, 0.5)
	au.play("gull", focus, -14, 2.2)
	k.expect(mix.voices.size() == 2, "near", "covered sounds cost no new voices")
	mix.step(0.2, focus + Vector3.RIGHT * 600, 16, 0, 0)
	k.expect(mix.combat > 0.6 and mix.combat < 0.9, "camera", "gradual release after moving away")
	mix.step(1.5, focus + Vector3.RIGHT * 600, 16, 0, 0)
	k.expect(mix.combat == 0.0 and mix.reduction("Wildlife") == 0, "camera", "quiet scene recovers")
	au.reset_match()
	au.play("explosion", focus + Vector3.RIGHT * 360, 0, 2)
	k.expect(mix.voices.is_empty(), "distance", "a far blast is seen before it is heard")
	au.arrive(1.5)
	mix.step(0.05, focus, 16, 0, 0)
	k.expect(mix.combat < 0.02, "distance", "remote explosion does not silence local wildlife")
	au.play("rifle", focus + Vector3.RIGHT * 235)
	au.arrive(1.5)
	k.expect(mix.voices.size() == 1, "distance", "quiet source has shorter reach")
	au.reset_match()
	for i in 1000:
		au.play("rifle", focus + Vector3.RIGHT * (i % 6), -3)
	k.expect(mix.voices.size() == 1, "bursts", "1000 overlapping reports use a single voice")
	mix.step(0.10, focus, 16, 0, 0)
	au.play("rifle", focus, -3)
	k.expect(mix.voices.size() == 2, "bursts", "next shot audible after merge window")
	au.reset_match()
	var start := Time.get_ticks_usec()
	for i in 1000:
		var key: String = ["cannon","mg_burst","artillery_fire","missile_launch","rifle","impact","heavy_mg","autocannon"][i % 8]
		au.play(key, focus + Vector3((i / 6) % 5 * 22, 0, (i / 30) % 4 * 22), -7)
	au.arrive(1.0)
	print("1000 mixed requests in %d us" % (Time.get_ticks_usec() - start))
	k.expect(mix.voices.size() == Priority.MAX_VOICES, "limit", "normal budget fills but never overflows")
	au.play("explosion", focus, 3, 3.0)
	for i in 30:
		au.play("impact", focus + Vector3.RIGHT * i, -12, 0.5)
	k.expect(mix.voices.any(func(v): return v.key == "explosion"), "limit", "near explosion displaces weaker sound and survives")
	w.quality = "low"
	au._process(0.05)
	k.expect(mix.voices.size() <= Priority.LOW_VOICES and mix.voices.any(func(v): return v.key == "explosion"), "limit", "lowering quality keeps loudest")
	au.reset_match()
	k.expect(mix.voices.is_empty() and mix.combat == 0 and not au._pool.any(func(p): return p.playing), "reset", "no old reports")
	mix.step(1.0, focus, 8, 1.0, 0.0)
	k.expect(mix.reduction("Wildlife") > 15 and mix.reduction("Vehicles") == 0, "traffic", "engines cover wildlife")
	mix.step(1.0, focus, 8, 0, 1)
	k.expect(mix.reduction("Footsteps") > 10 and mix.reduction("Weather") == 0, "weather", "rain masks footsteps")
	au.reset_match()
	w.ambience.dusk = 0
	for f in w.ambience._flocks:
		f.home = f.gull
		f.flee = 0
		f.root.show()
		f.birds[0].node.global_position = focus + Vector3.UP * 25
	au._wildlife(6.0)
	k.expect(mix.voices.size() == 1 and mix.voices[0].key == "gull", "animals", "call from existing gull flock")
	au.reset_match()
	w.wildlife_enabled = false
	au._wildlife(10.0)
	k.expect(mix.voices.is_empty(), "animals", "disabled wildlife stays silent")
	k.expect(is_equal_approx(trim, AudioServer.get_bus_volume_db(bus)), "settings", "no fader changes")
	AudioServer.set_bus_mute(bus, was_muted)
	k.clean("runtime", "priority mix")
	quit(k.finish())

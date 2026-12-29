extends SceneTree
## Battle sounds do not repeat, change with distance and place, and reach the ear after the eye (scripts/battle_sounds.gd).
##   godot --headless --path native/godot --script res://tools/battle-sound-check.gd
const Kit := preload("res://tools/audit_kit.gd")
const Battle := preload("res://scripts/battle_sounds.gd")
const Priority := preload("res://scripts/sound_priority.gd")

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var k := Kit.new(self, "battle_sound")
	var w: Node = await k.boot({"map":"island", "players":2, "nation":0}, "easy", false)
	if w == null:
		quit(k.finish())
		return
	w.set_process(false)
	w.audio.set_process(false)
	var au: Node = w.audio
	var at: Vector3 = w.start
	w.cam_dist = 80.0
	au.follow(at, w.camera, at)
	# every recording is there, and every sound has several
	for key in Battle.TAKES:
		k.expect(au.bank[key].size() == Battle.TAKES[key] and not au.bank[key].has(null), "takes", key)
	for key in Battle.AFAR:
		k.expect(au.bank.has(key) and au.bank.has(Battle.AFAR[key][0]), "afar", key)
	# a hundred shots of one gun: never one of the last two takes again
	for key in ["rifle", "cannon", "blast_medium", "far_blast"]:
		var last := []
		var heard := {}
		var repeats := 0
		for i in 100:
			var take: AudioStream = au._take(key)
			if take in last:
				repeats += 1
			heard[take] = true
			last.append(take)
			if last.size() > 2:
				last.pop_front()
		k.expect(repeats == 0 and heard.size() == Battle.TAKES[key], "repeats", key)
	# near and far are other recordings, and the far one comes late
	au.reset_match()
	au.play("cannon", at + Vector3.RIGHT * 20.0)
	k.expect(au.mix.voices.size() == 1 and au.mix.voices[0].take in au.bank.cannon, "distance", "near gun at once")
	au.reset_match()
	au.play("cannon", at + Vector3.RIGHT * 200.0, 0.0, 2.4)
	k.expect(au.mix.voices.is_empty(), "distance", "seen before heard")
	au.arrive(0.4)
	k.expect(au.mix.voices.is_empty(), "distance", "200 m take more than 0.4 s")
	au.arrive(0.3)
	k.expect(au.mix.voices.size() == 1 and au.mix.voices[0].take in au.bank.far_cannon, "distance", "far gun, far recording")
	# from high above, what is near on the map is far from the ear
	au.reset_match()
	w.cam_dist = 300.0
	au.play("cannon", at + Vector3.RIGHT * 20.0, 0.0, 2.4)
	k.expect(au.mix.voices.size() == 1 and au.mix.voices[0].afar, "height", "far recording from high up")
	w.cam_dist = 80.0
	k.expect(Battle.height_loss(80.0) == 0.0 and Battle.height_loss(270.0) > 8.0, "height", "quieter from high up")
	# blasts by size
	for row in [[0.4, "blast_small"], [1.0, "blast_medium"], [2.4, "blast_large"], [4.0, "blast_huge"]]:
		k.expect(au._key("explosion", at, 1.6 + row[0]) == row[1], "size", row[1])
	k.expect(Battle.debris(w, at + Vector3.UP * 40.0, 0.5) == "", "debris", "none from a burst in the air")
	k.expect(Battle.debris(w, w.buildings[0].root.position, 0.9) == "debris_rubble", "debris", "rubble from a building")
	# a barrage does not queue without end, and a new match starts silent
	au.reset_match()
	for i in 400:
		au.play("explosion", at + Vector3(150 + i % 60, 0, i % 97), 0.0, 3.0)
	k.expect(au._coming.size() <= au.MOST_WAITING, "queue", "bounded")
	au.arrive(2.0)
	k.expect(au.mix.voices.size() <= Priority.MAX_VOICES, "queue", "voices bounded")
	au.play("explosion", at + Vector3.RIGHT * 200.0, 0.0, 3.0)
	au.reset_match()
	k.expect(au._coming.is_empty() and au.mix.voices.is_empty(), "queue", "reset")
	# a town rings more than open ground
	var here: Array = Battle.place(w, at)
	var kept: Array = w.buildings.duplicate()
	for i in 9:
		w.buildings.append(kept[0])
	var town: Array = Battle.place(w, kept[0].root.position)
	w.buildings.resize(kept.size())
	k.expect(town[2] > here[2] and town[1] < here[1], "place", "walls answer: wet %.3f against %.3f" % [town[2], here[2]])
	k.expect(AudioServer.get_bus_send(AudioServer.get_bus_index("Gunfire")) == &"SFX", "bus", "guns obey the battle slider")
	k.clean("battle_sound", "engine")
	quit(k.finish())

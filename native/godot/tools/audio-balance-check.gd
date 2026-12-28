extends SceneTree
## Can the world be heard over the music? Records each bus in a live match and compares the levels with the score.
## Every sound can play and every other audio check can pass while the music covers all of it: this one measures that.
const Kit := preload("res://tools/audit_kit.gd")
const TAPS := ["Master", "Music", "SFX", "Vehicles", "Footsteps", "Notifications", "Interface"]

var w: Node
var k: RefCounted
var taps := {}

func _initialize() -> void:
	call_deferred("run")

## The level (dB, RMS) that each bus adds to the master over `secs` seconds.
func listen(secs: float, follow: Variant = null) -> Dictionary:
	for bus in taps:
		taps[bus].set_recording_active(true)
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < secs * 1000.0:
		if follow != null:
			w.cam_focus = follow.node.position
		await process_frame
	var out := {}
	for bus in taps:
		taps[bus].set_recording_active(false)
		var clip: AudioStreamWAV = taps[bus].get_recording()
		var sum := 0.0
		var peak := 0.0
		var count := 0
		if clip != null:
			var data := clip.data   # one copy: the property hands out a new one every time
			for i in range(0, data.size() - 1, 6):
				var v := data.decode_s16(i) / 32768.0
				sum += v * v
				peak = maxf(peak, absf(v))
				count += 1
		var index := AudioServer.get_bus_index(bus)
		var gain := AudioServer.get_bus_volume_db(index)
		if AudioServer.get_bus_send(index) == &"SFX":
			gain += AudioServer.get_bus_volume_db(AudioServer.get_bus_index("SFX"))
		out[bus] = linear_to_db(sqrt(sum / maxi(1, count)) + 1e-6) + gain
		if bus == "Master":
			out.peak = peak
	return out

func over(name: String, levels: Dictionary, bus: String, least: float) -> void:
	var gap: float = levels[bus] - levels.Music
	print("%s: %s %.1f dB, music %.1f dB, difference %.1f" % [name, bus, levels[bus], levels.Music, gap])
	k.expect(gap >= least and levels[bus] < -12.0, "balance", name)
	k.expect(levels.peak < 0.999, "clipping", name)

func run() -> void:
	k = Kit.new(self, "audio_balance")
	w = await k.boot({"map":"island", "players":2, "nation":0}, "easy", false)
	if w == null:
		quit(k.finish())
		return
	w.edge_scroll = false
	for bus in ["Master"] + w.audio.scene_mix.TRIM.keys():
		w.menu._set_bus_volume(bus, 100.0)
	for bus in TAPS:
		taps[bus] = AudioEffectRecord.new()
		AudioServer.add_bus_effect(AudioServer.get_bus_index(bus), taps[bus])
	var at: Vector3 = w.start
	w.cam_dist = 87.0
	w.cam_dist_target = 87.0
	var tanks := []
	for i in 5:
		tanks.append(w.spawn_unit("tank", at + Vector3(i * 5, 0, 10), 0))
	w.order_move(tanks, at + Vector3(70, 0, 10))
	await create_timer(1.0).timeout
	over("five tanks moving", await listen(5.0, tanks[2]), "Vehicles", -4.0)
	var men := []
	for i in 6:
		men.append(w.spawn_unit("soldier", at + Vector3(i * 3, 0, -10), 0))
	w.order_move(men, at + Vector3(-60, 0, -10))
	await create_timer(1.0).timeout
	over("a squad walking", await listen(5.0, men[2]), "Footsteps", -16.0)
	w.cam_focus = at
	await create_timer(1.0).timeout
	w.audio.scene_mix.cue("alert")
	over("a warning", await listen(1.0), "Notifications", -4.0)
	w.audio._play_click()
	over("a button", await listen(0.3), "Interface", -12.0)
	w.audio.play("cannon", at + Vector3(30, 0, 10), -2.0, 2.0)
	w.audio.play("explosion", at + Vector3(35, 0, 0), -1.0, 2.6)
	over("a shot and a blast", await listen(1.5), "SFX", 0.0)
	for bus in taps:
		var index := AudioServer.get_bus_index(bus)
		for i in range(AudioServer.get_bus_effect_count(index) - 1, -1, -1):
			if AudioServer.get_bus_effect(index, i) == taps[bus]:
				AudioServer.remove_bus_effect(index, i)
	k.clean("balance", "engine")
	quit(k.finish())

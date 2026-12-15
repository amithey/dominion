extends SceneTree
## Headless mixdown smoke test. No changes to user settings on disk.
const Kit := preload("res://tools/audit_kit.gd")

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var k := Kit.new(self,"mix")
	var w: Node = await k.boot({"map":"island","players":2,"nation":0},"easy",false)
	if w == null:
		quit(k.finish())
		return
	var a: Node = w.audio.scene_mix
	for bus in ["Master","Music","Interface","SFX"]+a.BUSES:
		w.menu._set_bus_volume(bus,100.0)
	w.cam_focus = w.start
	w.cam_dist_target = 75
	var recorder := AudioEffectRecord.new()
	var index := AudioServer.get_bus_effect_count(0)
	AudioServer.add_bus_effect(0,recorder)
	recorder.set_recording_active(true)
	var start := Time.get_ticks_msec()
	var phase := -1
	var u: Dictionary = w.spawn_unit("tank",w.start,0)
	var foot: Dictionary = w.spawn_unit("soldier",w.start+Vector3(3,0,0),0)
	while Time.get_ticks_msec()-start < 13500:
		await process_frame
		var t := int((Time.get_ticks_msec()-start)/1000.0)
		if t==phase:
			continue
		phase = t
		match phase:
			1: u.selected = true
			2: w.order_move([u,foot],w.start+Vector3(40,0,0))
			4: a.cue("trade")
			6: a.cue("science")
			8: w.audio.play("explosion",w.cam_focus,-8.0)
			10: a.cue("accord")
			11:
				# Master effects are upstream of the master fader. Check its
				# post-fader meter independently, then test the submix in the WAV.
				w.menu._set_bus_volume("Master",0)
			12:
				var meter := AudioServer.get_bus_peak_volume_left_db(0,0)
				print("Muted master meter: ",meter)
				k.expect(AudioServer.is_bus_mute(0) and meter < -70,"mix","master output")
				for bus in ["Music","Interface","SFX","Notifications"]:
					w.menu._set_bus_volume(bus,0)
				w.menu._set_bus_volume("Master",100)
	recorder.set_recording_active(false)
	var clip := recorder.get_recording()
	AudioServer.remove_bus_effect(0,index)
	k.expect(clip != null and clip.get_length() > 11,"mix","duration")
	if clip != null:
		var path := "res://build/soundscape-preview.wav"
		k.expect(clip.save_to_wav(path)==OK,"mix","save")
		var peak := 0
		var tail := 0
		var data := clip.data
		for i in range(0,data.size()-1,2):
			var level := absi(data.decode_s16(i))
			peak = maxi(peak,level)
			if i > data.size()-clip.mix_rate:
				tail = maxi(tail,level)
		print("Master peak %d / 32768. Muted peak %d." % [peak,tail])
		k.expect(peak > 500 and peak < 32767,"mix","audible and below clipping")
		k.expect(tail < 3,"mix","mute")
	k.clean("mix","engine")
	quit(k.finish())

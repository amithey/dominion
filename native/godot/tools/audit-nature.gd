extends SceneTree
const Kit := preload("res://tools/audit_kit.gd")
const Daylight := preload("res://scripts/daylight.gd")
const Weather := preload("res://scripts/weather.gd")
const Climate := preload("res://scripts/landscape.gd")
const Maps := preload("res://scripts/map_catalogue.gd")

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var k := Kit.new(self,"nature")
	for key in Maps.KEYS:
		var climate := Climate.climate(key)
		var ok := true
		for i in range(0,int(Daylight.YEAR_LENGTH),3):
			var values := Weather.sample(i,climate,7)
			var front: Vector4 = values.state
			if front != Weather.sample(i+int(Daylight.YEAR_LENGTH),climate,7).state or not front.is_finite() or front != front.clamp(Vector4.ZERO,Vector4.ONE):
				ok = false
			if climate.y<.2 and front.y>0:
				ok = false
		k.expect(ok,"climate",key)
	var w: Node = await k.boot({"map":"island","players":3,"nation":0},"easy",true)
	if w == null:
		quit(k.finish())
		return
	var wx: Node = w.weather
	w.weather_enabled = true
	w.night_enabled = true
	wx.apply(Daylight.seconds(108))
	k.expect(wx.state.x>.8 and wx.rain.playing and wx.precipitation.visible,"rain","storm")
	wx.apply(Daylight.seconds(328))
	k.expect(wx.night>.9 and not wx.rain.playing,"light","night")
	wx.apply(Daylight.seconds(620))
	k.expect(wx.state.y>.9 and wx.precipitation.visible,"winter","snow")
	w.weather_enabled = false
	wx.apply(Daylight.seconds(108))
	k.expect(not wx.precipitation.visible and not wx.rain.playing,"options","disabled")
	w.weather_enabled = true
	for quality in ["low","balanced","high"]:
		w.quality = quality
		w.apply_quality()
		wx.apply(Daylight.seconds(108))
		k.expect(wx.precipitation.multimesh.visible_instance_count>0,"quality",quality)
	w.quality = "low"
	w.apply_quality()
	wx.apply(Daylight.seconds(328))
	k.expect(w.sky_plain.sky_material.sky_energy_multiplier<.8,"light","low night")
	w.night_enabled = false
	wx.apply(Daylight.seconds(328))
	k.expect(wx.night==0 and w.sky_plain.sky_material.sky_energy_multiplier>1.,"light","disable while paused")
	w.night_enabled = true
	w.quality = "balanced"
	w.apply_quality()
	wx.apply(Daylight.seconds(108))
	var old_camera: Transform3D = w.camera.transform
	w.photo.enter()
	k.expect(paused and w.photo.active and not w.hud.visible,"photo","enter")
	if DisplayServer.get_name()!="headless" and w.photo.active:
		var old_scale := root.scaling_3d_scale
		var old_mode := root.scaling_3d_mode
		await w.photo.capture("res://build/test-photos/")
		k.expect(FileAccess.file_exists(w.photo.last_path) and is_equal_approx(root.scaling_3d_scale,old_scale) and root.scaling_3d_mode==old_mode,"photo","png")
	w.photo.leave()
	k.expect(not paused and w.hud.visible and w.camera.transform.is_equal_approx(old_camera),"photo","restore")
	w.wildlife_enabled = false
	w.fauna._process(.1)
	k.expect(not w.fauna.visible,"fauna","disabled")
	w.wildlife_enabled = true
	var tested := false
	for u in w.units:
		if u.key not in w.VEHICLES or u.owner!=0:
			continue
		var p: Vector3 = u.node.position
		var moving: bool = u.moving
		var old_time: float = w.game_time
		w.cam_dist = 50
		w.cam_focus = p
		u.moving = true
		w.trails.clear()
		w.trails._process(.25)
		u.node.position.x += 2.
		w.game_time += .25
		w.trails._process(.25)
		tested = not w.trails.tiles.is_empty() and w.trails.window.get_data().has(255)
		u.node.position = p
		u.moving = false
		w.game_time += 60.
		w.trails._process(.25)
		k.expect(not w.trails.tiles.is_empty(),"trails","last for minutes")
		for i in 3*w.trails.AGE_LIFE:   # (a drive across a tile's edge marks two)
			w.game_time += w.trails.AGE_STEP+.1
			w.trails._process(.25)
		k.expect(w.trails.tiles.is_empty(),"trails","fade")
		u.moving = moving
		w.game_time = old_time
		break
	k.expect(tested,"trails","visible imprint")
	var save_data: Dictionary = JSON.parse_string(JSON.stringify(w.saves.capture()))
	save_data.game_time = Daylight.seconds(108)
	w.saves.restore(save_data)
	k.expect(wx.state.x>.8,"save","storm immediately restored")
	await k.frames(5)
	k.expect(absf(wx.last_t-w.game_time)<1.,"clock","frame sync")
	k.expect(wx.state==Weather.sample(wx.last_t,w.climate,int(w.map.get("mapSeed",7))).state,"save","weather state")
	k.clean("runtime","environment")
	quit(k.finish())

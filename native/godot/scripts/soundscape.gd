extends Node3D
## Local sources are binned by surface and cell before allocation. No player or
## audio state is attached to saveable entities. Only the closest groups play.
const Radio := preload("res://scripts/radio_lines.gd")
const MOTIFS := ["hover","click","denied","ready","alert","trade","accord","science","news","site","foot","vehicle","tank","ship","jet","heli","drone","sub","robot","prop","load","unload","start","pause","resume","victory","loss"]
const LOOPS := ["drone","robot","sub","prop","works","grid","harbor","grass","stone","snow","sand","water","build","repair","fire","frost","dunes","night","grove","river"]
## Four minutes each, on one clock (tools/compose_score.py).
const SCORE := ["horizon","council","frontier"]
const LEGACY := {"vehicle":"engine_loop","tank":"tank_loop","ship":"ship_loop","heli":"heli_loop","jet":"jet_loop"}
const BUSES := ["Vehicles","Footsteps","Cities","Environment","Notifications"]
const SETTINGS := {"adaptive":true, "hover":true, "advisor":false, "responses":false, "localized":true, "background":false}
const LIMIT := 16
## Each bus's designed level in dB, what a slider's 100% means. The score is mastered loud and the local loops play
## far from full scale, so with every bus at 0 dB the music covered them: a column of tanks sat 13 dB under it and a
## marching squad 33 dB. tools/audio-balance-check.gd measures the result.
const TRIM := {"Music":-5.0, "SFX":-4.0, "Vehicles":8.0, "Footsteps":16.0, "Cities":5.0, "Environment":6.0, "Interface":6.0, "Notifications":7.0}
var options := SETTINGS.duplicate()
var bank := {}
var active := {}
var pool: Array[AudioStreamPlayer3D] = []
var voices := {}
var last := {}
var surfaces := {}
var rng := RandomNumberGenerator.new()
var elapsed := 0.0
var priority_until := 0
var last_alert := -5000
var selected_id := 0
var was_paused := false
var voice_ids := {}
var repair_ticks := {}
var voice_at := 0
var duck := 0.0
var activity := 0.0
var speaking := false
var muted_here := false
var w: Node

func _ready() -> void:
	w = get_parent().get_parent()
	for bus in BUSES:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			var idx := AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bus)
			AudioServer.set_bus_send(idx, "Master" if bus == "Notifications" else "SFX")
			AudioServer.set_bus_volume_db(idx, TRIM[bus])
	for motif in MOTIFS:
		for i in 3:
			var key := "%s_%d" % [motif, i]
			bank[key] = load("res://audio/atlas/%s.wav" % key)
	for key in LOOPS:
		var real := "res://audio/places/%s.ogg" % key   # (tools/compose_places.py)
		var stream: AudioStream = load(real if ResourceLoader.exists(real) else "res://audio/atlas/%s.wav" % key)
		ensure_loop(stream)
		bank[key] = stream
	for key in SCORE:
		var stem: AudioStream = load("res://audio/score/%s.ogg" % key)
		ensure_loop(stem)
		bank[key] = stem
	for key in LEGACY:
		bank[key] = get_parent()._streams[LEGACY[key]]
		ensure_loop(bank[key])
	for channel in ["Interface","Notifications","Selection","Hover"]:
		var p := AudioStreamPlayer.new()
		p.bus = "Interface" if channel != "Notifications" else channel
		p.process_mode = PROCESS_MODE_ALWAYS
		add_child(p)
		voices[channel] = p
	for i in LIMIT:
		var p := AudioStreamPlayer3D.new()
		p.max_distance = 155
		p.unit_size = 18
		p.attenuation_filter_cutoff_hz = 3400
		add_child(p)
		pool.append(p)

static func ensure_loop(stream: AudioStream) -> void:
	if stream is AudioStreamOggVorbis:
		stream.loop = true
	elif stream.loop_mode == AudioStreamWAV.LOOP_DISABLED:
		stream.loop_begin = 0
		stream.loop_end = roundi(stream.get_length() * stream.mix_rate)
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD

static func loops(stream: AudioStream) -> bool:
	return stream.loop if stream is AudioStreamOggVorbis else stream.loop_mode != AudioStreamWAV.LOOP_DISABLED

func cue(key: String, channel := "Notifications", db := -17.0) -> void:
	if not voices.has(channel) or not key in MOTIFS:
		return
	var now := Time.get_ticks_msec()
	if key == "alert":
		if now-last_alert < 1700:
			return
		last_alert = now
	if channel == "Notifications":
		if key not in ["alert","loss","victory"] and now < priority_until:
			return
		duck = 1.0 if key in ["alert","victory","loss"] else .42
		priority_until = now + (2100 if key in ["alert","loss","victory"] else 650)
	if now - int(last.get(channel,-5000)) < (140 if channel == "Hover" else 45) and key not in ["alert","loss","victory"]:
		return
	last[channel] = now
	var variant := (int(last[key]) + rng.randi_range(1,2)) % 3 if last.has(key) else rng.randi_range(0,2)
	last[key] = variant
	var p: AudioStreamPlayer = voices[channel]
	p.stream = bank["%s_%d" % [key, variant]]
	p.volume_db = db
	p.play()

func report(e: Dictionary) -> void:
	var text := str(e.text).to_lower()
	var key: String = {"econ":"trade","war":"accord","done":"ready","loss":"denied","attack":"alert","warning":"alert","enemy":"alert"}.get(e.cat,"news")
	if e.sev == "crit":
		key = "alert"
	elif e.sev == "warn" or "not enough" in text or "cannot" in text or "queue is full" in text:
		key = "denied"
	elif "research" in text or "technology" in text:
		key = "science"
	elif "trade" in text or "sold " in text or "bought " in text:
		key = "trade"
	cue(key)
	if options.advisor and (e.sev == "crit" or key in ["science","accord","ready","trade"]):
		speak(str(e.text).left(135), e.sev == "crit")

# Device speech is optional and outside Godot's mixer. Honor both mute controls.
# Leave audio/general/text_to_speech off in project.godot: with it on, Godot 4.7.2 starts Windows speech while it compiles
# its first shaders, and about one first start in three crashed (heap corruption). Off, speech starts here, on first use.
func voice(lang: String) -> String:
	if not voice_ids.has(lang):
		var ids := DisplayServer.tts_get_voices_for_language(lang)
		if ids.is_empty():
			return ""
		voice_ids[lang] = ids[0]
	return voice_ids[lang]

func respond(order: bool) -> void:
	if not options.responses or DisplayServer.get_name()=="headless" or w.map.nations.is_empty():
		return
	var lang := Radio.language(w.map.nations[0].id,options.localized)
	if voice(lang).is_empty():
		lang = "en"
	speak(Radio.line(lang,order,rng.randi_range(0,5)),false,lang)

func speak(line: String, urgent := false, lang := "en") -> void:
	if DisplayServer.get_name() == "headless" or not get_window().has_focus() or get_tree().paused:
		return
	var now := Time.get_ticks_msec()
	if now < voice_at and not urgent:
		return
	var gain := 1.0
	for bus in ["Master","Notifications"]:
		var idx := AudioServer.get_bus_index(bus)
		if AudioServer.is_bus_mute(idx):
			return
		gain *= db_to_linear(AudioServer.get_bus_volume_db(idx) - float(TRIM.get(bus, 0.0)))
	var voice_id := voice(lang)
	if voice_id.is_empty():
		return
	if urgent and now < voice_at - 4000:
		return
	voice_at = now + 5500
	speaking = true
	DisplayServer.tts_speak(line,voice_id,roundi(gain*85),1.0,1.03,0,true)

func stop_speech() -> void:
	if speaking:
		DisplayServer.tts_stop()
		speaking = false

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		stop_speech()
		if options.background and not AudioServer.is_bus_mute(0):
			muted_here = true
			AudioServer.set_bus_mute(0,true)
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN or what == NOTIFICATION_EXIT_TREE:
		if muted_here:
			AudioServer.set_bus_mute(0,false)
			muted_here = false
		if what == NOTIFICATION_EXIT_TREE:
			stop_speech()

static func family(key: String, world: Node) -> String:
	if key in ["drone","loiterer","shahed","akinci","harop","interceptorDrone","heavyBomberDrone","carrierDrone","shaheenDrone","coastalDrone","wingman"]:
		return "drone"
	if key in ["logisticsUGV","combatUGV","robotDog","seaDrone"]:
		return "robot"
	if key in ["nuclearSub","submarine","orca"]:
		return "sub"
	if key == "superTucano":
		return "prop"
	if key in world.AIR:
		return "heli" if key in ["helicopter","gunship","scoutHelicopter","heavyLift","navalHelicopter"] else "jet"
	if key in world.NAVAL:
		return "ship"
	return world._engine_kind(key,false,false) if key in world.VEHICLES else "foot"

static func facility(key: String) -> String:
	match key:
		"port","shipyard","fishingWharf","fishingPlatform","offshoreRig","lighthouse": return "harbor"
		"powerPlant","solarFarm","fusionCell","nuclearReactor","chipFab","aiDataCenter","techPark","specialLab","waterTreatment": return "grid"
		"tankFactory","extractor","mountainMine","oilRefinery","railwayStation","warehouse","ammoDepot","foodDepot": return "works"
		"airfield": return "jet"
		"helipad", "forwardBase": return "heli"
		"farm","park": return "grove"
	return "city"

func surface(pos: Vector3) -> String:
	var h: float = w.height_at(pos.x,pos.z) - float(w.map.seaLevel)
	if h <= 0.08:
		return "water"
	if w.ambience != null and w.ambience.winter*w.climate.y > .52:
		return "snow"
	if h < .9 or w.soil_at(pos.x,pos.z).r > .78:
		return "sand"
	if w.track_at(pos.x,pos.z) > .4:
		return "stone"
	if w.logistics == null:
		return "grass"
	var hex: Vector2i = w.logistics.world_hex(pos)
	if not surfaces.has(hex):
		surfaces[hex] = w.logistics.road_through(hex)
	if surfaces[hex]:
		return "stone"
	return "grass"

func audible(entity: Dictionary) -> bool:
	if entity.dead or entity.get("stowed",false) or entity.get("garrison_building") != null or not is_instance_valid(entity.node) or not entity.node.is_visible_in_tree():
		return false
	if entity.owner == 0 or w.fog == null or not w.fog.enabled:
		return true
	if entity.get("is_building",false):
		return w.fog.watches(entity.node.position)
	return w.fog.shows_now(entity)

func collect(groups: Dictionary, key: String, pos: Vector3, bus: String, level: float, pitch: float, priority: float) -> void:
	var id := "habitat:"+key if bus=="Environment" else "%s:%s:%s:%s" % [bus,key,roundi(pos.x/38),roundi(pos.z/38)]
	var score := priority - pos.distance_to(w.cam_focus)*.22
	if groups.has(id) and groups[id].score >= score:
		return
	groups[id] = {"key":key,"id":id,"pos":pos,"bus":bus,"db":level,"pitch":pitch,"score":score}

func repair_tick(entity: Dictionary) -> void:
	repair_ticks[entity.node.get_instance_id()] = Time.get_ticks_msec()

func repairing(entity: Dictionary) -> bool:
	return entity.get("repairing",false) and Time.get_ticks_msec() - int(repair_ticks.get(entity.node.get_instance_id(),-1000)) < 350

func scan() -> void:
	surfaces.clear()
	for id in repair_ticks.keys():
		if Time.get_ticks_msec()-repair_ticks[id] > 500:
			repair_ticks.erase(id)
	var groups := {}
	var focus: Vector3 = w.cam_focus
	var zoom := 1.0-smoothstep(85,270,w.cam_dist)
	var picked := 0
	var reading: bool = w.hud != null and is_instance_valid(w.hud._win) and w.hud._win.is_visible_in_tree()
	if reading:
		zoom *= .36
	for u in w.units:
		if u.dead or not is_instance_valid(u.node):
			continue
		if u.owner == 0 and u.selected and picked == 0 and u.node.is_visible_in_tree():
			picked = u.node.get_instance_id()
			if picked != selected_id:
				cue(family(u.key,w),"Selection")
				respond(false)
		var pos: Vector3 = u.node.position
		if zoom <= 0 or pos.distance_squared_to(focus)>21025 or not audible(u):
			continue
		var key := family(u.key,w)
		var state: String = u.get("air_state","")
		var pitch := 1.0 + (absi(hash(u.key))%15-7)*.012
		if repairing(u):
			collect(groups,"repair",pos,"Vehicles",-16,1,12)
		elif state in ["parked","rearming","standby"] or w.disabled(u):
			continue
		elif state in ["taxi_in","taxi_out","takeoff","landing"]:
			var roll := state.begins_with("taxi")
			collect(groups,key,pos,"Vehicles",-19 if roll else -10,pitch*(.86 if roll else (1.24 if state=="takeoff" else .96)),13)
		elif key == "foot":
			if u.moving and pos.distance_squared_to(focus)<3600:
				collect(groups,surface(pos),pos,"Footsteps",-14,pitch,9)
		else:
			collect(groups,key,pos,"Vehicles",(-11.0 if key == "tank" else -13.0) if u.moving else -24.0,pitch*(1.09 if u.moving else .84),10 if u.moving else 2)
	selected_id = picked
	if zoom > 0:
		for b in w.buildings:
			if b.dead or not is_instance_valid(b.node) or b.node.position.distance_squared_to(focus)>10000 or not audible(b):
				continue
			var key := facility(b.key)
			if b.get("fire",0.0) > .02:
				key = "fire"
			elif repairing(b):
				key = "repair"
			elif not b.built:
				key = "build" if b.builders > 0 else "city"
			elif w.disabled(b) or not b.get("supplied",true):
				continue
			elif not b.queue.is_empty() and b.queue_prog > 0:
				key = "works"
			if key != "city":
				collect(groups,key,b.node.position,"Cities",-23 if b.get("blackout",false) else -17,1,8)
		if w.traffic_ctrl != null and w.road_traffic:
			for ship in w.traffic_ctrl.vehicles.values():
				if not is_instance_valid(ship.node) or not ship.node.is_visible_in_tree():
					continue
				var berth: Vector3 = ship.node.position
				if berth.distance_squared_to(focus)<14400 and (w.fog == null or w.fog.watches(berth)):
					collect(groups,"ship",berth,"Cities",-18,.93,4)
			for c in w.traffic_ctrl._fleet:
				if c.bodies.is_empty() or c.v < .1 or not c.bodies[0].has("at"):
					continue
				var at: Vector3 = c.bodies[0].at
				if at.distance_squared_to(focus) < 4900 and (w.fog == null or w.fog.watches(at)):
					collect(groups,"works" if c.kind=="rail" else "vehicle",at,"Cities",-23,1.14,3)
		var ambient := "grove"
		if w.is_water(focus,0):
			ambient = "river"
		elif w.ambience != null and w.ambience.winter*w.climate.y > .52:
			ambient = "frost"
		elif w.ambience != null and w.ambience.dusk > .4:
			ambient = "night"
		elif surface(focus) == "sand":
			ambient = "dunes"
		collect(groups,ambient,focus,"Environment",-24,1,30)
	mix(groups,zoom)

func mix(groups: Dictionary, zoom: float) -> void:
	var masking = get_parent().mix
	activity = 0.0
	var ranked := groups.values()
	ranked.sort_custom(func(a,b): return a.score>b.score)
	var cap := 8 if preload("res://scripts/graphics_levels.gd").sparse(w) else LIMIT
	if masking.combat > 0.72:
		cap = mini(cap, 5)
	var wanted := {}
	var counts := {}
	for g in ranked:
		if wanted.size() >= cap:
			break
		var bus: String = g.bus
		var idx := AudioServer.get_bus_index(bus)
		if AudioServer.is_bus_mute(idx) or masking.reduction(bus) > 17.0:
			continue
		wanted[g.id] = g
		counts[bus] = int(counts.get(bus, 0)) + 1
		if bus == "Vehicles" or bus == "Cities":
			var db: float = g.db + AudioServer.get_bus_volume_db(idx) - float(TRIM[bus])
			var heard: float = masking.perceived(db, w.cam_focus.distance_to(g.pos), 18.0, 155.0)
			activity = maxf(activity, zoom * smoothstep(-36.0, -12.0, heard))
	for id in active.keys():
		if not wanted.has(id):
			if active[id].bus=="Environment" and zoom>0 and active[id].player.volume_db > -58 and wanted.size() < cap and masking.combat < 0.5:
				active[id].db = -65
				continue
			active[id].player.stop()
			active.erase(id)
	for id in wanted:
		var g: Dictionary = wanted[id]
		var p: AudioStreamPlayer3D
		if active.has(id) and active[id].player.playing:
			p = active[id].player
		else:
			for candidate in pool:
				if not candidate.playing:
					p = candidate
					break
			if p == null:
				continue
			p.bus = g.bus
			p.max_db = -53.0
			p.stream = bank[g.key]
			p.volume_db = -55
			p.pitch_scale = g.pitch
			p.global_position = g.pos
			p.reset_physics_interpolation()
			p.play(rng.randf()*p.stream.get_length()*.85)
		g.player = p
		g.db += linear_to_db(maxf(.001,zoom)) - 3.0 * log(float(counts[g.bus]))
		active[id] = g

func _process(delta: float) -> void:
	if w.ambience == null:
		return
	var dt := delta/maxf(Engine.time_scale,.0001)
	duck = move_toward(duck,0.0,dt*.65)
	if w.game_speed <= 0:
		if not was_paused:
			for p in pool:
				p.stop()
			active.clear()
			activity = 0.0
			was_paused = true
		return
	was_paused = false
	elapsed -= dt
	if elapsed <= 0:
		elapsed = .14
		scan()
	for g in active.values():
		var p: AudioStreamPlayer3D = g.player
		var mask: float = get_parent().mix.reduction(g.bus)
		var rate := 360.0 if mask > 3.0 else (28.0 if g.bus=="Environment" else 105.0)
		p.volume_db = move_toward(p.volume_db,g.db - mask,dt * rate)
		p.max_db = player_ceiling(p.volume_db)
		p.pitch_scale = move_toward(p.pitch_scale,g.pitch,dt*.7)
		p.global_position = p.global_position.lerp(g.pos,minf(1,dt*9))


static func player_ceiling(db: float) -> float:
	# Sources at the camera focus must still obey the mask at point-blank range.
	return minf(-8.0, db + 2.0)

func reset() -> void:
	stop_speech()
	for p in pool:
		p.stop()
	active.clear()
	activity = 0.0
	elapsed = 0.0
	repair_ticks.clear()
	selected_id = 0
	priority_until = 0
	last_alert = -5000
	duck = 0.0
	voice_at = 0
	last.clear()
	for p in voices.values():
		p.stop()

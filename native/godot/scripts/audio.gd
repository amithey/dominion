extends Node3D
## Positional battle sound and adaptive 3-state music for the native world.
## Shared effects live in res://audio. Soundscape owns the Atlas bank, local
## movement, industry, device speech and the new synchronized score.
## One-shots play from a pool of 3D players; the listener sits on the ground at
## the camera focus, because an RTS camera is too high for natural distance
## fall-off. Distant sounds are quieter and muffled by the players' attenuation
## filter. An "SFX" bus adds a little open-air reverb and a limiter keeps many
## explosions from clipping.

const Priority := preload("res://scripts/sound_priority.gd")
const Battle := preload("res://scripts/battle_sounds.gd")
const POOL_SIZE := Priority.MAX_VOICES
const FIRING := ["rifle", "carbine", "mg_burst", "cannon", "naval_gun", "naval_fast", "artillery_fire", "missile_launch", "explosion", "nuke_blast",
	"heavy_mg", "autocannon", "flak", "railgun", "rocket_launch", "mortar_fire", "sniper"]
const MOST_WAITING := 48

var scene_mix := preload("res://scripts/soundscape.gd").new()
var _streams := {}
var bank := {}                  # battle sound -> its takes (battle_sounds.gd)
var _recent := {}               # battle sound -> the takes played last
var _coming: Array[Dictionary] = []   # sounds on their way to the ear
var _place := []                # how the place round the focus answers a shot, and what it is changing to
var _place_to := []
var _place_wait := 0.0
var _echo: AudioEffectReverb
var _pool: Array[AudioStreamPlayer3D] = []
var mix := Priority.new()
var _listener: AudioListener3D
var _wind: AudioStreamPlayer
var _surf: AudioStreamPlayer3D
var _music: AudioStreamPlayer
var _tension_music: AudioStreamPlayer
var _battle_music: AudioStreamPlayer
var _battle_hold := 0.0
var _battle_mix := 0.0
var _war_tension := 0.0
var _war_target := 0.0
var _focus := Vector3.ZERO
var _click: AudioStreamPlayer
var _feedback: AudioStreamPlayer
var _cues := {}
var _bird_wait := 4.0

func _ready() -> void:
	_setup_buses()
	for name in ["siren_short", "ui_click"]:
		var path := "res://audio/%s.wav" % name
		if ResourceLoader.exists(path):
			_streams[name] = load(path)
	for name in ["engine_loop", "tank_loop", "jet_loop", "heli_loop", "ship_loop", "wind_loop", "surf_loop", "crow", "gull"]:
		_streams[name] = load("res://audio/places/%s.ogg" % name)   # real recordings (tools/compose_places.py)
	for name in Battle.TAKES:
		var takes := []
		for i in int(Battle.TAKES[name]):
			takes.append(load("res://audio/battle/%s_%d.ogg" % [name, i]))
		bank[name] = takes
	for i in range(POOL_SIZE):
		var p := AudioStreamPlayer3D.new()
		p.bus = "Gunfire"
		p.max_db = 1.0
		p.max_distance = 440.0
		p.attenuation_filter_cutoff_hz = 4200.0
		p.attenuation_filter_db = -18.0
		add_child(p)
		_pool.append(p)
	add_child(scene_mix)
	scene_mix.ensure_loop(_streams.wind_loop)
	scene_mix.ensure_loop(_streams.surf_loop)
	_listener = AudioListener3D.new()
	add_child(_listener)
	_listener.make_current()
	_wind = AudioStreamPlayer.new()
	_wind.stream = _streams.get("wind_loop")
	_wind.volume_db = -24.0
	_wind.bus = "Environment"
	add_child(_wind)
	if _wind.stream != null:
		_wind.play()
	_surf = AudioStreamPlayer3D.new()
	_surf.stream = _streams.get("surf_loop")
	_surf.unit_size = 30.0
	_surf.max_distance = 260.0
	_surf.volume_db = -10.0
	_surf.bus = "Environment"
	add_child(_surf)
	# Music (tools/make-music.gd): 3-tier adaptive music (peace -> war tension -> active battle).
	_music = AudioStreamPlayer.new()
	_music.stream = scene_mix.bank.horizon
	_music.bus = "Music"
	_music.volume_db = -9.0
	_music.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_music)
	_music.play()

	_tension_music = AudioStreamPlayer.new()
	_tension_music.stream = scene_mix.bank.council
	_tension_music.bus = "Music"
	_tension_music.volume_db = -80.0
	_tension_music.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_tension_music)
	if _tension_music.stream != null:
		_tension_music.play()

	_battle_music = AudioStreamPlayer.new()
	_battle_music.stream = scene_mix.bank.frontier
	_battle_music.bus = "Music"
	_battle_music.volume_db = -80.0
	_battle_music.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_battle_music)
	_battle_music.play()
	# A soft click on every button, wherever it is.
	_click = scene_mix.voices.Interface
	_click.stream = scene_mix.bank.click_0
	_feedback = AudioStreamPlayer.new()
	_feedback.bus = "Interface"
	_feedback.volume_db = -14.0
	_feedback.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_feedback)
	for cue in ["ready", "accepted", "rejected", "counter", "alert"]:
		_cues[cue] = _cue(cue)
	get_tree().node_added.connect(_on_node_added)
	for b in get_tree().root.find_children("*", "BaseButton", true, false):
		_on_node_added(b)

func _on_node_added(node: Node) -> void:
	if node is BaseButton and not node.has_meta("clicks"):
		node.set_meta("clicks", true)
		node.pressed.connect(_play_click)
		node.mouse_entered.connect(_hover.bind(node))

func _hover(button: BaseButton) -> void:
	if scene_mix.options.hover and not button.disabled and button.is_visible_in_tree():
		scene_mix.cue("hover","Hover",-29)

func _play_click() -> void:
	if _click != null and is_instance_valid(_click) and _click.is_inside_tree():
		scene_mix.cue("click","Interface",-19)

func _setup_buses() -> void:
	for extra in ["Music", "Interface"]:
		if AudioServer.get_bus_index(extra) == -1:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, extra)
			AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")
			AudioServer.set_bus_volume_db(AudioServer.bus_count - 1, scene_mix.TRIM[extra])
	if AudioServer.get_bus_index("SFX") != -1:
		_echo = AudioServer.get_bus_effect(AudioServer.get_bus_index("Gunfire"), 0)
		return
	AudioServer.add_bus()
	var sfx := AudioServer.bus_count - 1
	AudioServer.set_bus_name(sfx, "SFX")
	AudioServer.set_bus_send(sfx, "Master")
	AudioServer.set_bus_volume_db(sfx, scene_mix.TRIM.SFX)
	var reverb := AudioEffectReverb.new()
	reverb.room_size = 0.55
	reverb.damping = 0.6
	reverb.wet = 0.12
	reverb.dry = 1.0
	AudioServer.add_bus_effect(sfx, reverb)
	# Guns and blasts have a bus of their own inside "SFX": the place they are fired in answers them (_surroundings).
	AudioServer.add_bus()
	var guns := AudioServer.bus_count - 1
	AudioServer.set_bus_name(guns, "Gunfire")
	AudioServer.set_bus_send(guns, "SFX")
	_echo = AudioEffectReverb.new()
	_echo.hipass = 0.12
	_echo.spread = 1.0
	_echo.dry = 1.0
	AudioServer.add_bus_effect(guns, _echo)
	var limiter := AudioEffectHardLimiter.new()
	limiter.ceiling_db = -1.0
	AudioServer.add_bus_effect(0, limiter)

func reset_match() -> void:
	scene_mix.reset()
	for player in _pool:
		player.stop()
	_feedback.stop()
	_battle_hold = 0
	_battle_mix = 0
	_war_target = 0
	_war_tension = 0
	mix.reset()
	_coming.clear()
	_place_to = []
	_place_wait = 0.0
	_bird_wait = 4.0

## Updates the strategic war-tension target (0..1) from diplomacy / DEFCON state.
func set_war_state(at_war: bool, defcon_level := 5) -> void:
	if at_war:
		_war_target = 1.0
	elif defcon_level <= 2:
		_war_target = 0.8
	elif defcon_level == 3:
		_war_target = 0.4
	else:
		_war_target = 0.0

## Plays a one-shot at a world position. `size` scales how far it carries (and for "explosion" how big a blast it is:
## 1.6 more than the explosion's own size). `voice` is the pitch of the one that fires, so a kind of unit keeps its own.
## What is far off is heard later than it is seen.
func play(name: String, at: Vector3, volume_db := 0.0, size := 1.0, voice := 1.0) -> void:
	if not is_inside_tree() or not Priority.SOURCES.has(name):
		return
	var w := get_parent()
	var spec: Array = Priority.SOURCES[name]
	var ground := at.distance_to(_focus)
	var wild := name in ["crow", "gull"]
	if not wild:
		volume_db -= Battle.height_loss(_view()) * (0.4 if name == "nuke_blast" else 1.0)
	if Priority.perceived(volume_db + spec[1], ground, maxf(0.1, 14.0 * size), spec[0]) < -46.0:
		return
	var fog = w.get("fog")
	if fog != null and fog.enabled and not fog.watches(at):
		return
	if ground < 240.0 and name in FIRING:
		_battle_hold = 18.0
	if wild and (mix.reduction("Wildlife") > 9.0 or not w.wildlife_enabled or AudioServer.is_bus_mute(AudioServer.get_bus_index("Environment"))):
		return
	var event := {"name":name, "key":_key(name, at, size), "at":at, "db":volume_db, "size":size, "voice":voice, "left":0.0}
	if ground > Battle.DELAY_FROM and not wild and name != "incoming":
		event.left = ground / Battle.SPEED_OF_SOUND
		_wait_for(event)
	else:
		_sound(event)

func _view() -> float:
	var far = get_parent().get("cam_dist")
	return float(far) if far != null else 80.0

## Which row of Battle.TAKES (or stream of _streams) a sound is, before distance.
func _key(name: String, at: Vector3, size: float) -> String:
	if name != "explosion":
		return name
	var w := get_parent()
	var key := Battle.blast(size - 1.6)
	if key != "blast_small" and at.y < float(w.map.seaLevel) + 4.0 and w.height_at(at.x, at.z) < float(w.map.seaLevel) - 0.5:
		return "blast_water"
	return key

func _wait_for(event: Dictionary) -> void:
	# A barrage far away: shots that would reach the ear as one are one.
	for other in _coming:
		if other.key == event.key and absf(other.left - event.left) < 0.06 and event.at.distance_squared_to(other.at) < 324.0:
			return
	if _coming.size() >= MOST_WAITING:
		if event.name != "explosion" and event.name != "nuke_blast":
			return
		_coming.pop_front()
	_coming.append(event)

## Lets everything that is due by `dt` seconds from now be heard.
func arrive(dt: float) -> void:
	if _coming.is_empty():
		return
	var due: Array[Dictionary] = []
	for i in range(_coming.size() - 1, -1, -1):
		_coming[i].left -= dt
		if _coming[i].left <= 0.0:
			due.append(_coming[i])
			_coming.remove_at(i)
	due.reverse()
	for event in due:
		_sound(event)

func _sound(event: Dictionary) -> void:
	var name: String = event.name
	var at: Vector3 = event.at
	var spec: Array = Priority.SOURCES[name]
	var ground := at.distance_to(_focus)
	var unit := maxf(0.1, 14.0 * float(event.size))
	var level := Priority.perceived(float(event.db) + spec[1], ground, unit, spec[0])
	if level < -46.0:
		return
	var slot := mix.choose(name, at, level, _voice_limit())
	if slot < 0:
		return
	var rng: RandomNumberGenerator = scene_mix.rng
	var key: String = event.key
	var afar := false
	if Battle.AFAR.has(key):
		var row: Array = Battle.AFAR[key]
		if Battle.hearing(ground, _view()) > float(row[1]) * rng.randf_range(0.88, 1.12):   # (no ring on the map where the sound changes)
			key = row[0]
			afar = true
	var stream: AudioStream = _take(key) if bank.has(key) else _streams.get(key)
	if stream == null:
		return
	var p: AudioStreamPlayer3D
	if slot < mix.voices.size():
		p = mix.voices[slot].player
	else:
		for candidate in _pool:
			if not candidate.playing and not mix.voices.any(func(v): return v.player == candidate):
				p = candidate
				break
	if not is_instance_valid(p) or not p.is_inside_tree():
		return
	var wild := name in ["crow", "gull"]
	var db := float(event.db) + (0.0 if wild else rng.randf_range(-1.8, 1.2))   # no two charges burn alike
	var voice := {"key":name, "at":at, "score":level, "power":level, "db":db, "age":0.0, "player":p, "wild":wild, "take":stream, "afar":afar}
	if slot < mix.voices.size():
		mix.voices[slot] = voice
	else:
		mix.voices.append(voice)
	p.bus = "Environment" if wild else "Gunfire"
	p.stream = stream
	p.max_distance = spec[0]
	p.unit_size = unit
	p.volume_db = db - 2.0 * log(mix.voices.size())
	p.max_db = minf(1.0, p.volume_db + 2.0)
	p.pitch_scale = float(event.voice) * rng.randf_range(0.93, 1.07)
	p.global_position = at
	p.reset_physics_interpolation()
	p.play()
	if name == "explosion" and not afar and ground < 110.0:
		var falls := Battle.debris(get_parent(), at, rng.randf())
		if falls != "":
			var big := clampf(float(event.size) - 1.6, 0.4, 4.0)
			_wait_for({"name":"debris", "key":falls, "at":at, "db":float(event.db) - 2.0 + big, "size":1.0 + big * 0.4, "voice":1.1 - big * 0.06,
				"left":rng.randf_range(0.12, 0.3) + 0.12 * big})

## One of a sound's takes, never one of the last ones heard.
func _take(key: String) -> AudioStream:
	var takes: Array = bank[key]
	var recent: Array = _recent.get_or_add(key, [])
	var i: int = scene_mix.rng.randi_range(0, takes.size() - 1)
	while i in recent:
		i = (i + 1) % takes.size()
	recent.append(i)
	if recent.size() > takes.size() / 2:
		recent.pop_front()
	return takes[i]

## The town, the hills or the plain round the focus changes how shots ring, a little at a time.
func _surroundings(dt: float) -> void:
	_place_wait -= dt
	if _place_wait <= 0.0 or _place_to.is_empty():
		_place_wait = 0.8
		_place_to = Battle.place(get_parent(), _focus)
		if _place.is_empty():
			_place = _place_to.duplicate()
	var step := 1.0 - exp(-dt * 1.6)
	var moved := false
	for i in 5:
		var next := lerpf(_place[i], _place_to[i], step)
		moved = moved or absf(next - _place[i]) > absf(_place[i]) * 0.0005
		_place[i] = next
	if not moved and _echo.wet == _place[2]:
		return
	_echo.room_size = _place[0]
	_echo.damping = _place[1]
	_echo.wet = _place[2]
	_echo.predelay_msec = _place[3]
	_echo.predelay_feedback = _place[4]

func _voice_limit() -> int:
	return Priority.LOW_VOICES if preload("res://scripts/graphics_levels.gd").sparse(get_parent()) else Priority.MAX_VOICES

# Sample the actual flock positions only when a call is due. No per-bird players.
func _wildlife(dt: float) -> void:
	var w := get_parent()
	if not w.wildlife_enabled or w.game_speed <= 0 or w.cam_dist > 165 or w.ambience == null:
		return
	_bird_wait -= dt
	if _bird_wait > 0.0:
		return
	_bird_wait = 2.0
	if mix.reduction("Wildlife") > 9.0 or w.ambience.dusk > 0.55:
		return
	var nearest := 130.0
	var call := ""
	var pos := Vector3.ZERO
	for flock in w.ambience._flocks:
		if not flock.home or flock.flee > 0.0 or not flock.root.is_visible_in_tree():
			continue
		var at: Vector3 = flock.birds[0].node.global_position
		var distance := at.distance_to(_focus)
		if distance < nearest and (w.fog == null or not w.fog.enabled or w.fog.watches(at)):
			nearest = distance
			call = "gull" if flock.gull else "crow"
			pos = at
	if call != "":
		play(call, pos, -14.0, 2.2)
		_bird_wait = scene_mix.rng.randf_range(10.0, 22.0)

## A looping engine tailored to unit class: "vehicle", "tank", "jet", "heli", or "ship".
func add_engine(parent: Node3D, kind := "vehicle") -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	var stream_key: String = {
		"tank": "tank_loop",
		"jet": "jet_loop",
		"heli": "heli_loop",
		"ship": "ship_loop",
	}.get(kind, "engine_loop")
	p.stream = _streams.get(stream_key, _streams.get("engine_loop"))
	p.bus = "Vehicles"
	match kind:
		"jet":
			p.unit_size = 14.0
			p.max_distance = 260.0
			p.volume_db = -18.0
		"heli":
			p.unit_size = 12.0
			p.max_distance = 220.0
			p.volume_db = -16.0
		"ship":
			p.unit_size = 13.0
			p.max_distance = 220.0
			p.volume_db = -17.0
		"tank":
			p.unit_size = 11.0
			p.max_distance = 190.0
			p.volume_db = -16.0
		_:
			p.unit_size = 10.0
			p.max_distance = 180.0
			p.volume_db = -17.0
	p.pitch_scale = randf_range(0.92, 1.04)
	parent.add_child(p)
	if p.stream != null:
		p.play(randf() * 1.5)
	return p

func engine_update(engine: AudioStreamPlayer3D, moving: bool, delta: float, kind := "vehicle") -> void:
	var loud := -8.0 if moving else -18.0
	var pitch := 1.12 if moving else 0.88
	if kind == "jet":
		loud = -7.0 if moving else -22.0
		pitch = 1.16 if moving else 0.82
	elif kind == "heli":
		loud = -8.0 if moving else -13.0
		pitch = 1.06 if moving else 0.94
	elif kind == "ship":
		loud = -9.0 if moving else -19.0
		pitch = 1.05 if moving else 0.86
	engine.volume_db = lerpf(engine.volume_db, loud, minf(1.0, delta * 2.0))
	engine.pitch_scale = lerpf(engine.pitch_scale, pitch, minf(1.0, delta * 1.5))

## Listener on the ground at the camera focus, facing the camera's way.
## `coast` is the nearest shoreline point, where the surf plays from.
func follow(focus: Vector3, camera: Camera3D, coast: Vector3) -> void:
	_focus = focus
	_listener.global_transform = Transform3D(camera.global_basis, focus + Vector3.UP * 2.0)
	_surf.global_position = coast
	var distance := focus.distance_to(coast)
	if _surf.playing and distance > _surf.max_distance:
		_surf.stop()
	elif not _surf.playing and distance < _surf.max_distance - 5.0 and _surf.stream != null:
		_surf.play()

## Real-time crossfade, independent of 1x/4x simulation speed.
func _process(delta: float) -> void:
	delta /= maxf(Engine.time_scale, 0.001)
	var w := get_parent()
	var weather := 0.0
	if w.weather != null and not AudioServer.is_bus_mute(AudioServer.get_bus_index("Environment")):
		weather = maxf(w.weather.state.x, w.weather.state.z * 0.75)
	if w.get("nav_ready") == true:
		_surroundings(delta)
	arrive(delta)
	mix.step(delta, _focus, _voice_limit(), scene_mix.activity, weather)
	_surf.volume_db = -10.0 - mix.reduction("Weather")
	_surf.max_db = _surf.volume_db
	_wildlife(delta)
	_battle_hold = maxf(0.0, _battle_hold - delta)
	_battle_mix = move_toward(_battle_mix, 1.0 if scene_mix.options.adaptive and _battle_hold > 0.0 else 0.0, delta / 6.0)
	_war_tension = move_toward(_war_tension, _war_target if scene_mix.options.adaptive else 0.0, delta / 5.0)
	if _music != null and _battle_music != null:
		var duck_db := 5.0 * scene_mix.duck
		var peace_w := (1.0 - _battle_mix * .68) * (1.0 - _war_tension * .42)
		var tension_w := (1.0 - _battle_mix) * _war_tension
		_music.volume_db = linear_to_db(maxf(0.0001, peace_w * db_to_linear(-9.0 - duck_db)))
		if _tension_music != null and _tension_music.stream != null:
			_tension_music.volume_db = linear_to_db(maxf(0.0001, tension_w * db_to_linear(-11.0 - duck_db)))
		_battle_music.volume_db = linear_to_db(maxf(0.0001, _battle_mix * db_to_linear(-12.0 - duck_db)))

func diplomatic_feedback(kind: String) -> void:
	if _feedback != null and is_instance_valid(_feedback) and _feedback.is_inside_tree() and _cues.has(kind):
		_feedback.stream = _cues[kind]
		_feedback.play()

static func _cue(kind: String) -> AudioStreamWAV:
	var rate := 22050
	var data := PackedByteArray()
	data.resize(int(rate * 0.32) * 2)
	var pitches: Array = {"ready": [440.0, 554.37], "accepted": [523.25, 659.25], "rejected": [392.0, 293.66], "counter": [440.0, 493.88], "alert": [698.46, 523.25]}[kind]
	for i in range(data.size() / 2):
		var t := float(i) / rate
		var age := fmod(t, 0.16)
		var env := smoothstep(0.0, 0.008, age) * exp(-age * 24.0) * (1.0 - smoothstep(0.12, 0.16, age))
		data.encode_s16(i * 2, int(sin(TAU * float(pitches[mini(1, int(t / 0.16))]) * age) * env * 8000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = data
	return wav

extends Node3D
## Local visual effects use campaign seconds, independent of the simulation RNG.
var w: Node
var precipitation: MultiMeshInstance3D
var mat: ShaderMaterial
var rain: AudioStreamPlayer
var thunder: AudioStreamPlayer
var last_t := -1.0
var sky_tick := -1
var sky_options := 0
var state := Vector4.ZERO
var night := 0.0
var wet := 0.0
var haze := 0.0
var clock_s := 0.0
var lightning := 0.0
var strike := -100.0

func _init(world: Node) -> void:
	w = world

func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3149
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = QuadMesh.new()
	mm.instance_count = 4800
	for i in mm.instance_count:
		mm.set_instance_transform(i,Transform3D.IDENTITY)
		mm.set_instance_custom_data(i,Color(rng.randf(),rng.randf(),rng.randf(),rng.randf()))
	precipitation = MultiMeshInstance3D.new()
	precipitation.multimesh = mm
	precipitation.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	precipitation.custom_aabb = AABB(-Vector3.ONE*120,Vector3.ONE*240)
	mat = ShaderMaterial.new()
	mat.shader = preload("res://shaders/precipitation.gdshader")
	precipitation.material_override = mat
	add_child(precipitation)
	rain = _player(preload("res://audio/shower.wav"))
	thunder = _player(preload("res://audio/thunder.wav"))
	preload("res://scripts/soundscape.gd").ensure_loop(rain.stream)
	apply(0.0)

func _player(stream: AudioStreamWAV) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = "Environment"
	p.stream = stream
	add_child(p)
	return p

static func pulse(t: float, begin: float, end: float, ramp: float) -> float:
	return smoothstep(begin,begin+ramp,t)*(1.0-smoothstep(end-ramp,end,t))

static func sample(t: float, climate: Vector3, seed_value: int) -> Dictionary:
	var day := fposmod(t,720.0)
	var delay := float(posmod(seed_value*17,23))
	var front := fposmod(day-delay,720.0)
	var storm := maxf(pulse(front,62,149,22),pulse(front,405,509,25))
	var cold := pulse(front,550,690,30)
	var dust := smoothstep(.62,.91,climate.x)
	var snow := cold*smoothstep(.38,.88,climate.y)
	var rain := (storm*.96+cold*(1.0-snow)*.63)*(1.0-dust)
	var sand := maxf(storm,cold)*dust
	var breeze := clampf(.12+.14*sin(day*TAU/120.)+.76*maxf(storm,cold),0,1)
	var fog := maxf(pulse(day,170,233,25),pulse(day,510,572,24))
	var night := pulse(day,274,405,47)
	var wet := maxf(rain,.65*maxf(pulse(front,97,188,39),pulse(front,445,545,37))*(1.0-dust))
	var growth := pulse(day,18,486,124)
	var ripe := pulse(day,242,503,80)
	return {"state":Vector4(rain,snow,sand,breeze),"night":night,"haze":fog,"wet":wet,
		"season":Vector4(growth,ripe,wet,night),"heat":pulse(day,198,315,32)*climate.x}

func apply(t: float) -> void:
	var values := sample(t,w.climate,int(w.map.get("mapSeed",7)))
	state = values.state if w.weather_enabled else Vector4.ZERO
	wet = values.wet if w.weather_enabled else 0.0
	haze = values.haze if w.weather_enabled else 0.0
	night = values.night if w.night_enabled else 0.0
	var season: Vector4 = values.season
	season.z = wet
	season.w = night
	RenderingServer.global_shader_parameter_set("weather_state",state)
	RenderingServer.global_shader_parameter_set("growing_season",season)
	var storm := maxf(state.x,maxf(state.y,state.z))
	var heat := float(values.heat) if w.weather_enabled else 0.0
	var mist := heat*.00034+haze*.00185+state.z*.0032+storm*.00074
	# (seen from the height of the world view the same air would hide the ground)
	w.env.fog_density = (.00036+mist*(1.0-.65*smoothstep(120,335,w.cam_dist)))*clampf(pow(520.0/maxf(w.cam_dist,1.0),2.0),.02,1.0)
	w.env.fog_light_color = Color("b3c7d3").lerp(Color("d7ae7c"),maxf(state.z,heat*.33)).lerp(Color("62749a"),night)
	var flash_time := fposmod(t,34.0)
	lightning = state.x*smoothstep(.75,.94,state.x)*pulse(flash_time,6.0,6.75,.24)
	if last_t > t or t-last_t > 3.0 or not w.weather_enabled:
		strike = -100
		thunder.stop()
	if lightning > .3 and t-strike>8.0:
		strike = t
	if t-strike > 1.65 and t-strike < 3.0:
		thunder.volume_db = -15
		thunder.play()
		if not AudioServer.is_bus_mute(AudioServer.get_bus_index("Environment")):
			w.audio.mix.thunder_left = 2.3
		strike = -100
	last_t = t
	var tint := (w.SUN_COLOR as Color).lerp(Color("ffd3a1"),clampf(float(w.ambience.dusk) if w.ambience != null else 0.0,0,1))
	w.sun.light_color = tint.lerp(Color("c0d3ea"),storm*.62).lerp(Color("b1c6ef"),night)
	w.sun.light_energy = w.SUN_ENERGY*(1.0-.42*storm)*(1.0-.62*night)+lightning*.52
	w.env.ambient_light_energy = w.AMBIENT_ENERGY+.08*night+.14*storm
	w.sea_node.material_override.set_shader_parameter("swell",.32+.11*storm)
	var tick := floori(t*2)
	var options := int(w.weather_enabled)+2*int(w.night_enabled)+4*int(w.quality=="low")
	if tick != sky_tick or sky_options != options:
		sky_options = options
		sky_tick = tick
		if w.quality=="low":
			var plain: ProceduralSkyMaterial = w.sky_plain.sky_material
			plain.sky_top_color = Color("2f6fb8").lerp(Color("101932"),night)
			plain.sky_horizon_color = Color("cfdde8").lerp(Color("475777"),night)
			plain.ground_horizon_color = plain.sky_horizon_color
			plain.sky_energy_multiplier = 1.15-.33*storm-.41*night
			plain.sun_angle_max = 20.*(1.-night)
		w.cloud_sky_material.set_shader_parameter("cloud_amount",.62+.33*storm)
		w.cloud_sky_material.set_shader_parameter("darkness",night)
		w.cloud_sky_material.set_shader_parameter("energy",1.15-.33*storm-.41*night)
	var close := 1.0-smoothstep(130,290,w.cam_dist)
	var loud := state.x*(.4+.6*close)
	if loud>.003 and not rain.playing:
		rain.play()
	elif loud<=.003 and rain.playing:
		rain.stop()
	var mask: float = w.audio.mix.reduction("Weather")
	rain.volume_db = linear_to_db(maxf(.0001,loud)) - 14 - mask
	w.audio._wind.volume_db = -24.0 + 8.0 * state.w - mask
	position_particles()

func position_particles() -> void:
	var storm := maxf(state.x,maxf(state.y,state.z))
	var close := 1.0-smoothstep(130,290,w.cam_dist)
	precipitation.visible = storm>.01 and close>0.0
	if precipitation.visible:
		precipitation.multimesh.visible_instance_count = roundi(close*storm*float({"low":750,"balanced":2450,"high":4800}.get(w.quality,2450)))
		var span := clampf(w.cam_dist*1.18,35,165)
		var centre: Vector3 = w.camera.global_position-w.camera.global_basis.z*span*.43
		precipitation.position = centre
		mat.set_shader_parameter("centre",centre)
		mat.set_shader_parameter("span",span)
		mat.set_shader_parameter("clock_s",clock_s)

func _process(delta: float) -> void:
	if w.game_speed>0:
		clock_s += delta/maxf(Engine.time_scale,.0001)
	apply(w.game_time)

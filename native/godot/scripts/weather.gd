extends Node3D
const Daylight := preload("res://scripts/daylight.gd")
## Local visual effects use campaign seconds, independent of the simulation RNG.
const MOON_ENERGY := 1.05
const NIGHT_AMBIENT := 2.00     # the night sky is dark: what is left of its light is turned up, so the field stays readable
var w: Node
# The OpenGL renderer adds light in sRGB, where the same faint sky comes out much darker.
var dim_renderer := 3.0 if RenderingServer.get_current_rendering_method()=="gl_compatibility" else 1.0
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
var snow_lies := 0.0      # how much of the ground is under snow
var wind_told := -100.0
var haze := 0.0
var clock_s := 0.0
var swell := 0.32   # height of the sea's waves (sea_swell.gd)
var lightning := 0.0
var strike := -100.0

const PLAIN_CLOUD := .62   # share of cloud white in the plain sky of the lower graphics levels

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
	rain = _player(preload("res://audio/places/shower.ogg"))
	thunder = _player(preload("res://audio/places/thunder.ogg"))
	preload("res://scripts/soundscape.gd").ensure_loop(rain.stream)
	apply(0.0)

func _player(stream: AudioStream) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = "Environment"
	p.stream = stream
	add_child(p)
	return p

## The wind over the field in m/s: the way the gas drifts (wmd.gd), veering slowly, a breeze on a fair day and a gale in a storm.
func wind(t: float) -> Vector3:
	var way := Vector2(0.9,0.44)
	if w.wmd != null and w.wmd.wind.length() > .01:
		way = w.wmd.wind.normalized()
	way = way.rotated(.45*sin(t*TAU/210.0))*(.45+3.4*state.w)
	return Vector3(way.x,0,way.y)

static func pulse(t: float, begin: float, end: float, ramp: float) -> float:
	return smoothstep(begin,begin+ramp,t)*(1.0-smoothstep(end-ramp,end,t))

## The weather at campaign second `seconds`. The year is written on daylight.gd's dial; showers and snowfalls come and go within a day.
const SHOWERS := [[46,66],[78,116],[274,292],[405,436],[466,500]]
const SNOWFALLS := [[550,580],[590,652],[664,692]]

static func spells(front: float, list: Array, ramp: float) -> float:
	var out := 0.0
	for s in list: out = maxf(out,pulse(front,s[0],s[1],ramp))
	return out

static func sample(seconds: float, climate: Vector3, seed_value: int) -> Dictionary:
	var t := Daylight.dial(seconds)
	var day := fposmod(t,720.0)
	var delay := float(posmod(seed_value*17,23))
	var front := fposmod(day-delay,720.0)
	var storm := spells(front,SHOWERS,7)
	var cold := spells(front,SNOWFALLS,8)
	var dust := smoothstep(.62,.91,climate.x)
	var snow := cold*smoothstep(.38,.88,climate.y)
	var rain := (storm*.96+cold*(1.0-snow)*.63)*(1.0-dust)
	var sand := maxf(storm,cold)*dust
	var breeze := clampf(.12+.14*sin(seconds*TAU/120.)+.76*maxf(storm,cold),0,1)
	var fog := maxf(pulse(day,170,233,25),pulse(day,510,572,24))
	var night := float(Daylight.light(t,climate).night)
	var wet := maxf(rain,.65*maxf(pulse(front,97,188,39),pulse(front,445,545,37))*(1.0-dust))
	var growth := pulse(day,18,486,124)
	var ripe := pulse(day,242,503,80)
	return {"state":Vector4(rain,snow,sand,breeze),"night":night,"haze":fog,"wet":wet,
		"season":Vector4(growth,ripe,wet,night),"heat":pulse(day,198,315,32)*climate.x}

func apply(t: float) -> void:
	var mark := Daylight.dial(t)
	var values := sample(t,w.climate,int(w.map.get("mapSeed",7)))
	state = values.state if w.weather_enabled else Vector4.ZERO
	wet = values.wet if w.weather_enabled else 0.0
	snow_lies = clampf(Daylight.season(mark).x,0.0,1.0)*smoothstep(.38,.88,w.climate.y) if w.weather_enabled else 0.0
	if absf(t-wind_told) > 1.5:
		wind_told = t
		w.effects.set_wind(wind(t))
	haze = values.haze if w.weather_enabled else 0.0
	night = values.night if w.night_enabled else 0.0
	var season: Vector4 = values.season
	season.z = wet
	season.w = night
	var light := Daylight.light(mark,w.climate,w.night_enabled)
	var gold := float(light.gold)
	var dusk := float(light.dusk)
	var glow := maxf(gold*.75,dusk)
	RenderingServer.global_shader_parameter_set("season_look",Daylight.season(mark))
	RenderingServer.global_shader_parameter_set("weather_state",state)
	RenderingServer.global_shader_parameter_set("growing_season",season)
	var storm := maxf(state.x,maxf(state.y,state.z))
	var heat := float(values.heat) if w.weather_enabled else 0.0
	var mist := heat*.00030+haze*.00120+state.z*.0015+storm*.00045
	# (seen from the height of the world view the same air would hide the ground)
	w.env.fog_density = (.00032+mist*(1.0-.82*smoothstep(75,300,w.cam_dist)))*clampf(pow(290.0/maxf(w.cam_dist,1.0),2.0),.02,1.0)
	w.env.fog_light_color = Color("b3c7d3").lerp(Color("dcc0a4"),gold*.6).lerp(Color("d7ae7c"),maxf(state.z,heat*.33)*(1.0-.7*smoothstep(75,300,w.cam_dist))).lerp(Color("8d7a8c"),dusk*.6).lerp(Color("33415f"),night)
	# Mist lies in the hollows and over the water before sunrise: it thickens with the depth of the valley, whatever the distance.
	var vale := Daylight.valley_mist(mark,w.climate) if w.weather_enabled and w.night_enabled else 0.0
	vale *= 1.0-smoothstep(150,360,w.cam_dist)
	w.env.fog_height = float(w.map.seaLevel)+1.5+w.relief_height*.16
	w.env.fog_height_density = vale*.30/(1.5+w.relief_height*.16)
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
	if w.night_enabled:
		tint = (w.SUN_COLOR as Color).lerp(Color("ffc081"),gold).lerp(Color("ff9a62"),dusk*.6)
	var beam := (1.0-.42*storm)*float(light.power)
	if light.moon:
		w.sun.light_color = Color("8fb0f5")
		w.sun.light_energy = MOON_ENERGY*beam+lightning*.52
	else:
		w.sun.light_color = tint.lerp(Color("c0d3ea"),storm*.62)
		w.sun.light_energy = w.SUN_ENERGY*beam*(1.0-.12*gold)+lightning*.52
	w.env.adjustment_saturation = lerpf(1.12,.80,night)   # colours sink into the dark
	w.sun.rotation_degrees = Daylight.rotation(light.from)
	w.env.ambient_light_energy = w.AMBIENT_ENERGY+.14*storm+1.0*dusk+NIGHT_AMBIENT*night*dim_renderer
	var zenith: Color = Daylight.DAY_ZENITH.lerp(Daylight.GOLD_ZENITH,gold).lerp(Daylight.DUSK_ZENITH,dusk).lerp(Daylight.NIGHT_ZENITH,night*(1.0-dusk*.5))
	var horizon: Color = Daylight.DAY_HORIZON.lerp(Daylight.GOLD_HORIZON,gold*.8).lerp(Daylight.DUSK_HORIZON,dusk).lerp(Daylight.NIGHT_HORIZON,night*(1.0-dusk*.5))
	RenderingServer.global_shader_parameter_set("sky_glow",Color(.37,.55,.70).lerp(Color(.78,.50,.32),gold*.7).lerp(Color(.50,.33,.40),dusk).lerp(Color(.10,.17,.32),night*(1.0-dusk*.5)))
	swell = .32+.11*storm
	w.sea_node.material_override.set_shader_parameter("swell",swell)
	w.sea_node.material_override.set_shader_parameter("clock_s",clock_s)
	var tick := floori(t*2)
	var options := int(w.weather_enabled)+2*int(w.night_enabled)+4*int(w.env.sky==w.sky_plain)
	if tick != sky_tick or sky_options != options:
		sky_options = options
		sky_tick = tick
		if w.env.sky==w.sky_plain:
			var plain: ProceduralSkyMaterial = w.sky_plain.sky_material
			# This sky draws no clouds, but it lights the land like the clouded one: its blue is thinned by their white, or every shadow and all snow would turn blue.
			var white := Color(.58,.56,.53)*(1.0-.75*night)
			plain.sky_top_color = (zenith.lerp(white,PLAIN_CLOUD+.2*storm)*.83).linear_to_srgb()
			plain.sky_horizon_color = (horizon.lerp(white,.3)*.83).linear_to_srgb()
			plain.ground_horizon_color = plain.sky_horizon_color
			plain.sky_energy_multiplier = 1.15-.33*storm-.41*night
			plain.sun_angle_max = 20.*(1.-night)
		w.cloud_sky_material.set_shader_parameter("cloud_amount",.62+.33*storm)
		w.cloud_sky_material.set_shader_parameter("darkness",night)
		w.cloud_sky_material.set_shader_parameter("zenith",zenith)
		w.cloud_sky_material.set_shader_parameter("horizon",horizon)
		w.cloud_sky_material.set_shader_parameter("ground",horizon*Color(.78,.75,.70))
		w.cloud_sky_material.set_shader_parameter("sun_dir",Daylight.direction(light.sun))
		w.cloud_sky_material.set_shader_parameter("sun_col",w.SUN_COLOR.lerp(Color("ffb167"),gold))
		w.cloud_sky_material.set_shader_parameter("sun_power",0.0 if light.moon else w.sun.light_energy)
		w.cloud_sky_material.set_shader_parameter("glow",glow*(1.0-.7*storm))
		if light.moon:
			w.cloud_sky_material.set_shader_parameter("moon_dir",Daylight.direction(light.from))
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
		precipitation.multimesh.visible_instance_count = roundi(close*storm*float({"minimum":400,"low":750,"balanced":2450,"high":4800,"ultra":4800}.get(w.quality,2450)))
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

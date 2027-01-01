extends Node3D
## Battle effects for the native world: guns and what flies out of them (gunfire.gd,
## ordnance.gd), explosions (fireball, rising smoke, sparks, a flash of light and a
## scorch mark on the ground), bullet impacts and burning wrecks.
## Particle and material resources are built once and shared; every effect is
## a short-lived node that update() fades and frees.

signal shake(strength: float, at: Vector3)

var audio: Node  # audio.gd; every effect also plays its sound when set
var world_ref: Node  # world.gd, for the profiler

var _fire: ParticleProcessMaterial
var _smoke: ParticleProcessMaterial
var _sparks: ParticleProcessMaterial
var _dirt: ParticleProcessMaterial
var _puff: ParticleProcessMaterial
var _fire_mesh: QuadMesh
var _smoke_mesh: QuadMesh
var _spark_mesh: QuadMesh
var _dirt_mesh: BoxMesh
var _flash_mesh: QuadMesh
var _scorch: Texture2D
var _shock_mesh: PlaneMesh
var debris: Node3D  # debris.gd: ballistic pieces thrown by blasts
const Ordnance := preload("res://scripts/ordnance.gd")   # the guns and what flies
var shots: RefCounted  # gunfire.gd: muzzles, bursts of tracers, strikes, trails, flares
var blasts: Node3D  # blasts.gd: explosions by kind (a grenade, a shell, a bomb, a fuel-air cloud...), built from layers

var nuclear: Node3D  # nuclear_fx.gd: nuclear bursts, launches and missiles

# Live effects: {node, age, life, kind, ...}
var _live: Array[Dictionary] = []
var _shells: Array[Dictionary] = []

func _ready() -> void:
	debris = preload("res://scripts/debris.gd").new()
	add_child(debris)
	# The shock front of a blast: a ring of dust whipped off the ground, racing outwards.
	var shock_mat := StandardMaterial3D.new()
	shock_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shock_mat.albedo_texture = load("res://assets/art/fx/fx_shock.png")
	shock_mat.vertex_color_use_as_albedo = false
	shock_mat.no_depth_test = false
	_shock_mesh = PlaneMesh.new()
	_shock_mesh.size = Vector2(1, 1)
	_shock_mesh.material = shock_mat
	var soft := _radial([Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)], [0.0, 0.45, 1.0])
	# Fire, smoke and dust are torn clouds, not soft discs (a disc of smoke reads as cotton wool).
	_fire_mesh = _quad(2.0, _billboard(cloud_texture(), true, false))
	_smoke_mesh = _quad(3.1, puffs(_billboard(PUFFS, false, true)))
	_spark_mesh = _quad(0.22, _billboard(soft, true, false))
	# Earth and chips are solid: small lumps.
	_dirt_mesh = BoxMesh.new()
	_dirt_mesh.size = Vector3(0.24, 0.15, 0.19)
	var crumb := StandardMaterial3D.new()
	crumb.vertex_color_use_as_albedo = true
	crumb.roughness = 1.0
	_dirt_mesh.material = crumb
	var flash_mat := ShaderMaterial.new()
	flash_mat.shader = preload("res://shaders/fx_glare.gdshader")
	flash_mat.render_priority = 2
	_flash_mesh = _quad(1.6, flash_mat)

	_fire = _particle_material(Vector3.UP, 180.0, 2.5, 7.0, Vector3(0, 2.0, 0), 5.0,
		[Color(1.6, 1.4, 0.9, 1), Color(1.4, 0.62, 0.14, 0.95), Color(0.55, 0.14, 0.03, 0.55), Color(0.1, 0.05, 0.03, 0)],
		[0.0, 0.2, 0.55, 1.0], 0.9, 2.2, [0.5, 1.4, 1.0])
	_smoke = _particle_material(Vector3.UP, 28.0, 1.2, 3.2, Vector3(0, 0.9, 0), 1.2,
		[Color(0.09, 0.085, 0.08, 0.0), Color(0.10, 0.095, 0.09, 0.82), Color(0.26, 0.25, 0.24, 0.5), Color(0.44, 0.43, 0.41, 0)],
		[0.0, 0.07, 0.5, 1.0], 1.2, 2.2, [0.5, 1.6, 3.2])
	_sparks = _particle_material(Vector3.UP, 70.0, 7.0, 16.0, Vector3(0, -9.8, 0), 0.6,
		[Color(1.0, 0.9, 0.55, 1), Color(1.0, 0.45, 0.1, 1), Color(0.3, 0.08, 0.02, 0)],
		[0.0, 0.5, 1.0], 0.6, 1.2, [1.0, 1.0, 0.6])
	_dirt = _particle_material(Vector3.UP, 40.0, 5.0, 11.0, Vector3(0, -9.8, 0), 0.4,
		[Color(0.17, 0.13, 0.09, 1), Color(0.21, 0.17, 0.12, 0.8), Color(0.26, 0.22, 0.17, 0)],
		[0.0, 0.55, 1.0], 0.5, 1.1, [1.0, 1.15, 0.9])
	_puff = _particle_material(Vector3.UP, 50.0, 0.6, 1.6, Vector3(0, 0.3, 0), 2.0,
		[Color(0.45, 0.41, 0.34, 0.55), Color(0.5, 0.46, 0.4, 0)],
		[0.0, 1.0], 0.4, 0.9, [0.6, 1.3, 1.8])

	var scorch := Gradient.new()
	scorch.set_color(0, Color(0.03, 0.025, 0.02, 0.9))
	scorch.add_point(0.55, Color(0.06, 0.05, 0.04, 0.6))
	scorch.set_color(scorch.get_point_count() - 1, Color(0.1, 0.08, 0.06, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = scorch
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 128
	tex.height = 128
	_scorch = load("res://assets/art/fx/fx_scorch.png") if ResourceLoader.exists("res://assets/art/fx/fx_scorch.png") else tex
	blasts = preload("res://scripts/blasts.gd").new()
	add_child(blasts)
	blasts.setup(self)
	var fields: Node3D = preload("res://scripts/shot_fields.gd").new()
	add_child(fields)
	shots = preload("res://scripts/gunfire.gd").new(self, fields)
	nuclear = preload("res://scripts/nuclear_fx.gd").new()
	add_child(nuclear)
	nuclear.setup(self)

# ---------------------------------------------------------------- building blocks

## Sixteen puffs of smoke rendered in Blender (native/tools/fx/render_puffs.py): lit crests, dark folds, torn edges.
## Every particle of smoke or dust shows one of them (anim_offset picks it).
const PUFFS := preload("res://assets/art/fx/fx_puffs_4x4.png")
static func puffs(m: StandardMaterial3D) -> StandardMaterial3D:
	m.particles_anim_h_frames = 4
	m.particles_anim_v_frames = 4
	m.particles_anim_loop = true
	return m

static var _cloud: Texture2D
## A puff of cloud, 128 pixels: a soft round falloff broken up by fractal noise,
## so smoke, dust and fire show ragged edges and inner billows; each particle
## turns at random, so no two puffs look alike. Shared with ambience.gd's
## chimney smoke.
static func cloud_texture() -> Texture2D:
	if _cloud != null:
		return _cloud
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 4
	noise.frequency = 0.045
	noise.seed = 7
	const N := 128
	var img := Image.create(N, N, false, Image.FORMAT_RGBA8)
	for y in range(N):
		for x in range(N):
			var d := Vector2(x - N * 0.5 + 0.5, y - N * 0.5 + 0.5).length() / (N * 0.5)
			var n := noise.get_noise_2d(x, y) * 0.5 + 0.5   # 0..1
			var edge := 1.0 - smoothstep(0.35 + 0.35 * n, 1.0, d)   # a ragged rim
			var body := clampf(0.45 + n * 0.9, 0.0, 1.0)   # billows inside
			var shade := 0.82 + 0.18 * n   # lighter crests, darker folds
			img.set_pixel(x, y, Color(shade, shade, shade, clampf(edge * body, 0.0, 1.0)))
	_cloud = ImageTexture.create_from_image(img)
	return _cloud

func _radial(colors: Array, offsets: Array) -> Texture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(offsets)
	g.colors = PackedColorArray(colors)
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.5, 0.0)
	t.width = 64
	t.height = 64
	return t

# Fire and sparks glow (additive, unshaded); smoke and dirt are lit by the sun.
func _billboard(texture: Texture2D, glow: bool, lit: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = texture
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL if lit else BaseMaterial3D.SHADING_MODE_UNSHADED
	if glow:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.disable_receive_shadows = true
	m.proximity_fade_enabled = true   # soft particles: a puff fades where it meets the ground or a wall
	m.proximity_fade_distance = 0.9 if lit else 0.5
	return m

func _quad(size: float, material: Material) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.material = material
	return q

func _particle_material(direction: Vector3, spread: float, v_min: float, v_max: float, gravity: Vector3, damping: float,
		colors: Array, offsets: Array, s_min: float, s_max: float, growth: Array) -> ParticleProcessMaterial:
	var p := ParticleProcessMaterial.new()
	p.direction = direction
	p.spread = spread
	p.initial_velocity_min = v_min
	p.initial_velocity_max = v_max
	p.gravity = gravity
	p.damping_min = damping * 0.7
	p.damping_max = damping
	p.scale_min = s_min
	p.scale_max = s_max
	p.angle_min = -35   # (the puffs are lit from above: they lean, they do not stand on their heads)
	p.angle_max = 35
	p.angular_velocity_min = -12
	p.angular_velocity_max = 12
	p.anim_offset_min = 0.0
	p.anim_offset_max = 1.0
	# Curling billows: the smoke and fire are pushed about by a noise field instead of drifting in straight lines.
	p.turbulence_enabled = true
	p.turbulence_noise_strength = 1.6
	p.turbulence_noise_scale = 2.4
	p.turbulence_noise_speed_random = 0.4
	p.turbulence_influence_min = 0.03
	p.turbulence_influence_max = 0.16
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array(offsets)
	ramp.colors = PackedColorArray(colors)
	var ramp_tex := GradientTexture1D.new()
	ramp_tex.gradient = ramp
	p.color_ramp = ramp_tex
	var curve := Curve.new()
	curve.max_value = 4.0
	for i in range(growth.size()):
		curve.add_point(Vector2(float(i) / (growth.size() - 1), growth[i]))
	var curve_tex := CurveTexture.new()
	curve_tex.curve = curve
	p.scale_curve = curve_tex
	return p

## Smoke goes with the wind: what hangs in the air, what rises from a fire, the trails (weather.gd tells it).
func set_wind(wind: Vector3) -> void:
	shots.air.set_wind(wind)
	_smoke.gravity = Vector3(wind.x * 0.55, 0.9, wind.z * 0.55)
	_puff.gravity = Vector3(wind.x * 0.5, 0.3, wind.z * 0.5)
	blasts.set_wind(wind)

func _burst(process: ParticleProcessMaterial, mesh: Mesh, at: Vector3, amount: int, lifetime: float, scale := 1.0, box := Vector3.ZERO) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.process_material = process
	p.draw_pass_1 = mesh
	p.amount = maxi(1, amount)
	p.lifetime = lifetime
	p.one_shot = true
	p.explosiveness = 0.92
	p.randomness = 0.4
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-20, -5, -20), Vector3(40, 40, 40))
	p.scale = Vector3.ONE * scale
	add_child(p)
	p.global_position = at
	p.emitting = true
	_live.append({"node": p, "age": 0.0, "life": lifetime + 0.2, "kind": "particles"})
	return p

func _light(at: Vector3, energy: float, reach: float, life: float) -> void:
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.62, 0.3)
	light.light_energy = energy
	light.omni_range = reach
	light.shadow_enabled = false
	add_child(light)
	light.global_position = at
	_live.append({"node": light, "age": 0.0, "life": life, "kind": "light", "energy": energy})

# ---------------------------------------------------------------- flipbooks

## Filmed-looking effects (assets/art/fx/*.png: sheets of 64 or 32 frames), drawn on camera-facing quads
## (shaders/fx_flipbook.gdshader; the simulated ones fx_blast.gdshader).
const BOOKS := {
	# Simulated (tools/fx/make_blast_films.py, shaders/fx_blast.gdshader). anchor: where the burst is, from the foot of the
	# frame; ease: the film runs fast at first (frame = share of its time ^ 1/ease); smoke: its own colour.
	"ground": {"file": "fx_sim_he_8x8", "grid": Vector2(8, 8), "frames": 64, "sim": true, "anchor": 0.2, "ease": 1.9, "ground": true, "smoke": Color(0.52, 0.47, 0.41)},
	"ground2": {"file": "fx_sim_he2_8x8", "grid": Vector2(8, 8), "frames": 64, "sim": true, "anchor": 0.2, "ease": 1.9, "ground": true, "smoke": Color(0.52, 0.47, 0.41)},
	"fuel": {"file": "fx_sim_fuel_8x8", "grid": Vector2(8, 8), "frames": 64, "sim": true, "anchor": 0.16, "ease": 1.9, "ground": true, "smoke": Color(0.26, 0.245, 0.23)},
	"air": {"file": "fx_sim_air_8x8", "grid": Vector2(8, 8), "frames": 64, "sim": true, "anchor": 0.5, "ease": 1.9, "ground": false, "smoke": Color(0.36, 0.35, 0.34)},
	"smoke": {"file": "fx_sim_column_8x8", "grid": Vector2(8, 8), "frames": 64, "sim": true, "anchor": 0.1, "ease": 1.25, "ground": true, "smoke": Color(0.3, 0.29, 0.28)},
	"dust": {"file": "fx_sim_dust_8x8", "grid": Vector2(8, 8), "frames": 64, "sim": true, "anchor": 0.2, "ease": 1.9, "ground": true, "smoke": Color(0.62, 0.53, 0.41)},
	"fireball": {"file": "fx_fireball_additive_8x8", "grid": Vector2(8, 8), "frames": 64, "add": true, "yaw": false},
	"puff": {"file": "fx_smoke_light_8x8", "grid": Vector2(8, 8), "frames": 64, "add": false, "yaw": true},
	"splash": {"file": "fx_water_splash_8x8", "grid": Vector2(8, 8), "frames": 64, "add": false, "yaw": true},
	"fire": {"file": "fx_fire_loop_8x4", "grid": Vector2(8, 4), "frames": 32, "add": true, "yaw": true},
}
## The same bursts as bodies in the world (tools/fx/make_blast_volumes.py, shaders/fx_volume.gdshader), for Low and above:
## [its simulation, how fast its time runs down (as `ease`), the colour of its soot, the colour of its earth]. span: how many
## widths of the film one width of the simulation is.
const VOLUMES := {
	"ground": ["he", 1.7, Color(0.24, 0.215, 0.19), Color(0.5, 0.415, 0.315)],
	"ground2": ["he2", 1.7, Color(0.24, 0.215, 0.19), Color(0.5, 0.415, 0.315)],
	"fuel": ["fuel", 1.9, Color(0.34, 0.325, 0.31), Color(0.55, 0.48, 0.4)],
	"air": ["air", 1.9, Color(0.3, 0.29, 0.28), Color(0.5, 0.46, 0.4)],
	"dust": ["dust", 1.9, Color(0.5, 0.45, 0.38), Color(0.68, 0.58, 0.45)],
	"smoke": ["column", 1.25, Color(0.26, 0.25, 0.24), Color(0.5, 0.46, 0.4)],
	# By munition: a tank's shell, a missile's warhead with its fuel, a heavy bomb, a hand grenade.
	"shell": ["shell", 1.9, Color(0.23, 0.21, 0.19), Color(0.49, 0.41, 0.32)],
	"missile": ["missile", 1.9, Color(0.215, 0.195, 0.175), Color(0.58, 0.5, 0.41)],
	"bomb": ["bomb", 1.9, Color(0.215, 0.195, 0.172), Color(0.47, 0.385, 0.285)],
	"grenade": ["grenade", 1.9, Color(0.5, 0.48, 0.45), Color(0.66, 0.6, 0.51)],
}
## The film that stands in for a body that has none of its own.
const FILM_OF := {"shell": "ground", "missile": "fuel", "bomb": "ground", "grenade": "dust"}
const VOLUME_FRAMES := 32
var _standing := 0        # bodies in the world now: a barrage beyond what the card can bear goes on in films
var _bodies := {}         # kind -> {mesh, material}
var _boxes := {}

## Bodies of smoke are marched through by the graphics card: too much for Minimum, and the OpenGL renderer has no packed 3D textures.
func volumes_on() -> bool:
	return books_on() and world_ref != null and str(world_ref.get("quality")) != "minimum" and RenderingServer.get_current_rendering_method() == "forward_plus"

func _body(kind: String) -> Mesh:
	if not _bodies.has(kind):
		var def: Array = VOLUMES[kind]
		if _boxes.is_empty():
			_boxes = JSON.parse_string(FileAccess.get_file_as_string("res://assets/art/fx/fx_vol_boxes.json"))
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/fx_volume.gdshader")
		m.render_priority = 1
		m.set_shader_parameter("body", load("res://assets/art/fx/fx_vol_%s.png" % def[0]))
		m.set_shader_parameter("ways", load("res://assets/art/fx/fx_way_%s.png" % def[0]))
		m.set_shader_parameter("noise", preload("res://scripts/nuclear_fx.gd").noise())
		var boxes := PackedVector4Array()
		var flat: Array = _boxes[def[0]]
		for i in range(VOLUME_FRAMES):
			boxes.append(Vector4(flat[i * 4], flat[i * 4 + 1], flat[i * 4 + 2], flat[i * 4 + 3]))
		if kind == "air":      # (a burst in the air: its middle is the point of burst)
			for i in range(VOLUME_FRAMES): boxes[i] = Vector4(boxes[i].x, boxes[i].y - 0.5, boxes[i].z - 0.5, boxes[i].w)
		m.set_shader_parameter("boxes", boxes)
		m.set_shader_parameter("grounded", kind != "air")
		m.set_shader_parameter("soot", def[2])
		m.set_shader_parameter("earth", def[3])
		m.set_shader_parameter("daylight", _daylight)
		m.set_shader_parameter("sun", _sun_way)
		var box := BoxMesh.new()
		box.size = Vector3.ONE
		box.custom_aabb = AABB(Vector3(-0.58, -0.64, -0.58), Vector3(1.16, 1.76, 1.16))
		box.material = m
		_bodies[kind] = {"mesh": box, "material": m}
	var level: String = str(world_ref.get("quality"))
	_bodies[kind].material.set_shader_parameter("steps", {"low": 10, "balanced": 16}.get(level, 28))
	_bodies[kind].material.set_shader_parameter("fine", level != "low")
	_bodies[kind].material.set_shader_parameter("quick", level in ["low", "balanced"])
	_bodies[kind].material.set_shader_parameter("shade_steps", {"low": 1, "balanced": 2}.get(level, 3))
	return _bodies[kind].mesh

func _burst_body(kind: String, at: Vector3, width: float, seconds: float, delay: float, aspect: float) -> void:
	var node := MeshInstance3D.new()
	node.mesh = _body(kind)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	node.visible = delay <= 0.0
	var wide := width * 1.2 * randf_range(0.93, 1.08)
	node.transform = Transform3D(Basis(Vector3.UP, randf() * TAU) * Basis.from_scale(Vector3(wide, wide * aspect * randf_range(0.92, 1.1), wide)), at)
	node.set_instance_shader_parameter("frame", 0.0)
	node.set_instance_shader_parameter("mirror", randf())
	add_child(node)
	_live.append({"node": node, "age": -delay, "life": seconds, "kind": "book", "frames": VOLUME_FRAMES, "loop": false, "ease": VOLUMES[kind][1]})
	if at.y > -300.0:      # (not those of the warm-up under the map)
		_live[-1].body = true
		_standing += 1

var _books := {}
var force_books := false   # tests switch the films on in a headless run

func books_on() -> bool:
	if force_books:
		return true   # (tests: the filmed effects in a headless run)
	# (at every graphics level: one picture costs a weak computer less than the forty particles it stands for)
	return world_ref != null and DisplayServer.get_name() != "headless"

## Loads every sheet now, so the first blast of a battle does not stall the game while its film is read.
func warm() -> void:
	if books_on():
		for kind in BOOKS:
			flipbook(kind, Vector3(0, -400, 0), 1.0, 1.0)
		if volumes_on():
			for kind in VOLUMES:
				_body(kind)
	if DisplayServer.get_name() != "headless" or force_books:
		blasts.warm()   # every explosion look drawn once, out of sight
		preload("res://scripts/first_sight.gd").learn(world_ref)   # and everything else that only turns up during play

func _book(kind: String) -> Dictionary:
	if _books.has(kind):
		return _books[kind]
	var def: Dictionary = BOOKS[kind]
	if def.get("sim", false):
		var sm := ShaderMaterial.new()
		sm.shader = preload("res://shaders/fx_blast.gdshader")
		sm.render_priority = 1   # over the crater and the scorched ground, which are see-through too
		sm.set_shader_parameter("sheet", load("res://assets/art/fx/%s.png" % def.file))
		sm.set_shader_parameter("grid", def.grid)
		sm.set_shader_parameter("anchor", def.anchor)
		sm.set_shader_parameter("grounded", def.ground)
		sm.set_shader_parameter("tint", def.smoke)
		sm.set_shader_parameter("daylight", _daylight)
		sm.set_shader_parameter("sun", _sun_way)
		var face := QuadMesh.new()
		face.size = Vector2.ONE
		face.material = sm
		# (the shader stands the quad up before the camera round its anchor)
		face.custom_aabb = AABB(Vector3(-1, -1, -1), Vector3(2, 2, 2))
		_books[kind] = {"mesh": face, "frames": def.frames, "ease": def.ease}
		return _books[kind]
	var shader := Shader.new()
	var code: String = FileAccess.get_file_as_string("res://shaders/fx_flipbook.gdshader")
	if def.add:
		code = code.replace("blend_mix", "blend_add").replace("glow = 1.3", "glow = 0.95")
	shader.code = code
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("sheet", load("res://assets/art/fx/%s.png" % def.file))
	m.set_shader_parameter("grid", def.grid)
	m.set_shader_parameter("yaw_only", def.yaw)
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	if def.yaw:
		# The quad stands on its anchor; in these films the ground runs an eighth of the way up the frame.
		q.center_offset = Vector3(0, 0.5 if kind == "fire" else 0.38, 0)
	q.material = m
	m.set_shader_parameter("daylight", _daylight)
	_books[kind] = {"mesh": q, "frames": def.frames, "ease": 1.0}
	return _books[kind]

## The light of the day on smoke and dust that is filmed, not lit: full at noon, dim at night and under a storm.
var _daylight := Vector3.ONE
var _tinted := {}         # [film, tint] -> its material
var _sun_way := Vector3(-0.6, 0.6, 0.5)
func _follow_sun() -> void:
	var sun = world_ref.get("sun") if world_ref != null else null
	if sun == null:
		return
	var way: Vector3 = (sun as Node3D).global_basis.z.normalized()
	if way.distance_squared_to(_sun_way) > 0.002:
		_sun_way = way
		shots.air.set_sun(way)
		for kind in _bodies:
			_bodies[kind].material.set_shader_parameter("sun", way)
		for kind in _books:
			if BOOKS[kind].get("sim", false):
				(_books[kind].mesh.material as ShaderMaterial).set_shader_parameter("sun", way)
	var k := clampf(float(sun.light_energy) / 1.85, 0.12, 1.1)
	var c: Color = Color.WHITE.lerp(sun.light_color, 0.5)
	var now := Vector3(c.r, c.g, c.b) * (0.12 + 0.88 * k) if k < 0.97 else Vector3.ONE
	if now.distance_to(_daylight) > 0.03:
		_daylight = now
		shots.air.set_daylight(now)
		for kind in _bodies:
			_bodies[kind].material.set_shader_parameter("daylight", now)
		for kind in _books:
			(_books[kind].mesh.material as ShaderMaterial).set_shader_parameter("daylight", now)

## A flame that stands where it is put, for a building that burns: the caller owns the node, building_wounds.gd runs it.
func standing_flame(size: float) -> MeshInstance3D:
	var book := _book("fire")
	var node := MeshInstance3D.new()
	node.mesh = book.mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.scale = Vector3(size, size * 1.15, 1.0)
	node.set_meta("size", size)
	node.set_instance_shader_parameter("mirror", 1.0 if randf() < 0.5 else 0.0)
	if world_ref != null and world_ref.get("wounds") != null:
		world_ref.wounds.flame(node, int(book.frames))
	return node

## What a hit throws out of a wall: a jet of pulverised masonry along the wall's own direction, a cloud of its dust that
## hangs and sinks, chips, and a wisp of smoke out of the hole. `r` is the radius of the hole.
func wall_burst(at: Vector3, normal: Vector3, r: float, dust: Color) -> void:
	var key := "%s:%s" % [str(normal.snappedf(0.34)), dust.to_html(false)]
	if not _jets.has(key):
		if _jets.size() > 40:
			_jets.clear()
		var d := Color(dust.r, dust.g, dust.b)
		var jet := _particle_material((normal + Vector3.UP * 0.15).normalized(), 30.0, 3.5, 9.5, Vector3(0, -1.6, 0), 5.0,
			[Color(d, 0.0), Color(d, 0.8), Color(d.lightened(0.12), 0.42), Color(d.lightened(0.2), 0.0)], [0.0, 0.05, 0.45, 1.0], 0.5, 1.3, [0.5, 1.6, 3.0])
		var chips := _particle_material((normal + Vector3.UP * 0.35).normalized(), 48.0, 4.0, 13.0, Vector3(0, -13.0, 0), 0.3,
			[Color(d.darkened(0.45), 1), Color(d.darkened(0.45), 1), Color(d.darkened(0.45), 0)], [0.0, 0.85, 1.0], 0.12, 0.42, [1.0, 1.0, 1.0])
		chips.turbulence_enabled = false
		_jets[key] = [jet, chips]
	var low: bool = preload("res://scripts/graphics_levels.gd").sparse(world_ref)
	var out := at + normal * 0.3
	_burst(_jets[key][0], _smoke_mesh, out, int((6.0 + 8.0 * r) * (0.5 if low else 1.0)), 2.6 + 0.6 * r, 0.45 + 0.4 * r)
	_burst(_jets[key][1], _dirt_mesh, out, int((8.0 + 14.0 * r) * (0.5 if low else 1.0)), 1.5, 1.0)
	if r > 0.9 and not low:
		_burst(_smoke, _smoke_mesh, out + Vector3.UP * r * 0.4, 5, 5.0, 0.5 + 0.25 * r)
var _jets := {}   # "direction:colour" -> [the jet's particles, the chips' particles]

## A heavy piece of masonry comes down: a puff at its foot (a few at a time; the rest land unseen in the dust).
var _thumps := 0.0
func thump(at: Vector3, size: float) -> void:
	if _thumps > 3.0:
		return
	_thumps += 1.0
	_burst(_puff, _smoke_mesh, at, 4, 1.4, 0.35 + 0.4 * size)

## A building coming down: walls of dust roll out from its foot and climb over it. k: how far it has fallen (0..1).
func collapse_dust(at: Vector3, reach: float, dust: Color, k: float) -> void:
	_burst(blasts._dust, blasts._dust_mesh, at + Vector3.UP * 0.6, int(10 + 5 * reach), 4.5, 0.55 + reach * 0.16)
	var key := "fall:%s" % dust.to_html(false)
	if not _jets.has(key):
		var d := Color(dust.r, dust.g, dust.b)
		_jets[key] = [_particle_material(Vector3.UP, 62.0, 1.2, 4.6, Vector3(0.25, 0.25, 0.1), 1.6,
			[Color(d, 0.0), Color(d, 0.9), Color(d.lightened(0.1), 0.6), Color(d.lightened(0.2), 0.0)], [0.0, 0.08, 0.5, 1.0], 0.8, 1.5, [0.6, 1.6, 2.8])]
	var low: bool = preload("res://scripts/graphics_levels.gd").sparse(world_ref)
	for i in range(3 if low else 6):
		var a := randf() * TAU
		_burst(_jets[key][0], _smoke_mesh, at + Vector3(cos(a), 0, sin(a)) * reach * randf_range(0.3, 1.0) + Vector3.UP * randf_range(0.2, 1.0 + 2.0 * (1.0 - k)), 5, 5.5, 0.4 + reach * 0.11)
	shake.emit(0.35, at)

## Plays a flipbook: `width` metres wide (and `aspect` times that tall), over `seconds` (looping for that long when `loop`),
## after `delay`. A tint on a simulated film (BOOKS: `sim`) colours its smoke; its alpha thins it.
func flipbook(kind: String, at: Vector3, width: float, seconds: float, delay := 0.0, tint := Color.WHITE, loop := false, aspect := 1.0) -> void:
	if kind == "ground" and randf() < 0.5:
		kind = "ground2"   # (the commonest burst was simulated twice)
	if VOLUMES.has(kind) and not loop and volumes_on() and _standing < int({"low": 3, "balanced": 7}.get(str(world_ref.get("quality")), 14)):
		_burst_body(kind, at, width, seconds, delay, aspect)
		return
	kind = FILM_OF.get(kind, kind)
	var book := _book(kind)
	var node := MeshInstance3D.new()
	node.mesh = book.mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.scale = Vector3(width, width * aspect, 1.0)
	node.visible = delay <= 0.0
	node.set_instance_shader_parameter("frame", 0.0)
	var sim: bool = BOOKS[kind].get("sim", false)
	node.set_instance_shader_parameter("mirror", randf() * 0.998 if sim else (1.0 if randf() < 0.5 else 0.0))
	if sim:
		node.scale *= Vector3(randf_range(0.92, 1.1), randf_range(0.92, 1.1), 1.0)
	add_child(node)
	node.global_position = at
	if tint != Color.WHITE:
		var key := [kind, tint]
		if not _tinted.has(key):
			var made: ShaderMaterial = node.mesh.material.duplicate()
			made.set_shader_parameter("tint", (BOOKS[kind].smoke as Color) * tint if sim else tint)
			_tinted[key] = made   # (kept: the looks use a handful)
		var tinted: ShaderMaterial = _tinted[key]
		tinted.set_shader_parameter("sun", _sun_way)
		tinted.set_shader_parameter("daylight", _daylight)
		node.material_override = tinted
	_live.append({"node": node, "age": -delay, "life": seconds, "kind": "book", "frames": book.frames, "loop": loop, "ease": 1.0 if loop else book.ease})

# ---------------------------------------------------------------- effects

## A gun fires, given only how big it is (`big`: a cannon). A unit's own gun goes through shots.volley with its row of
## Ordnance.GUNS.
func muzzle_flash(at: Vector3, big: bool, dir := Vector3.ZERO) -> void:
	if dir == Vector3.ZERO:
		dir = Vector3.UP
	var g: Dictionary = Ordnance.GUNS["tank" if big else "rifle"]
	shots.muzzle(g, at, dir)
	if big:
		cannon_blast(at, dir)
	if audio:
		audio.play("cannon" if big else "rifle", at, 0.0 if big else -3.0, 2.4 if big else 1.0)

## The report of gun `g` (a row of Ordnance.GUNS), and for a cannon the light and dust of its blast.
func gun_sound(g: Dictionary, at: Vector3, who := "") -> void:
	if audio:
		audio.play(str(g.sound), at, float(g.vol), clampf(1.2 + float(g.flash) * 0.24, 1.5, 2.8),
			1.0 + (absi(hash(who)) % 9 - 4) * 0.016 if who != "" else 1.0)   # (each kind of unit keeps a pitch of its own)

## What a cannon's shot does around it: its light, and the filmed dust its blast lifts off the ground.
func cannon_blast(at: Vector3, dir: Vector3, k := 1.0) -> void:
	_light(at, 5.0 * k, 14.0, 0.15)
	if not books_on() or world_ref == null:
		return
	var ahead := at + dir.normalized() * 1.6
	var ground: float = world_ref.height_at(ahead.x, ahead.z)
	if at.y - ground < 4.0 and ground > float(world_ref.map.seaLevel):
		flipbook("dust", Vector3(ahead.x, ground, ahead.z) + Vector3(dir.x, 0, dir.z).normalized() * 0.8, 5.2 * k, 2.2, 0.02, Color(1.0, 0.95, 0.86, 0.55), false, 0.55)

var _jet_mesh: QuadMesh
## The filmed flash of a gun, `size` metres long, out of `at` along `dir`.
func jet(at: Vector3, dir: Vector3, size: float, life: float) -> void:
	if not books_on():
		return
	if _jet_mesh == null:
		_jet_mesh = QuadMesh.new()
		_jet_mesh.size = Vector2.ONE
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/fx_jet.gdshader")
		m.set_shader_parameter("sheet", load("res://assets/art/fx/fx_muzzle_flash_4x4.png"))
		_jet_mesh.material = m
	var node := MeshInstance3D.new()
	node.mesh = _jet_mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.set_instance_shader_parameter("frame", 1.0)
	add_child(node)
	size *= randf_range(0.88, 1.12)
	node.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.98 else Vector3.RIGHT).scaled(Vector3.ONE * size), at)
	node.reset_physics_interpolation()
	_live.append({"node": node, "age": 0.0, "life": life, "kind": "jet"})

## One bullet, seen on its way.
func tracer(from: Vector3, to: Vector3, colour := Ordnance.RED_TRACER) -> void:
	var g: Dictionary = Ordnance.GUNS.rifle
	shots.air.round_to(from, to, maxf(from.distance_to(to) / float(g.speed), 0.02), colour, {"len": g.len, "width": g.width, "glow": 3.0})

## A laser beam: a thin bright line held for a moment, then gone.
func beam(from: Vector3, to: Vector3) -> void:
	if _beam_mesh == null:
		_beam_mesh = CylinderMesh.new()
		_beam_mesh.top_radius = 0.06
		_beam_mesh.bottom_radius = 0.06
		_beam_mesh.height = 1.0
		_beam_mesh.radial_segments = 6
		_beam_mesh.rings = 1
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(1.0, 0.35, 0.3)
		m.emission_enabled = true
		m.emission = Color(1.0, 0.3, 0.25)
		m.emission_energy_multiplier = 4.0
		_beam_mesh.material = m
	var ray := MeshInstance3D.new()
	ray.mesh = _beam_mesh
	ray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ray)
	var length := from.distance_to(to)
	ray.global_position = (from + to) * 0.5
	if length > 0.01:
		ray.look_at_from_position(ray.global_position, to, Vector3.UP if absf((to - from).normalized().y) < 0.99 else Vector3.RIGHT)
		ray.rotate_object_local(Vector3.RIGHT, PI * 0.5)   # the cylinder stands along Y
	ray.scale = Vector3(1, length, 1)
	_live.append({"node": ray, "age": 0.0, "life": 0.35, "kind": "beam"})
	_light(to, 3.0, 6.0, 0.3)

## A shell on a flat path; on_hit(position) runs when it lands. opts: gun (a key of Ordnance.GUNS), colour.
func shell(from: Vector3, to: Vector3, on_hit: Callable, opts := {}) -> void:
	var g: Dictionary = Ordnance.GUNS[str(opts.get("gun", "tank"))]
	var time := maxf(from.distance_to(to) / float(g.speed), 0.04)
	var gravity: float = shots.lift_for(from, to, time)
	shots.air.round_to(from, to, time, opts.get("colour", Ordnance.RED_TRACER), {"len": g.len, "width": g.width, "glow": 3.2, "gravity": gravity})
	if g.get("wake", false):
		shots.air.round_to(from, to, time, Color(0.8, 0.85, 0.9, 0.22), {"len": from.distance_to(to) * 0.7, "width": float(g.width) * 0.7, "glow": 0.7, "gravity": gravity})
	arrive(to, time, on_hit)

## Runs on_hit(at) in `time` seconds: a round already seen on its way (shots.volley) lands.
func arrive(at: Vector3, time: float, on_hit: Callable) -> void:
	_shells.append({"to": at, "t": 0.0, "time": time, "hit": on_hit})

## An explosion that looks like what made it: `look` is a row of blasts.LOOKS (a munition's profile names it,
## firepower.gd), `size` its fx. opts: on_ground, crater, dir (the way the round flew), radius (a strategic burst).
func blast(look: String, at: Vector3, size: float, opts := {}) -> void:
	blasts.play(look, at, size, opts)

## Explosion: size 1 is a tank shell hit, 3-4 a destroyed vehicle.
func explosion(at: Vector3, size: float, on_ground: bool, crater := true) -> void:
	var books := books_on()
	if books:
		# The filmed blast: a ground burst or an air burst (a splash on the sea), a dark column after it,
		# and an extra glow for the big ones. Width grows a little slower than the size.
		var w := 7.5 * pow(maxf(size, 0.2), 0.85)
		var dur := 3.6 + 0.4 * minf(size, 12.0)
		var sea := false
		if world_ref != null and not on_ground:
			var ground: float = world_ref.height_at(at.x, at.z)
			sea = ground < float(world_ref.map.seaLevel) - 0.5 and at.y < float(world_ref.map.seaLevel) + 4.0
		if on_ground:
			# What is destroyed goes up in its own fuel; a lone shell throws earth.
			flipbook("fuel" if size >= 1.4 else "ground", at, w, dur)
		elif sea:
			flipbook("splash", Vector3(at.x, float(world_ref.map.seaLevel), at.z), w * 0.75, dur * 0.55)
			flipbook("air", at, w * 0.6, dur)
		else:
			flipbook("air", at + Vector3.UP * w * 0.1, w, dur)
		if size >= 1.5:
			flipbook("smoke", at, w * 0.9, dur * 1.9, 0.9)
		if size >= 4.0:
			for i in range(2):   # what else was in it goes up a moment later
				var a := randf() * TAU
				flipbook("fuel", at + Vector3(cos(a), 0.0, sin(a)) * w * 0.2, w * 0.6, dur * 0.9, 0.12 + 0.22 * i)
	else:
		_burst(_fire, _fire_mesh, at + Vector3.UP * 0.4 * size, int(14 * size), 0.9, size * 0.8)
		_burst(_smoke, _smoke_mesh, at + Vector3.UP * 0.6 * size, int(10 * size), 5.0 + size, size * 0.9)
	_burst(_sparks, _spark_mesh, at + Vector3.UP * 0.3, int(18 * size), 1.3, 1.0)
	if on_ground:
		if not books:
			_burst(_dirt, _dirt_mesh, at, int(10 * size), 1.4, size * 0.6)
		# Clods of earth thrown out of the crater fall back and bounce.
		debris.scatter(at, int(5 + 4 * size), 6.0 + 3.0 * size, 0.28 + 0.1 * minf(size, 3.0), Color(0.27, 0.22, 0.16))
		if size >= 0.9:
			var shock := MeshInstance3D.new()
			shock.mesh = _shock_mesh
			shock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(shock)
			shock.global_position = at + Vector3.UP * 0.25
			shock.scale = Vector3.ONE * 0.5
			_live.append({"node": shock, "age": 0.0, "life": 0.28 + 0.06 * size, "kind": "shock", "reach": 5.0 + 4.5 * size})
		var mark := Decal.new()
		mark.texture_albedo = _scorch
		mark.size = Vector3(size * 3.4, 4.0, size * 3.4)
		mark.rotation.y = randf() * TAU
		add_child(mark)
		mark.global_position = at
		_live.append({"node": mark, "age": 0.0, "life": 45.0, "kind": "scorch"})
		if crater and world_ref != null and world_ref.get("battle_scars") != null:
			world_ref.battle_scars.add_crater(at, size)
	_light(at + Vector3.UP * size, 5.0 * size, 8.0 + 4.5 * size, 0.35 + 0.1 * size)
	if audio:
		audio.play("explosion", at, -4.0 + 3.0 * minf(size, 3.0), 1.6 + size)
	shake.emit(0.25 * size, at)

## Bullet striking the ground or a soldier: a small puff of dust.
func impact(at: Vector3) -> void:
	if audio:
		audio.play("impact", at, -12.0, 0.5)
	if books_on():
		flipbook("dust", at, 2.2, 1.3)
	else:
		_burst(_puff, _smoke_mesh, at, 3, 0.8, 0.35)

## Projectiles that are seen to fly: `kind` is "missile" (follows `track` if given), "rocket", "bomb", "shell_arc" (a shell
## on a high arc), "torpedo" or "fpv"; opts.flight names its row of Ordnance.FLIGHTS when it is a kind of its own (a
## surface-to-air missile, a mortar bomb): how it flies, what it looks like and what it leaves behind. on_hit(position)
## runs where it lands; `delay` staggers salvos. opts: ahead (the way its tube points), flares (its target throws decoys).
var _projectiles: Array[Dictionary] = []
var _beam_mesh: CylinderMesh
var _glows := 0          # motors that light the ground (a salvo lights only a few)
const MOST_GLOWS := 6
var launched := {}   # projectile kind -> how many were fired (checked by tests)

func projectile(kind: String, from: Vector3, to: Vector3, on_hit: Callable, delay := 0.0, track = null, retarget: Callable = Callable(), opts := {}) -> void:
	var f: Dictionary = Ordnance.flight(kind, opts)
	var dist := from.distance_to(to)
	var time := sqrt(2.0 * maxf(from.y - to.y, 1.0) / 9.8) if f.path == "fall" else maxf(dist / float(f.speed), 0.15)
	var node := Node3D.new() if f.body != "fpv" else _fpv_drone_node()
	if f.body != "fpv":
		var body := MeshInstance3D.new()
		body.mesh = Ordnance.body(f.body)
		body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(body)
		if float(f.burn) > 0.0:
			var plume := Ordnance.plume(f.plume)
			plume.position.z = Ordnance.body_length(f.body) * 0.5
			plume.visible = false
			node.add_child(plume)
	node.visible = delay <= 0.0
	add_child(node)
	launched[kind] = int(launched.get(kind, 0)) + 1
	var track_node: Node3D = null
	var track_unit = null
	if typeof(track) == TYPE_DICTIONARY:
		track_unit = track
		track_node = track.get("node")
	elif track is Node3D:
		track_node = track
	var ahead: Vector3 = opts.get("ahead", to - from)
	ahead.y = 0.0
	ahead = ahead.normalized() if ahead.length() > 0.01 else Vector3.FORWARD
	if f.path == "bend":
		ahead = (ahead * cos(float(f.up)) + Vector3.UP * sin(float(f.up))).normalized()
	var p := {"kind": kind, "f": f, "node": node, "from": from, "to": to, "t": -delay, "time": time, "dist": dist, "speed": f.speed, "hit": on_hit,
		"track": track_node, "track_unit": track_unit, "retarget": retarget, "ahead": ahead, "flares": opts.get("flares"), "lift": 0.0}
	if opts.has("by"): p.by = opts.by   # an artillery rocket, which an Iron Dome may shoot down (interceptors.gd)
	if f.path in ["arc", "top"] and from.y < to.y + 25.0:
		p.lift = maxf(0.0, shots.clearance(from, to) - (float(f.arc) * dist * 0.8))
	node.global_position = from
	_face(node, Ordnance.place(f, p, 0.02) - from)
	node.reset_physics_interpolation()
	_projectiles.append(p)
	if delay <= 0.0:
		_launch(p)

## A projectile leaves: its sound, the gas and dust behind it.
func _launch(p: Dictionary) -> void:
	var f: Dictionary = p.f
	p.gone = true
	if audio and str(f.get("sound", "")) != "":
		audio.play(str(f.sound), p.from, -7.0 if f.sound != "artillery_fire" else -4.0, 1.8 if f.body == "fpv" else 1.4)
	if f.has("blast"):
		shots.backblast(p.from, Ordnance.place(f, p, 0.03) - Vector3(p.from), f.blast)

func _face(node: Node3D, way: Vector3) -> void:
	if way.length() > 0.001:
		node.look_at(node.global_position + way.normalized(), Vector3.UP if absf(way.normalized().y) < 0.98 else Vector3.RIGHT)

func _fpv_drone_node() -> Node3D:
	var root := Node3D.new()
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color("24282c")
	dark.roughness = 0.6
	var warhead_mat := StandardMaterial3D.new()
	warhead_mat.albedo_color = Color("4a543c")
	var rotor_mat := StandardMaterial3D.new()
	rotor_mat.albedo_color = Color("8c949c")
	rotor_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rotor_mat.albedo_color.a = 0.72
	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.32, 0.14, 0.44)
	body.mesh = bm
	body.material_override = dark
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(body)
	var charge := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.06
	cm.bottom_radius = 0.08
	cm.height = 0.36
	charge.mesh = cm
	charge.material_override = warhead_mat
	charge.rotation.x = PI * 0.5
	charge.position = Vector3(0, -0.10, -0.08)
	charge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(charge)
	var rotor_holder := Node3D.new()
	rotor_holder.name = "Rotors"
	root.add_child(rotor_holder)
	for sx in [-0.30, 0.30]:
		for sz in [-0.30, 0.30]:
			var arm := MeshInstance3D.new()
			var am := BoxMesh.new()
			am.size = Vector3(0.06, 0.04, 0.42)
			arm.mesh = am
			arm.material_override = dark
			arm.position = Vector3(sx * 0.5, 0.02, sz * 0.5)
			arm.rotation.y = atan2(sx, sz)
			arm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(arm)
			var disc := MeshInstance3D.new()
			var dm := CylinderMesh.new()
			dm.top_radius = 0.22
			dm.bottom_radius = 0.22
			dm.height = 0.015
			disc.mesh = dm
			disc.material_override = rotor_mat
			disc.position = Vector3(sx, 0.08, sz)
			disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			rotor_holder.add_child(disc)
	return root

func clear_projectiles() -> void:
	nuclear.clear()
	for projectile in _projectiles:
		projectile.node.queue_free()
	_projectiles.clear()
	_shells.clear()
	_glows = 0
	shots.air.clear()

func _move_projectiles(delta: float) -> void:
	for i in range(_projectiles.size() - 1, -1, -1):
		var p: Dictionary = _projectiles[i]
		p.t += delta
		if p.t < 0.0:
			continue
		var node: Node3D = p.node
		var f: Dictionary = p.f
		if not p.get("gone", false):
			node.visible = true
			_launch(p)
		var tu = p.get("track_unit")
		var track_alive: bool = p.track != null and is_instance_valid(p.track) and (tu == null or not tu.get("dead", false))
		if track_alive:
			p.to = p.track.global_position  # guided: the missile follows its target
		elif p.get("retarget", Callable()).is_valid():
			p.track = null
			p.track_unit = null
			var next_target = p.retarget.call(p.to)
			p.retarget = Callable()
			var next_node: Node3D = null
			if typeof(next_target) == TYPE_DICTIONARY:
				p.track_unit = next_target
				next_node = next_target.get("node")
			elif next_target is Node3D:
				next_node = next_target
			if next_node != null and is_instance_valid(next_node):
				p.track = next_node
				p.from = node.global_position
				p.to = next_node.global_position
				var new_dist: float = (p.from as Vector3).distance_to(p.to as Vector3)
				var spd: float = maxf(float(p.get("speed", 22.0)), 1.0)
				p.t = 0.0
				p.time = maxf(new_dist / spd, 0.15)
				p.dist = new_dist
				p.lift = 0.0
		var u: float = minf(p.t / p.time, 1.0)
		var k: float = Ordnance.progress(f, u)
		var was: Vector3 = node.global_position
		var pos: Vector3 = Ordnance.place(f, p, k)
		var ahead: Vector3 = pos - was
		node.global_position = pos
		_face(node, ahead)
		var burns: bool = float(f.burn) > 0.0 and u >= float(f.get("light", 0.0)) and u <= float(f.burn)
		_motor(p, burns)
		var tail: float = 0.0 if f.body == "fpv" else Ordnance.body_length(f.body) * 0.5
		if (burns or float(f.burn) <= 0.0) and not (f.trail as Array).is_empty() and ahead.length() > 0.001:
			var back := ahead.normalized() * tail
			shots.trail(f.trail, was - back, pos - back, delta, p, clampf((float(f.burn) - u) / 0.12, 0.0, 1.0) if burns and float(f.burn) < 1.0 else 1.0)
		if f.has("wake") and world_ref != null:
			shots.foam(pos - ahead.normalized() * tail, ahead.normalized(), f.wake)
		if f.get("glow", false) and ahead.length() > 0.001:
			# The tracer burning in the base of the shell.
			shots.air.streak(was, ahead / delta, Color(1.0, 0.55, 0.22), {"life": delta * 2.0, "flight": delta, "len": 3.0, "width": 0.09, "glow": 2.0})
		if p.flares != null and u > 0.45 and track_alive:
			var decoy: Dictionary = p.flares
			p.flares = null
			if float(decoy.get("flared_at", -100.0)) < shots.air.clock - 2.5 and int(decoy.get("flares", 1)) > 0:
				if decoy.has("flares"): decoy.flares = int(decoy.flares) - 1
				decoy["flared_at"] = shots.air.clock
				shots.flares(p.to, Basis(Vector3.UP, float(decoy.get("heading", 0.0))) * Vector3.BACK * float(decoy.get("speed", 10.0)))
		if f.get("whistle", false) and not p.get("whistled", false) and p.time - p.t < 0.7:
			p.whistled = true
			if audio:
				audio.play("incoming", p.to, -9.0, 1.0)
		if u >= 1.0:
			_motor(p, false)
			node.queue_free()
			_projectiles.remove_at(i)
			var t_hit: int = world_ref.clock() if world_ref != null else 0
			p.hit.call(p.to)
			if world_ref != null: world_ref.spent("    a round going off", t_hit)

## A round destroyed on its way never arrives.
func shoot_down(p: Dictionary) -> void:
	for i in range(_projectiles.size()):
		if is_same(_projectiles[i], p):
			_motor(p, false)
			p.node.queue_free()
			_projectiles.remove_at(i)
			return

## The motor lights or burns out: its flame, and its light while there are few of them.
func _motor(p: Dictionary, burns: bool) -> void:
	if p.get("burning", false) == burns:
		return
	p.burning = burns
	var node: Node3D = p.node
	var plume := node.get_node_or_null("Plume") as Node3D
	if plume == null:
		return
	plume.visible = burns
	if burns and _glows < MOST_GLOWS:
		_glows += 1
		var glow := OmniLight3D.new()
		glow.light_color = Color(1.0, 0.65, 0.3)
		glow.light_energy = 2.4
		glow.omni_range = 4.0 + 2.0 * float(p.f.plume)
		glow.position = plume.position
		node.add_child(glow)
		p.glow = glow
	elif not burns and p.has("glow"):
		_glows -= 1
		p.glow.queue_free()
		p.erase("glow")

## Exhaust behind a missile in flight: a bright spark and a puff of smoke.
func trail(at: Vector3) -> void:
	_burst(_smoke, _smoke_mesh, at, 2, 2.6, 0.5)
	_burst(_fire, _fire_mesh, at, 1, 0.22, 0.3)

## Nuclear blast (nuclear_fx.gd): the flash, the rolling cloud, the blast front along the ground. `air`: burst high up.
func mushroom(at: Vector3, size: float, air := false, reach := 0.0) -> void:
	nuclear.burst(at, size, air, reach)

## An EMP: a pale blue pulse and a crackle of sparks, no fireball.
func emp_flash(at: Vector3, size: float) -> void:
	var light := OmniLight3D.new()
	light.light_color = Color(0.55, 0.75, 1.0)
	light.light_energy = 14.0
	light.omni_range = size * 2.0
	add_child(light)
	light.global_position = at + Vector3.UP * 4.0
	_live.append({"node": light, "age": 0.0, "life": 0.8, "kind": "light", "energy": 14.0})
	_burst(_sparks, _spark_mesh, at + Vector3.UP * 2.0, 90, 1.6, 1.4, Vector3(size, 2.0, size) * 0.5)

## A wreck that keeps burning and smoking for a while.
## `on`: what burns; its fire goes with it when it is pushed aside.
func burn(at: Vector3, seconds: float, on: Node3D = null) -> void:
	if books_on():
		flipbook("fire", at, 2.8, seconds, 0.0, Color.WHITE, true)   # the flames of a wreck, looping while it burns
		if on != null:
			_live[-1].on = on
			_live[-1].off = at - on.position
	for i in range(int(seconds / 3.0)):
		_live.append({"node": null, "age": -i * 3.0, "life": 0.0, "kind": "burn", "at": at, "fired": false, "on": on})

# ---------------------------------------------------------------- update

func _physics_process(delta: float) -> void:
	var clock: int = world_ref.clock() if world_ref != null else 0
	var t := clock
	shots.air.advance(delta)
	shots.air.thin = 0.5 if preload("res://scripts/graphics_levels.gd").sparse(world_ref) else 1.0
	if world_ref != null: t = world_ref.lap("  trails", t)
	_move_projectiles(delta)
	if world_ref != null: t = world_ref.lap("  projectiles", t)
	_follow_sun()
	_thumps = maxf(0.0, _thumps - delta * 6.0)
	blasts.step(delta)
	if world_ref != null: t = world_ref.lap("  blasts", t)
	for i in range(_shells.size() - 1, -1, -1):
		var s: Dictionary = _shells[i]
		s.t += delta
		if s.t >= s.time:
			_shells.remove_at(i)
			s.hit.call(s.to)
	if world_ref != null: t = world_ref.lap("  shells landing", t)
	for i in range(_live.size() - 1, -1, -1):
		var e: Dictionary = _live[i]
		e.age += delta
		match e.kind:
			"flash":
				e.node.scale *= 0.8
			"jet":
				e.node.set_instance_shader_parameter("frame", 1.0 + minf(e.age / e.life, 1.0) * 13.0)
			"light":
				e.node.light_energy = e.energy * pow(maxf(0.0, 1.0 - e.age / e.life), 2.0)
			"book":
				if e.age < 0.0:
					continue
				e.node.visible = true
				if e.has("on") and is_instance_valid(e.on): e.node.global_position = e.on.position + e.off
				var progress: float = fposmod(e.age / maxf(e.life, 0.01), 1.0) if e.loop else minf(e.age / maxf(e.life, 0.01), 1.0)
				if e.loop:
					progress = fposmod(e.age * 24.0 / float(e.frames), 1.0)   # the loop runs at its own 24 frames a second
				if e.ease != 1.0:
					progress = pow(progress, 1.0 / float(e.ease))
				e.node.set_instance_shader_parameter("frame", progress * float(e.frames - 1))
			"shock":
				var k: float = minf(e.age / e.life, 1.0)
				var ease := 1.0 - (1.0 - k) * (1.0 - k)
				e.node.scale = Vector3.ONE * lerpf(0.5, e.reach * 2.0, ease)
				e.node.transparency = 0.72 + 0.28 * k   # a breath of dust, not a drawn circle
			"scorch":
				e.node.modulate.a = clampf((e.life - e.age) / 8.0, 0.0, 1.0)
			"burn":
				if e.age >= 0.0 and not e.fired:
					e.fired = true
					if is_instance_valid(e.on): e.at = e.on.position
					_burst(_smoke, _smoke_mesh, e.at + Vector3.UP * 1.2, 8, 5.5, 1.1)
					if not books_on():
						_burst(_fire, _fire_mesh, e.at + Vector3.UP * 0.8, 5, 1.2, 0.5)
				if e.fired:
					_live.remove_at(i)
				continue
		if e.age >= e.life:
			if e.node:
				e.node.queue_free()
			if e.has("body"):
				_standing -= 1
			_live.remove_at(i)
	if world_ref != null:
		world_ref.spent("effects", clock)

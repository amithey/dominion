extends Node3D
## What a nuclear weapon looks like, from the hatch to the ash (effects.mushroom and nuclear_ops.gd call it):
##
##   burst()    the flash, the fireball that rises and rolls into a cap (shaders/nuclear_cloud.gdshader, a marched
##              volume), the stem, the dust driven outward along the ground, the vapour ring, the burnt ground, the
##              sound that arrives late. A burst in the air draws up little earth: a pale cloud, no surge, no crater.
##   launch()   a missile leaving its silo: fire and a rolling bank of smoke round the hatch.
##   model()    the missile itself, by kind.
##   ash()      the grey snow of fallout over a poisoned area.
##
## The blast front is drawn at the same place the damage has reached (front_at), so buildings fall as it passes them.

const CLOUD := preload("res://shaders/nuclear_cloud.gdshader")
const FRONT := preload("res://shaders/nuclear_front.gdshader")
const BOX := Vector3(3.4, 2.75, 3.4)     # the volume's box, in cloud sizes (the shader's lo and hi)
const RIM := 72                          # points round the blast front
const MIN_SIZE := 15.0
const MAX_SIZE := 72.0
const LIFE := 80.0                       # seconds a strategic cloud stands
const MAX_CLOUDS := 4                    # more bursts at once: the oldest makes room

static var _noise: ImageTexture3D

static var _patches: NoiseTexture2D

var fx: Node
var clouds: Array[Dictionary] = []
var fronts: Array[Dictionary] = []
var _trails := {}                        # missile id -> {node, was, now, frame, quiet}
var _late: Array[Dictionary] = []        # {t, call}
var _flash: ColorRect
var _flash_k := 0.0
var _plume: ParticleProcessMaterial
var _bank: ParticleProcessMaterial
var _ash: ParticleProcessMaterial
var _bank_mesh: QuadMesh
var _ash_mesh: QuadMesh

func setup(effects: Node) -> void:
	fx = effects

static func noise() -> ImageTexture3D:
	if _noise == null:
		var sheet: Image = load("res://fx/billows.png").get_image()
		if sheet.is_compressed():
			sheet.decompress()
		sheet.convert(Image.FORMAT_L8)
		var slices: Array[Image] = []
		for z in range(64):
			slices.append(sheet.get_region(Rect2i(Vector2i(z % 8, floori(z / 8.0)) * 64, Vector2i(64, 64))))
		_noise = ImageTexture3D.new()
		_noise.create(Image.FORMAT_L8, 64, 64, 64, false, slices)
	return _noise

func _world() -> Node:
	return fx.world_ref if fx != null else null

func _ground(x: float, z: float) -> float:
	var w := _world()
	return 0.0 if w == null else maxf(w.height_at(x, z), float(w.map.seaLevel))

func _low() -> bool:
	var w := _world()
	return preload("res://scripts/graphics_levels.gd").sparse(w)

## How far the blast has travelled `t` seconds after a burst of `radius`: fast at first, slowing as it spreads.
static func front_at(radius: float, t: float) -> float:
	return radius * pow(clampf(t / front_time(radius), 0.0, 1.0), 0.72)

static func front_time(radius: float) -> float:
	return 0.5 + radius / 26.0

# ---------------------------------------------------------------- the burst

## `air`: burst high over the ground. `reach`: how far the blast front goes (the damage radius).
func burst(at: Vector3, radius: float, air := false, reach := 0.0) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var size := clampf(radius, MIN_SIZE, MAX_SIZE)
	reach = radius if reach <= 0.0 else reach
	at.y = _ground(at.x, at.z)
	while clouds.size() >= MAX_CLOUDS:
		_drop(clouds.pop_front())
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = BOX
	mi.mesh = box
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = size
	var mat := ShaderMaterial.new()
	mat.shader = CLOUD
	mat.render_priority = 20
	mat.set_shader_parameter("noise", noise())
	mat.set_shader_parameter("centre", at)
	mat.set_shader_parameter("size", size)
	mat.set_shader_parameter("steps", 22 if _low() else 44)
	mat.set_shader_parameter("shade_steps", 1 if _low() else 3)
	if air:
		mat.set_shader_parameter("smoke", Color(0.78, 0.74, 0.70))
	mi.material_override = mat
	add_child(mi)
	mi.global_position = at + Vector3.UP * (BOX.y * 0.5 - 0.05) * size
	mi.scale = Vector3.ONE * size
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.8, 0.55)
	glow.omni_range = size * 7.0
	glow.omni_attenuation = 0.7
	glow.shadow_enabled = false
	add_child(glow)
	glow.global_position = at + Vector3.UP * size * 0.8
	var c := {"node": mi, "mat": mat, "light": glow, "at": at, "size": size, "air": air, "t": 0.0,
		"life": LIFE * clampf(sqrt(size / 40.0), 0.6, 1.2)}
	clouds.append(c)
	_shape(c)
	_front(at, reach, size, air)
	_flash_from(at, size)
	_sound(at, size)
	if not air:
		_scorch(at, radius)
	# The earth of a ground burst thrown up through the fireball.
	if fx != null and not air:
		fx._burst(fx._dirt, fx._dirt_mesh, at, 70, 2.6, size * 0.22)
		fx.debris.scatter(at + Vector3.UP, 34, 16.0, 0.7, Color(0.27, 0.22, 0.16))
	_late.append({"t": front_time(reach) + 0.6, "call": _afterburn.bind(at, radius, air)})

## Fires left standing over the area the flash has burnt.
func _afterburn(at: Vector3, radius: float, air: bool) -> void:
	if fx == null:
		return
	for i in range(clampi(int(radius / 5.0), 3, 14)):
		var a := randf() * TAU
		var d := radius * sqrt(randf_range(0.05, 1.1 if air else 0.9))
		var p := at + Vector3(cos(a), 0, sin(a)) * d
		var w := _world()
		if w != null and w.height_at(p.x, p.z) < float(w.map.seaLevel) + 0.3:
			continue
		p.y = _ground(p.x, p.z)
		fx.burn(p, randf_range(14.0, 40.0))

func _scorch(at: Vector3, radius: float) -> void:
	if fx == null:
		return
	var mark := Decal.new()
	mark.texture_albedo = fx._scorch
	mark.size = Vector3(radius * 2.4, 14.0, radius * 2.4)
	mark.rotation.y = randf() * TAU
	fx.add_child(mark)
	mark.global_position = at
	fx._live.append({"node": mark, "age": 0.0, "life": 300.0, "kind": "scorch"})

## The bang comes after the flash, later the farther you stand; the ground shakes when it does.
func _sound(at: Vector3, size: float) -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var away := 60.0 if cam == null else cam.global_position.distance_to(at)
	var wait := clampf(away / 170.0, 0.12, 2.6)
	_late.append({"t": wait, "call": func():
		if fx.audio:
			fx.audio.play("nuke_blast", at, 2.0, 3.0 + size * 0.06)
		fx.shake.emit(minf(1.4 + size * 0.035, 4.0), at)})
	_late.append({"t": wait + 1.7, "call": func():
		if fx.audio:
			fx.audio.play("explosion", at, -7.0, 5.0)})

func _shape(c: Dictionary) -> void:
	var t: float = c.t
	var pace := sqrt(40.0 / float(c.size))     # a small cloud is quicker about it
	var s := t * pace
	var mat: ShaderMaterial = c.mat
	var up := 1.0 - exp(-s / 5.5)
	var grow := 1.0 - exp(-s / 0.35)
	var base := 0.55 if c.air else 0.16
	var k := t / float(c.life)
	var rise := base + (1.72 - base) * up + 0.12 * k
	var cap := 0.46 * grow + 0.4 * (1.0 - exp(-s / 9.0)) + 0.14 * k
	mat.set_shader_parameter("rise", rise)
	mat.set_shader_parameter("cap", cap)
	# A burst in the air trails only a thin stem, and that late.
	mat.set_shader_parameter("stem", smoothstep(2.0, 7.0, s) * 0.62 if c.air else 0.35 + 0.65 * smoothstep(0.4, 4.0, s))
	mat.set_shader_parameter("surge", 0.2 + (0.85 if not c.air else 0.5) * (1.0 - exp(-s / 3.0)))
	mat.set_shader_parameter("surge_k", (0.25 if c.air else 1.0) * smoothstep(0.1, 1.6, s) * (1.0 - smoothstep(0.35, 0.75, k)))
	mat.set_shader_parameter("roll", 1.75 * (1.0 - exp(-s / 9.0)) + minf(s * 0.008, 0.3))
	mat.set_shader_parameter("heat", exp(-s / 8.0) * (1.0 if s < 0.4 else lerpf(1.0, 0.86, minf(s - 0.4, 1.0))))
	mat.set_shader_parameter("torn", smoothstep(0.4, 1.0, k))
	mat.set_shader_parameter("thick", 1.0 - smoothstep(0.55, 1.0, k))
	var w := _world()
	if w != null and w.get("wmd") != null and w.wmd != null:
		mat.set_shader_parameter("lean", w.wmd.wind.normalized() * 0.45 * smoothstep(0.1, 1.0, k))
	if w != null and w.get("sun") is DirectionalLight3D:
		var sun: DirectionalLight3D = w.sun
		var day := clampf(sun.light_energy / 1.2, 0.03, 1.15)
		mat.set_shader_parameter("sun_dir", sun.global_basis.z.normalized())
		mat.set_shader_parameter("sun_col", Vector3(sun.light_color.r, sun.light_color.g, sun.light_color.b) * day)
		mat.set_shader_parameter("sky_col", Vector3(0.40, 0.47, 0.56) * clampf(day, 0.1, 1.0))
	var light: OmniLight3D = c.light
	light.light_energy = 26.0 * exp(-s / 1.6) + 5.0 * exp(-s / 6.0)
	light.light_color = Color(1.0, 0.95, 0.88).lerp(Color(1.0, 0.45, 0.15), clampf(s / 5.0, 0.0, 1.0))
	light.position.y = float(c.at.y) + rise * float(c.size)
	light.visible = light.light_energy > 0.05

func _drop(c: Dictionary) -> void:
	for part in [c.node, c.light]:
		if is_instance_valid(part):
			part.queue_free()

# ---------------------------------------------------------------- the blast front

func _front(at: Vector3, reach: float, size: float, air: bool) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = ArrayMesh.new()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = FRONT
	mat.set_shader_parameter("noise", noise())
	mi.material_override = mat
	add_child(mi)
	mi.global_position = Vector3(at.x, 0.0, at.z)
	mi.custom_aabb = AABB(Vector3(-reach * 1.4, -50, -reach * 1.4), Vector3(reach * 2.8, 300, reach * 2.8))
	# The vapour ring: the air behind the front cools and clouds for a moment.
	var dome := MeshInstance3D.new()
	dome.mesh = fx.blasts._dome_mesh
	dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dome.set_instance_shader_parameter("strength", 0.55)
	dome.set_instance_shader_parameter("tint", Color(0.95, 0.97, 1.0))
	add_child(dome)
	dome.global_position = at + Vector3.UP * (size * 0.35 if air else 0.0)
	fronts.append({"node": mi, "mat": mat, "dome": dome, "at": at, "reach": reach, "size": size, "air": air, "t": 0.0, "span": front_time(reach)})
	_ring(fronts[-1])

func _ring(f: Dictionary) -> void:
	var r := front_at(f.reach, f.t)
	var k: float = clampf(float(f.t) / float(f.span), 0.0, 1.0)
	var out: float = maxf(0.0, float(f.t) - float(f.span))
	r += out * 3.0
	var tall: float = clampf(float(f.size) * 0.2, 3.0, 13.0) * (0.45 + 0.55 * sin(PI * clampf(k * 0.8 + 0.15, 0.0, 1.0))) + out * 1.0
	var deep: float = tall * 2.6 + r * 0.16
	var fade := (1.0 - smoothstep(0.0, 2.6, out)) * (0.85 if f.air else 1.0)
	f.mat.set_shader_parameter("fade", fade)
	f.mat.set_shader_parameter("glow", maxf(0.0, 0.9 - k * 2.2))
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var index := PackedInt32Array()
	var at: Vector3 = f.at
	for i in range(RIM + 1):
		var a := TAU * i / RIM
		var way := Vector3(cos(a), 0, sin(a))
		for j in range(4):
			var q: float = maxf(0.0, r - [0.0, tall * 0.35, tall * 1.1, deep][j])
			var p := way * q
			p.y = _ground(at.x + p.x, at.z + p.z) + [0.1, tall, tall * 0.8, 0.3][j]
			verts.append(p)
			uvs.append(Vector2(float(i) / RIM, [0.0, 0.33, 0.55, 1.0][j]))
	for i in range(RIM):
		for j in range(3):
			var n := i * 4 + j
			index.append_array([n, n + 1, n + 5, n, n + 5, n + 4])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh: ArrayMesh = f.node.mesh
	mesh.clear_surfaces()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if is_instance_valid(f.dome):
		f.dome.scale = Vector3.ONE * maxf(0.5, r * 1.05)
		f.dome.set_instance_shader_parameter("age", minf(k * 1.25, 1.0))
		f.dome.visible = k < 0.8

# ---------------------------------------------------------------- the flash

## White over the whole picture: full when the burst is in view, half when it is behind you.
func _flash_from(at: Vector3, size: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	if _flash == null:
		var layer := CanvasLayer.new()
		layer.layer = 0   # over the field, under the interface
		add_child(layer)
		_flash = ColorRect.new()
		_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
		_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(_flash)
	var seen := cam.is_position_in_frustum(at + Vector3.UP * size * 0.4)
	_flash_k = maxf(_flash_k, clampf(size * 9.0 / maxf(cam.global_position.distance_to(at), 1.0), 0.0, 1.0) * (0.9 if seen else 0.4))

func _process(delta: float) -> void:
	step(delta)

## One step of everything here (the film tools call it with their own time).
func step(delta: float) -> void:
	for i in range(_late.size() - 1, -1, -1):
		_late[i].t -= delta
		if _late[i].t <= 0.0:
			var job: Callable = _late[i].call
			_late.remove_at(i)
			job.call()
	for i in range(clouds.size() - 1, -1, -1):
		var c: Dictionary = clouds[i]
		c.t += delta
		if c.t >= c.life:
			_drop(c)
			clouds.remove_at(i)
		else:
			_shape(c)
	for i in range(fronts.size() - 1, -1, -1):
		var f: Dictionary = fronts[i]
		f.t += delta
		if f.t >= f.span + 2.6:
			f.node.queue_free()
			f.dome.queue_free()
			fronts.remove_at(i)
		else:
			_ring(f)
	_trail_ends(delta)
	if _flash != null:
		_flash_k = maxf(0.0, _flash_k - delta * (0.55 + 1.5 * _flash_k))
		_flash.color = Color(1.0, 0.985, 0.94, _flash_k)
		_flash.visible = _flash_k > 0.004

# ---------------------------------------------------------------- the launch

func _smokes() -> void:
	if _bank != null:
		return
	# The bank of smoke driven flat out of the hatch, and the thick white column under a rising missile.
	_bank = fx._particle_material(Vector3.RIGHT, 180.0, 5.0, 12.0, Vector3(0, 0.7, 0), 3.4,
		[Color(0.95, 0.85, 0.7, 0.0), Color(0.93, 0.9, 0.86, 0.85), Color(0.82, 0.81, 0.79, 0.5), Color(0.8, 0.8, 0.79, 0.0)],
		[0.0, 0.08, 0.5, 1.0], 1.6, 3.0, [0.5, 1.6, 3.2])
	_bank.flatness = 0.85
	_plume = fx._particle_material(Vector3.UP, 180.0, 0.4, 1.6, Vector3(0, 0.2, 0), 0.6,
		[Color(1.0, 0.8, 0.5, 0.9), Color(0.95, 0.94, 0.92, 0.9), Color(0.86, 0.86, 0.86, 0.45), Color(0.84, 0.85, 0.86, 0.0)],
		[0.0, 0.06, 0.55, 1.0], 0.8, 1.4, [0.6, 1.5, 2.8])
	_plume.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_bank_mesh = fx._quad(2.6, fx.puffs(fx._billboard(fx.PUFFS, false, true)))

## `at` is the mouth of the tube. `sea`: from a submarine or a ship, through a burst of spray.
func launch(at: Vector3, sea := false, big := 1.0) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_smokes()
	if sea:
		fx.blasts._layer("water", at, {"n": 34, "h": 1.1}, {"size": 1.6, "g": 1.5, "c": 1.6, "books": fx.books_on(), "ground": false, "low": _low()})
	fx._burst(_bank, _bank_mesh, at + Vector3.UP * 0.6, 46 if not _low() else 20, 6.5, 1.1 * big)
	fx._burst(_bank, _bank_mesh, at + Vector3.UP * 0.6, 26 if not _low() else 10, 9.0, 1.7 * big)
	fx._light(at + Vector3.UP * 3.0, 16.0, 45.0, 1.8)
	fx._burst(fx._fire, fx._fire_mesh, at + Vector3.UP, 24, 0.9, 1.0 * big)
	fx._burst(fx._sparks, fx._spark_mesh, at + Vector3.UP, 30, 1.4, 1.0)
	if fx.audio:
		fx.audio.play("missile_launch", at, 3.0, 3.0)
	fx.shake.emit(0.5 * big, at)

## The smoke left along the flight of `missile`; called every frame while its motor burns. One emitter to a missile,
## stretched over the way the tail has come since the last frame, so that the trail has no gaps at any speed.
func plume(missile: Node3D, tail: Vector3) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_smokes()
	var id := missile.get_instance_id()
	var big: float = missile.get_meta("big", 0.8)
	if not _trails.has(id):
		var p := GPUParticles3D.new()
		p.process_material = _plume.duplicate()
		p.draw_pass_1 = _bank_mesh
		p.amount = 600 if not _low() else 180
		p.lifetime = 7.0
		p.local_coords = false
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.visibility_aabb = AABB(Vector3(-400, -400, -400), Vector3(800, 800, 800))
		add_child(p)
		p.scale = Vector3.ONE * 0.95 * big
		_trails[id] = {"node": p, "was": tail, "now": tail, "frame": -1, "quiet": 0.0}
	var t: Dictionary = _trails[id]
	if t.frame != Engine.get_process_frames():   # (several physics steps may go into one drawn frame)
		t.frame = Engine.get_process_frames()
		t.was = t.now
	t.now = tail
	var way: Vector3 = tail - Vector3(t.was)
	var p: GPUParticles3D = t.node
	if way.length() > 0.02:
		var side := Vector3.RIGHT if absf(way.normalized().y) > 0.9 else Vector3.UP
		p.global_basis = Basis.looking_at(way, side) * Basis.from_scale(Vector3.ONE * 0.95 * big)
	p.global_position = (tail + Vector3(t.was)) * 0.5
	p.process_material.emission_box_extents = Vector3(0.3, 0.3, way.length() * 0.5 / (0.95 * big))
	t.quiet = 0.0

## Trails whose missile has burnt out, or is gone, thin away.
func _trail_ends(delta: float) -> void:
	for id in _trails.keys():
		var t: Dictionary = _trails[id]
		t.quiet += delta
		if t.quiet > 0.3:
			t.node.emitting = false
		if t.quiet > 8.0:
			t.node.queue_free()
			_trails.erase(id)

# ---------------------------------------------------------------- the missiles

const PAINT := {
	"nuke": [Color("e8ebee"), Color("22262b"), 1.0], "mirv": [Color("dfe3e4"), Color("3a4148"), 1.18], "hydrogenBomb": [Color("d5d8d2"), Color("7a2320"), 1.25],
	"tacticalNuke": [Color("6f7a55"), Color("2c3026"), 0.62], "neutronBomb": [Color("7d8576"), Color("c9a227"), 0.66], "nuclearEmp": [Color("dde1e6"), Color("2f5d8a"), 0.95],
	"mirvWarhead": [Color("3a3632"), Color("1d1a18"), 0.4], "nuclearGlide": [Color("4a4f55"), Color("23262a"), 0.9],
}

## A ballistic missile standing on its motor along -Z (the way look_at points it): stages, interstage bands, a shroud. {} kinds
## not in PAINT keep the plain model (missiles.missile_mesh returns null here).
static func model(key: String) -> Node3D:
	if not PAINT.has(key):
		return null
	var look: Array = PAINT[key]
	var root := Node3D.new()
	var body := Node3D.new()
	body.rotation.x = -PI * 0.5
	root.add_child(body)
	var hull := _paint(look[0], 0.42, 0.25)
	var band := _paint(look[1], 0.6, 0.2)
	var steel := _paint(Color("50555a"), 0.35, 0.8)
	var tube := func(r0: float, r1: float, h: float, y: float, m: Material) -> void:
		var c := CylinderMesh.new()
		c.bottom_radius = r0
		c.top_radius = r1
		c.height = h
		c.radial_segments = 20
		c.rings = 1
		c.material = m
		var mi := MeshInstance3D.new()
		mi.mesh = c
		mi.position.y = y
		body.add_child(mi)
	if key == "mirvWarhead":
		tube.call(0.42, 0.04, 1.9, 0.0, hull)
	else:
		tube.call(0.44, 0.44, 2.7, -1.35, hull)       # first stage
		tube.call(0.455, 0.455, 0.16, -2.35, band)
		tube.call(0.45, 0.38, 0.3, 0.15, steel)       # interstage
		tube.call(0.38, 0.38, 1.5, 1.05, hull)        # second stage
		tube.call(0.39, 0.39, 0.12, 1.62, band)
		if key == "nuclearGlide":
			var wing := BoxMesh.new()
			wing.size = Vector3(1.5, 1.2, 0.08)
			wing.material = band
			var mi := MeshInstance3D.new()
			mi.mesh = wing
			mi.position.y = 2.2
			body.add_child(mi)
			tube.call(0.34, 0.03, 2.1, 2.85, band)
		elif key == "mirv":
			tube.call(0.46, 0.46, 0.5, 2.05, band)    # the bus under a blunt shroud
			tube.call(0.46, 0.2, 1.0, 2.8, hull)
			tube.call(0.2, 0.03, 0.3, 3.45, hull)
		else:
			tube.call(0.38, 0.17, 0.95, 2.27, hull)
			tube.call(0.17, 0.02, 0.45, 2.97, band)
		tube.call(0.2, 0.36, 0.45, -2.9, steel)       # the nozzle
		if key in ["tacticalNuke", "neutronBomb"]:
			for j in range(4):
				var fin := BoxMesh.new()
				fin.size = Vector3(0.85, 0.7, 0.06)
				fin.material = band
				var mi := MeshInstance3D.new()
				mi.mesh = fin
				mi.rotation.y = j * PI * 0.5
				mi.position = Vector3(0, -2.2, 0) + Basis(Vector3.UP, j * PI * 0.5) * Vector3(0.7, 0, 0)
				body.add_child(mi)
	root.set_meta("tail", 3.0 * float(look[2]) * 1.9)
	root.set_meta("big", float(look[2]))
	body.scale = Vector3.ONE * 1.9 * float(look[2])
	return root

## How far the nose of model(key) is from its middle.
static func nose(key: String) -> float:
	return 3.2 * 1.9 * float(PAINT[key][2])

static func _paint(c: Color, rough: float, metal: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m

## The burning motor of a model(): shown from ignition.
static func ignite(node: Node3D) -> void:
	if not node.has_meta("tail") or node.has_node("Motor"):
		return
	var big: float = node.get_meta("big")
	var root := Node3D.new()
	root.name = "Motor"
	root.position.z = float(node.get_meta("tail"))
	node.add_child(root)
	for part in [[0.34, 3.4, Color(1.0, 0.55, 0.18, 0.75)], [0.2, 2.2, Color(1.0, 0.93, 0.75, 0.95)]]:
		var cone := CylinderMesh.new()
		cone.bottom_radius = 0.02
		cone.top_radius = float(part[0]) * 1.9 * big
		cone.height = float(part[1]) * 1.9 * big
		cone.radial_segments = 12
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.albedo_color = part[2]
		cone.material = m
		var mi := MeshInstance3D.new()
		mi.mesh = cone
		mi.rotation.x = -PI * 0.5
		mi.position.z = cone.height * 0.5
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.72, 0.4)
	light.light_energy = 7.0
	light.omni_range = 26.0
	light.position.z = 2.0
	root.add_child(light)

# ---------------------------------------------------------------- ash

## Grey flakes drifting down over a poisoned area; the caller owns the node.
func ash(radius: float, dirt := Color(0.62, 0.62, 0.58)) -> GPUParticles3D:
	if DisplayServer.get_name() == "headless" or _low():
		return null
	if _ash == null:
		_ash = fx._particle_material(Vector3.DOWN, 30.0, 0.8, 1.8, Vector3(0, -0.25, 0), 0.1,
			[Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.75), Color(1, 1, 1, 0.65), Color(1, 1, 1, 0.0)], [0.0, 0.15, 0.8, 1.0], 0.5, 1.2, [1.0, 1.0, 1.0])
	if _ash_mesh == null:
		_ash_mesh = fx._quad(0.22, fx._billboard(fx._radial([Color(1, 1, 1, 1), Color(1, 1, 1, 0)], [0.3, 1.0]), false, true))
	var p := GPUParticles3D.new()
	var mat: ParticleProcessMaterial = _ash.duplicate()
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	mat.emission_box_extents = Vector3(radius * 0.7, 3.0, radius * 0.7)
	mat.color = dirt
	p.process_material = mat
	p.draw_pass_1 = _ash_mesh
	p.amount = clampi(int(radius * 5.0), 40, 220)
	p.lifetime = 9.0
	p.preprocess = 4.0
	p.set_meta("above", 11.0)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-radius, -25, -radius), Vector3(radius * 2, 45, radius * 2))
	p.visibility_range_end = 260.0
	return p

## The bank of gas that lies over ground poisoned by an agent and creeps with the wind.
func gas(radius: float, tint: Color, wind := Vector3.ZERO) -> GPUParticles3D:
	if DisplayServer.get_name() == "headless" or _low():
		return null
	_smokes()
	var mat: ParticleProcessMaterial = fx._particle_material(Vector3.UP, 70.0, 0.2, 0.7, wind * 0.12, 0.05,
		[Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.3), Color(1, 1, 1, 0.24), Color(1, 1, 1, 0.0)], [0.0, 0.25, 0.7, 1.0], 1.5, 2.8, [0.7, 1.2, 1.6])
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	mat.emission_ring_axis = Vector3.UP
	mat.emission_ring_radius = radius * 0.85
	mat.emission_ring_inner_radius = 0.0
	mat.emission_ring_height = 1.0
	mat.color = tint.lerp(Color(0.8, 0.8, 0.74), 0.45)
	var p := GPUParticles3D.new()
	p.process_material = mat
	p.draw_pass_1 = _bank_mesh
	p.amount = clampi(int(radius * 2.2), 16, 70)
	p.lifetime = 8.0
	p.preprocess = 6.0
	p.set_meta("above", 1.6)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-radius * 1.6, -15, -radius * 1.6), Vector3(radius * 3.2, 35, radius * 3.2))
	p.visibility_range_end = 320.0
	return p

## Blotches for poisoned ground (contamination.gdshader).
static func patches() -> Texture2D:
	if _patches == null:
		var n := FastNoiseLite.new()
		n.seed = 11
		n.frequency = 0.02
		n.fractal_octaves = 4
		_patches = NoiseTexture2D.new()
		_patches.width = 256
		_patches.height = 256
		_patches.seamless = true
		_patches.generate_mipmaps = true
		_patches.noise = n
	return _patches

func clear() -> void:
	for c in clouds: _drop(c)
	clouds.clear()
	for f in fronts:
		f.node.queue_free()
		f.dome.queue_free()
	fronts.clear()
	for id in _trails: _trails[id].node.queue_free()
	_trails.clear()
	_late.clear()
	_flash_k = 0.0

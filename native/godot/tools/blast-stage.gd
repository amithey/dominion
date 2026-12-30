extends SceneTree
## Photographs explosions and missile trails on a small stage of its own, in seconds and without a match: the same bursts,
## flights, moments and camera on every run, so two versions of the game can be compared picture by picture.
##   Godot --path native/godot --fixed-fps 30 --resolution 960x540 --rendering-driver vulkan -s res://tools/blast-stage.gd -- <folder> [scene ...] [--level=low]
## Writes build/<folder>/<scene>.png (one strip a scene, left to right in time). Judge it in Vulkan.
## How the picture of the match itself looks: tools/gunfire-views.gd and tools/missiles-views.gd.

const Stage := preload("res://tools/building-damage-view.gd").Stage

## look, size, moments, height over the ground
const BURSTS := {
	"grenade": [0.5, [0.03, 0.13, 0.4, 1.0, 2.0], 0.0],
	"shell": [1.0, [0.03, 0.13, 0.27, 0.6, 1.8], 0.0],
	"heat": [0.8, [0.03, 0.13, 0.4, 1.0, 2.5], 0.0],
	"artillery": [1.5, [0.03, 0.13, 0.27, 0.6, 1.8], 0.0],
	"rocket": [0.9, [0.03, 0.17, 0.5, 1.3, 3.0], 0.0],
	"missile": [1.2, [0.03, 0.17, 0.5, 1.3, 3.5], 0.0],
	"bomb": [1.6, [0.03, 0.2, 0.6, 1.6, 4.0], 0.0],
	"thermobaric": [1.4, [0.33, 0.5, 0.9, 1.8, 4.5], 0.0],
	"classic": [2.5, [0.03, 0.2, 0.6, 1.6, 4.0], 0.0],
	"flak": [1.0, [0.03, 0.13, 0.4, 1.0, 2.5], 14.0],
	"cluster": [3.3, [0.2, 0.5, 0.9, 1.5, 3.0], 0.0],
	"penetrator": [3.3, [0.1, 0.5, 0.8, 1.6, 4.0], 0.0],
}
## flight (Ordnance.FLIGHTS), from, to, how many, moments, camera distance, pitch
const FLIGHTS := {
	"sam": ["sam", Vector3(-30, 2, 0), Vector3(34, 34, -6), 1, [0.25, 0.7, 1.2, 2.5], 74.0, 0.3],
	"mlrs": ["mlrs", Vector3(-46, 3, 0), Vector3(46, 0, 0), 6, [0.4, 1.1, 2.0, 3.6], 96.0, 0.5],
	"atgm": ["atgm", Vector3(-14, 1.5, 0), Vector3(14, 1, 0), 1, [0.15, 0.35, 0.8, 1.6], 34.0, 0.7],
	"agm": ["agm", Vector3(-30, 18, 0), Vector3(20, 1, 0), 1, [0.35, 0.8, 1.4, 2.6], 60.0, 0.6],
	"asm": ["asm", Vector3(-40, 2, 0), Vector3(40, 2, 0), 1, [0.4, 1.4, 2.4, 3.4], 84.0, 0.7],
	"behind": ["sam", Vector3(0, 2, 20), Vector3(4, 30, -50), 1, [0.25, 0.6, 1.2, 2.5], 50.0, 0.25],
}
const CELL := Vector2i(640, 360)

var w: Node
var cam: Camera3D
var folder := "res://build/blast-stage"

func _initialize() -> void: call_deferred("run")

func run() -> void:
	var names: Array = []
	var level := "high"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--level="): level = a.get_slice("=", 1)
		elif folder.ends_with("blast-stage"): folder = "res://build/" + a.validate_filename()
		else: names.append(a)
	if names.is_empty(): names = BURSTS.keys() + FLIGHTS.keys()
	DirAccess.make_dir_recursive_absolute(folder)
	w = Stage.new()
	w.quality = level
	root.add_child(w)
	_dress()
	for i in range(names.size()):
		await film(str(names[i]), Vector3(i * 140.0, 0, 0))
	print("BLAST_STAGE DONE")
	quit()

func _dress() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = ProceduralSkyMaterial.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.18
	env.tonemap_white = 12.0
	env.glow_enabled = true
	env.glow_intensity = 0.4
	env.glow_hdr_threshold = 1.35
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.08
	var we := WorldEnvironment.new()
	we.environment = env
	w.add_child(we)
	w.sun = DirectionalLight3D.new()
	w.sun.rotation_degrees = Vector3(-34, -48, 0)
	w.sun.light_color = Color("fff0d6")
	w.sun.light_energy = 1.85
	w.sun.shadow_enabled = true
	w.sun.directional_shadow_max_distance = 140.0
	w.add_child(w.sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(6000, 800)
	ground.mesh = plane
	var soil := StandardMaterial3D.new()
	soil.albedo_texture = load("res://assets/art/materials/grass_dry_albedo.png")
	soil.albedo_color = Color(0.62, 0.66, 0.5)
	soil.uv1_scale = Vector3(1500, 200, 1)
	ground.material_override = soil
	w.add_child(ground)
	w.effects = preload("res://scripts/effects.gd").new()
	w.effects.world_ref = w
	w.add_child(w.effects)
	w.effects.debris.world = w
	w.battle_scars = preload("res://scripts/battle_scars.gd").new(w)
	w.add_child(w.battle_scars)
	if w.battle_scars.get("_material") != null:
		w.battle_scars._material.set_shader_parameter("soil", load("res://assets/art/materials/dirt_dry_albedo.png"))
	cam = Camera3D.new()
	cam.fov = 45
	cam.far = 3000.0
	w.add_child(cam)
	cam.current = true

func film(name: String, at: Vector3) -> void:
	seed(77)
	var burst: bool = BURSTS.has(name)
	var def: Array = BURSTS[name] if burst else FLIGHTS[name]
	var moments: Array = def[1] if burst else def[4]
	var dist: float = 7.0 + 11.0 * pow(float(def[0]), 0.85) if burst else float(def[5])
	var pitch: float = 0.75 if burst else float(def[6])
	var focus := at + (Vector3.UP * (float(def[2]) + 1.6 * pow(float(def[0]), 0.85)) if burst else (Vector3(def[1]) + Vector3(def[2])) * 0.5)
	cam.look_at_from_position(focus + Vector3(sin(0.35) * cos(pitch), sin(pitch), cos(0.35) * cos(pitch)) * dist, focus)
	for i in range(6): await process_frame
	if burst:
		w.effects.blast(name, at + Vector3.UP * float(def[2]), float(def[0]), {"on_ground": float(def[2]) < 1.0, "dir": Vector3(-1, 0, -1), "radius": 15.0})
	else:
		for i in range(int(def[3])):
			var off := Vector3(randf_range(-7, 7), 0, randf_range(-7, 7)) if int(def[3]) > 1 else Vector3.ZERO
			w.effects.projectile("missile", at + Vector3(def[1]), at + Vector3(def[2]) + off, func(p): w.effects.blast("missile", p, 1.2, {}), i * 0.22, null, Callable(), {"flight": def[0]})
	var strip := Image.create(CELL.x * moments.size(), CELL.y, false, Image.FORMAT_RGB8)
	var t := 0.0
	for n in range(moments.size()):
		while t < float(moments[n]) - 0.001:
			await process_frame
			t += 1.0 / 30.0
			w.game_time += 1.0 / 30.0
		await RenderingServer.frame_post_draw
		var img: Image = root.get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		img.resize(CELL.x, CELL.y, Image.INTERPOLATE_LANCZOS)
		strip.blit_rect(img, Rect2i(Vector2i.ZERO, CELL), Vector2i(n * CELL.x, 0))
	strip.save_png("%s/%s.png" % [folder, name])
	print("FILMED %s" % name)
	w.effects.clear_projectiles()

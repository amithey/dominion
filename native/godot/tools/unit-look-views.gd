extends SceneTree
## Pictures of the forces on a small stage of their own, without loading a match: vehicles, aircraft and soldiers of several
## nations under the game's sun and tone mapping, from the strategy camera and close to.
## godot --path . --rendering-driver opengl3 --script res://tools/unit-look-views.gd -- <folder> [view ...]   (needs a display)
const Vehicles := preload("res://scripts/vehicle_models.gd")
const Craft := preload("res://scripts/craft_models.gd")
const People := preload("res://scripts/people.gd")
const Factions := preload("res://scripts/factions.gd")

## The few things the model builders ask of the world.
class Stage extends Node3D:
	var noise_texture: NoiseTexture2D
	var map := {"nations": []}
	var climate := Vector3(0.35, 0.2, 0.3)
	const VEHICLE_PAINT := preload("res://scripts/world.gd").VEHICLE_PAINT

var stage: Stage
var cam: Camera3D
var folder := "res://build/unit-look"

func _initialize() -> void: call_deferred("run")

func shot(name: String, at: Vector3, dist: float, pitch: float, yaw: float, fov := 38.0) -> void:
	cam.fov = fov
	var eye := at + Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * dist
	cam.look_at_from_position(eye, at)
	for i in range(100 if name == "damaged" else 3): await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(folder + "/%s.jpg" % name, 0.92)
	print("shot ", name)

func environment() -> void:
	var env := Environment.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("2f6fb8")
	sky_material.sky_horizon_color = Color("cfdde8")
	sky_material.ground_horizon_color = Color("cfdde8")
	sky_material.ground_bottom_color = Color("7d97a4")
	sky_material.sky_energy_multiplier = 1.15
	env.sky = Sky.new()
	env.sky.sky_material = sky_material
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.64
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.18
	env.tonemap_white = 12.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.16
	var we := WorldEnvironment.new()
	we.environment = env
	stage.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-34, -48, 0)
	sun.light_color = Color("ffe9c4")
	sun.light_energy = 2.35
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 90
	stage.add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(240, 240)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_texture = load("res://assets/terrain/dirt_color.jpg")
	gm.albedo_color = Color(0.62, 0.52, 0.44)
	gm.uv1_scale = Vector3(38, 38, 1)
	gm.roughness = 0.95
	ground.material_override = gm
	stage.add_child(ground)

func place(node: Node3D, at: Vector3, yaw: float) -> void:
	stage.add_child(node)
	node.position = at
	node.rotation.y = yaw

func soldier(key: String, owner: int, at: Vector3, yaw: float, clip: String, seek: float) -> void:
	var w: Dictionary = preload("res://scripts/world.gd").UNIFORMS[owner % 4]
	var man := People.build(key, Color(w.main), Color(w.pants), Color(stage.map.nations[owner].color), Color(0.8, 0.6, 0.45), preload("res://scripts/field_finish.gd").soldier_dress(stage, owner))
	man.scale = Vector3.ONE * (preload("res://scripts/world.gd").SOLDIER_HEIGHT / 2.03)
	place(man, at, yaw)
	for p in man.find_children("*", "AnimationPlayer", true, false):
		for c in p.get_animation_list():
			if c.ends_with(clip):
				p.play(c)
				p.seek(seek, true)
				p.pause()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0: folder = "res://build/" + args[0].validate_filename()
	var only := args.slice(1)
	DirAccess.make_dir_recursive_absolute(folder)
	stage = Stage.new()
	root.add_child(stage)
	for id in ["usa", "russia", "germany", "israel", "china", "uk"]:
		var i := maxi(Factions.IDS.find(id), 0)
		stage.map.nations.append(Factions.nation(i, false))
	var noise := NoiseTexture2D.new()
	noise.width = 512
	noise.height = 512
	noise.seamless = true
	noise.generate_mipmaps = true
	var fbm := FastNoiseLite.new()
	fbm.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fbm.frequency = 0.008
	fbm.fractal_octaves = 5
	noise.noise = fbm
	stage.noise_texture = noise
	await noise.changed
	environment()
	cam = Camera3D.new()
	stage.add_child(cam)
	cam.current = true
	# Two of the row have been in the fight.
	for hurt in [[1, 0.45], [4, 0.85]]:
		var u: Dictionary = Vehicles.build(stage, "tank", hurt[0])
		place(u.root, Vector3(hurt[0] * 4.0 + 14, 0, 14), 0.8)
		var unit := {"hp": 1.0 - hurt[1], "max_hp": 1.0, "node": u.root, "shadow_meshes": u.root.find_children("*", "MeshInstance3D", true, false)}
		preload("res://scripts/field_finish.gd").show_wear(unit)
	var rows := ["tank", "apc", "artillery", "samLauncher"]
	# OpenGL has room for the damage values of only a few models: ask for "damaged" alone to see them there.
	for owner in range(0 if only == PackedStringArray(["damaged"]) else 6):
		for r in range(rows.size()):
			var built: Dictionary = Vehicles.build(stage, rows[r], owner)
			if built.is_empty():
				print("no model ", rows[r], " ", owner)
				continue
			place(built.root, Vector3(owner * 7.5 - 18.75, 0, r * -11.0), 0.35)
		var g: Dictionary = Craft.build(stage, "gunship", owner)
		if not g.is_empty(): place(g.root, Vector3(owner * 11 - 27, 5, -48), 0.5)
		var j: Dictionary = Craft.build(stage, "jet", owner)
		if not j.is_empty(): place(j.root, Vector3(owner * 11 - 27, 5, -62), 0.5)
	# A fleet on a sheet of still water beside the parade.
	var sea := MeshInstance3D.new()
	sea.mesh = BoxMesh.new()
	sea.mesh.size = Vector3(90, 0.1, 70)
	var water := StandardMaterial3D.new()
	water.albedo_color = Color("1d4350")
	water.roughness = 0.25
	sea.material_override = water
	place(sea, Vector3(80, 0, -45), 0.0)
	var fleet := ["landingShip", "asFrigate", "carrier", "submarine", "missileBoat", "destroyer"]
	for i in range(fleet.size()):
		var ship: Dictionary = Craft.build(stage, fleet[i], [0, 2, 0, 1, 3, 4][i])
		if ship.is_empty(): print("no model ", fleet[i])
		else: place(ship.root, Vector3(52 + i * 9.5, 0, -45), 0.5)
	var kinds := ["soldier", "machineGunTeam", "rocketSoldier", "medic", "sniper", "commando"]
	for owner in range(4):
		for k in range(kinds.size()):
			var clip: String = ["idle_shoot", "run_gun", "idle_gun"][(k + owner) % 3]
			soldier(kinds[k], owner, Vector3(owner * 9.0 - 16 + (k % 3) * 1.9, 0, 9 + (k / 3) * 2.4 + (k % 2) * 0.7), 0.3 + k * 0.2, clip, 0.13 * k)
	var views := {
		"strategy": [Vector3(0, 0, -5), 52.0, 0.86, 0.35],
		"tanks": [Vector3(-11, 1, 0), 21.0, 0.62, 0.5],
		"tanks2": [Vector3(11, 1, 0), 21.0, 0.62, 0.5],
		"close": [Vector3(-18.7, 1.2, 0), 10.5, 0.42, 0.9],
		"rear": [Vector3(-3.7, 1.2, 0), 10.5, 0.6, 3.6],
		"carriers": [Vector3(-4, 1, -11), 26.0, 0.62, 0.5],
		"launchers": [Vector3(-4, 1, -28), 32.0, 0.6, 0.5],
		"infantry": [Vector3(-10, 1, 10.5), 16.0, 0.62, 0.25],
		"infantry-close": [Vector3(-14.2, 1.1, 10), 6.5, 0.35, 0.3],
		"damaged": [Vector3(24, 1.5, 14), 20.0, 0.6, 0.3],
		"jets": [Vector3(-10.5, 5, -62), 19.0, 0.7, 0.3],
		"jets2": [Vector3(18, 5, -62), 19.0, 0.7, 0.3],
		"helicopters": [Vector3(-10.5, 5, -48), 19.0, 0.55, 0.9],
		"ships": [Vector3(75, 0, -45), 52.0, 0.6, 0.9],
		"ship-close": [Vector3(56, 1, -45), 17.0, 0.45, 1.3],
		"aircraft": [Vector3(0, 5, -54), 46.0, 0.6, 0.2],
	}
	for v in views:
		if only.is_empty() or v in only:
			await shot(v, views[v][0], views[v][1], views[v][2], views[v][3])
	quit(0)

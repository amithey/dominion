extends SceneTree
## Pictures of the Blender-made buildings on a small stage, in the light of a match, without starting one (under a minute).
##   xvfb-run godot --path . --rendering-driver vulkan --script res://tools/building-look-views.gd -- TAG [key,key,...] [play|close|night|snow|wet] [columns]
## Writes build/buildings-TAG/<group>.png. Judge colours with the vulkan driver only: opengl3 skips the sRGB decode.
const BModels := preload("res://scripts/building_models.gd")
const PLACED := ["hq", "commandCenter", "barracks", "tankFactory", "airfield", "helipad", "samSite", "samSiteVls", "missileSilo", "strategicComplex",
	"ammoDepot", "bunker", "powerPlant", "oilRefinery", "nuclearReactor", "fusionCell", "chipFab", "aiDataCenter", "specialLab", "techPark",
	"warehouse", "foodDepot", "waterTreatment", "solarFarm", "farm", "port", "shipyard", "offshoreRig", "mountainMine", "extractor_iron",
	"extractor_oil", "extractor_gold", "extractor_uranium", "intelAgency", "tvStation", "prison", "embassy", "stockExchange", "railwayStation", "fireStation"]

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var folder := "res://build/buildings-" + (args[0].validate_filename() if args.size() else "preview")
	DirAccess.make_dir_recursive_absolute(folder)
	var keys: Array = Array(args[1].split(",")) if args.size() > 1 and args[1] != "all" else PLACED
	var mode: String = args[2] if args.size() > 2 else "play"
	if "snow" in mode:
		RenderingServer.global_shader_parameter_set("winter", 1.0)
		RenderingServer.global_shader_parameter_set("season_look", Vector4(1, 0, 0, 0))
	if "wet" in mode: RenderingServer.global_shader_parameter_set("growing_season", Vector4(0, 0, 1, 0))
	var stage := Node3D.new()
	root.add_child(stage)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	var sky := ProceduralSkyMaterial.new()      # (the light of world.gd build_environment)
	sky.sky_top_color = Color("2f6fb8")
	sky.sky_horizon_color = Color("cfdde8")
	sky.ground_horizon_color = Color("cfdde8")
	sky.ground_bottom_color = Color("7d97a4")
	sky.sky_energy_multiplier = 1.15
	env.sky.sky_material = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.64
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.18
	env.tonemap_white = 12.0
	env.ssao_enabled = true
	env.ssao_radius = 2.0
	env.ssao_intensity = 2.2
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
	sun.directional_shadow_max_distance = 220.0
	stage.add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(4000, 4000)
	ground.mesh = plane
	var soil := StandardMaterial3D.new()
	soil.albedo_texture = load("res://assets/art/materials/grass_dry_albedo.png")
	soil.albedo_color = Color(0.62, 0.66, 0.5)
	soil.uv1_scale = Vector3(900, 900, 1)
	ground.material_override = soil
	stage.add_child(ground)
	var cam := Camera3D.new()
	cam.fov = 32
	stage.add_child(cam)
	cam.current = true
	var columns := int(args[3]) if args.size() > 3 else 3
	var rows := 2 if columns > 1 else 1
	for g in range(0, keys.size(), columns * rows):
		var some: Array = keys.slice(g, g + columns * rows)
		var made := []
		for i in range(some.size()):
			if not BModels.has_blender(some[i]): print("no model ", some[i]); continue
			var b: Node3D = BModels.build_blender(some[i], Color("3a6ea5"))
			b.scale = Vector3.ONE * (4.0 if some[i].begins_with("fort_") else 0.76)   # (field works are small: shown larger)
			b.position = Vector3((i % columns - (columns - 1) * 0.5) * 25.0, 0, (i / columns - (rows - 1) * 0.5) * 27.0)
			stage.add_child(b)
			made.append(b)
		var focus := Vector3(0, 2.0, 0)
		var far := 31.0 * columns if columns > 1 else 44.0
		cam.look_at_from_position(focus + Vector3(0.0, 0.62, 0.78).normalized() * far, focus)
		if mode == "close":
			cam.look_at_from_position(focus + Vector3(0.5, 0.36, 0.78).normalized() * far * 0.75, focus)
		for i in range(6): await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg("%s/%02d-%s.jpg" % [folder, g / (columns * rows), some[0]], 0.93)
		print("SHOT ", some)
		for b in made: b.free()
	print("BUILDING_LOOK DONE")
	quit()

extends SceneTree
## A picture of every unit in the game, as each is built in a real match, and a list of where its model comes from in every nation:
## a model file, or the code-built kit. For finding the ones that lag behind the rest.
## godot --path . --rendering-driver vulkan --script res://tools/unit-catalogue.gd -- <folder> [unit ...]   (needs a display)
var w: Node
var stage: SubViewport
var cam: Camera3D

func _initialize() -> void: call_deferred("run")

func bounds(node: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for m in node.find_children("*", "MeshInstance3D", true, false):
		if not m.is_visible_in_tree() or m.mesh == null or m.visibility_range_begin > 0.0: continue
		var b: AABB = m.global_transform * m.get_aabb()
		out = b if first else out.merge(b)
		first = false
	return out

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var folder := "res://build/" + (args[0].validate_filename() if args.size() > 0 else "catalogue")
	var only := args.slice(1)
	DirAccess.make_dir_recursive_absolute(folder)
	set_meta("match_config", {"map": "island", "players": 3, "nation": 0})
	change_scene_to_file("res://world.tscn")
	for i in range(40000):
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true and current_scene.get("menu") != null:
			w = current_scene
			break
	w.start_match("easy")
	w.menu.close()
	preload("res://tools/test_kit.gd").quiet(w)
	w.set_physics_process(false)
	w.set_process(false)
	root.disable_3d = true          # only the little stage is drawn
	stage = SubViewport.new()
	stage.own_world_3d = true
	stage.size = Vector2i(480, 360)
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(stage)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = ProceduralSkyMaterial.new()
	env.sky.sky_material.ground_bottom_color = Color("6f6a55")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.64
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.18
	env.tonemap_white = 12.0
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.16
	var we := WorldEnvironment.new()
	we.environment = env
	stage.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-34, -48, 0)
	sun.light_color = Color("ffe9c4")
	sun.light_energy = 2.2
	sun.shadow_enabled = true
	stage.add_child(sun)
	cam = Camera3D.new()
	cam.fov = 30
	stage.add_child(cam)
	cam.current = true
	var vehicles := preload("res://scripts/vehicle_models.gd")
	var craft := preload("res://scripts/craft_models.gd")
	var keys: Array = w.unit_defs.keys()
	keys.sort()
	var own: String = str(w.map.nations[0].id)
	for key in keys:
		var asked := Array(only).filter(func(a): return a.get_slice("@", 0) == key)      # "key" or "key@nation"
		if not only.is_empty() and asked.is_empty(): continue
		var missing := []
		var ids: Array = preload("res://scripts/factions.gd").IDS
		for id in ids:
			w.map.nations[0]["id"] = id
			if vehicles.path_for(w, 0, key) == "" and craft.path_for(w, 0, key) == "": missing.append(id)
		w.map.nations[0]["id"] = own
		# Shown as a nation that has the model file, if any does, and once more as the kit where some have none.
		var looks := []
		for id in ids:
			if not id in missing:
				looks.append(id)
				break
		if not missing.is_empty(): looks.append(missing[0])
		if not asked.is_empty() and "@" in asked[0]: looks = asked.map(func(a): return a.get_slice("@", 1))
		for n in range(looks.size()):
			w.map.nations[0]["id"] = looks[n]
			var u: Dictionary = w.spawn_unit(key, w.start + Vector3(12, 0, 12), 0)
			var node: Node3D = u.node
			var people: bool = not u.vehicle
			var file: String = str(u.get("model_file")) if u.get("model_file") != null else ("people" if people else "kit")
			print("UNIT %s | %s | %s | kit in %d of %d nations | meshes %d" % [key, looks[n], file.get_file(), missing.size(), ids.size(), node.find_children("*", "MeshInstance3D", true, false).size()])
			node.get_parent().remove_child(node)
			stage.add_child(node)
			node.transform = Transform3D.IDENTITY
			for m in node.find_children("*", "MeshInstance3D", true, false): m.set_instance_shader_parameter("ground_y", 0.0)
			for player in node.find_children("*", "AnimationPlayer", true, false): player.stop()
			await process_frame
			var b := bounds(node)
			var at := b.get_center()
			var dist: float = b.size.length() * (1.9 if people else 1.35)
			cam.look_at_from_position(at + Vector3(sin(0.7) * cos(0.45), sin(0.45), cos(0.7) * cos(0.45)) * dist, at)
			for i in 3: await process_frame
			await RenderingServer.frame_post_draw
			stage.get_texture().get_image().save_jpg("%s/%s%s.jpg" % [folder, key, ("" if n == 0 else "~kit") if asked.is_empty() or not "@" in asked[0] else "@" + looks[n]], 0.9)
			w.units.erase(u)
			node.free()
	w.map.nations[0]["id"] = own
	print("CATALOGUE DONE")
	quit(0)

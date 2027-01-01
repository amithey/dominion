extends "res://tools/first-sight.gd"
## Nothing may turn up in play that the graphics card did not learn while the game loaded (scripts/first_sight.gd): puts up, finishes
## and destroys buildings, sets off every explosion, shows units, and names every kind of picture that was not there before.
##   godot --headless --path . --script res://tools/first-sight-check.gd
var late := 0
var seen := {}
const PROPS := ["transparency","blend_mode","cull_mode","depth_draw_mode","no_depth_test","shading_mode","diffuse_mode","specular_mode","disable_ambient_light","disable_fog","vertex_color_use_as_albedo","vertex_color_is_srgb","albedo_texture","roughness_texture","metallic_texture","normal_enabled","emission_enabled","emission_operator","emission_texture","rim_enabled","ao_enabled","uv1_triplanar","uv1_world_triplanar","texture_filter","texture_repeat","disable_receive_shadows","billboard_mode","billboard_keep_scale","grow","fixed_size","use_point_size","proximity_fade_enabled","distance_fade_mode","clearcoat_enabled","heightmap_enabled","refraction_enabled","backlight_enabled","detail_enabled","stencil_mode"]
func sig(m) -> String:
	if m is ShaderMaterial: return str(m.shader.get_rid()) if m.shader else ""
	if m is BaseMaterial3D:
		var out := "BM"
		for p in PROPS:
			if p.begins_with("emission_") and p != "emission_enabled" and not m.emission_enabled: continue
			var v = m.get(p)
			if v is Texture2D:
				if p in ["albedo_texture","roughness_texture","metallic_texture","normal_texture"]: continue   # (always sampled: a white one stands in)
				out += "|" + p
			elif v: out += "|%s=%d" % [p, int(v)]
		return out
	if m is ParticleProcessMaterial:
		var out := "PP|shape=%d" % m.emission_shape
		for p in ["particle_flag_align_y","particle_flag_rotate_y","particle_flag_disable_z","turbulence_enabled","sub_emitter_mode","collision_mode","attractor_interaction_enabled"]:
			if m.get(p): out += "|%s=%d" % [p, int(m.get(p))]
		for p in ["color_ramp","color_initial_ramp","scale_curve","alpha_curve","angle_curve","hue_variation_curve","damping_curve","emission_curve","velocity_limit_curve"]:
			if m.get(p) != null: out += "|" + p
		return out
	return ""
func scan(root: Node, label: String, say := true) -> void:
	var stack := [root]
	while stack.size():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children(true))
		var rows := []
		var mesh: Mesh = null
		if n is MeshInstance3D: mesh = n.mesh
		elif n is MultiMeshInstance3D and n.multimesh: mesh = n.multimesh.mesh
		elif n is GPUParticles3D: mesh = n.draw_pass_1
		elif n is CPUParticles3D: mesh = n.mesh
		if mesh == null or not n is GeometryInstance3D: continue
		if n is GPUParticles3D and n.process_material: rows.append([n.process_material, "process"])
		for i in mesh.get_surface_count():
			var f := str(mesh.surface_get_format(i)) if mesh is ArrayMesh else "prim"
			if mesh is ArrayMesh and mesh.surface_get_primitive_type(i) != 3: f += "/p%d" % mesh.surface_get_primitive_type(i)
			var m = n.material_override if n.material_override else (n.get_active_material(i) if n is MeshInstance3D else mesh.surface_get_material(i))
			rows.append([m, f])
			if n.material_overlay: rows.append([n.material_overlay, f])
		for r in rows:
			var m = r[0]
			while m != null:
				var k: String = sig(m) + "@" + r[1]
				if not seen.has(k):
					seen[k] = true
					if say:
						late += 1
						print("FAIL %s shows a kind of picture first seen in play: %s @%s at %s (%s) shadow=%d" % [label, m.shader.resource_path + "#" + str(m.shader.get_rid().get_id() & 0xffff) if m is ShaderMaterial and m.shader else sig(m).left(330), r[1], str(root.get_path_to(n)).get_slice("/", 0) + "/.../" + n.name, n.get_class(), n.cast_shadow])
				m = m.next_pass
func run() -> void:
	set_meta("match_config", {"map": "small", "players": 2, "nation": 0, "style": "standard", "country": true})
	change_scene_to_file("res://world.tscn")
	for i in 40000:
		await process_frame
		if current_scene != null and current_scene.get("menu") != null and current_scene.get("nav_ready") == true:
			w = current_scene
			break
	var old = w.menu
	w.menu = QuietMenu.new(); w.add_child(w.menu); w.menu.setup(w); old.queue_free()
	w.effects.force_books = true
	w.quality = "balanced"
	w.apply_quality()
	w.start_match("normal")
	w.menu.close()
	w.saves.autosave_every = 0
	for i in 12:
		scan(w, "", false)
		await process_frame
	var known := seen.size()
	var at: Vector3 = w.land_point(w.start + Vector3(40, 0, 10), 20.0)
	w.cam_focus = at; w.cam_dist = 60.0; w.cam_dist_target = 60.0
	for key in ["hq", "warehouse", "foodDepot", "farm", "powerPlant", "nuclearReactor", "housing", "barracks"]:
		var b: Dictionary = w.place_building(key, at, 0, false)
		for i in 3: await process_frame
		scan(w, key)
		b.progress = 1.0
		w.finish_building(b)
		for i in 2: await process_frame
		scan(w, key + " finished")
		w.destroy_building(b)
		for i in 5:
			await process_frame
			scan(w, key + " destroyed")
		w.clear_ruins("housing", at)
	for look in w.effects.blasts.LOOKS:
		w.effects.blasts.play(look, at, 2.0)
		for i in 10:
			await process_frame
			scan(w, look)
	for key in ["apc", "artillery", "loiterer", "seaDrone", "carrier", "laserAD", "infantry", "supplyTruck"]:
		w.spawn_unit(key, at, 0)
		for i in 3: await process_frame
		scan(w, key)
	w.missions.accept(w.missions._add("relief", at, 1, "here", "quake"))   # the camp of a peace mission
	for i in 3: await process_frame
	scan(w, "peace camp")
	print("FIRST_SIGHT %s: %d kinds of picture learnt while loading, %d first seen in play" % ["PASS" if late == 0 and known > 60 else "FAIL", known, late])
	quit(0 if late == 0 and known > 60 else 1)

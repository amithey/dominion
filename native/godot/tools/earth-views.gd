extends SceneTree
## Reproducible camera route for comparing terrain and measuring draw costs.
func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var tag := args[0].validate_filename() if args.size() else "preview"
	var map_id := args[1] if args.size()>1 else "island"
	var folder := "res://build/earth-"+tag
	DirAccess.make_dir_recursive_absolute(folder)
	seed(412)
	set_meta("match_config",{"map":map_id,"players":3,"nation":0})
	change_scene_to_file("res://world.tscn")
	for i in 15000:
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true:
			break
	var w := current_scene
	if w == null or not w.nav_ready:
		quit(1)
		return
	w.set_physics_process(false)
	w.set_process(false)
	w.hud.hide()
	w.info_layer.hide()
	var coast: Vector3 = w.find_coast(w.start)
	var peak := Vector3.ZERO
	for i in range(0,w.heights.size(),3):
		if w.heights[i] > peak.y:
			peak = Vector3(w.grid_origin.x + i%w.grid_size*w.grid_step,w.heights[i],w.grid_origin.y+floori(float(i)/w.grid_size)*w.grid_step)
	var grove: Vector3 = w.start
	if not w.tree_parts.is_empty():
		var pt: Vector2 = w.tree_parts.keys()[w.tree_parts.size()/2]
		grove = Vector3(pt.x,0,pt.y)
	var views := {"coast":[coast,65,.56,1.38],"grove":[grove,39,.48,.36],"ridge":[peak,88,.57,1.0],"overview":[w.start,238,.77,.48],"town":[w.start,74,.82,.84]}
	if w.climate.z>.5:
		for tree in w.map.trees:
			if w.height_at(tree.x,tree.z)-w.map.seaLevel<4:
				views["palms"] = [Vector3(tree.x,0,tree.z),36,.52,.74]
				break
	for dep in w.deposits:
		if not dep.water:
			views["resource"] = [dep.pos,32,.65,1.4]
			break
	views["autumn"] = views.grove
	views["snow"] = views.grove
	print("GPU ",RenderingServer.get_video_adapter_name()," quality ",w.quality," map ",map_id)
	for key in views:
		RenderingServer.global_shader_parameter_set("leaf_turn",w.climate.y if key=="autumn" else 0.0)
		RenderingServer.global_shader_parameter_set("winter",w.climate.y if key=="snow" else 0.0)
		var v: Array = views[key]
		w.cam_focus = v[0]
		w.cam_dist = v[1]
		w.cam_dist_target = v[1]
		w.cam_pitch = v[2]
		w.cam_yaw = v[3]
		w.cam_ground = INF
		w.update_camera(1.0)
		for i in 6:
			await process_frame
		var begin := Time.get_ticks_usec()
		for i in 10:
			await process_frame
		await RenderingServer.frame_post_draw
		print(key," ",v[0]," ms ",(Time.get_ticks_usec()-begin)/10000.0," draws ",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)," primitives ",Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		root.get_texture().get_image().save_png(folder+"/"+key+".png")
	quit()

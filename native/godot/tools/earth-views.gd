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
	w.photo.previous = {"layers":[]}
	w.photo.hide_overlays()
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
	for building in w.buildings:
		if building.key=="farm" and building.owner==0:
			views["harvest"] = [building.root.position,31,.74,.3]
			break
	for i in w.lake_mask.size():
		if w.lake_mask[i]==1:
			views["lake"] = [Vector3(w.grid_origin.x+i%w.grid_size*w.grid_step+12.0,0,w.grid_origin.y+floori(float(i)/w.grid_size)*w.grid_step+12.0),62,.62,.9]
			break
	views["storm"] = views.town
	views["night"] = views.town
	views["mist"] = views.ridge
	views["autumn"] = views.grove
	views["snow"] = views.grove
	w.wildlife_enabled = true
	for x in range(-5,6):
		for z in range(-5,6):
			w.cam_focus = Vector3(x*50,0,z*50)
			w.cam_dist = 22
			w.fauna._process(.2)
			if w.fauna.animals.multimesh.visible_instance_count>0:
				views["wildlife"] = [w.fauna.first_deer,16,.33,.8]
				break
		if views.has("wildlife"):
			break
	if map_id=="rivers":
		var half_size: float = w.map.mapSize*.5
		views = {"river":[Vector3(0,0,-.28*half_size),107,.53,1.86],
			"bend":[Vector3(.45*half_size,0,half_size*(.34+sin(.45*2.6+1.3)*.1)),150,.78,.97]}
	print("GPU ",RenderingServer.get_video_adapter_name()," quality ",w.quality," map ",map_id)
	var only := args[2].split(",") if args.size()>2 else PackedStringArray()
	for key in (only if not only.is_empty() else PackedStringArray(views.keys())):
		if not views.has(key.get_slice("@",0)):
			continue
		# "ridge@620" shows the ridge at second 620 of the year.
		var at: float = float(key.get_slice("@",1)) if "@" in key else float({"storm":108,"night":328,"mist":180,"autumn":467,"snow":620,"harvest":267}.get(key,20))
		at = preload("res://scripts/daylight.gd").seconds(at)   # `view@mark`: 720 marks to a year
		w.game_time = at
		RenderingServer.global_shader_parameter_set("winter",w.climate.y*preload("res://scripts/ambience.gd").snow_at(at))
		w.weather.apply(at)
		if w.ambience != null:
			w.ambience._update_lighting_and_windows(0.0)
		var v: Array = views[key.get_slice("@",0)]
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

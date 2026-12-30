extends "res://tools/gunfire-views.gd"
## Films explosions in a real match while the camera walks round them: whether they are bodies in the world or pictures
## facing the camera, and what they do to grass, trees, vehicles and walls, shows only in motion.
##   Godot --path native/godot --fixed-fps 30 --resolution 960x540 --rendering-driver vulkan -s res://tools/blast-film.gd -- <folder> [--level=balanced] [--from=0 --to=13]
## Writes build/<folder>/<frame>.jpg; ffmpeg -framerate 30 -i %04d.jpg -pix_fmt yuv420p film.mp4 makes the film.

## seconds, look, size, x, z
const SHOTS := [[0.4, "artillery", 1.5, 0, 0], [2.6, "shell", 1.1, 10, -3], [4.3, "missile", 1.3, 3, -10], [6.4, "bomb", 1.6, -7, 4], [9.2, "grenade", 0.7, 9, 5], [10.0, "thermobaric", 1.2, 10, -8]]
const PEOPLE := [["tank", -11, -6, 0.6], ["apc", 8, 8, 2.4], ["ifv", 15, -2, 4.0], ["tank", -4, 14, 5.2]]

func run() -> void:
	var from := 0.0
	var to := 13.0
	var level := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--level="): level = a.get_slice("=", 1)
		elif a.begins_with("--from="): from = float(a.get_slice("=", 1))
		elif a.begins_with("--to="): to = float(a.get_slice("=", 1))
		else: folder = "res://build/" + a.validate_filename()
	DirAccess.make_dir_recursive_absolute(folder)
	seed(412)
	set_meta("match_config", {"map": "island", "players": 3, "nation": 0})
	change_scene_to_file("res://world.tscn")
	for i in range(15000):
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true: break
	w = current_scene
	if level != "": w.quality = level
	preload("res://tools/test_kit.gd").quiet(w)
	w.ai.set_physics_process(false)
	w.photo.previous = {"layers": []}
	w.photo.hide_overlays()
	w.hud.hide()
	w.info_layer.hide()
	if w.fog != null: w.fog.enabled = false
	if w.menu != null: w.menu.visible = false
	w.game_time = preload("res://scripts/daylight.gd").seconds(215)
	seed(412)
	var spot := field() + Vector3(14, 0, 0)
	spot.y = w.height_at(spot.x, spot.z)
	var near := []      # (an open place, with trees round it)
	for k: Vector2 in w.tree_parts:
		var d := k.distance_to(Vector2(spot.x, spot.z))
		if d < 60.0 and (d > 26.0 and k.y > spot.z - 10.0 or fposmod(k.x * 7.0 + k.y * 3.0, 1.0) < 0.72): near.append(k)
	preload("res://scripts/site_clearing.gd").fell(w, near)
	for u in w.units: u.node.visible = false
	for row in PEOPLE:
		var at := spot + Vector3(row[1], 0, row[2])
		at.y = w.height_at(at.x, at.z)
		var u: Dictionary = w.spawn_unit(row[0], at, 0)
		u.heading = row[3]
		u.node.rotation.y = row[3]
	var house := spot + Vector3(-22, 0, -18)
	house.y = w.height_at(house.x, house.z)
	w.place_building("housing", house, 0, true)
	var cam := Camera3D.new()
	cam.fov = 42
	cam.far = 4000.0
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	w.add_child(cam)
	cam.current = true
	w.set_process(false)
	paused = false
	root.scaling_3d_scale = 0.2      # (until the first picture that counts)
	for i in range(20): await process_frame
	var next := 0
	for f in range(int(to * 30.0)):
		var t := f / 30.0
		while next < SHOTS.size() and SHOTS[next][0] <= t:
			var s: Array = SHOTS[next]
			var at := spot + Vector3(s[3], 0, s[4])
			at.y = w.height_at(at.x, at.z)
			seed(90 + next)
			w.effects.blast(s[1], at, s[2], {"on_ground": true})
			next += 1
		var yaw := 0.3 + t * 0.24
		var pitch := 0.5 + 0.08 * sin(t * 0.5)
		cam.look_at_from_position(spot + Vector3(0, 4, 0) + Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * 36.0, spot + Vector3(0, 4, 0))
		if t >= from: root.scaling_3d_scale = 1.0
		await process_frame
		if t < from: continue
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg("%s/%04d.jpg" % [folder, f - int(from * 30.0)], 0.92)
	print("BLAST_FILM DONE")
	quit(0)

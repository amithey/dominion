extends SceneTree
## Pictures of field works with their garrisons: a trench, a forward bunker, obstacles and a minefield, and troops clearing them
## (build/works-*.png). Needs a real renderer:
## VK_ICD_FILENAMES=... xvfb-run -a -s "-screen 0 1600x900x24" godot --path . --rendering-driver vulkan --resolution 1600x900 --fixed-fps 30 --script res://tools/field-works-views.gd
## -- --quick stops after the trench and the bunker.
var w: Node
var cam: Camera3D

func _initialize() -> void: call_deferred("run")

func shot(name: String, at: Vector3, distance: float, pitch: float, yaw: float) -> void:
	if cam == null:
		cam = Camera3D.new()
		cam.fov = 40
		cam.far = 2000.0
		w.add_child(cam)
	cam.current = true
	at.y = w.height_at(at.x, at.z)
	cam.look_at_from_position(at + Vector3(sin(yaw), 0, cos(yaw)) * distance + Vector3(0, 1.0 + pitch * distance, 0), at + Vector3(0, 0.7, 0))
	RenderingServer.render_loop_enabled = true
	for i in range(5): await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/works-%s.png" % name)
	RenderingServer.render_loop_enabled = false
	print("shot ", name)

func seconds(s: float) -> void:
	var until: float = w.game_time + s
	while w.game_time < until: await process_frame

func run() -> void:
	set_meta("match_config", {"map": "island", "players": 2, "nation": 0, "style": "sandbox"})
	change_scene_to_file("res://world.tscn")
	for i in range(40000):
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true and current_scene.get("menu") != null:
			w = current_scene
			break
	RenderingServer.render_loop_enabled = false
	w.start_match("easy")
	w.menu.close()
	w.saves.autosave_every = 0
	w.hud.hide()
	paused = false
	w.economy.res.money = 50000.0
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build"))
	seed(7)
	var spot: Vector3 = w.start
	for tries in range(6000):
		var p: Vector3 = w.start + Vector3(randf_range(-260, 260), 0, randf_range(-260, 260))
		var good: bool = w.height_at(p.x, p.z) > 2.0
		for d in [Vector3.ZERO, Vector3(12, 0, 0), Vector3(-12, 0, 0), Vector3(0, 0, 12), Vector3(0, 0, -12), Vector3(30, 0, 0), Vector3(-25, 0, 0)]:
			good = good and w.open_ground(p + d) and w.normal_at(p.x + d.x, p.z + d.z).y > 0.985 and w.buildings.all(func(b): return b.root.position.distance_to(p + d) > 30.0)
		if good:
			spot = p
			break
	for n in w.find_children("*", "MultiMeshInstance3D", true, false):
		if not w.squads.is_ancestor_of(n): n.visible = false
	var forts = w.fortifications
	var men := []
	for i in range(3): men.append(w.spawn_unit("soldier", spot + Vector3(i * 5.0 - 5.0, 0, -3), 0))
	forts.order_line(men, "trench", spot + Vector3(-8, 0, 0), spot + Vector3(8, 0, 0))
	await seconds(2.5)
	await shot("digging", spot, 17.0, 0.45, 0.5)
	await seconds(25.0)
	await shot("trench", spot, 17.0, 0.5, 0.5)
	await shot("trench-back", spot, 11.0, 0.35, PI - 0.5)
	var post := spot + Vector3(-22, 0, 0)
	var crew := []
	for i in range(2): crew.append(w.spawn_unit("soldier", post + Vector3(i * 4.0 - 2.0, 0, -4), 0))
	forts.order_line(crew, "dugout", post, post)
	await seconds(20.0)
	await shot("bunker", post, 13.0, 0.4, 0.5)
	if "--quick" in OS.get_cmdline_user_args():
		quit()
		return
	await more(spot, men)
	quit()

## The order Take down from the usual height, with its marks and the button; the work itself; the card of a bunker.
func more(spot: Vector3, men: Array) -> void:
	w.hud.show()
	cam.current = false
	w.camera.current = true
	w.cam_focus = spot + Vector3(-6, 0, 0); w.cam_dist = 46.0; w.cam_dist_target = 46.0
	for u in w.units: u.selected = men.any(func(m): return is_same(m, u))
	w.update_camera(1.0)
	w.field_works.set_process(false)   # (no mouse here)
	w.order_mode = "clear"
	w.field_works.from = spot + Vector3(-8, 0, 0)
	w.field_works.show_marks(w.camera.unproject_position(spot + Vector3(1, w.height_at(spot.x, spot.z) - spot.y, 0)))
	await seconds(0.5)
	await screen("take-down")
	w.field_works.finish(men, spot + Vector3(1, 0, 0))
	w.order_mode = ""
	w.field_works.show_marks(Vector2.ZERO)
	for u in w.units: u.selected = false
	w.hud.open_field_work(w.fortifications.entries.filter(func(e): return e.kind == "dugout")[0])
	w.field_works.show_marks(Vector2.ZERO)
	await seconds(2.6)
	await screen("card")
	w.hud.hide()
	await shot("clearing", spot, 17.0, 0.5, 0.5)

func screen(name: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in range(5): await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/works-%s.png" % name)
	RenderingServer.render_loop_enabled = false

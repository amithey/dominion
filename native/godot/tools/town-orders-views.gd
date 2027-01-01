extends "res://tools/town-orders-check.gd"
## Two pictures of town-orders-check.gd's subject (build/town-*.png): troops standing in the streets beside a city, and the
## order Take town pointed at a foreign one. Needs a renderer: xvfb-run ... --rendering-driver opengl3 --resolution 1600x900

func shot(name: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in range(5): await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/town-%s.png" % name)
	RenderingServer.render_loop_enabled = false
	print("shot ", name)

func run() -> void:
	seed(4)
	set_meta("match_config", {"map": "island", "players": 3, "nation": 0, "style": "sandbox", "fog": false, "country": true})
	change_scene_to_file("res://world.tscn")
	for _i in range(40000):
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true and current_scene.get("menu") != null:
			w = current_scene
			break
	w.start_match("normal")
	w.menu.close()
	w.saves.autosave_every = 0
	RenderingServer.render_loop_enabled = false
	paused = false
	preload("res://tools/test_kit.gd").quiet(w, ["levels"])
	w.ai.set_physics_process(false)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build"))
	drop_letters()
	wipe()
	var foe: Dictionary = {}
	for b in w.towns.halls(1):
		if b.key != "hq": foe = b
	w.diplomacy.declare_war(0, 1)
	drop_letters()
	for n in w.hud.find_children("*", "Button", true, false):
		if n.text == "Skip the guide": n.pressed.emit()
	var spot := beside(foe, 14.0, 60.0)
	var men := squad(4, spot + Vector3(20, 0, 20), 0) + squad(2, spot + Vector3(30, 0, 20), 0, "tank")
	pick(men)
	w.order_move(men, spot)
	await seconds(14.0)
	look(spot, 75.0)
	await shot("standing")
	look(foe.root.position, 110.0)
	w.order_mode = "take"
	w.hud.zoom_ui.ground.set_process(false)
	w.hud.zoom_ui.ground._town = foe
	w.hud._update_selection()
	w.hud.zoom_ui.soon()
	await seconds(0.6)
	look(foe.root.position, 110.0)
	w.hud.zoom_ui.ground.queue_redraw()
	await shot("take")
	w.hud.zoom_ui.ground.set_process(true)
	w.order_mode = ""
	w.towns.orders.take(men, foe)
	await seconds(22.0)
	print("aiming at the hall: ", men.filter(func(u): return u.get("enemy") != null and is_same(u.enemy, foe)).size(), " hall ", foe.hp, "/", foe.max_hp, " taking ", w.towns.taking(foe))
	look(foe.root.position, 110.0)
	await shot("falling")
	quit()

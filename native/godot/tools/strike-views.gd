extends SceneTree
## Pictures of the Missiles window, aiming, a strike from an enemy building and the ring round a site being placed, 1920x1080:
##   godot --path . --script res://tools/strike-views.gd -- [folder]
const Kit := preload("res://tools/test_kit.gd")
var out := "user://strike"
var w: Node
var hud: Node

var only: Array = []
func _initialize() -> void: call_deferred("_run")

func frames(n: int) -> void:
	for i in range(n): await process_frame

func shot(name: String) -> void:
	if not only.is_empty() and not name in only: return
	hud._refresh = 1.0
	RenderingServer.render_loop_enabled = true
	await frames(5)
	root.get_texture().get_image().save_jpg("%s/%s.jpg" % [out, name], 0.9)
	RenderingServer.render_loop_enabled = false
	print("shot ", name)
	only.erase(name)
	if only.is_empty() and ("storage" in OS.get_cmdline_user_args() or "rules" in OS.get_cmdline_user_args() or "sea" in OS.get_cmdline_user_args()): quit(0)

func look(at: Vector3, dist: float) -> void:
	w.cam_focus = at
	w.cam_dist = dist
	w.cam_dist_target = dist
	await frames(12)

func point_at(at: Vector3) -> void:
	Input.warp_mouse(w.camera.unproject_position(at))
	var move := InputEventMouseMotion.new()
	move.position = w.camera.unproject_position(at)
	root.push_input(move)
	await frames(6)
	w.hud.strategic._refresh()

func _run() -> void:
	seed(4)
	for a in OS.get_cmdline_user_args():
		if a == "storage": only = ["8-storage", "9-choose-a-place"]   # (just the Storage pictures)
		elif a == "rules": only = ["3-missiles", "5-strike-this"]
		elif a == "sea": only = ["3-missiles"]   # (China: what her ships fire)
		else: out = a
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	set_meta("match_config", {"map": "island", "players": 4, "nation": preload("res://scripts/factions.gd").IDS.find("china") if "sea" in OS.get_cmdline_user_args() else 0, "style": "standard", "fog": false, "opening": "light", "country": true, "progression": false})
	change_scene_to_file("res://world.tscn")
	for i in range(15000):
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true: break
	RenderingServer.render_loop_enabled = false
	w = current_scene
	w.start_match("normal")
	if w.menu != null and w.menu.get("_root") != null: w.menu.close()
	hud = w.hud
	hud.show()
	w.edge_scroll = false
	Kit.quiet(w, ["levels", "support", "defcon", "sitrep", "wmd"])
	if is_instance_valid(hud._guide): hud._guide.close()
	hud.close_windows()
	await create_timer(3.0).timeout
	var home: Vector3 = w.start
	await look(home, 95.0)
	hud.toggle_panel("ordnance", true)
	await frames(8)
	await shot("1-no-missiles-yet")
	preload("res://scripts/cheats.gd").everything(w)
	hud._show_side("")
	var spot := home
	for ring in range(4, 20):
		for k in range(8):
			var p: Vector3 = home + Vector3(cos(k * PI / 4.0), 0, sin(k * PI / 4.0)) * ring * 8.0
			if spot == home and w.open_ground(p) and w.buildings.all(func(b): return b.root.position.distance_to(p) > 30.0): spot = p
	await look(home, 330.0)
	w.begin_placement("samSite")
	w.ghost.position = spot
	w.place_anchor = Vector2.ZERO   # (the mouse of this machine must not move it)
	await frames(10)
	await shot("2-placing-a-battery")
	w.cancel_placement()
	var silo: Dictionary = w.place_building("missileSilo", spot, 0, true)
	var depot: Dictionary = w.place_building("ammoDepot", spot + Vector3(-34, 0, 20), 0, true)
	silo.supplied = true
	depot.supplied = true
	for key in w.missiles.stock: w.missiles.stock[key] = 0
	for b in w.buildings: b.erase("payloads")
	depot.payload_owner = 0
	depot.payloads = {"hypersonic": 2}
	w.missiles.stock.tactical = 0
	if "sea" in OS.get_cmdline_user_args(): w.missiles._manifest(depot)["nuke"] = 1
	w.missiles.stock.cruise = 2
	if w.missiles.stock.has("ballistic"): w.missiles.stock.ballistic = 0
	w.missiles.stock.antiShip = 0
	w.diplomacy.declare_war(0, 1)
	var foe: Dictionary = w.buildings.filter(func(b): return b.owner == 1 and b.key == "hq")[0]
	await look(home, 95.0)
	hud.toggle_panel("ordnance", true)
	await frames(8)
	await shot("3-missiles")
	hud._panels.ordnance_tab = "produce"
	hud.refresh_side()
	await frames(8)
	await shot("4-produce")
	hud._panels.ordnance_tab = "platforms"
	w.missiles.place_from_reserve("cruise", silo)
	w.missiles.place_from_reserve("cruise", depot)
	hud.refresh_side()
	await frames(8)
	await shot("8-storage")
	w.begin_reserve_transfer("cruise")
	hud.refresh_side()
	await frames(8)
	await shot("9-choose-a-place")
	w.cancel_payload_transfer()
	for b in [silo, depot]: w.missiles.return_to_reserve(b, "cruise")
	hud.open_strike(foe)
	await frames(8)
	await shot("5-strike-this")
	hud._show_side("")
	w.begin_missile("cruise")
	w.look_for_targets("cruise")
	await look(w.cam_focus, w.cam_dist_target)
	await point_at(foe.root.position)
	await shot("6-aiming")
	w.cancel_missile()
	w.map.nations[0].missile_km = {"tactical": 1600.0}
	foe = w.buildings.filter(func(b): return b.owner == 1 and b.built and not b.key in ["hq", "cityCenter", "villageCenter", "cityHall"])[0]
	w.strike("tactical", foe.root.position, 2, null, str(foe.def.name))
	await look(foe.root.position, 110.0)
	w.select_building(foe)
	hud._selected = foe
	hud._update_panel()
	await frames(8)
	await shot("7-loading-and-enemy-card")
	quit()

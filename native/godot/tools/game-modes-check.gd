extends SceneTree
## Defence and front line matches (game_modes.gd). `-- shots` keeps pictures in build/.
var passed := 0
var failed := 0
var w: Node = null
var shots := false

func ok(cond: bool, msg: String) -> void:
	if cond: passed += 1
	else: failed += 1
	print(("ok   " if cond else "FAIL ") + msg)

func _initialize() -> void:
	shots = "shots" in OS.get_cmdline_user_args()
	call_deferred("_run")

func ticks(n: int) -> void:
	for i in range(n): await physics_frame

func shot(name: String, at: Vector3, dist: float) -> void:
	if not shots: return
	w.cam_focus = at
	w.cam_dist = dist
	w.cam_dist_target = dist
	RenderingServer.render_loop_enabled = true
	for i in range(25): await process_frame
	root.get_texture().get_image().save_png("res://build/%s.png" % name)
	RenderingServer.render_loop_enabled = false

func open(style: String) -> void:
	set_meta("match_config", w_config(style))
	w = null
	RenderingServer.render_loop_enabled = true
	if current_scene == null: change_scene_to_file("res://world.tscn")
	else:
		current_scene.name = "Old"
		reload_current_scene()
	for _i in range(60000):
		await process_frame
		if current_scene != null and current_scene.name != "Old" and current_scene.get("nav_ready") == true and current_scene.get("menu") != null:
			w = current_scene
			break
	w.start_match("normal")
	if w.menu.get("_root") != null: w.menu._root.hide()
	paused = false
	if shots: RenderingServer.render_loop_enabled = false
	await ticks(3)

func w_config(style: String) -> Dictionary:
	return {"map": "island", "players": 2, "nation": 0, "style": style, "pace": 1.0, "opening": "light", "progression": true, "fog": false}

func _run() -> void:
	seed(5)
	if "frontline" in OS.get_cmdline_user_args():
		await _frontline()
		return
	await open("defence")
	var m = w.modes
	ok(m.active() and m.style == "defence", "a defence match starts")
	ok(not w.match_config.has("progression") and not w.match_config.has("opening"), "with an army and no era ladder")
	ok(m.origins.size() >= 1, "waves can walk in (%d sides)" % m.origins.size())
	ok(w.diplomacy.at_war(0, m.enemy), "the enemy is at war with you")
	ok(m.force(9).size() > m.force(1).size(), "waves grow")
	await shot("mode-defence-prepare", w.ai.hq(0).root.position, 90.0)
	m.call_wave()
	await ticks(40)
	ok(m.wave == 1 and m.alive().size() > 3, "the first wave comes when called (%d units)" % m.alive().size())
	var raider: Dictionary = m.alive()[0]
	var was: float = raider.node.position.distance_to(w.ai.hq(0).root.position)
	ok(not w.ai.available(raider), "its units are not the rival's to use elsewhere")
	await ticks(30 * 8)
	ok(raider.dead or raider.node.position.distance_to(w.ai.hq(0).root.position) < was - 5.0, "and marches on the capital")
	await shot("mode-defence-wave", raider.node.position, 60.0)
	var file = JSON.parse_string(JSON.stringify(w.saves.capture()))
	var count: int = m.alive().size()
	w.saves.restore(file)
	ok(w.modes.wave == 1 and w.modes.fighting > 0.0 and w.modes.alive().size() == count, "a save keeps the wave")
	m = w.modes
	var cash: float = w.economy.res.money
	for u in m.alive(): w.convoys.Future.stow(w, u)
	await ticks(20)
	ok(m.fighting == 0.0 and m.countdown > 30.0 and w.economy.res.money > cash + 400.0, "beating it pays, and gives time to rebuild")
	m.wave = m.WAVES - 1
	m.call_wave()
	await ticks(20)
	for u in m.alive(): w.convoys.Future.stow(w, u)
	await ticks(20)
	ok(w.game_over == "victory", "holding through the last wave wins")

	await _frontline()

func _frontline() -> void:
	await open("frontline")
	var m = w.modes
	ok(m.active() and m.sectors.size() == 7, "a front line match has seven sectors")
	if not m.active():
		quit(1)
		return
	ok(m.held(0) == 3 and m.held(m.enemy) == 3 and m.next_for(0) == 3, "and begins in the middle")
	for u in w.units: w.convoys.Future.stow(w, u)
	m.push_in = 9999.0
	m.relief_in = 9999.0
	await shot("mode-frontline", m.sectors[3].at, 120.0)
	var squad := []
	for i in range(4): squad.append(w.spawn_unit("tank", m._free_spot(m.sectors[4].at, i), 0))
	await ticks(30 * 8)
	ok(m.sectors[4].progress == 0.0, "a sector behind the line cannot be taken")
	for i in range(4): w.place_on_ground(squad[i], m._free_spot(m.sectors[3].at, i))
	await ticks(30 * 8)
	ok(m.sectors[3].progress > 0.1 and m.sectors[3].by == 0, "the one at the front can")
	await shot("mode-frontline-taking", m.sectors[3].at, 80.0)
	await ticks(30 * int(m.TAKE))
	ok(int(m.sectors[3].owner) == 0 and m.held(0) == 4, "the line moves forward")
	var file = JSON.parse_string(JSON.stringify(w.saves.capture()))
	w.saves.restore(file)
	m = w.modes
	ok(m.held(0) == 4 and m.held(m.enemy) == 3, "a save keeps the line")
	var there: int = w.units.filter(func(u): return u.owner == m.enemy).size()
	m.relieve(m.enemy)
	ok(w.units.filter(func(u): return u.owner == m.enemy).size() > there, "reinforcements reach the front")
	ok(w.units.any(func(u): return u.owner == m.enemy and u.node.position.distance_to(m.sectors[4].at) < 45.0), "and hold the sector behind the lost one")
	for i in range(6): w.spawn_unit("tank", m._free_spot(m.sectors[5].at, i), m.enemy)
	var gone: Array = m.push()
	ok(gone.size() >= 4 and gone.all(func(u): return u.target != null and u.target.distance_to(m.sectors[3].at) < 45.0), "the enemy pushes for the sector it lost")
	for u in w.units: w.convoys.Future.stow(w, u)
	for i in range(3):
		m._take(4 + i, 0)
	ok(w.game_over == "victory", "holding every sector wins")
	print("GAME_MODES %s (%d ok, %d failed)" % ["PASS" if failed == 0 else "FAIL", passed, failed])
	quit(0 if failed == 0 else 1)

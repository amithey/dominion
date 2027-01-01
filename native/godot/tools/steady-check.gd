extends SceneTree
## Nothing on the screen flickers: every window stands open for some seconds of play, and each drawn frame is compared with the
## one before (CLEAN-SCREEN-2027-01-01.md). Counted: frames where the window jumps and comes back, where its list loses its
## place, where it is empty, and how often its buttons are thrown away and made again under the mouse.
##   godot --headless --path . --script res://tools/steady-check.gd [-- name...]
const Kit := preload("res://tools/test_kit.gd")
const SECONDS := 4.0
var w: Node
var hud: Node
var bad := 0
var only: Array = []

func _initialize() -> void: call_deferred("_run")

func frames(n: int) -> void:
	for i in range(n): await process_frame

func scrolls(panel: Control) -> Array:
	return panel.find_children("*", "ScrollContainer", true, false).filter(func(s): return s.is_visible_in_tree())

## Where everything inside stands: a frame in which the rows are laid out otherwise than before and after is a flicker.
func inside(panel: Control) -> Array:
	var out: Array = []
	for s in scrolls(panel):
		var body: Control = s.get_child(0)
		out.append(body.size.round())
		for c in body.get_children().slice(0, 12):
			if c is Control and c.visible: out.append(Rect2(c.position.round(), c.size.round()))
	return out

func buttons(panel: Control) -> Array:
	return panel.find_children("*", "BaseButton", true, false).filter(func(b): return b.is_visible_in_tree()).map(func(b): return b.get_instance_id())

func watch(name: String, panel: Callable, open: Callable, dist := 95.0) -> void:
	if not only.is_empty() and not name in only: return
	hud.close_windows()
	if w.cam_dist != dist:
		w.cam_dist = dist
		w.cam_dist_target = dist
		await frames(30)
	open.call()
	await frames(25)
	var p: Control = panel.call()
	if p == null or not p.is_visible_in_tree():
		print("  ?   %-22s is not on the screen" % name)
		return
	for s in scrolls(p):
		var bar: VScrollBar = s.get_v_scroll_bar()
		s.scroll_vertical = int((bar.max_value - bar.page) * 0.6)
	await frames(6)
	# (a list whose end moved away may scroll a little)
	var rects: Array = []
	var places: Array = []
	var bodies: Array = []
	var gone := 0
	var made := 0
	var ids: Array = buttons(p)
	var ticks: int = int(SECONDS * 60.0)
	for i in range(ticks):
		await process_frame
		if not is_instance_valid(p) or not p.is_visible_in_tree():
			gone += 1
			continue
		rects.append(Rect2(p.get_global_rect().position.round(), p.get_global_rect().size.round()))
		places.append(scrolls(p).map(func(s): return s.scroll_vertical))
		bodies.append(inside(p))
		var now: Array = buttons(p)
		if now != ids:
			var fresh: int = now.filter(func(b): return not b in ids).size()
			if fresh > 0 and fresh >= now.size() * 0.5: made += 1
			ids = now
	var jumps := 0
	var slips := 0
	var blinks := 0
	for i in range(1, rects.size()):
		if rects[i] != rects[i - 1]: jumps += 1
		if i >= 2 and bodies[i] == bodies[i - 2] and bodies[i] != bodies[i - 1]: blinks += 1
		if i >= 3 and bodies[i] == bodies[i - 3] and bodies[i - 1] == bodies[i - 2] and bodies[i] != bodies[i - 1]: blinks += 1
		if places[i] != places[i - 1] and places[i].size() == places[i - 1].size(): slips += 1
	var fails: bool = jumps > 2 or slips > 2 or blinks > 0 or gone > 0 or made > 2
	if fails: bad += 1
	print("  %s %-22s jumps %d, blinks %d, list moves %d, gone %d, rebuilt %d in %.0f s" % ["BAD " if fails else "ok  ", name, jumps, blinks, slips, gone, made, SECONDS])

func _run() -> void:
	seed(4)
	only = Array(OS.get_cmdline_user_args())
	set_meta("match_config", {"map": "island", "players": 4, "nation": 0, "style": "standard", "fog": true, "opening": "light", "country": true, "progression": true})
	change_scene_to_file("res://world.tscn")
	for i in range(15000):
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true: break
	w = current_scene
	w.start_match("normal")
	if w.menu != null and w.menu.get("_root") != null: w.menu.close()
	hud = w.hud
	hud.show()
	w.edge_scroll = false
	w.all_screens = true
	if is_instance_valid(hud._guide): hud._guide.close()
	Kit.quiet(w, ["levels", "support", "defcon", "sitrep"])
	Engine.max_fps = 60
	await create_timer(2.0).timeout
	w.cam_focus = w.start
	w.set_speed(4.0)   # as busy as a match gets
	var win := func(): return hud._win
	for m in ["market", "diplomacy", "territory", "defence", "works", "intel", "ordnance", "un"]:
		await watch(m, win, func(): hud.toggle_panel(m, true))
	w.missions.strike(2)
	w.accords.convene(1, "seas")
	for tab in ["blocs", "peace"]: await watch("diplomacy, " + tab, win, func(): hud.needs.open_peace(tab))
	hud._panels.diplomacy_tab = "nations"
	hud._show_side("")
	await watch("build", func(): return hud._prod, func(): hud.set_production_open(true))
	await watch("cabinet", func(): return hud._cabinet, func(): hud.toggle_cabinet())
	await watch("research", func(): return hud._rs, func(): hud.toggle_research())
	await watch("log", func(): return hud._log_box, func(): hud.toggle_log())
	hud.close_windows()
	await watch("contact", func(): return hud._diplomatic_contact_screen, func(): hud.open_diplomatic_contact(1))
	if hud._diplomatic_contact_screen != null: hud._diplomatic_contact_screen.hide()
	var hall = w.towns.halls().filter(func(b): return b.owner == 0)[0]
	await watch("town, battle", func(): return hud._sel, func(): w.select_building(hall))
	await watch("town list, battle", func(): return hud._prod, func(): w.select_building(hall))
	await watch("town, region", func(): return hud.zoom_ui.theatre.place, func(): w.select_building(hall), 330.0)
	w.select_building(null)
	var men: Array = [w.spawn_unit("tank", w.start + Vector3(30, 0, 30), 0), w.spawn_unit("soldier", w.start + Vector3(36, 0, 30), 0)]
	var choose := func(): for u in w.units: u.selected = u in men
	await watch("units, battle", func(): return hud._sel, choose)
	await watch("orders, battle", func(): return hud.zoom_ui.battle.bar, choose)
	for u in w.units: u.selected = false
	await watch("squads", func(): return hud.zoom_ui.battle.roster, func(): hud.zoom_ui.battle.roster.fold(false))
	await watch("divisions", func(): return hud.zoom_ui.theatre.order_of_battle, func(): pass, 330.0)
	for page in hud.zoom_ui.state.PAGES:
		await watch("government " + page, func(): return hud.zoom_ui.state.desk, func(): hud.zoom_ui.state.page = page, w.max_zoom())
	await watch("world affairs", func(): return w.world_view._panel, func(): w.world_view.pick_nation(-1), w.max_zoom())
	for f in hud.zoom_ui.state.DOSSIER:
		await watch("dossier " + f, func(): return w.world_view._panel, func():
			w.world_view.pick_nation(1)
			hud.zoom_ui.state.file = f, w.max_zoom())
	print("Steady screen: %s" % ("PASS" if bad == 0 else "%d windows flicker" % bad))
	quit(0 if bad == 0 else 1)

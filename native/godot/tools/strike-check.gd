extends SceneTree
## The one-step strike (strikes.gd, the Missiles window, strategic_strip.gd, site_reach.gd) and the longer ranges: choose a weapon
## and a target, and the rest is seen to. Half a minute.
const Scale := preload("res://scripts/real_scale.gd")
const Site := preload("res://scripts/site_reach.gd")
var w: Node
var ms: Node
var passed := 0
var errors: Array[String] = []
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	print("ok " if ok else "FAIL ", label)
	if ok: passed += 1
	else: errors.append(label)
func step(seconds: float) -> void:
	for i in range(int(seconds * 10.0)):
		w.game_time += 0.1
		ms._physics_process(0.1)
func buttons(text: String) -> Array:
	return w.hud._side_rows.find_children("*", "Button", true, false).filter(func(b): return b.text == text)
func words() -> String:
	return "\n".join(PackedStringArray(w.hud._side_rows.find_children("*", "Label", true, false).map(func(l): return l.text)))

func run() -> void:
	change_scene_to_file("res://world.tscn")
	for i in range(4000):
		await process_frame
		if current_scene != null and current_scene.get("menu") != null and current_scene.get("nav_ready") == true:
			w = current_scene
			break
	if w.menu.get("_root") == null: w.menu.setup(w)
	seed(20261229)
	w.start_match("easy")
	w.menu._root.hide()
	ms = w.missiles
	w.set_physics_process(false)
	ms.set_physics_process(false)
	w.economy.grant_test_resources()
	w.map.nations[0].id = "usa"

	# ---- the scale
	check(Scale.metres(500.0) > 330.0 and Scale.metres(1600.0) > 690.0 and Scale.metres(40.0) < 72.0, "500 km is %d m, 1,600 km %d m, and 40 km still %d m" % [Scale.metres(500.0), Scale.metres(1600.0), Scale.metres(40.0)])
	var even := true
	for km in [2.0, 39.0, 41.0, 300.0, 5000.0]: even = even and absf(Scale.km(Scale.metres(km)) - km) < km * 0.001
	check(even and Scale.metres(40.1) > Scale.metres(39.9), "metres and kilometres go both ways, over the bend too")

	# ---- nothing yet
	var home: Vector3 = w.start
	w.hud.toggle_panel("ordnance", true)
	check(words().contains("You have no missiles yet") and words().contains("Build a Missile Silo"), "with nothing in store the window says what to do, in order")
	w.hud._show_side("")
	w.match_config["progression"] = true
	w.hud.openings.reset()
	w.hud.toggle_panel("ordnance")
	check(w.hud.side_mode == "" and not w.hud.openings.open("missile"), "the screen is not in the rail before a silo is within reach")

	# ---- where to put it
	var rings: Array = Site.rings(w, "missileSilo")
	check(rings.size() == 1 and rings[0].km >= 500.0, "placing a silo shows how far its best missile reaches (%s, %s)" % [rings[0].what, Scale.text(rings[0].km)])
	var said := Site.words(w, "missileSilo", home).replace("\n", " ")
	check(said.contains("reaches") and said.contains("rival capital") or said.contains("capital"), "and which rivals that takes in: %s" % said)
	check(Site.words(w, "samSite", home).contains("of your towns") and Site.rings(w, "samSite").size() == 2, "a battery: %s" % Site.words(w, "samSite", home))
	check(Site.words(w, "airfield", home).contains("flies out"), "an airfield: %s" % Site.words(w, "airfield", home))

	var silo: Dictionary = w.place_building("missileSilo", home + Vector3(40, 0, 40), 0, true)
	var depot: Dictionary = w.place_building("ammoDepot", home + Vector3(-40, 0, 40), 0, true)
	silo.supplied = true
	depot.supplied = true
	w.map.nations[0].missiles = ["tactical", "cruise", "ballistic"]
	preload("res://scripts/cheats.gd").everything(w)
	for key in ms.stock: ms.stock[key] = 0
	silo.payloads = {}
	depot.payloads = {}
	silo.payload_owner = 0
	depot.payload_owner = 0
	w.diplomacy.declare_war(0, 1)
	var foe: Dictionary = w.buildings.filter(func(b): return b.owner == 1 and b.key == "hq")[0]
	foe.seen = true
	foe.hp = 1.0e7
	foe.max_hp = 1.0e7
	for id in range(1, w.map.nations.size()): w.map.nations[id].erase("missile_km")
	var goal: Vector3 = foe.root.position
	w.map.nations[0].missile_km = {"tactical": 20000.0}

	# ---- a warhead in a depot: one order loads it and fires it
	depot.payloads = {"tactical": 2}
	var plan: Dictionary = ms.strikes.plan("tactical", goal)
	check(int(plan.now) == 0 and int(plan.later) == 2 and plan.wait > 1.0, "a missile in a depot can be fired after loading (%d in %.0f s)" % [plan.later, plan.wait])
	w.begin_missile("tactical")
	check(w.missile_aim == "tactical", "it can be aimed at once, before it is on a launcher")
	w.cancel_missile()
	w.strike("tactical", goal, 2, null, "Headquarters")
	check(ms.strikes.orders.size() == 1 and int(ms.strikes.orders[0].left) == 2 and ms.transfers.size() >= 1, "the order stands and the missiles are on the road")
	var saved = JSON.parse_string(JSON.stringify(ms.strikes.capture()))
	ms.strikes.restore(saved)
	check(ms.strikes.orders.size() == 1 and ms.strikes.orders[0].target.distance_to(goal) < 0.1 and int(ms.strikes.orders[0].left) == 2, "it is saved and loaded")
	w.hud.strategic._refresh()
	check(w.hud.strategic._lines.keys().any(func(k): return str(k).begins_with("wait:")), "the strip shows it, with a way to call it off")
	var flew := 0
	for i in range(900):
		var before: int = ms.flying.size()
		step(0.1)
		if ms.flying.size() > before: flew += ms.flying.size() - before
		if ms.strikes.orders.is_empty(): break
	check(flew == 2 and ms.strikes.orders.is_empty(), "both leave by themselves (%d)" % flew)
	check(ms.strikes.stored("tactical") == 0, "and the store is empty")

	# ---- called off, and peace
	depot.payloads = {"tactical": 1}
	ms.strikes.order("tactical", goal, 1)
	check(ms.strikes.orders.size() == 1, "another one loading")
	ms.strikes.call_off(ms.strikes.orders[0])
	step(60.0)
	check(ms.strikes.stored("tactical") == 1 and ms.strikes.orders.is_empty(), "called off, it stays in store")
	silo.payloads = {}
	depot.payloads = {"tactical": 1}
	ms.strikes.order("tactical", goal, 1)
	w.diplomacy.war[0][1] = false
	w.diplomacy.war[1][0] = false
	w.engagement.operations.clear()
	step(60.0)
	check(ms.strikes.orders.is_empty() and ms.strikes.stored("tactical") == 1, "peace in the meantime: it is not fired")
	w.diplomacy.war[0][1] = true
	w.diplomacy.war[1][0] = true

	# ---- too far is said in words
	w.map.nations[0].missile_km = {"tactical": 5.0, "cruise": 20000.0}
	plan = ms.strikes.plan("tactical", goal)
	check(plan.far and plan.why.contains("Too far") and plan.why.contains("5 km"), "too far: %s" % plan.why)
	var strip: Node = w.hud.strategic
	check(strip.verdict("tactical", goal, plan)[0].contains("TOO FAR"), "and the strip says so")

	# ---- the window with a target
	depot.payloads = {}
	silo.payloads = {}
	ms.stock.cruise = 5
	w.hud.open_strike(foe)
	check(words().contains("Target: ") and words().contains("BEST CHOICE"), "the window names the target and the best weapon")
	var fire := buttons("×4")
	check(not fire.is_empty(), "it offers one, two or four")
	if not fire.is_empty(): fire[0].pressed.emit()
	check(ms.stock.cruise == 1 and ms.flying.size() >= 4, "one press sends four (%d left, %d in the air)" % [ms.stock.cruise, ms.flying.size()])
	w.hud.toggle_panel("ordnance", true)
	w.hud._panels.strike_target = null
	w.hud.refresh_side()
	var pick := buttons("Choose target").filter(func(b): return not b.disabled)
	check(not pick.is_empty(), "without a target every weapon has one button")
	if not pick.is_empty(): pick[0].pressed.emit()
	check(w.missile_aim == "cruise", "which arms it (%s)" % w.missile_aim)
	strip._refresh()
	check(strip._targets.any(func(t): return is_same(t[0], foe) and t[1]), "the enemy buildings it reaches are marked")
	w.cancel_missile()
	for tab in ["produce", "platforms", "transfers"]:
		w.hud._panels.ordnance_tab = tab
		w.hud.refresh_side()
	check(w.hud._side_rows.get_child_count() > 0, "the other tabs draw")
	w.hud._panels.ordnance_tab = "warheads"
	w.hud._show_side("")
	w.hud.openings.update(2.0)
	check(w.hud._screen_buttons.missile.visible, "the rail shows Missiles now")

	# ---- a conventional missile kept in a place of your choosing
	depot.payloads = {}
	silo.payloads = {}
	for key in ms.stock: ms.stock[key] = 0
	ms.stock.cruise = 3
	w.map.nations[0].missile_km = {"cruise": 20000.0, "tactical": 20000.0}
	check(ms.placed("cruise") == 0 and ms.stored("conventional", true) == 3, "three cruise missiles in the shared reserve")
	w.hud._panels.ordnance_tab = "platforms"
	w.hud._show_side("")
	w.hud.toggle_panel("ordnance", true)
	w.hud._panels.ordnance_tab = "platforms"
	w.hud.refresh_side()
	var choose := buttons("Choose place").filter(func(b): return not b.disabled)
	check(words().contains("Shared reserve") and choose.size() == 1, "Storage shows the reserve, with a choice of place")
	if not choose.is_empty(): choose[0].pressed.emit()
	check(w.payload_pick.get("reserve", false) and ms.stock.cruise == 3 and words().contains("Where should the"), "choosing moves nothing yet")
	w.cancel_payload_transfer()
	check(ms.stock.cruise == 3 and ms.transfers.is_empty() and ms.placed("cruise") == 0, "and it can be called off")
	check(ms.place_from_reserve("cruise", depot) == "" and ms.place_from_reserve("cruise", silo) == "" and ms.local_count(depot, "cruise") == 1 and ms.local_count(silo, "cruise") == 1 and ms.stock.cruise == 1, "one waits in the depot, one in the silo, one in the reserve")
	check(ms.strikes.stored("cruise") == 3 and ms.stored("conventional", true) == 1 and ms.stored("conventional") == 3 and ms.free_storage(depot) == 3, "all three count, only one of them takes room in the reserve")
	w.hud.refresh_side()
	check(not buttons("Fire from here").is_empty() and buttons("To reserve").size() == 2, "each has its buttons where it lies")
	var store = JSON.parse_string(JSON.stringify(ms.capture()))
	silo.payloads = {}
	depot.payloads = {}
	ms.restore(store)
	check(ms.local_count(depot, "cruise") == 1 and ms.local_count(silo, "cruise") == 1 and int(ms.stock.cruise) == 1, "each is where it was after saving and loading")
	check(ms.return_to_reserve(depot, "cruise") == "" and ms.stock.cruise == 2 and ms.placed("cruise") == 1, "back to the reserve")
	ms.flying.clear()
	w.strike("cruise", goal, 1, silo)
	check(ms.flying.size() == 1 and ms.local_count(silo, "cruise") == 0 and ms.stock.cruise == 2, "fired from the silo, it is the silo's own that goes")
	ms.stock.cruise = 0
	silo.payloads = {}
	depot.payloads = {"cruise": 2}
	plan = ms.strikes.plan("cruise", goal)
	check(int(plan.now) == 0 and int(plan.later) == 2, "with the reserve empty, those in the depot are loaded first (%d in %.0f s) %s" % [plan.later, plan.wait, plan.why])
	ms.flying.clear()
	w.strike("cruise", goal, 2)
	flew = 0
	for i in range(900):
		var before: int = ms.flying.size()
		step(0.1)
		flew += maxi(0, ms.flying.size() - before)
		if ms.strikes.orders.is_empty(): break
	check(flew == 2 and ms.strikes.stored("cruise") == 0, "and both leave by themselves (%d)" % flew)
	ms.stock.cruise = 2
	silo.payloads = {}
	depot.payloads = {"cruise": 1}
	plan = ms.strikes.plan("cruise", goal)
	check(int(plan.now) == 2 and int(plan.later) == 1, "reserve and depot together: %d now, %d after loading" % [plan.now, plan.later])
	silo.payloads = {"cruise": 4}
	check(ms.place_from_reserve("cruise", silo) != "" and ms.stock.cruise == 2, "a full place takes no more, and nothing is lost")
	silo.payloads = {}
	depot.payloads = {}
	w.hud._show_side("")

	# ---- two rules: an ordinary missile from any launcher, a strategic one only from where it lies
	var jet: Dictionary = w.spawn_unit("jet", home + Vector3(0, 0, 30), 0)
	var truck: Dictionary = w.spawn_unit("himars", home + Vector3(12, 0, 30), 0)
	var warship: Dictionary = w.spawn_unit("destroyer", w.water_near(home, 4000) if w.water_near(home, 4000) is Vector3 else home, 0)
	jet.air_state = "ready"
	ms.stock.cruise = 1
	ms.stock.tactical = 1
	ms.stock.ballistic = 1
	var can := func(key: String, u: Dictionary) -> bool: return ms.ready_platforms(key).any(func(p): return is_same(p, u))
	check(can.call("cruise", silo) and can.call("cruise", warship) and can.call("cruise", jet), "a cruise missile leaves from a silo, a warship or a jet")
	check(can.call("tactical", truck) and not can.call("cruise", truck) and not can.call("ballistic", jet) and can.call("ballistic", warship), "a tactical one from a rocket launcher in the field too; a ballistic one is too heavy for a jet")
	check(not can.call("tactical", depot), "a depot only stores")
	ms.flying.clear()
	check(not ms.launch_from("tactical", goal, 0, truck).has("error") and ms.flying.size() == 1 and ms.stock.tactical == 0, "and the truck fires it from where it stands")
	check(ms.local_weapon("hypersonic") and ms.local_weapon("nuke") and not ms.local_weapon("tactical") and not ms.local_weapon("cruise"), "nuclear and hypersonic ones are guarded, the others are not")
	w.map.nations[0].missiles = ["tactical", "cruise", "ballistic", "hypersonic"]
	w.map.nations[0].missile_km = {"hypersonic": 20000.0}
	silo.payloads = {}
	depot.payloads = {"hypersonic": 1}
	check(ms.ready_platforms("hypersonic").is_empty() and ms.launch_from("hypersonic", goal, 0).has("error"), "a hypersonic missile in a depot cannot be fired")
	plan = ms.strikes.plan("hypersonic", goal)
	check(int(plan.now) == 0 and int(plan.later) == 1 and ms.whereabouts("hypersonic").contains(ms.asset_name(depot)), "it must be moved to a launcher first (%s, %.0f s)" % [ms.whereabouts("hypersonic"), plan.wait])
	check(ms.start_transfer(depot, silo, "hypersonic") == "" and ms.launch_from("hypersonic", goal, 0).has("error"), "on the road it cannot be fired either")
	step(60.0)
	check(ms.local_count(silo, "hypersonic") == 1 and not ms.launch_from("hypersonic", goal, 0).has("error") and ms.local_count(silo, "hypersonic") == 0, "moved to the silo, it leaves from there")
	w.hud._panels.ordnance_tab = "warheads"
	silo.payloads = {"hypersonic": 1}
	ms.stock.cruise = 1
	w.hud.toggle_panel("ordnance", true)
	w.hud.refresh_side()
	check(words().contains("Ordinary missiles") and words().contains("Strategic weapons") and words().contains("Lies at:"), "the window keeps the two apart")
	w.hud._show_side("")
	var older: Dictionary = ms.capture()
	older.stock.hypersonic = 2
	ms.restore(JSON.parse_string(JSON.stringify(older)))
	check(int(ms.stock.hypersonic) == 0 and int(ms.unassigned.get("hypersonic", 0)) == 2, "a hypersonic missile in an older save waits for a place")

	# ---- a rival's building has the button
	w.select_building(foe)
	w.hud._selected = foe
	w.hud._fill_strike(foe)
	check(w.hud._launch_row.visible and w.hud._launch_row.get_child(0).text.begins_with("Missile strike"), "a rival's building offers a missile strike")
	print("STRIKE_CHECK %d passed, %d failed" % [passed, errors.size()])
	for e in errors: print("  FAILED: ", e)
	print("STRIKE_CHECK %s" % ("PASS" if errors.is_empty() else "FAIL"))
	quit(0 if errors.is_empty() else 1)

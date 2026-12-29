extends SceneTree
## Missiles and interceptors as in life (missile_data.gd, missile_paths.gd, interceptors.gd): real ranges by nation, launches
## refused beyond them, each kind's own way of flying, interceptors that fly to meet their target, magazines, the radar
## horizon, Iron Dome against rockets, and saving with interceptors in the air. About a minute.
const Data := preload("res://scripts/missile_data.gd")
const Paths := preload("res://scripts/missile_paths.gd")
const Modern := preload("res://scripts/modern_warfare.gd")
const DT := 1.0 / 30.0
var w: Node
var ms: Node
var passed := 0
var errors: Array[String] = []
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	print("ok " if ok else "FAIL ", label)
	if ok: passed += 1
	else: errors.append(label)
func step(n := 1) -> void:
	for i in range(n):
		w.game_time += DT
		ms._physics_process(DT)
		w.effects._physics_process(DT)
func clear() -> void:
	for m in ms.flying: m.node.queue_free()
	ms.flying.clear()
	ms.interceptors.clear()
	w.intercepts.clear()
	for u in w.units.duplicate():
		if u.key in Modern.RELOAD or u.key == "aaVehicle": w.kill(u)
	for b in w.buildings.duplicate():
		if b.key == "samSite" and not b.dead: w.destroy_building(b)
func ident(owner: int, id: String) -> void:
	w.map.nations[owner].id = id
func ready(d: Dictionary) -> void:
	d.intercept_ready = 0.0
	d.aa_reload = 0.0
	d.erase("rounds")

func run() -> void:
	change_scene_to_file("res://world.tscn")
	for i in range(4000):
		await process_frame
		if current_scene != null and current_scene.get("menu") != null and current_scene.get("nav_ready") == true:
			w = current_scene
			break
	if w.menu.get("_root") == null: w.menu.setup(w)
	seed(20261226)
	w.start_match("easy")
	w.staff.asleep = true   # (whom the rivals appointed is chance: high_command.gd)
	w.menu._root.hide()
	ms = w.missiles
	w.set_physics_process(false)
	w.effects.set_physics_process(false)
	ms.set_physics_process(false)
	w.economy.grant_test_resources()
	for n in w.ai.nations: n.money = 1.0e7
	w.diplomacy.declare_war(0, 1)
	for b in w.buildings: b.hp = 1.0e9   # (a hundred missiles are fired at the capital below)
	var was0: String = str(w.map.nations[0].get("id", ""))

	# ---- the tables
	var bad := []
	for key in ms.types():
		if not Data.MISSILES.has(key) and not key in Data.GRAVITY: bad.append(key)
	check(bad.is_empty(), "every missile has a real range %s" % str(bad))
	bad.clear()
	for key in Data.MISSILES:
		var row: Dictionary = Data.MISSILES[key]
		for path in [row.get("path", "cruise")] + row.get("at", {}).values().map(func(v): return v[0]):
			if not Paths.LOOK.has(path): bad.append(key)
	for path in Paths.LOOK:
		for body in [Paths.LOOK[path].body, Paths.LOOK[path].get("after", "asm"), Paths.LOOK[path].get("stage", "asm")]:
			if not ms.Ordnance.BODIES.has(body): bad.append(body)
	check(bad.is_empty(), "every way of flying has its look %s" % str(bad))
	ident(0, "usa")
	var tomahawk := Data.reach(w, 0, "cruise")
	ident(0, "germany")
	check(tomahawk > Data.reach(w, 0, "cruise") * 1.4, "a Tomahawk (%.0f m) outranges a Taurus (%.0f m)" % [tomahawk, Data.reach(w, 0, "cruise")])
	ident(0, "india")
	check(Data.path_of(w, 0, "cruise") == "fast" and Data.speed_of(w, 0, "cruise") > 45.0, "India's cruise missile is the supersonic BrahMos")
	check(is_inf(Data.reach(w, 0, "nuke")), "an intercontinental missile reaches anywhere")
	ident(0, "usa")

	# ---- a launch beyond the range is refused
	var home: Vector3 = w.start
	var silo: Dictionary = {}
	for k in range(24):
		var spot = w.test_site("missileSilo", home + Vector3.FORWARD.rotated(Vector3.UP, k * 0.7) * (40.0 + k * 3.0))
		if spot != null:
			silo = w.place_building("missileSilo", spot, 0, true)
			break
	w.research.progress["precisionStrikes"] = {"stage": 3, "work": 0.0, "paid": true}
	w.research._recompute()
	for key in ms.types():
		var need: String = ms.def_of(key).get("needsDiscovery", "")
		if need != "" and w.research.progress.has(need): w.research.progress[need].stage = 3
	w.research._recompute()
	silo.payloads = {"tactical": 2}
	silo.payload_owner = 0
	var reach := Data.reach(w, 0, "tactical")
	var far: Vector3 = silo.root.position + Vector3(reach + 20.0, 0, 0)
	var near: Vector3 = silo.root.position + Vector3(reach - 20.0, 0, 0)
	var said: Dictionary = ms.launch_from("tactical", far, 0, silo)
	check(str(said.get("error", "")).contains("reaches 500 km") and ms.local_count(silo, "tactical") == 2, "beyond its 500 km a PrSM is not fired (%s)" % str(said.get("error", "fired")))
	said = ms.launch_from("tactical", near, 0, silo)
	check(not said.has("error") and ms.flying.size() == 1, "within it, it is %s" % str(said.get("error", "")))
	clear()

	# ---- how each kind flies
	var from: Vector3 = home + Vector3.UP * 3.0
	for path in Paths.LOOK:
		var key: String = {"cruise": "cruise", "skim": "antiShip", "fast": "brahmos", "loft": "antiRadar", "lob": "thermobaricMissile", "quasi": "tactical", "ballistic": "ballistic", "glide": "hypersonic"}[path]
		ident(0, "iran" if path == "ballistic" else "usa")
		var m: Dictionary = ms.fly(key, from, home + Vector3(170, 0, 60), 0)
		check(m.path == path, "%s flies as %s" % [key, path])
		var lowest := INF
		var top := 0.0
		var middle := 0.0
		var jump := 0.0
		var last: Vector3 = from
		for i in range(101):
			var p: Vector3 = ms.position_at(m, i / 100.0)
			if i > 4 and i < 97: lowest = minf(lowest, p.y - Paths.ground(w, p.x, p.z))
			top = maxf(top, p.y - m.to.y)
			if i == 50: middle = p.y - Paths.ground(w, p.x, p.z)
			jump = maxf(jump, p.distance_to(last))
			last = p
		check(last.distance_to(m.to) < 0.6 and ms.position_at(m, 0.0).distance_to(from) < 0.6 and lowest > 0.3 and jump < 14.0, "%s: from launcher to target, clear of the ground (lowest %.1f m, top %.0f m, biggest step %.1f m)" % [path, lowest, top, jump])
		if path in ["cruise", "skim"]: check(middle < 22.0, "%s stays low (%.0f m)" % [path, middle])
		if path == "ballistic": check(top > 55.0, "a ballistic missile climbs out of the air (%.0f m)" % top)
		if path == "glide": check(middle > 30.0 and middle < 75.0, "a glider keeps to the edge of the air (%.0f m)" % middle)
		var t := 0.0
		while ms.is_flying(m) and t < 25.0:
			step()
			t += DT
		check(t < 14.0 and t > 1.5, "%s arrives after %.1f s" % [path, t])
	step(150)
	check(ms._spent.is_empty(), "the boosters that fell away are gone")
	clear()

	# ---- interceptors fly
	ident(0, "usa")
	var field: Vector3 = w.land_point(home + Vector3(30, 0, 10), 30.0)
	var battery: Dictionary = w.spawn_unit("samLauncher", field, 0)
	var kills := 0
	var seen_flying := false
	for i in range(60):
		ready(battery)
		var m: Dictionary = ms.fly("cruise", home + Vector3(190, 3, 0), home, 1)
		while ms.is_flying(m):
			step()
			if ms.interceptors.shots.size() > 0:
				seen_flying = true
		if w.intercepts.any(func(t): return t.hit): kills += 1
		w.intercepts.clear()
		step(10)
	var odds := Modern.intercept_chance(w, "samLauncher", {"type": "cruise", "owner": 1}, 0)
	check(seen_flying, "an interceptor is seen on its way before anything is destroyed")
	check(absf(kills / 60.0 - odds) < 0.2, "over 60 cruise missiles the battery keeps its published odds (%.2f against %.2f)" % [kills / 60.0, odds])
	ready(battery)
	battery.rounds = 0
	battery.rounds_at = w.game_time + 100.0
	var passing: Dictionary = ms.fly("cruise", home + Vector3(190, 3, 0), home, 1)
	while ms.is_flying(passing): step()
	check(w.intercepts.is_empty(), "an empty battery fires nothing")
	clear()
	var site_reach := Data.defence_reach(w, 0, "samLauncher", "aircraft")
	check(Data.defence_reach(w, 0, "samLauncher", "cruise") < site_reach * 0.7 and is_equal_approx(Data.defence_reach(w, 0, "samLauncher", "cruise", true), site_reach), "a low cruise missile is seen from 40 km, or from afar with a flying radar")

	# ---- out of the atmosphere, and terminal only
	var first := {}
	for kind in ["samLauncher", "abmLauncher"]:
		battery = w.spawn_unit(kind, field, 0)
		var shares := []
		for i in range(12):
			ready(battery)
			ident(1, "iran")
			var m: Dictionary = ms.fly("ballistic", home + Vector3(260, 3, 0), home, 1)
			while ms.is_flying(m) and ms.interceptors.shots.is_empty(): step()
			if not ms.interceptors.shots.is_empty():
				var s: Dictionary = ms.interceptors.shots[0]
				shares.append(ms.share(m, m.t + s.dur - s.t))
			while ms.is_flying(m): step()
			step(20)
		first[kind] = shares.min() if not shares.is_empty() else 1.0
		check(shares.size() >= 10, "%s engages ballistic missiles (%d of 12)" % [kind, shares.size()])
		clear()
	check(first.samLauncher >= 0.55 and first.abmLauncher < first.samLauncher, "THAAD meets the warhead high up, Patriot only as it falls (%.2f and %.2f of the way)" % [first.abmLauncher, first.samLauncher])

	# ---- a save with interceptors in the air
	battery = w.spawn_unit("samLauncher", field, 0)
	var mid: Dictionary = ms.fly("cruise", home + Vector3(190, 3, 0), home, 1)
	while ms.is_flying(mid) and ms.interceptors.shots.is_empty(): step()
	step(3)
	var data: Dictionary = JSON.parse_string(JSON.stringify(ms.capture()))
	check(ms.interceptors.shots.size() > 0 and data.flying[0].defenders.is_empty(), "a save counts a battery whose interceptor is still flying as not yet used")
	var there: Vector3 = mid.node.global_position
	ms.restore(data)
	check(ms.flying.size() == 1 and ms.interceptors.shots.is_empty() and ms.flying[0].path == "cruise" and ms.flying[0].node.global_position.distance_to(there) < 2.0, "loading puts the missile where it was, on the same way")
	clear()

	# ---- a cruise missile goes round what it knows of
	var foe: Vector3 = home + Vector3(150, 0, 0)
	var m0 := {"path": "cruise", "from": from, "to": home + Vector3(300, 0, 0), "owner": 0, "type": "cruise"}
	Paths.plan(w, m0, false)
	check(m0.bend == 0.0, "with no battery known it flies straight")
	var s1 = w.test_site("samSite", foe)
	for k in range(30):
		if s1 != null: break
		s1 = w.test_site("samSite", foe + Vector3.FORWARD.rotated(Vector3.UP, k) * (8.0 + k * 1.5))
	if s1 != null:
		w.fog.enabled = false
		w.place_building("samSite", s1, 1, true)
		m0.to = s1 + (s1 - home).normalized() * 150.0
		Paths.plan(w, m0, false)
		check(absf(m0.bend) > 20.0, "it swings %.0f m aside round a battery on its way" % absf(m0.bend))
	clear()

	# ---- Iron Dome
	ident(0, "israel")
	var hq: Dictionary = w.buildings.filter(func(b): return b.owner == 0 and b.key == "hq")[0]
	var dome: Dictionary = w.spawn_unit("aaVehicle", w.land_point(hq.root.position + Vector3(18, 0, 0), 15.0), 0)
	check(dome.range > 80.0 and dome.get("air_weapon", "") == "sam", "Israel's anti-aircraft vehicle is Iron Dome: 70 km and missiles")
	var landed := [0, 0]
	for case in range(2):
		var mark: Vector3 = hq.root.position if case == 0 else hq.root.position + Vector3(0, 0, 0)
		if case == 1:
			for k in range(40):   # open ground near by, with nothing on it
				var p: Vector3 = hq.root.position + Vector3.FORWARD.rotated(Vector3.UP, k * 0.6) * (30.0 + k)
				if not ms.interceptors._threatens(p, 0):
					mark = p
					break
		for i in range(20):
			dome.erase("rounds")
			w.effects.projectile("rocket", hq.root.position + Vector3(90, 3, 0), mark, func(_p): landed[case] += 1, 0.0, null, Callable(), {"flight": "mlrs", "by": 1})
			step(110)
	check(landed[0] <= 6, "it stops most rockets aimed at the town (%d of 20 landed)" % landed[0])
	check(landed[1] == 20, "and lets those pass that fall on open ground (%d of 20 landed)" % landed[1])
	clear()
	ident(0, was0)

	# ---- a salvo fired for honour (a limited operation)
	var mine: Dictionary = w.buildings.filter(func(b): return b.owner == 0 and b.key == "hq" and not b.dead)[0]
	ident(1, "iran")
	mine.hp = 5000.0
	var others: Array = w.buildings.filter(func(b): return b.owner == 0 and not b.dead and b.key != "hq").map(func(b): return b.hp)
	check(not ms.salvo(1, {"dead": true, "node": null}, 90.0), "nothing is fired at a ruin")
	w.map.nations[1].missile_km = {"tactical": 10.0, "ballistic": 10.0, "cruise": 10.0}
	var none: bool = ms.salvo(1, mine, 90.0)
	w.map.nations[1].erase("missile_km")
	check(not none and ms.flying.is_empty(), "nor beyond the reach of all it has")
	w.place_building("barracks", w.land_point(mine.root.position + Vector3(110, 0, 30), 30.0), 1, true)
	check(ms.salvo(1, mine, 90.0) and ms.flying.size() == 3, "a rival fires three missiles of its own (%s)" % str(ms.flying.map(func(m): return m.type)))
	ms.restore(JSON.parse_string(JSON.stringify(ms.capture())))
	for i in range(700): step()
	check(ms.flying.is_empty() and absf(mine.hp - 4910.0) < 0.5 and w.buildings.filter(func(b): return b.owner == 0 and not b.dead and b.key != "hq").map(func(b): return b.hp) == others, "saved and loaded, they take 90 from that building and nothing from its neighbours (%.0f)" % mine.hp)

	# ---- missiles against aircraft
	check(Data.connects({"key": "shahed"}) > Data.connects({"key": "jet"}) and Data.connects({"key": "jet"}) > Data.connects({"key": "stealthFighter"}), "a drone is easier to hit than a fighter, a fighter than a stealth aircraft")
	check(Data.connects({"key": "jet", "flares": 4, "evading": 1.0}) < Data.connects({"key": "jet"}) * 0.6, "flares and a hard turn help")
	var fighter: Dictionary = w.spawn_unit("jet", home + Vector3(20, 0, 20), 0)
	check(fighter.air_range > fighter.range * 1.2, "a fighter reaches farther into the air (%.0f m) than at the ground (%.0f m)" % [fighter.air_range, fighter.range])

	print("MISSILES_REAL %d passed, %d failed" % [passed, errors.size()])
	for e in errors: print("  FAILED: " + e)
	print("MISSILES_REAL_CHECK %s" % ("PASS" if errors.is_empty() else "FAIL"))
	quit(0 if errors.is_empty() else 1)

extends SceneTree
## Nuclear and special weapons in use (nuclear_ops.gd): the launch count and calling it off, the air and the ground burst,
## the travelling front, the heat, what a lost store leaves behind, convoys and ambushes, the strip on the screen, saves.
var passed := 0
var errors: Array[String] = []
var w: Node
var ms: Node
var ops

func _initialize() -> void: call_deferred("run")

func check(ok: bool, label: String) -> void:
	print(("ok   " if ok else "FAIL ") + label)
	if ok: passed += 1
	else: errors.append(label)

func ground(at: Vector3) -> Vector3:
	return Vector3(at.x, w.height_at(at.x, at.z), at.z)

func fly(seconds: float) -> void:
	for i in range(ceili(seconds / 0.1)):
		w.game_time += 0.1
		ms._physics_process(0.1)
		w.wmd.update(0.1)

func clear_sky() -> void:
	for m in ms.flying: m.node.queue_free()
	ms.flying.clear()

func words(node: Node) -> String:
	var out := PackedStringArray()
	for l in node.find_children("*", "Label", true, false):
		if l.is_visible_in_tree(): out.append(l.text)
	return "|".join(out)

func run() -> void:
	seed(7)
	set_meta("match_config", {"map": "island", "players": 3, "nation": 0, "style": "sandbox", "fog": false})
	change_scene_to_file("res://world.tscn")
	for i in range(40000):
		await process_frame
		if current_scene != null and current_scene.get("menu") != null and current_scene.get("nav_ready") == true:
			w = current_scene
			break
	if w.menu.get("_root") == null: w.menu.setup(w)
	w.start_match("easy")
	w.menu._root.hide()
	w.hud.show()
	w.set_physics_process(false)
	w.ai.set_physics_process(false)
	preload("res://tools/test_kit.gd").quiet(w, ["wmd", "defcon"])
	ms = w.missiles
	ms.set_physics_process(false)
	ops = w.wmd.ops
	var d: Node = w.diplomacy
	d.declare_war(0, 1)
	for a in [w.start]:
		pass
	for b in w.buildings.filter(func(x): return x.key == "samSite"): w.destroy_building(b)
	for u in w.units.duplicate(): w.kill(u)
	var home: Vector3 = w.start
	w.research.progress.nuclearProgram = {"stage": 3, "work": 0, "paid": false}
	w.defcon.posture[0] = 2
	var works: Dictionary = w.place_building("strategicComplex", w.test_site("strategicComplex", home + Vector3(60, 0, 40)), 0, true)
	var silo: Dictionary = w.place_building("missileSilo", w.test_site("missileSilo", home + Vector3(-60, 0, 40)), 0, true)
	var hq: Dictionary = w.buildings.filter(func(b): return b.owner == 1 and b.key == "hq")[0]
	var aim: Vector3 = ground(hq.root.position + Vector3(90, 0, 0))

	# --- the order
	works.payload_owner = 0
	works.payloads = {"nuke": 2, "tacticalNuke": 2}
	w.map.nations[0].missile_km = {"tacticalNuke": 20000.0}   # (its real range: missiles-real-check.gd)
	var said: String = ms.launch("nuke", aim, works)
	check(ms.flying.size() == 1 and ms.flying[0].held and said.contains("8 s"), "an ordered nuclear missile waits for its crew (%s)" % said)
	check(ms.local_count(works, "nuke") == 1 and not ms.flying[0].node.visible, "the warhead is out of the store and nothing is seen yet")
	fly(3.0)
	check(ops.counting().size() == 1 and absf(ms.flying[0].t + 5.0) < 0.2, "the count runs")
	w.hud.strategic._process(0.2)
	check(w.hud.strategic.visible and words(w.hud.strategic).contains("LAUNCH IN "), "the strip counts it down (%s)" % words(w.hud.strategic))
	said = ops.abort(ms.flying[0])
	check(ms.flying.is_empty() and ms.local_count(works, "nuke") == 2, "called off, the warhead is back in store (%s)" % said)
	w.hud.strategic._process(0.2)
	check(not w.hud.strategic.visible, "and the strip goes away")
	ms.launch("nuke", aim, works)
	works.disabled_until = w.game_time + 60.0
	fly(8.3)
	check(ms.flying.is_empty() and ms.local_count(works, "nuke") == 2, "a launcher knocked out by the end of the count keeps its missile")
	works.disabled_until = 0.0
	ms.launch("tacticalNuke", aim, works)
	check(absf(ms.flying[0].t + 4.0) < 0.01, "a battlefield weapon is ready in half the time")
	ms.flying[0].t = -0.05
	var m: Dictionary = ms.flying[0]
	fly(0.3)
	check(m.t > 0.0 and m.node.visible and not m.has("held") and ops.abort(m).begins_with("Too late"), "at zero it leaves, and can no longer be called back")
	var from: Vector3 = m.from
	var early: Vector3 = ms.position_at(m, 0.06)
	check(early.y - from.y > 3.0 * Vector2(early.x - from.x, early.z - from.z).length(), "it rises straight out of its silo")
	clear_sky()
	ms.launch("nuke", aim, works)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(ms.capture()))
	ms.restore(saved)
	check(ms.flying.size() == 1 and ms.flying[0].held and is_same(ms.flying[0].source, works) and ms.flying[0].t < -7.0, "a save keeps the count and the launcher")
	silo.payload_owner = 0
	silo.payloads = {"nuke": 1}
	clear_sky()
	works.payloads.nuke = 2
	ms.launch("nuke", aim, silo)
	w.destroy_building(silo)
	fly(0.2)
	check(ms.flying.is_empty(), "a silo destroyed during the count takes its missile with it")

	# --- the burst
	ops.burst = "air"
	check(ops.setting("nuke", 0, aim) == "air" and ops.setting("bunkerBuster", 0, aim) == "ground", "the player's setting is used; a penetrator always buries itself")
	var bunker: Dictionary = w.place_building("bunker", ground(aim + Vector3(8, 0, 0)), 1, true)
	check(ops.setting("nuke", 1, bunker.root.position) == "ground" and ops.setting("nuke", 1, home) == "air", "a rival bursts it on the ground over what is dug in")
	var loss := {}
	var zone := {}
	for how in ["ground", "air"]:
		bunker.max_hp = 200000.0
		bunker.hp = 200000.0
		w.wmd.zones.clear()
		ms.impact("nuke", aim, 0, Vector3.INF, how)
		loss[how] = 200000.0 - bunker.hp
		zone[how] = w.wmd.zones.filter(func(z): return z.kind == "fallout")[0].duplicate()
	check(loss.air > 0.0 and loss.air < loss.ground * 0.4, "an air burst does a third to a bunker (%d against %d)" % [loss.air, loss.ground])
	check(zone.air.strength < zone.ground.strength * 0.3 and zone.air.until - zone.air.born < zone.ground.until - zone.ground.born, "and leaves little fallout")
	check(is_equal_approx(ops.reach_of("nuke", "air"), ops.reach_of("nuke", "ground") * 1.25), "but its blast reaches a quarter farther")
	w.destroy_building(bunker)

	# --- the front and the heat
	var r: float = ops.reach_of("nuke", "ground")
	var spot := aim + Vector3(0, 0, 40)
	var near: Dictionary = w.spawn_unit("tank", ground(spot + Vector3(2, 0, 0)), 1)
	var far: Dictionary = w.spawn_unit("tank", ground(spot + Vector3(r * 0.9, 0, 0)), 1)
	var man: Dictionary = w.spawn_unit("soldier", ground(spot + Vector3(-r * 1.1, 0, 0)), 1)
	var out: Dictionary = w.spawn_unit("soldier", ground(spot + Vector3(-r * 1.6, 0, 0)), 1)
	for u in [far]:
		u.max_hp = 90000.0
		u.hp = 90000.0
	ms.impact("nuke", spot, 0, Vector3.INF, "ground", true)
	check(near.dead and far.hp == 90000.0 and not ops.waves.is_empty(), "what is under the burst is gone at once; the front has yet to reach the rest")
	check((man.dead or man.hp < man.max_hp) and out.hp == out.max_hp, "the heat burns men in the open beyond the blast, not farther out")
	var mid: Dictionary = JSON.parse_string(JSON.stringify(w.wmd.capture()))
	fly(preload("res://scripts/nuclear_fx.gd").front_time(r) + 0.3)
	var hurt: float = 90000.0 - far.hp
	check(hurt > 0.0 and ops.waves.is_empty(), "then it arrives")
	w.wmd.restore(mid)
	check(ops.waves.size() == 1 and ops.waves[0].hits.any(func(h): return is_same(h[1], far)), "a save made in between keeps the front")
	ops.waves.clear()
	w.wmd.zones.clear()

	# --- the store
	var depot: Dictionary = w.place_building("ammoDepot", w.test_site("ammoDepot", home + Vector3(0, 0, 90)), 0, true)
	depot.payload_owner = 0
	depot.payloads = {"nuke": 2}
	w.destroy_building(depot)
	check(w.wmd.zones.size() == 1 and w.wmd.zones[0].kind == "fallout", "a depot lost with warheads in it scatters their cores")
	w.wmd.zones.clear()
	var plain: Dictionary = w.place_building("ammoDepot", w.test_site("ammoDepot", home + Vector3(0, 0, 90)), 0, true)
	w.destroy_building(plain)
	check(w.wmd.zones.is_empty(), "an empty one does not")

	# --- the road
	var end: Dictionary = w.place_building("ammoDepot", w.test_site("ammoDepot", works.root.position + Vector3(50, 0, 0)), 0, true)
	works.payloads = {"nuke": 2}
	var why: String = ms.start_transfer(works, end, "nuke")
	check(why == "" and ms.transfers.size() == 1, "a warhead sets out for the depot %s" % why)
	var job: Dictionary = ms.transfers[0]
	job.start = ground(home + Vector3(20, 0, -20))
	job.leg_end = job.start + Vector3(20, 0, 0)
	job.position = job.start
	job.stage_remaining = 500.0
	job.stage_duration = 500.0
	job.remaining = 500.0
	var flown: bool = ops.by_air(job.start, job.leg_end)
	check(ops.by_air(home, ground(home) + Vector3(5000, 0, 0)), "over the sea it is flown")
	var raider: Dictionary = w.spawn_unit("tank", ground(job.start + Vector3(8, 0, 0)), 1)
	var guard: Dictionary = w.spawn_unit("tank", ground(job.start + Vector3(-8, 0, 0)), 0)
	fly(4.0)
	check(flown or (ms.transfers.size() == 1 and not job.has("ambushed")), "with as many guards as raiders the convoy drives on")
	w.kill(guard)
	fly(2.0)
	check(flown or (job.has("ambushed") and job.status == "Under attack"), "without them it is stopped")
	fly(6.0)
	check(flown or (ms.transfers.is_empty() and w.wmd.zones.size() == 1), "and lost, with its core on the road")
	check(not flown, "(the test road is on dry land)")
	w.kill(raider)

	# --- aiming and warning
	ms.restore({})
	works.payload_owner = 0
	works.payloads = {"nuke": 1}
	w.begin_missile("nuke", works)
	var strip: Node = w.hud.strategic
	strip._point = aim
	strip._refresh()
	check(w.missile_aim == "nuke" and strip._air.visible and strip.forecast("nuke", hq.root.position).contains("enemy: "), "aiming shows what the warhead will do (%s)" % strip.forecast("nuke", hq.root.position))
	check(strip.forecast("nuke", home).contains("YOUR OWN"), "and warns when your own are inside it")
	ops.burst = "air"
	strip._ground.pressed.emit()
	check(ops.burst == "ground", "the burst is chosen on the strip")
	w.cancel_missile()
	var hostile: Dictionary = ms.fly("nuke", hq.root.position, home, 1)
	strip._refresh()
	check(ops.inbound().size() == 1 and words(strip).contains("INCOMING"), "an incoming warhead is announced (%s)" % words(strip))
	clear_sky()
	# The jobs' Show buttons and an empty launcher's quick load used to fail.
	var ship_job: Dictionary = {"key": "nuke"}
	check(hostile.has("burst") and not ship_job.has("pos"), "a rival's warhead has its burst set")

	print("NUCLEAR_OPS %s: %d checks, %d failures" % ["PASS" if errors.is_empty() else "FAIL", passed + errors.size(), errors.size()])
	quit(0 if errors.is_empty() else 1)

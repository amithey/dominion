extends SceneTree
## Military operations and wars (military_operations.gd): an operation has an aim, limits and an end; a war has none of them.
## Run: godot --headless --path . --script res://tools/operations-check.gd

const Doctrine := preload("res://scripts/national_doctrine.gd")

var w: Node
var d: Node
var ops: RefCounted
var passed := 0
var failed := 0

func ok(cond: bool, what: String) -> void:
	if cond: passed += 1
	else: failed += 1
	print("%s %s" % ["ok  " if cond else "FAIL", what])

func _initialize() -> void:
	_run.call_deferred()

func calm() -> void:
	for a in range(d.n):
		for b in range(d.n):
			if a < b:
				if d.at_war(a, b): d.make_peace(a, b)
				d.set_score(a, b, 0.0)
				w.disputes.base[w.disputes.key(a, b)] = 0.0
	w.disputes.quarrels.clear()
	w.disputes.truce.clear()
	w.standoffs.crisis = {}
	w.engagement.operations.clear()
	ops.restore({})
	w.hud._letters.clear()
	for u in w.units: u.erase("op")

func army(owner: int, n: int) -> void:
	for u in w.units: if int(u.owner) == owner and u.dmg > 0.0: u.dead = true
	w.units = w.units.filter(func(u): return not u.dead)
	var at: Vector3 = ops._home(owner)
	for i in range(n): w.spawn_unit("tank", w.divisions._ground(at + Vector3(30 + 6 * (i % 5), 0, 30 + 6 * (i / 5))), owner)

func site(owner: int, key: String) -> Dictionary:
	var at: Vector3 = ops._home(owner)
	for r in range(40, 200, 12):
		for i in range(12):
			var p: Vector3 = at + Vector3(cos(TAU * i / 12.0), 0, sin(TAU * i / 12.0)) * r
			if not w.buildings.any(func(b): return not b.dead and b.root.position.distance_to(p) < 26.0): return w.place_building(key, w.divisions._ground(p), owner, true)
	return {}

func letters() -> Array:
	var out: Array = w.hud._letters.map(func(l): return str(l[3]) + ": " + str(l[0]))
	return out

func hit(b: Dictionary, by: int) -> void:
	b.last_by = by
	w.destroy_building(b)

func _run() -> void:
	seed(7)
	set_meta("match_config", {"map": "continent", "players": 5, "nation": 0, "style": "standard", "fog": false, "levels": ["hard", "hard", "hard", "hard", "hard"]})
	change_scene_to_file("res://world.tscn")
	for _i in range(40000):
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true and current_scene.get("menu") != null:
			w = current_scene
			break
	w.start_match("hard")
	w.staff.asleep = true   # (whom the rivals appointed is chance: high_command.gd)
	if w.menu.get("_root") != null: w.menu._root.hide()
	paused = false
	await process_frame
	w.set_physics_process(false)
	w.ai.set_physics_process(false)
	d = w.diplomacy
	d.set_process(false)
	w.espionage.set_process(false)
	ops = w.operations
	w.disputes.step(1.0)
	w.game_time = 2000.0

	ok(Doctrine.POLICIES.values().all(func(p): return p.has("limited") and p.aims.all(func(a): return ops.AIMS.has(a))), "every foreign policy says how it uses operations, and to what end")

	# ---- yours, with one aim
	calm()
	army(0, 12)
	for i in range(1, d.n): army(i, 12)
	var silo := site(1, "barracks")
	site(2, "barracks")
	site(0, "barracks")
	ok(not silo.is_empty(), "(a barracks to aim at)")
	var o: Dictionary = ops.open(0, 1, "strike", {"at": silo.root.position, "building": silo, "target": "Barracks"})
	ok(not o.is_empty() and not d.at_war(0, 1) and w.hostile(0, 1) and w.hostile(1, 0), "an operation lets both sides shoot, and is no war")
	ok(not o.just and w.standoffs.credibility_of(0) < 50.0 and w.un.queue.any(func(q): return q.kind == "operation") , "without a cause it costs your word and goes before the Security Council")
	ok(ops.open(0, 1, "strike").is_empty(), "one operation at a time against the same nation")
	silo.hp = silo.max_hp * 0.2
	var trust: float = w.standoffs.credibility_of(0)
	o.next = INF
	ops.step(1.0)
	ok(ops.of(0, 1).is_empty() and ops.past[-1][4] == "met" and not w.hostile(0, 1) and w.standoffs.credibility_of(0) > trust, "its target out of action, it is over, and the guns fall silent")
	ok(ops.blocked(0, 1) != "", "then the forces regroup before the next")

	# ---- with a cause
	calm()
	w.un.queue.clear()
	silo.hp = silo.max_hp
	w.disputes.note(1, 0, "strike")
	trust = w.standoffs.credibility_of(0)
	o = ops.open(0, 1, "strike")
	ok(not o.is_empty() and o.just and is_equal_approx(w.standoffs.credibility_of(0), trust) and w.un.queue.is_empty(), "with a cause it is self-defence, and costs nothing at the United Nations")

	# ---- limits
	var before: float = ops.pressure(o)
	var house: Dictionary = site(1, "farm")
	hit(house, 0)
	ok(float(o.over) >= 1.0 and ops.pressure(o) > before, "a farm was not the aim: that is beyond the limits, and they take it worse")
	o.over = 5.0
	o.lost["1"] = 8.0
	ops.blows["0:1"] = 3
	d.set_score(0, 1, -90.0)
	ok(ops.choose(o, 1.0) == "war", "far beyond the limits it is called a war")
	o.next = 0.0
	for i in range(12):
		if d.at_war(0, 1): break
		o.answer = ""
		o.next = 0.0
		ops.step(1.0)
	ok(d.at_war(0, 1) and ops.of(0, 1).is_empty(), "and becomes one")
	calm()
	o = ops.open(0, 2, "strike")
	d.set_score(0, 2, 0.0)
	var clean := {}
	for i in range(200): clean[ops.choose(o, randf())] = true
	ok(not clean.has("war") and clean.size() >= 2, "a first, clean blow is answered in different ways, and never by war (%s)" % ", ".join(PackedStringArray(clean.keys())))

	# ---- towns
	var hall = w.towns.halls(2)[0]
	ok(ops.active(0, 2) and w.hostile(0, 2), "(the operation is under way)")
	var r: Dictionary = w.towns.of(hall)
	for u in w.units: if int(u.owner) == 2: u.dead = true
	w.units = w.units.filter(func(u): return not u.dead)
	var taker: Dictionary = w.spawn_unit("tank", w.divisions._ground(hall.root.position + Vector3(9, 0, 0)), 0)
	w.towns.orders.mark([taker], hall)
	for i in range(80): w.towns._siege(hall, 1.0)
	ok(int(hall.owner) == 2 and float(r.held) <= 0.0, "no town changes hands in an operation")
	d.declare_war(0, 2)
	for i in range(200): w.towns._siege(hall, 1.0)
	ok(int(hall.owner) == 0, "in a war it does")

	# ---- time
	calm()
	army(3, 12)
	o = ops.open(0, 3, "zone")
	ok(not o.is_empty() and o.target.begins_with("the border"), "a buffer zone is a strip on their side of the border")
	o.next = INF
	o.warned = true
	ok(ops.extend(o) != "" and int(o.extended) == 1 and float(o.over) >= 2.0, "it can be stretched, and grows heavier")
	ops.extend(o)
	ok(ops.extend(o).contains("war") and int(o.extended) == 2, "but not without end")
	w.game_time += 400.0
	ops.step(1.0)
	ok(ops.of(0, 3).is_empty() and ops.past[-1][4] == "failed", "its time up and its aim not met, it has failed")

	# ---- armed groups and commandos
	calm()
	w.cells.groups.clear()
	var g: Dictionary = w.cells.form(3)
	w.disputes.note(3, 0, "shelter")
	o = ops.open(0, 3, "groups")
	ok(o.just and o.why.contains("shelter"), "whoever is bombed from a country has cause to go after the group there")
	o.next = INF
	for i in range(4): w.spawn_unit("soldier", ops.at_of(o) + Vector3(i * 2, 0, 0), 0)
	for u in w.units: if int(u.owner) == 3 and u.node.position.distance_to(ops.at_of(o)) < 50.0: u.dead = true
	for i in range(20): if o in ops.list: ops.step(1.0)
	ok(ops.past[-1][4] == "met" and not g in w.cells.groups, "soldiers in the camp of an armed group break it up")

	# ---- rivals
	calm()
	army(1, 40)
	army(3, 12)
	site(3, "barracks")
	w.disputes.note(3, 1, "strike")
	o = ops.rival_open(1, 3)
	ok(not o.is_empty() and o.just and str(o.aim) in Doctrine.of(w, 1).aims, "a rival with a cause opens an operation of its own, by its policy (%s, %s)" % [d.name_of(1), o.get("aim", "")])
	var men: Array = ops._men(o)
	if o.is_empty(): return quit(1)
	ops.finish(o, "met")
	ok(w.units.all(func(u): return not u.has("op")), "and its %d soldiers go home" % men.size())
	calm()
	w.disputes.note(0, 1, "strike")
	w.engagement.raid(1)
	ok(w.engagement.active(0, 1) and not d.at_war(0, 1), "it does so against you too")
	if not ops.of(1, 0).is_empty():
		ops.of(1, 0).next = 0.0
		ops.step(1.0)
		ok(w.hud._letters.any(func(l): return l[3] == "THE CABINET") or w.hud._letter_box != null, "and your cabinet asks how you answer")
	var tries := 0
	calm()
	for i in range(60):
		calm()
		w.disputes.note(3, 1, "strike")
		d.set_score(1, 3, -80.0)
		w.disputes.of(1, 3).heat = 95.0
		w.disputes.of(1, 3).hot = 100.0
		w.disputes._decide(1, 3, w.disputes.of(1, 3))
		if ops.active(1, 3): tries += 1
	ok(tries > 5 and tries < 60, "at the brink some governments strike and go home, and some go to war (%d of 60)" % tries)

	# ---- the choice put to you
	calm()
	w.hud._letters.clear()
	if w.hud._letter_box != null:
		w.hud._letter_box.free()
		w.hud._letter_box = null
	var barracks := site(3, "barracks")
	var given := [false]
	w.engagement.authorize(3, func(): given[0] = true, {"at": barracks.root.position, "building": barracks, "target": "Barracks"})
	var buttons: Array = w.hud._letter_box.find_children("*", "Button", true, false).map(func(b): return b.text) if w.hud._letter_box != null else []
	ok("Punitive strike" in buttons and "All-out war" in buttons and "Cancel" in buttons and not given[0], "an attack asks first: an operation, or a war")
	for b in w.hud._letter_box.find_children("*", "Button", true, false): if b.text == "Punitive strike": b.pressed.emit()
	ok(given[0] and not ops.of(0, 3).is_empty() and not d.at_war(0, 3), "the operation goes ahead with the building you clicked as its aim")

	# ---- blow after blow
	calm()
	ops.list.clear()
	o = {"by": 1, "on": 3, "over": 0.0}
	ops.blows = {"1:3": 1}
	var first: float = ops.cooled(o, "met")
	ops.blows = {"1:3": 2, "3:1": 1}
	ok(first < w.disputes.TENSE + 10.0 and ops.cooled(o, "met") >= w.disputes.WAR and ops.cooled({"by": 1, "on": 2}, "failed") > first, "a first operation buys time, the third blow leaves the quarrel at the brink, and a failure settles less")
	w.disputes.note(1, 3, "strike")
	w.disputes.settle(1, 3)
	ok(ops.blows.is_empty(), "a quarrel that is settled starts from nothing the next time")
	calm()
	ok(ops.rockets(3, barracks, 1.0) and w.missiles != null, "a state whose soldiers cannot get there has rockets")
	ops.open(0, 3, "strike", {"at": barracks.root.position, "building": barracks, "target": "Barracks"})

	# ---- where the fighting is
	calm()
	w.hud._letters.clear()
	if w.hud._letter_box != null:
		w.hud._letter_box.free()
		w.hud._letter_box = null
	army(0, 1)
	army(3, 1)
	barracks.hp = barracks.max_hp
	o = ops.open(0, 3, "strike", {"at": barracks.root.position, "building": barracks, "target": "Barracks"})
	var mine: Dictionary = w.units.filter(func(u): return int(u.owner) == 0 and u.key == "tank")[0]
	var theirs: Dictionary = w.units.filter(func(u): return int(u.owner) == 3 and u.key == "tank")[0]
	var put := func(u: Dictionary, at: Vector3) -> void:
		u.node.position = w.divisions._ground(at)
		u.last_fire = -100.0
		u.enemy = null
	put.call(theirs, barracks.root.position + Vector3(24, 0, 0))
	ok(not ops.barred(0, theirs) and not ops.barred(0, barracks), "inside the circle soldiers fire at soldiers and at the aim")
	put.call(mine, barracks.root.position + Vector3(36, 0, 0))
	var perf: bool = w.perf_opts
	w.perf_opts = false
	ok(w.Tactics.pick_target(w, mine, 60.0) == theirs and w.Tactics.pick_target(w, theirs, 60.0) == mine, "and of their own accord, both sides")
	var away := Vector3.INF
	for i in range(w.territory.owner_of.size()):
		var c: Vector3 = w.territory.center(i)
		if int(w.territory.owner_of[i]) != 0 and c.distance_to(barracks.root.position) > 120.0 and c.distance_to(ops._home(0)) > 60.0: away = c
	put.call(theirs, away)
	put.call(mine, away + Vector3(12, 0, 0))
	ok(ops.barred(0, theirs) and w.Tactics.pick_target(w, mine, 60.0) == null and ops.barred(3, mine) == (w.territory.owner_at(mine.node.position) == 0), "far from it those who opened it hold their fire; whoever was struck need not")
	mine.enemy = theirs
	mine.forced = false
	w.update_combat(mine, 0.03)
	ok(mine.enemy == null, "and a soldier who had one in his sights lowers his rifle")
	theirs.enemy = mine
	theirs.last_fire = w.game_time
	ok(not ops.barred(0, theirs), "whoever fires at them is fired at")
	theirs.enemy = null
	put.call(theirs, ops._home(0) + Vector3(20, 0, 20))
	ok(not ops.barred(0, theirs) and ops.barred(0, site(3, "farm")), "so is an armed man in their own land; a farm is not a target")
	w.perf_opts = perf
	var far_off: Dictionary = {}
	for b in w.buildings: if int(b.owner) == 3 and not b.dead and b.root.position.distance_to(barracks.root.position) > 80.0: far_off = b
	if far_off.is_empty(): far_off = w.place_building("barracks", w.divisions._ground(away), 3, true)
	var gave := [false]
	w.engagement.authorize(3, func(): gave[0] = true, {"at": far_off.root.position, "building": far_off, "target": str(far_off.def.name)})
	var asked: Array = w.hud._letter_box.find_children("*", "Button", true, false) if w.hud._letter_box != null else []
	ok(not gave[0] and asked.any(func(b): return b.text == "Strike there too"), "an attack beyond the circle asks the cabinet")
	var was: float = o.over
	for b in asked: if b.text == "Strike there too": b.pressed.emit()
	ok(gave[0] and float(o.over) == was + 1.0 and not ops.barred(0, far_off, true) and ops.inside(o, far_off.root.position), "it may be ordered: the circle grows, and it counts against you")
	d.declare_war(0, 3)
	ok(not ops.barred(0, theirs) and not ops.barred(3, mine), "in a war there is no circle")
	calm()
	w.perf_opts = perf
	ops.open(0, 3, "strike", {"at": barracks.root.position, "building": barracks, "target": "Barracks"})

	# ---- answers elsewhere
	calm()
	army(3, 14)
	army(0, 8)
	ops.due.clear()
	var mill: Dictionary = site(0, "barracks")
	var struck: Dictionary = {}
	for b in w.buildings: if int(b.owner) == 3 and b.key == "barracks" and not b.dead: struck = b
	struck.hp = struck.max_hp
	o = ops.open(0, 3, "strike", {"at": struck.root.position, "building": struck, "target": "Barracks"})
	var marks: Dictionary = ops.reply_marks(3, 0, ops.at_of(o))
	ok(marks.has("base") and marks.has("soft") and not is_same(marks.base.building, marks.soft.building) and int(marks.soft.building.owner) == 0, "whoever is struck can answer at the base it came from, or at a weak spot elsewhere")
	ok(Doctrine.POLICIES.values().all(func(p): return p.replies.keys().all(func(k): return ops.REPLIES.has(k))), "and foreign policy says which it prefers")
	var plan: Dictionary = ops.plan_reply(o)
	ok(not plan.is_empty() and float(plan.at) > w.game_time and ops.waiting(0, 3) and ops.of(3, 0).is_empty(), "it does not come at once")
	var stored = JSON.parse_string(JSON.stringify(ops.capture()))
	ops.restore(stored)
	ok(ops.waiting(0, 3) and ops.due[0].by is int, "an answer still to come is kept in a save")
	o = ops.of(0, 3)
	ops.finish(o, "met")
	if w.disputes.of(0, 3).is_empty(): w.disputes.note(0, 3, "strike")
	ops.due = [{"at": w.game_time - 1.0, "by": 3, "on": 0, "way": "soft", "place": o.at, "depth": 1}]
	ops.update(2.0)
	var back: Dictionary = ops.of(3, 0)
	ok(not back.is_empty() and back.just and int(back.depth) == 1 and ops.at_of(back).distance_to(ops.at_of(o)) > 30.0 and not d.at_war(0, 3), "it comes after the operation is over, somewhere else, and is no war")
	ops.list.clear()
	o = ops.open(3, 0, "strike", {"at": mill.root.position, "building": mill, "target": "Barracks"}) if ops.blocked(3, 0) == "" else {}
	if o.is_empty():
		ops.rest.clear()
		o = ops.open(3, 0, "strike", {"at": mill.root.position, "building": mill, "target": "Barracks"})
	w.hud._letters.clear()
	if w.hud._letter_box != null:
		w.hud._letter_box.free()
		w.hud._letter_box = null
	ops._ask_where(o)
	var places: Array = w.hud._letter_box.find_children("*", "Button", true, false) if w.hud._letter_box != null else []
	ok(places.any(func(b): return b.text == "The base it came from") and places.any(func(b): return b.text == "Not now"), "you choose where to answer, or wait")
	for b in places: if b.text == "The base it came from": b.pressed.emit()
	ok(not ops.of(0, 3).is_empty() and ops.of(0, 3).just and not d.at_war(0, 3), "and your answer is an operation in self-defence")
	var raider: Dictionary = w.units.filter(func(u): return int(u.owner) == 3 and u.key == "tank")[0]
	var nobody := Vector3.INF
	for i in range(w.territory.owner_of.size()): if int(w.territory.owner_of[i]) == -1 and not ops.list.any(func(x): return ops.inside(x, w.territory.center(i))): nobody = w.territory.center(i)
	if nobody != Vector3.INF:
		raider.node.position = nobody
		raider.enemy = null
		ok(not ops.barred(0, raider), "whoever was struck may strike back wherever they meet")
	w.disputes.settle(0, 3)
	ok(ops.due.is_empty(), "a quarrel that is settled needs no answer")
	calm()
	ops.open(0, 3, "strike", {"at": barracks.root.position, "building": barracks, "target": "Barracks"})

	# ---- saves
	var kept = JSON.parse_string(JSON.stringify(ops.capture()))
	ops.restore({})
	ok(ops.list.is_empty(), "an older save has no operations")
	ops.restore(kept)
	ok(ops.active(0, 3) and ops.list[0].id is int and is_same(ops.target_of(ops.list[0]), barracks), "an operation is kept in a save, with its target")
	d.make_peace(0, 3)
	ok(not ops.active(0, 3), "peace ends it")
	print("OPERATIONS: %d passed, %d failed" % [passed, failed])
	print("PASS operations-check" if failed == 0 else "FAIL operations-check")
	quit(0 if failed == 0 else 1)

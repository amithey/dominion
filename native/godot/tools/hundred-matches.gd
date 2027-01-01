extends "res://tools/balance-matches.gd"
## One of a hundred matches, each played another way, looking for what is broken rather than for who wins.
## Number `n` fixes everything: nation, map, rivals, level, rules, window size, and one of ten ways to play (PLANS).
## The steady player of balance-matches.gd runs the country; the plan does its own thing on top, through the same orders
## and buttons a player has; and every match also opens windows and presses what it finds there.
## Watched all the way: engine and script errors (with what was being done), promises (an order given must come true in
## its time), things that stand still, positions and stores that make no sense, text that leaked out of the code, windows
## that leave the screen, buttons that do nothing, a save that does not come back the same.
##   godot --headless --fixed-fps 10 --path . --script res://tools/hundred-matches.gd -- n=1 cap=1500 wall=300
## Writes build/hundred/<n>.json. tools/hundred_matches.py plays many side by side and adds them up.
const Kit := preload("res://tools/audit_kit.gd")
const Cheats := preload("res://scripts/cheats.gd")
const Maps := preload("res://scripts/map_generator.gd")
const Setup := preload("res://scripts/match_setup.gd")
const Mines := preload("res://scripts/war_tools.gd")
const Lift := preload("res://scripts/airlift.gd")
const Air := preload("res://scripts/air_operations.gd")
const PLANS := ["builder", "groups", "fieldworks", "navy", "air", "missiles", "diplomat", "secrets", "saver", "masher"]
const SIZES := [Vector2i(1920, 1080), Vector2i(1280, 800), Vector2i(2560, 1080), Vector2i(1024, 768), Vector2i(1366, 768)]
const TRAINING_GROUND := ["navy", "air", "missiles", "secrets"]   # these start with everything researched, or they would never come to it

var catcher := Kit.Catcher.new()
var plan := ""
var doing := "boot"
var trail: Array = []
var finds := {}
var promises: Array = []
var kept := {}
var still := {}
var pressed := {}
var spoken := {}
var step := 0
var shot_at := 0.0
var acts := {}
var late := false   # half of the others open in the middle of the game, or the late eras would hardly be seen
var slowest := 0.0
var restored := 0

func note(kind: String, detail: String) -> void:
	var f: Dictionary = finds.get_or_add(kind, {"count": 0, "examples": []})
	f.count += 1
	if f.examples.size() < 6: f.examples.append("t=%d %s" % [int(w.game_time) if w != null and is_instance_valid(w) else 0, detail])

func act(what: String) -> void:
	hear()
	if not what.begins_with("press") and not what.begins_with("mouse"): acts[what] = int(acts.get(what, 0)) + 1
	doing = what
	trail.append("%d %s" % [int(w.game_time), what])
	if trail.size() > 12: trail.pop_front()

## Whatever the engine complained about since the last look belongs to what was being done.
func hear() -> void:
	catcher.mutex.lock()
	var errs := catcher.errors.duplicate()
	catcher.errors.clear()
	catcher.mutex.unlock()
	for e in errs: note("error: " + str(e).left(220), "while: %s | before: %s" % [doing, " / ".join(PackedStringArray(trail.slice(-4)))])

## An order that must come true: `done` is asked until `seconds` have passed; `void_if` ends it without a verdict.
func promise(name: String, seconds: float, done: Callable, detail: Callable, void_if := Callable()) -> void:
	promises.append({"name": name, "until": w.game_time + seconds, "done": done, "detail": detail, "void": void_if})

func judge() -> void:
	for p in promises.duplicate():
		if p.done.call():
			promises.erase(p)
			_count(p.name, "kept")
		elif p.void.is_valid() and p.void.call():
			promises.erase(p)
			_count(p.name, "void")
		elif w.game_time > p.until:
			promises.erase(p)
			_count(p.name, "broken")
			note("broken promise: " + p.name, p.detail.call())

func _count(name: String, how: String) -> void:
	var k: Dictionary = kept.get_or_add(name, {"kept": 0, "broken": 0, "void": 0})
	k[how] += 1

func place(p: Vector3) -> String: return "(%d,%d)" % [int(p.x), int(p.z)]

func choose_units(list: Array) -> void:
	w.select_building(null)
	for u in w.units: u.selected = false
	for u in list: u.selected = true
	w.hud._update_panel()

func press_order(name: String) -> bool:
	var b: Button = w.hud._commands.get(name)
	if b == null or b.disabled: return false
	b.pressed.emit()
	return true

func foot_men() -> Array:
	return army().filter(func(u): return not u.vehicle and not u.get("fly", false) and u.get("garrisoned_in") == null and u.get("garrison_building") == null and not u.has("clearing") and u.get("digging") == null and not u.has("digging_target"))

func away(from: Vector3, near: float, far: float) -> Vector3:
	for i in range(30):
		var a := randf() * TAU
		var p := from + Vector3(cos(a), 0, sin(a)) * randf_range(near, far)
		p.y = w.height_at(p.x, p.z)
		if not w.is_water(p) and w.walkable(p.x, p.z) and reachable(from, p): return p
	return from

# ---------------------------------------------------------------- the ten ways to play

func grant_land(rings: int) -> void:
	var home: Vector2i = w.logistics.world_hex(w.start)
	for q in range(-rings, rings + 1):
		for r in range(-rings, rings + 1):
			var h := home + Vector2i(q, r)
			if w.logistics.hex_distance(home, h) > rings: continue
			var i: int = w.territory.index_of(w.territory.hex_at(w.logistics.hex_center(h)))
			if i >= 0 and w.territory.owner_of[i] < 0:
				w.territory.owner_of[i] = 0
				w.territory.control[i] = 80.0

func put(key: String, rings := 20) -> Dictionary:
	var home: Vector2i = w.logistics.world_hex(w.start)
	for ring in range(1, rings):
		for q in range(-ring, ring + 1):
			for r in range(-ring, ring + 1):
				var h := home + Vector2i(q, r)
				if w.logistics.hex_distance(home, h) != ring: continue
				var at: Vector3 = w.logistics.hex_center(h)
				if w.site_problem(key, at, 0) != "": continue
				var b: Dictionary = w.place_building(key, at, 0, true)
				w.close_navigation(b.root.position, w.DISTRICT_NAV_SIZE if w.is_district(key) else b.footprint)
				w.economy.recalculate()
				return b
	return {}

func prepare() -> void:
	if late:
		act("a later start")
		for i in range(2 + randi() % 3): Cheats.next_era(w)
		Cheats.resources(w)
		grant_land(8)
	if not plan in TRAINING_GROUND: return
	act("everything researched")
	Cheats.everything(w)
	grant_land(10)
	var want: Array = {"navy": ["shipyard", "shipyard", "barracks", "airfield"], "air": ["airfield", "airfield", "helipad", "helipad", "barracks"],
		"missiles": ["missileSilo", "strategicComplex", "barracks", "samSite", "airfield", "tankFactory"], "secrets": ["intelAgency", "aiDataCenter", "chipFab", "powerPlant", "university", "barracks"]}[plan]
	for key in want:
		if not w.building_defs.has(key): note("setup", "no building " + key); continue
		act("place " + key)
		if put(key).is_empty(): note("no room for " + key, "on %s" % w.match_config.map)

func play() -> void:
	match plan:
		"builder": if step % 4 == 0: demolish_one()
		"groups": groups()
		"fieldworks": fieldworks()
		"navy": navy()
		"air": air()
		"missiles": missiles()
		"diplomat": diplomat()
		"secrets": secrets()
		"saver": saver()
		"masher": pass

func fill_stores() -> void:
	w.economy.res.money = maxf(w.economy.res.money, 30000.0)
	for k in w.economy.caps: w.economy.res[k] = maxf(float(w.economy.res.get(k, 0.0)), float(w.economy.caps[k]) * 0.8)

func demolish_one() -> void:
	var spare: Array = mine().filter(func(b): return b.built and b.key != "hq" and b.def.get("settlement") == null)
	if spare.size() < 14: return
	var b: Dictionary = spare[randi() % spare.size()]
	act("demolish " + b.key)
	var before: float = w.economy.res.money
	w.select_building(b)
	press_order("Demolish")
	press_order("Demolish")
	if not b.dead: note("demolish refused", "%s: %s" % [b.key, w.hud.notice_log.back() if not w.hud.notice_log.is_empty() else ""])
	elif w.economy.res.money <= before and float(b.def.cost.get("money", 0)) > 0.0: note("demolish gave nothing back", b.key)

func groups() -> void:
	if step % 3 != 0: return
	var men := army().filter(func(u): return w.generals.formation_of(u).is_empty())
	if men.size() >= 3 and w.economy.res.money > w.generals.hire_cost() + 300.0:
		var branch: String = ["land", "land", "air", "sea"][randi() % 4]
		if w.generals.closed(0, branch) == "":
			choose_units(men)
			act("buy a %s commander" % branch)
			var had: int = w.generals.of(0).size()
			w.generals.hire(randi() % 3, branch)
			if w.generals.of(0).size() != had + 1: note("commander not bought", branch)
	for group in w.generals.of(0):
		var team: Array = w.generals.members(group)
		if team.size() > w.generals.capacity(group) + 1: note("group over its room", "%d of %d" % [team.size(), w.generals.capacity(group)])
		if team.is_empty() and randi() % 3 == 0:
			w.generals.form(group.branch, w.units.filter(func(u): return not u.dead), {"reserve": int(group.id)})
		elif not team.is_empty() and group.branch == "land" and randi() % 3 == 0:
			var goal := away(team[0].node.position, 40.0, 130.0)
			act("a division marches")
			w.order_move(team, goal, true)
			march(team, goal)
		elif randi() % 25 == 0:
			act("a division is disbanded")
			w.generals.dismiss(group)
			if w.units.any(func(u): return int(u.get("battle_group", 0)) == int(group.id)): note("disbanded group keeps units", "")

## They were sent to `goal`: the first of them gets there.
func march(list: Array, goal: Vector3) -> void:
	var u: Dictionary = list[0]
	if u.get("fly", false) or u.get("naval", false): return
	var from: Vector3 = u.node.position
	var far := from.distance_to(goal)
	var slow := INF
	for m in list: slow = minf(slow, float(m.speed))
	promise("march", far * 3.0 / maxf(slow, 0.5) + 60.0, func(): return u.node.position.distance_to(goal) < 26.0,
		func(): return "%s x%d from %s to %s stands at %s target=%s stall=%s" % [u.key, list.size(), place(from), place(goal), place(u.node.position), str(u.target), str(u.get("stall", 0))],
		func(): return u.dead or u.get("enemy") != null or u.get("order_goal") == null or (u.order_goal as Vector3).distance_to(goal) > 1.0)

func fieldworks() -> void:
	w.economy.res.money = maxf(w.economy.res.money, 1500.0)
	var forts = w.fortifications
	var own: Array = w.field_works.all(0)
	var free := foot_men()
	match step % 8:
		0, 4:
			if free.size() < 2 or own.size() > 40: return
			var men: Array = free.slice(0, 1 + randi() % 4)
			var at := away(w.start, 30.0, 90.0)
			w.order_move(men, at)
			act("troops walk out to dig")
			march(men, at)
		1, 5:
			var ready: Array = free.filter(func(u): return u.get("target") == null and u.node.position.distance_to(w.start) > 22.0)
			if ready.is_empty(): return
			var men: Array = ready.slice(0, 4)
			choose_units(men)
			var order: String = ["Dig Trench", "Field Dugout", "Hedgehog", "AT Ditch"][randi() % 4]
			var before: Array = forts.entries.duplicate()
			act(order)
			if not press_order(order): note("order not offered: " + order, str(men.map(func(u): return u.key))); return
			var made: Array = forts.entries.filter(func(e): return not before.any(func(o): return is_same(o, e)))
			if made.is_empty(): return
			promise("built: " + order, 240.0, func(): return made.all(func(e): return e.built or e.dead), func(): return "%d of %d built, crew %s" % [made.filter(func(e): return e.built).size(), made.size(), str(men.map(func(u): return "%s dead=%s target=%s digging=%s" % [u.key, u.dead, u.target != null, u.get("digging") != null]))],
				func(): return men.all(func(u): return u.dead or u.get("enemy") != null))
		2:
			var open: Array = forts.entries.filter(func(e): return int(e.owner) == 0 and e.built and not e.dead and forts.is_shelter(e.kind) and forts.holders(e).is_empty())
			if open.is_empty() or free.is_empty(): return
			var men: Array = free.slice(0, 2)
			act("go into a trench")
			if forts.order_enter(men, open[0]) == 0: note("nobody went in", "%s, men %s" % [open[0].kind, str(men.map(func(u): return u.key))]); return
			var u: Dictionary = men[0]
			var far: float = u.node.position.distance_to(open[0].pos)
			promise("into a trench", far * 3.0 / maxf(float(u.speed), 0.5) + 60.0, func(): return u.get("garrisoned_in") != null, func(): return "%s %d m from the %s, target=%s entering=%s" % [u.key, int(u.node.position.distance_to(open[0].pos)), open[0].kind, str(u.target), u.has("entering_fort")],
				func(): return u.dead or open[0].dead or not u.has("entering_fort") and u.get("garrisoned_in") == null)
		3:
			var inside: Array = army().filter(func(u): return u.get("garrisoned_in") != null)
			if inside.is_empty(): return
			choose_units(inside.slice(0, 3))
			act("come out of a trench")
			press_order("Exit Trench")
			if inside[0].get("garrisoned_in") != null: note("did not come out", inside[0].key)
			elif not inside[0].node.visible or not inside[0].model.visible: note("came out invisible", inside[0].key)
		6:
			if own.size() < 6 or free.is_empty(): return
			var works: Array = [own[randi() % own.size()]]
			var men: Array = free.slice(0, 2)
			act("take down " + str(w.field_works.title(works[0])))
			var at: Vector3 = w.field_works.at(works[0])
			if not reachable(men[0].node.position, at): return
			w.field_works.order(men, works)
			promise("taken down", 60.0 + men[0].node.position.distance_to(at) * 3.0 / maxf(float(men[0].speed), 0.5) + w.field_works.seconds(works[0]) * 2.0, func(): return not w.field_works.all(0).any(func(x): return is_same(x, works[0])), func(): return "%s at %s, men %s" % [w.field_works.title(works[0]), place(at), str(men.map(func(u): return "%s %d m clearing=%s target=%s" % [u.key, int(u.node.position.distance_to(at)), u.has("clearing"), u.target != null]))],
				func(): return men.all(func(u): return u.dead or not u.has("clearing")))
		7:
			if free.is_empty(): return
			var at := away(w.start, 40.0, 100.0)
			act("a defence line")
			if randi() % 2 == 0: Mines.order_lay_mine(w, free.slice(0, 2), at, ["at", "ap"][randi() % 2])
			else: forts.order_line(free.slice(0, 5), ["hedgehog", "atDitch", "trench", "dugout"][randi() % 4], at, at + Vector3(24, 0, 10))

func drill(key: String, kinds: Array) -> void:
	for b in mine(key):
		if not b.built or b.queue.size() > 1: continue
		var can: Array = kinds.filter(func(k): return k in b.def.get("trains", []) and w.unit_allowed(0, k) and w.research.unit_locked(k) == "")
		if can.is_empty(): continue
		var pick: String = can[randi() % can.size()]
		act("train " + pick)
		w.queue_unit(b, pick)

func navy() -> void:
	fill_stores()
	w.economy.garrison = maxi(int(w.economy.garrison), 200)
	if step % 3 == 0: drill("shipyard", w.NAVAL); drill("barracks", ["soldier", "rocketSoldier"])
	if step % 5 == 0: drill("airfield", w.AIR)
	var ships: Array = w.units.filter(func(u): return int(u.owner) == 0 and not u.dead and u.get("naval", false))
	if ships.is_empty() or step % 4 != 1: return
	var u: Dictionary = ships[randi() % ships.size()]
	if Lift.is_ship(u):
		if u.get("cargo", []).is_empty():
			var men := foot_men().slice(0, 3)
			if men.is_empty(): return
			act("troops board a ship")
			var sent: int = Lift.order_board(w, men, u)
			if sent > 0: promise("aboard a ship", 300.0, func(): return not u.get("cargo", []).is_empty(), func(): return "%d men, nearest %d m, ship at %s target=%s" % [men.size(), int(men[0].node.position.distance_to(u.node.position)), place(u.node.position), str(u.target)], func(): return u.dead or men.all(func(m): return m.dead))
		else:
			act("land from a ship")
			var n: int = u.cargo.size()
			var home: Vector3 = u.node.position
			var at := away(w.start, 60.0, 200.0)
			if Lift.order_unload_at(w, u, at): promise("landed from a ship", 400.0, func(): return u.get("cargo", []).is_empty(), func(): return "%d still aboard, ship %s sent from %s to %s target=%s" % [n, place(u.node.position), place(home), place(at), str(u.target)], func(): return u.dead)
		return
	var goal = null
	for i in range(30):
		var p: Vector3 = u.node.position + Vector3(randf_range(-260, 260), 0, randf_range(-260, 260))
		var half: float = float(w.map.mapSize) * 0.46
		if absf(p.x) < half and absf(p.z) < half and w.is_water(p, w.DEEP * 1.5): goal = p; break
	if goal == null: return
	act("%s sails" % u.key)
	var from: Vector3 = u.node.position
	w.order_move([u], goal)
	promise("a ship sails", from.distance_to(goal) * 4.0 / maxf(float(u.speed), 0.5) + 90.0, func(): return from.distance_to(u.node.position) > from.distance_to(goal) * 0.5 or u.node.position.distance_to(goal) < 40.0, func(): return "%s from %s to %s is at %s target=%s" % [u.key, place(from), place(goal), place(u.node.position), str(u.target)],
		func(): return u.dead or u.get("enemy") != null or u.get("order_goal") == null or (u.order_goal as Vector3).distance_to(goal) > 1.0)

func air() -> void:
	fill_stores()
	w.economy.garrison = maxi(int(w.economy.garrison), 200)
	if step % 3 == 0: drill("airfield", w.AIR); drill("helipad", w.AIR); drill("barracks", ["soldier"])
	var craft: Array = w.units.filter(func(u): return int(u.owner) == 0 and not u.dead and u.get("fly", false) and not u.key in Air.TUBE_LAUNCHED and u.get("carrier") == null)
	if craft.is_empty() or step % 2 == 0: return
	var u: Dictionary = craft[randi() % craft.size()]
	if Lift.is_transport(u) and randi() % 2 == 0:
		if u.get("cargo", []).is_empty():
			var men := foot_men().slice(0, 1)
			if men.is_empty(): return
			act("troops board a helicopter")
			if Lift.order_board(w, men, u) > 0: promise("aboard a helicopter", 240.0, func(): return not u.get("cargo", []).is_empty(), func(): return "%s %d m from it, air_state=%s" % [men[0].key, int(men[0].node.position.distance_to(u.node.position)), u.get("air_state")], func(): return u.dead or men[0].dead)
		else:
			var at := away(w.start, 50.0, 160.0)
			act("land from a helicopter")
			if Lift.order_unload_at(w, u, at): promise("landed from a helicopter", 240.0, func(): return u.get("cargo", []).is_empty(), func(): return "%s at %s for %s, air_state=%s" % [u.key, place(u.node.position), place(at), u.get("air_state")], func(): return u.dead)
		return
	var spot: Vector3 = w.start + Vector3(randf_range(-250, 250), 0, randf_range(-250, 250))
	match randi() % 3:
		0:
			act("%s patrols" % u.key)
			w.order_patrol([u], spot)
			if u.has("patrol"): promise("back from patrol", 900.0, func(): return Air.on_ground(u) and not u.has("patrol"), func(): return "%s air_state=%s at %s fuel=%s" % [u.key, u.get("air_state"), place(u.node.position), str(u.get("sortie_left"))], func(): return u.dead)
		1:
			act("%s flies" % u.key)
			w.order_move([u], spot)
		2:
			var bases: Array = Air.bases(w, 0)
			if bases.is_empty(): return
			act("%s is sent to a base" % u.key)
			w.order_move([u], bases[randi() % bases.size()].node.position)
	for c in craft:
		if c.node.position.y < w.height_at(c.node.position.x, c.node.position.z) - 1.5: note("aircraft under the ground", "%s air_state=%s y=%.1f ground=%.1f" % [c.key, c.get("air_state"), c.node.position.y, w.height_at(c.node.position.x, c.node.position.z)])

func missiles() -> void:
	fill_stores()
	var m = w.missiles
	if step % 2 == 0:
		var keys: Array = m.types().keys().filter(func(k): return m.locked(k) == "")
		if keys.is_empty(): return
		var key: String = keys[randi() % keys.size()]
		var plant: Array = mine(m.facility_of(key)).filter(func(b): return b.built and b.queue.size() < 3)
		if plant.is_empty(): return
		act("make " + key)
		m.produce(plant[0], key)
		return
	if w.game_time < 500.0: return
	var foes: Array = w.diplomacy.enemies_of(0)
	if foes.is_empty():
		var i: int = 1 + randi() % maxi(1, w.diplomacy.n - 1)
		if w.game_time > 600.0 and not w.diplomacy.defeated(i) and not w.diplomacy.allied(0, i):
			act("declare war")
			w.diplomacy.declare_war(0, i)
			if not w.diplomacy.at_war(0, i): note("war was declared and is not on", w.diplomacy.name_of(i))
		return
	if w.defcon != null and w.defcon.release_blocked() != "" and w.game_time > 800.0: act("release nuclear weapons"); w.defcon.authorise_release()
	var goals: Array = w.buildings.filter(func(b): return int(b.owner) in foes and not b.dead)
	if goals.is_empty(): return
	var b: Dictionary = goals[randi() % goals.size()]
	for key in m.types():
		if randi() % 3 != 0 or m.ready_platforms(key, 0).is_empty(): continue
		act("launch " + key)
		var flying: int = m.flying.size()
		var said_it: String = m.launch(key, b.root.position)
		if said_it.ends_with("launched.") and m.flying.size() <= flying: note("launched and nothing flies", key)
		if m.flying.size() > flying:
			var shot = m.flying.back()
			promise("a missile lands", 400.0, func(): return not m.flying.any(func(x): return is_same(x, shot)), func(): return "%s still flying, t=%s" % [key, str(shot.get("t"))])
		break

func diplomat() -> void:
	var d = w.diplomacy
	w.economy.res.money = maxf(w.economy.res.money, 2500.0)
	var i: int = 1 + randi() % maxi(1, d.n - 1)
	if d.defeated(i): return
	match step % 7:
		0: act("a pact is proposed"); d.propose_pact(i)
		1: act("a gift"); d.gift(i)
		2:
			act("a draft in the UN")
			var kinds: Array = ["condemn", "sanctions", "embargo", "ceasefire", "peacekeepers", "nofly", "expel", "inspection"]
			for k in kinds:
				if w.un.draft_blocked(k, i) == "": w.un.draft(k, i); break
		3: act("a vote in the UN"); w.un.cast(["yes", "no", "abstain"][randi() % 3])
		4: act("a talk about a quarrel"); if w.disputes.talks_blocked(i) == "": w.disputes.talks(i)
		5:
			var res: Array = w.market.resources()
			act("a trade route")
			w.market.open_route(i, res[randi() % res.size()], ["export", "import"][randi() % 2], 25)
		6: act("aid"); if w.aid.blocked(0, i, "package") == "": w.aid.package(0, i)

func secrets() -> void:
	fill_stores()
	var e = w.espionage
	var i: int = 1 + randi() % maxi(1, w.diplomacy.n - 1)
	match step % 5:
		0:
			if e.has_agency() and e.agents.size() < 6: act("recruit"); e.recruit()
		1, 2:
			var open: Array = e.ops().keys().filter(func(k): return e.blocked_reason(k, i) == "")
			if open.is_empty(): return
			var op: String = open[randi() % open.size()]
			act("operation " + op)
			var had: int = e.missions.size()
			var said_it: String = e.run(op, i)
			if e.missions.size() == had: note("operation not started", op + ": " + said_it)
			else:
				var mission = e.missions.back()
				promise("a spy operation ends", float(mission.ends) - e.clock + 60.0, func(): return not e.missions.any(func(x): return is_same(x, mission)), func(): return op)
		3:
			var dir = w.directorate
			act("the AI directorate")
			match randi() % 5:
				0: dir.launch_cyber(i)
				1: dir.influence(0, i)
				2: dir.steal(0, i)
				3: dir.set_alloc(["military", "economy", "intel", "research"][randi() % 4], 0.1)
				4:
					for key in w.unit_defs:
						if dir.industry.blocked(0, key) == "": dir.industry.fit(0, key); break
		4: act("AI safety"); w.directorate.set_safety([0.1, -0.1][randi() % 2])

## The numbers of a saved match, by path; the order of a list does not matter, only what a path holds in all.
func flat(v, path: String, out: Dictionary) -> void:
	if v is Dictionary:
		for k in v: flat(v[k], path + "." + ("#" if str(k).is_valid_int() else str(k)), out)
	elif v is Array:
		out[path + "[]"] = float(out.get(path + "[]", 0.0)) + v.size()
		for x in v: flat(x, path + "[*]", out)
	elif v is bool: out[path] = float(out.get(path, 0.0)) + (1.0 if v else 0.0)
	elif v is int or v is float: out[path] = float(out.get(path, 0.0)) + float(v)
	elif v is String: out[path + "=" + (v if v.length() < 24 else "…")] = float(out.get(path + "=" + (v if v.length() < 24 else "…"), 0.0)) + 1.0

## Saved, loaded into the same match, and saved again: what comes back otherwise.
func save_and_load() -> void:
	act("save and load")
	var first = JSON.parse_string(JSON.stringify(w.saves.capture()))
	var why: String = w.saves.problem_with(first)
	if why != "": note("a save the game would refuse", why); return
	w.saves.restore(first)
	restored += 1
	promises.clear()
	still.clear()
	last_target = null
	hear()
	var second = JSON.parse_string(JSON.stringify(w.saves.capture()))
	var a := {}
	var b := {}
	flat(first, "", a)
	flat(second, "", b)
	for path in a:
		if path.contains("heading") or path.begins_with(".date") or path.ends_with("wound_deficit"): continue
		var was: float = a[path]
		var now: float = b.get(path, 0.0)
		if absf(was - now) > maxf(0.02 * absf(was), 0.6): note("save differs: " + path.left(90), "%s -> %s" % [snappedf(was, 0.01), snappedf(now, 0.01)])
	for path in b:
		if not a.has(path) and not path.begins_with(".date") and not path.ends_with("player_choice=") and absf(b[path]) > 0.6: note("save differs: " + path.left(90), "nothing -> %s" % snappedf(b[path], 0.01))

func saver() -> void:
	if step % 25 == 10: save_and_load()
	if step % 6 == 0: act("speed"); w.change_speed([-1, 1][randi() % 2])
	if step % 9 == 0: w.world_view.go_to(randi() % 3)

# ---------------------------------------------------------------- the desk: windows and buttons

const WINDOWS := ["_win", "_rs", "_cabinet", "_log_box", "_help", "_letter_box", "_why", "_prod", "_end_box"]
const NEVER := ["Quit", "Main menu", "Exit", "Testing", "Cheat", "Restart", "New game", "Load", "Give up", "Surrender", "Resign"]

func buttons_in(node: Node) -> Array:
	return node.find_children("*", "BaseButton", true, false).filter(func(b): return b.is_visible_in_tree() and not b.disabled and not NEVER.any(func(x): return str(b.get("text")).containsn(x) or b.tooltip_text.containsn(x)))

func open_window() -> String:
	var hud: Node = w.hud
	var kinds := ["research", "cabinet", "log", "help", "build", "diplomacy", "market", "intel", "territory", "works", "defence", "ordnance", "un", "why", "card", "unit"]
	var which: String = kinds[randi() % kinds.size()]
	hud.close_windows()
	act("open " + which)
	match which:
		"research": hud.toggle_research()
		"cabinet": hud.toggle_cabinet()
		"log": hud.toggle_log()
		"help": hud.toggle_help()
		"build": hud.set_production_open(true)
		"why": hud.why((w.economy.RESOURCES + ["army", "citizens", "happiness", "support", "land", "research", ""])[randi() % (w.economy.RESOURCES.size() + 7)])
		"card":
			var own := mine()
			if not own.is_empty(): w.select_building(own[randi() % own.size()])
		"unit":
			var own: Array = w.units.filter(func(u): return int(u.owner) == 0 and not u.dead)
			own.shuffle()
			choose_units(own.slice(0, 1 + randi() % 6))
		_: hud.toggle_panel(which, true)
	return which

## What a player could see change: the texts and lights of the interface, the purse, the log.
func looks() -> int:
	var out := PackedStringArray([str(int(w.economy.res.money)), str(w.hud.notice_log.size()), str(w.hud.notice_log.back()) if not w.hud.notice_log.is_empty() else "", w.order_mode, str(w.placing), str(w.cam_focus), str(w.cam_dist_target), str(w.game_speed), str(paused), str(w.missile_aim)])
	for c in w.hud.find_children("*", "Control", true, false):
		if not c.is_visible_in_tree(): continue
		if c is Label: out.append(c.text)
		elif c is BaseButton: out.append("%s%s%s" % [c.get("text"), c.button_pressed, c.disabled])
		elif c is ScrollContainer: pass
		else: out.append(c.name if not str(c.name).begins_with("@") else c.get_class())
	return hash("|".join(out))

## With shots=<seconds between them> and a display: pictures of the match as it is, for the eye to judge.
func photograph(name: String) -> void:
	if not args.has("shots") or DisplayServer.get_name() == "headless" or w.game_time < shot_at: return
	shot_at = w.game_time + float(args.shots)
	RenderingServer.render_loop_enabled = true   # (off the rest of the time: a cloud machine draws a frame in seconds)
	for i in range(5): await process_frame
	await RenderingServer.frame_post_draw
	var dir := ProjectSettings.globalize_path("res://../../build/%s/shots" % args.get("out", "hundred"))
	DirAccess.make_dir_recursive_absolute(dir)
	root.get_texture().get_image().save_jpg("%s/%03d-%04d-%s.jpg" % [dir, int(args.get("n", "1")), int(w.game_time), name], 0.85)
	RenderingServer.render_loop_enabled = false

func desk() -> void:
	if args.has("shots") and randi() % 2 == 0:   # the battlefield itself
		w.hud.close_windows()
		var own: Array = w.units.filter(func(u): return int(u.owner) == 0 and not u.dead)
		if not own.is_empty(): w.cam_focus = own[randi() % own.size()].node.position
		w.cam_dist_target = [45.0, 80.0, 150.0][randi() % 3]
		await wait(2.0)
		await photograph("field")
	var which := open_window()
	await process_frame
	await process_frame
	await photograph(which)
	await read_screen(which)
	for i in range(3 if plan == "masher" else 2):
		if w.game_over != "": return
		var some := buttons_in(w.hud)
		if some.is_empty(): return
		var inside: Array = some.filter(func(b): return w.hud._win.is_ancestor_of(b)) if w.hud._win.visible else []
		var b: BaseButton = (inside if not inside.is_empty() and randi() % 4 > 0 else some)[0]
		var pool: Array = inside if not inside.is_empty() and randi() % 4 > 0 else some
		b = pool[randi() % pool.size()]
		var face := str(b.get("text")) if str(b.get("text")) not in ["", "<null>"] else (b.tooltip_text.left(40) if b.tooltip_text != "" else str(b.name))
		var tab: String = which + ":" + face.left(40)
		if b.tooltip_text == "" and str(b.get("text")) in ["", "<null>"] and not b.has_meta("action_help"): note("button without words", "%s %s" % [which, b.get_path()])
		act("press %s" % tab)
		var toggled: bool = b.toggle_mode and b.button_pressed
		var before := looks()
		if b.toggle_mode: b.button_pressed = not b.button_pressed   # as a click does
		if b is OptionButton:
			if b.item_count > 0:
				var item: int = randi() % b.item_count
				b.select(item); b.item_selected.emit(item)
		else: b.pressed.emit()
		await process_frame
		await process_frame
		var tally: Array = pressed.get_or_add(tab, [0, 0])
		tally[0] += 1
		if is_instance_valid(w.hud) and looks() == before and not toggled: tally[1] += 1
		await read_screen(which)
	if w.placing: w.cancel_placement()
	w.order_mode = ""
	if w.hud.has_method("modal_input_active") and w.hud.modal_input_active() and w.game_over == "":
		if w.hud._un_sessions != null and w.hud._un_sessions.screen.visible: w.hud._un_sessions.screen.hide()
		if is_instance_valid(w.hud._diplomatic_contact_screen): w.hud._diplomatic_contact_screen.hide()
	if paused and w.game_over == "": paused = false
	if w.game_speed <= 0.0: w.set_speed(1.0)

var leaks := RegEx.create_from_string("%[sdf]\\b|<null>|\\bnull\\b|\\bnan\\b|\\binf\\b|\\bInvalid\\b|\\[\\]|\\{|\\}|Vector[23]|Object#|\\$-|--\\d|\\b[a-z]+[A-Z][a-zA-Z]+\\b|\\b[a-z]+_[a-z]+\\b|\\s,|\\.\\.(?!\\.)(?<!\\.\\.\\.)|\\bof 0\\b| 1 (units|days|men|soldiers|buildings|hexes|agents|towns|ships|turns|years)\\b")

func read_screen(which: String) -> void:
	for i in range(8): await process_frame   # (the panels take their places four times a second)
	if not is_instance_valid(w) or not is_instance_valid(w.hud): return
	var view := root.get_visible_rect().size
	for c in w.hud.find_children("*", "Control", true, false):
		if not c.is_visible_in_tree(): continue
		var text := ""
		if c is Label or c is Button or c is RichTextLabel: text = c.text
		for words in [text, c.tooltip_text]:
			if words == "" or words.contains("://") or spoken.has(words.hash()): continue
			spoken[words.hash()] = true
			var hit := leaks.search(words)
			if hit != null: note("odd text \"%s\"" % hit.get_string().left(30), "%s: %s" % [which, words.left(140).replace("\n", " / ")])
		if text == "" or c.size.x < 1.0: continue
		var box: Rect2 = c.get_global_rect()
		if c is Button and c.clip_text == false and c.get_minimum_size().x > c.size.x + 1.5 and c.is_inside_tree(): note("text wider than its button", "%s: %s" % [which, text.left(60)])
		if c is Label and c.autowrap_mode == TextServer.AUTOWRAP_OFF and c.clip_text and c.text_overrun_behavior == TextServer.OVERRUN_NO_TRIMMING:
			var need: float = c.get_theme_font("font").get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, c.get_theme_font_size("font_size")).x
			if need > c.size.x + 3.0: note("text cut off", "%s: %s" % [which, text.left(60)])
		var scrolled := false
		var up: Node = c.get_parent()
		while up != null and up != w.hud:
			if up is ScrollContainer or up is Control and up.clip_contents: scrolled = true; break
			up = up.get_parent()
		if not scrolled and (box.end.x > view.x + 4.0 or box.position.x < -4.0 or box.end.y > view.y + 4.0 or box.position.y < -4.0):
			note("off the screen", "%s at %s: \"%s\" %s" % [which, str(view), text.left(50), str(box)])
	# What lies over what: only the panels directly on the screen.
	var panels: Array = w.hud.get_children().filter(func(c): return c is PanelContainer and c.is_visible_in_tree() and c.modulate.a > 0.5 and c.size.x > 30.0 and c.size.y > 20.0)
	for i in range(panels.size()):
		for k in range(i + 1, panels.size()):
			var both: Rect2 = panels[i].get_global_rect().intersection(panels[k].get_global_rect())
			if both.get_area() > 900.0 and both.size.x > 12.0 and both.size.y > 12.0:
				if title_of(panels[k]) in WINDOWS: continue   # (an open window lies over the rest, and can be moved)
				note("panels overlap: " + " x ".join([title_of(panels[i]), title_of(panels[k])]), "%s at %s, %s" % [which, str(view), str(both)])

func title_of(p: Control) -> String:
	for v in ["_win", "_rs", "_cabinet", "_log_box", "_help", "_letter_box", "_why", "_minimap", "_sel", "_prod", "_end_box", "_id_box", "_dock"]:
		if is_same(w.hud.get(v), p): return v
	if not str(p.name).begins_with("@"): return str(p.name)
	for l in p.find_children("*", "Label", true, false):
		if l.is_visible_in_tree() and l.text != "": return "\"" + l.text.left(18) + "\""
	return "a panel"

func strip_is_true() -> void:
	w.hud.strip.refresh()
	for key in w.hud._chips:
		var shown: String = w.hud._chips[key][0].text
		if shown != w.hud.compact_number(w.economy.res.get(key, 0.0)): note("the strip shows another number", "%s %s, has %s" % [key, shown, w.economy.res.get(key)])

# ---------------------------------------------------------------- hands on keyboard and mouse

func mash() -> void:
	var size := root.get_visible_rect().size
	for i in range(8):
		var at := Vector2(randf() * size.x, randf() * size.y)
		var roll := randi() % 10
		if roll < 4:
			var e := InputEventKey.new()
			var keys := [KEY_A, KEY_B, KEY_C, KEY_D, KEY_E, KEY_F, KEY_G, KEY_H, KEY_I, KEY_K, KEY_L, KEY_M, KEY_N, KEY_O, KEY_P, KEY_Q, KEY_R, KEY_S, KEY_T, KEY_U, KEY_V, KEY_X, KEY_Y, KEY_Z, KEY_1, KEY_2, KEY_3, KEY_TAB, KEY_ESCAPE, KEY_DELETE, KEY_HOME, KEY_PERIOD, KEY_COMMA, KEY_F1, KEY_F2, KEY_F3]
			e.keycode = keys[randi() % keys.size()]
			e.physical_keycode = e.keycode
			e.shift_pressed = randi() % 6 == 0
			e.pressed = true
			act("key " + OS.get_keycode_string(e.keycode))
			root.push_input(e)
			var up: InputEventKey = e.duplicate()
			up.pressed = false
			root.push_input(up)
		else:
			var button: int = [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN][randi() % 5]
			act("mouse %d at %s" % [button, str(at.round())])
			var move := InputEventMouseMotion.new()
			move.position = at; move.global_position = at
			root.push_input(move)
			var to := at + (Vector2(randf_range(-300, 300), randf_range(-200, 200)) if roll > 7 else Vector2.ZERO)
			for down in [true, false]:
				var e := InputEventMouseButton.new()
				e.position = at if down else to; e.global_position = e.position
				e.button_index = button; e.pressed = down
				root.push_input(e)
		await process_frame
		hear()
		if w.menu != null and w.menu._root != null and w.menu._root.is_visible_in_tree(): w.menu.close()
		if paused and w.game_over == "": paused = false
	if w.game_speed <= 0.0: w.set_speed(1.0)

# ---------------------------------------------------------------- what stands still, and what makes no sense

func watch() -> void:
	var half: float = float(w.map.mapSize) * 0.5
	var now: float = w.game_time
	var alive := {}
	for u in w.units:
		if u.dead or u.get("stowed", false) or not is_instance_valid(u.node): continue
		var id: int = u.node.get_instance_id()
		alive[id] = true
		var p: Vector3 = u.node.position
		var who := "%s of nation %d at %s" % [u.key, u.owner, place(p)]
		if not p.is_finite(): note("a unit nowhere", who); continue
		if maxf(absf(p.x), absf(p.z)) > half + (160.0 if u.get("fly", false) or u.get("naval", false) else 0.5): note("off the map: " + u.key, who)
		if float(u.hp) <= 0.0 or is_nan(float(u.hp)): note("alive without health", who)
		if float(u.hp) > float(u.max_hp) * 1.02: note("healthier than whole: " + u.key, "%s %d/%d" % [who, int(u.hp), int(u.max_hp)])
		var ground: float = w.height_at(p.x, p.z)
		if u.get("naval", false):
			if ground > 2.0 and maxf(absf(p.x), absf(p.z)) <= half: note("ship on land: " + u.key, who)
		elif not u.get("fly", false) and u.get("garrisoned_in") == null and u.get("garrison_building") == null:
			if p.y < ground - 1.5: note("under the ground: " + u.key, "%s y=%.1f ground=%.1f" % [who, p.y, ground])
			if p.y > ground + 6.0: note("in the air on foot: " + u.key, "%s y=%.1f ground=%.1f" % [who, p.y, ground])
			if w.is_water(p) and not u.get("amphibious", false): note("standing in the sea: " + u.key, who)
		# Sent somewhere and not moving at all for a minute and a half.
		var s: Dictionary = still.get_or_add(id, {"p": p, "t": now})
		var waits: bool = u.target == null or u.get("enemy") != null or u.has("retreating") or u.has("convoy") or Air.on_ground(u) and u.get("fly", false) or w.disabled(u) or u.get("garrisoned_in") != null or str(u.get("operating_shortage", "")) != ""   # (out of fuel: by design)
		if waits or p.distance_to(s.p) > 2.0:
			s.p = p; s.t = now
		elif now - s.t > 90.0:
			note("stands though sent: " + u.key, "%s target=%s stuck=%s holding=%s build_site=%s" % [who, str(u.target), str(u.get("stuck")), str(u.get("holding")), u.build_site != null])
			if args.has("dump"): dump(u)
			s.t = now + 600.0
	for b in w.buildings:
		if b.dead: continue
		var id: int = b.root.get_instance_id()
		alive[id] = true
		var who := "%s of nation %d at %s" % [b.key, b.owner, place(b.root.position)]
		if float(b.hp) <= 0.0 or float(b.hp) > float(b.max_hp) * 1.02: note("a building's health", "%s %d/%d" % [who, int(b.hp), int(b.max_hp)])
		var s: Dictionary = still.get_or_add(id, {"v": -1.0, "t": now})
		var at_war: bool = not w.diplomacy.enemies_of(b.owner).is_empty()
		var value: float = -1.0
		if not b.built and not w.GreatWorks.is_work(b.key): value = float(b.progress)
		elif b.built and not b.queue.is_empty() and b.get("supplied", true) and not w.disabled(b) and not b.has("holder"): value = float(b.queue_prog) + 10.0 * b.queue.size()
		if value < 0.0 or absf(value - float(s.v)) > 0.0001:
			s.v = value; s.t = now
		elif now - s.t > 240.0:
			var last_words := ""
			if b.built: note("a line stands still: %s making %s" % [b.key, b.queue[0]], "%s progress=%.2f" % [who, float(b.queue_prog)])
			else: note("a site stands still: " + b.key, "%s progress=%.2f war=%s workers=%d told=%s" % [who, float(b.progress), at_war, w.units.filter(func(u): return not u.dead and int(u.owner) == int(b.owner) and u.key == "worker").size(), b.get("unreachable_told", false)])
			if args.has("dump"):
				dump(b)
				for u in w.units: if not u.dead and int(u.owner) == int(b.owner) and u.key == "worker": dump(u)
			s.t = now + 900.0
	for id in still.keys():
		if not alive.has(id): still.erase(id)
	for k in w.economy.res:
		var v := float(w.economy.res[k])
		if is_nan(v) or v < -0.01: note("a store below nothing", "%s=%s" % [k, v])
		if k != "money" and v > float(w.economy.caps.get(k, INF)) * 1.05 + 1.0: note("a store past its room", "%s=%d of %d" % [k, int(v), int(w.economy.caps.get(k, 0))])
	if w.economy.happiness < 0.0 or w.economy.happiness > 100.0: note("happiness out of bounds", str(w.economy.happiness))
	for id in range(w.map.nations.size()):
		if id > 0 and w.diplomacy.defeated(id): continue
		if w.support != null and (w.support.value(id) < 0.0 or w.support.value(id) > 100.0): note("support out of bounds", str(w.support.value(id)))
		if id > 0 and (is_nan(float(w.market.ai_nation(id).money)) or float(w.market.ai_nation(id).money) < -1.0): note("a rival's purse below nothing", "%d: %s" % [id, w.market.ai_nation(id).money])

## With dump=1: everything plain that a unit or a building carries, to see why it stands.
func dump(e: Dictionary) -> void:
	var out := PackedStringArray()
	for k in e:
		var v = e[k]
		if v is Dictionary: out.append("%s={%s}" % [k, v.get("key", v.get("kind", ""))])
		elif v is bool or v is int or v is float or v is String or v is Vector3 or v == null: out.append("%s=%s" % [k, v])
		elif v is Array or v is PackedVector3Array: out.append("%s[%d]" % [k, v.size()])
	print("DUMP at %s: %s" % [e.node.position, " ".join(out)])

# ---------------------------------------------------------------- the match

func settings(n: int) -> Dictionary:
	var maps: Array = ["island", "mirrored"] + Maps.MAPS.keys()
	var nations: int = Setup.NATIONS.size()
	var i := n - 1
	plan = PLANS[i % PLANS.size()] if not args.has("plan") else args.plan
	var map_key: String = maps[(i * 5 + i / 10) % maps.size()]
	var level: String = Setup.LEVELS[(i / 10 + i) % 3]
	var out := {"map": map_key, "nation": (i * 7 + 3) % nations, "players": clampi(2 + (i * 3 + i / 10) % 5, 2, Setup.capacity(map_key)), "pace": 1.0, "style": "standard", "levels": [level, level, level, level, level, level, level], "opening": "light", "progression": true, "start": ["scratch", "city", "country"][i % 3]}
	if plan in ["fieldworks", "groups", "masher"] and i / 10 % 4 == 3: out.style = ["defence", "frontline"][i / 40 % 2]
	if plan == "masher" and i / 10 % 4 == 1: out.style = "sandbox"
	if out.style != "standard": for k in ["opening", "progression", "start"]: out.erase(k)
	if i % 9 == 8: out.politics = false
	args.level = level
	late = not plan in TRAINING_GROUND and i / 10 % 2 == 1 and out.style == "standard"
	args.temper = ["war", "careful", "peace"][(i / 10) % 3] if plan != "diplomat" else "peace"
	args.attack = str([600, 900, 1200][i % 3])
	return out

func run() -> void:
	var n := int(args.get("n", "1"))
	OS.add_logger(catcher)
	var cfg := settings(n)
	if args.has("map"): cfg.map = args.map
	set_meta("match_config", cfg)
	seed(n)
	change_scene_to_file("res://world.tscn")
	for i in range(20000):
		await process_frame
		if current_scene != null and current_scene.get("menu") != null and current_scene.get("nav_ready") == true:
			w = current_scene
			break
	if w == null: print("HUNDRED FATAL the world never became ready"); quit(2); return
	var old = w.menu
	w.menu = QuietMenu.new(); w.add_child(w.menu); w.menu.setup(w); old.queue_free()
	w.start_match(args.level)
	w.menu.close()
	w.saves.autosave_every = 0
	w.menu.set_fullscreen(false)
	root.size = SIZES[n % SIZES.size()]
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 10
	seed(n)
	me.level = args.level
	var who: String = Setup.NATIONS[cfg.nation]
	print("HUNDRED START n=%d plan=%s nation=%s %s" % [n, plan, who, JSON.stringify(w.match_config)])
	hear()
	if args.has("shots"): RenderingServer.render_loop_enabled = false
	prepare()
	var cap := float(args.get("cap", "1500"))
	var wall := float(args.get("wall", "300")) * 1000.0
	var began := Time.get_ticks_msec()
	var minute := began
	while w.game_time < cap and w.game_over == "" and Time.get_ticks_msec() - began < wall:
		doing = "the game runs"
		var before := Time.get_ticks_usec()
		await wait(STEP)
		slowest = maxf(slowest, (Time.get_ticks_usec() - before) / 1000.0 / STEP)
		hear()
		step += 1
		me.age = w.game_time
		me.tech = w.research.era * 2.0
		act("answer"); answer()
		act("run the country"); build(); train(); _command()
		if plan != "fieldworks": act("fight"); fight()
		if step % 5 == 0: act("trade and study"); link_towns(); study(); trade(); spend_wealth()
		if step % 10 == 0: act("quarrels"); sue(); settle_quarrels()
		play()
		judge()
		if step % (4 if plan == "masher" else 6) == 0: await desk()
		if plan == "masher" and step % 3 == 0: await mash()
		if step % 4 == 0: act("watch"); watch(); strip_is_true()
		if plan != "saver" and step == 130: save_and_load()
		if step % 7 == 0: w.world_view.go_to([0, 0, 0, 1, 2][randi() % 5])
		read_news()
		if step % 20 == 0: rows.append(row())
		if args.has("endless") and w.victory != null: w.victory.economic_since.clear()   # (the stores this player is given would win in five minutes)
	hear()
	var ended: String = w.game_over
	if ended != "":
		act("the end screen")
		await process_frame
		await process_frame
		await read_screen("end")
		w.continue_after_end()
		await wait(10.0)
		hear()
	rows.append(row())
	var result := {"n": n, "plan": plan, "nation": who, "config": w.match_config, "level": args.level, "size": str(root.size), "result": ended, "t": int(w.game_time), "wall": (Time.get_ticks_msec() - began) / 1000,
		"late": late, "acts": acts, "slowest_ms": int(slowest), "finds": finds, "promises": kept, "pressed": pressed, "restored": restored, "steps": step, "rows": [rows[0], rows[-1]], "news": news.slice(-60), "nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT), "orphans": Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)}
	var dir := ProjectSettings.globalize_path("res://../../build/%s" % args.get("out", "hundred"))
	DirAccess.make_dir_recursive_absolute(dir)
	var f := FileAccess.open("%s/%03d.json" % [dir, n], FileAccess.WRITE)
	f.store_string(JSON.stringify(result)); f.close()
	print("HUNDRED DONE n=%d %s t=%d wall=%d finds=%d" % [n, ended if ended != "" else "open", result.t, result.wall, finds.size()])
	for k in finds: print("  %d x %s | %s" % [finds[k].count, k, finds[k].examples[0]])
	quit(0)

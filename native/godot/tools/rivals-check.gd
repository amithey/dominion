extends SceneTree
## Rivals use what the player can (native/RIVALS-2026-12-25.md): the army they keep, the towns they choose, divisions that
## take, hold and go on, raids, landings that move inland, terms, sanctions, promises, ultimatums, blockades, saves.
const Command := preload("res://scripts/ai_command.gd")
const Statecraft := preload("res://scripts/ai_statecraft.gd")
const Policies := preload("res://scripts/national_policies.gd")
var passed := 0
var failed := 0
var w: Node

func ok(cond: bool, msg: String) -> void:
	if cond: passed += 1
	else: failed += 1
	print(("ok   " if cond else "FAIL ") + msg)

func _initialize() -> void: call_deferred("_run")

func wipe() -> void:
	w.drills.clear()
	w.divisions.clear()
	for u in w.units: u.node.queue_free()
	w.units.clear()

func squad(n: int, at: Vector3, owner: int, key := "soldier") -> Array:
	var out := []
	for i in range(n): out.append(w.spawn_unit(key, w.divisions._ground(at + Vector3((i % 6 - 3) * 2.6, 0, (i / 6) * 3.0)), owner))
	return out

func letters() -> Array:
	return w.hud._letters.map(func(l): return str(l[0]))

func drop_letters() -> void:
	w.hud._letters.clear()
	if w.hud._letter_box != null:
		w.hud._letter_box.queue_free()
		w.hud._letter_box = null

func war(a: int, b: int, on: bool) -> void:
	w.diplomacy.set_flag(w.diplomacy.war, a, b, on)

## A town for `owner` somewhere near `from`, where the rules allow one.
func town(owner: int, from: Vector3) -> Dictionary:
	for ring in range(5, 14):
		for k in range(24):
			var at: Vector3 = w.snap_to_hex(from + Vector3(cos(k * TAU / 24.0), 0, sin(k * TAU / 24.0)) * ring * 14.0)
			var i: int = w.territory.cell_of(at)
			var was: int = w.territory.owner_of[i]
			w.territory.owner_of[i] = owner
			if w.site_problem("villageCenter", at, owner) == "" and Command.walkable(w, from + Vector3(16, 0, 0), at):
				return w.place_building("villageCenter", at, owner, true)
			w.territory.owner_of[i] = was
	return {}

func _run() -> void:
	seed(5)
	set_meta("match_config", {"map": "continent", "players": 3, "nation": 0, "style": "standard", "fog": false, "levels": ["hard", "hard", "hard", "hard"]})
	change_scene_to_file("res://world.tscn")
	for _i in range(40000):
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true and current_scene.get("menu") != null:
			w = current_scene
			break
	w.start_match("hard")
	if w.menu.get("_root") != null: w.menu._root.hide()
	paused = false
	preload("res://tools/test_kit.gd").quiet(w, ["levels", "support"])
	await process_frame
	w.set_physics_process(false)      # (every step here is called by hand)
	w.ai.set_physics_process(false)
	w.diplomacy.set_process(false)
	drop_letters()
	var dv: RefCounted = w.divisions
	var s: RefCounted = w.standoffs
	var d: Node = w.diplomacy
	var n: Dictionary = w.ai.nations[0]
	var m: Dictionary = w.ai.nations[1]
	for a in range(d.n):
		for b in range(a): d.set_score(a, b, 0.0)

	# ---- the army it keeps
	w.game_time = 300.0
	var peace: int = Command.wanted_army(w, w.ai, n)
	war(1, 2, true)
	var at_war: int = Command.wanted_army(w, w.ai, n)
	w.game_time = 1600.0
	var late: int = Command.wanted_army(w, w.ai, n)
	ok(peace < at_war and at_war < late and late == int(w.ai.row(n).maxArmy), "a rival's army grows with war and with time: %d, %d, %d" % [peace, at_war, late])
	n.level = "easy"
	ok(Command.wanted_army(w, w.ai, n) < late / 2, "an easy rival keeps a smaller one")
	n.level = "hard"

	# ---- what it goes for, and how
	wipe()
	var home: Dictionary = w.ai.hq(1)
	var foe_home: Dictionary = w.ai.hq(2)
	var village := town(2, foe_home.root.position)
	ok(not village.is_empty(), "(a village to fight over)")
	var men := squad(12, home.root.position + Vector3(30, 0, 30), 1, "tank")
	var goal: Dictionary = Command.objective(w, 1, men, home.root.position)
	ok(not goal.is_empty() and goal.hall.key in Command.HALLS and int(goal.hall.owner) == 2, "it chooses an enemy town")
	squad(14, village.root.position + Vector3(12, 0, 12), 2, "tank")
	ok(Command.odds(w, men, 1, village.root.position) < 0.5 and Command.odds(w, men, 1, foe_home.root.position) > 0.9, "it weighs who defends it")
	ok(is_same(Command.objective(w, 1, men, home.root.position).hall, foe_home), "and goes where the enemy is not")
	wipe()
	men = squad(16, home.root.position + Vector3(30, 0, 30), 1, "tank")
	ok(Command.wave(w, w.ai, n, home), "an attack that is due is set in motion")
	var on: Array = dv.of(1).filter(func(x): return not x.has("guard"))
	ok(on.size() == 1 and on[0].plan.get("kind", "") in ["attack", "encircle"], "as a division with a plan")
	ok(dv.of(1).any(func(x): return x.has("guard")), "while part of the army guards its towns")
	var before: int = dv.of(1).size()
	Command.wave(w, w.ai, n, home)
	ok(dv.of(1).size() == before, "the next wave does not break up a division at its task")

	# Against bad odds it strikes at the enemy's works, or waits and gathers.
	wipe()
	men = squad(6, home.root.position + Vector3(30, 0, 30), 1, "tank")
	for b in w.buildings:
		if int(b.owner) == 2 and not b.dead and b.key in Command.HALLS: squad(16, b.root.position + Vector3(14, 0, 14), 2, "tank")
	n.held_back = 0
	Command.wave(w, w.ai, n, home)
	ok(dv.of(1).is_empty() or dv.of(1)[0].plan.get("kind", "") == "raid", "against bad odds it raids or waits (%s)" % ("waits" if dv.of(1).is_empty() else "raids"))
	for i in range(Command.PATIENCE + 1): Command.wave(w, w.ai, n, home)
	ok(not dv.of(1).is_empty(), "but not for ever")

	# ---- a town taken, held and left behind
	wipe()
	men = squad(8, village.root.position + Vector3(8, 0, 8), 1)
	var div: Dictionary = dv.form(men, 1)
	div.order = "attack"
	div.goal = village.root.position
	div.reached = true
	w.towns.of(village).mayor.loyalty = 50.0   # (a much-loved mayor would not be asked: the dice decide who it is)
	Command.watch(w, div)
	ok(int(village.owner) == 1 or w.towns.of(village).has("asked"), "an undefended town is asked to surrender")
	if int(village.owner) != 1:
		w.towns._siege(village, 1.0)
		ok(int(w.towns.of(village).by) == 1, "and its centre is held until it falls")
		w.towns.capture_town(village, 1)
	div.org = 30.0
	Command.watch(w, div)
	ok(men.any(func(u): return not u.has("division")) and div.order == "reserve", "men stay to hold it, and the tired rest falls back")
	var r: Dictionary = w.towns.of(village)
	r.policy = "military"
	r.resistance = 60.0
	r.quiet = 0.2
	n.level = "hard"
	Statecraft._govern(w, 1, n)
	ok(r.policy == "autonomy", "a town it cannot garrison is given autonomy")
	r.compliance = 80.0
	r.resistance = 5.0
	w.politics.state[1].laws.occupied = 1
	Statecraft._govern(w, 1, n)
	ok(not w.towns.occupied(village), "and annexed when its people are ready")

	# ---- raids and landings
	wipe()
	men = squad(5, village.root.position + Vector3(24, 0, 0), 2)
	div = dv.form(men, 2)
	dv.command(div, "raid", dv.centre(div))
	dv.execute(div)
	dv._live(div, men, 1.0)
	ok(div.order == "raid" and div.reached, "a raid stays to strike when it arrives")
	w.game_time += dv.RAID_TIME + 1.0
	dv._live(div, men, 1.0)
	ok(div.order == "withdraw", "and then comes home")
	div.order = "defend"
	div.plan = {}
	div.onward = Command.pack(village.root.position)
	Command.watch(w, div)
	ok(div.plan.get("kind", "") == "attack" and not div.has("onward"), "a division that has landed goes on inland")

	# ---- terms for the surrounded
	wipe()
	war(0, 1, true)
	men = squad(4, village.root.position + Vector3(30, 0, 0), 0)
	div = dv.form(men, 0)
	div.cut = true
	div.supply = 0.0
	div.org = 5.0
	squad(4, village.root.position + Vector3(50, 0, 0), 1)
	drop_letters()
	Command.offer_terms(w)
	ok(w.hud._letter_box != null and div in dv.all, "a rival offers your surrounded division terms, and waits for your answer")
	drop_letters()
	war(0, 1, false)
	wipe()

	# ---- sanctions, and their end
	for id in s.influence: s.influence[id] = 60.0
	Statecraft._foreign(w, n)
	ok(Policies.on(w, "sanction", 1, 2) and float(s.influence[1]) < 60.0, "a rival at war puts its enemy under sanctions, and pays for them")
	Statecraft._foreign(w, n)
	ok(Policies.on(w, "embargo", 1, 2), "then stops its exports")
	Statecraft.peace(w, 1, 2)
	ok(not d.at_war(1, 2) and not Policies.on(w, "sanction", 1, 2) and not Policies.on(w, "embargo", 1, 2), "peace between rivals ends them")
	w.power_effects.clear()
	s.influence[1] = 60.0
	d.set_score(1, 0, -60.0)
	d.set_score(1, 2, 0.0)
	w.disputes.note(0, 1, "border")
	w.disputes.of(0, 1).heat = 60.0
	w.game_time = maxf(w.game_time, 700.0)
	Statecraft._foreign(w, n)
	ok(Policies.on(w, "sanction", 1, 0), "a government whose quarrel with you has grown tense puts you under sanctions in peace")
	d.set_score(1, 0, 0.0)
	w.game_time += 200.0
	Policies.reconsider(w)
	ok(not Policies.on(w, "sanction", 1, 0), "and lifts them when relations mend")

	# ---- promises
	squad(10, home.root.position + Vector3(30, 0, 30), 1)
	squad(6, foe_home.root.position + Vector3(30, 0, 30), 2)
	squad(8, w.start + Vector3(30, 0, 30), 0)
	s.guarantees.clear()
	s.influence[1] = 60.0
	d.set_score(1, 2, 60.0)
	d.set_score(0, 2, -60.0)
	Statecraft._foreign(w, n)
	ok(s.guarantees.any(func(g): return int(g.by) == 1 and int(g.of) == 2), "a rival guarantees a friend you threaten")
	s.credibility[1] = 100.0
	var kept := 0
	for i in range(30):
		if Statecraft.keeps_word(w, 1, 0): kept += 1
	ok(kept > 15, "one whose word is good keeps it (%d of 30)" % kept)
	d.declare_war(0, 2)
	ok(s.guarantees.is_empty(), "when you attack, it has to choose (%s)" % ("war" if d.at_war(1, 0) else "it looks away"))
	for a in range(d.n):
		for b in range(a): war(a, b, false)
	s.red_lines.clear()
	s.influence[1] = 60.0
	s.draw_line(0, "war", 1)
	d.set_score(1, 0, -20.0)
	d.declare_war(0, 2)
	ok(s.red_lines.any(func(l): return l.get("crossed", false)), "a new war crosses the line a rival drew")
	Statecraft._foreign(w, n)
	ok(d.at_war(1, 0) or Policies.on(w, "sanction", 1, 0), "and it answers")
	var trust: float = s.credibility_of(1)
	s._lines(w.game_time)
	ok(s.red_lines.is_empty() and s.credibility_of(1) >= trust, "with its word intact")
	for a in range(d.n):
		for b in range(a): war(a, b, false)

	# ---- an ultimatum
	squad(20, home.root.position + Vector3(40, 0, 0), 1, "tank")
	var gave := 0
	var fought := 0
	for i in range(16):
		w.ai.nations[1].money = 5000.0
		if Statecraft.ultimatum(w, 1, 2): gave += 1
		else:
			fought += 1
			war(1, 2, false)
	ok(gave > 0 and fought > 0, "the weaker rival gives way, or there is war (%d, %d)" % [gave, fought])

	# ---- missiles between rivals spare the capital
	war(1, 2, true)
	var silo := {}
	for ring in range(3, 12):
		for k in range(24):
			var at: Vector3 = w.snap_to_hex(home.root.position + Vector3(cos(k * TAU / 24.0), 0, sin(k * TAU / 24.0)) * ring * 12.0)
			if silo.is_empty() and w.site_problem("missileSilo", at, 1) == "": silo = w.place_building("missileSilo", at, 1, true)
	ok(not silo.is_empty(), "(a silo to fire from)")
	town(2, foe_home.root.position)
	w.map.nations[1].missile_km = {}
	for key in w.missiles.types(): w.map.nations[1].missile_km[key] = 20000.0   # (whom it chooses; how far it reaches: missiles-real-check.gd)
	var shot := {}
	for i in range(40):
		n.money = 5000.0
		w.missiles.flying.clear()
		var fired: Dictionary = w.ai.missile_strike(n, home, 7.0)
		if fired.has("to"): shot[w.territory.owner_at(fired.to)] = Vector2(fired.to.x - foe_home.root.position.x, fired.to.z - foe_home.root.position.z).length()
	ok(shot.has(2) and not shot.has(0) and shot.values().all(func(x): return x > 5.0), "missiles go at the enemy, and not at a rival's capital")
	w.missiles.flying.clear()

	# ---- ships on station are left there
	var ship: Dictionary = w.spawn_unit("gunboat", home.root.position, 1)
	w.reach.blockades.append({"by": 1, "on": 2, "at": ship.node.position, "since": w.game_time, "strength": 0.0, "empty": 0.0, "asked": w.game_time})
	ok(w.reach.on_station(ship), "a ship in a blockade is on station")
	w.reach.blockades.clear()

	# ---- saves
	wipe()
	men = squad(6, home.root.position + Vector3(30, 0, 30), 1)
	div = dv.form(men, 1)
	Command.muster(w, div, "sealift", home.root.position, village.root.position, foe_home.root.position)
	var text := JSON.stringify(dv.capture())
	dv.restore(JSON.parse_string(text))
	var again: Dictionary = dv.of(1)[0]
	ok(again.has("muster") and Command.at_of(again.onward).distance_to(foe_home.root.position) < 0.1, "a save keeps where a division is bound")
	print("%d ok, %d failed" % [passed, failed])
	print("RIVALS %s" % ("PASS" if failed == 0 else "FAIL"))
	quit(0 if failed == 0 else 1)

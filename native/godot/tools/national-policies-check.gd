extends SceneTree
## National policies (national_policies.gd): sanctions, export controls, bans, cuts, guarantees and standing
## contracts stay in force until their owner lifts them, for you and for rivals; single acts stay single.
const FP := preload("res://scripts/faction_powers.gd")
const P := preload("res://scripts/additional_powers.gd")
const Policies := preload("res://scripts/national_policies.gd")
const Factions := preload("res://scripts/factions.gd")
const LONG := 3000.0
var passed := 0
var failed: Array[String] = []
var w: Node
var d: Node

func _initialize() -> void: call_deferred("run")
func ok(yes: bool, label: String) -> void:
	print(("ok   " if yes else "FAIL ") + label)
	if yes: passed += 1
	else: failed.append(label)

func play_as(owner: int, identity: String) -> void:
	for i in range(Factions.IDS.size()):
		w.map.nations[owner].id = Factions.IDS[i]
		w.map.nations[owner].erase("arsenal")
		if FP.identity(w, owner) == identity: return
	assert(false, identity)

## A clean table: everybody at peace and neutral, funded, with the buildings the powers ask for.
func reset(identity := "blue", owner := 0) -> void:
	w.game_time = 1000.0
	w.power_ready.clear()
	w.power_effects.clear()
	for i in range(d.n):
		play_as(i, "syria")
		for r in ["money", "food", "oil", "gas", "iron", "silicon", "uranium"]:
			if i > 0 and r == "money": P.nation(w, i).money = 100000.0
			else: P.stock(w, i)[r] = 100000.0 if r == "money" else 400.0
		for j in range(i):
			for grid in [d.war, d.pact, d.nap, d.alliance]: d.set_flag(grid, i, j, false)
			d.set_score(i, j, 0.0)
	play_as(owner, identity)

func pass_time(seconds: float, step := 5.0) -> void:
	var left := seconds
	while left > 0.0:
		w.game_time += minf(step, left)
		left -= step
		w.power_think = 100.0   # (nobody starts anything new meanwhile)
		FP.update(w, minf(step, 1.0))

func texts(node: Node) -> String:
	return "\n".join(PackedStringArray(node.find_children("*", "", true, false).filter(func(x): return (x is Label or x is Button) and not x.is_queued_for_deletion()).map(func(x): return x.text)))
func press(node: Node, start: String) -> bool:
	for b in node.find_children("*", "Button", true, false):
		if b.text.begins_with(start) and not b.disabled and not b.is_queued_for_deletion():
			b.pressed.emit()
			return true
	return false

func run() -> void:
	set_meta("match_config", {"nation": 0, "players": 4, "map": "island", "style": "sandbox"})
	change_scene_to_file("res://world.tscn")
	for i in range(10000):
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true and current_scene.get("menu") != null:
			w = current_scene
			break
	if w == null: quit(1); return
	w.start_match("easy")
	for i in w.politics.state: w.politics.state[i].laws.merge({"economy": 1, "welfare": 1}, true)   # (home policies aside: this is about the powers)
	w.saves.autosave_every = 0
	paused = true
	d = w.diplomacy
	preload("res://tools/test_kit.gd").quiet(w, ["events"])
	for owner in range(2):
		var k := 0
		for key in ["port", "powerPlant", "extractor", "strategicComplex"]:
			var b: Dictionary = w.place_building(key, w.start + Vector3(20 + k * 9, 0, 20 + owner * 30), owner, true)
			if key == "extractor": b.deposit = w.deposits[0]
			b.supplied = true
			k += 1

	# ---- your sanctions stay until you lift them
	reset("blue")
	FP.use(w, 0, 1)
	pass_time(LONG)
	ok(is_equal_approx(FP.income_mult(w, 1), 0.7), "dollar sanctions still hold after %d minutes" % int(LONG / 60.0))
	ok(FP.ready_in(w, 0) == 0.0 and FP.blocked(w, 0, 1) == "Already in force" and FP.blocked(w, 0, 2) == "", "they are not stacked on one nation, and another can be sanctioned too")
	FP.use(w, 0, 2)
	ok(FP.income_mult(w, 1) < 0.71 and FP.income_mult(w, 2) < 0.71, "two nations under sanctions at once")
	var before: float = d.rel(0, 1)
	ok(Policies.lift(w, "blue", 0, 1).contains("lifted") and FP.income_mult(w, 1) == 1.0 and FP.income_mult(w, 2) < 0.71, "lifting one ends that one only")
	ok(d.rel(0, 1) > before and Policies.lift(w, "blue", 0, 1) == "Not in force", "relations mend a little, and it is lifted once")
	ok(FP.blocked(w, 0, 1).begins_with("Ready in"), "to impose them again takes the usual wait")
	d.declare_war(0, 2)
	pass_time(10.0)
	d.make_peace(0, 2)
	pass_time(LONG)
	ok(Policies.on(w, "blue", 0, 2), "a war and a peace do not lift yours by themselves")
	d.set_flag(d.alliance, 0, 2, true)
	pass_time(5.0)
	ok(not Policies.on(w, "blue", 0, 2), "an alliance does")
	reset("green")
	FP.use(w, 0, 1)
	pass_time(LONG)
	ok(is_equal_approx(FP.income_mult(w, 1), 0.8), "the European package holds")

	# ---- a full stop is a shock, then a slowdown
	for row in [["red", 90.0, 0.6, 1.0], ["netherlands", 60.0, 0.7, 0.9], ["indonesia", 45.0, 0.7, 0.9]]:
		reset(row[0])
		FP.use(w, 0, 1)
		ok(FP.production_blocked(w, 1), "%s: the target's arms factories stop" % row[0])
		pass_time(row[1] + 1.0)
		ok(not FP.production_blocked(w, 1) and is_equal_approx(FP.production_mult(w, 1), row[2]), "%s: then they work at %d%%" % [row[0], int(row[2] * 100)])
		pass_time(LONG)
		ok(is_equal_approx(FP.production_mult(w, 1), row[2]) and is_equal_approx(FP.income_mult(w, 1), row[3]), "%s: for as long as it is in force" % row[0])
		Policies.lift(w, row[0], 0, 1)
		ok(FP.production_mult(w, 1) == 1.0 and FP.income_mult(w, 1) == 1.0, "%s: lifted, all of it goes" % row[0])
	reset("red")
	FP.use(w, 0, 1)
	pass_time(91.0)
	w.power_ready.clear()
	play_as(2, "netherlands")
	FP.use(w, 2, 1)
	ok(Policies.on(w, "netherlands", 2, 1) and not FP.production_blocked(w, 1), "a second nation's export controls find it prepared: no second full stop")
	pass_time(Policies.HARDENED)
	for p in ["red", "netherlands"]: Policies.lift(w, p, 0 if p == "red" else 2, 1)
	w.power_ready.clear()
	FP.use(w, 0, 1)
	ok(FP.production_blocked(w, 1), "a quarter of an hour later it is caught again")
	reset("uk")
	FP.use(w, 0, 1)
	pass_time(LONG)
	ok(P.sea_closed(w, 1) and is_equal_approx(FP.income_mult(w, 1), 0.85), "the insurance ban holds")

	# ---- the strait, for as long as the war lasts
	reset("gold")
	d.declare_war(0, 1)
	FP.use(w, 0)
	ok(FP.sea_closed(w, 1) and FP.sea_closed(w, 2) and not FP.sea_closed(w, 0) and is_equal_approx(FP.income_mult(w, 2), 0.85), "a closed strait stops everyone at first")
	pass_time(LONG)
	ok(FP.sea_closed(w, 1) and is_equal_approx(FP.income_mult(w, 1), 0.85), "an enemy stays shut out")
	ok(not FP.sea_closed(w, 2) and is_equal_approx(FP.income_mult(w, 2), 0.95), "the others go round it at a cost")
	d.make_peace(0, 1)
	pass_time(1.0)
	ok(not FP.sea_closed(w, 1) and FP.income_mult(w, 2) == 1.0, "it opens when the war is over")

	# ---- the rest of the policies
	reset("saudi")
	FP.use(w, 0)
	pass_time(LONG)
	ok(is_equal_approx(P.price_shock(w, "oil"), 0.15) and is_equal_approx(FP.income_mult(w, 0), 1.07), "the output cut settles and holds")
	Policies.lift(w, "saudi", 0)
	ok(P.price_shock(w, "oil") == 0.0 and FP.income_mult(w, 0) == 1.0, "until you end it")
	reset("egypt")
	FP.use(w, 0, 1)
	pass_time(LONG)
	ok(is_equal_approx(P.bonus(w, 1, "voyage"), 0.3), "canal priority holds")
	d.declare_war(0, 1)
	pass_time(1.0)
	ok(P.bonus(w, 1, "voyage") == 0.0 and FP.blocked(w, 0, 1) == "", "war ends it")
	FP.use(w, 0, 1)
	pass_time(LONG)
	ok(P.sea_closed(w, 1), "and the canal stays closed to the enemy")
	d.make_peace(0, 1)
	pass_time(1.0)
	ok(not P.sea_closed(w, 1), "until peace")
	reset("france")
	d.set_score(0, 1, 40.0)
	FP.use(w, 0, 1)
	pass_time(LONG)
	ok(P.bonus(w, 1, "deterred") > 0.0, "the French guarantee holds")
	for b in w.buildings.filter(func(b): return b.owner == 0 and b.key == "strategicComplex"): b.dead = true
	Policies.reconsider(w)
	ok(P.bonus(w, 1, "deterred") == 0.0, "and falls with the complex behind it")

	# ---- contracts renew
	reset("ethiopia")
	d.set_score(0, 1, 40.0)
	var partner: Dictionary = P.nation(w, 1)
	partner.money = 5000.0
	var mine: float = w.economy.res.money
	FP.use(w, 0, 1)
	pass_time(271.0)
	ok(is_equal_approx(P.bonus(w, 1, "prodPct"), 0.15) and absf(5000.0 - partner.money - 4 * 450.0) < 0.1, "the power contract renews and is paid again")
	ok(absf(w.economy.res.money - (mine - 100.0 + 271.0 * 5.0)) < 0.1, "at $5 a second to you")
	Policies.lift(w, "ethiopia", 0, 1)
	ok(P.bonus(w, 1, "prodPct") == 0.0 and absf(partner.money + w.economy.res.money - (5000.0 + mine - 100.0)) < 0.1, "ending it returns what was not used")
	reset("ethiopia", 1)
	d.set_score(0, 1, 40.0)
	FP.use(w, 1, 0)
	ok(Policies.may_lift(Policies.list(w)[0], 0) and Policies.lift(w, "ethiopia", 1, 0) != "Not in force" and is_equal_approx(w.economy.res.money, 100000.0), "a buyer may leave the contract")
	reset("nigeria")
	w.economy.res.money = 1100.0
	FP.use(w, 0)
	pass_time(200.0)
	ok(is_equal_approx(P.bonus(w, 0, "prodPct"), 0.25) and is_equal_approx(w.economy.res.money, 50.0), "the grid programme is paid again each term")
	pass_time(90.0)
	ok(P.bonus(w, 0, "prodPct") == 0.0 and is_equal_approx(w.economy.res.money, 50.0), "and ends when it cannot be paid")

	# ---- single acts leave nothing standing
	for id in ["russia", "india", "israel", "japan"]:
		reset(id)
		FP.use(w, 0, 1 if FP.power_of(w, 0).target else -1)
		ok(Policies.list(w).is_empty() and not w.power_uses.is_empty(), "%s: a single act" % id)

	# ---- every nation's policy has a name, says it lasts, and is known by its identity
	for id in Policies.STANDING:
		if id in ["sanction", "embargo"]: continue
		reset(id)
		var desc := str(FP.power_of(w, 0).get("desc", ""))
		ok(["until", "as long as"].any(func(t): return desc.contains(t)), "%s: its text says how long it lasts" % id)

	# ---- rivals
	reset("blue", 1)
	d.declare_war(0, 1)
	FP.use(w, 1, 0)
	pass_time(LONG)
	Policies.reconsider(w)
	ok(is_equal_approx(FP.income_mult(w, 0), 0.7), "a rival's sanctions on you hold while the war does")
	d.make_peace(0, 1)
	Policies.reconsider(w)
	ok(Policies.on(w, "blue", 1, 0), "and outlast it while it still resents you")
	d.set_score(0, 1, -10.0)
	Policies.reconsider(w)
	ok(not Policies.on(w, "blue", 1, 0), "but are lifted when relations mend")
	w.power_ready.clear()
	d.declare_war(0, 1)
	FP.use(w, 1, 0)
	w.standoffs._grant("sanctions", 0, 1)
	ok(FP.income_mult(w, 0) == 1.0 and FP.ready_in(w, 1) >= 299.0, "a peace term ends them, and they do not come straight back")
	w.power_ready.clear()
	d.declare_war(1, 2)
	FP.use(w, 1, 0)
	w.power_ready.clear()
	for i in range(80):
		w.power_think = 0.0
		FP.update(w, 0.1)
		if Policies.on(w, "blue", 1, 2): break
	ok(Policies.on(w, "blue", 1, 0) and Policies.on(w, "blue", 1, 2), "a rival with two enemies sanctions the second as well")
	reset("blue")
	for id in range(1, d.n):
		play_as(id, ["blue", "green", "uk"][id - 1])
		FP.use(w, id, 0)
	ok(is_equal_approx(FP.income_mult(w, 0), Policies.FLOOR), "sanctioned by all, three fifths of your income remain")

	# ---- the world level's own tools
	reset("japan")
	w.standoffs.influence[0] = 100.0
	w.standoffs.sanction(1)
	w.standoffs.embargo(1)
	pass_time(LONG)
	ok(is_equal_approx(FP.income_mult(w, 1), 0.85) and is_equal_approx(FP.production_mult(w, 1), 0.75), "sanctions and export controls bought with influence hold")
	var left: float = w.standoffs.influence[0]
	w.standoffs.sanction(1)
	w.standoffs.embargo(1)
	ok(FP.income_mult(w, 1) == 1.0 and FP.production_mult(w, 1) == 1.0 and is_equal_approx(w.standoffs.influence[0], left), "the same order lifts them, free")

	# ---- saves: a policy in force, and one from before policies
	reset("red")
	FP.use(w, 0, 1)
	pass_time(100.0)
	w.power_effects.append({"kind": "income", "nation": 2, "value": 0.7, "until": w.game_time + 60.0, "by": 0})
	w.saves.restore(JSON.parse_string(JSON.stringify(w.saves.capture())))
	ok(Policies.on(w, "red", 0, 1) and is_equal_approx(FP.production_mult(w, 1), 0.6), "a save keeps a policy and how far it has settled")
	pass_time(70.0)
	ok(FP.income_mult(w, 2) == 1.0 and Policies.on(w, "red", 0, 1), "an older save's timed sanction still runs out")
	Policies.lift(w, "red", 0, 1)
	ok(FP.production_mult(w, 1) == 1.0, "and a loaded policy can be lifted")

	# ---- the screens
	reset("blue")
	w.hud._panels = w.hud._panels if w.hud._panels != null else preload("res://scripts/side_panels.gd").new(w.hud)
	w.hud._panels.diplomacy_tab = "nations"
	w.hud.toggle_panel("diplomacy", true)
	w.hud.refresh_side()
	await process_frame
	press(w.hud._side_rows, "Pressure")
	await process_frame
	ok(press(w.hud._side_rows, "Dollar Sanctions"), "the button on a nation's card")
	await process_frame
	await process_frame
	w.hud._panels.diplomacy_tab = "own"
	w.hud.refresh_side()
	var said := texts(w.hud._side_rows)
	ok(said.contains("In force until you lift it") and said.contains("Dollar Sanctions") and w.hud._side_rows.find_children("*", "Button", true, false).any(func(b): return b.text == "Lift"), "the screen lists what is in force and how to lift it")
	ok(press(w.hud._side_rows, "Lift") and Policies.list(w).is_empty(), "and lifts it")
	await process_frame
	play_as(1, "gold")
	d.declare_war(1, 0)
	FP.use(w, 1)
	w.hud.refresh_side()
	await process_frame
	ok(texts(w.hud._side_rows).contains("In force on you"), "what others hold against you is listed too")
	w.hud.toggle_panel("diplomacy", false)
	print("\nNATIONAL_POLICIES: %d passed, %d failed" % [passed, failed.size()])
	for f in failed: print("  FAILED: " + f)
	print("NATIONAL_POLICIES PASS" if failed.is_empty() else "NATIONAL_POLICIES FAIL")
	quit(0 if failed.is_empty() else 1)

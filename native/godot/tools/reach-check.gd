extends "res://tools/combat-drills-check.gd"
## Lifts, bases abroad, blockades (projection.gd) and joint command (joint_command.gd).

func _run() -> void:
	seed(7)
	set_meta("match_config", {"map": "island", "players": 3, "nation": 0, "style": "sandbox", "fog": false})
	change_scene_to_file("res://world.tscn")
	for _i in range(40000):
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true and current_scene.get("menu") != null:
			w = current_scene
			break
	w.start_match("normal")
	if w.menu.get("_root") != null: w.menu._root.hide()
	paused = false
	preload("res://tools/test_kit.gd").quiet(w)
	await process_frame
	d = w.drills
	d._think = 1.0e9
	var r: RefCounted = w.reach
	r._next_ai = 1.0e9
	w.towns.asleep = false   # (test_kit put the theatre systems to sleep)
	w.ai.set_physics_process(false)
	w.economy.res.money = 50000.0
	w.economy.res.oil = 5000.0
	w.standoffs.influence[0] = 100.0
	w.standoffs.next_ai = 1.0e9
	var dv: RefCounted = w.divisions
	for u in w.units: u.node.queue_free()
	w.units.clear()
	Engine.time_scale = 4.0

	# --- a base abroad
	w.diplomacy.set_score(0, 1, 5.0)
	ok(r.base_blocked(1).contains("+20"), "a cool neighbour lends no ground")
	w.diplomacy.set_score(0, 1, 95.0)
	w.diplomacy.set_flag(w.diplomacy.alliance, 0, 1, true)
	w.standoffs.credibility[0] = 80.0
	w.diplomacy.declare_war(1, 2)
	w.diplomacy.set_score(0, 1, 95.0)
	ok(r.base_chance(1) > 0.9, "an ally does: %.2f" % r.base_chance(1))
	var before: float = w.diplomacy.rel(0, 2)
	for i in range(6):
		if not r.base_with(1).is_empty(): break
		w.standoffs.influence[0] = 100.0
		r.ask_base(1)
	var base: Dictionary = r.base_with(1)
	ok(not base.is_empty() and w.territory.owner_at(base.at) == 1, "a base stands on its soil")
	ok(w.diplomacy.rel(0, 2) < before, "its enemies take note")
	w.diplomacy.set_flag(w.diplomacy.alliance, 0, 1, false)
	ok(w.passage.has_passage(0, 1), "its land is open to you")
	w.diplomacy.set_flag(w.diplomacy.alliance, 0, 1, true)
	var hurt: Dictionary = squad(1, base.at + Vector3(6, 0, 6), 0)[0]
	hurt.hp = float(hurt.max_hp) * 0.4
	await ticks(200)
	ok(hurt.hp > float(hurt.max_hp) * 0.45, "the wounded heal there: %.0f%%" % (100.0 * hurt.hp / hurt.max_hp))
	ok(r.supplies(0, base.at) < 1.0, "and a division is supplied from it")
	wipe()

	# --- a division by air
	var home := flat_spot()
	var men := squad(4, home, 0) + squad(2, home + Vector3(0, 0, 10), 0, "tank")
	var div: Dictionary = dv.form(men, 0)
	ok(dv.command(div, "airlift", base.at).contains("airfield"), "no airfield, no lift")
	var field: Dictionary = w.place_building("airfield", w.snap_to_hex(home + Vector3(26, 0, 0)), 0, true)
	await ticks(2)
	var bare := flat_spot() + Vector3(0, 0, 14)
	ok(r.lift_blocked(div, "airlift", bare) != "" or r.gate_near(0, "airlift", bare, r.LANDING) != Vector3.INF, "tanks do not land in a field")
	var money: float = w.economy.res.money
	var said: String = dv.command(div, "airlift", base.at)
	ok(said == "" and div.has("lift") and w.economy.res.money < money, "ordered to the base by air %s" % said)
	for i in range(1200):
		await physics_frame
		if div.lift.stage == "way": break
	ok(div.lift.stage == "way" and dv.members(div).is_empty() and div.lift.aboard.size() == 6 and div in dv.all, "all six are aboard and off the map")
	ok(dv.strength(div) > 0.9 and dv.command(div, "defend", home) != "", "it is still a division, and out of reach of orders")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(dv.capture()))
	dv.restore(saved)
	div = dv.all[0]
	ok(div.has("lift") and div.lift.at is Vector3 and div.lift.aboard.size() == 6, "a lift is kept in a save")
	for i in range(3000):
		await physics_frame
		if not div.has("lift"): break
	var landed: Array = dv.members(div)
	ok(landed.size() == 6 and landed.all(func(u): return u.node.position.distance_to(base.at) < 65.0), "%d landed at the base" % landed.size())
	ok(landed.filter(func(u): return u.key == "tank").size() == 2, "the tanks with them")

	# --- under fire on the way
	w.diplomacy.declare_war(0, 2)
	dv._carry(div, "defend", base.at)
	var strip: Dictionary = w.place_building("airfield", w.snap_to_hex(base.at + Vector3(0, 0, 40)), 0, true)
	await ticks(4)
	said = dv.command(div, "airlift", field.root.position)
	ok(said == "", "and back: %s" % said)
	for i in range(1200):
		await physics_frame
		if div.lift.stage == "way": break
	var half: Vector3 = div.lift.at.lerp(div.lift.to, 0.5)
	var guns := []
	for i in range(4): guns.append(w.spawn_unit("samLauncher", d._open(half + Vector3(i * 8.0, 0, 0)), 2))
	for i in range(3000):
		await physics_frame
		if not div.has("lift"): break
	ok(not div in dv.all or dv.members(div).size() < 6, "air defence on the way costs men: %d of 6 arrive" % (dv.members(div).size() if div in dv.all else 0))
	wipe()
	dv.clear()

	# --- by sea
	var pier: Vector3 = r.station(0)
	ok(pier != Vector3.INF, "the island has a coast")
	var quay = preload("res://scripts/airlift.gd").shore_point(w, pier, 90.0)
	var port: Dictionary = w.place_building("port", quay, 0, true)
	await ticks(2)
	var crew: Dictionary = dv.form(squad(4, d._open(quay), 0), 0)
	said = dv.command(crew, "sealift", home)
	ok(said != "" or w.coast_near(home, 45.0), "ships do not land inland: %s" % said)
	var there := Vector3.INF
	var far = r.station(2)
	if far != Vector3.INF: there = preload("res://scripts/airlift.gd").shore_point(w, far, 110.0)
	said = dv.command(crew, "sealift", there)
	ok(said == "", "a landing on the enemy's coast is ordered: %s" % said)
	var dry := 0
	for i in range(9000):
		await physics_frame
		if crew.has("lift") and crew.lift.stage == "way" and not w.is_water(crew.lift.at): dry += 1
		if not crew.has("lift"): break
	ok(dv.members(crew).size() == 4 and dv.centre(crew).distance_to(there) < 60.0, "%d came ashore" % dv.members(crew).size())
	ok(dry < 30, "the ships keep to the water: %d ticks over land" % dry)
	wipe()
	dv.clear()

	# --- a blockade
	ok(r.blockade_blocked(1) != "" , "not against an ally")
	ok(r.blockade_blocked(2).contains("warships"), "not without ships")
	var fleet := []
	for i in range(4): fleet.append(w.spawn_unit("corvette", r.station(2) + Vector3(i * 4.0, 0, 0), 0))
	ok(r.blockade(2) == "", "four warships close its sea")
	await ticks(60)
	var b: Dictionary = r.blockade_of(2, 0)
	ok(b.strength > 0.9, "full strength on station: %.2f" % b.strength)
	ok(w.power_effects.any(func(e): return e.kind == "sea_ban" and int(e.nation) == 2) and w.power_effects.any(func(e): return e.kind == "income" and int(e.nation) == 2 and float(e.value) < 0.7), "its sea trade stops and its income falls")
	ok(r.weight(0, 2) > 10.0, "it weighs at the table")
	var copy: Dictionary = JSON.parse_string(JSON.stringify(r.capture()))
	r.restore(copy)
	ok(r.blockades.size() == 1 and r.bases.size() == 1 and r.bases[0].at is Vector3, "bases and blockades are kept in a save")
	b = r.blockade_of(2, 0)
	for u in fleet: w.kill(u)
	var word: float = w.standoffs.credibility_of(0)
	w.politics.enabled = true   # (your word is kept there)
	b.since = -1000.0
	print("standoffs on ", w.standoffs.enabled(), " defeated ", w.diplomacy.defeated(2), " allied ", w.diplomacy.allied(0, 2))
	for i in range(1800):
		await physics_frame
		if r.blockades.is_empty(): break
	ok(r.blockades.is_empty() and w.standoffs.credibility_of(0) < word, "ships gone: it ends, and your word suffers: %s, %.0f after %.0f" % [str(r.blockades), w.standoffs.credibility_of(0), word])
	wipe()

	# --- joint command
	w.diplomacy.set_score(0, 1, 60.0)
	ok(w.joint.blocked(1) != "", "an ally without troops lends none")
	var theirs := squad(8, home, 1)
	ok(w.joint.ask(1) == "", "an ally puts troops under your command")
	var lent: Dictionary = w.joint.of_ally(1)
	ok(not lent.is_empty() and dv.members(lent).size() >= 3 and lent in dv.commanded(), "%d of 8, on your order of battle" % dv.members(lent).size())
	ok(not w.ai.available(dv.members(lent)[0]), "its own staff leaves them alone")
	ok(w.joint.refuses(lent, 1) == "" and w.joint.refuses(lent, 0) != "", "they do not march on you")
	var goal := home + Vector3(60, 0, 0)
	ok(dv.command(lent, "defend", goal) == "" and lent.order == "defend", "they take orders")
	var own: Dictionary = dv.form(squad(4, home + Vector3(0, 0, 12), 0), 0)
	var hq2 = w.ai.hq(2)
	w.diplomacy.declare_war(1, 2)
	print("war ", w.diplomacy.at_war(1, 2), " defeated ", w.diplomacy.defeated(2), " coalition ", w.diplomacy.allied(1, 2))
	var words: Array = [dv.command(own, "attack", hq2.root.position), dv.command(lent, "attack", hq2.root.position)]
	ok(w.joint.bonus(own, hq2.root.position) > 0.0, "side by side both strike harder %s" % str(words))
	var faith: float = lent.faith
	for u in dv.members(lent).slice(0, 2): w.kill(u)
	await ticks(40)
	ok(lent.faith < faith, "their dead cost you their faith: %.0f after %.0f" % [lent.faith, faith])
	w.diplomacy.set_flag(w.diplomacy.alliance, 0, 1, false)
	await ticks(40)
	ok(w.joint.lent().is_empty(), "the alliance over, they go home")
	Engine.time_scale = 1.0
	print("REACH %s (%d passed)" % ["PASS" if failed == 0 else "FAIL %d" % failed, passed])
	quit(0 if failed == 0 else 1)

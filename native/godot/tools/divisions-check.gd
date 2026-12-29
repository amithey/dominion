extends SceneTree
## Divisions, air wings and fleets and their commanders (generals.gd, divisions.gd): forming one of the selected units and
## choosing who commands it in one step, what the skills do and for whom, changing and freeing commanders, losses and
## deputies, transports, nations without a navy, the rivals, the button on the unit card and the window, saves.
## Run: godot --headless --path . --script res://tools/divisions-check.gd

const Generals := preload("res://scripts/generals.gd")

var w: Node
var g: RefCounted
var passed := 0
var failed := 0

func ok(cond: bool, what: String) -> void:
	if cond: passed += 1
	else: failed += 1
	print("%s %s" % ["ok  " if cond else "FAIL", what])

func _initialize() -> void:
	_run.call_deferred()

func near(a: float, b: float) -> bool:
	return absf(a - b) < 0.001

func many(key: String, n: int, at: Vector3, owner := 0) -> Array:
	var out := []
	for i in range(n): out.append(w.spawn_unit(key, at + Vector3(i % 6 * 4, 0, i / 6 * 4), owner))
	return out

func water() -> Vector3:
	for r in range(60, 600, 10):
		for k in range(24):
			var p: Vector3 = w.start + Vector3(cos(k * TAU / 24.0), 0, sin(k * TAU / 24.0)) * r
			if w.height_at(p.x, p.z) < -4.0: return Vector3(p.x, 0, p.z)
	return Vector3.INF

func press(text: String) -> bool:
	w.hud.refresh_side()
	for b in w.hud._side_rows.find_children("*", "Button", true, false):
		if (b.text == text or (text.ends_with("*") and b.text.begins_with(text.trim_suffix("*")))) and not b.disabled and not b.is_queued_for_deletion():
			b.pressed.emit()
			return true
	return false

func _run() -> void:
	seed(7)
	set_meta("match_config", {"map": "continent", "players": 4, "nation": 0, "style": "standard", "fog": false})
	change_scene_to_file("res://world.tscn")
	for _i in range(40000):
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true and current_scene.get("menu") != null:
			w = current_scene
			break
	w.start_match("normal")
	preload("res://tools/test_kit.gd").quiet(w, ["generals", "support"])
	w.set_physics_process(false)
	w.ai.set_physics_process(false)
	w.diplomacy.set_process(false)
	g = w.generals
	for u in w.units.duplicate():
		if int(u.owner) == 0 and u.key != "worker": w.kill(u, true)
	g._ai_next = 1.0e9
	var at: Vector3 = w.start + Vector3(20, 0, 20)

	# ---- one step: units, a division, a commander
	var dv: RefCounted = w.divisions
	ok(g.of(0).is_empty() and g.formations(0).is_empty(), "you begin without divisions and commanders")
	ok(["land", "air", "sea"].all(func(b): return g.candidates[b].size() == 3 and g.candidates[b].all(func(c): return c.traits.size() == 2 and c.traits.all(func(t): return b in Generals.TRAITS[t]["in"]))), "three candidates for each branch, with skills of that branch")
	ok(["land", "air", "sea"].all(func(b): return range(3).all(func(i): return not g.candidates[b][i].traits.any(func(t): return t in g.candidates[b][(i + 1) % 3].traits))), "each with other skills, so that there is a choice")
	w.economy.res.money = 100000.0
	var tanks := many("tank", 4, at)
	ok(g.form("land", tanks.slice(0, 2), {"candidate": 0}).said.begins_with("Select at least 3") and near(w.economy.res.money, 100000.0) and g.of(0).is_empty(), "two units are too few, and nothing is paid")
	var name0: String = g.candidates.land[0].name
	var made: Dictionary = g.form("land", tanks, {"candidate": 0})
	var land: Dictionary = made.general
	ok(near(w.economy.res.money, 99400.0) and land.name == name0 and dv.of(0).size() == 1 and dv.members(made.division).size() == 4, "one step makes a division of the units and buys its commander: $600")
	ok(Generals.title(land) == made.division.name + " Division" and made.division.name == "1st Armoured", "they have one name: the %s" % made.division.name)
	ok(land.unit != null and g.leader(made.division) == land and tanks.all(func(u): return g.commander(u) == land), "the commander rides with one of them and leads them all")
	ok(near(g.hire_cost(), 1000.0), "the next commander costs $400 more")
	var foot := many("soldier", 3, at + Vector3(0, 0, 24))
	var bare: Dictionary = g.form("land", foot)
	ok(not bare.division.is_empty() and bare.general.is_empty() and near(w.economy.res.money, 99400.0), "a division can also go without a commander, for nothing")
	ok(g.give(g.formation_of(foot[0]), {"candidate": 0}).contains("now commands") and g.commander(foot[1]) != null, "and be given one later")
	var other: Dictionary = g.leader(bare.division)
	ok(g.give(g.formation_of(foot[0]), {"candidate": 1}).contains("now commands") and g.idle(other) and g.commander(foot[1]) != other and g.commander(foot[1]) != null, "another takes over: the first goes to the reserve")
	var paid: float = w.economy.res.money
	g.give(g.formation_of(foot[0]), {"reserve": int(other.id)})
	ok(g.commander(foot[1]) == other and near(w.economy.res.money, paid), "from the reserve a commander is free")
	dv.disband(bare.division)
	g._rebuild()
	ok(g.idle(other) and other.alive and foot.all(func(u): return g.commander(u) == null and not u.has("general")) and g.reserve("land").size() == 2, "the division is disbanded: its commander waits in the reserve, its men stay")
	w.economy.res.money = 10.0
	ok(g.form("land", foot, {"candidate": 0}).said.contains("costs") and dv.of(0).size() == 1, "without the money nothing is formed")
	ok(not g.form("land", foot, {"reserve": int(other.id)}).division.is_empty(), "but a commander in the reserve can be used")
	w.economy.res.money = 100000.0
	dv.disband(dv.division_of(foot[0]))
	for u in foot: w.kill(u, true)
	for i in range(14): g._new(0, g._name_for(0), g._traits_for(0))
	var names: Array = g.of(0).map(func(x): return x.name)
	ok(names.all(func(n): return names.count(n) == 1), "seventeen commanders have seventeen names")
	for x in g.of(0): if x != land: g.roster.erase(x)
	ok(Generals.ordinal(13) == "13th" and Generals.ordinal(22) == "22nd" and Generals.ordinal(1) == "1st", "divisions are numbered past the twelfth")

	# ---- what a commander gives, before it is paid for
	var both: Array = tanks + many("soldier", 2, at + Vector3(0, 0, 70))
	ok(g.effects(["spearhead", "fortress"], both) == [["Tanks and armour hit 15% harder", 4], ["All units take 12% less damage", 6]], "each skill says what it does and how many of the units it helps")
	ok(g.suits(["spearhead", "fortress"], tanks) > g.suits(["infantry", "gunner"], tanks), "a tank commander suits tanks better than an infantry commander")
	for u in both.slice(4): w.kill(u, true)

	# ---- who the skills work for
	land.traits = ["spearhead", "fortress"]
	var outside: Dictionary = many("tank", 1, at + Vector3(0, 0, 12))[0]
	ok(near(g.damage_mult(tanks[1]), 1.15) and near(g.taken_mult(tanks[1]), 0.88), "a tank of the division hits 15% harder and takes 12% less")
	ok(near(g.damage_mult(outside), 1.0), "one beside it, outside the division, does not")
	tanks[1].node.position += Vector3(300, 0, 0)
	ok(near(g.damage_mult(tanks[1]), 1.15), "distance does not matter")
	var jets := many("jet", 3, at + Vector3(0, 0, 30))
	ok(g.add(land, jets) == 0, "aircraft do not join a division")
	ok(g.add(land, many("tank", 20, at + Vector3(30, 0, 0))) == 20 and g.members(land).size() == 24 and g.add(land, many("tank", 1, at + Vector3(60, 0, 0))) == 0, "a division has 24 units at most")

	# ---- in the air
	w.place_building("airfield", w.start + Vector3(-40, 0, 40), 0, true)
	for u in jets: u.selected = true
	g.hire(0, "air")
	for u in jets: u.selected = false
	var air: Dictionary = g.of(0, "air")[0]
	air.traits = ["airpower", "ace"]
	ok(g.members(air).size() == 3 and air.unit == null and air.post.key == "airfield", "an air commander leads from the airfield, not from an aircraft")
	ok(near(g.damage_mult(jets[0], tanks[0]), 1.15) and near(g.damage_mult(jets[0], jets[1]), 1.4), "Air Superiority counts against aircraft only")
	air.post.dead = true
	g.update(1.1)
	var now = g.group_of(jets[0])
	ok(now != null and float(now.wounded_until) > w.game_time and near(g.damage_mult(jets[0], tanks[0]), 1.0), "the airfield lost: for two minutes the wing has no commander")
	w.game_time += 121.0
	g._next_offer = w.game_time + 300.0
	g.update(1.1)
	ok(g.commander(jets[0]) != null and g.group_of(jets[0]).post != null, "then he leads again, from another seat")

	# ---- at sea
	var sea := water()
	ok(sea != Vector3.INF, "there is a sea to sail")
	var ships := many("destroyer", 2, sea) + many("carrier", 1, sea + Vector3(0, 0, 40))
	for u in ships: u.selected = true
	g.hire(0, "sea")
	for u in ships: u.selected = false
	ok(g.formation_of(ships[0]).name == "1st Fleet" and g.formation_of(jets[0]).name == "1st Air Wing" and g.of(0, "sea")[0].name.begins_with("Adm."), "ships form a fleet under an admiral, aircraft an air wing")
	var fleet: Dictionary = g.of(0, "sea")[0]
	fleet.traits = ["admiral", "hunter"]
	ok(fleet.unit != null and fleet.unit.key == "carrier", "the carrier is the flagship")
	var sub: Dictionary = many("submarine", 1, sea, 1)[0]
	ok(near(g.damage_mult(ships[0], sub), 1.45) and near(g.damage_mult(ships[0], ships[1]), 1.15), "Submarine Hunter counts against submarines only")

	var was_led: Dictionary = fleet
	g.give(g.formation_of(ships[0]), {"candidate": 0})
	ok(g.idle(was_led) and g.members(g.of(0, "sea")[-1]).size() == 3 and g.formation_of(ships[0]).name == "1st Fleet", "a fleet changes its commander and keeps its name")
	g.give(g.formation_of(ships[0]), {"reserve": int(was_led.id)})

	# ---- a record, and losses
	for i in range(8): g.credit_kill(tanks[2])
	ok(int(land.level) == 2 and near(g.damage_mult(tanks[2]), 1.1875), "8 kills: the second level, a quarter more")
	var before: int = g.members(land).size()
	g._release(land)
	g._fall(land, "killed in action")
	var deputy = g.group_of(tanks[0])
	ok(deputy != null and deputy.id != land.id and int(deputy.level) == 1 and Generals.title(deputy) == made.division.name + " Division" and deputy.traits[0] == "spearhead" and g.members(deputy).size() == before, "a commander who falls has a deputy: the same division, a new start")
	ok(near(g.damage_mult(tanks[0]), 1.0), "who needs two minutes")
	w.game_time += 121.0
	g._next_offer = w.game_time + 300.0
	g.update(1.1)
	ok(g.damage_mult(tanks[0]) > 1.1 and deputy.unit != null, "and then leads")
	land = deputy

	# ---- men who join, men who leave, transports
	var loose := many("soldier", 5, at + Vector3(0, 0, 50))
	var second: Dictionary = g.form("land", loose, {"candidate": 0}).general
	var d: Dictionary = dv.division_of(loose[0])
	var late: Dictionary = many("soldier", 1, at + Vector3(0, 0, 60))[0]
	dv.add(d, [late])
	g._rebuild()
	ok(dv.general_of(d) == second and g.commander(late) == second, "whoever joins the division is under its commander")
	ok(g.remove([late]) == 1 and not late.has("division") and g.commander(late) == null, "whoever leaves it is not")
	dv.add(d, [late])
	g._rebuild()
	var heli: Dictionary = many("helicopter", 1, loose[0].node.position)[0]
	var rider: Dictionary = loose.filter(func(u): return not u.has("general"))[0]
	preload("res://scripts/airlift.gd").embark(w, heli, rider)
	ok(int(heli.cargo[0].battle_group) == int(second.id) and g._strength_on_paper(second) == 6 and g.away(g.formation_of(late)) == 1, "a soldier aboard a helicopter still counts in the division")
	var landed: Array = preload("res://scripts/airlift.gd").unload(w, heli)
	ok(landed.size() == 1 and g.group_of(landed[0]) == second and int(landed[0].division) == int(d.id), "and is in it when he lands")

	# ---- nations
	var was: String = w.map.nations[0].get("id", "")
	w.map.nations[0]["id"] = "ethiopia"
	for u in ships + [sub]: w.kill(u, true)
	ok(g.closed(0, "sea") != "" and g.hire(0, "sea").contains("no warships"), "a nation without a navy has no admirals")
	ok(g.closed(0, "land") == "" and g.closed(0, "air") == "", "Ethiopia has an army and an air force")
	if was == "": w.map.nations[0].erase("id")
	else: w.map.nations[0]["id"] = was

	# ---- the rivals
	ok(range(1, w.diplomacy.n).all(func(i): return g.of(i).size() == 2 and not g.of(i, "land").is_empty()), "every rival begins with two commanders, one of them on land")
	many("tank", 60, w.ai.nations[0].get("home", at + Vector3(60, 0, 60)) if w.ai.nations[0].get("home") is Vector3 else at + Vector3(60, 0, 60), 1)
	w.ai.nations[0].money = 50000.0
	for i in range(4):
		g._ai_next = 0.0
		g._ai_staff()
	var theirs: Array = g.of(1, "land")
	ok(theirs.size() >= 3 and float(w.ai.nations[0].money) < 50000.0, "a rival with money and men buys more (%d on land)" % theirs.size())
	ok(theirs.all(func(x): return g.members(x).size() <= Generals.capacity(x)) and g.members(theirs[0]).size() == 24, "and fills them, within the same limits")

	# ---- the button on the unit card, and the window
	g.dismiss(land)
	g.dismiss(second)
	for u in w.units: u.selected = false
	var force: Array = tanks.slice(1, 4) + loose.filter(func(u): return not u.dead).slice(0, 3)
	for u in force: u.selected = true
	w.selected_building = null
	w.hud._update_panel()
	ok(w.hud._division_row.visible and w.hud._division_button.text == "Form a division (6)", "selected units offer to form a division: \"%s\"" % w.hud._division_button.text)
	w.hud._division_button.pressed.emit()
	await process_frame
	ok(w.hud.side_mode == "defence" and w.hud._panels.defence_tab == "generals", "it opens the choice of a commander")
	var labels := func(): return w.hud._side_rows.find_children("*", "Label", true, false).filter(func(l): return not l.is_queued_for_deletion()).map(func(l): return l.text)
	ok(labels.call().any(func(t): return t.contains("Who commands it?")) and labels.call().any(func(t): return t.to_upper().contains("BEST FOR THESE")), "which says who suits these units best")
	ok(press("Choose free"), "one press forms it")
	var fresh = g.group_of(force[0])
	ok(fresh != null and g.formations(0).any(func(f): return f.branch == "land" and f.units.size() == 6 and f.general == fresh), "with its commander")
	w.hud._update_panel()
	ok(w.hud._sel_info.text.contains("commanded by %s" % fresh.name) and w.hud._division_button.text.begins_with("Open the "), "the unit card says who commands them and what that gives")
	var plus := many("tank", 2, at + Vector3(10, 0, 0))
	for u in plus: u.selected = true
	w.hud._update_panel()
	ok(w.hud._division_button.text.begins_with("Add 2 to the "), "units outside it are offered to join: \"%s\"" % w.hud._division_button.text)
	w.hud._division_button.pressed.emit()
	ok(g.members(fresh).size() == 8 and g.commander(plus[0]) == fresh, "and join at a press")
	for u in w.units: u.selected = false
	for u in plus: u.selected = true
	ok(press("Release 2 selected") and g.members(fresh).size() == 6 and press("Add 2 selected") and g.members(fresh).size() == 8, "the selected leave and join in the window too")
	ok(press("Change commander") and press("Choose $*") and g.idle(fresh) and g.group_of(force[0]) != null, "the commander is changed in the window")
	fresh = g.group_of(force[0])
	press("Select units")
	ok(w.units.filter(func(u): return u.selected).size() == 8, "the division is selected at a press")
	for u in w.units: u.selected = false
	w.hud.refresh_side()
	ok(labels.call().any(func(t): return t.begins_with("1. Select units")), "with nothing selected the window says how it is done")
	w.hud._panels.defence_tab = "command"
	w.hud.refresh_side()
	ok(labels.call().any(func(t): return t.begins_with("Now")), "the high command says what it changes for all your forces")
	w.hud._panels.defence_tab = "generals"

	# ---- saves
	fresh.kills = 5
	var size: int = g.of(0).size()
	var snap: Dictionary = JSON.parse_string(JSON.stringify(w.saves.capture()))
	w.saves.restore(snap)
	g = w.generals
	var back = g.of(0, "land").filter(func(x): return x.name == fresh.name)[0]
	ok(g.of(0).size() == size and back.name == fresh.name and int(back.kills) == 5 and g.members(back).size() == 8 and g.commander(g.members(back)[0]) == back and Generals.title(back) == Generals.title(fresh), "a save keeps the divisions, their units and their record")
	ok(g.candidates.sea.size() == 3, "and the candidates")
	# A save of 1.4.0: a battle group that was no division.
	var older: Dictionary = snap.duplicate(true)
	for x in older.generals.roster:
		x.erase("division")
		x.erase("command")
	older.deep.divisions.all = []
	for x in older.units: x.erase("division")
	w.saves.restore(older)
	g = w.generals
	back = g.of(0, "land").filter(func(x): return x.name == fresh.name)[0]
	ok(int(back.division) > 0 and g.members(back).size() == 8 and w.divisions.members(w.divisions.by_id(int(back.division))).size() == 8, "a battle group of an older save becomes a division under the same commander")
	# A save of 1.3.0: generals without a branch, candidates in one list.
	var old: Dictionary = snap.duplicate(true)
	old.generals.candidates = []
	for s in old.generals.roster:
		s.erase("branch")
		s.erase("number")
	for s in old.units: s.erase("battle_group")
	w.saves.restore(old)
	g = w.generals
	ok(g.of(0).size() == size and g.candidates.land.size() == 3 and g.of(0).any(func(x): return x.name == fresh.name), "the generals of a still older save are there")

	print("DIVISIONS %s %d passed, %d failed" % ["PASS" if failed == 0 else "FAIL", passed, failed])
	quit(0 if failed == 0 else 1)

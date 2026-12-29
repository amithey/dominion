extends SceneTree
## Battle groups (generals.gd): buying on land, in the air and at sea, who may join, what the traits do and for whom,
## losses and deputies, divisions, transports, nations without a navy, the rivals, the window, saves.
## Run: godot --headless --path . --script res://tools/battle-groups-check.gd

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
		if b.text == text and not b.disabled and not b.is_queued_for_deletion():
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

	# ---- buying
	ok(g.of(0).is_empty(), "you begin without groups")
	ok(["land", "air", "sea"].all(func(b): return g.candidates[b].size() == 3 and g.candidates[b].all(func(c): return c.traits.size() == 2 and c.traits.all(func(t): return b in Generals.TRAITS[t]["in"]))), "three candidates for each branch, with skills of that branch")
	ok(["land", "air", "sea"].all(func(b): return range(3).all(func(i): return g.candidates[b][i].traits[0] != g.candidates[b][(i + 1) % 3].traits[0])), "each with another first skill, so that there is a choice")
	w.economy.res.money = 100000.0
	var tanks := many("tank", 4, at)
	for u in tanks: u.selected = true
	g.hire(0, "land")
	var land: Dictionary = g.of(0, "land")[0]
	ok(near(w.economy.res.money, 99400.0) and Generals.title(land) == "1st Battle Group", "the first group costs $600")
	ok(g.members(land).size() == 4 and land.unit != null, "the selected units join, and the commander rides with one of them")
	for u in tanks: u.selected = false
	for i in range(12): g.hire(0, ["land", "air", "sea"][i % 3])
	ok(g.of(0).size() == 13 and near(g.hire_cost(), 600.0 + 13 * 400.0), "there is no limit but the price, which rises with every group")
	ok(g.of(0, "sea")[0].name.begins_with("Adm.") and Generals.title(g.of(0, "sea")[1]) == "2nd Naval Group", "a naval group brings an admiral")
	w.economy.res.money = 10.0
	ok(g.hire(0, "land").contains("costs") and g.of(0).size() == 13, "without the money there is no group")
	var names: Array = g.of(0).map(func(x): return x.name)
	ok(names.all(func(n): return names.count(n) == 1), "thirteen commanders have thirteen names")
	w.economy.res.money = 100000.0
	for x in g.of(0):
		if x != land: g.dismiss(x)
	ok(g.of(0).size() == 1, "groups can be disbanded")

	# ---- who the skills work for
	land.traits = ["spearhead", "fortress"]
	var outside: Dictionary = many("tank", 1, at + Vector3(0, 0, 12))[0]
	ok(near(g.damage_mult(tanks[1]), 1.15) and near(g.taken_mult(tanks[1]), 0.88), "a tank of the group hits 15% harder and takes 12% less")
	ok(near(g.damage_mult(outside), 1.0), "one beside it, outside the group, does not")
	tanks[1].node.position += Vector3(300, 0, 0)
	ok(near(g.damage_mult(tanks[1]), 1.15), "distance does not matter")
	var jets := many("jet", 3, at + Vector3(0, 0, 30))
	ok(g.add(land, jets) == 0, "aircraft do not join a land group")
	ok(g.add(land, many("tank", 20, at + Vector3(30, 0, 0))) == 12 and g.members(land).size() == 16, "a new commander leads 16 units on land")
	land.level = 2
	ok(Generals.capacity(land) == 20, "and 20 at the second level")
	land.level = 1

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
	ok(now != null and float(now.wounded_until) > w.game_time and near(g.damage_mult(jets[0], tanks[0]), 1.0), "the airfield lost: for two minutes the group has no commander")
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
	var fleet: Dictionary = g.of(0, "sea")[0]
	fleet.traits = ["admiral", "hunter"]
	ok(fleet.unit != null and fleet.unit.key == "carrier", "the carrier is the flagship")
	var sub: Dictionary = many("submarine", 1, sea, 1)[0]
	ok(near(g.damage_mult(ships[0], sub), 1.45) and near(g.damage_mult(ships[0], ships[1]), 1.15), "Submarine Hunter counts against submarines only")

	# ---- a record, and losses
	for i in range(8): g.credit_kill(tanks[2])
	ok(int(land.level) == 2 and near(g.damage_mult(tanks[2]), 1.1875), "8 kills: the second level, a quarter more")
	var before: int = g.members(land).size()
	g._release(land)
	g._fall(land, "killed in action")
	var deputy = g.group_of(tanks[0])
	ok(deputy != null and deputy.id != land.id and int(deputy.level) == 1 and int(deputy.number) == 1 and deputy.traits[0] == "spearhead" and g.members(deputy).size() == before, "a commander who falls has a deputy: the same group, a new start")
	ok(near(g.damage_mult(tanks[0]), 1.0), "who needs two minutes")
	w.game_time += 121.0
	g._next_offer = w.game_time + 300.0
	g.update(1.1)
	ok(g.damage_mult(tanks[0]) > 1.1 and deputy.unit != null, "and then leads")
	land = deputy

	# ---- divisions and transports
	var dv: RefCounted = w.divisions
	var room: int = dv.most(0)
	var loose := many("soldier", 5, at + Vector3(0, 0, 50))
	for u in loose: u.selected = true
	g.hire(0, "land")
	for u in loose: u.selected = false
	var second: Dictionary = g.group_of(loose[0])
	ok(dv.most(0) == room + 1, "each land group lets your staff run one more division")
	var d: Dictionary = dv.form(loose)
	var late: Dictionary = many("soldier", 1, at + Vector3(0, 0, 60))[0]
	dv.add(d, [late])
	g._rebuild()
	ok(dv.general_of(d) == second and g.group_of(late) == second, "a group formed into a division keeps its commander, and men who join the division join the group")
	var heli: Dictionary = many("helicopter", 1, loose[0].node.position)[0]
	var rider: Dictionary = loose.filter(func(u): return not u.has("general"))[0]
	preload("res://scripts/airlift.gd").embark(w, heli, rider)
	ok(int(heli.cargo[0].battle_group) == int(second.id) and g._strength_on_paper(second) == 6, "a soldier aboard a helicopter still counts in the group")
	var landed: Array = preload("res://scripts/airlift.gd").unload(w, heli)
	ok(landed.size() == 1 and g.group_of(landed[0]) == second, "and is in it when he lands")

	# ---- nations
	var was: String = w.map.nations[0].get("id", "")
	w.map.nations[0]["id"] = "ethiopia"
	for u in ships + [sub]: w.kill(u, true)
	ok(g.closed(0, "sea") != "" and g.hire(0, "sea").contains("no warships"), "a nation without a navy has no admirals")
	ok(g.closed(0, "land") == "" and g.closed(0, "air") == "", "Ethiopia has an army and an air force")
	if was == "": w.map.nations[0].erase("id")
	else: w.map.nations[0]["id"] = was

	# ---- the rivals
	ok(range(1, w.diplomacy.n).all(func(i): return g.of(i).size() == 2 and not g.of(i, "land").is_empty()), "every rival begins with two groups, one of them on land")
	many("tank", 45, w.ai.nations[0].get("home", at + Vector3(60, 0, 60)) if w.ai.nations[0].get("home") is Vector3 else at + Vector3(60, 0, 60), 1)
	w.ai.nations[0].money = 50000.0
	for i in range(4):
		g._ai_next = 0.0
		g._ai_staff()
	var theirs: Array = g.of(1, "land")
	ok(theirs.size() >= 3 and float(w.ai.nations[0].money) < 50000.0, "a rival with money and men buys more (%d on land)" % theirs.size())
	ok(theirs.all(func(x): return g.members(x).size() <= Generals.capacity(x)) and g.members(theirs[0]).size() == 16, "and fills them, within the same limits")

	# ---- the window
	w.hud.open_battle_groups()
	await process_frame
	ok(w.hud._panels.defence_tab == "generals" and press("Buy another group: $%d" % int(g.hire_cost())) and press("Buy group"), "a group is bought in the window")
	var fresh: Dictionary = g.of(0, "land")[-1]
	ok(g.members(fresh).is_empty(), "without a selection it starts empty")
	g.dismiss(second)
	g.dismiss(land)
	ok(press("Take free units") and g.members(fresh).size() == 16, "and takes free units at a press")
	press("Select group")
	ok(w.units.filter(func(u): return u.selected).size() == 16, "the group is selected at a press")
	ok(press("Release selected") and g.members(fresh).is_empty() and press("Add selected") and g.members(fresh).size() == 16, "the selected leave and join")
	for branch in ["air", "sea"]:
		w.hud._panels.group_branch = branch
		w.hud.refresh_side()
	w.hud._panels.group_branch = "land"

	# ---- saves
	fresh.kills = 5
	var size: int = g.of(0).size()
	var snap: Dictionary = JSON.parse_string(JSON.stringify(w.saves.capture()))
	w.saves.restore(snap)
	g = w.generals
	var back: Dictionary = g.of(0, "land")[-1]
	ok(g.of(0).size() == size and back.name == fresh.name and int(back.kills) == 5 and g.members(back).size() == 16 and g.commander(g.members(back)[0]) == back, "a save keeps the groups, their units and their record")
	ok(g.candidates.sea.size() == 3, "and the candidates")
	# A save of 1.3.0: generals without a branch, candidates in one list.
	var old: Dictionary = snap.duplicate(true)
	old.generals.candidates = []
	for s in old.generals.roster:
		s.erase("branch")
		s.erase("number")
	for s in old.units: s.erase("battle_group")
	w.saves.restore(old)
	g = w.generals
	ok(g.of(0).size() == size and g.candidates.land.size() == 3 and g.of(0).any(func(x): return x.unit != null and g.commander(x.unit) == x), "a general of the field from an older save commands a group of his own")

	print("BATTLE-GROUPS %s %d passed, %d failed" % ["PASS" if failed == 0 else "FAIL", passed, failed])
	quit(0 if failed == 0 else 1)

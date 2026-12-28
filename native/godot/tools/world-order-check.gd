extends SceneTree
## The world behaves like one (native/WORLD-2026-12-26.md): no war without a cause, quarrels that grow and are settled, a truce
## after a war, policies abroad and at home for every nation, forbidden weapons as a last resort, armed groups, saves.
const Doctrine := preload("res://scripts/national_doctrine.gd")
const Statecraft := preload("res://scripts/ai_statecraft.gd")
var passed := 0
var failed := 0
var w: Node
var q: RefCounted
var d: Node

func ok(cond: bool, msg: String) -> void:
	if cond: passed += 1
	else: failed += 1
	print(("ok   " if cond else "FAIL ") + msg)

func _initialize() -> void: call_deferred("_run")

func calm() -> void:
	q.quarrels.clear()
	q.truce.clear()
	for a in range(d.n):
		for b in range(a):
			for grid in [d.war, d.alliance, d.pact, d.nap]: d.set_flag(grid, a, b, false)
			d.set_score(a, b, 0.0)
			q.base[q.key(a, b)] = 0.0
	w.standoffs.crisis = {}
	w.engagement.operations.clear()
	w.hud._letters.clear()

func army(owner: int, n: int) -> void:
	for u in w.units:
		if int(u.owner) == owner and u.dmg > 0.0: u.dead = true
	w.units = w.units.filter(func(u): return not u.dead)
	var home = null
	for b in w.buildings:
		if b.owner == owner and b.key == "hq": home = b.root.position
	for i in range(n): w.spawn_unit("soldier", w.divisions._ground(home + Vector3((i % 6 - 3) * 2.5 + 16.0, 0, (i / 6) * 2.5)), owner)

func _run() -> void:
	seed(11)
	set_meta("match_config", {"map": "continent", "players": 4, "nation": 0, "style": "standard", "fog": false, "levels": ["hard", "hard", "hard", "hard", "hard"]})
	change_scene_to_file("res://world.tscn")
	for _i in range(40000):
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true and current_scene.get("menu") != null:
			w = current_scene
			break
	w.start_match("hard")
	if w.menu.get("_root") != null: w.menu._root.hide()
	paused = false
	await process_frame
	w.set_physics_process(false)      # (every step here is called by hand)
	w.ai.set_physics_process(false)
	w.diplomacy.set_process(false)
	w.espionage.set_process(false)
	q = w.disputes
	d = w.diplomacy
	q.step(1.0)

	# ---- policies
	var ids: Array = preload("res://scripts/factions.gd").IDS
	ok(ids.all(func(i): return Doctrine.OF.has(i)), "every nation of the game has its own policies (%d)" % ids.size())
	ok(Doctrine.OF.values().all(func(r): return Doctrine.POLICIES.has(r[0]) and Doctrine.HOME.has(r[1])), "and both of them exist, abroad and at home")
	ok(float(Doctrine.POLICIES.movement.claims) > Doctrine.POLICIES.keys().filter(func(k): return k != "movement").map(func(k): return float(Doctrine.POLICIES[k].claims)).max() and float(Doctrine.POLICIES.movement.strikes) > 2.0 * float(Doctrine.POLICIES.fortress.strikes), "an armed movement is more violent than any state")
	ok(int(w.politics.state[1].laws.nuclear) == Doctrine.nuclear_rule(w, 1), "a rival's laws follow its own policy (%s)" % d.name_of(1))

	# ---- no war without a cause
	calm()
	w.game_time = 3000.0
	army(1, 20)
	army(2, 6)
	d.set_score(1, 2, -90.0)
	ok(not d.ai_wants_war(1, 2) and not q.would_fight(1, 2), "hatred alone is no cause for war")
	for i in range(60): d.tick()
	ok(not d.at_war(1, 2), "and ten minutes of it start none")
	q.note(2, 1, "border", "Testland")
	ok(q.cause(1, 2) == "" and q.causes(1, 2).size() == 1 and q.causes(2, 1).is_empty(), "a quarrel over a border is a cause for one side, and not enough while it is cool")
	q.of(1, 2).heat = 90.0
	d.set_score(1, 2, -60.0)
	ok(q.cause(1, 2) == "the border at Testland" and d.ai_wants_war(1, 2), "when it has come to a head, it is (%s)" % q.cause(1, 2))
	ok(q.demand_for(1, 2) == "province", "and what is demanded follows from it")
	ok(q.would_fight(1, 2), "the stronger side would fight")
	army(1, 2)
	ok(not q.would_fight(1, 2), "but not when it is the weaker")
	army(1, 20)
	d.declare_war(1, 3)
	ok(not q.would_fight(1, 2), "nor with another war on its hands")
	d.make_peace(1, 3)
	w.game_time = 200.0
	ok(not q.would_fight(1, 2), "nor in the opening minutes")
	w.game_time = 3000.0

	# ---- how a quarrel lives
	calm()
	q.quarrel(1, 2, "tariffs")
	for i in range(80): q._live(1, 2, q.of(1, 2), 5.0) if not q.of(1, 2).is_empty() and i < 40 else null
	var one: float = q.heat(1, 2)
	ok(one < q.WAR, "one ordinary matter never leads to war by itself (%.0f of 100)" % one)
	var ended := 0
	var wars := 0
	for i in range(60):
		calm()
		w.game_time = 3000.0
		q.quarrel(1, 2, ["border", "tariffs", "ore", "fishing"][i % 4])
		for k in range(260):   # some twenty minutes
			w.game_time += 5.0
			if q.of(1, 2).is_empty(): break
			q._live(1, 2, q.of(1, 2), 5.0)
			if k % 2 == 0: d.tick()
			if d.at_war(1, 2): break
		if d.at_war(1, 2): wars += 1
		elif q.heat(1, 2) < q.DISPUTE: ended += 1
	ok(ended > 40 and wars < 12, "of 60 quarrels %d ended and %d became wars" % [ended, wars])
	w.game_time = 3000.0

	# ---- you
	calm()
	q.note(0, 1, "spy")
	q.of(0, 1).heat = 30.0
	w.standoffs.influence[0] = 100.0
	var settled := false
	for i in range(20):
		w.game_time += 61.0
		q.of(0, 1).get("causes", {}).get("spy", {}).until = w.game_time + 100.0
		w.standoffs.influence[0] = 100.0
		q.talks(1)
		if q.causes(1, 0).is_empty():
			settled = true
			break
	ok(settled and q.heat(0, 1) <= 20.0, "you can talk a quarrel away")
	q.note(0, 1, "spy")
	w.economy.res.money = 1000.0
	q.concede(1)
	ok(q.causes(1, 0).is_empty() and absf(w.economy.res.money - 1000.0 + q.CONCESSION) < 0.01, "or pay to close it")
	calm()
	army(0, 3)
	army(1, 24)
	q.note(0, 1, "strike")
	q.note(0, 1, "border", "Testland")
	d.set_score(0, 1, -80.0)
	q.of(0, 1).heat = 95.0
	q.of(0, 1).hot = 100.0
	ok(q._decide(0, 1, q.of(0, 1)) and (int(w.standoffs.crisis.get("from", -1)) == 1 or w.engagement.active(0, 1)), "a rival with a cause comes to you with a demand before it comes with an army")
	calm()
	var trust: float = w.standoffs.credibility_of(0)
	d.declare_war(0, 1)
	ok(w.standoffs.credibility_of(0) < trust and not q.causes(2, 0).is_empty(), "a war you start without a cause costs your word, and the others hold it against you")
	d.make_peace(0, 1)
	q.note(0, 1, "border", "Testland")
	q.of(0, 1).heat = 95.0
	ok(q.cause(1, 0) == "", "after a war there is a truce, whatever the quarrel")
	calm()
	q.note(1, 0, "strike")
	trust = w.standoffs.credibility_of(0)
	d.declare_war(0, 1)
	ok(w.standoffs.credibility_of(0) >= trust and q.causes(2, 0).is_empty(), "with a cause nobody blames you")

	# ---- strikes
	calm()
	for b in w.buildings:
		if int(b.owner) == 2 and b.key == "hq":
			w.place_building("farm", w.ai.find_spot(w.ai.nations[1], b, "farm"), 2, true)
			break
	var hp: float = 0.0
	for b in w.buildings: if int(b.owner) == 2: hp += b.hp
	q.strike(1, 2)
	var after: float = 0.0
	for b in w.buildings: if int(b.owner) == 2 and not b.dead: after += b.hp
	ok(after < hp and not d.at_war(1, 2) and q.cause(2, 1) != "", "a strike across the border hurts, is no war, and gives the other side a cause")

	# ---- peace is for building
	calm()
	var n: Dictionary = w.ai.nations[0]
	n.money = 50000.0
	var tech: float = float(n.get("tech", 0.0))
	var kinds := {}
	for i in range(60): kinds[q.programme(n)] = true
	ok(kinds.size() == 4 and float(n.tech) > tech and q.income_bonus(1) > 0.0 and q.income_bonus(1) <= 0.3, "in peace a government spends on science, its economy, its people and its friendships (income +%d%%)" % roundi(q.income_bonus(1) * 100.0))
	n.money = 50000.0
	d.declare_war(1, 2)
	var had: int = int(n.programmes)
	q._next.clear()
	for i in range(100): q._programmes(5.0)
	ok(int(n.programmes) == had, "and not in war")

	# ---- forbidden weapons
	calm()
	for i in range(1, d.n): w.politics.state[i].laws.nuclear = Doctrine.nuclear_rule(w, i)
	ok(Doctrine.NUCLEAR.china == 0 and Doctrine.NUCLEAR.india == 0 and Doctrine.NUCLEAR.russia == 2, "each nuclear power has its own rule for the bomb")
	w.defcon.nuclear_used(2, [3])
	ok([0, 1, 3].all(func(i): return q.cause(i, 2) != ""), "whoever uses the bomb gives every capital a cause")

	# ---- armed groups
	calm()
	var c: RefCounted = w.cells
	c.groups.clear()
	w.support.support[2] = 90.0
	w.support.support[3] = 15.0
	ok(c.disorder(3) > c.disorder(2) + 0.5, "armed groups find ground in a state that is coming apart")
	var g: Dictionary = c.form(3)
	ok(not c.attack(g, 0).is_empty() and q.causes(0, 3).any(func(x): return x[0] == "shelter"), "a bomb from abroad is held against the state that shelters them")
	for i in range(120): c.step(5.0)
	ok(int(g.attacks) >= 2, "they go on without a declaration of any kind (%d attacks in ten minutes)" % int(g.attacks))
	g.host = 0
	for i in range(12):
		if g in c.groups:
			w.economy.res.money = 5000.0
			g.hunted = -999.0
			c.hunt(g)
	ok(not g in c.groups, "and can be hunted down")

	# ---- saves
	c.groups.clear()
	c.form(3)
	q.note(1, 0, "border", "Testland")
	var kept = JSON.parse_string(JSON.stringify({"q": q.capture(), "c": c.capture()}))
	q.restore({})
	c.restore({})
	ok(q.quarrels.is_empty() and c.groups.is_empty(), "an older save starts with a quiet world")
	q.restore(kept.q)
	c.restore(kept.c)
	q._live(0, 1, q.of(0, 1), 5.0)
	ok(q.causes(0, 1).size() >= 1 and c.groups.size() == 1 and c.groups[0].host is int, "quarrels and groups are kept in a save")
	print("WORLD ORDER: %d passed, %d failed" % [passed, failed])
	print("PASS world-order-check" if failed == 0 else "FAIL world-order-check")
	quit(0 if failed == 0 else 1)

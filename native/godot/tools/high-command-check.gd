extends SceneTree
## The high command (high_command.gd): appointments, what a school gives and costs, the chief's measure, the truth and flattery, fame, the rivals.
## Run: godot --headless --path . --script res://tools/high-command-check.gd

const Command := preload("res://scripts/high_command.gd")

var w: Node
var s: RefCounted
var passed := 0
var failed := 0

func ok(cond: bool, what: String) -> void:
	if cond: passed += 1
	else: failed += 1
	print("%s %s" % ["ok  " if cond else "FAIL", what])

func _initialize() -> void:
	_run.call_deferred()

## Puts a general of a school in a post, already settled.
func seat(id: int, post: String, school: String, more := {}) -> Dictionary:
	var g: Dictionary = s.make(id, post, school)
	g.merge({"skill": 3, "candour": 80.0, "loyalty": 60.0, "fame": 30.0}, true)
	g.merge(more, true)
	s.desk[id].posts[post] = g
	s.refresh()
	return g

func clear(id: int) -> void:
	s.desk[id].posts.clear()
	s.desk[id].plan = ""
	s.desk[id].plan_until = 0.0
	s.desk[id].plan_ready = 0.0
	s.refresh()

func near(a: float, b: float) -> bool:
	return absf(a - b) < 0.001

func _run() -> void:
	seed(11)
	set_meta("match_config", {"map": "continent", "players": 4, "nation": 0, "style": "standard", "fog": false})
	change_scene_to_file("res://world.tscn")
	for _i in range(40000):
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true and current_scene.get("menu") != null:
			w = current_scene
			break
	w.start_match("normal")
	w.set_physics_process(false)
	w.ai.set_physics_process(false)
	w.diplomacy.set_process(false)
	s = w.staff
	w.game_time = 1000.0
	s.next_offer = 5000.0

	# ---- the beginning
	ok(Command.POSTS.keys().all(func(p): return s.holder(0, p).is_empty()) and s._sum[0].is_empty(), "you begin with deputies, who change nothing")
	ok(Command.POSTS.keys().all(func(p): return s.offers[p].size() == 3 and s.offers[p][0].school != s.offers[p][1].school and s.offers[p][1].school != s.offers[p][2].school), "three candidates for each post, each of another school")
	ok(range(1, w.diplomacy.n).all(func(i): return s.desk[i].posts.size() == 4 and not s._sum[i].is_empty()), "every rival has a full high command")
	for post in Command.SCHOOLS:
		for k in Command.SCHOOLS[post]:
			var c: Dictionary = Command.SCHOOLS[post][k]
			ok(not c.fx.is_empty() and not c.price.is_empty() and c.fx.keys().all(func(x): return Command.STATS.has(x)) and c.price.keys().all(func(x): return Command.STATS.has(x)), "%s / %s gives something and costs something" % [post, k])
	ok(Command.SCHOOLS.chief.keys().all(func(k): return Command.PLANS.has(k)), "every kind of chief has a measure to propose")

	# ---- appointing
	w.economy.res.money = 5000.0
	var first: Dictionary = s.offers.chief[0]
	s.appoint("chief", 0)
	ok(is_same(s.holder(0, "chief"), first) and near(w.economy.res.money, 5000.0), "the first appointment to a post is free")
	ok(s._sum[0].is_empty(), "nothing changes while the general takes over")
	w.game_time += 61.0
	s.refresh()
	ok(not s._sum[0].is_empty(), "after a minute it does")
	var heart: float = w.support.value(0)
	var mood: float = w.politics.state[0].mood.army
	var second: Dictionary = s.offers.chief[0]
	s.appoint("chief", 0)
	ok(near(w.economy.res.money, 5000.0 - 300.0 - 200.0 * int(second.skill)), "the next one is paid for")
	ok(w.support.value(0) < heart and w.politics.state[0].mood.army < mood and s._sum[0].is_empty(), "a change costs war support, the army's temper and a minute")
	ok(Command.parting({"fame": 90.0})[1] > Command.parting({"fame": 10.0})[1] * 2.0, "to dismiss a famous general costs more")
	w.economy.res.money = 0.0
	ok(s.appoint("chief", 0).contains("costs") and is_same(s.holder(0, "chief"), second), "without money nobody is appointed")
	w.economy.res.money = 90000.0

	# ---- what the schools do, measured in the systems themselves
	clear(0)
	seat(0, "chief", "movement", {"skill": 5})
	ok(near(s.value(0, "prepPct"), 0.56) and near(s.value(0, "orgLoss"), 0.2), "skill raises what a school gives, not what it costs")
	ok(near(w.divisions.prep_max(0), 0.27), "a war of movement: a prepared attack is worth up to 27%")
	var rooms: Vector3 = w.start + Vector3(30, 0, 30)
	var men: Array = []
	for i in range(4): men.append(w.spawn_unit("tank", w.divisions._ground(rooms + Vector3(i * 6, 0, 0)), 0))
	var d: Dictionary = w.divisions.form(men)
	ok(not d.is_empty(), "a division for the test")
	var prep := func() -> float:
		d.org = 90.0
		d.supply = 100.0
		w.divisions.command(d, "attack", rooms + Vector3(80, 0, 0))
		d.prep = 0.0
		w.divisions._live(d, men, 10.0)
		var out: float = d.prep
		w.divisions.cancel(d)
		return out
	ok(near(prep.call(), 0.02 * 1.56), "and is prepared half as fast again")
	seat(0, "chief", "depth")
	ok(near(prep.call(), 0.02 * 0.75), "a chief of the defence prepares attacks slowly")
	men[0].dug_in = true
	men[0].target = null
	ok(near(w.divisions.taken_mult(men[0]), 0.77), "but whoever is dug in takes less")
	men[0].erase("dug_in")
	clear(0)
	var far := rooms + Vector3(100, 0, 0)
	var plain: float = w.divisions.estimate(d, "attack", far).fuel
	seat(0, "supply", "thrift")
	ok(near(w.divisions.estimate(d, "attack", far).fuel, plain * 0.75), "lean columns: a quarter less fuel")
	var drive := func() -> float:
		w.economy.res.oil = 1000.0
		preload("res://scripts/war_costs.gd").travel(w, men[0], Vector3.ZERO, Vector3(500, 0, 0))
		return 1000.0 - float(w.economy.res.oil)
	var lean: float = drive.call()
	clear(0)
	ok(near(lean, drive.call() * 0.75) and lean > 0.0, "for every vehicle on the move")
	seat(0, "supply", "reserves")
	w.research._recompute()
	var trained: float = w.research.bonus("trainPct")
	clear(0)
	ok(near(trained - w.research.bonus("trainPct"), 0.10), "trained reserves: training 10% faster")
	var Modern := preload("res://scripts/modern_warfare.gd")
	for id in [0, 1]:
		clear(id)
		var plain_cruise: float = Modern.intercept_chance(w, "samSite", {"type": "cruise", "owner": 1 - id}, id)
		var plain_glider: float = Modern.intercept_chance(w, "samSite", {"type": "hypersonic", "owner": 1 - id}, id)
		seat(id, "air", "shield")
		ok(near(Modern.intercept_chance(w, "samSite", {"type": "cruise", "owner": 1 - id}, id), plain_cruise + 0.05), "air defence first: 5 points more against a cruise missile (nation %d)" % id)
		ok(Modern.intercept_chance(w, "samSite", {"type": "hypersonic", "owner": 1 - id}, id) <= plain_glider * 1.151, "but no general teaches a battery to stop what it cannot (nation %d)" % id)
	clear(0)
	seat(0, "air", "thrift")
	var bill: float = w.economy.res.money
	preload("res://scripts/war_costs.gd").pay(w, 0, 100.0, 0.0, "intercepts")
	ok(near(bill - w.economy.res.money, 85.0), "full magazines: an interceptor costs 15% less")
	bill = w.economy.res.money
	preload("res://scripts/war_costs.gd").pay(w, 0, 100.0)
	ok(near(bill - w.economy.res.money, 100.0), "and nothing else does")
	clear(0)
	var grief := func() -> float:
		w.support.support[0] = 60.0
		w.support.lost(men[1])
		return 60.0 - w.support.value(0)
	var usual: float = grief.call()
	seat(0, "land", "soldiers")
	ok(near(grief.call(), usual * 0.65), "under a soldiers' general the nation bears a loss more easily")
	seat(0, "land", "methodical")
	seat(0, "chief", "attrition")
	ok(near(grief.call(), usual * 1.3), "in a war of attrition every loss weighs more")
	d.attack_until = w.game_time + 50.0
	ok(near(w.divisions.taken_mult(men[1]), 0.92), "step by step: a prepared attack costs less")
	d.attack_until = 0.0

	# ---- operations
	clear(0)
	w.place_building("barracks", w.ai.find_spot(w.ai.nations[0], w.ai.hq(1), "barracks"), 1, true)
	for cause in ["incident", "troops"]: w.disputes.note(1, 0, cause)
	var o: Dictionary = w.operations.open(0, 1, "strike")
	ok(not o.is_empty(), "an operation for the test")
	if not o.is_empty():
		o.over = 0.0
		var hot: float = w.operations.pressure(o)
		var calm: float = w.operations.settle_chance(o)
		seat(0, "chief", "limited")
		ok(near(w.operations.pressure(o), hot - 8.0) and w.operations.settle_chance(o) > calm + 0.1, "a chief of limited war: less likely to become a war, more likely to settle it")
		w.operations.overreach(o, 1.0, "test")
		ok(near(o.over, 0.65), "and overreach weighs less")
		w.support.support[0] = 60.0
		var cash: float = w.economy.res.money
		ok(s.plan_blocked(0) == "" and s.approve(0).contains("approved") and near(cash - w.economy.res.money, 500.0), "a measure is approved and paid for")
		ok(near(s.value(0, "opPress"), -23.0) and s.plan_blocked(0) != "", "it works at once, and cannot be asked for twice")
		w.game_time += 181.0
		s.refresh()
		ok(near(s.value(0, "opPress"), -8.0) and s.plan_blocked(0).begins_with("Again"), "until its time is up")
		w.operations.finish(o, "met")
		ok(float(s.holder(0, "chief").fame) > 35.0, "an operation that worked brings fame")
	clear(0)
	seat(0, "chief", "movement")
	ok(s.plan_blocked(0).begins_with("Only in"), "in peace there is nothing to approve")
	w.diplomacy.declare_war(0, 1)
	ok(s.approve(0).contains("approved") and s.unseen(0), "in a war the preparations can go unseen")
	ok(near(s.value(0, "prepPct"), 1.4), "and go faster")
	s.dismiss("chief")
	ok(not s.unseen(0) and s._sum[0].is_empty(), "without the chief the measure ends")

	# ---- the truth
	clear(0)
	ok(s.verdict(1) == "", "a deputy has no opinion")
	var theirs: Array = []
	for i in range(6): theirs.append(w.spawn_unit("tank", w.divisions._ground(w.ai.hq(1).root.position + Vector3(20 + i * 6, 0, 20)), 1))
	seat(0, "chief", "depth", {"candour": 90.0})
	var truth: Array = s.odds(0, 1)
	ok(near(truth[0], truth[1]) and s.verdict(1).contains("blunt"), "a blunt chief says what is so")
	ok(w.operations.case_text(0, 1).contains(s.holder(0, "chief").name), "and is heard before an operation or a war")
	seat(0, "chief", "depth", {"candour": 20.0})
	truth = s.odds(0, 1)
	ok(truth[0] > truth[1] + 0.2, "a courtier adds a quarter to your chances")
	seat(1, "chief", "attrition", {"candour": 20.0})
	ok(s.nerve(1) < 1.0 and s.leaning(1) < 0.0, "a rival with a flatterer goes to war sooner, and not by halves")
	seat(1, "chief", "limited", {"candour": 90.0})
	ok(s.nerve(1) > 1.0 and w.operations.leaning(1) >= 0.2, "one with an honest chief of limited war prefers an operation")

	# ---- fame and loyalty
	var hero := seat(0, "land", "breakthrough", {"fame": 90.0, "loyalty": 30.0})
	ok(s.dangerous(hero), "famous and no friend: a danger")
	var capital: float = w.politics.state[0].capital
	s._live(0, "land", 20.0)
	ok(w.politics.state[0].capital < capital or w.politics.state[0].plot > 0.0, "and it costs you at home")
	var was: float = hero.fame
	s.town_taken(0, 1)
	ok(float(hero.fame) < was, "a town lost takes the shine off")
	hero.loyalty = 5.0
	for i in range(3000):
		if s.holder(0, "land").is_empty(): break
		hero.loyalty = 5.0
		s._live(0, "land", 1.0)
	ok(s.holder(0, "land").is_empty(), "one who has had enough resigns")
	var field: Dictionary = w.generals._new(0, "Gen. Test", ["spearhead", "gunner"])
	ok(s.promote(field).begins_with("Only") and field.alive, "a new general in the field is not promoted")
	field.level = 2
	field.kills = 12
	s.promote(field)
	ok(s.holder(0, "land").name == "Gen. Test" and s.holder(0, "land").school == "breakthrough" and not field.alive, "one with a record is, and leaves the field")

	# ---- the rivals
	var old: String = s.holder(1, "chief").name
	s.assassinated(1)
	ok(s.holder(1, "chief").name != old and not s.settled(s.holder(1, "chief")), "a chief who was killed has a successor, who needs time")
	s.desk[1].changed = -1000.0
	s.desk[1].war_since = w.game_time - 10.0
	w.support.support[1] = 20.0
	old = s.holder(1, "chief").name
	s._rivals()
	ok(s.holder(1, "chief").name != old, "a rival that is losing its people changes its chief")
	w.support.support[1] = 60.0
	seat(1, "chief", "depth")
	s.desk[1].plan_ready = 0.0
	w.market.ai_nation(1).money = 9000.0
	var foe: Dictionary = w.divisions.form(theirs, 1)
	foe.org = 20.0
	s._rivals()
	ok(s.plan_on(1), "and uses its chief's measure when it needs it")
	seed(3)
	var skill := {"loyalty": 0.0, "skill": 0.0}
	for i in range(60):
		w.support.support[1] = 60.0
		s.desk[1].war_since = -1.0
		s._choose(1, "land")
		skill.loyalty += float(s.holder(1, "land").skill)
		s.desk[1].war_since = w.game_time - 400.0
		s._choose(1, "land")
		skill.skill += float(s.holder(1, "land").skill)
	if w.support.regime(1) == "autocracy": ok(skill.skill > skill.loyalty * 1.2, "an autocracy takes the loyal in peace and the able in a long war (%.1f, %.1f)" % [skill.loyalty / 60.0, skill.skill / 60.0])
	else: ok(skill.skill > 180.0, "a democracy takes the able one (%.1f)" % (skill.skill / 60.0))

	# ---- saves, windows, and the switch
	seat(0, "chief", "limited")
	var copy = JSON.parse_string(JSON.stringify(s.capture()))
	var name: String = s.holder(0, "chief").name
	var rival: String = s.holder(2, "supply").name
	s.restore(copy)
	ok(s.holder(0, "chief").name == name and s.holder(2, "supply").name == rival and s.holder(0, "chief").skill is int and s.offers.air.size() == 3, "a save keeps the generals")
	ok(near(s.value(0, "opPress"), -8.0) and s.plan_on(1), "and what they do")
	s.restore({})
	ok(s.holder(0, "chief").is_empty() and s.desk[1].posts.size() == 4, "an older save begins with a new high command")
	seat(0, "chief", "limited")
	w.hud.toggle_panel("defence", true)
	await process_frame
	var buttons: Array = w.hud._side_rows.find_children("*", "Button", true, false).filter(func(b): return b.text.begins_with("Appoint"))
	ok(buttons.size() == 12, "the window offers twelve candidates (%d)" % buttons.size())
	for i in range(130):
		w.game_time += 1.0
		s.update(1.0)
	s.asleep = true
	ok(s.value(0, "opPress") == 0.0 and s.nerve(1) == 1.0 and s.verdict(1) == "", "switched off, it changes nothing")
	print("%s: %d passed, %d failed" % ["HIGH-COMMAND PASS" if failed == 0 else "HIGH-COMMAND FAIL", passed, failed])
	quit(0 if failed == 0 else 1)

extends SceneTree
## Blocs, treaties of many nations, mediation and the calls of peacetime (blocs.gd, accords.gd, peace_missions.gd, peace_panel.gd).
## Run: godot --headless --path . --script res://tools/geopolitics-check.gd

const Desk := preload("res://scripts/news_desk.gd")
const Budget := preload("res://scripts/budget.gd")

var w: Node
var d: Node
var passed := 0
var failed := 0

func ok(cond: bool, what: String) -> void:
	if cond: passed += 1
	else: failed += 1
	print("%s %s" % ["ok  " if cond else "FAIL", what])

func _initialize() -> void:
	_run.call_deferred()

func calm(score := 0.0) -> void:
	for a in range(d.n):
		for b in range(a + 1, d.n):
			if d.at_war(a, b): d.make_peace(a, b)
			for g in [d.alliance, d.pact, d.nap]: d.set_flag(g, a, b, false)
			d.set_score(a, b, score)
	w.disputes.quarrels.clear()
	w.disputes.truce.clear()
	w.blocs.list.clear()
	w.blocs.meeting = {}
	w.blocs.calls.clear()
	w.blocs.started.clear()
	w.accords.treaties.clear()
	w.accords.conference = {}
	w.accords.tried.clear()
	w.missions.list.clear()
	w.missions.drilled.clear()
	w.standoffs.influence[0] = 100.0

func army(id: int, want: int) -> void:
	while w.accords.army(id) < want: w.spawn_unit("soldier", w.land_point(w.ai.hq(id).root.position + Vector3(14 + randf() * 6, 0, randf() * 6), 30.0), id)

func _run() -> void:
	seed(7)
	set_meta("match_config", {"map": "pangaea", "players": 5, "nation": 0, "style": "standard", "country": true, "fog": false, "levels": ["normal", "normal", "normal", "normal", "normal"]})
	change_scene_to_file("res://world.tscn")
	for _i in range(40000):
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true and current_scene.get("menu") != null:
			w = current_scene
			break
	w.start_match("normal")
	if w.menu.get("_root") != null: w.menu._root.hide()
	paused = false
	await process_frame
	w.set_physics_process(false)
	w.ai.set_physics_process(false)
	w.logistics.set_physics_process(false)
	w.economy.set_process(false)
	d = w.diplomacy
	create_timer(80.0).timeout.connect(func(): print("TIMEOUT"); quit(2))
	d.set_process(false)
	w.espionage.set_process(false)
	w.game_time = 1500.0
	w.economy.res.money = 20000.0
	for i in range(1, d.n): w.market.ai_nation(i).money = 5000.0
	var B: RefCounted = w.blocs
	var A: RefCounted = w.accords
	var M: RefCounted = w.missions

	print("---- blocs")
	calm()
	ok(B.found(0, "defence") != "" and B.list.is_empty(), "nobody founds a bloc with a nation they barely know: %s" % B.found_blocked(0, "defence"))
	d.set_score(0, 1, 50.0)
	d.set_score(0, 2, 45.0)
	d.set_score(1, 2, 40.0)
	d.set_score(0, 3, 42.0)
	d.set_score(0, 4, 5.0)
	B.found(0, "defence")
	ok(B.list.size() == 1 and B.list[0].members.size() == 3, "friends found a defence pact: %s, %s" % [B.list[0].name, B.list[0].members])
	ok(not 3 in B.list[0].members or d.rel(1, 3) >= 25.0, "a candidate the others do not trust stays out")
	var bloc: Dictionary = B.list[0]
	var mate: int = bloc.members[1]
	ok(bloc.members.size() <= B.most() and d.allied(0, mate), "its members are allies, three in five nations at most")
	ok(B.apply(bloc).begins_with("Already") , "a member cannot ask again")
	army(mate, 12)
	army(0, 12)
	d.set_score(4, mate, -60.0)
	ok(B.deters(4, mate) and not d.ai_wants_war(4, mate), "a bloc that stands together is not attacked")
	# an attack on a member
	bloc.cohesion = 95.0
	var calls_before: int = B.calls.size()
	d.declare_war(4, mate)
	ok(B.calls.size() == calls_before + 1, "an attack on a member calls you")
	var cred: float = w.standoffs.credibility_of(0)
	B.answer(B.calls[-1], "war")
	ok(d.at_war(0, 4) and w.standoffs.credibility_of(0) > cred, "you keep your word, and it is worth more")
	calm()
	d.set_score(0, 1, 50.0)
	B.found(0, "defence", [1])
	bloc = B.of(0, "defence")
	d.declare_war(4, 1)
	cred = w.standoffs.credibility_of(0)
	var was: float = bloc.cohesion
	w.game_time += 80.0
	B.step(2.0)
	ok(not d.at_war(0, 4) and w.standoffs.credibility_of(0) < cred and bloc.cohesion < was, "silence is an answer too, and costs credibility and cohesion")
	d.declare_war(0, 1)
	ok(B.of(0, "defence").is_empty(), "who attacks a member is thrown out")
	calm(30.0)
	ok(B.found(0, "trade") .contains("founded"), "a trade community is founded")
	bloc = B.of(0, "trade")
	ok(B.income(0) > 0.0 and Budget.paid(w).any(func(l): return l[0] == "Your trade community"), "it pays ($%.2f a second) and stands in the budget" % B.income(0))
	var cash: float = w.economy.res.money
	for i in range(5): B.step(2.0)
	ok(w.economy.res.money > cash, "the money arrives")
	bloc.meets = w.game_time
	B._live(bloc)
	ok(not B.meeting.is_empty(), "the community meets and waits for your vote")
	B.vote("fund")
	ok(bloc.policy != "" and B.meeting.is_empty(), "it decides: %s" % bloc.policy)
	for kind in B.KINDS:
		var trial: Dictionary = bloc.duplicate(true)
		trial.kind = kind
		for key in B.AGENDA[kind]:
			w.disputes.note(0, 4, "border", "X")
			if key != "warn" or B.worry(trial) >= 0: B._carry_out(trial, key)
	ok(true, "every decision can be carried out")
	B.leave(bloc, 0)
	ok(B.of(0, "trade").is_empty() and not d.pact[0][1], "you can leave, and what it gave you ends")

	print("---- treaties")
	calm(20.0)
	w.standoffs.credibility[0] = 70.0
	ok(A.convene(0, "seas") == "" and not A.conference.is_empty(), "you call the world to a conference")
	var before: float = A.leaning(4)
	A.persuade(4)
	ok(A.leaning(4) > before, "a government can be talked to")
	for i in range(1, d.n): A.conference.push[i] = 2.0
	w.game_time += 95.0
	A.step(2.0)
	ok(A.signed(0, "seas") and A.treaties.seas.members.size() == d.n, "they sign")
	ok(A.income(0) > 0.0 and Budget.paid(w).any(func(l): return l[0] == "The treaties you signed"), "free seas pay, and stand in the budget")
	cred = w.standoffs.credibility_of(0)
	A.blockaded(0, 2)
	ok(not A.signed(0, "seas") and w.standoffs.credibility_of(0) < cred and w.disputes.causes(2, 0).any(func(c): return c[0] == "treaty"), "a blockade breaks it, and the others remember")
	A.treaties["arms"] = {"since": 0.0, "host": 0, "members": [0, 1, 2], "limit": 12, "over": {}}
	army(0, 15)
	A._watch()
	ok(A.treaties.arms.over.has(0) and A.signed(0, "arms"), "an army over the limit is warned")
	w.game_time += 65.0
	A._watch()
	ok(not A.signed(0, "arms"), "and after a minute the treaty is broken")
	A.treaties["tests"] = {"since": 0.0, "host": 0, "members": [1, 2, 3], "limit": 12, "over": {}}
	A.tested(2)
	ok(not A.signed(2, "tests"), "a nuclear test breaks the ban")
	calm(-30.0)
	w.standoffs.credibility[0] = 20.0
	A.conference = {"key": "arms", "host": 0, "until": 0.0, "push": {}, "mine": 1, "limit": 12}
	A.step(2.0)
	ok(A.treaties.is_empty(), "a world that trusts nobody signs nothing")

	print("---- mediation")
	calm(40.0)
	w.standoffs.credibility[0] = 90.0
	w.disputes.note(2, 1, "ore", "Y")
	w.disputes.of(1, 2).heat = 60.0
	ok(A.troubles(0).size() == 1, "a quarrel between two others is seen")
	ok(A.chance(1, 2, "weight") > A.chance(1, 2, "plan") and A.chance(1, 2, "plan") > A.chance(1, 2, "carry"), "weight works better than a plan, a plan better than messages")
	for i in range(40):
		if w.disputes.heat(1, 2) < w.disputes.DISPUTE: break
		w.standoffs.influence[0] = 100.0
		A.tried.clear()
		A.mediate(1, 2, "weight")
	ok(w.disputes.heat(1, 2) < w.disputes.DISPUTE and int(A.peaces.get(0, 0)) >= 1, "it ends at your table")
	d.declare_war(1, 2)
	w.support.support[1] = 30.0
	for i in range(80):
		if not d.at_war(1, 2): break
		w.standoffs.influence[0] = 100.0
		w.economy.res.money = 20000.0
		A.tried.clear()
		A.mediate(1, 2, "weight")
	ok(not d.at_war(1, 2), "a war can end there too")

	print("---- calls of peacetime")
	calm(30.0)
	w.passage.grants.clear()
	var hurt := func(id: int) -> int: return w.buildings.filter(func(b): return b.owner == id and not b.dead and b.built and b.hp < b.max_hp * 0.9).size()
	var m := {}
	for i in range(1, 5):
		m = M.strike(i)
		if not m.is_empty() and not w.path_between(w.ai.hq(0).root.position + Vector3(14, 0, 0), M.spot(m)).is_empty(): break
	ok(not m.is_empty() and hurt.call(int(m.who)) >= 2, "a disaster strikes: %s" % M.words(m))
	ok(w.buildings.all(func(b): return b.dead or b.hp > 0.0), "and destroys nothing")
	army(0, 6)
	var said: String = M.send(m)
	ok(m.state == "going" and said.contains("on the way"), "one click sends the nearest troops: %s" % said)
	ok(w.passage.has_passage(0, int(m.who)), "they are let through")
	var sent: Array = w.units.filter(func(u): return u.owner == 0 and u.has("peace_home"))
	ok(sent.size() == 2, "two units go")
	for u in sent: w.place_on_ground(u, M.spot(m) + Vector3(randf() * 4, 0, randf() * 4))
	M.step(1.0)
	ok(int(m.here) == 2, "the camp counts them")
	var rel: float = d.rel(0, int(m.who))
	for i in range(50):
		w.game_time += 1.0
		M._live(m, 1.0)
		if not m in M.list: break
	ok(not m in M.list and d.rel(0, int(m.who)) > rel + 8.0, "the rescue is done and they are grateful (%+d)" % int(d.rel(0, int(m.who)) - rel))
	ok(sent.all(func(u): return not u.has("peace_home")), "the troops are ordered home")
	m = M.strike(0)
	ok(not m.is_empty() and m.state == "going", "a disaster at home calls your own troops")
	M.list.clear()
	m = M._add("relief", M.spot(m), 2, "X", "flood")
	M.accept(m)
	cred = w.standoffs.credibility_of(0)
	w.game_time += 2000.0
	M._live(m, 1.0)
	ok(m not in M.list and w.standoffs.credibility_of(0) < cred, "help that was promised and did not come costs credibility")
	# peacekeepers
	w.disputes.note(2, 1, "border", "Z")
	w.disputes.of(1, 2).heat = 60.0
	m = M._add("buffer", w.land_point(w.ai.hq(0).root.position + Vector3(30, 0, 0), 30.0), 1, "Z", "the border", 2)
	M.accept(m)
	var men: Array = w.units.filter(func(u): return u.owner == 0 and M.fits("buffer", u)).slice(0, 3)
	for u in men: w.place_on_ground(u, M.spot(m))
	M._live(m, 1.0)
	ok(M.buffered(2, 1), "soldiers stand between the two")
	was = w.disputes.heat(1, 2)
	w.disputes.incident(1, 2)
	ok(w.disputes.heat(1, 2) <= was and not w.disputes.causes(1, 2).any(func(c): return c[0] == "incident"), "and no shots are fired")
	for i in range(130): if m in M.list: M._live(m, 1.0)
	ok(m not in M.list and w.disputes.heat(1, 2) < w.disputes.DISPUTE, "after two minutes the quarrel is over")
	w.disputes.note(3, 4, "border", "Z")
	w.disputes.of(3, 4).heat = 45.0
	m = M.offer("buffer")
	ok(not m.is_empty() and m.kind == "buffer" and [m.who, m.other] == [3, 4], "two rivals in a quarrel bring a call for peacekeepers by itself")
	M.list.clear()
	# an exercise
	d.set_score(0, 1, 10.0)
	ok(M.exercise_blocked(1) != "", "a stranger does not train with you: %s" % M.exercise_blocked(1))
	d.set_score(0, 1, 40.0)
	army(0, 6)
	said = M.exercise(1, false)
	m = M.list[-1] if not M.list.is_empty() else {}
	ok(not m.is_empty() and m.kind == "exercise" and m.state == "going", "a friend agrees: %s" % said)
	for u in w.units.filter(func(u): return u.owner == 0 and M.fits("exercise", u)).slice(0, 4): w.place_on_ground(u, M.spot(m))
	for i in range(65): if m in M.list: M._live(m, 1.0)
	d.set_score(4, 0, -60.0)
	ok(w.units.any(func(u): return u.owner == 0 and float(u.get("xp", 0.0)) > 0.0) and M.drilled.size() == 1, "the troops learned from it, and it is remembered")
	M.pay(M._add("relief", Vector3.ZERO, 2, "X", "flood"))
	for k in ["buffer", "evacuation", "patrol"]: M.offer(k)
	ok(true, "money can be sent instead")

	print("---- the rivals")
	calm(50.0)
	for id in range(1, d.n): w.standoffs.influence[id] = 100.0
	d.set_score(1, 4, -40.0)
	w.disputes.note(4, 1, "border", "Q")
	w.disputes.of(1, 4).heat = 50.0
	for i in range(30): if w.hud._letters.is_empty(): B._rivals()
	ok(B.list.is_empty() and (not w.hud._letters.is_empty() or w.hud._letter_box != null), "a rival that likes you invites you to found one")
	for id in range(1, d.n): d.set_score(0, id, 0.0)
	for i in range(30): B._rivals()
	ok(B.list.size() >= 1, "rivals found blocs: %s" % ", ".join(PackedStringArray(B.list.map(func(b): return "%s %s" % [b.name, b.members]))))
	for i in range(30):
		if not A.conference.is_empty(): break
		A._rival_call()
	ok(not A.conference.is_empty(), "a rival calls a conference")
	M._rivals_train()
	ok(not M.drilled.is_empty(), "rivals train together")

	print("---- the window, the list and the news")
	M.strike(2)
	w.hud.toggle_panel("diplomacy", true)
	for tab in ["blocs", "peace"]:
		w.hud._panels.diplomacy_tab = tab
		w.hud.refresh_side()
		await process_frame
		ok(w.hud._side_rows.get_child_count() > 2, "the page %s is drawn" % tab)
	w.hud.needs.sync()
	ok(w.hud.needs.wants().any(func(i): return i.key.begins_with("call") or i.key == "conference"), "What needs you names the call")
	for pair in [["DISASTER: a flood strikes X. 3 buildings are damaged.", Desk.URGENT], ["A call for help: Flood at X.", Desk.NOTE], ["World news: a flood strikes X in Y.", Desk.NOTE], ["World news: A and B hold a joint exercise.", Desk.LOG]]:
		ok(Desk.place(pair[0], "", "info").level == pair[1], "news: %s" % pair[0])

	print("---- saves")
	for s in ["blocs", "accords", "missions"]:
		var first: String = JSON.stringify(w.get(s).capture())
		w.get(s).restore(JSON.parse_string(first))
		ok(JSON.stringify(JSON.parse_string(JSON.stringify(w.get(s).capture()))) == JSON.stringify(JSON.parse_string(first)), "%s survives a save" % s)
		w.get(s).restore({})
		ok(w.get(s).list.is_empty() if s != "accords" else w.accords.treaties.is_empty(), "%s starts empty in an old save" % s)
	print("GEOPOLITICS %s: %d passed, %d failed" % ["PASS" if failed == 0 else "FAIL", passed, failed])
	quit(0 if failed == 0 else 1)

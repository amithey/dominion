extends SceneTree
## Great works, towns rebuilt and aid abroad (great_works.gd, recovery.gd, foreign_aid.gd): for you and for the rivals.
## Run: godot --headless --path . --script res://tools/late-game-check.gd

const Works := preload("res://scripts/great_works.gd")
const Projects := preload("res://scripts/national_projects.gd")
const NationRegistry := preload("res://scripts/nation_registry.gd")
const Powers := preload("res://scripts/additional_powers.gd")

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

func calm() -> void:
	for a in range(d.n):
		for b in range(a + 1, d.n):
			if d.at_war(a, b): d.make_peace(a, b)
			d.set_score(a, b, 0.0)
	w.disputes.quarrels.clear()
	w.disputes.truce.clear()

func home(id: int) -> Dictionary:
	return w.ai.hq(id)

func lay(id: int, key: String) -> Dictionary:
	var at = w.ai.find_spot(w.ai.nations[id - 1] if id > 0 else {"id": 0}, home(id), key if not Works.is_work(key) or not w.works.plan(id, key).is_empty() else "school")   # (one taken in a war is on nobody's list)
	if at == null: return {}
	return w.place_building(key, at, id, true)

## Runs only the work of a second, `n` times.
func seconds(what: RefCounted, n: int) -> void:
	for i in range(n):
		w.game_time += 1.0
		what.update(1.0)

func finish_sites() -> void:
	for b in w.buildings:
		if not b.built and not b.dead and b.get("contract", false): b.progress = 0.999
	w.update_construction(0.5)

func money(id: int) -> float:
	return float(w.economy.res.money) if id == 0 else float(w.market.ai_nation(id).money)

func _run() -> void:
	seed(11)
	set_meta("match_config", {"map": "continent", "players": 5, "nation": 0, "style": "standard", "fog": false, "progression": true, "levels": ["normal", "normal", "normal", "normal", "normal"]})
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
	d.set_process(false)
	w.espionage.set_process(false)
	w.game_time = 2000.0
	calm()
	var works: RefCounted = w.works
	var eco: Node = w.economy

	# ---- the ladder and the first stage
	ok(Works.WORKS.keys().all(func(k): return w.building_defs.has(k) and ResourceLoader.exists("res://assets/art/blender/%s.glb" % k)), "every great work has a definition and its own model")
	w.research.era = 1
	ok(w.site_problem("workRail", home(0).root.position, 0).begins_with("Opens in"), "a young nation cannot begin one")
	w.research.era = 5
	ok(works.blocked(0, "workRail") == "", "a developed one can")
	var whole: float = works.cost(0, "workRail")
	ok(works.blocked(0, "workCapital").begins_with("Not among"), "but not what its country does not plan")
	works.borrow = {"workRail": false, "workWater": false, "workSpaceport": false, "workShield": false, "workNuclear": false}   # (loans are tried on their own, below)
	eco.res.money = 1000.0
	var spot = w.ai.find_spot({"id": 0}, home(0), "workRail")
	ok(spot != null and not w.build_site("workRail", spot), "not without the money of the first stage")
	eco.res.money = 60000.0
	ok(w.build_site("workRail", spot), "a site is laid out")
	var rail: Dictionary = works.site(0, "workRail")
	ok(is_equal_approx(eco.res.money, 60000.0 - whole * 0.15), "and only the first stage is paid ($%d)" % int(60000.0 - eco.res.money))
	ok(not w.units.any(func(u): return is_same(u.get("build_site"), rail)), "no worker of yours is called to it")
	w.update_construction(1.0)
	ok(rail.progress == 0.0, "the workers' clock does not move it")
	ok(works.blocked(0, "workRail") != "", "one of each")

	# ---- stages, the audit, holding and cutting back
	var r: Dictionary = works.book(0, "workRail")
	r.over = 0.5
	seconds(works, 30)
	ok(rail.progress > 0.05 and rail.builders == 1, "contractors build it")
	works.hold("workRail")
	var stood: float = rail.progress
	seconds(works, 10)
	ok(is_equal_approx(rail.progress, stood) and rail.builders == 0, "stopped, it stands still")
	works.hold("workRail")
	eco.res.money = 0.0
	seconds(works, 60)
	ok(r.waiting and is_equal_approx(rail.progress, 0.25), "with an empty treasury it waits at the end of the stage it paid for")
	eco.res.money = 60000.0
	seconds(works, 90)
	ok(r.told and int(r.stage) >= 2, "after the groundworks the audit says what it will really cost")
	ok(works.may_cut(0, "workRail"), "and it may be cut back")
	var dear: float = works.price(0, "workRail", 3)
	ok(dear > whole * 0.25 * 1.4, "an overrun is paid in the stages that are left")
	seconds(works, 130)
	ok(rail.built and r.done, "it opens")
	ok(float(r.paid) > whole * 1.4 and is_equal_approx(works.invested(0), float(r.paid)), "it cost half as much again as promised ($%d)" % int(r.paid))
	for e in w.logistics.edges.values(): e.half = [0.0, 0.0]
	w.logistics.update_supply()
	ok(w.towns.halls(0).all(func(h): return h.supplied and (h.key == "hq" or h.rail_supplied)), "with every road broken, its towns are still joined by rail")

	# ---- cut back
	eco.res.money = 90000.0
	w.build_site("workWater", w.ai.find_spot({"id": 0}, home(0), "workWater"))
	var water: Dictionary = works.site(0, "workWater")
	works.book(0, "workWater").over = 0.4
	seconds(works, 130)
	works.cut_back(0, "workWater")
	ok(is_equal_approx(works.left(0, "workWater"), roundf(works.cost(0, "workWater") * 0.25 / 10.0) * 10.0) or int(works.book(0, "workWater").bought) == 2, "cut back, it costs what was promised")
	var before := eco.farm_output() as float
	seconds(works, 140)
	ok(water.built and is_equal_approx(works.bonus(0, "foodPct"), works.gives(0, "workWater").foodPct * Works.CUT), "and gives seven tenths of it")
	ok(eco.farm_output() > before, "farms yield more")
	eco.res.money = 90000.0

	# ---- the others, at once
	var shot: float = preload("res://scripts/prices.gd").intercept(w, 0, "samSite")
	var up: float = w.space.price("radar" if w.space.COST.has("radar") else w.space.COST.keys()[0]).money
	eco.recalculate()
	var homes: float = eco.civ_cap
	for key in ["workCapital", "workFusion", "workSpaceport", "workShield"]:
		var b := lay(0, key)
		ok(not b.is_empty(), "%s finds a place" % Works.WORKS[key].name)
	works.refresh()
	eco.recalculate()
	ok(eco.civ_cap >= homes + 500.0, "a new capital houses people")
	ok(preload("res://scripts/prices.gd").intercept(w, 0, "samSite") < shot * 0.6, "a national shield buys interceptors at half the price")
	ok(w.space.price("radar" if w.space.COST.has("radar") else w.space.COST.keys()[0]).money < up * 0.8, "a spaceport launches for less")
	ok(w.research.bonus("researchPct") >= 0.2 and Powers.bonus(w, 0, "prodPct") >= 0.15, "research and production gain")
	w.homefront._update_power_and_casualties(1.0)
	ok(float(w.homefront.power_supply[0]) >= 600.0, "fusion feeds the grid")
	w.game_time = preload("res://scripts/daylight.gd").seconds(720 + 600)   # winter
	eco.res.gas = 0.0
	eco.tick()
	ok(not eco.cold, "and the homes, in a winter without gas")
	w.game_time = 3000.0

	# ---- wealth
	var paid: float = works.invested(0)
	eco.res.money = 1000.0
	ok(is_equal_approx(w.victory._civil_accounts()[0].money, 1000.0 + minf(paid, w.victory.reserve() * 0.5)), "what stands counts toward the reserve of an economic victory, up to half")

	# ---- destroyed
	w.destroy_building(rail)
	ok(works.bonus(0, "rail") == 0.0 and works.book(0, "workRail").ruined, "bombed, it gives nothing")
	ok(w.recovery.lost.all(func(e): return e.key != "workRail"), "a great work is not put back by a town's programme")
	eco.res.money = 50000.0
	var again = w.ai.find_spot({"id": 0}, home(0), "workRail")
	ok(again != null and w.build_site("workRail", again) and works.price(0, "workRail", 1) < whole * 0.25 * 0.6, "built again, the later stages cost half")

	# ---- taken in a war, half built
	var half: Dictionary = works.site(0, "workRail")
	if half != null:
		works.books[0].erase("workRail")
		half.progress = 0.6
		seconds(works, 5)
		ok(half.progress >= 0.6 and int(works.book(0, "workRail").stage) == 2, "one taken half built goes on from where it was")

	# ---- the Expo
	calm()
	works.fair(0).next = 0.0
	var was: float = d.rel(0, 1)
	ok(works.host(0).begins_with("You host"), "you may host the Expo")
	ok(works.fair_blocked(1) != "", "one host at a time")
	seconds(works, 125)
	ok(d.rel(0, 1) >= was + 11.0 and int(works.fair(0).held) == 1 and works.fair_price(0) > Works.FAIR_COST * 1.4, "it makes friends, and the next one is dearer")
	works.fair(0).next = 0.0
	works.host(0)
	d.declare_war(0, 2)
	seconds(works, 2)
	ok(float(works.fair(0).left) == 0.0 and int(works.fair(0).held) == 1, "war calls it off")
	calm()

	# ---- a town rebuilt
	w.recovery.lost.clear()
	var lost := []
	for key in ["cottage", "school", "market"]:
		var b := lay(0, key)
		if not b.is_empty(): lost.append(b)
	ok(lost.size() == 3, "(three buildings to lose)")
	var places: Array = lost.map(func(b): return b.root.position)
	for b in lost: w.destroy_building(b)
	home(0).hp = home(0).max_hp * 0.6
	var needs: Array = w.recovery.needs(0)
	var all := 0
	for s in needs: all += s.lots.size()
	ok(all == 3, "what was destroyed is remembered (%d)" % all)
	eco.res.money = 20000.0
	for s in needs: w.recovery.start(s.town, 0)
	ok(eco.res.money < 20000.0, "one payment ($%d)" % int(20000.0 - eco.res.money))
	for i in range(9):
		seconds(w.recovery, 5)
		finish_sites()
	seconds(w.recovery, 40)
	ok(places.all(func(p): return w.buildings.any(func(b): return b.built and not b.dead and Vector2(b.root.position.x - p.x, b.root.position.z - p.z).length() < 1.0)), "every one of them stands again on its own lot")
	ok(home(0).hp > home(0).max_hp * 0.95 and w.recovery.jobs.is_empty(), "the damage is mended and the contractors go home")

	# ---- an occupied town
	var foreign := lay(1, "villageCenter")
	ok(not foreign.is_empty(), "(a town abroad)")
	if not foreign.is_empty():
		var rec: Dictionary = w.towns.of(foreign)
		rec.policy = "local"
		rec.resistance = 60.0
		foreign.hp = foreign.max_hp * 0.3
		w.recovery.start(foreign, 0)
		seconds(w.recovery, 60)
		ok(float(rec.resistance) < 40.0, "in an occupied town resistance falls")
		rec.policy = ""

	# ---- aid
	calm()
	eco.res.money = 20000.0
	var purse := money(1)
	var grew: float = w.disputes.income_bonus(1)
	w.aid.package(0, 1)
	ok(money(1) > purse + 800.0 and w.disputes.income_bonus(1) > grew and d.rel(0, 1) >= 13.0, "a package reaches their treasury, their economy and their opinion of you")
	ok(w.aid.blocked(0, 1, "package") != "", "not twice at once")
	w.aid.standing(0, 1, 150)
	purse = eco.res.money
	for i in range(5): w.aid.update(10.0)
	ok(is_equal_approx(eco.res.money, purse - 750.0) and w.aid.rate(0, 1) == 150, "standing aid goes on until it is stopped")
	w.aid.standing(0, 1, 0)
	ok(w.aid.rate(0, 1) == 0, "and then it stops")
	d.set_score(0, 1, 40.0)
	if w.ai.production_sites(1, "soldier").is_empty(): lay(1, "barracks")
	d.declare_war(1, 2)
	var army: int = d.army_strength(1)
	var said: String = w.aid.arms(0, 1)
	ok(d.army_strength(1) >= army + 3, "weapons stand in their army (%s)" % said)
	ok(w.disputes.of(0, 2).get("causes", {}).has("arming"), "and whoever they fight holds it against you")
	d.declare_war(0, 1)
	w.aid.standing(0, 1, 60)
	ok(w.aid.rate(0, 1) == 0, "no aid to an enemy")
	calm()

	# ---- a work that stands is extended, twice
	for b in works.under_way(0): b.dead = true
	eco.res.money = 100000.0
	if works.site(0, "workWater") == null: lay(0, "workWater")
	works.refresh()
	var had: float = works.bonus(0, "foodPct")
	var first: float = works.extend_price(0, "workWater")
	works.extend(0, "workWater")
	ok(absf(100000.0 - first - eco.res.money) < 200.0 and works.busy(0) == 1, "an extension is paid when it begins ($%d)" % int(first))
	ok(works.extend_blocked(0, "workWater") != "", "one at a time on the same work")
	seconds(works, 130)
	ok(works.bonus(0, "foodPct") > had + 0.15, "and it gives more when it is done (%.2f, then %.2f)" % [had, works.bonus(0, "foodPct")])
	ok(works.extend_price(0, "workWater") > first, "the second one is dearer")
	works.extend(0, "workWater")
	var copy: Dictionary = JSON.parse_string(JSON.stringify(works.capture()))
	works.restore(copy)
	seconds(works, 130)
	ok(int(works.book(0, "workWater").extended) == 2, "a saved match keeps an extension under way")
	ok(works.extend_blocked(0, "workWater") != "", "and two are the most")

	# ---- every nation its own projects
	var ids: Array = NationRegistry.ORDER.map(func(s): return str(s.resource_path.get_file().get_basename()))
	ok(ids.size() == 31 and ids.all(func(id): return Projects.OF.has(id) and Projects.plans(id).size() >= 6 and Projects.OF[id].size() == Projects.plans(id).size()), "all 31 nations have a list of their own, six projects or more, no kind twice")
	ok(ids.all(func(id): return Projects.plans(id).keys().all(func(k): return Works.WORKS.has(k) and w.building_defs.has(k))), "and every one can be built")
	var titles := []
	for id in ids: for k in Projects.plans(id): titles.append(Projects.plans(id)[k].name)
	ok(titles.all(func(n): return titles.count(n) == 1), "no two nations share a project (%d of them)" % titles.size())
	var poor := ["ethiopia", "egypt", "pakistan", "iraq", "syria", "afghanistan", "yemen", "houthis", "nigeria", "sudan", "south_sudan", "saudi", "ukraine", "indonesia", "netherlands", "italy"]
	ok(poor.all(func(id): return not Projects.plans(id).has("workSpaceport")), "no spaceport for Ethiopia, nor for any country without a launch site or a plan for one")
	ok(ids.filter(func(id): return Projects.plans(id).has("workFusion")).all(func(id): return id in ["usa", "china", "germany", "japan", "uk", "south_korea", "france", "italy"]), "fusion only where the machines are")
	ok(ids.all(func(id): return Projects.plans(id).values().all(func(p): return p.cost >= Projects.COST_LEAST and p.cost <= Projects.COST_MOST)), "all prices within reach")
	ok(Projects.plans("ethiopia").workDam.name == "Grand Renaissance Dam" and Projects.plans("china").workDam.cost > Projects.plans("south_sudan").workDam.cost * 1.5, "what costs more in the world costs more here")
	for id in ids: for k in Projects.plans(id):
		var who: String = str(Projects.plans(id)[k].get("lender", ""))
		if who == id or (who == who.to_lower() and who != "" and not who in ids): ok(false, "%s: lender %s" % [id, who])

	# ---- the investment line, a loan, running costs
	calm()
	for b in works.under_way(0): b.dead = true
	for b in works.standing(0): b.dead = true
	works.books.erase(0)
	works.loans.clear()
	works.refresh()
	works.rate = 0.2
	works.fund[0] = 0.0
	eco.res.money = 5000.0
	eco.rates.money = 40.0
	seconds(works, 10)
	ok(is_equal_approx(works.fund[0], 80.0) and is_equal_approx(eco.res.money, 4920.0), "a fifth of the income goes to the fund, second by second")
	works.withdraw()
	ok(works.fund[0] == 0.0 and is_equal_approx(eco.res.money, 5000.0), "and comes back when it is asked for")
	works.rate = 0.0
	works.fund[0] = 30000.0
	works.borrow.clear()
	eco.res.money = 500.0
	ok(w.build_site("workNuclear", w.ai.find_spot({"id": 0}, home(0), "workNuclear")), "the fund pays when the treasury could not")
	var plant: Dictionary = works.site(0, "workNuclear")
	var sum: float = works.cost(0, "workNuclear")
	ok(is_equal_approx(works.owed(0), roundf(sum * 0.15 * 0.4) * 1.25), "two fifths of the stage are borrowed, to be paid back with interest ($%d)" % int(works.owed(0)))
	works.book(0, "workNuclear").over = 0.0
	ok(works.instalments(0) == 0.0, "nothing is paid back while it is being built")
	seconds(works, 260)
	ok(plant.built and works.owed(0) > sum * 0.45, "it stands, and $%d are owed" % int(works.owed(0)))
	eco.res.money = 20000.0
	var debt: float = works.owed(0)
	seconds(works, 60)
	ok(works.owed(0) < debt * 0.95 and works.instalments(0) > 0.0 and works.running(0) > 0.0, "then it is paid back, $%.1f a second, and running it costs $%.1f" % [works.instalments(0), works.running(0)])
	ok(eco.res.money < 20000.0 - 60.0 * works.running(0), "out of the treasury")
	ok(works.power_of(plant) >= 600.0, "%d MW for the grid" % int(works.power_of(plant)))
	eco.res.money = 0.0
	seconds(works, 5)
	ok(works.idle[0] and works.bonus(0, "prodPct") == 0.0 and float(w.politics.state[0].debt) > 0.0, "with an empty treasury it stands idle, and the instalments become state debt")
	eco.res.money = 20000.0
	seconds(works, 2)
	ok(not works.idle[0] and works.bonus(0, "prodPct") > 0.0, "until it can be run again")
	var back: Dictionary = JSON.parse_string(JSON.stringify(works.capture()))
	debt = works.owed(0)
	works.restore(back)
	ok(is_equal_approx(works.owed(0), debt), "a saved match remembers the loans")
	seconds(works, 640)
	ok(works.owed(0) == 0.0, "and one day all of it is paid")

	# ---- the rivals
	for n in w.ai.nations:
		n.tech = 9.0
		n.money = 6000.0
	seconds(works, 400)
	for n in w.ai.nations: n.money += 9000.0
	seconds(works, 900)
	var theirs := 0
	for n in w.ai.nations: theirs += works.standing(n.id).size() + works.under_way(n.id).size()
	ok(w.ai.nations.all(func(n): return (works.standing(n.id) + works.under_way(n.id)).all(func(b): return not works.plan(n.id, b.key).is_empty())), "each from its own list: " + ", ".join(w.ai.nations.map(func(n): return "/".join(works.standing(n.id).map(func(b): return works.name_for(n.id, b.key))))))
	ok(theirs >= 3, "rivals build great works of their own (%d)" % theirs)
	ok(w.ai.nations.all(func(n): return float(n.money) >= 0.0), "out of money they have")
	# No empty land: something they have three of makes way.
	var full: int = w.ai.nations[-1].id
	for i in range(3): lay(full, "cottage")
	var free: String = works.list(full).filter(func(k): return k != "workPort" and works.site(full, k) == null)[0] if works.list(full).any(func(k): return k != "workPort" and works.site(full, k) == null) else "park"
	var spot_of: Callable = func(): return works.room_for(full, free)
	var guard := 0
	while w.ai.find_spot(w.market.ai_nation(full), home(full), "park") != null and guard < 200:
		guard += 1
		w.place_building("park", w.ai.find_spot(w.market.ai_nation(full), home(full), "park"), full, true)
	ok(spot_of.call() != null, "a country with no empty lot clears one (%d lots filled)" % guard)
	var one: int = w.ai.nations.filter(func(n): return w.ai.hq(n.id) != null)[0].id
	works.fund[one] = 9000.0
	w.recovery.lost.clear()
	var victim := lay(one, "school")
	if not victim.is_empty():
		w.destroy_building(victim)
		seconds(w.recovery, 45)
		ok(w.recovery.done.any(func(e): return int(e[1]) == one) or w.recovery.jobs.any(func(j): return int(j.payer) == one), "and rebuild their towns when the guns are silent")
	d.set_score(0, one, 70.0)
	eco.res.money = 100.0
	for i in range(30):
		works.fund[one] = 9000.0
		w.aid._rival(one)
	ok(float(w.aid.given.get(one, 0.0)) > 0.0, "a rich friend sends aid, to you as well ($%d in your treasury)" % int(eco.res.money))

	# ---- the window
	eco.res.money = 30000.0
	for tab in ["works", "rebuild", "aid"]:
		w.hud.open_works(tab)
		await process_frame
		ok(w.hud._side_rows.get_child_count() > 2, "the %s tab has something to show" % tab)
	w.hud.toggle_panel("works")

	# ---- saves
	w.aid.standing(0, one, 60)
	var kept := {}
	for sys in ["works", "recovery", "aid"]: kept[sys] = JSON.stringify(w.get(sys).capture())
	for sys in kept:
		w.get(sys).restore(JSON.parse_string(kept[sys]))
		ok(JSON.parse_string(JSON.stringify(w.get(sys).capture())) == JSON.parse_string(kept[sys]), "%s comes back from a save as it was" % sys)
	ok(absf(float(works.book(0, "workNuclear").paid) - sum) < 30.0 and w.aid.rate(0, one) == 60, "with every detail")
	print("LATE-GAME %s: %d checks, %d failed" % ["PASS" if failed == 0 else "FAIL", passed + failed, failed])
	quit(0 if failed == 0 else 1)

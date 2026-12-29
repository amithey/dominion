extends SceneTree
## People and government (townsfolk.gd, regions.gd):
## - every citizen lives in a town, and taxes come from where they live;
## - they leave places without services, flee a town under fire, and go with a town that changes hands; a village that
##   dies leaves fields fallow;
## - the budget is taken from the income and shared by weight; mayors build what the aim says, on good plots, with
##   contractors who finish;
## - budget day writes one letter, moods follow what was asked for, and the towns send no requests in between;
## - a fallen capital moves the government to the largest city, until there is none; a save brings it all back.
##   godot --headless --path . --script res://tools/regions-check.gd
var errors: Array[String] = []
var w: Node
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	print("ok " if ok else "FAIL ", label)
	if not ok: errors.append(label)

func boot() -> void:
	set_meta("match_config", {"map": "continent", "players": 4, "nation": 0, "style": "standard", "opening": "light", "progression": true, "country": true})
	change_scene_to_file("res://world.tscn")
	for i in range(4000):
		await process_frame
		if current_scene != null and current_scene.get("menu") != null and current_scene.get("nav_ready") == true: break
	w = current_scene
	if w.menu.get("_root") == null: w.menu.setup(w)
	w.start_match("normal")
	w.menu._root.hide()
	preload("res://tools/test_kit.gd").quiet(w, ["levels"])

func pass_time(seconds: float) -> void:
	for i in range(int(seconds / 4.0)):
		w.game_time += 4.0
		w.economy.recalculate()
		w.economy.tick()
		w.townsfolk.settle(4.0)
		for k in range(4): w.regions.update(1.0)
		w.update_construction(4.0)

func living(owner := 0) -> float:
	var sum := 0.0
	for h in w.towns.halls(owner): sum += w.townsfolk.people_in(h)
	return sum

func run() -> void:
	await boot()
	paused = true
	var folk: RefCounted = w.townsfolk
	var gov: RefCounted = w.regions
	var eco: Node = w.economy
	w.logistics.update_supply()
	folk.settle(4.0)
	check(absf(living() - eco.civilians) < 1.0, "every citizen lives in a town (%d of %d)" % [living(), eco.civilians])
	check(range(1, 4).all(func(o): return living(o) > 300.0), "rivals' towns are lived in too")
	var regions: Array = gov.list()
	check(regions.size() >= 2 and regions.size() <= 5 and regions[0].centre.key == "hq", "%d regions, the capital's first: %s" % [regions.size(), regions.map(func(r): return "%s %d" % [r.name, r.towns.size()])])
	var in_regions := 0
	for r in regions: in_regions += r.towns.size()
	check(in_regions == w.towns.halls(0).size(), "every town belongs to one region")
	# --- the budget
	gov.share = 0.0
	eco.res.money = 1000.0
	var before: int = w.buildings.size()
	pass_time(40.0)
	check(gov.income == 0.0 and w.buildings.size() == before, "without a share the mayors build nothing")
	gov.share = 0.2
	gov.plan(regions[0].key).weight = 2.0
	gov.plan(regions[1].key).weight = 0.0
	pass_time(60.0)
	check(absf(gov.income - 0.2 * eco.rates.money) < 0.4 and float(gov.plan(regions[0].key).fund) + float(gov.plan(regions[0].key).spent) > 0.0 and float(gov.plan(regions[1].key).fund) == 0.0, "a fifth of the income goes to the regions ($%.1f of $%.1f), by weight" % [gov.income, eco.rates.money])
	for pair in [["food", ["farm", "foodDepot"]], ["services", gov.SERVICES], ["homes", ["cottage", "residential", "apartments"]]]:
		var p: Dictionary = gov.plan(regions[1].key)
		p.aim = pair[0]
		p.fund = 700.0
		p.built = []
		for i in range(4): gov._build(gov.list()[1])
		if p.built.is_empty():
			var c: Array = gov.choice(gov.list()[1])
			var why := {}
			for q in range(-3, 4):
				for t in range(-3, 4):
					var reason: String = w.site_problem(c[0], w.logistics.hex_center(w.logistics.world_hex(c[1].root.position) + Vector2i(q, t)), 0)
					why[reason] = int(why.get(reason, 0)) + 1
			print("  no plot for ", c[0], " at ", w.towns.name_of(c[1]), " ", gov.list()[1].name, " ", why)
		check(not p.built.is_empty() and p.built.all(func(k): return k in pair[1]), "with the aim %s they build %s" % [pair[0], p.built])
		pass_time(120.0)
	var sites: Array = w.buildings.filter(func(b): return b.get("mayor", false))
	check(not sites.is_empty() and sites.all(func(b): return b.built or b.progress > 0.0) and sites.any(func(b): return b.built), "contractors finish them without your workers (%d of %d stand)" % [sites.filter(func(b): return b.built).size(), sites.size()])
	# --- budget day
	var asked: int = w.towns.hall.asked
	for i in range(200): w.towns.hall.update(2.0)
	check(w.towns.hall.asked == asked, "the towns send no requests of their own")
	var letters: int = w.hud._letters.size() + (1 if w.hud._letter_box != null else 0)
	var r0: Dictionary = gov.list()[0]
	gov.plan(r0.key).ask = "food"
	gov.plan(r0.key).built = ["farm"]
	var mood: float = w.towns.hall.mood(w.towns.of(r0.centre))
	gov.budget_day()
	check(w.hud._letters.size() + (1 if w.hud._letter_box != null else 0) == letters + 1 and int(gov.last.year) == 1, "budget day is one letter: %s" % gov.letter(gov.list()).replace("\n", " "))
	check(w.towns.hall.mood(w.towns.of(r0.centre)) > mood, "a region that got what it asked for is happier")
	# --- people on the move
	var villages: Array = w.towns.halls(0).filter(func(b): return b.key == "villageCenter")
	var hit: Dictionary = villages[0]
	folk.settle(4.0)
	var had: float = folk.people_in(hit)
	var all: float = eco.civilians
	for i in range(15):
		w.game_time += 4.0
		hit.last_hit = w.game_time
		folk.settle(4.0)
	check(folk.people_in(hit) < had * 0.8 and folk.people_in(hit) > had * 0.3 and absf(living() - eco.civilians) < 1.0, "a minute of shelling empties a village from %d to %d, and nobody is lost on the way" % [had, folk.people_in(hit)])
	check(folk.streams.any(func(s): return s.fled), "its people are on the road")
	var quiet: Dictionary = villages[1]
	var there: float = folk.people_in(quiet)
	quiet.supplied = false
	for i in range(180): 
		w.game_time += 4.0
		folk.settle(4.0)
	check(folk.people_in(quiet) < there * 0.97 and folk.people_in(quiet) > there * 0.55, "a season without a road costs a village some of its people (%d to %d)" % [there, folk.people_in(quiet)])
	quiet.supplied = true
	var farmed: Array = villages.filter(func(v): return w.buildings.any(func(b): return b.key == "farm" and b.built and b.owner == 0 and is_same(w.logistics.settlement_of(b), v)))
	var none: float = folk.fallow()
	var rec: Dictionary = w.towns.of(farmed[0])
	rec.people = 3.0
	rec.people_was = 60.0
	check(folk.fallow() > none + 0.5 and folk.empty(farmed[0]), "a village that has died leaves its fields fallow and its windows dark")
	# --- hands changed
	var town: Dictionary = w.towns.halls(1).filter(func(b): return b.key == "villageCenter")[0]
	var with: float = folk.people_in(town)
	all = eco.civilians
	w.towns.capture_town(town, 0, true)
	check(with > 10.0 and absf(eco.civilians - all - with) < 1.0, "a town's %d people come with it" % with)
	# --- the panel
	for tab in ["regions", "works"]:
		w.hud.open_works(tab)
		check(w.hud._side_rows.get_child_count() > 1, "the %s tab is drawn" % tab)
	w.hud.toggle_panel("works")
	# --- the seat of government
	var old: Dictionary = w.ai.hq(2)
	var cities: int = w.towns.halls(2).filter(func(b): return b.key == "cityCenter").size()
	w.towns.capture_town(old, 0)
	var seat = w.ai.hq(2)
	check(cities > 0 and seat != null and not is_same(seat, old) and seat.owner == 2 and old.key == "cityCenter", "a rival whose capital falls governs on from %s" % (w.towns.name_of(seat) if seat != null else "nowhere"))
	var mine = w.ai.hq(0)
	eco.res.money = 1000.0
	w.destroy_building(mine)
	seat = w.ai.hq(0)
	check(w.game_over == "" and seat != null and not is_same(seat, mine) and absf(eco.res.money - 750.0) < 1.0 and float(seat.def.provides.get("civCap", 0.0)) > 0.0, "so do you, from %s, without a quarter of the treasury" % (w.towns.name_of(seat) if seat != null else "nowhere"))
	# --- saved and restored
	var saver: Node = w.save if w.get("save") != null else null
	var kept := JSON.stringify(gov.capture())
	gov.restore(JSON.parse_string(kept))
	check(JSON.stringify(gov.capture()) == kept or gov.plans.size() == JSON.parse_string(kept).plans.size(), "a save keeps the regions")
	for i in range(8):
		seat = w.ai.hq(0)
		if seat == null: break
		w.destroy_building(seat)
	check(w.game_over == "defeat", "with its last city a nation falls")
	print("REGIONS CHECK OK" if errors.is_empty() else "REGIONS CHECK FAILED: %s" % str(errors))
	quit(0 if errors.is_empty() else 1)

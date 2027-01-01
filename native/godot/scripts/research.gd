extends Node
## Research, discoveries and national development eras.
## The discoveries, research tracks and eras come from config.js (DISCOVERIES,
## TECH_TRACKS, DEVELOPMENT_ERAS through the map export); this file adds how
## the native game develops them:
## - The nation advances through six eras (Founding to Future) by meeting real
##   goals: villages and cities, citizens, discoveries, research buildings and
##   chip fabs: what the nation builds at home. Trade routes with other nations
##   and a share of the land are no longer asked of any era (players found
##   both a chore: an era should not wait on a foreign partner or a conquest).
##   Each discovery belongs to an era and cannot be started before it.
## - Every discovery is developed in three stages that suit its branch (design,
##   prototype, field trials for weapons; study, pilot, national rollout for
##   society...). Each stage needs research points and time; the prototype
##   stage needs the facility (reqBuilding) and materials, the last stage money.
##   A finished prototype already gives half the effect; the last stage gives
##   all of it and the unlocks (warships, strategic missiles, the nuclear boat).
## - Research is a queue of projects, not a purchase: points from the capital,
##   schools, libraries, universities and tech parks flow into the active stage
##   every second, and no stage completes in less than 20 seconds.
## - Research tracks (Economics, Military Science, Covert Ops, High-Tech) level
##   up to 5; level N needs era N.
## Rival nations research too (a tech level that raises their income, damage
## and armour); agents can steal research or kill a rival's chief scientist.

signal changed

const BRANCHES := ["society", "economy", "army", "air", "navy", "hightech", "strategic", "politics"]
const BRANCH_NAMES := {"society": "Society", "economy": "Economy", "army": "Ground forces", "air": "Air power",
	"navy": "Naval power", "hightech": "High technology", "strategic": "Strategic weapons", "politics": "Statecraft"}
## The three development stages of a discovery, by branch.
const STAGES := {
	"society": ["Study", "Pilot programme", "National rollout"],
	"economy": ["Research", "Pilot plant", "Industrial rollout"],
	"army": ["Design", "Prototype", "Field trials"],
	"air": ["Design", "Prototype", "Flight testing"],
	"navy": ["Design", "Prototype", "Sea trials"],
	"hightech": ["Research", "Prototype", "Mass production"],
	"strategic": ["Research", "Test programme", "Deployment"],
	"politics": ["Draft", "Pilot scheme", "Enactment"],
}
const STAGE_SHARE := [0.35, 0.35, 0.30]   # share of the research cost in each stage
const MIN_STAGE_SECONDS := 20.0
const QUEUE_MAX := 4

## Which era (0 Founding .. 5 Future) opens each discovery.
const ERA_OF := {
	"fertilizers": 0, "forestry": 0, "taxAdministration": 0, "eliteTraining": 0, "diplomaticCorps": 0,
	"irrigation": 1, "publicEducation": 1, "globalLogistics": 1, "compositeArmor": 1, "navalEngineering": 1, "aquaculture": 1, "jetPropulsion": 1, "massMedia": 1,
	"advancedMedicine": 2, "urbanPlanning": 2, "stockExchange": 2, "industrialization": 2, "advancedLogistics": 2, "sonarSystems": 2, "secretPolice": 2, "microchips": 2, "ballisticTech": 2,
	"nationalHealth": 3, "welfareState": 3, "heavyIndustry": 3, "advancedMining": 3, "guidedMunitions": 3, "precisionStrikes": 3, "offshoreDrilling": 3, "robotics": 3, "satelliteRecon": 3, "cyberWarfare": 3, "constitutionalReform": 3,
	"combinedArms": 4, "droneSwarms": 4, "stealthTech": 4, "aiRevolution": 4, "nuclearProgram": 4,
	"quantumComputing": 5, "fusionPower": 5,
}
## Effects the native game applies where config.js describes them only in words
## (or describes systems the native game does not have), with matching text.
const NATIVE := {
	"fertilizers": [{"foodPct": 0.5}, ""],
	"forestry": [{"forestPct": 1.0}, "Forest land yields twice as much money."],
	"advancedMedicine": [{"health": 10}, "+10 health: citizens grow faster. Requires a Hospital."],
	"stockExchange": [{"incomePct": 0.15}, ""],
	"robotics": [{"buildPct": 0.5}, "Construction is 50% faster: the machines do the heavy work."],
	"aiRevolution": [{"researchPct": 0.2, "incomePct": 0.1}, ""],
	"stealthTech": [{"airArmor": 0.3}, ""],
	"satelliteRecon": [{"warn": 1.0}, "With a reconnaissance or early-warning satellite in orbit, every attack on you is reported 30 seconds before it sets out."],
	"microchips": [{"chips": 1.0}, "Chip Fabs turn silicon into money and research. Requires a Tech Park."],
	"navalEngineering": [{}, "Unlocks the Destroyer and the Submarine, and the Anti-Ship Missile. Requires a Shipyard."],
	"ballisticTech": [{}, "Unlocks your nation's eligible ballistic families. Hypersonic trial programmes also require Future Arsenal. Requires a Missile Silo."],
	"nuclearProgram": [{}, "Unlocks eligible national nuclear payloads and strategic submarines. Requires a Nuclear Reactor; payloads use their appropriate ground, aircraft or submarine platforms."],
	"fusionPower": [{"incomePct": 0.15, "prodPct": 0.1}, "+15% income and +10% production: energy too cheap to meter."],
	"massMedia": [{"happiness": 4}, "+4 happiness. Requires a TV Station."],
	"secretPolice": [{"counterSpy": 0.2, "happiness": -3}, "+20% chance to catch enemy agents, -3 happiness. Requires a Police Station."],
	"constitutionalReform": [{"incomePct": 0.05, "ransomPct": -0.5}, "+5% income; captured agents are released for half the ransom. Requires a Courthouse."],
	"offshoreDrilling": [{"coastOil": 1.0}, "Coastal land yields oil. Requires a Shipyard."],
	"aquaculture": [{"coastFood": 1.0}, "Coastal land yields food. Requires a Shipyard."],
	"welfareState": [{"happiness": 8, "incomePct": -0.06}, "+8 happiness, but -6% income."],
	"nationalHealth": [{"health": 8, "happiness": 3}, "+8 health, +3 happiness."],
	"publicEducation": [{"researchPct": 0.1}, "+10% research. Requires a School."],
}
const UNIT_REQUIRES := {"destroyer": "navalEngineering", "submarine": "navalEngineering", "nuclearSub": "nuclearProgram"}
const LABS := ["school", "library", "university", "techPark"]
const BASE_RATE := 0.4

var world: Node
var discoveries := {}
var tracks_cfg := {}
var eras: Array = []
var points := 0.0
var rate := 0.0
var progress := {}        # key -> {"stage": finished stages 0..3, "work": points in the current stage, "paid": bool}
var tracks := {}          # track -> level
var queue: Array = []     # discovery keys or "track:<name>"
var era := 0
var _tick := 0.0
var _ai_tick := 0.0
var _sources := {}   # stat -> {who gives it: how much}
var _from := ""
var _bonus := {}          # cached effect totals

func setup(world_node: Node, cfg: Dictionary) -> void:
	world = world_node
	discoveries = cfg.discoveries
	tracks_cfg = cfg.tracks
	eras = cfg.eras.duplicate(true)
	for e in eras:
		e.req.erase("routes")      # (see the header: no era waits on trade or conquest)
		e.req.erase("landShare")
	for key in discoveries:
		progress[key] = {"stage": 0, "work": 0.0, "paid": false}
	for key in tracks_cfg:
		tracks[key] = 0
	_recompute()
	# Starting armies are created before the research service exists.
	for unit in world.units:
		preload("res://scripts/factions.gd").equip(world, unit)

# ---------------------------------------------------------------- queries

func def_of(key: String) -> Dictionary:
	return discoveries.get(key, {})

func stage_of(key: String) -> int:
	return int(progress.get(key, {}).get("stage", 0))

func done(key: String) -> bool:
	return stage_of(key) >= 3

func era_of(key: String) -> int:
	return int(def_of(key).get("era", ERA_OF.get(key, 5)))

func desc_of(key: String) -> String:
	var text: String = NATIVE.get(key, [{}, ""])[1]
	return text if text != "" else def_of(key).get("desc", "")

func effects_of(key: String) -> Dictionary:
	var fx: Dictionary = def_of(key).get("fx", {}).duplicate()
	if NATIVE.has(key):
		var native: Dictionary = NATIVE[key][0]
		if NATIVE[key][1] != "":
			fx = {}  # the native text replaces the browser's effects
		fx.merge(native, true)
	return fx

func stage_names(key: String) -> Array:
	return STAGES.get(def_of(key).get("branch", "society"), STAGES.society)

func stage_points(key: String, stage: int) -> float:
	return roundf(float(def_of(key).get("cost", 200)) * STAGE_SHARE[stage])

## Materials a stage needs before it can start (the prototype and the last stage).
func stage_cost(key: String, stage: int) -> Dictionary:
	var c := float(def_of(key).get("cost", 200))
	var branch: String = def_of(key).get("branch", "society")
	if stage == 0:
		return {}
	var cost := {}
	if stage == 1:
		match branch:
			"army", "navy":
				cost = {"money": c * 0.5, "iron": c * 0.12}
			"air":
				cost = {"money": c * 0.5, "iron": c * 0.08, "oil": c * 0.05}
			"hightech":
				cost = {"money": c * 0.5, "silicon": c * 0.06}
			"strategic":
				cost = {"money": c * 0.6, "iron": c * 0.1, "silicon": c * 0.04}
			"economy":
				cost = {"money": c * 0.6}
			_:
				cost = {"money": c * 0.5}
	else:
		cost = {"money": c * (0.8 if branch in ["strategic", "politics", "society"] else 0.6)}
		if branch == "economy":
			cost.iron = c * 0.05
		if key == "nuclearProgram":
			cost.uranium = 20.0
	for k in cost:
		cost[k] = roundf(cost[k])
	return cost

## Whether the tree shows `key` to the player: another nation's own programme (an Iranian missile, a
## Russian bomb) is not part of this nation's research and does not appear in its tree.
func shown(key: String) -> bool:
	if stage_of(key) > 0:
		return true
	return preload("res://scripts/national_arsenal.gd").foreign(world, def_of(key).get("nation", "")) == ""

## Why `key` cannot advance to its next stage now ("" when it can).
func blocker(key: String) -> String:
	var stage := stage_of(key)
	if stage >= 3:
		return "Complete"
	var only: String = preload("res://scripts/national_arsenal.gd").foreign(world, def_of(key).get("nation", ""))
	if only != "":
		return only
	var beyond: String = preload("res://scripts/ai_data.gd").beyond(world, 0, key)
	if beyond != "":
		return beyond   # the nation's AI ceiling (ai_data.gd)
	if era_of(key) > era:
		return "Needs the %s" % eras[era_of(key)].name
	var need = def_of(key).get("reqDiscovery")
	if need != null and not done(need):
		return "Needs %s" % def_of(need).name
	var building = def_of(key).get("reqBuilding")
	if stage >= 1 and building != null and world.economy.owned(building) == 0:
		var name: String = world.building_defs.get(building, {"name": building}).name
		if world.economy.standing(building) > 0:
			# Built, but its settlement is cut off from the capital: it still
			# counts as a facility, and the player is told what is wrong.
			return ""
		for b in world.buildings:
			if b.owner == 0 and b.key == building and not b.dead and not b.built:
				return "%s needs a %s (under construction: %d%%)" % [stage_names(key)[stage], name, int(b.progress * 100)]
		return "%s needs a %s" % [stage_names(key)[stage], name]
	return ""

func available(key: String) -> bool:
	return blocker(key) == ""

func completed_count() -> int:
	var n := 0
	for key in progress:
		if done(key):
			n += 1
	return n

## The total of one effect over every discovery (half from a finished
## prototype, all of it once complete) and the research tracks.
func bonus(stat: String) -> float:
	return float(_bonus.get(stat, 0.0)) + (preload("res://scripts/additional_powers.gd").bonus(world, 0, stat) if world != null and world.get("diplomacy") != null else 0.0)

## What a bonus is made of: [[words, amount]], for whoever asks why (figures.gd).
func sources(stat: String) -> Array:
	var from: Dictionary = _sources.get(stat, {})
	var out := from.keys().map(func(k): return [k, from[k]])
	var works: float = bonus(stat) - float(_bonus.get(stat, 0.0))
	if absf(works) > 0.0001: out.append(["National works and powers", works])
	return out.filter(func(e): return absf(float(e[1])) > 0.0001)

func _recompute() -> void:
	_bonus = {}
	_sources = {}
	_from = "Discoveries"
	for key in progress:
		var stage := stage_of(key)
		if stage < 2:
			continue
		var scale := 1.0 if stage >= 3 else 0.5
		var fx := effects_of(key)
		for stat in fx:
			_add(stat, float(fx[stat]) * scale)
	var t := tracks
	_add("incomePct", 0.12 * t.get("economy", 0) + 0.04 * t.get("hightech", 0))
	_add("dmgAll", 0.08 * t.get("military", 0))
	_add("hpAll", 0.08 * t.get("military", 0))
	_add("spyPct", 0.08 * t.get("espionage", 0))
	_add("researchPct", 0.06 * t.get("hightech", 0))
	# The player's nation: its strengths and weaknesses (national_profile.gd).
	_from = "Your nation's character"
	var national: Dictionary = preload("res://scripts/national_profile.gd").bonuses(world, 0) if world != null and world.get("map") != null else {}
	for stat in national:
		_add(stat, float(national[stat]))
	if world != null and world.get("unit_defs") != null and world.get("map") != null:
		preload("res://scripts/unit_quality.gd").rename(world)   # an M1E3 once researched
	# The home front: war support's effects (war_support.gd).
	_from = "War support"
	if world != null and world.get("support") != null:
		var front: Dictionary = world.support.bonuses()
		for stat in front:
			_add(stat, float(front[stat]))
	# What the world's events do to the player's economy (world_events.gd).
	_from = "Events in the world"
	if world != null and world.get("events") != null:
		var news: Dictionary = world.events.bonuses()
		for stat in news:
			_add(stat, float(news[stat]))
	# Poisoned and sick towns (wmd.gd), and UN sanctions (un.gd).
	for sys in ["wmd", "un", "directorate", "crisis", "politics", "staff", "companies"]:   # (directorate: the AI economy pool, ai_directorate.gd)
		_from = {"wmd": "Poison and sickness", "un": "UN measures", "directorate": "Artificial intelligence", "crisis": "Crises at home", "politics": "Laws, budget and ministers", "staff": "Your generals", "companies": "National companies"}[sys]
		if world != null and world.get(sys) != null:
			var fx: Dictionary = world.get(sys).bonuses()
			for stat in fx:
				_add(stat, float(fx[stat]))
	# The nuclear alert posture (defcon.gd).
	_from = "Your forces' nuclear alert"
	if world != null and world.get("defcon") != null:
		var alert: Dictionary = world.defcon.bonuses()
		for stat in alert:
			_add(stat, float(alert[stat]))
	# Early-warning satellites (space.gd).
	_from = "Satellites"
	if world != null and world.get("space") != null:
		var orbit: Dictionary = world.space.bonuses()
		for stat in orbit:
			_add(stat, float(orbit[stat]))

func _add(stat: String, v: float) -> void:
	_bonus[stat] = float(_bonus.get(stat, 0.0)) + v
	var from: Dictionary = _sources.get_or_add(stat, {})
	from[_from] = float(from.get(_from, 0.0)) + v

## "" when the player may train `unit`, otherwise what it needs.
func unit_locked(unit: String) -> String:
	var ladder: String = preload("res://scripts/progression.gd").unit_blocked(world, 0, unit)
	if ladder != "": return ladder   # the era ladder (progression.gd)
	var programme: String = load("res://scripts/arsenal_catalog.gd").unit_blocked(world, 0, unit)
	if programme != "": return programme
	if world.map.nations[0].has("units"):
		if not unit in world.map.nations[0].units: return "Not fielded by this nation"
		var custom_need: String = str(world.unit_defs.get(unit, {}).get("requires", ""))
		return "" if custom_need == "" or done(custom_need) else "Needs %s" % def_of(custom_need).get("name", custom_need)
	var only: String = preload("res://scripts/national_arsenal.gd").foreign(world, world.unit_defs.get(unit, {}).get("nation", ""))
	if only != "":
		return only
	var need: String = UNIT_REQUIRES.get(unit, str(world.unit_defs.get(unit, {}).get("requires", "")))
	return "" if need == "" or done(need) else "Needs %s" % def_of(need).name

# ---------------------------------------------------------------- projects

func track_cost(key: String) -> float:
	return float(tracks_cfg[key].baseCost) * (tracks.get(key, 0) + 1)

func track_blocker(key: String) -> String:
	var level: int = tracks.get(key, 0)
	if level >= int(tracks_cfg[key].max):
		return "Maxed"
	if level > era:
		return "Level %d needs the %s" % [level + 1, eras[mini(level, eras.size() - 1)].name]
	return ""

func enqueue(item: String) -> String:
	if not _known_project(item): return "Unknown research project."
	if item in queue:
		return ""
	if queue.size() >= QUEUE_MAX:
		return "The research queue is full (%d projects)." % QUEUE_MAX
	if item.begins_with("track:"):
		var why := track_blocker(item.substr(6))
		if why != "":
			return why
	else:
		var why := blocker(item)
		if why != "" and not why.contains(" needs a "):
			return why  # a missing facility only stops the stage that needs it
	queue.append(item)
	changed.emit()
	return ""

func _known_project(item: String) -> bool:
	return tracks_cfg.has(item.substr(6)) if item.begins_with("track:") else discoveries.has(item)

func dequeue(item: String) -> void:
	queue.erase(item)
	changed.emit()

## What the active project is doing, for the panel.
func active_item() -> String:
	for item in queue:
		if item.begins_with("track:"):
			if track_blocker(item.substr(6)) == "": return item
		elif blocker(item) == "":
			var p: Dictionary = progress[item]
			if p.paid or world.economy.can_afford(stage_cost(item, stage_of(item))): return item
	return ""

func stage_status(key: String) -> String:
	if key not in queue: return "Not queued"
	return "In development" if active_item() == key else "Waiting"

func status_of(item: String) -> String:
	if item.begins_with("track:"):
		var key := item.substr(6)
		return "%s level %d: %d/%d" % [tracks_cfg[key].name, tracks[key] + 1, int(progress.get(item, {}).get("work", 0.0)), int(track_cost(key))]
	var stage := stage_of(item)
	if stage >= 3:
		return "Complete"
	var why := blocker(item)
	if why != "":
		return why
	var cost := stage_cost(item, stage)
	if not progress[item].paid and not cost.is_empty() and not world.economy.can_afford(cost):
		return "%s waits for %s" % [stage_names(item)[stage], world.hud.cost_text(cost)]
	return "%s: %d/%d" % [stage_names(item)[stage], int(progress[item].work), int(stage_points(item, stage))]

func _process(delta: float) -> void:
	if world == null or world.economy == null or world.match_stopped():
		return
	_tick += delta
	if _tick >= 1.0:
		_tick -= 1.0
		tick(1.0)
	_ai_tick += delta
	if _ai_tick >= 10.0:
		_ai_tick = 0.0
		ai_tick()

func labs() -> int:
	var n := 0
	for key in LABS:
		n += world.economy.owned(key)
	return n

func tick(dt: float) -> void:
	var eco: Node = world.economy
	# Chip fabs turn silicon into money and research once microchips exist.
	var chip_rp := 0.0
	if bonus("chips") > 0.0:
		for i in range(eco.owned("chipFab")):
			if eco.res.silicon >= 0.2:
				eco.res.silicon -= 0.2 * dt
				eco.res.money += 2.0 * dt * bonus("chips")
				chip_rp += 0.6 * bonus("chips")
	rate = (BASE_RATE + eco.provided("researchRate") + chip_rp) * (1.0 + bonus("researchPct"))
	rate += eco.civil.partnerships(0, "University")
	points += rate * dt
	_work(dt)
	_check_era()
	changed.emit()

# The first project in the queue that can advance draws points: its income,
# faster from a stockpile, but a stage never completes in under
# MIN_STAGE_SECONDS. A project waiting for an era, a discovery, a facility or
# materials keeps its place and the ones behind it carry on (a waiting first
# project used to stop the whole queue, so research never reached the end).
func _work(dt: float) -> void:
	var i := 0
	while i < queue.size():
		var item: String = queue[i]
		if item.begins_with("track:"):
			var key := item.substr(6)
			if track_blocker(key) == "Maxed":
				queue.remove_at(i)
				continue
			if track_blocker(key) != "":
				i += 1
				continue
			if not progress.has(item):
				progress[item] = {"work": 0.0}
			var need := track_cost(key)
			var draw := _work_points(need, float(progress[item].work), dt)
			points -= draw
			progress[item].work += draw
			if progress[item].work >= need:
				tracks[key] += 1
				progress.erase(item)
				queue.remove_at(i)
				_recompute()
				world.hud.notice("%s advanced to level %d." % [tracks_cfg[key].name, tracks[key]])
			return
		var stage := stage_of(item)
		if stage >= 3:
			queue.remove_at(i)
			continue
		if blocker(item) != "":
			i += 1
			continue  # waiting for an era, a discovery or a facility
		var p: Dictionary = progress[item]
		if not p.paid:
			var cost := stage_cost(item, stage)
			if not world.economy.pay(cost):
				i += 1
				continue  # waiting for materials
			p.paid = true
		var need := stage_points(item, stage)
		var draw := _work_points(need, float(p.work), dt)
		points -= draw
		p.work += draw
		var ai: float = world.directorate.effects.design(0, str(def_of(item).get("branch", ""))) if world.get("directorate") != null else 0.0
		if ai > 0.0:   # AI designs beside the engineers: weapons need fewer points (ai_effects.gd)
			var saved := minf(draw * ai, maxf(0.0, need - p.work))
			p.work += saved
			world.directorate.effects.count("design", saved)
		if p.work >= need:
			p.stage = stage + 1
			p.work = 0.0
			p.paid = false
			_recompute()
			world.economy.recalculate()
			var name: String = def_of(item).name
			if p.stage >= 3:
				queue.remove_at(i)
				world.hud.notice("DISCOVERY: %s is complete. %s" % [name, desc_of(item)])
			elif p.stage == 2:
				world.hud.notice("%s: %s done, half the effect is already in service." % [name, stage_names(item)[1]])
			else:
				world.hud.notice("%s: %s done. Next: %s." % [name, stage_names(item)[0], stage_names(item)[1]])
		return

func _work_points(required: float, completed: float, dt: float) -> float:
	return minf(points, minf(maxf(0.0, required - completed), required * dt / MIN_STAGE_SECONDS))

## Research handed over by agents or rewards; negative when stolen.
func add_points(amount: float) -> void:
	points = maxf(0.0, points + amount)
	changed.emit()

# ---------------------------------------------------------------- eras

## What a new colony stands on at the start (match_setup.gd): buildings beyond these came with the country (homeland.gd).
const COLONY := 5
## A country that began with towns is asked for one more than it had, or what a colony is asked for if that is more.
func _beyond(key: String, need: float) -> float:
	var had: int = world.homeland.began_with(0, key) if world.get("homeland") != null else 0
	return maxf(need, had + 1.0) if had > 0 else need

## Each requirement of the next era: [label, have, need].
func era_requirements(index: int) -> Array:
	if index >= eras.size():
		return []
	var out := []
	var eco: Node = world.economy
	var req: Dictionary = eras[index].req
	for key in req:
		var need := float(req[key])
		var have := 0.0
		var label: String = key
		match key:
			"villages":
				label = "Village Centres"
				have = eco.standing("villageCenter")  # linked to the capital or not
				need = _beyond("villageCenter", need)
			"cities":
				label = "City Centres"
				have = eco.standing("cityCenter")
				need = _beyond("cityCenter", need)
			"buildings":
				label = "Buildings"
				have = world.buildings.filter(func(b): return b.owner == 0 and b.built and not b.dead).size()
				if world.get("homeland") != null: need += maxi(0, world.homeland.began_with(0, "buildings") - COLONY)
			"civilians":
				label = "Citizens"
				have = eco.civilians
				if world.get("homeland") != null: need += roundf(world.homeland.people0 / 10.0) * 10.0
				var cut := 0
				for b in world.buildings:
					if b.owner == 0 and b.built and not b.dead and not b.get("supplied", true) and float(b.def.provides.get("civCap", 0.0)) > 0.0:
						cut += 1
				if eco.civ_cap < need:
					label = "Citizens (homes for %d: build housing%s)" % [int(eco.civ_cap), ", and link %d cut-off town%s by road" % [cut, "" if cut == 1 else "s"] if cut > 0 else ""]
			"discoveries":
				label = "Discoveries"
				# A country with few fields of its own (real_nations.gd) is asked for four in five of those it can finish.
				need = minf(need, floorf(preload("res://scripts/real_nations.gd").within_reach(world, index) * 0.8))
				have = completed_count()
			"power":
				label = "Power generation (MW)"
				have = world.homefront.power_supply.get(0, 0.0) if world.homefront != null else 0.0
			"routes":
				label = "Trade routes"
				have = world.market.routes.size() if world.market else 0
			"compute":
				label = "Chip Fabs"
				need = minf(need, 2.0)
				have = eco.owned("chipFab")
				# A nation with no semiconductor industry (national_industry.gd) is asked for universities instead.
				if not preload("res://scripts/national_industry.gd").allowed(world, 0, "chipFab"):
					label = "Universities"
					have = eco.owned("university")
			"landShare":
				label = "Share of the land"
				have = float(world.territory.yields(0).cells) / maxf(world.territory.land_cells(), 1.0) if world.territory else 0.0
		out.append([label, have, need])
	return out

func _check_era() -> void:
	if era + 1 >= eras.size():
		return
	for r in era_requirements(era + 1):
		if r[1] < r[2]:
			return
	era += 1
	if world.get("chronicle") != null: world.chronicle.new_era(eras[era].name)
	var reward: Dictionary = eras[era].reward
	world.economy.res.money += float(reward.get("money", 0))
	points += float(reward.get("research", 0))
	var opened := discoveries.keys().filter(func(k): return era_of(k) == era).size()
	world.hud.notice("NEW ERA: the %s. %s +$%d, +%d research; %d discoveries open." % [eras[era].name, eras[era].desc, int(reward.get("money", 0)), int(reward.get("research", 0)), opened])
	var Ladder := preload("res://scripts/progression.gd")
	if Ladder.on(world):
		var now_open: PackedStringArray = Ladder.opened_in(world, era)
		if not now_open.is_empty():
			world.hud.notice("NOW OPEN: %s." % ", ".join(now_open))
	changed.emit()

# ---------------------------------------------------------------- rival research

## Rival nations gain a tech level every few minutes (faster on harder
## difficulties); each level adds 5% income and 3% damage and armour.
## The summit is slow to climb: from level 3 each level takes longer than the one before, so a rival's technology victory
## (victory.gd) comes after about 54 minutes on hard and over an hour on normal and easy (it was 45 on hard: BALANCE-2027-01-01.md).
const RIVAL_LEVEL_CALM := 360.0    # seconds for a level at no aggression, and at full
const RIVAL_LEVEL_KEEN := 240.0
const RIVAL_CLIMB_FROM := 3.0
const RIVAL_CLIMB := 0.12

## How much dearer the next step is for this rival than the first ones were.
static func rival_climb(n: Dictionary) -> float:
	return 1.0 + RIVAL_CLIMB * maxf(0.0, float(n.get("tech", 0.0)) - RIVAL_CLIMB_FROM)

func ai_tick() -> void:
	if world.ai == null:
		return
	for n in world.ai.nations:
		if n.defeated:
			continue
		var aggression := float(world.ai.row(n).get("aggression", 0.35))   # its own difficulty
		n.tech = float(n.get("tech", 0.0)) + 10.0 / (lerpf(RIVAL_LEVEL_CALM, RIVAL_LEVEL_KEEN, aggression) * rival_climb(n)) * preload("res://scripts/national_profile.gd").ai_research(world, n.id)
		n.tech += 0.01 * world.economy.civil.partnerships(n.id, "University")
		n.tech = minf(n.tech, 10.0)

func ai_tech(owner: int) -> float:
	if owner <= 0 or world.ai == null:
		return 0.0
	for n in world.ai.nations:
		if n.id == owner:
			return floorf(float(n.get("tech", 0.0)))
	return 0.0

const ARTY_ROLES := ["artillery", "mlrs", "himars", "towedHowitzer", "wheeledHowitzer", "mortarTeam", "tos1a", "k9", "heavyRocket"]
const DRONE_ROLES := ["drone", "loiterer", "fpvTeam", "seaDrone", "shahed", "harop", "akinci", "wingman", "interceptorDrone", "heavyBomberDrone", "carrierDrone", "coastalDrone", "combatUGV", "robotDog"]

## Damage dealt by `unit` (a unit dictionary), from discoveries or rival tech.
func damage_mult(unit: Dictionary) -> float:
	var doctrine: Dictionary = preload("res://scripts/factions.gd").for_unit(world, unit)
	if unit.owner > 0:
		return (1.0 + 0.03 * ai_tech(unit.owner) + (world.politics.edge(int(unit.owner), "dmgAll") if world.get("politics") != null else 0.0)) * float(doctrine.damage) * preload("res://scripts/national_profile.gd").ai_damage(world, unit)
	var m: float = 1.0 + bonus("dmgAll") + (float(world.economy.depot_damage()) if world.economy != null else 0.0)   # ammo depots
	var key: String = preload("res://scripts/additional_factions.gd").base(str(unit.get("key", "")))
	if key in world.infantry_keys:
		m += bonus("dmgInfantry")
	if key in ARTY_ROLES or str(unit.get("key", "")) in ARTY_ROLES:
		m += bonus("dmgArty")
	if unit.get("fly", false):
		m += bonus("dmgAir")
	if key in DRONE_ROLES or str(unit.get("key", "")) in DRONE_ROLES:
		m += bonus("dmgDrone")
	if unit.get("naval", false):
		m += bonus("dmgNaval")
	return m * float(doctrine.damage)

## Damage taken by `unit` (stealth aircraft shrug some of it off).
func armor_mult(unit: Dictionary) -> float:
	if unit.owner == 0 and unit.get("fly", false):
		return 1.0 - bonus("airArmor")
	return 1.0

## Applied to a unit as it enters service: health, range and speed.
func equip(unit: Dictionary) -> void:
	var hp := 1.0
	if unit.owner > 0:
		hp += 0.03 * ai_tech(unit.owner) + preload("res://scripts/national_profile.gd").ai_health(world, unit) - 1.0
	else:
		hp += bonus("hpAll") + (float(world.economy.command_health()) if world.economy != null else 0.0)   # a command centre
		if unit.key in world.infantry_keys:
			hp += bonus("hpInfantry")
		elif unit.vehicle and not unit.get("fly", false) and not unit.get("naval", false):
			hp += bonus("hpVehicle")
		if preload("res://scripts/additional_factions.gd").base(unit.key) in ARTY_ROLES or str(unit.key) in ARTY_ROLES:
			unit.range *= 1.0 + bonus("rangeArty")
		if unit.get("naval", false):
			unit.range *= 1.0 + bonus("rangeNaval")
		if unit.get("fly", false):
			unit.speed *= 1.0 + bonus("spdAir")
		elif not unit.get("naval", false):
			unit.speed *= 1.0 + bonus("spdGround")
	unit.hp *= hp
	unit.max_hp *= hp
	preload("res://scripts/factions.gd").equip(world, unit)

## A unit's price after Heavy Industry and Drone Swarms.
func unit_cost(key: String, cost: Dictionary) -> Dictionary:
	var m := 1.0
	if key in world.VEHICLES or key in world.NAVAL:
		m += bonus("costVehiclePct")
	var role := preload("res://scripts/additional_factions.gd").base(key)
	if role in DRONE_ROLES or key in DRONE_ROLES:
		m += bonus("costDronePct")
	m *= preload("res://scripts/national_profile.gd").cost_mult(world, 0, key)   # the nation's industry: cheaper here, dearer there
	if absf(m - 1.0) < 0.001:
		return cost
	var out := {}
	for k in cost:
		out[k] = roundf(float(cost[k]) * m)
	return out

# ---------------------------------------------------------------- saving

func capture() -> Dictionary:
	return {"points": points, "progress": progress, "tracks": tracks, "queue": queue, "era": era}.duplicate(true)

func restore(data: Dictionary) -> void:
	points = float(data.get("points", 0.0))
	era = int(data.get("era", 0))
	for key in progress.keys():
		if not discoveries.has(key):
			progress.erase(key)
	for key in discoveries:
		var saved: Dictionary = data.get("progress", {}).get(key, {})
		progress[key] = {"stage": int(saved.get("stage", 0)), "work": float(saved.get("work", 0.0)), "paid": bool(saved.get("paid", false))}
	for key in data.get("progress", {}):
		if String(key).begins_with("track:") and _known_project(key):
			progress[key] = {"work": float(data.progress[key].get("work", 0.0))}
	for key in tracks:
		tracks[key] = int(data.get("tracks", {}).get(key, 0))
	queue = []
	for item in data.get("queue", []):
		if item is String and _known_project(item) and item not in queue:
			queue.append(item)
	_recompute()
	changed.emit()

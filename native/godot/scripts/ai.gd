extends Node
## AI nations, ported from aiUpdate() in js/ai.js. The difficulty table,
## opening build order and training pool come from the map export.
## Each AI has an abstracted income, builds its opening order and then
## adaptively, self-builds (no workers), trains from the pool its buildings
## allow, rushes every unit home when its capital is threatened, and launches
## attack waves at the nearest player asset once it is at war.
## War and peace come from disputes.gd: a rival goes to war only over a quarrel
## that has a cause and has come to a head, and at once if it is attacked.
## Attack waves go at the nearest building of any nation it is at war with.

const ForceCatalog := preload("res://scripts/force_catalog.gd")
const ArsenalCatalog := preload("res://scripts/arsenal_catalog.gd")
const Command := preload("res://scripts/ai_command.gd")          # its wars on land
const Doctrine := preload("res://scripts/national_doctrine.gd")    # its policies, foreign and at home
const Statecraft := preload("res://scripts/ai_statecraft.gd")    # its influence, its word, its occupied towns
var world: Node
var _hq_cache := {}
var cfg: Dictionary      # the match's difficulty row
var levels: Dictionary   # every difficulty row: each rival plays its own (n.level)
var build_order: Array
var train_pool: Array
var nations: Array[Dictionary] = []

# Which building each unit needs (ai.js).
const TRAINED_AT := {"soldier": "barracks", "rocketSoldier": "barracks", "commando": "barracks", "sniper": "barracks",
	"tank": "tankFactory", "apc": "tankFactory", "artillery": "tankFactory", "mlrs": "tankFactory", "aaVehicle": "tankFactory", "samLauncher": "tankFactory",
	"helicopter": "helipad", "gunship": "helipad", "jet": "airfield", "stealthFighter": "airfield", "bomber": "airfield", "raider": "airfield", "drone": "airfield",
	"gunboat": "shipyard", "destroyer": "shipyard", "corvette": "shipyard", "submarine": "shipyard", "nuclearSub": "shipyard", "seaDrone": "shipyard", "railgunShip": "shipyard",
	"fpvTeam": "barracks", "atgmTeam": "barracks", "manpads": "barracks", "medic": "barracks", "himars": "tankFactory",
	"ewVehicle": "tankFactory", "laserAD": "tankFactory", "abmLauncher": "tankFactory", "loiterer": "airfield", "shahed": "airfield", "raptor": "airfield", "df17": "tankFactory",
	"shahedLauncher": "tankFactory", "irisT": "tankFactory", "hpmVehicle": "tankFactory", "orca": "shipyard", "sixthGen": "airfield", "wingman": "airfield",
	"tos1a": "tankFactory", "brahmos": "tankFactory", "aegisCruiser": "shipyard", "akinci": "airfield", "harop": "airfield"}
## Modern units rival armies field alongside the export's training pool.
const MODERN_POOL := ["fpvTeam", "atgmTeam", "manpads", "medic", "mlrs", "aaVehicle", "himars", "ewVehicle", "laserAD", "abmLauncher", "gunship", "stealthFighter", "bomber", "raider", "submarine", "nuclearSub", "seaDrone", "railgunShip", "loiterer", "shahed", "raptor", "df17", "shahedLauncher", "irisT", "hpmVehicle", "orca", "sixthGen", "tos1a", "brahmos", "aegisCruiser", "akinci", "harop"]
const HOARD := 4000.0        # dollars beyond which a full treasury earns a rival little: with its army complete it saved up an
const HOARD_EARNS := 0.35    # economic victory by itself, 40,000 dollars in half an hour
const GROWN := 90      # a nation of so many buildings builds on ever more slowly: before, it reached 200 to 270 in forty minutes
const SLOWER := 0.7    # seconds more between two buildings for each one beyond
## Missiles a rival at war fires at the player, by its technology level.
const STRIKE_TYPES := [[2.0, ["tactical", "cruise"]], [4.0, ["tactical", "cruise", "ballistic", "bunkerMissile", "antiRadar"]], [6.0, ["cruise", "ballistic", "hypersonic", "bunkerMissile", "antiRadar", "thermobaricMissile"]]]
const STRIKE_TARGETS := ["hq", "cityCenter", "villageCenter", "airfield", "tankFactory", "barracks", "missileSilo", "powerPlant", "port", "samSite"]

func setup(world_node: Node, ai: Dictionary, difficulty: String, speed := 1.0) -> void:
	world = world_node
	_hq_cache.clear()
	cfg = ai.difficulty.get(difficulty, ai.difficulty.easy)
	levels = ai.difficulty
	build_order = ai.buildOrder
	# Only units the native world can draw yet (no aircraft).
	train_pool = ai.trainPool.filter(func(k): return TRAINED_AT.has(k))
	for key in TRAINED_AT.keys() + MODERN_POOL + preload("res://scripts/additional_factions.gd").BASE.keys() + ForceCatalog.ROLES.keys():
		if key != "wingman" and not key in train_pool and world.unit_defs.has(key):
			train_pool.append(key)
	for id in range(1, world.map.nations.size()):
		# Each rival's own difficulty, as chosen in the New Game picker.
		var level: String = world.MatchSetup.level_of(world.match_config, id, difficulty if ai.difficulty.has(difficulty) else "easy")
		nations.append({
			"id": id, "name": world.map.nations[id].name, "money": 400.0, "build_idx": 0, "level": level,
			"next_build": (14.0 + randf() * 14.0) / speed, "next_train": (22.0 + randf() * 12.0) / speed,
			"next_attack": float(ai.difficulty[level].firstAttack) * (0.9 + randf() * 0.4) / speed,
			"next_defend": 5.0, "at_war": false, "defeated": false, "speed": speed,
		})

## Rival `n`'s difficulty row: income, build and training pace, army size,
## first attack, squad size, aggression.
func row(n: Dictionary) -> Dictionary:
	return levels.get(str(n.get("level", "")), cfg)

## The largest land army of `n`: that of its difficulty, and more as its industry grows past the third level of technology, as yours
## does. On easy it stays as it is (BALANCE-2027-01-01.md).
const ARMY_GROWS := {"normal": 0.06, "hard": 0.12}
func most_army(n: Dictionary) -> int:
	return int(float(row(n).maxArmy) * (1.0 + float(ARMY_GROWS.get(str(n.get("level", "")), 0.0)) * maxf(0.0, floorf(float(n.get("tech", 0.0))) - 3.0)))

func row_of(id: int) -> Dictionary:
	for n in nations:
		if n.id == id:
			return row(n)
	return cfg

## Its difficulty by name.
func level_name(id: int) -> String:
	for n in nations:
		if n.id == id: return str(n.get("level", ""))
	return ""

func aggression_of(id: int) -> float:
	return float(row_of(id).get("aggression", 0.35))

func hq(id: int):
	var cached = _hq_cache.get(id)
	if cached != null and not cached.dead and cached.owner == id and cached.key == "hq" and is_instance_valid(cached.get("root")) and not cached.root.is_queued_for_deletion():
		return cached
	for b in world.buildings:
		if b.owner == id and b.key == "hq" and not b.dead:
			_hq_cache[id] = b
			return b
	_hq_cache.erase(id)
	return null

func at_war(id: int) -> bool:
	return world.diplomacy.at_war(0, id)

## The player struck this nation (or it chose war).
func declare_war(id: int, provoked: bool) -> void:
	for n in nations:
		if n.id == id and not at_war(id) and not n.defeated:
			if provoked:
				world.diplomacy.declare_war(0, id, "You attacked %s: you are at war!" % n.name)
			else:
				world.diplomacy.declare_war(id, 0)
			n.next_attack = minf(n.next_attack, float(row(n).firstAttack) * 0.35 / n.speed)

func _physics_process(delta: float) -> void:
	if world == null or world.economy == null:
		return
	# A nation without its capital has fallen, even when that fall ended the
	# match (the victory screen and the world after it must know).
	for n in nations:
		if not n.defeated and hq(n.id) == null:
			n.defeated = true
	if world.match_stopped(): return
	var clock: int = world.clock()
	# One ordered pass instead of scanning every city for each government.
	# This index lasts one step only. A new site must advance immediately.
	var sites := {}
	if nations.size()>1:
		for b in world.buildings:
			if b.owner==0 or b.dead or (b.built and b.hp>=b.max_hp):
				continue
			if not sites.has(b.owner):
				sites[b.owner] = []
			sites[b.owner].append(b)
	for n in nations:
		if n.defeated:
			continue
		var home = hq(n.id)
		if home == null:
			n.defeated = true
			continue
		think(n, home, delta, sites.get(n.id,[]) if nations.size()>1 else world.buildings)
	world.spent("ai", clock)

func think(n: Dictionary, home: Dictionary, delta: float, sites = null) -> void:
	var initial_count: int = world.buildings.size()
	if world.MatchSetup.passive(world.match_config):
		n.next_attack = maxf(n.next_attack,99999.0)
	var s: float = n.speed
	n.payload_think = float(n.get("payload_think", 0.0)) - delta
	if n.payload_think <= 0.0 and world.missiles != null and not world.diplomacy.enemies_of(n.id).is_empty() and not world.MatchSetup.passive(world.match_config):
		n.payload_think = 14.0
		var tech: float = n.get("tech", 0.0)
		if tech >= 2.0:
			world.missiles.deploy_rival_payload(n.id, "tactical")
			world.missiles.queue_rival_payload(n.id, "tactical")
		if tech >= 4.0:
			var nuclear := "tacticalNuke" if preload("res://scripts/national_arsenal.gd").identity(world, n.id) == "russia" else "nuke"
			world.missiles.deploy_rival_payload(n.id, nuclear)
			world.missiles.queue_rival_payload(n.id, nuclear)
	var spies: Node = world.espionage
	n.money += float(row(n).income) * earns(n) * delta * s * preload("res://scripts/additional_powers.gd").civic_income(world, n, delta) * (spies.income_mult(n.id) if spies else 1.0) * preload("res://scripts/faction_powers.gd").income_mult(world, n.id) * preload("res://scripts/national_profile.gd").ai_income(world, n.id) * (1.0 + 0.05 * floorf(float(n.get("tech", 0.0)))) * (world.support.ai_income_mult(n.id) if world.get("support") != null else 1.0) * (world.events.ai_income_mult(n.id) if world.get("events") != null else 1.0) * (world.wmd.ai_income_mult(n.id) if world.get("wmd") != null else 1.0) * (world.directorate.ai_income_mult(n.id) if world.get("directorate") != null and world.directorate != null else 1.0) * (world.crisis.ai_income_mult(n.id) if world.get("crisis") != null and world.crisis != null else 1.0) * (world.power_grid.income_mult(n.id) if world.get("power_grid") != null else 1.0)   # the home front; world events; sick towns; its AI economy; its crises
	var cyber: bool = spies != null and spies.production_down(n.id) or preload("res://scripts/faction_powers.gd").production_blocked(world, n.id)
	n.age = float(n.get("age", 0.0)) + delta   # (its own clock, for the buildings set aside)
	n.next_build -= delta * (1.0 + preload("res://scripts/additional_powers.gd").bonus(world, n.id, "buildPct") + (world.politics.edge(n.id, "buildPct") if world.get("politics") != null else 0.0))
	n.next_train -= delta * (1.0 + (world.politics.edge(n.id, "trainPct") if world.get("politics") != null else 0.0)) * preload("res://scripts/faction_powers.gd").production_mult(world, n.id) * (world.un.production_mult(n.id) if world.get("un") != null and world.un != null else 1.0) * maxf(0.1, 1.0 + float(preload("res://scripts/additional_factions.gd").profile(world, n.id).get("bonus", {}).get("prodPct", 0.0)) + preload("res://scripts/additional_powers.gd").bonus(world, n.id, "prodPct") + (world.staff.value(n.id, "trainPct") if world.get("staff") != null else 0.0))
	n.next_attack -= delta
	if world.get("disputes") != null: n.money += float(row(n).income) * world.disputes.income_bonus(n.id) * earns(n) * delta * s   # what it built in years of peace
	n.next_defend -= delta

	var t_part: int = world.clock()
	# Construction: fixed opening, then whatever the economy lacks.
	if n.next_build <= 0.0 and not cyber:
		var key := str(n.get("planned_building", ""))
		if key.is_empty():
			key = build_order[n.build_idx] if n.build_idx < build_order.size() else pick_building(n)
		n.erase("planned_building")
		if not preload("res://scripts/national_variants.gd").builds(world, n.id, key):
			key = ""   # (no reactor for Afghanistan): the next in the order
			if n.build_idx < build_order.size(): n.build_idx += 1
		elif preload("res://scripts/progression.gd").building_blocked(world, n.id, key) != "":
			key = pick_building(n)   # not open yet in its era: something that is, and the opening waits
		var def: Dictionary = world.building_defs.get(key, {})
		var built_or_skipped := false
		if not def.is_empty():
			var cost := weighted_cost(preload("res://scripts/additional_factions.gd").building_cost(world, n.id, key, def.get("base_cost", def.cost)))
			if n.money >= cost:
				var t_spot: int = world.clock()
				var spot = find_spot(n, home, key)
				world.spent("    ai spot", t_spot)
				t_spot = world.clock()
				if spot != null:
					n.money -= cost
					var site: Dictionary = world.place_building(key, spot, n.id, false)
					site.ai_build = true
					world.close_navigation(site.root.position, world.DISTRICT_NAV_SIZE if world.is_district(key) else site.footprint)
					world.streets_changed()
					world.spent("    ai place", t_spot)
					if n.build_idx < build_order.size() and key == build_order[n.build_idx]:
						n.build_idx += 1
					built_or_skipped = true
				elif n.build_idx < build_order.size() and key == build_order[n.build_idx]:
					n.build_idx += 1  # no room for this one: move on
					built_or_skipped = true
				else:
					# No room for it now: set it aside for 90 s, so one building
					# that fits nowhere does not stop all the others.
					if not n.has("no_room"): n.no_room = {}
					n.no_room[key] = float(n.get("age", 0.0)) + 90.0
					n.next_build = 1.0 / s
			else:
				n.planned_building = key
				n.next_build = 4.0 / s
		else:
			built_or_skipped = true
		if built_or_skipped:
			var total: int = world.buildings.filter(func(b): return b.owner == n.id and not b.dead and not b.get("inherited", false)).size()   # (what it began with is no reason to hurry or to slow down)
			n.next_build = maxf(6.0, float(row(n).buildEvery) * randf_range(0.68, 1.03) - total * 0.3 + maxi(0, total - GROWN) * SLOWER) / s

	# Land: a nation with money to spare buys some at its town halls (as the player does).
	if n.money > 3500.0 and world.territory != null and randf() < delta * s * 0.02:
		world.territory.ai_purchase(n.id)

	# Direct callers and construction ticks use the current list, including new sites.
	if sites == null or initial_count != world.buildings.size():
		sites = world.buildings
	for b in sites:
		if b.owner != n.id or b.dead:
			continue
		if b.built and b.hp < b.max_hp:
			b.repairing = true
		if not b.built and b.get("ai_build", false) and not cyber:
			b.progress = minf(1.0, b.progress + delta * s * preload("res://scripts/additional_factions.gd").construction_mult(world, n.id) * (1.0 + preload("res://scripts/additional_powers.gd").bonus(world, n.id, "buildPct")) / maxf(float(b.def.buildTime), 8.0))
			if b.progress >= 1.0:
				world.finish_building(b)

	world.spent("    ai build", t_part)
	t_part = world.clock()
	# Training.
	if n.next_train <= 0.0 and not cyber:
		var army: Array = world.units.filter(func(u): return u.owner == n.id and not u.dead and not u.get("naval", false))   # (ships have their own count: ai_navy.gd)
		var fleet_short: bool = preload("res://scripts/ai_navy.gd").fleet_short(world, self, n)
		# Troops aboard its landing ships are out of the world's unit list while they sail, but they are still its army: counting
		# only those on land let a rival raise a whole second army at home while the first was at sea (and field both once landed).
		var aboard := 0
		for ship in preload("res://scripts/ai_navy.gd").transports(world, n.id):
			aboard += (ship.get("cargo", []) as Array).size()
		var army_size: int = army.size() + aboard
		var army_room := mini(int(float(most_army(n)) * (world.standoffs.army_cap(n.id) if world.standoffs != null else 1.0)), world.accords.army_limit(n.id) - 1 if world.accords != null and not at_war(n.id) else 100000)   # (the Arms Limits Treaty: accords.gd)
		if army_size < army_room or fleet_short:
			var sites_by_type := {}
			var options: Array = train_pool.filter(func(k): return not production_sites(n.id, k, sites_by_type).is_empty() and world.unit_allowed(n.id, k) and preload("res://scripts/additional_factions.gd").ai_unlocked(world, n.id, k) and preload("res://scripts/progression.gd").unit_blocked(world, n.id, k) == "")
			if army_size >= mini(most_army(n), army_room):
				options = options.filter(func(k): return world.unit_defs[k].get("naval", false))   # only ships, while the land army is full
			var key: String = preload("res://scripts/war_tools.gd").ai_pick(world, n.id, options)
			if key != "":
				var cost := weighted_cost(world.unit_defs[key].cost) * preload("res://scripts/national_profile.gd").cost_mult(world, n.id, key)
				# Money for the next building is kept back once the nation has a basic army
				# (6 units in wartime, 4 in peace): otherwise wartime training drains every dollar
				# and deadlocks construction of shipyards, factories, and new towns.
				var at_war: bool = not world.diplomacy.enemies_of(n.id).is_empty()
				var next_key := str(n.get("planned_building", ""))
				if next_key.is_empty():
					next_key = build_order[n.build_idx] if n.build_idx < build_order.size() else pick_building(n)
				var next_def: Dictionary = world.building_defs.get(next_key, {"cost": {}})
				var reserve: float = 0.0 if army.size() < (6 if at_war else 4) else weighted_cost(preload("res://scripts/additional_factions.gd").building_cost(world, n.id, next_key, next_def.get("base_cost", next_def.cost)))
				if n.money - cost >= reserve or (n.money >= cost and not world.unit_defs[key].get("naval", false) and Command.arms_first(world, self, n, army_size)):
					if deploy(n.id,key):
						n.money -= cost
						n.train_mult = preload("res://scripts/additional_factions.gd").train_mult(world, n.id, key)
						n.train_mult /= float(preload("res://scripts/additional_factions.gd").UNITS.get(key, {}).get("scale", {}).get("trainTime", 1.0))
		n.next_train = float(row(n).trainEvery) / float(n.get("train_mult", 1.0)) * randf_range(0.8, 1.2) * (0.55 if not world.diplomacy.enemies_of(n.id).is_empty() else 1.0) / s

	world.spent("    ai train", t_part)
	t_part = world.clock()
	# Defence: a threat near the capital brings every unit home.
	if n.next_defend <= 0.0:
		n.next_defend = 4.0
		var centre: Vector3 = home.root.position
		for u in world.units:
			if u.dead or u.owner == n.id or not world.hostile(n.id, u.owner) or (world.operations != null and world.operations.barred(n.id, u)):
				continue
			if u.node.position.distance_to(centre) < 70.0:
				var defenders: Array = world.units.filter(func(d): return d.owner == n.id and available(d) and world.effectiveness(d,u)>0)
				# Those near home are enough against a patrol: an attack abroad is not called off for one scout car.
				var near: Array = defenders.filter(func(d): return d.node.position.distance_to(centre) < 200.0)
				if world.divisions != null and near.size() < defenders.size() and world.divisions.power(near) > world.divisions.power(Command.defenders(world, n.id, centre, 100.0)) * 1.3: defenders = near
				if defenders.is_empty():
					# Nothing at home can hurt it (riflemen against a tank): it raises
					# what can, at once, rather than watching the enemy at its gates.
					var answer := _answer_to(n, u)
					var ans_cost := weighted_cost(world.unit_defs[answer].get("cost", {})) * preload("res://scripts/national_profile.gd").cost_mult(world, n.id, answer) if answer != "" else INF
					if answer != "" and float(n.money) >= ans_cost and deploy(n.id, answer):
						n.money -= ans_cost
						defenders = world.units.filter(func(d): return d.owner == n.id and available(d) and world.effectiveness(d,u)>0)
				if not defenders.is_empty():
					world.order_attack(defenders, u)
					break

	world.spent("    ai defend", t_part)
	# The sea: sorties, the coast's defence and landings (ai_navy.gd).
	var t_navy: int = world.clock()
	preload("res://scripts/ai_navy.gd").update(world, self, n, home, delta)
	world.spent("    ai navy", t_navy)

	# Attack waves.
	# Agents inside the nation (intel 60+) report an attack half a minute early.
	if spies and n.next_attack > 0.0 and n.next_attack * s < 30.0 and not n.get("warned", false) and world.diplomacy.at_war(0, n.id):
		n.warned = true
		spies.warn_attack(n.id)
	if not world.diplomacy.enemies_of(n.id).is_empty(): n.next_attack = minf(n.next_attack, float(row(n).firstAttack) * 0.35 / s)   # (a war does not wait for the next round of peace)
	if n.next_attack <= 0.0 and not (spies and spies.paralyzed(n.id)):
		n.warned = false
		n.next_attack = float(row(n).firstAttack) * randf_range(0.55, 1.05) / s
		var d: Node = world.diplomacy
		var enemies: Array = d.enemies_of(n.id)
		if not enemies.is_empty() and not Command.wave(world, self, n, home):
			var army: Array = world.units.filter(func(u): return u.owner == n.id and available(u) and not u.get("naval",false))
			var guard: int = mini(3, army.size() / 4)
			var squad: Array = army.slice(guard, guard + maxi(int(row(n).squad), int(army.size() * 0.6)))
			var target = nearest_enemy_asset(home.root.position, enemies, n.id)
			if squad.size() >= maxi(3, int(row(n).squad) - 2) and target != null:
				if world.divisions == null or not world.divisions.ai_attack(n.id, squad, target):
					world.order_move(squad, target.root.position, true)
		if not enemies.is_empty():
			n.next_attack = minf(n.next_attack, float(row(n).firstAttack) * 0.35 / s)
	var t_state: int = world.clock()
	Statecraft.update(world, self, n, delta)
	world.spent("    ai statecraft", t_state)

	# Missile strikes: a nation at full war, with the technology for it, fires
	# at its enemies' towns and bases now and then: yours, or another rival's.
	# Air defence may intercept them (modern_warfare.gd).
	if not world.diplomacy.enemies_of(n.id).is_empty() and world.missiles != null and not world.MatchSetup.passive(world.match_config):
		var tech: float = float(n.get("tech", 0.0))
		if tech >= 2.0:
			n.next_missile = float(n.get("next_missile", 240.0 / s)) - delta
			if n.next_missile <= 0.0 and n.money > 600.0:
				n.next_missile = randf_range(200.0, 320.0) / s
				missile_strike(n, home, tech)

## Fires one missile at one of an enemy's important buildings: the player's, or another rival's (whose capital it spares:
## a war between rivals is decided on the ground, not by two lucky missiles).
func missile_strike(n: Dictionary, home: Dictionary, tech: float) -> Dictionary:
	var kinds: Array = []
	for row in STRIKE_TYPES:
		if tech >= float(row[0]):
			kinds = row[1]
	# Only the missiles this nation really has (national_variants.gd: hypersonic ones).
	var me: String = preload("res://scripts/national_arsenal.gd").identity(world, n.id)
	kinds = kinds.filter(func(k): return world.missiles.available_to(n.id, k) and not world.missiles.ready_platforms(k, n.id).is_empty())
	if kinds.is_empty():
		return {}
	var foes: Array = world.diplomacy.enemies_of(n.id)
	if foes.is_empty(): return {}
	var foe: int = foes[randi() % foes.size()]
	if foe != 0: kinds = kinds.filter(func(k): return not world.missiles.local_weapon(k, n.id))   # (battlefield missiles are few: they are kept for you)
	if kinds.is_empty(): return {}
	# Only what it has found of the player's (fog_of_war.gd: its capital is known to all).
	var targets: Array = world.buildings.filter(func(b): return b.owner == foe and (foe == 0 or b.key != "hq") and not b.dead and b.built and b.key in STRIKE_TARGETS and (world.fog == null or world.fog.rival_knows(n.id, b)))
	if targets.is_empty():
		return {}
	# Of what it has, only what reaches: a missile ready on a launcher near enough to one of those targets.
	targets.shuffle()
	kinds.shuffle()
	var reaches := func(k: String, b: Dictionary) -> bool: return world.missiles.ready_platforms(k, n.id).any(func(p): return world.missiles.in_reach(k, p, b.root.position))
	var target: Dictionary = {}
	var key: String = ""
	for k in kinds:
		for b in targets:
			if reaches.call(k, b):
				key = k
				target = b
				break
		if key != "": break
	if key == "":
		return {}
	# The anti-radiation missile only for an air-defence site it knows of.
	if key == "antiRadar":
		var sams: Array = targets.filter(func(b): return b.key == "samSite")
		if sams.is_empty():
			if not "cruise" in kinds: return {}
			key = "cruise"
		else:
			target = sams[randi() % sams.size()]
	var platforms: Array = world.missiles.ready_platforms(key, n.id).filter(func(p): return world.missiles.in_reach(key, p, target.root.position))
	if platforms.is_empty():
		return {}
	var source: Dictionary = platforms[randi() % platforms.size()]
	var m: Dictionary = world.missiles.launch_from(key, target.root.position, n.id, source)
	if m.has("error"):
		return {}
	if not world.missiles.local_weapon(key, n.id):
		n.money -= 400.0
	if m.get("pending", false):
		return m
	# Announced only by early warning (sitrep.gd): without intelligence you learn of it when it lands.
	var def: Dictionary = world.missiles.def_of(key)
	var eta: float = source.node.position.distance_to(target.root.position) / maxf(float(def.get("speed", 60.0)), 1.0)
	if foe == 0: world.sitrep.missile_launched(n.id, ArsenalCatalog.missile_name(world, n.id, key), target, eta)
	return m

# Money-equivalent price (ai.js weights materials the AI does not stockpile).
func available(u: Dictionary) -> bool:
	if int(u.get("division", 0)) > 0 and world.divisions != null and world.divisions.lent(int(u.division)): return false   # under the player's command, or at sea
	return not u.dead and not u.has("wave") and not u.has("op") and not u.has("convoy") and (u.dmg>0 or u.key in ForceCatalog.SCOUTS) and not world.disabled(u) and (not u.get("fly",false) or String(u.get("air_state","ready")) in ["ready","parked","standby"] and u.get("ammo",0)>0)

func production_sites(owner: int, key: String, sites_by_type: Variant = null) -> Array:
	var home: String = ForceCatalog.HOME.get(key, preload("res://scripts/additional_factions.gd").HOME.get(key, TRAINED_AT.get(key, "")))
	var is_air: bool = bool(world.unit_defs.get(key, {}).get("fly", false)) and not key in world.AirOperations.TUBE_LAUNCHED
	# Units sharing a factory and parking requirements have identical sites.
	# This cache lasts only for the current nation's single training decision.
	var group := home + "/air" if is_air else home
	if sites_by_type != null and sites_by_type.has(group): return sites_by_type[group]
	var sites: Array = world.buildings.filter(func(b):
		if b.owner!=owner or b.key!=home or not b.built or b.dead or not b.get("supplied",true) or world.disabled(b):
			return false
		if is_air and world.AirOperations.is_base(b) and world.AirOperations.room(world, b) <= 0:
			return false
		return true)
	if sites_by_type != null: sites_by_type[group] = sites
	return sites

## The unit rival `n` raises against a threat its army cannot hurt: anti-armour
## infantry against vehicles, air defence against aircraft, whichever its nation fields.
func _answer_to(n: Dictionary, threat: Dictionary) -> String:
	var options: Array = ["samLauncher", "aaVehicle", "manpads"] if threat.get("fly", false) else ["rocketSoldier", "atgmTeam", "tank"]
	for key in options:
		if world.unit_defs.has(key) and world.unit_allowed(n.id, key) and preload("res://scripts/additional_factions.gd").ai_unlocked(world, n.id, key) and preload("res://scripts/progression.gd").unit_blocked(world, n.id, key) == "" and not production_sites(n.id, key).is_empty():
			return key
	return ""

func deploy(owner: int, key: String) -> bool:
	for site in production_sites(owner,key):
		var at: Vector3 = site.root.position
		var door = world.water_near(at) if key in world.NAVAL else world.land_point(at+Vector3(site.footprint*0.7+5,0,0),20.0)
		if door==null:
			continue
		var unit: Dictionary = world.spawn_unit(key,door,owner)
		var out: Vector3 = door-at
		unit.heading = atan2(out.x,out.z)
		world.place_on_ground(unit,door)
		if unit.get("fly", false) and not key in world.AirOperations.TUBE_LAUNCHED and world.AirOperations.is_base(site) and world.AirOperations.park_new(world, unit, site):
			pass
		elif unit.get("fly", false) and key in world.AirOperations.TUBE_LAUNCHED and key != "wingman":
			world.AirOperations.standby_new(world, unit, site, door)
		if key == "sixthGen":
			preload("res://scripts/future_weapons.gd").escort(world, unit)
		elif world.get("directorate") != null and world.directorate != null:
			world.directorate.escort_fighter(unit)   # a loyal wingman (Collaborative Combat Aircraft)
		return true
	return false

func weighted_cost(cost: Dictionary) -> float:
	return float(cost.get("money", 0)) + float(cost.get("iron", 0)) * 2.0 + float(cost.get("oil", 0)) * 3.0 + float(cost.get("silicon", 0)) * 4.0

## The money a nation is putting aside for the building it has chosen and cannot pay for yet (0 when it has none).
## Its other spending leaves this alone, or the building is never paid for and nothing else is built either.
func saving_for(n: Dictionary) -> float:
	var def: Dictionary = world.building_defs.get(str(n.get("planned_building", "")), {})
	if def.is_empty(): return 0.0
	return weighted_cost(preload("res://scripts/additional_factions.gd").building_cost(world, n.id, n.planned_building, def.get("base_cost", def.cost)))

# After the opening, a city plan: a nation grows as a state, not only as an
# army. Economic and civic goals have target counts that rise as the nation
# grows; military buildings are kept to about a third of everything built
# (more while at war). The first goal still short of its target is built.
# New towns come before the plan (pick_building): a capital and one village
# was all a rival ever had.
const CITY_PLAN := [
	# [key, how many per 10 buildings the nation owns (at least 1)]
	["farm", 1.6], ["cottage", 1.4], ["market", 0.6], ["warehouse", 0.6], ["extractor", 1.0],
	["school", 0.5], ["foodDepot", 0.4], ["park", 0.5], ["hospital", 0.3], ["library", 0.3],
	["residential", 0.8], ["powerPlant", 0.4], ["bank", 0.3], ["port", 0.2], ["university", 0.2],
	["fireStation", 0.35], ["policeStation", 0.3], ["fishingWharf", 0.3], ["oilRefinery", 0.2], ["techPark", 0.15],
]
const MILITARY_PLAN := [["barracks", 0.8], ["housing", 1.2], ["tankFactory", 0.4], ["ammoDepot", 0.3],
	["helipad", 0.2], ["airfield", 0.15], ["forwardBase", 0.1], ["shipyard", 0.15], ["bunker", 0.3], ["samSite", 0.2], ["commandCenter", 0.1]]

func pick_building(n: Dictionary) -> String:
	var mine: Array = world.buildings.filter(func(b): return b.owner == n.id and not b.dead)
	var counts := {}
	var military := 0
	for b in mine:
		counts[b.key] = int(counts.get(b.key, 0)) + 1
		if b.def.get("cat", "") == "military":
			military += 1
	var station: String = world.power_grid.wanted(n.id) if world.get("power_grid") != null else ""
	if station != "": return station   # its towns ask for more electricity than it makes
	var total := maxi(preload("res://scripts/homeland.gd").added(mine), 1)
	var share := float(military) / total
	var want_military: float = 0.45 if world.diplomacy != null and not world.diplomacy.enemies_of(n.id).is_empty() else (0.2 + 0.15 * world.disputes.tension(n.id) / 100.0 if world.get("disputes") != null else 0.3)
	# A state spreads: a new town for roughly every seven buildings it owns, a city for every
	# two villages, before anything else (unless there was no room for it lately).
	var villages := int(counts.get("villageCenter", 0))
	var cities := int(counts.get("cityCenter", 0))
	# A nation that wants a shipyard but holds no coast founds a town on the shore first.
	# Only when its army must cross water (ai_navy.needs_sea), and one such town, not a string of them.
	if n.get("wants_coast", false) and not n.get("coast_town_made", false) and preload("res://scripts/ai_navy.gd").state(n).get("needs_sea", false) and float(n.get("no_room", {}).get("villageCenter", 0.0)) <= float(n.get("age", 0.0)) and preload("res://scripts/national_variants.gd").builds(world, n.id, "villageCenter") and preload("res://scripts/progression.gd").building_blocked(world, n.id, "villageCenter") == "":
		return "villageCenter"
	var founded: int = mine.filter(func(b): return b.key in ["villageCenter", "cityCenter"] and not b.get("inherited", false)).size()
	if founded < (total + 2) / 7:
		for town in (["cityCenter", "villageCenter"] if cities * 2 < villages else ["villageCenter", "cityCenter"]):
			if float(n.get("no_room", {}).get(town, 0.0)) <= float(n.get("age", 0.0)) and preload("res://scripts/national_variants.gd").builds(world, n.id, town) and preload("res://scripts/progression.gd").building_blocked(world, n.id, town) == "":
				return town
	# Its weapons of mass destruction need their facilities (wmd.armed): a nation
	# that has them builds a Strategic Weapons Complex once its technology
	# allows, a second in a war, and a Special Weapons Laboratory.
	var tech: float = float(n.get("tech", 0.0))
	var NV := preload("res://scripts/national_variants.gd")
	var burning_now: int = mine.filter(func(b): return float(b.get("fire", 0.0)) > 0.01).size()
	if burning_now > int(counts.get("fireStation", 0)) * 2 and world.building_defs.has("fireStation") and NV.builds(world, n.id, "fireStation") and preload("res://scripts/progression.gd").building_blocked(world, n.id, "fireStation") == "" and float(n.get("no_room", {}).get("fireStation", 0.0)) <= float(n.get("age", 0.0)):
		return "fireStation"
	var wanted_complexes: int = 0 if tech < 5.0 else (2 if tech >= 7.0 and world.diplomacy != null and not world.diplomacy.enemies_of(n.id).is_empty() else 1)
	# Its AI (ai_directorate.gd): data centres as its technology and national
	# compute allow, and a Targeting Fusion Cell once it has military AI.
	var compute_rating: int = preload("res://scripts/ai_data.gd").rating(world, n.id, "compute")
	var wanted_dc: int = 0 if tech < 5.0 else (2 if tech >= 6.0 and compute_rating >= 3 else 1)
	if preload("res://scripts/ai_data.gd").ceiling(world, n.id) <= 0:
		wanted_dc = 0   # no basis for AI at all (ai_data.gd ceiling)
	var wanted_cell: int = 1 if tech >= 5.0 and world.get("directorate") != null and world.directorate != null and world.directorate.level(n.id) >= 3 else 0
	# A shipyard: at once when the army must cross water, and for any nation with a real navy at war or once it is established.
	var sea_war: bool = preload("res://scripts/ai_navy.gd").state(n).get("needs_sea", false)
	var navy_rating: float = preload("res://scripts/war_tools.gd").navy(world, n.id)
	var yards: int = 0
	if sea_war:
		yards = 1
	elif navy_rating >= 0.25 and tech >= 1.0 and (not world.diplomacy.enemies_of(n.id).is_empty() or total >= 21):
		yards = 1 if navy_rating < 0.7 or tech < 4.0 else 2
	for fac in [["missileSilo", 1 if tech >= 5.0 else 0], ["strategicComplex", wanted_complexes], ["specialLab", 1 if tech >= 5.0 else 0], ["aiDataCenter", wanted_dc], ["fusionCell", wanted_cell], ["shipyard", yards]]:
		var fkey: String = fac[0]
		if int(counts.get(fkey, 0)) < int(fac[1]) and world.building_defs.has(fkey) and NV.builds(world, n.id, fkey) and preload("res://scripts/progression.gd").building_blocked(world, n.id, fkey) == "" and float(n.get("no_room", {}).get(fkey, 0.0)) <= float(n.get("age", 0.0)):
			return fkey
	if villages + cities >= 2 and total >= 24 and not counts.has("embassy") and world.diplomacy.pact[n.id].has(true):
		if float(n.get("no_room", {}).get("embassy", 0.0)) <= float(n.get("age", 0.0)) and NV.builds(world, n.id, "embassy") and preload("res://scripts/progression.gd").building_blocked(world, n.id, "embassy") == "":
			return "embassy"
	var plans := [MILITARY_PLAN, CITY_PLAN] if share < want_military else [CITY_PLAN, MILITARY_PLAN]
	for plan in plans:
		var short := []
		for goal in plan:
			var key: String = goal[0]
			if not world.building_defs.has(key):
				continue
			if float(n.get("no_room", {}).get(key, 0.0)) > float(n.get("age", 0.0)):
				continue   # no room for it lately: the next goal instead
			var def: Dictionary = world.building_defs[key]
			if key == "forwardBase" and (world.diplomacy.enemies_of(n.id).is_empty() or not world.units.any(func(u): return not u.dead and int(u.owner) == int(n.id) and u.get("fly", false) and world.AirOperations.fits(u, {"key": "forwardBase"}))):
				continue   # it serves a war, and helicopters or rough-field aircraft
			if def.get("unique", false) and counts.get(key, 0) > 0:
				continue
			if not preload("res://scripts/national_variants.gd").builds(world, n.id, key) or preload("res://scripts/progression.gd").building_blocked(world, n.id, key) != "":
				continue
			var target := maxi(1, int(ceil(total / 10.0 * float(goal[1]) * Doctrine.leaning(world, n.id, key))))
			if int(counts.get(key, 0)) < target:
				short.append(key)
		if not short.is_empty():
			# The first two unmet goals, in order of the plan, with a little variety.
			return short[0] if short.size() == 1 or randf() < 0.7 else short[1]
	var fallback := ["farm", "cottage", "market", "barracks"].filter(func(key): return float(n.get("no_room", {}).get(key, 0.0)) <= float(n.get("age", 0.0)) and NV.builds(world, n.id, key) and preload("res://scripts/progression.gd").building_blocked(world, n.id, key) == "")
	return "" if fallback.is_empty() else str(fallback.pick_random())

## Its town nearest to any other nation's capital that is no ally of its own.
func _front_town(n: Dictionary) -> Variant:
	var capitals: Array = world.buildings.filter(func(b): return b.key == "hq" and not b.dead and b.owner != n.id and not world.diplomacy.allied(n.id, int(b.owner)))
	var best = null
	var least := INF
	for town in world.buildings:
		if town.dead or not town.built or town.owner != n.id or not town.key in ["hq", "cityCenter", "villageCenter"]: continue
		for capital in capitals:
			var d: float = town.root.position.distance_to(capital.root.position)
			if d < least:
				least = d
				best = town
	return best

func find_spot(n: Dictionary, home: Dictionary, key: String):
	var def: Dictionary = world.building_defs[key]
	var centre: Vector3 = home.root.position
	if def.get("onDeposit", false):
		var best = null
		var best_d := 300.0
		for d in world.deposits:
			if d.extractor == null and bool(d.get("water", false)) == bool(def.get("water", false)) and d.pos.distance_to(centre) < best_d and world.site_problem(key, d.pos, n.id) == "":
				best_d = d.pos.distance_to(centre)
				best = d
		return Vector3(best.pos.x, best.pos.y, best.pos.z) if best != null else null
	# Coastal works (shipyard, port) first look along the nation's own coast.
	if def.get("coastal", false) and def.get("settlement") == null:
		var shore = coastal_spot(n, home, key)
		if shore != null:
			n.wants_coast = false
			return shore
		n.wants_coast = true   # no coast held: pick_building founds a town on one
	# A city grows hex by hex: first try free hexes touching its own districts.
	if def.get("settlement") == null:
		var options := []
		var front = _front_town(n) if key == "missileSilo" else null   # (a missile has its real range: the silo stands where it reaches)
		for hex in world.district_hex:
			var owned = world.district_hex[hex]
			if owned.dead or owned.owner != n.id or (front != null and owned.root.position.distance_to(front.root.position) > 60.0):
				continue
			for d in world.logistics.DIRECTIONS:
				options.append(hex + d)
		if key == "forwardBase":
			return _front_spot(n, options)
		# By zone and in the nation's own style (city_planner.gd), not the first free hex.
		var planned = preload("res://scripts/city_planner.gd").best(world, n.id, key, options)
		if planned != null:
			return planned
	if def.get("settlement") != null:
		# A new town stands 62-105 m out from one of the nation's towns (the
		# capital or any village or city), so the state spreads outward.
		var towns: Array = world.buildings.filter(func(b): return b.owner == n.id and not b.dead and b.key in ["hq", "cityCenter", "villageCenter"])
		towns.shuffle()
		var coast: bool = n.get("wants_coast", false)
		var others: Array = world.buildings.filter(func(b): return not b.dead and b.def.get("settlement") != null).map(func(b): return Vector2(b.root.position.x, b.root.position.z))
		for town in towns:
			var origin: Vector2i = world.logistics.world_hex(town.root.position)
			for ring in range(4, 9 if coast else 7):
				var sides: Array = world.logistics.DIRECTIONS.duplicate()
				sides.shuffle()
				for step in sides:
					var corner: Vector2i = origin + step * ring
					var side: Vector2i = world.logistics.DIRECTIONS[(world.logistics.DIRECTIONS.find(step) + 2) % 6]
					for distance in range(ring):
						var at: Vector3 = world.logistics.hex_center(corner + side * distance)
						if others.any(func(o): return o.distance_to(Vector2(at.x, at.z)) < 70.0): continue   # (too close to a town: the quick question before the long one)
						if coast and not world.coast_near(at, world.logistics.radius * 2.6):
							continue
						if world.site_problem(key, at, n.id) == "":
							if coast:
								n.wants_coast = false
								n.coast_town_made = true
							return at
		if coast:
			n.wants_coast = false   # no shore to be found: give up (the yard waits for land to be bought)
		return null
	for attempt in range(24):
		var a := randf() * TAU
		var at: Vector3 = world.snap_to_hex(centre + Vector3(cos(a), 0, sin(a)) * randf_range(18.0, 56.0))
		if world.site_problem(key, at, n.id) == "":
			return at
	return null

## Of the free hexes round its own districts, the one nearest an enemy's capital: a forward base belongs near the front.
func _front_spot(n: Dictionary, options: Array):
	var foes: Array = world.buildings.filter(func(b): return b.key == "hq" and not b.dead and world.diplomacy.at_war(int(n.id), int(b.owner)))
	if foes.is_empty():
		return null
	var far := func(hex: Vector2i) -> float:
		var at: Vector3 = world.logistics.hex_center(hex)
		return foes.map(func(b): return at.distance_to(b.root.position)).min()
	var ranked := {}
	for hex in options:
		if not ranked.has(hex):
			ranked[hex] = far.call(hex)
	var hexes: Array = ranked.keys()
	hexes.sort_custom(func(a, b): return ranked[a] < ranked[b])
	for hex in hexes.slice(0, 40):
		var at: Vector3 = world.logistics.hex_center(hex)
		if world.site_problem("forwardBase", at, n.id) == "":
			return at
	return null

## A shipyard or port goes on the coast, wherever the nation holds a coastal hex: nearest the capital first
## (the capital itself often stands inland, and a state with no yard cannot field a navy).
func coastal_spot(n: Dictionary, home: Dictionary, key: String):
	var t: Node = world.territory
	if t == null:
		return null
	var from: Vector3 = home.root.position
	var cells := []
	for i in range(t.owner_of.size()):
		if t.owner_of[i] == n.id:
			cells.append(t.center(i))
	cells.sort_custom(func(a, b): return a.distance_squared_to(from) < b.distance_squared_to(from))
	var checked := 0
	for c in cells:
		if not world.coast_near(c, world.logistics.radius * 1.6):
			continue
		checked += 1
		if checked > 12:
			break
		var at: Vector3 = world.snap_to_hex(c)
		if world.site_problem(key, at, n.id) == "":
			return at
	return null

func nearest_enemy_asset(from: Vector3, enemies: Array, seeker := -1):
	var best = null
	var best_d := INF
	for b in world.buildings:
		if b.owner in enemies and not b.dead and (seeker < 0 or world.fog == null or world.fog.rival_knows(seeker, b)):
			var d: float = b.root.position.distance_to(from)
			if d < best_d:
				best_d = d
				best = b
	return best

## What a rival makes of each dollar it earns, from taxes, land or sales abroad: little once the treasury is overfull.
## Sales had escaped the rule: a rival with rich mines went from 900 to 24,000 dollars in ten minutes.
func earns(n: Dictionary) -> float:
	return HOARD_EARNS if float(n.money) > HOARD else 1.0

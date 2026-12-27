extends RefCounted
## Research snapshot 2026-10-02. See native/FACTIONS-RESEARCH-2026-10-02.md.
## Iraq, Syria and Afghanistan: 2026-10-03, native/NATIONS-IRAQ-SYRIA-AFGHANISTAN-2026-10-03.md.
## Numerical modifiers are game balance, never claims about real effectiveness.
const Regional := preload("res://scripts/regional_factions.gd")
const Registry := preload("res://scripts/nation_registry.gd")
static var IDS: Array = Registry.column("id", ["additional", "regional"])
## Claim existing capital slots without changing the parallel map work's geometry.
const CITY_FACTIONS := {"Riyadh": "saudi", "Kyiv": "ukraine", "Seoul": "south_korea", "Jakarta": "indonesia", "Baghdad": "iraq"}
static var NAMES: Array = Registry.column("name", ["additional", "regional"])
static var LEADERS: Array = Registry.column("leader", ["additional", "regional"])
static var COLOURS: Array = Registry.column("colour", ["additional", "regional"])
static var PORTRAITS: Array = Registry.column("portrait", ["additional", "regional"])
static var SIGNATURES: Array = Registry.column("signature", ["additional", "regional"])
static var DOCTRINES: Array = Registry.column("doctrine", ["additional", "regional"])
const PROFILES := {
	"yemen": Regional.PROFILES.yemen, "houthis": Regional.PROFILES.houthis, "ethiopia": Regional.PROFILES.ethiopia,
	"nigeria": Regional.PROFILES.nigeria, "sudan": Regional.PROFILES.sudan, "south_sudan": Regional.PROFILES.south_sudan,
	"uk": {"bonus": {"spyPct": 0.1, "incomePct": 0.1, "researchPct": 0.1}, "growth": 0.85, "trade": 1.15, "costs": {"infantry": 1.1}, "strengths": ["Income +10%, research +10%, trade income +15%", "Covert success +10%", "Type 45 fleet air defence"], "weaknesses": ["Infantry costs +10%", "Population growth -15%"]},
	"south_korea": {"bonus": {"incomePct": 0.05, "researchPct": 0.1, "prodPct": 0.15}, "growth": 0.8, "resources": {"oil": 0.75, "gas": 0.75}, "costs": {"armor": 0.9, "artillery": 0.9}, "strengths": ["Research +10%, production +15%, income +5%", "Armour and artillery costs -10%"], "weaknesses": ["Oil and gas output -25%", "Population growth -20%"]},
	"saudi": {"bonus": {"incomePct": 0.05, "researchPct": 0.05, "foodPct": -0.25}, "resources": {"oil": 1.6}, "costs": {"air": 1.15}, "strengths": ["Oil output +60%, income +5% outside it, research +5%", "An OPEC+ output cut lifts the price of oil"], "weaknesses": ["Farm output -25%", "Crewed aircraft costs +15%"]},
	"brazil": {"bonus": {"foodPct": 0.3, "prodPct": -0.1}, "resources": {"iron": 1.15}, "trade": 1.1, "costs": {"airDefence": 1.15}, "strengths": ["Farm output +30%, iron +15%", "Trade income +10%; deliver food for goodwill"], "weaknesses": ["Production -10%", "Air defence costs +15%"]},
	"indonesia": {"bonus": {"incomePct": -0.05, "researchPct": -0.05}, "fishing": 1.25, "build_costs": {"port": 0.85, "villageCenter": 0.85}, "costs": {"air": 1.15}, "strengths": ["Fishing output +25%", "Ports and village centres cost -15%", "Export bans on nickel and palm oil stop a rival's factories"], "weaknesses": ["Income -5%, research -5%", "Crewed aircraft costs +15%"]},
	"ukraine": {"bonus": {"incomePct": -0.05}, "repair_cost": 0.75, "train": {"drone": 1.2}, "costs": {"air": 1.15}, "strengths": ["Road and rail repair costs -25%", "Drone production +20%", "Long-range drones strike an enemy's refineries and plants"], "weaknesses": ["Income -5%", "Crewed aircraft costs +15%"]},
	"north_korea": {"bonus": {"incomePct": -0.15, "researchPct": -0.25}, "trade": 0.7, "build_costs": {"bunker": 0.8}, "unit_costs": {"mlrs": 0.85, "heavyRocket": 0.85}, "strengths": ["Bunkers cost -20% and have +25% health", "Rocket launchers cost -15%", "State hackers rob rivals' treasuries"], "weaknesses": ["Income -15%, trade income -30%, research -25%"]},
	"egypt": {"bonus": {"incomePct": -0.1, "researchPct": -0.05}, "trade": 1.15, "road_cost": 0.8, "civilian_food": 1.1, "strengths": ["Road and rail costs -20%", "Trade income +15%", "Engineering Corps workers build 25% faster"], "weaknesses": ["Income -10%, research -5%", "Civilian food consumption +10%"]},
	"australia": {"bonus": {"incomePct": 0.1, "researchPct": 0.1, "civCapPct": -0.15}, "resources": {"iron": 1.25, "uranium": 1.25}, "costs": {"infantry": 1.2}, "strengths": ["Iron and uranium output +25%, research +10%, income +10%", "Critical minerals pacts sell ore to partners"], "weaknesses": ["Infantry costs +20%", "Civilian capacity -15%"]},
	"pakistan": {"bonus": {"incomePct": -0.15, "researchPct": -0.1}, "train": {"infantry": 1.15}, "unit_costs": {"jet": 0.85, "jf17": 0.85}, "costs": {"naval": 1.2}, "strengths": ["Conventional fighters cost -15%", "Infantry recruitment +15%", "Mutual defence pacts make allies"], "weaknesses": ["Income -15%, research -10%", "Warship costs +20%"]},
	# Income and research for all 22 nations: one scale (national_profile.gd, PROFILES' head). Food for Iraq
	# and Syria: half the fall of the wheat harvest in the 2025 drought (wheat is not all that is eaten).
	# Iraq: $6,074 a head, $3,475 without the oil rents the game pays as oil +50%: -10%; 363 articles a million: 0.
	"iraq": {"bonus": {"incomePct": -0.1, "foodPct": -0.2}, "resources": {"oil": 1.5, "gas": 0.75}, "costs": {"air": 1.1}, "strengths": ["Oil output +50%", "Popular Mobilization raises six militia fighters at a call", "Golden Division counter-terrorism troops"], "weaknesses": ["Income -10%, farm output -20%", "Gas output -25%; crewed aircraft cost +10%", "No submarines, missile silo or nuclear reactor"]},
	# Syria: $1,057 a head: -15%; 26 articles a million: -20%; wheat -40% in 2025 (FAO): farms -20%.
	"syria": {"bonus": {"incomePct": -0.15, "researchPct": -0.2, "foodPct": -0.2, "hpInfantry": 0.1}, "resources": {"oil": 0.7}, "train": {"drone": 1.25, "infantry": 1.15}, "costs": {"infantry": 0.9}, "strengths": ["Infantry +10% health, -10% cost, recruited 15% faster", "Drones produced 25% faster; Shaheen drone teams", "Reconstruction aid from its partners"], "weaknesses": ["Income -15%, research -20%, oil -30%; farm output -20% (drought)", "No jets, attack helicopters, warships or strategic air defence", "No missile silo or nuclear reactor"]},
}
const TIES := [["uk", "usa", 25.0], ["uk", "germany", 20.0], ["uk", "ukraine", 30.0], ["uk", "russia", -30.0], ["south_korea", "usa", 25.0], ["south_korea", "japan", 10.0], ["south_korea", "north_korea", -65.0], ["saudi", "usa", 15.0], ["saudi", "pakistan", 20.0], ["saudi", "iran", -20.0], ["brazil", "india", 10.0], ["brazil", "china", 15.0], ["indonesia", "japan", 10.0], ["ukraine", "germany", 30.0], ["ukraine", "russia", -75.0], ["north_korea", "russia", 25.0], ["north_korea", "china", 20.0], ["north_korea", "usa", -50.0], ["egypt", "saudi", 15.0], ["australia", "uk", 25.0], ["australia", "usa", 30.0], ["australia", "japan", 20.0], ["pakistan", "china", 30.0], ["pakistan", "india", -45.0],
	["iraq", "iran", 35.0], ["iraq", "usa", 5.0], ["iraq", "turkiye", -10.0], ["iraq", "saudi", 10.0], ["iraq", "china", 15.0], ["iraq", "israel", -45.0], ["iraq", "syria", 5.0],
	["syria", "turkiye", 40.0], ["syria", "saudi", 25.0], ["syria", "usa", 10.0], ["syria", "germany", 10.0], ["syria", "iran", -45.0], ["syria", "israel", -20.0], ["syria", "russia", -10.0],
	["france", "usa", 30.0], ["france", "japan", 15.0], ["france", "russia", -40.0], ["france", "iran", -15.0], ["france", "turkiye", 5.0], ["france", "uk", 20.0], ["france", "ukraine", 30.0], ["france", "syria", 10.0], ["italy", "usa", 30.0], ["italy", "japan", 15.0], ["italy", "russia", -40.0], ["italy", "iran", -15.0], ["italy", "turkiye", 5.0], ["italy", "uk", 20.0], ["italy", "ukraine", 30.0], ["italy", "syria", 10.0], ["netherlands", "usa", 30.0], ["netherlands", "japan", 15.0], ["netherlands", "russia", -40.0], ["netherlands", "iran", -15.0], ["netherlands", "turkiye", 5.0], ["netherlands", "uk", 20.0], ["netherlands", "ukraine", 30.0], ["netherlands", "syria", 10.0], ["netherlands", "china", -10.0],
		["afghanistan", "pakistan", -55.0], ["afghanistan", "russia", 15.0], ["afghanistan", "china", 10.0], ["afghanistan", "india", 5.0], ["afghanistan", "iran", -5.0], ["afghanistan", "usa", -45.0], ["afghanistan", "israel", -45.0], ["afghanistan", "uk", -30.0], ["yemen", "houthis", -65.0], ["yemen", "saudi", 20.0], ["houthis", "iran", 20.0], ["ethiopia", "egypt", -20.0], ["sudan", "south_sudan", 20.0]]
## A suicide attack's toll over an attack by other means (4.4 against 1.14 killed: the research doc).
const SQUAD_FACTOR := 3.9
## Art models reuse the game's procedural chassis. Each unit has its own rules.
const BASE := {"coastalDrone": "fpvTeam", "ctsGolden": "commando", "shaheenDrone": "fpvTeam", "suicideSquad": "soldier", "type45": "destroyer", "k9": "artillery", "saudiThaad": "abmLauncher", "superTucano": "jet", "kcr60": "corvette", "interceptorDrone": "loiterer", "heavyRocket": "mlrs", "bushmaster": "apc", "jf17": "jet"}
const HOME := {"coastalDrone": "barracks", "ctsGolden": "barracks", "shaheenDrone": "barracks", "suicideSquad": "barracks", "type45": "shipyard", "k9": "tankFactory", "saudiThaad": "tankFactory", "superTucano": "airfield", "kcr60": "shipyard", "interceptorDrone": "airfield", "heavyRocket": "tankFactory", "bushmaster": "tankFactory", "jf17": "airfield"}
const UNITS := {
	"type45": {"nation": "uk", "name": "Type 45 Destroyer", "requires": "guidedMunitions", "scale": {"range": 1.2, "cost": 1.25}, "desc": "UK only. Fleet air defence: 70% cruise and 65% sea-skimming interception within 200 m. Limited ground firepower; expensive."},
	"k9": {"nation": "south_korea", "name": "K9 Thunder", "requires": "compositeArmor", "scale": {"cooldown": 0.8, "speed": 1.15, "cost": 1.2}, "desc": "South Korea only. Mobile artillery: 20% shorter reload and 15% more speed than standard artillery; base cost +20%. National industry discounts apply."},
	"saudiThaad": {"nation": "saudi", "name": "Saudi THAAD", "requires": "missileDefence", "scale": {"hp": 1.2, "cost": 1.25}, "desc": "Saudi Arabia only. Hardened ballistic defence: 80% against short ballistic and 86% ballistic missiles within 253 m. Cannot engage aircraft, cruise missiles or ICBMs."},
	"superTucano": {"nation": "brazil", "name": "A-29 Super Tucano", "requires": "jetPropulsion", "scale": {"hp": 0.65, "speed": 0.75, "cost": 0.65}, "desc": "Brazil only. Affordable light ground attack aircraft, strongest against infantry and light vehicles. Cannot fight aircraft; vulnerable to air defence."},
	"kcr60": {"nation": "indonesia", "name": "KCR-60", "requires": "navalEngineering", "scale": {"speed": 1.3, "hp": 0.7, "cooldown": 1.5}, "desc": "Indonesia only. Fast missile boat: +30% speed and +25% anti-ship damage, but -30% health and 50% longer reload than a corvette."},
	"interceptorDrone": {"nation": "ukraine", "name": "Interceptor Drone", "requires": "microchips", "scale": {"speed": 1.3, "cost": 0.7}, "desc": "Ukraine only. A canister-launched, one-use interceptor. Engages airborne drones only; vulnerable to electronic warfare."},
	"heavyRocket": {"nation": "north_korea", "name": "Heavy Rocket Launcher", "requires": "ballisticTech", "scale": {"dmg": 1.35, "range": 1.2, "cooldown": 1.6, "speed": 0.8}, "desc": "North Korea only. Heavy rocket salvos: +35% damage and +20% range, but 60% longer reload and -20% speed. Needs protection between salvos."},
	"bushmaster": {"nation": "australia", "name": "Bushmaster", "requires": "compositeArmor", "scale": {"speed": 1.15, "hp": 1.15}, "desc": "Australia only. Protected mobility: +15% speed and health, takes 25% less explosive damage. Weak against tanks."},
	"jf17": {"nation": "pakistan", "name": "JF-17 Thunder", "requires": "jetPropulsion", "scale": {"hp": 0.85, "trainTime": 0.8}, "desc": "Pakistan only. Multirole fighter: trains 20% faster, with 15% less health. National fighter discount applies."},
	"ctsGolden": {"nation": "iraq", "name": "Golden Division (CTS)", "requires": "advancedLogistics", "scale": {"hp": 1.2, "cost": 1.15}, "desc": "Iraq only. The Counter-Terrorism Service: elite assault infantry, +20% health, and 40% more damage to buildings (trained for street fighting). Base cost +15%."},
	"shaheenDrone": {"nation": "syria", "name": "Shaheen Drone Team", "requires": "microchips", "scale": {"cost": 0.75, "trainTime": 0.8, "hp": 0.9}, "desc": "Syria only. A team flying cheap FPV attack drones: 25% cheaper and 20% faster to train than an FPV team, 10% less health. Jammers bring many down."},
	"suicideSquad": {"nation": "afghanistan", "name": "Suicide Attack Squad", "requires": "advancedLogistics", "scale": {"hp": 0.8, "speed": 1.1, "range": 0.25, "cost": 1.5}, "desc": "Afghanistan only. Closes in and detonates: one blast, deadly to buildings, vehicles and infantry around it, and the squad is gone. Fragile on the approach; stopped by fire before it arrives."}
}
static func id_of(w: Node, owner: int) -> String:
	return str(w.map.nations[owner].get("id", "")) if owner >= 0 and owner < w.map.nations.size() else ""
static var _profiles := {}
static func profile(w: Node, owner: int) -> Dictionary:
	var id := id_of(w, owner)
	if not _profiles.has(id):
		_profiles[id] = load("res://scripts/national_profile.gd").of_id(id)
	return _profiles[id]
static var _role_bases := {}
static func base(key: String) -> String:
	if _role_bases.is_empty():
		_role_bases = load("res://scripts/force_catalog.gd").BASE.duplicate()
		_role_bases.merge(BASE, true)
	return str(_role_bases.get(key, key))
static func apply(w: Node) -> void:
	for key in UNITS:
		var entry: Dictionary = UNITS[key]
		var def: Dictionary = w.unit_defs[BASE[key]].duplicate(true)
		for stat in entry.scale:
			if stat == "cost":
				for resource in def.cost: def.cost[resource] = ceilf(float(def.cost[resource]) * float(entry.scale[stat]))
			else: def[stat] = float(def[stat]) * float(entry.scale[stat])
		def.merge({"nation": entry.nation, "name": entry.name, "requires": entry.requires, "desc": entry.desc}, true)
		def.aggro = maxf(float(def.get("aggro", 0.0)), float(def.range))
		w.unit_defs[key] = def
		w.damage_profile[key] = w.damage_profile.get(BASE[key], {}).duplicate()
		var list: Array = w.building_defs[HOME[key]].trains
		if not key in list: list.append(key)
	w.damage_profile.type45 = {"air": 3.0, "naval": 1.0, "building": 0.35, "light": 0.5, "armor": 0.35, "infantry": 0.5}
	w.damage_profile.superTucano = {"air": 0.0, "naval": 0.3, "building": 0.7, "light": 1.5, "armor": 0.4, "infantry": 1.5}
	w.damage_profile.interceptorDrone = {"air": 2.0}
	w.damage_profile.kcr60.naval = float(w.damage_profile.kcr60.get("naval", 1.0)) * 1.25
	w.damage_profile.bushmaster.armor = 0.1
	w.damage_profile.ctsGolden.building = float(w.damage_profile.ctsGolden.get("building", 1.0)) * 1.4
	# The squad is the charge: one blast (world.fire_weapon "detonate"). A Taliban suicide attack killed 4.4
	# people on average (1982-2015) where an attack by other means killed 1.14: 3.9 times as many. So one blast
	# is 3.9 of the strongest single infantry attack, a rocket team's shot (armour takes 0.6 of it).
	w.unit_defs.suicideSquad.dmg = float(w.unit_defs.rocketSoldier.dmg) * SQUAD_FACTOR
	w.unit_defs.suicideSquad.aggro = 22.0
	w.damage_profile.suicideSquad = {"infantry": 1.0, "light": 1.0, "armor": 0.6, "air": 0.0, "naval": 0.5, "building": 1.2}
	if id_of(w, 0) == "egypt":
		w.unit_defs.worker.name = "Engineering Corps"
		w.unit_defs.worker.desc = "Egyptian engineers: build and repair 25% faster. Retain standard worker mining duties."
	if id_of(w, 0) == "yemen":
		w.unit_defs.worker.name = "Reconstruction Crew"
		w.unit_defs.worker.desc = "Build and repair 15% faster; retain standard resource collection duties."
	# Player building cards and charges share the same discounted cost. AI uses building_cost().
	for key in profile(w, 0).get("build_costs", {}):
		w.building_defs[key].base_cost = w.building_defs[key].cost.duplicate()
		w.building_defs[key].cost = building_cost(w, 0, key, w.building_defs[key].cost)
	Regional.apply(w)
static func ai_unlocked(w: Node, owner: int, key: String) -> bool:
	if load("res://scripts/arsenal_catalog.gd").unit_blocked(w, owner, key) != "": return false
	if not load("res://scripts/force_catalog.gd").ai_unlocked(w, owner, key): return false
	if key == "coastalDrone": return w.research != null and w.research.ai_tech(owner) >= float(w.research.era_of("microchips")) * 2.0
	var need: String = str(UNITS[key].requires) if UNITS.has(key) else (str(w.research.UNIT_REQUIRES.get(key, w.unit_defs.get(key, {}).get("requires", ""))) if w.research != null else str(w.unit_defs.get(key, {}).get("requires", "")))
	if need == "": return true
	return w.research != null and w.research.ai_tech(owner) >= float(w.research.era_of(need)) * 2.0
static func building_cost(w: Node, owner: int, key: String, cost: Dictionary) -> Dictionary:
	var result := cost.duplicate()
	var mult: float = float(profile(w, owner).get("build_costs", {}).get(key, 1.0))
	for r in result: result[r] = ceilf(float(result[r]) * mult)
	return result
static func train_mult(w: Node, owner: int, key: String) -> float:
	var group := "drone" if base(key) in ["drone", "loiterer", "fpvTeam"] else ("infantry" if key in w.infantry_keys and key != "worker" else "")
	return float(profile(w, owner).get("train", {}).get(group, 1.0)) * preload("res://scripts/prices.gd").pace(id_of(w, owner), key)
static func road_mult(w: Node, owner: int, repair: bool) -> float:
	var p := profile(w, owner)
	return float(p.get("road_cost", 1.0)) * (float(p.get("repair_cost", 1.0)) if repair else 1.0)
static func building_health(w: Node, owner: int, key: String) -> float:
	return 1.25 if id_of(w, owner) == "north_korea" and key == "bunker" else 1.0
static func construction_mult(w: Node, owner: int) -> float:
	return 1.25 if id_of(w, owner) == "egypt" else (1.15 if id_of(w, owner) == "yemen" else 1.0)
static func explosive_armor(key: String, source: String) -> float:
	return 0.75 if key == "bushmaster" and base(source) in ["artillery", "mlrs", "himars", "jet", "bomber", "drone", "loiterer", "rocketSoldier", "atgmTeam", "fpvTeam", "tos1a", "brahmos", "shahed", "missile", "gunship", "helicopter", "harop", "akinci"] else 1.0

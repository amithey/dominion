extends RefCounted
## The review of 2026-12-28: every nation has what it has in reality, and lacks what it lacks.
## Sources, and which rows were not checked in a source: native/REAL-NATIONS-2026-12-28.md.
##
## The older tables (national_variants, force_catalog, regional_factions, arsenal_catalog) stay as they were; the rows
## here are added to them, or taken out of them, by those files themselves. The rules:
##   a system in service     the nation builds it from the start of its era
##   on order, or on trial   arsenal_catalog.UNIT_PROGRAMS / MISSILE_PROGRAMS: only through the Future Arsenal programme
##   neither                 never, in any match
## Player and computer rivals ask the same functions, so both are held to it.

const Registry := preload("res://scripts/nation_registry.gd")
const ARSENAL := {"usa": "blue", "china": "red", "germany": "green", "iran": "gold"}
const LANDLOCKED := ["ethiopia", "south_sudan", "afghanistan"]
## No technology park of their own (national_industry.gd): electronics are bought, not designed.
const IMPORTERS := ["afghanistan", "iraq", "syria", "yemen", "houthis", "sudan", "south_sudan"]

## Roles of force_catalog.gd that a nation does field: role -> {nation: its own system}.
const FORCES := {
	"recoillessTeam": {"russia": "SPG-9 Team", "ukraine": "SPG-9 Team", "china": "PF-98 Team", "iran": "SPG-9 / M40 Team", "iraq": "SPG-9 Team", "syria": "SPG-9 Team", "afghanistan": "SPG-9 Team",
		"yemen": "SPG-9 / B-10 Team", "houthis": "SPG-9 / B-10 Team", "ethiopia": "B-10 / B-11 Team", "sudan": "SPG-9 Team", "south_sudan": "SPG-9 Team", "north_korea": "B-10 / B-11 Team",
		"pakistan": "SPG-9 / M40A1 Team", "egypt": "SPG-9 / M40 Team", "nigeria": "M40 / Carl-Gustaf Team", "indonesia": "Carl-Gustaf Team"},
	"towedHowitzer": {"russia": "D-30 / Msta-B", "china": "PL-96", "iran": "D-30 / HM-41", "iraq": "M198 / D-30", "syria": "D-30 / M-46", "afghanistan": "D-30", "yemen": "D-30 / M-46", "houthis": "D-30",
		"ethiopia": "D-30 / M-30", "sudan": "D-30 / M-46", "south_sudan": "D-30", "nigeria": "D-30 / FH-77B", "north_korea": "D-30 / M-46", "pakistan": "M198 / D-30", "egypt": "D-30 / M-46",
		"turkiye": "M114 / Panter", "saudi": "M198", "brazil": "M114 / L118", "indonesia": "LG1 / KH-179", "italy": "FH70", "south_korea": "KH-179"},
	"ifv": {"iraq": "BMP-1 / BMP-2", "egypt": "YPR-765 / BMP-1", "north_korea": "BMP-1", "syria": "BMP-1 / BMP-2", "ethiopia": "BMP-1", "yemen": "BMP-2", "houthis": "BMP-1 / BMP-2 (captured)", "sudan": "BMP-2"},
	"directFire": {"china": "ZTL-11", "italy": "Centauro II", "france": "AMX-10 RC", "russia": "2S25 Sprut-SD", "saudi": "LAV-AG 90 mm", "nigeria": "EE-9 Cascavel / ERC-90"},
	"reconVehicle": {"russia": "BRDM-2 / Tigr-M", "ukraine": "BRDM-2", "india": "BRDM-2", "egypt": "BRDM-2", "sudan": "BRDM-2", "syria": "BRDM-2", "ethiopia": "BRDM-2", "north_korea": "BRDM-2",
		"japan": "Type 87 RCV", "nigeria": "FV101 Scorpion / VBL", "turkiye": "Cobra II"},
	"shortRangeSAM": {"china": "HQ-17A", "india": "9K33 Osa-AK", "pakistan": "FM-90", "egypt": "Tor-M1", "iran": "Tor-M1", "south_korea": "K-SAM Chunma", "germany": "Ozelot", "sudan": "9K33 Osa",
		"saudi": "Crotale / Shahine", "france": "VL MICA"},
	"wheeledHowitzer": {"saudi": "CAESAR", "south_korea": "K105A1", "nigeria": "SH-5", "israel": "Ro'em (SIGMA 155)"},
	"attackJet": {"china": "JH-7A", "italy": "Tornado IDS", "sudan": "Su-25", "ethiopia": "Su-25", "nigeria": "Alpha Jet"},
	"lightFighter": {"japan": "Mitsubishi F-2", "russia": "MiG-29SMT", "north_korea": "MiG-21", "indonesia": "T-50i / Hawk 209", "ethiopia": "Yak-130", "ukraine": "Mirage 2000-5F", "nigeria": "M-346FA"},
	"missileBoat": {"iran": "Peykaap III-class", "india": "Veer-class", "south_korea": "Yoon Youngha-class", "north_korea": "Nongo-class", "japan": "Hayabusa-class", "saudi": "Al Sadiq-class"},
	"coastalASM": {"north_korea": "Kumsong-3 Coastal Battery", "pakistan": "Zarb Coastal Battery", "india": "BrahMos Coastal Battery", "houthis": "Al-Mandab 2 Battery"},
	"navalHelicopter": {"pakistan": "Z-9EC / Sea King", "brazil": "SH-16 Seahawk", "iran": "SH-3D Sea King", "israel": "SH-60F Seahawk"},
	"landingShip": {"nigeria": "NNS Kada", "uk": "Bay-class", "brazil": "Bahia / Oiapoque (ex-Bulwark)"},
	"supplyTruck": {"yemen": "", "houthis": "", "ethiopia": "", "nigeria": "", "sudan": "", "south_sudan": ""},
	"recoveryVehicle": {"ethiopia": "BTS-5B", "nigeria": "Vickers ARV", "sudan": ""},
	"mineClearer": {"ethiopia": "Bozena 5"},
	"mineLayer": {"houthis": "Minelaying Detachment"},
	# Names of roles the nation had already.
	"asFrigate": {"usa": "FF(X) programme", "germany": "F123 Brandenburg-class", "ukraine": "Hetman Ivan Mazepa (fitting out)", "iran": "Alvand / Moudge-class (survivors)"},
}

## Units a nation does not field, though an older table gave it one.
const LACKS := {
	# Iran's navy after March 2026: the drone carrier burnt out, the larger escorts sunk. The Moudge class were frigates of 1,500 t.
	"carrier": ["iran"],
	"destroyer": ["iran"],
	"coastalASM": ["germany"],        # Germany fires its naval missiles from ships
	"artillery": ["afghanistan"],     # its guns are towed D-30s: the Towed Howitzer
}

## Shared units (not roles) with a closed list of operators, by nation id.
const SHARED := {
	"seaDrone": ["ukraine", "russia", "usa", "iran", "houthis", "turkiye"],
}
## Shared units added to one nation's list.
const ALSO := {
	"himars": ["ethiopia"], "gunship": ["ethiopia"], "mlrs": ["yemen", "nigeria"], "superTucano": ["indonesia"], "orca": ["australia"], "destroyer": ["turkiye"],
}

## Names of shared units: unit -> {nation: its own system}. "" keeps the kind's own name.
const NAMES := {
	"himars": {"italy": "M270 GMLRS", "netherlands": "PULS (guided)", "ethiopia": "A200 / M20 launcher"},
	"mlrs": {"yemen": "BM-21 Grad", "nigeria": "BM-21 / APR-21", "ukraine": "BM-27 / BM-30"},
	"apc": {"syria": "BTR-80 / Cobra", "houthis": "BTR-60 / BTR-80 (captured)", "ethiopia": "BTR-60 / Ze'ev"},
	"artillery": {"israel": "M109 Doher", "saudi": "M109A5 / PLZ-45", "uk": "Archer", "indonesia": "M109A4", "ethiopia": "2S1 / 2S19 / PLZ-45", "nigeria": "Palmaria", "syria": "2S1 Gvozdika", "sudan": "2S1 Gvozdika", "yemen": "M109A5", "houthis": "2S1 (captured)", "south_sudan": "2S1 Gvozdika"},
	"jet": {"iran": "MiG-29 / F-4E", "ethiopia": "Su-35S / Su-30K", "sudan": "MiG-29SE", "north_korea": "MiG-29"},
	"gunship": {"ethiopia": "Mi-35"},
	"submarine": {"iran": "Ghadir-class (midget)", "pakistan": "Hangor / Agosta 90B"},
	"destroyer": {"turkiye": "TF-2000 programme"},
	"samLauncher": {"brazil": "EMADS (selected, not delivered)"},
	"orca": {"australia": "Ghost Shark"},
	"loiterer": {"france": "MX-10 Damocles", "uk": "Switchblade 600", "ukraine": "RAM II / Warmate", "north_korea": "Saetbyol attack drone"},
	"seaDrone": {"ukraine": "Magura V5 / Sea Baby", "russia": "Explosive sea drone", "usa": "One-way attack boat", "iran": "Explosive drone boat", "houthis": "Toofan drone boat", "turkiye": "Albatros-S"},
}

## Discoveries open only to these nations. A fusion or a quantum programme means a national programme that exists today.
const QUANTUM := ["usa", "china", "uk", "germany", "france", "japan", "south_korea", "netherlands", "australia", "india", "israel", "italy", "russia"]
const FUSION := ["usa", "china", "uk", "germany", "france", "japan", "south_korea", "italy", "russia", "india"]
## A programme for an uncrewed aircraft that flies with fighters: flying, being built or funded (native/AI-INDUSTRY-2026-12-28.md).
const UNCREWED_WINGMEN := ["usa", "china", "germany", "france", "uk", "japan", "australia", "turkiye", "south_korea", "india", "russia", "italy", "netherlands"]
const RESEARCH := {
	"collaborativeCombatAircraft": UNCREWED_WINGMEN,
	"quantumComputing": QUANTUM,
	"fusionPower": FUSION,
	"stealthTech": ["usa", "china", "germany", "russia", "india", "japan", "turkiye", "israel", "uk", "south_korea", "australia", "italy", "netherlands", "france"],
	"sixthGeneration": ["usa", "china", "germany", "france", "uk", "japan", "italy"],
	"activeProtection": ["usa", "china", "germany", "russia", "turkiye", "israel", "south_korea", "uk"],
	"unmannedSubmarines": ["usa", "china", "australia"],
	"manoeuvringWarheads": ["usa", "china", "russia", "iran", "india", "pakistan", "north_korea", "south_korea", "israel", "houthis"],
	"aiAutomatedRetaliation": ["usa", "china", "russia", "france", "uk", "india", "israel", "pakistan", "north_korea"],
}
## Discoveries these nations have no use for, or no means to pursue.
const NOT_RESEARCHED := {
	"aiRevolution": ["afghanistan", "iraq", "syria"],
	"robotics": IMPORTERS,
	"cyberWarfare": ["afghanistan", "syria", "yemen", "sudan", "south_sudan"],
	"ballisticTech": ["ethiopia", "nigeria", "yemen", "sudan", "south_sudan"],
	"satelliteRecon": ["yemen", "houthis", "south_sudan"],
	"stockExchange": ["afghanistan", "yemen", "houthis", "south_sudan", "north_korea"],
	"jetPropulsion": ["yemen", "south_sudan"],
	"precisionStrikes": ["yemen", "south_sudan"],
	"navalEngineering": LANDLOCKED,
	"sonarSystems": ["afghanistan", "ethiopia", "south_sudan", "yemen", "houthis", "sudan"],
	"offshoreDrilling": LANDLOCKED,
	"aquaculture": LANDLOCKED,
	"futureArsenal": [],     # filled in by apply(): the nations with no programme to develop
}

## Buildings a nation does not put up, and why.
const BUILDINGS := {
	"railwayStation": [["yemen", "houthis"], "This country has no railway."],
	"stockExchange": [["afghanistan", "yemen", "houthis", "south_sudan", "north_korea"], "This country has no stock exchange."],
	"port": [LANDLOCKED, "Landlocked: this country has no coast."],
	"shipyard": [LANDLOCKED, "Landlocked: this country has no coast."],
	"offshoreRig": [LANDLOCKED, "Landlocked: this country has no coast."],
	"lighthouse": [LANDLOCKED, "Landlocked: this country has no coast."],
	"helipad": [["yemen", "houthis"], "No military helicopters in service."],
	"airfield": [["yemen", "south_sudan"], "No combat aircraft in service."],
	"forwardBase": [["yemen", "houthis"], "No aircraft in service that could use one."],
}

## A system without a model of its own looks like its nearest relative that has one: unit -> {name as in a file: file}.
## "*" is for every other name. Read by vehicle_models.gd and craft_models.gd after their own files.
const LOOKS := {
	"artillery": {"archer": "wheeledHowitzer__archer", "m109a4": "artillery__m109a5", "palmaria": "artillery__m109a5", "2s1_2s19_plz_45": "artillery__2s19_msta_s", "2s1": "artillery__2s1_gvozdika_d_30"},
	"wheeledHowitzer": {"ro_em": "artillery__roem", "k105a1": "artillery__k105a1", "sh_5": "artillery__sh_5_palmaria"},
	"towedHowitzer": {"m198": "towedHowitzer__m777", "kh_179": "towedHowitzer__kh179", "m114": "towedHowitzer__fh70", "*": "towedHowitzer__l118_light_gun"},
	"mlrs": {"bm_27": "mlrs__bm_30_smerch", "bm_21": "mlrs__bm_21_grad"},
	"himars": {"a200": "himars__pch_191"},
	"apc": {"btr_80": "apc__btr_82a", "btr_60": "apc__btr_60_mrap"},
	"ifv": {"bmp_1_bmp_2": "ifv__bmp_2", "bmp_1": "apc__bmp_1", "ypr_765": "apc__m113_fahd"},
	"reconVehicle": {"cobra_ii": "reconVehicle__hawkei", "vtlm_lince": "reconVehicle__hawkei", "*": "reconVehicle__fennek"},
	"directFire": {"centauro_ii": "reconVehicle__centauro_ii", "2s25": "directFire__harimau", "lav_ag": "directFire__badak", "ztl_11": "directFire__type_16_mcv"},
	"shortRangeSAM": {"k_sam_chunma": "shortRangeSAM__k31_chunma", "ozelot": "aaVehicle__fennek_swp", "crotale_shahine": "aaVehicle__avenger_shahine", "fm_90": "aaVehicle__crotale_ng", "vl_mica": "aaVehicle__crotale_ng", "*": "shortRangeSAM__pantsir_s"},
	"coastalASM": {"brahmos": "brahmos__brahmos_battery", "al_mandab": "coastalASM__ghader_coastal_battery", "*": "coastalASM__yj_62_coastal_battery"},
	"mineLayer": {"*": "mineLayer__engineer_minelayer"},
	"mineClearer": {"*": "mineClearer__mine_clearing_vehicle"},
	"recoveryVehicle": {"bts_5b": "recoveryVehicle__brem_1", "*": "recoveryVehicle__armoured_recovery_vehicle"},
	"jet": {"mig_29se": "jet__mig_29"},
	"gunship": {"mi_35": "gunship__mi_35p"},
	"attackJet": {"jh_7a": "attackJet__tornado_ids", "alpha_jet": "attackJet__l_159_alca"},
	"lightFighter": {"mig_29smt": "jet__mig_29", "mitsubishi_f_2": "jet__f_2a", "mig_21": "jet__f_7ni", "*": "lightFighter__fa_50"},
	"loiterer": {"ram_ii": "loiterer__warmate_3", "saetbyol": "loiterer__hero_120"},
	"navalHelicopter": {"sh_3d": "navalHelicopter__merlin_hm2", "sh_60f": "navalHelicopter__sh_60f_israel", "sh_16": "navalHelicopter__s_70b_seahawk", "z_9ec": "navalHelicopter__as565_panther"},
	"seaDrone": {"*": "seaDrone__sea_drone"},
	"submarine": {"ghadir_class": "submarine__fateh_class", "hangor": "submarine__type_039c"},
	"asFrigate": {"alvand": "asFrigate__moudge_class", "karel_doorman_class": "asFrigate__type_23", "ff_x": "asFrigate__fremm", "hetman_ivan_mazepa": "corvette__ada_class"},
	"destroyer": {"tf_2000": "asFrigate__istanbul_class"},
	"landingShip": {"nns_kada": "landingShip__bayraktar_class"},
	"missileBoat": {"hayabusa_class": "missileBoat__yoon_youngha_class", "*": "missileBoat__sa_ar_4_5"},
	"orca": {"ghost_shark": "orca__orca_xluuv"},
}

## The file (without its folder) of the nearest relative of unit `key` called `words` (a slug), or "".
static func look(key: String, words: String) -> String:
	var rows: Dictionary = LOOKS.get(key, {})
	while words != "":
		if rows.has(words): return rows[words]
		var cut := words.rfind("_")
		words = "" if cut < 0 else words.left(cut)
	return str(rows.get("*", ""))

static func arsenal(id: String) -> String:
	return str(ARSENAL.get(id, id))

static func arsenals(ids: Array) -> Array:
	return ids.map(func(id): return arsenal(id))

## Whether nation `id` has unit `key` by this review: 1 yes, -1 no, 0 when the older tables decide.
static func verdict(id: String, key: String) -> int:
	if id in LACKS.get(key, []): return -1
	if SHARED.has(key): return 1 if id in SHARED[key] else -1
	return 1 if FORCES.get(key, {}).has(id) or id in ALSO.get(key, []) else 0

## The operators of a role of force_catalog.gd: `rows` (id -> name) with this review's rows added and removed.
static func amend_force(key: String, rows: Dictionary) -> void:
	for id in FORCES.get(key, {}):
		if FORCES[key][id] != "": rows[id] = FORCES[key][id]
	for id in LACKS.get(key, []): rows.erase(id)

## national_variants.table(): its lists by arsenal id, with this review's rows.
static func amend(table: String, rows: Dictionary) -> void:
	match table:
		"only":
			for key in SHARED: rows[key] = arsenals(SHARED[key])
			for key in ALSO:
				if rows.has(key):
					for id in arsenals(ALSO[key]):
						if not id in rows[key]: rows[key].append(id)
			for key in LACKS:
				if rows.has(key): rows[key] = rows[key].filter(func(id): return not id in arsenals(LACKS[key]))
		"except":
			for key in SHARED: rows.erase(key)
			for key in LACKS:
				if not preload("res://scripts/national_variants.gd").ONLY.has(key) and not FORCES.has(key):
					rows[key] = rows.get(key, []) + arsenals(LACKS[key])
		"names":
			for key in NAMES:
				if not rows.has(key): rows[key] = {}
				for id in NAMES[key]: rows[key][arsenal(id)] = NAMES[key][id]

## Why nation `id` does not put up building `key` ("" when nothing here forbids it).
static func no_building(id: String, key: String) -> String:
	return str(BUILDINGS[key][1]) if BUILDINGS.has(key) and id in BUILDINGS[key][0] else ""

## Whether nation `id` has anything to develop through the Future Arsenal programme.
static func has_programme(id: String) -> bool:
	var catalog = load("res://scripts/arsenal_catalog.gd")
	for table in [catalog.UNIT_PROGRAMS, catalog.MISSILE_PROGRAMS, load("res://scripts/cbrn_data.gd").PROGRAMMES]:
		for key in table:
			if id in table[key]: return true
	return load("res://scripts/ai_weapons_data.gd").has_trial(id)

## The discoveries of this match (after every other table: modern_warfare.apply).
static func apply(w: Node) -> void:
	var d: Dictionary = w.map.research.discoveries
	var everyone: Array = Registry.column("id")
	for key in RESEARCH:
		if d.has(key): d[key].nation = arsenals(RESEARCH[key])
	for key in NOT_RESEARCHED:
		if not d.has(key): continue
		var out: Array = NOT_RESEARCHED[key]
		if key == "futureArsenal": out = everyone.filter(func(id): return not has_programme(id))
		var field = d[key].get("nation", "")
		var was: Array = field if field is Array else ([field] if str(field) != "" else arsenals(everyone))
		d[key].nation = was.filter(func(id): return not id in arsenals(out))
	# Nigeria builds its own patrol boats and runs a landing ship.
	if d.has("navalEngineering") and not "nigeria" in d.navalEngineering.nation: d.navalEngineering.nation.append("nigeria")
	fit(w)

## What the player's nation needs for a discovery, where the usual building or step does not exist in that country:
## without this it was offered discoveries that could never be finished.
static func fit(w: Node) -> void:
	var id: String = preload("res://scripts/factions.gd").identity(w, 0)
	var d: Dictionary = w.map.research.discoveries
	if not w.has_meta("real_nations_base"): w.set_meta("real_nations_base", {"d": d.duplicate(true), "u": w.unit_defs.duplicate(true)})
	var base: Dictionary = w.get_meta("real_nations_base")
	for key in ["microchips", "machineLearning", "aiRevolution", "fusionPower", "directedEnergy", "aiCounterDrone"]:
		if d.has(key):
			for field in ["name", "desc", "reqBuilding", "reqDiscovery"]:
				if base.d[key].has(field): d[key][field] = base.d[key][field]
	for key in ["seaDrone"]:
		if w.unit_defs.has(key): w.unit_defs[key].requires = base.u[key].get("requires", "")
	if id in IMPORTERS:
		if d.has("microchips"):
			d.microchips.merge({"name": "Imported Electronics", "reqBuilding": "market", "desc": "Chips and boards bought abroad: this country designs and makes none of its own. " + str(d.microchips.get("desc", ""))}, true)
		if d.has("machineLearning"): d.machineLearning.reqBuilding = "university"
	if d.has("aiRevolution") and not id in preload("res://scripts/national_industry.gd").CHIP_FAB: d.aiRevolution.reqBuilding = "aiDataCenter"
	# A fusion programme is civil physics: Germany and Japan run large ones and have no nuclear weapons.
	if d.has("fusionPower"):
		d.fusionPower.reqDiscovery = "microchips"
		d.fusionPower.reqBuilding = "university"
	if id == "turkiye" and d.has("directedEnergy"): d.directedEnergy.reqDiscovery = "guidedMunitions"
	if d.has("aiCounterDrone") and not preload("res://scripts/air_defence_systems.gd").has(id): d.aiCounterDrone.reqBuilding = "barracks"
	if id == "houthis" and w.unit_defs.has("seaDrone"): w.unit_defs.seaDrone.requires = "microchips"

## Why nation `id` can never finish discovery `key` in the player's seat ("" when it can): a step or a building that
## it does not have. `w` must hold that nation in seat 0.
static func dead_end(w: Node, key: String) -> String:
	var at := key
	for i in range(24):
		var def: Dictionary = w.research.def_of(at)
		if not w.research.shown(at) or preload("res://scripts/ai_data.gd").beyond(w, 0, at) != "": return at
		var building = def.get("reqBuilding")
		if building != null and str(building) != "" and not preload("res://scripts/national_variants.gd").builds(w, 0, str(building)): return "%s needs %s" % [at, building]
		var need = def.get("reqDiscovery")
		if need == null or str(need) == "": return ""
		at = str(need)
	return "loop"

## How many discoveries of the eras before `era` the player's nation can finish: an era never asks for more than most of them.
static func within_reach(w: Node, era: int) -> int:
	var n := 0
	for key in w.research.discoveries:
		if w.research.era_of(key) < era and dead_end(w, key) == "": n += 1
	return n

## A victory by technology asks for four discoveries of the Future Era (victory.gd). These nations have so many programmes
## of their own today; the others, player or rival, win in other ways. tools/real-nations-check.gd keeps the list true.
const TECH_POWERS := ["usa", "china", "russia", "uk", "france", "germany", "italy", "japan", "south_korea", "india", "israel"]

## What nation `id` has, develops and lacks, for the selection screen: {has, develops, lacks}, short lines.
static func facts(id: String) -> Dictionary:
	var out := {"has": [], "develops": [], "lacks": []}
	var NV = load("res://scripts/national_variants.gd")
	var catalog = load("res://scripts/arsenal_catalog.gd")
	var forces = load("res://scripts/force_catalog.gd")
	var industry = load("res://scripts/national_industry.gd")
	var space = load("res://scripts/space.gd")
	var who := arsenal(id)
	var say := func(key: String) -> String:
		if forces.ROLES.has(key): return str(forces.names(key).get(id, ""))
		return str(catalog.UNIT_NAMES.get(key, {}).get(id, NV.table("names").get(key, {}).get(who, "")))
	var put := func(place: String, label: String, name: String) -> void:
		out[place].append(label if name == "" else "%s: %s" % [label, name])
	put.call("has" if id in load("res://scripts/cbrn_data.gd").ids_for("nuke") else "lacks", "Nuclear weapons", "")
	put.call("has" if id in industry.REACTOR else "lacks", "Nuclear reactors", "")
	for row in [["Fighter jets", ["jet"]], ["Stealth aircraft", ["stealthFighter"]], ["Bombers", ["bomber"]], ["Attack helicopters", ["gunship"]], ["Aircraft carrier", ["carrier"]], ["Destroyers", ["destroyer"]],
			["Submarines", ["nuclearSub", "submarine"]], ["Air-defence missile batteries", ["samLauncher"]], ["Missile defence batteries", ["abmLauncher", "saudiThaad"]],
			["Attack drones", ["drone", "akinci", "loiterer", "wingman"]], ["Explosive sea drones", ["seaDrone"]], ["Sixth-generation fighter", ["sixthGen"]]]:
		var had := ""
		var fielded := false
		var coming := ""
		for key in row[1]:
			if id in catalog.UNIT_PROGRAMS.get(key, []): coming = say.call(key)
			elif key == "saudiThaad":
				if id == "saudi": fielded = true; had = "THAAD"
			elif key == "akinci":
				if id == "turkiye": fielded = true
			elif NV.fields(key, who):
				fielded = true
				if had == "" or key == "submarine": had = " / ".join(PackedStringArray([had, say.call(key)].filter(func(name): return name != "")))
		if row[1][0] == "drone" and id in catalog.ISR: put.call("has", "Surveillance drones (unarmed)", say.call("drone"))
		elif fielded: put.call("has", row[0], had)
		elif coming != "": put.call("develops", row[0], coming)
		elif row[1][0] != "sixthGen": put.call("lacks", row[0], "")
	for row in [["Ballistic missiles", "ballistic"], ["Cruise missiles", "cruise"], ["Hypersonic missiles", "hypersonic"]]:
		var name: String = str(catalog.MISSILES[row[1]].get(id, ""))
		if name == "" and row[1] == "ballistic": name = str(catalog.MISSILES.tactical.get(id, "M20" if id == "ethiopia" else ""))
		if name == "": put.call("lacks", row[0], "")
		else: put.call("develops" if id in catalog.MISSILE_PROGRAMS.get(row[1], []) else "has", row[0], name)
	put.call("has" if id in space.LAUNCHERS else "lacks", "Own space launches", "")
	if id in space.NO_SPACE: put.call("lacks", "Satellites", "")
	put.call("has" if id in industry.CHIP_FAB else "lacks", "Chip factories", "")
	var ai_data = load("res://scripts/ai_data.gd")
	var ai_weapons = load("res://scripts/ai_weapons_data.gd")
	var ai_limit := int(ai_data.entry(id).ceiling)
	if ai_limit >= ai_data.NEEDS.militaryAI: put.call("has", "Artificial intelligence industry", "level %d of 5 at most, on %s" % [ai_limit, load("res://scripts/ai_industry.gd").model_name(id)])
	elif ai_limit >= 1: put.call("has", "Civil artificial intelligence", "level %d of 5 at most" % ai_limit)
	else: put.call("lacks", "Artificial intelligence", "")
	var in_service: Array = ai_weapons.names(id, ["own", "bought"])
	if in_service.is_empty(): put.call("lacks", "Weapons with AI in service", "")
	else: put.call("has", "Weapons with AI", ", ".join(PackedStringArray(in_service)))
	var on_trial: Array = ai_weapons.names(id, ["trial"])
	if not on_trial.is_empty(): put.call("develops", "Weapons with AI", ", ".join(PackedStringArray(on_trial)))
	if id in FUSION: put.call("develops", "Fusion power", "")
	if id in LANDLOCKED: put.call("lacks", "A coast, ports and a navy", "")
	return out

extends RefCounted
## Evidence and dates belong in native/ARSENAL-RESEARCH-2026-10-06.md.
## Operational equipment and playable future programmes are distinct. Existing
## unit/missile keys remain stable for saves; names and access belong to operators.
const Factions := preload("res://scripts/factions.gd")
const PROGRAM := "futureArsenal"
const UNIT_PROGRAMS := {
	"raider": ["usa"],
	"stealthFighter": ["india", "turkiye"],
	"sixthGen": ["usa", "china", "germany", "france", "uk", "japan", "italy"],
	"wingman": ["usa", "china", "germany", "france", "uk", "japan", "australia", "turkiye", "south_korea", "india", "russia", "italy", "netherlands"],   # real_nations.UNCREWED_WINGMEN
	"railgunShip": ["china", "japan"], "orca": ["usa", "china"],   # Australia's Ghost Shark entered service in April 2026
	"laserAD": ["usa", "china", "germany", "france", "russia", "india", "japan", "turkiye"],
	"hpmVehicle": ["china", "japan"],
	"abmLauncher": ["uk", "india"],
	# On order, chosen or being built, none in service (real_nations.gd, 2026-12-28).
	"samLauncher": ["iraq", "brazil"], "destroyer": ["turkiye"], "asFrigate": ["usa", "ukraine"],
	"combatUGV": ["germany", "uk"], "logisticsUGV": ["germany", "uk"],
}
const UNIT_NAMES := {
	"tank": {"germany": "Leopard 2A7V", "france": "Leclerc XLR", "india": "Arjun Mk1"},
	"gunship": {"china": "Z-10"},
	"samLauncher": {"india": "Akash", "iraq": "Cheongung II (procurement programme)"},
	"jet": {"indonesia": "Rafale / F-16", "pakistan": "J-10C / JF-17 / F-16"},
	"submarine": {"germany": "Type 212A"},
	"drone": {"india": "Heron ISR", "pakistan": "Shahpar II / Burraq"},
	"abmLauncher": {"uk": "Sea Viper Evolution programme", "south_korea": "Patriot PAC-3"},
	"sixthGen": {"germany": "FCAS programme", "france": "SCAF / FCAS programme", "uk": "GCAP programme", "japan": "GCAP programme"},
	"wingman": {"usa": "FQ-42 Vengeance", "australia": "MQ-28 Ghost Bat", "turkiye": "Bayraktar Kizilelma", "south_korea": "LOWUS", "india": "CATS Warrior", "russia": "S-70 Okhotnik-B"},
	"corvette": {"uk": "Type 23 frigate", "brazil": "Tamandare frigate"},
	"destroyer": {"russia": "Udaloy-class", "north_korea": "Choe Hyon-class"},
	"gunboat": {"ukraine": "Island-class patrol boat", "iraq": "Patrol boat"},
	"atgmTeam": {"afghanistan": "Anti-armour rocket team"},
}
const ISR := ["germany", "india", "japan", "brazil"]
## Positive evidence for conventional missile families. Aircraft/ships are
## required where a national variant is air/sea launched. Lack of a record does
## not manufacture an arsenal for a new country. Custom nations supply missiles.
const MISSILES := {
	"tactical": {"usa": "PrSM", "china": "DF-15 / DF-16", "russia": "Iskander-M", "iran": "Fateh-110", "south_korea": "Hyunmoo-2", "ukraine": "ATACMS", "pakistan": "Fatah-1", "turkiye": "Bora", "israel": "LORA", "india": "Pralay", "north_korea": "KN-23", "indonesia": "KHAN", "houthis": "Burkan / Zulfiqar"},
	"ballistic": {"usa": "PrSM", "china": "DF-21 / DF-26", "russia": "Iskander-M", "iran": "Qiam / Sejjil", "india": "Agni", "south_korea": "Hyunmoo-2", "saudi": "DF-3", "egypt": "Scud-B / Scud-C", "pakistan": "Shaheen", "turkiye": "Bora", "israel": "LORA", "north_korea": "Hwasong", "houthis": "Toufan / Palestine-2"},
	"cruise": {"usa": "Tomahawk", "china": "CJ-10", "russia": "Kalibr", "iran": "Soumar / Hoveyzeh", "germany": "Taurus KEPD 350", "italy": "Storm Shadow", "france": "SCALP / MdCN", "uk": "Storm Shadow / Tomahawk", "india": "BrahMos", "south_korea": "Hyunmoo-3", "pakistan": "Babur", "israel": "Delilah", "turkiye": "SOM", "ukraine": "FP-5 Flamingo / Long Neptune", "australia": "Tomahawk", "japan": "Tomahawk", "netherlands": "Tomahawk", "saudi": "Storm Shadow", "north_korea": "Hwasal", "houthis": "Quds-4"},
	"antiShip": {"usa": "Naval Strike Missile / Harpoon", "china": "YJ-12B / YJ-18", "russia": "Oniks", "iran": "Noor", "germany": "RBS15 Mk3", "italy": "Otomat / Teseo", "netherlands": "Harpoon", "france": "Exocet", "uk": "Naval Strike Missile", "india": "BrahMos", "japan": "Type 25 SSM", "south_korea": "Haeseong", "saudi": "Harpoon / Exocet", "brazil": "Exocet", "indonesia": "Exocet / C-705", "ukraine": "Neptune", "north_korea": "Kumsong-3", "egypt": "Harpoon / Exocet", "australia": "Naval Strike Missile", "pakistan": "Zarb / Harbah", "israel": "Gabriel", "turkiye": "Atmaca", "houthis": "Asef / Tankil"},
	"hypersonic": {"usa": "Dark Eagle", "china": "DF-17", "russia": "Kinzhal / Zircon", "india": "Long-range hypersonic programme", "iran": "Fattah (claimed capability)", "japan": "HVGP (initial deployment)", "north_korea": "Hwasong-11Ma"},
	"cluster": {"usa": "ATACMS cluster variant", "russia": "Iskander cluster variant", "ukraine": "ATACMS cluster variant", "china": "Tactical cluster variant", "iran": "Khorramshahr cluster warhead"},
	"bunkerMissile": {"usa": "Tomahawk penetrator", "russia": "Kh-101 penetrator", "germany": "Taurus penetrator", "italy": "Storm Shadow penetrator", "france": "SCALP penetrator", "uk": "Storm Shadow penetrator", "turkiye": "SOM-B2", "south_korea": "Hyunmoo-5"},
	"antiRadar": {"usa": "AGM-88 HARM", "germany": "AGM-88 HARM", "italy": "AGM-88 HARM", "russia": "Kh-31P", "china": "YJ-91", "india": "Rudram", "israel": "AGM-88 HARM", "uk": "Anti-radiation missile programme", "ukraine": "AGM-88 HARM", "australia": "AGM-88E AARGM", "south_korea": "AGM-88 HARM", "turkiye": "AGM-88 HARM", "saudi": "ALARM", "pakistan": "MAR-1"},
	"thermobaricMissile": {"russia": "Thermobaric rocket payload"},
}
const MISSILE_PROGRAMS := {"hypersonic": ["india", "iran", "north_korea"], "antiRadar": ["uk"]}
const AIR := {"antiRadar": ["usa", "germany", "italy", "russia", "china", "india", "israel", "uk", "ukraine", "australia", "south_korea", "turkiye", "saudi", "pakistan"], "bunkerMissile": ["russia", "germany", "italy", "france", "uk", "turkiye"], "cruise": ["turkiye", "israel", "germany", "italy", "saudi"], "tacticalNuke": ["usa", "france"], "bunkerBuster": ["usa"], "tsarBomba": ["russia"], "nuclearCruise": ["usa", "russia", "france"]}
const SEA := {"cruise": ["uk", "france", "russia", "australia", "japan", "netherlands"], "nuke": ["uk", "france"], "tacticalNuke": ["uk"], "mirv": ["uk", "france"], "hydrogenBomb": ["uk", "france"], "nuclearEmp": ["uk", "france"], "nuclearCruise": ["israel"]}

static func programme_done(w: Node, owner: int) -> bool:
	if owner == 0:
		return w.research != null and w.research.done(PROGRAM)
	if w.ai != null:
		for n in w.ai.nations:
			if int(n.id) == owner:
				return float(n.get("tech", 0.0)) >= 10.0
	return false

static func unit_programme(w: Node, owner: int, key: String) -> bool:
	return Factions.identity(w, owner) in UNIT_PROGRAMS.get(key, [])

static func unit_blocked(w: Node, owner: int, key: String) -> String:
	return "Needs Future Arsenal programme" if unit_programme(w, owner, key) and not programme_done(w, owner) else ""

static func unit_status(w: Node, owner: int, key: String) -> String:
	if unit_programme(w, owner, key): return "development / trials"
	var id: String = Factions.identity(w, owner)
	if id in {"jet": ["south_korea"], "tank": ["turkiye"], "laserAD": ["israel"], "destroyer": ["north_korea"]}.get(key, []):
		return "initial delivery"
	return "operational category"

static func missile_name(w: Node, owner: int, key: String) -> String:
	if w.map.nations[owner].get("missile_names", {}).has(key):
		return str(w.map.nations[owner].missile_names[key])
	return str(MISSILES.get(key, {}).get(Factions.identity(w, owner), w.map.missiles.types.get(key, {}).get("generic", key)))

static func missile_blocked(w: Node, owner: int, key: String) -> String:
	var n: Dictionary = w.map.nations[owner]
	var id: String = Factions.identity(w, owner)
	if MISSILES.has(key):
		if n.has("missiles"):
			if not key in n.missiles:
				return "Not fielded by this nation"
		elif not MISSILES[key].has(id):
			return "Not fielded by this nation"
	if id in MISSILE_PROGRAMS.get(key, []) and not programme_done(w, owner):
		return "Needs Future Arsenal programme"
	return ""

##
## Two rules (STRATEGIC-2027-01-01.md). An ordinary missile leaves from any place that can launch: a silo, a warship, a strike
## aircraft (not a ballistic one, too heavy), and the short-ranged ones from a rocket launcher in the field too ("field").
## A strategic one, nuclear or hypersonic, leaves only from where it lies: its base, or a launcher it was moved to ("guarded").
const ANYWHERE := {"cruise": "anywhere", "emp": "anywhere", "antiShip": "anywhere", "ballistic": "ground_or_sea", "tactical": "field", "cluster": "field", "hypersonic": "guarded"}

static func platform_kind(w: Node, owner: int, key: String) -> String:
	var n: Dictionary = w.map.nations[owner]
	if n.get("missile_platforms", {}).has(key):
		return str(n.missile_platforms[key])
	if ANYWHERE.has(key): return ANYWHERE[key]
	var id: String = Factions.identity(w, owner)
	if key == "poseidon": return "sub"
	if key == "riotAgent": return "drone"
	if id in AIR.get(key, []): return "air"
	if id in SEA.get(key, []): return "sea"
	if key in ["nuke", "mirv", "hydrogenBomb", "nuclearEmp"]: return "strategic"
	return "ground"

static func apply(w: Node) -> void:
	var d: Dictionary = w.map.research.discoveries
	d[PROGRAM] = {"name": "Future Arsenal", "branch": "strategic", "era": 5, "cost": 2800, "fx": {PROGRAM: 1.0}, "desc": "Develop trial systems and assessed strategic programmes. This is a hypothetical future capability, not confirmation of an operational arsenal."}
	if d.has("nextGenAbrams"):
		d.nextGenAbrams.era = 5
		d.nextGenAbrams.reqDiscovery = PROGRAM
		d.nextGenAbrams.desc = "Future M1E3 programme. Performance gains and built-in protection are game balance, not confirmed production specifications."
	for key in ["sixthGeneration", "railguns", "unmannedSubmarines", "glidePhaseInterceptor"]:
		if d.has(key):
			d[key].era = 5
			d[key].desc = "Future programme / trials. " + str(d[key].desc)
	d.enhancedRadiation.era = 5
	d.enhancedRadiation.reqDiscovery = PROGRAM
	d.thermonuclear.desc = "Thermonuclear payloads for eligible nuclear states. Historical and trial delivery systems also require Future Arsenal."
	# Explicit future-country research declarations extend country-specific gates.
	for n in w.map.nations:
		for key in n.get("research", []):
			if d.has(key) and d[key].has("nation"):
				var owners: Array = d[key].nation.duplicate() if d[key].nation is Array else [d[key].nation]
				var arsenal: String = {"usa": "blue", "china": "red", "germany": "green", "iran": "gold"}.get(str(n.get("id", "")), str(n.get("id", "")))
				if not arsenal in owners: owners.append(arsenal)
				d[key].nation = owners
	if d.has("sixthGeneration"):
		d.sixthGeneration.nation = ["blue", "red", "green", "uk", "japan", "france", "italy"]
	d.fibreOpticDrones.nation = ["russia", "ukraine"]
	d.fibreOpticDrones.desc = "Fibre-optic FPV control for Russian and Ukrainian teams: resistant to radio jamming; the tether constrains use."
	for key in UNIT_NAMES:
		if w.unit_defs.has(key):
			w.unit_defs[key].generic = w.unit_defs[key].get("generic", w.unit_defs[key].name)
	for key in UNIT_PROGRAMS:
		if w.unit_defs.has(key):
			w.unit_defs[key].status = unit_status(w, 0, key)
			if id_for_player(w) in UNIT_PROGRAMS[key]:
				w.unit_defs[key].desc = "Future programme / trials. " + str(w.unit_defs[key].desc)
	for key in ["atgmTeam", "manpads", "laserAD", "abmLauncher", "submarine", "corvette", "destroyer"]:
		if not w.unit_defs.has(key): continue
		match key:
			"atgmTeam": w.unit_defs[key].desc = "Anti-armour team. Guidance differs by national system; combat values are game balance."
			"manpads": w.unit_defs[key].desc = "Infantry air defence: shoulder-launched or tripod-mounted according to the national system."
			"laserAD": w.unit_defs[key].desc = "Directed-energy air defence. Most national systems are programmes or trials; Iron Beam has initial operational delivery. Interception values are game balance."
			"abmLauncher": w.unit_defs[key].desc = "National missile defence system. Real systems defend different altitude and threat classes; displayed interception chances are game balance."
			"submarine": w.unit_defs[key].desc = "Attack submarine. Nuclear propulsion does not mean nuclear weapons."
			"corvette": w.unit_defs[key].desc = "Surface combatant: corvette or frigate according to the national class."
			"destroyer": w.unit_defs[key].desc = "Large missile combatant: destroyer, or missile frigate for nations using that class."
	var id: String = Factions.identity(w, 0)
	for key in UNIT_NAMES:
		if w.unit_defs.has(key) and UNIT_NAMES[key].has(id):
			w.unit_defs[key].name = UNIT_NAMES[key][id]
	if w.unit_defs.has("drone") and id in ISR:
		w.unit_defs.drone.desc = "Unarmed ISR aircraft: reconnaissance only. No attack payload is credited to this national variant."
	if w.unit_defs.has("wingman"):
		w.unit_defs.wingman.nation = preload("res://scripts/real_nations.gd").arsenals(UNIT_PROGRAMS.wingman)
	if w.unit_defs.has("samLauncher") and id in UNIT_PROGRAMS.samLauncher:
		w.unit_defs.samLauncher.desc = "Procurement programme; delivery and operational readiness unconfirmed. Unlock through Future Arsenal."
	if w.unit_defs.has("jet") and id == "south_korea":
		w.unit_defs.jet.desc = "F-15K fleet with initial KF-21 deliveries. The first KF-21 block emphasises air combat; shared strike values are game balance."
	for key in MISSILES:
		if not w.map.missiles.types.has(key): continue
		var row: Dictionary = w.map.missiles.types[key]
		row.generic = row.name
		row.nation = preload("res://scripts/cbrn_data.gd").arsenal_ids(MISSILES[key].keys())
		if MISSILES[key].has(id): row.name = MISSILES[key][id]
		row.desc = "National missile family. Launch platform: %s. %s%s" % [platform_kind(w, 0, key), "Future programme / assessed capability. " if id in MISSILE_PROGRAMS.get(key, []) else "", str(row.desc)]
	for key in ["tsarBomba", "neutronBomb", "burevestnik", "poseidon", "nuclearAsat", "emp", "chemical", "chlorine", "incapacitant", "anthrax", "bioweapon"]:
		if w.map.missiles.types.has(key):
			w.map.missiles.types[key].desc = "Future / historical or assessed programme; not a verified operational payload inventory. " + str(w.map.missiles.types[key].desc)
	if w.map.missiles.types.has("bunkerBuster"):
		w.map.missiles.types.bunkerBuster.name = "B61-11 gravity bomb"
		w.map.missiles.types.bunkerBuster.desc = "Nuclear earth-penetrating gravity bomb. Requires a bomber or strike aircraft; not a silo-launched missile."
	w.map.missiles.types.poseidon.desc = "Future Russian underwater weapon programme. Requires a strategic submarine and a coastal target. Blast and wave effects are game balance."
	w.map.missiles.types.burevestnik.desc = "Future nuclear-powered cruise programme. The radioactive trail is a game effect; design and performance remain unverified."
	w.map.missiles.types.neutronBomb.desc = "Historical enhanced-radiation concept, recreated through future research. Relative damage to crews and buildings is a game abstraction."
	w.map.missiles.types.riotAgent.desc = "CS/CN riot agents. Their use in warfare is prohibited. Chloropicrin is a chemical warfare agent, not a riot agent."
	var own: Dictionary = w.map.nations[0]
	for key in own.get("unit_names", {}):
		if w.unit_defs.has(key): w.unit_defs[key].name = str(own.unit_names[key])
	for key in own.get("missile_names", {}):
		if w.map.missiles.types.has(key): w.map.missiles.types[key].name = str(own.missile_names[key])
	w.map.buildingDefs.missileSilo.desc = "Builds national conventional missiles. Ground-launched weapons fire from here; aircraft and ships need their own platforms."
	w.map.buildingDefs.strategicComplex.desc = "Assembles and stores national nuclear payloads. The payload decides the launcher: aircraft, submarine or ground."

static func id_for_player(w: Node) -> String:
	return Factions.identity(w, 0)

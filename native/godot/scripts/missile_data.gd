extends RefCounted
## What every guided weapon of the game is in life: how far it reaches (km), how fast it flies (m/s) and by what kind of path.
## Sources, estimates and the reasons: native/MISSILES-2026-12-26.md. Kilometres become game metres in real_scale.gd only.
##
##   MISSILES      what is launched from silos, ships and aircraft (missiles.gd), nation by nation
##   UNITS         the reach of units whose weapon is a missile, a rocket or a gun with a range of some kilometres or more
##   AIR           how far fighters reach an aircraft (their reach against the ground is in UNITS)
##   DEFENCE       interceptors: speed, rounds in a salvo, rounds ready to fire
const Scale := preload("res://scripts/real_scale.gd")
const INTERCONTINENTAL := 5500.0   # km: from here on a missile reaches anywhere on any map

## path: cruise (low, over the lie of the land), skim (a few metres over the sea), fast (supersonic: high, then a dive),
##   loft (up and over onto a radar), quasi (a flat ballistic path that weaves in the dive: Iskander, ATACMS),
##   ballistic (a high arc out of the atmosphere, the warhead alone comes down), glide (boosted, then a hypersonic glide
##   that turns as it goes), lob (a short rocket)
## km: "" for any other nation. at: a nation whose weapon of this name is of another kind, {path, mps}.
const MISSILES := {
	"tactical": {"path": "quasi", "mps": 1500.0, "km": {"": 300.0, "usa": 500.0, "china": 800.0, "russia": 500.0, "iran": 300.0, "south_korea": 500.0,
		"ukraine": 300.0, "pakistan": 140.0, "turkiye": 280.0, "israel": 400.0, "india": 500.0, "north_korea": 690.0, "houthis": 1000.0, "indonesia": 280.0}},
	"ballistic": {"path": "ballistic", "mps": 2500.0, "km": {"": 1000.0, "usa": 500.0, "china": 2150.0, "russia": 500.0, "iran": 2000.0, "india": 2000.0,
		"south_korea": 500.0, "saudi": 2650.0, "pakistan": 1500.0, "turkiye": 280.0, "israel": 400.0, "north_korea": 1300.0, "houthis": 1800.0, "egypt": 500.0},
		"at": {"usa": ["quasi", 1500.0], "russia": ["quasi", 1800.0], "south_korea": ["quasi", 1500.0], "turkiye": ["quasi", 1500.0], "israel": ["quasi", 1500.0]}},
	"cruise": {"path": "cruise", "mps": 245.0, "km": {"": 500.0, "usa": 1600.0, "china": 1500.0, "russia": 1500.0, "iran": 1350.0, "germany": 500.0, "italy": 250.0,
		"france": 1000.0, "uk": 1600.0, "india": 450.0, "south_korea": 1000.0, "pakistan": 700.0, "israel": 250.0, "turkiye": 250.0, "ukraine": 1000.0, "australia": 1600.0, "japan": 1600.0, "netherlands": 1600.0, "saudi": 250.0,
		"north_korea": 1500.0, "houthis": 1350.0}, "at": {"india": ["fast", 950.0]}},
	"antiShip": {"path": "skim", "mps": 290.0, "km": {"": 180.0, "usa": 185.0, "china": 400.0, "russia": 300.0, "iran": 120.0, "germany": 200.0, "italy": 180.0,
		"netherlands": 140.0, "france": 180.0, "uk": 185.0, "india": 450.0, "japan": 1000.0, "south_korea": 180.0, "saudi": 140.0, "ukraine": 300.0,
		"north_korea": 200.0, "egypt": 140.0, "australia": 185.0}, "at": {"china": ["fast", 900.0], "russia": ["fast", 850.0], "india": ["fast", 950.0]}},
	"hypersonic": {"path": "glide", "mps": 2400.0, "km": {"": 1000.0, "usa": 2775.0, "china": 2000.0, "russia": 1000.0, "india": 1500.0, "iran": 1400.0, "japan": 500.0, "north_korea": 600.0},
		"at": {"russia": ["quasi", 1900.0]}},
	"cluster": {"path": "quasi", "mps": 1300.0, "km": {"": 165.0, "usa": 300.0, "ukraine": 165.0, "russia": 500.0, "china": 600.0, "iran": 2000.0}},
	"emp": {"path": "cruise", "mps": 245.0, "km": {"": 700.0}},
	"bunkerMissile": {"path": "cruise", "mps": 245.0, "km": {"": 500.0, "usa": 1600.0, "russia": 2500.0, "germany": 500.0, "italy": 250.0, "france": 250.0, "uk": 250.0, "turkiye": 250.0, "south_korea": 600.0},
		"at": {"south_korea": ["ballistic", 2500.0]}},
	"thermobaricMissile": {"path": "lob", "mps": 900.0, "km": {"": 90.0}},
	"antiRadar": {"path": "loft", "mps": 700.0, "km": {"": 110.0, "usa": 148.0, "germany": 148.0, "italy": 148.0, "israel": 148.0, "ukraine": 148.0, "india": 150.0, "uk": 140.0, "australia": 148.0, "south_korea": 148.0, "turkiye": 148.0, "saudi": 93.0, "pakistan": 60.0}},
	"df17": {"path": "glide", "mps": 2400.0, "km": {"": 2000.0}},
	"brahmos": {"path": "fast", "mps": 950.0, "km": {"": 450.0}},
	# Nuclear: how they fly is nuclear_ops.gd's and nuclear_fx.gd's; here only how far.
	"nuke": {"km": {"": 10000.0, "pakistan": 2750.0, "israel": 4800.0, "india": 5500.0}},
	"mirv": {"km": {"": 10000.0}}, "mirvWarhead": {"km": {"": 10000.0}}, "hydrogenBomb": {"km": {"": 10000.0, "pakistan": 2750.0, "israel": 4800.0}}, "nuclearEmp": {"km": {"": 10000.0}},
	"nuclearGlide": {"km": {"": 6000.0}}, "burevestnik": {"km": {"": 14000.0}, "mps": 270.0}, "poseidon": {"km": {"": 10000.0}},
	"nuclearCruise": {"km": {"": 2500.0, "france": 500.0, "israel": 1500.0}, "mps": 245.0},
	"tacticalNuke": {"km": {"": 500.0, "pakistan": 70.0, "france": 500.0}}, "neutronBomb": {"km": {"": 130.0}},
	# Shells of a chemical, biological or radiological agent ride the nation's short-range rockets.
	"dirtyBomb": {"path": "quasi", "mps": 1300.0, "km": {"": 300.0}}, "chemical": {"path": "quasi", "mps": 1300.0, "km": {"": 300.0}},
	"chlorine": {"path": "lob", "mps": 800.0, "km": {"": 120.0}}, "riotAgent": {"path": "lob", "mps": 300.0, "km": {"": 40.0}},
	"incapacitant": {"path": "quasi", "mps": 1300.0, "km": {"": 300.0}}, "anthrax": {"path": "quasi", "mps": 1300.0, "km": {"": 300.0}}, "bioweapon": {"path": "quasi", "mps": 1300.0, "km": {"": 300.0}},
}
## Dropped, not fired: the aircraft must fly over its target (missiles.gd AIR_RELEASE_RANGE).
const GRAVITY := ["bunkerBuster", "tsarBomba"]

## The winged bomb of each nation's fighters, km: SDB, Spice 1000, UMPK, AASM, LS-6, KGK, SAAW, KGGB, JDAM-ER (RANGES-2026-12-29.md:
## which are looked up and which are estimates). Without one a guided bomb falls some 25 km from where it was let go.
const STAND_OFF := {"": 25.0, "usa": 110.0, "israel": 100.0, "turkiye": 110.0, "india": 100.0, "south_korea": 100.0, "australia": 72.0, "ukraine": 72.0, "russia": 60.0, "china": 60.0,
	"france": 60.0, "pakistan": 60.0, "saudi": 110.0, "netherlands": 110.0, "italy": 110.0, "japan": 25.0}

## Reach on the ground and at sea, km. Under about 4 km the hand-set ranges stand.
const UNITS := {
	# Rockets and guns (rocket-assisted shells reach 40 km and more; the common shell does not).
	"mlrs": {"": 45.0, "russia": 90.0, "china": 130.0, "iraq": 20.0, "syria": 20.0, "afghanistan": 20.0, "egypt": 20.0, "ethiopia": 20.0, "sudan": 20.0, "turkiye": 40.0, "israel": 45.0, "india": 45.0},
	"himars": {"": 90.0, "china": 280.0, "germany": 150.0, "iran": 120.0, "russia": 120.0, "india": 75.0, "turkiye": 70.0, "israel": 150.0, "south_korea": 80.0, "north_korea": 380.0, "pakistan": 250.0},
	"heavyRocket": {"": 90.0}, "tos1a": {"": 10.0}, "mortarTeam": {"": 7.0},
	"df17": {"": 2000.0}, "brahmos": {"": 450.0}, "shahedLauncher": {"": 1500.0},
	"coastalASM": {"": 185.0, "russia": 300.0, "ukraine": 300.0, "japan": 200.0, "china": 280.0, "iran": 200.0},
	"destroyer": {"": 24.0}, "corvette": {"": 15.0}, "railgunShip": {"": 100.0}, "aegisCruiser": {"": 140.0}, "type45": {"": 120.0},
	"missileBoat": {"": 140.0}, "kcr60": {"": 200.0}, "asFrigate": {"": 140.0},
	"submarine": {"": 40.0}, "nuclearSub": {"": 40.0}, "orca": {"": 20.0},
	"fpvTeam": {"": 15.0}, "shaheenDrone": {"": 15.0}, "coastalDrone": {"": 20.0},
	# Air defence.
	"manpads": {"": 5.5, "uk": 7.0, "russia": 6.5, "ukraine": 6.0, "australia": 8.0, "brazil": 8.0, "afghanistan": 4.0, "sudan": 4.0, "south_sudan": 4.0, "yemen": 4.0},
	"aaVehicle": {"": 8.0, "russia": 20.0, "iraq": 20.0, "ethiopia": 20.0, "israel": 70.0, "india": 8.0, "ukraine": 5.5, "germany": 5.5, "brazil": 5.5,
		"saudi": 11.0, "pakistan": 40.0, "iran": 4.0, "nigeria": 4.0, "afghanistan": 4.0, "yemen": 4.0, "sudan": 4.0, "south_sudan": 4.0},
	"shortRangeSAM": {"": 12.0}, "irisT": {"": 40.0}, "laserAD": {"": 8.0, "israel": 10.0},
	"samLauncher": {"": 50.0, "usa": 160.0, "germany": 160.0, "netherlands": 160.0, "saudi": 160.0, "ukraine": 160.0, "china": 260.0, "russia": 250.0, "iran": 200.0, "india": 30.0,
		"japan": 50.0, "turkiye": 25.0, "israel": 250.0, "uk": 25.0, "south_korea": 40.0, "brazil": 8.0, "indonesia": 30.0, "north_korea": 150.0, "egypt": 200.0,
		"australia": 30.0, "pakistan": 125.0, "ethiopia": 28.0, "france": 120.0, "italy": 120.0},
	# Aircraft against the ground: a guided bomb or a missile released from a distance. Nations with a winged bomb let it go
	# from much farther off (STAND_OFF).
	"jet": STAND_OFF, "lightFighter": STAND_OFF, "jf17": {"": 60.0}, "stealthFighter": STAND_OFF, "raptor": {"": 110.0}, "sixthGen": {"": 110.0}, "wingman": {"": 25.0},
	"carrierJet": STAND_OFF, "carrierDrone": {"": 15.0}, "attackJet": {"": 15.0}, "superTucano": {"": 8.0}, "ewJet": {"": 25.0},
	"drone": {"": 8.0}, "akinci": {"": 15.0}, "gunship": {"": 8.0}, "helicopter": {"": 5.0}, "navalHelicopter": {"": 25.0}, "maritimePatrol": {"": 30.0},
}
## An aircraft's reach against another aircraft, km.
const AIR := {
	"jet": {"": 100.0, "usa": 160.0, "china": 200.0, "russia": 110.0, "germany": 200.0, "uk": 200.0, "france": 200.0, "italy": 200.0, "brazil": 200.0, "indonesia": 145.0, "egypt": 80.0,
		"iran": 60.0, "north_korea": 50.0, "nigeria": 15.0, "sudan": 60.0, "iraq": 60.0, "pakistan": 145.0},
	"lightFighter": {"": 100.0, "usa": 160.0}, "jf17": {"": 145.0},
	"stealthFighter": {"": 160.0, "china": 200.0, "russia": 190.0}, "raptor": {"": 160.0}, "sixthGen": {"": 260.0}, "wingman": {"": 160.0}, "carrierJet": {"": 160.0},
	"attackJet": {"": 18.0}, "superTucano": {"": 10.0}, "gunship": {"": 5.0}, "ewJet": {"": 160.0},
}
## Units that fire on what they see near them, not on whatever is in reach: their crews wait for an order beyond this.
const WATCH := {"df17": 125.0, "brahmos": 125.0, "shahedLauncher": 104.0, "himars": 100.0, "mlrs": 90.0, "coastalASM": 110.0, "missileBoat": 90.0, "asFrigate": 90.0, "aegisCruiser": 110.0, "kcr60": 90.0}

## Ground-based air defence: km against aircraft and high fliers, km against a ballistic warhead (a battery defends what is
## near it: the warhead comes down on it at 2 km/s), metres a second of its interceptor, rounds ready on its launchers.
const SITES := {
	"usa": [160.0, 60.0, 1700.0, 16], "china": [260.0, 40.0, 1900.0, 16], "russia": [250.0, 60.0, 2000.0, 16], "iran": [200.0, 35.0, 1600.0, 12],
	"india": [250.0, 60.0, 2000.0, 16], "japan": [160.0, 50.0, 1700.0, 16], "turkiye": [250.0, 60.0, 2000.0, 12], "israel": [250.0, 100.0, 2000.0, 60],
	"germany": [40.0, 15.0, 1000.0, 24], "france": [150.0, 60.0, 1500.0, 16], "italy": [120.0, 35.0, 1400.0, 16], "netherlands": [160.0, 60.0, 1700.0, 16],
	"uk": [25.0, 10.0, 1000.0, 24], "south_korea": [160.0, 40.0, 1700.0, 16], "saudi": [160.0, 60.0, 1700.0, 16], "brazil": [8.0, 5.0, 900.0, 12],
	"indonesia": [30.0, 10.0, 1300.0, 18], "ukraine": [160.0, 45.0, 1700.0, 12], "north_korea": [150.0, 20.0, 1500.0, 8], "egypt": [200.0, 40.0, 1900.0, 12],
	"australia": [30.0, 10.0, 1300.0, 24], "pakistan": [125.0, 25.0, 1600.0, 12], "iraq": [20.0, 5.0, 1200.0, 12], "ethiopia": [28.0, 5.0, 1000.0, 8],
	"sudan": [28.0, 5.0, 1000.0, 4], "houthis": [100.0, 5.0, 250.0, 6],
}
## The mobile ones: [km, km against ballistic, m/s, rounds ready, seconds to put one round back].
const DEFENCE := {
	"samSite": [50.0, 20.0, 1400.0, 16, 5.0],
	"samLauncher": [0.0, 35.0, 1500.0, 8, 7.0],           # (its km are its range: UNITS)
	"irisT": [40.0, 15.0, 1000.0, 8, 6.0],
	"laserAD": [8.0, 0.0, 0.0, 0, 0.0],                   # as long as there is power
	"abmLauncher": [200.0, 200.0, 2800.0, 16, 12.0],   # (a pair of launchers, eight rounds on each)
	"saudiThaad": [200.0, 200.0, 2800.0, 16, 12.0],
	"aegisCruiser": [170.0, 900.0, 3000.0, 24, 10.0],     # SM-6 low, SM-3 in space
	"type45": [120.0, 60.0, 1400.0, 24, 10.0],
	"railgunShip": [100.0, 100.0, 2200.0, 0, 0.0],
	"goldenDome": [0.0, 0.0, 3500.0, 0, 0.0],
	"ironDome": [70.0, 0.0, 750.0, 20, 2.5],
}
## National missile defence: km, and whether it meets a warhead outside the atmosphere (Arrow 3, SM-3) or only as it falls.
const ABM := {"": [200.0, true], "usa": [200.0, true], "china": [600.0, true], "germany": [500.0, true], "israel": [500.0, true], "russia": [500.0, true], "india": [200.0, true],
	"japan": [700.0, true], "turkiye": [150.0, false], "france": [150.0, false], "italy": [150.0, false], "uk": [120.0, false], "south_korea": [60.0, false]}
const RADAR_HORIZON := 40.0        # km: a radar on the ground sees a cruise missile at 50 m no farther
const SMALL_BOAT := 29.5            # m (5 km): a sea drone, low in the waves, is made out no farther away
const LOW := ["cruise", "seaSkimmer"]                    # the classes that hide under it
const FALLING := ["shortBallistic", "ballistic", "hypersonic", "glide", "icbm"]
## The chance that a surface-to-air or air-to-air missile strikes, by what it is fired at. The damage of a strike is raised
## by as much, so that in the long run a battery does what it did: fewer hits, each of them grave.
const CONNECT := {"drone": 0.88, "helicopter": 0.75, "large": 0.8, "fighter": 0.5, "stealth": 0.35}

## Aircraft that fly low, under a ground radar's horizon.
const LOW_FLYERS := ["helicopter", "gunship", "scoutHelicopter", "navalHelicopter", "heavyLift", "shahed", "loiterer", "harop", "interceptorDrone", "heavyBomberDrone", "superTucano"]
const ALOFT_REACH := 160.0         # m from the battery: a flying radar farther off does not help it

static func horizon() -> float:
	return Scale.metres(RADAR_HORIZON)

## Whether a flying radar of `owner` (an AEW aircraft) looks down on the sky around `at`.
static func radar_aloft(w: Node, owner: int, at: Vector3) -> bool:
	for u in w.air_sea:
		if u.key == "aewc" and not u.dead and int(u.owner) == owner and w.airborne(u) and Vector2(u.node.position.x - at.x, u.node.position.z - at.z).length() < ALOFT_REACH:
			return true
	return false

static func of_nation(row: Dictionary, id: String) -> Variant:
	return row.get(id, row.get(""))

static func _id(w: Node, owner: int) -> String:
	return preload("res://scripts/factions.gd").identity(w, owner)

# ---------------------------------------------------------------- launched missiles

static func missile_km(w: Node, owner: int, key: String) -> float:
	if key in GRAVITY or not MISSILES.has(key):
		return 0.0 if key in GRAVITY else INTERCONTINENTAL
	var own: Dictionary = w.map.nations[owner].get("missile_km", {}) if owner >= 0 and owner < w.map.nations.size() else {}   # (a scenario's or a check's own figures)
	return float(own.get(key, of_nation(MISSILES[key].km, _id(w, owner))))

## How far `key` reaches when nation `owner` fires it, in game metres (INF: anywhere).
static func reach(w: Node, owner: int, key: String) -> float:
	var km := missile_km(w, owner, key)
	return INF if km >= INTERCONTINENTAL else Scale.metres(km)

static func path_of(w: Node, owner: int, key: String) -> String:
	var row: Dictionary = MISSILES.get(key, {})
	var other = row.get("at", {}).get(_id(w, owner))
	return str(other[0] if other != null else row.get("path", "cruise"))

static func speed_of(w: Node, owner: int, key: String) -> float:
	var row: Dictionary = MISSILES.get(key, {})
	var other = row.get("at", {}).get(_id(w, owner))
	return Scale.speed(float(other[1] if other != null else row.get("mps", 245.0)))

# ---------------------------------------------------------------- units

static func unit_km(id: String, key: String, air := false) -> float:
	var table: Dictionary = AIR if air else UNITS
	if not table.has(key):
		return 0.0
	return float(of_nation(table[key], id))

## A unit's reach as its nation's own weapon has it, before research and doctrine change it (research.equip).
static func fit(w: Node, unit: Dictionary) -> void:
	var id := _id(w, int(unit.owner))
	var km := unit_km(id, str(unit.key))
	if km > 0.0:
		unit.range = Scale.metres(km)
		unit.aggro = _watch(str(unit.key), float(unit.range), float(unit.aggro))
	var air := unit_km(id, str(unit.key), true)
	if air > 0.0:
		unit.air_range = Scale.metres(air)
	if unit.key == "aaVehicle" and id in MISSILE_VEHICLES:
		# One missile in place of four bursts: the same weight of fire.
		unit.air_weapon = "sam"
		unit.cooldown *= 4.0
		unit.dmg *= 4.0

static func _watch(key: String, reach_m: float, aggro: float) -> float:
	if WATCH.has(key):
		return minf(float(WATCH[key]), maxf(reach_m, aggro))
	return maxf(reach_m, minf(aggro, reach_m * 1.3))

## Nations whose anti-aircraft vehicle fires missiles (M-SHORAD, Pantsir, Iron Dome, Stormer, Avenger, LY-80, RBS 70).
const MISSILE_VEHICLES := ["usa", "russia", "iraq", "ethiopia", "israel", "india", "uk", "saudi", "pakistan", "australia", "egypt", "indonesia", "houthis"]
## Drones that dive on their target fly at their own real speed, m/s (a unit covers 0.45 of its `speed` a second: world.spawn_vehicle).
const DRONE_SPEED := {"shahed": 50.0, "loiterer": 31.0, "harop": 115.0, "interceptorDrone": 95.0}

## The player's cards show the reach of the player's own weapons, and what it is in life.
static func apply(w: Node) -> void:
	var id := _id(w, 0)
	for key in UNITS:
		if not w.unit_defs.has(key): continue
		var def: Dictionary = w.unit_defs[key]
		var km := unit_km(id, key)
		def.range = Scale.metres(km)
		def.aggro = _watch(key, def.range, float(def.get("aggro", def.range)))
		var air := unit_km(id, key, true)
		var said := "Reach %s" % Scale.text(km)
		if air > 0.0:
			def.air_range = Scale.metres(air)
			said += " (%s against aircraft)" % Scale.text(air)
		def.desc = "%s %s." % [str(def.desc).get_slice(" Reach ", 0), said]
	for key in DRONE_SPEED:
		if w.unit_defs.has(key): w.unit_defs[key].speed = Scale.speed(DRONE_SPEED[key]) / 0.45
	var types: Dictionary = w.map.missiles.types
	for key in types:
		var far := missile_km(w, 0, key)
		types[key].desc = "%s Range %s." % [str(types[key].desc).get_slice(" Range ", 0), "anywhere" if far >= INTERCONTINENTAL else (Scale.text(far) if far > 0.0 else "0: dropped over the target")]
		if MISSILES.has(key) and MISSILES[key].has("mps"):
			types[key].speed = speed_of(w, 0, key)
			if MISSILES[key].has("path"):
				types[key].arc = path_of(w, 0, key) in ["ballistic", "quasi", "lob"]

# ---------------------------------------------------------------- air defence

static func _class_reach(row: Array, cls: String, aloft: bool) -> float:
	var km: float = row[1] if cls in FALLING else row[0]
	if cls in LOW and not aloft:
		km = minf(km, RADAR_HORIZON)
	return Scale.metres(km) if km > 0.0 else 0.0

## How far defender `kind` of `owner` reaches a missile of class `cls`, game metres. `aloft`: a flying radar looks down for it.
static func defence_reach(w: Node, owner: int, kind: String, cls: String, aloft := false) -> float:
	var id := _id(w, owner)
	var row: Array = DEFENCE[kind].duplicate()
	if kind == "samSite" and SITES.has(id): row = SITES[id]
	elif kind == "samLauncher": row[0] = unit_km(id, "samLauncher")
	elif kind == "abmLauncher":
		row[0] = float(of_nation(ABM, id)[0])
		row[1] = row[0]
	return _class_reach(row, cls, aloft)

## Whether it can meet a warhead at the top of its arc, outside the atmosphere.
static func in_space(w: Node, owner: int, kind: String) -> bool:
	return kind in ["saudiThaad", "aegisCruiser"] or (kind == "abmLauncher" and bool(of_nation(ABM, _id(w, owner))[1]))

static func interceptor_speed(w: Node, owner: int, kind: String) -> float:
	var id := _id(w, owner)
	var mps: float = SITES[id][2] if kind == "samSite" and SITES.has(id) else DEFENCE.get(kind, DEFENCE.samSite)[2]
	return Scale.speed(mps)

## Rounds ready on the launchers (0: it does not run out).
static func magazine(w: Node, owner: int, kind: String) -> int:
	var id := _id(w, owner)
	return int(SITES[id][3]) if kind == "samSite" and SITES.has(id) else int(DEFENCE.get(kind, DEFENCE.samSite)[3])

static func restock(kind: String) -> float:
	return float(DEFENCE.get(kind, DEFENCE.samSite)[4])

## Israel's lower layer: it also shoots down rockets that would fall on something.
static func iron_dome(w: Node, owner: int, kind: String) -> bool:
	return kind in ["samSite", "aaVehicle"] and _id(w, owner) == "israel"

## The chance that one missile strikes the aircraft `target`: what it is, its flares (`flares`, how many are left) and how
## hard it turns (`evading`, 0 to 1), which the aircraft sets (air_operations.gd).
static func connects(target: Dictionary) -> float:
	var key := str(target.get("key", ""))
	return kind_chance(key) * (0.72 if int(target.get("flares", 0)) > 0 else 1.0) * (1.0 - 0.4 * clampf(float(target.get("evading", 0.0)), 0.0, 1.0))

## How much harder a strike lands than the unit's damage says. A stealth aircraft is hit less often and no harder than another
## fighter: that is its advantage.
static func weight(key: String) -> float:
	return 1.0 / maxf(kind_chance(key), CONNECT.fighter)

static func kind_chance(key: String) -> float:
	if key in preload("res://scripts/modern_warfare.gd").DRONES or key in ["akinci"]: return CONNECT.drone
	if key in ["helicopter", "gunship", "heavyLift", "navalHelicopter", "scoutHelicopter"]: return CONNECT.helicopter
	if key in ["bomber", "maritimePatrol", "aewc", "superTucano", "attackJet"]: return CONNECT.large
	return CONNECT.stealth if key in ["stealthFighter", "raptor", "raider", "sixthGen"] else CONNECT.fighter

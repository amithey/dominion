extends RefCounted
## What every unit and every interceptor costs in life, nation by nation, and how long a soldier trains.
## Sources, estimates and the reasons: native/PRICES-2026-12-27.md. Millions of dollars become game money here only.
##
##   MILLIONS    the price of a unit of its kind, in millions of US dollars of today
##   NATIONAL    the same for a nation's own system, where it is known to be far from the kind's
##   LEVEL       how much a dollar buys in a nation's own arms industry (1.0: the United States)
##   IMPORTS     what a nation does not build but buys abroad, and from whom
##   SOLDIERS    men in a rifle squad, weeks of training, thousands of dollars to train and equip one man
##   TEAMS       the other squads and teams: men, the weapon they carry, how much more training they need
##   ROUNDS      interceptors: millions of dollars a round

## An army holds rifles beside aircraft carriers: 20,000 times the price. So, as with distance (real_scale.gd), the scale
## is a power curve and not a straight line: ten times the price is 2.3 times the money.
##
##   $ millions                      money      $ millions                       money
##        0.6  US rifle squad          166          92   F-35A                     1,018
##        4.5  T-90M                   344         350   corvette                  1,647
##       12    M1A2 SEPv3              489       2,500   Arleigh Burke             3,344
const AT_ONE_MILLION := 200.0
const POWER := 0.36
const LEAST := 60.0
## A nation's price stays within these of the price of its kind: past that, one map could not hold both nations.
const CHEAPEST := 0.68
const DEAREST := 1.45

## A round is spent, not kept, and one battery fires many: a steeper curve, so a Tamir stays small change and a THAAD hurts.
const ROUND_AT_ONE_MILLION := 70.0
const ROUND_POWER := 0.6
## Against an aircraft a battery of the game needs three or four hits where life takes one or two: each costs half.
const AIR_SHARE := 0.5
const LEAST_ROUND := 0.05
const LASER_SHOT := 0.05       # a few dollars of electricity
## A battery fires only at the rockets that would hit something: about one in four.
const ROCKET_SHARE := 0.25
## What is used once is worth less than its place in the army's price list would say, but never so little that nothing else
## is worth building: no less than this share of what it cost before.
const ONE_USE := ["suicideSquad", "loiterer", "harop", "seaDrone", "interceptorDrone"]
const ONE_USE_FLOOR := 0.6

const MILLIONS := {
	"tank": 9.0, "apc": 3.0, "ifv": 7.0, "heavyAPC": 5.0, "bushmaster": 1.7, "reconVehicle": 3.0, "directFire": 6.0,
	"artillery": 5.0, "k9": 3.0, "towedHowitzer": 3.0, "wheeledHowitzer": 6.0, "mlrs": 5.0, "himars": 8.0, "heavyRocket": 5.0, "tos1a": 6.5,
	"aaVehicle": 6.0, "shortRangeSAM": 10.0, "samLauncher": 60.0, "irisT": 140.0, "abmLauncher": 500.0, "saudiThaad": 700.0, "laserAD": 30.0, "hpmVehicle": 17.0,
	"ewVehicle": 12.0, "counterBatteryRadar": 15.0, "coastalASM": 20.0, "df17": 40.0, "brahmos": 35.0, "shahedLauncher": 4.0,
	"mineLayer": 3.0, "mineClearer": 8.0, "recoveryVehicle": 5.0, "supplyTruck": 0.5,
	"combatUGV": 0.5, "logisticsUGV": 0.3, "robotDog": 0.15, "decoy": 0.05, "heavyBomberDrone": 0.1,
	"helicopter": 21.0, "gunship": 38.0, "heavyLift": 45.0, "navalHelicopter": 45.0, "scoutHelicopter": 12.0,
	"jet": 65.0, "lightFighter": 45.0, "jf17": 25.0, "stealthFighter": 92.0, "raptor": 200.0, "sixthGen": 300.0, "attackJet": 25.0, "superTucano": 18.0,
	"bomber": 120.0, "raider": 700.0, "ewJet": 125.0, "aewc": 330.0, "tanker": 160.0, "maritimePatrol": 175.0,
	"drone": 6.0, "akinci": 25.0, "loiterer": 0.2, "harop": 0.7, "interceptorDrone": 0.02,
	"gunboat": 40.0, "missileBoat": 120.0, "kcr60": 60.0, "corvette": 350.0, "asFrigate": 900.0, "destroyer": 1200.0, "type45": 1400.0, "aegisCruiser": 1500.0,
	"railgunShip": 3000.0, "landingShip": 700.0, "carrier": 4000.0, "submarine": 700.0, "nuclearSub": 5000.0, "orca": 110.0, "seaDrone": 0.3,
}

const NATIONAL := {
	"tank": {"usa": 12.0, "germany": 29.0, "netherlands": 12.0, "uk": 9.0, "france": 12.0, "italy": 9.0, "australia": 14.0, "saudi": 10.0, "egypt": 6.0, "iraq": 6.0,
		"israel": 5.0, "south_korea": 8.5, "japan": 8.5, "turkiye": 14.0, "russia": 4.5, "china": 2.6, "india": 7.0, "pakistan": 5.0, "nigeria": 4.0, "indonesia": 3.0,
		"brazil": 2.0, "ukraine": 2.0, "north_korea": 2.0, "iran": 1.5, "syria": 1.0, "sudan": 1.0, "south_sudan": 1.0, "ethiopia": 1.0, "yemen": 0.3, "houthis": 0.3, "afghanistan": 0.2},
	"apc": {"usa": 5.0, "germany": 6.0, "netherlands": 6.0, "uk": 6.0, "australia": 7.0, "italy": 5.0, "france": 3.0, "russia": 1.0, "china": 1.2, "syria": 0.3, "houthis": 0.3,
		"yemen": 0.5, "afghanistan": 0.2, "south_sudan": 0.5, "sudan": 0.6, "ethiopia": 0.4, "north_korea": 0.4, "iran": 0.5, "egypt": 0.8},
	"ifv": {"usa": 4.4, "germany": 17.0, "netherlands": 10.0, "russia": 1.8, "china": 2.0, "india": 2.0, "iran": 1.0, "south_korea": 4.0, "ukraine": 4.4},
	"artillery": {"germany": 18.0, "italy": 18.0, "netherlands": 18.0, "usa": 9.0, "france": 6.0, "saudi": 6.0, "indonesia": 6.0, "uk": 7.0, "australia": 9.0, "south_korea": 3.0,
		"india": 5.0, "russia": 1.7, "china": 2.4, "ukraine": 2.5, "pakistan": 2.0, "iran": 1.0, "north_korea": 1.0, "afghanistan": 0.2, "houthis": 0.3, "yemen": 0.5, "sudan": 0.5, "south_sudan": 0.5, "syria": 0.6},
	"towedHowitzer": {"usa": 3.7, "australia": 4.0, "uk": 1.5, "japan": 2.0},
	"wheeledHowitzer": {"france": 6.0, "russia": 2.0, "china": 2.0, "ukraine": 2.5, "pakistan": 3.0, "ethiopia": 3.0},
	"aaVehicle": {"usa": 10.0, "germany": 12.0, "netherlands": 12.0, "israel": 50.0, "russia": 15.0, "france": 10.0, "afghanistan": 0.1, "yemen": 0.1, "south_sudan": 0.1, "sudan": 0.1, "houthis": 0.3, "syria": 0.3, "nigeria": 0.8, "iran": 1.0},
	"samLauncher": {"usa": 110.0, "germany": 110.0, "netherlands": 110.0, "saudi": 120.0, "russia": 90.0, "china": 60.0, "brazil": 8.0, "iran": 25.0, "north_korea": 15.0, "ethiopia": 15.0, "india": 25.0},
	"jet": {"usa": 94.0, "germany": 90.0, "italy": 90.0, "uk": 90.0, "france": 95.0, "netherlands": 92.0, "brazil": 85.0, "south_korea": 88.0, "saudi": 95.0, "indonesia": 90.0, "egypt": 85.0,
		"russia": 83.0, "china": 60.0, "india": 60.0, "israel": 45.0, "turkiye": 45.0, "ukraine": 40.0, "pakistan": 35.0, "iraq": 55.0, "iran": 25.0, "north_korea": 20.0, "ethiopia": 35.0, "sudan": 25.0, "nigeria": 15.0},
	"stealthFighter": {"usa": 92.0, "uk": 121.0, "china": 110.0, "russia": 42.0, "israel": 100.0},
	"lightFighter": {"usa": 63.0, "china": 35.0, "south_korea": 30.0, "india": 43.0, "pakistan": 30.0, "iran": 15.0, "brazil": 20.0, "iraq": 40.0},
	"gunship": {"russia": 16.0, "china": 17.0, "ukraine": 12.0, "north_korea": 10.0, "sudan": 12.0, "iran": 12.0, "india": 40.0},
	"drone": {"usa": 30.0, "uk": 35.0, "france": 30.0, "italy": 30.0, "netherlands": 30.0, "germany": 35.0, "japan": 35.0, "israel": 12.0, "india": 12.0, "turkiye": 5.0, "ukraine": 5.0, "russia": 5.0,
		"china": 4.0, "iran": 1.5, "pakistan": 3.0, "north_korea": 2.0, "syria": 0.3, "afghanistan": 0.2},
	"destroyer": {"usa": 2500.0, "japan": 1500.0, "uk": 1400.0, "australia": 2200.0, "china": 900.0, "south_korea": 900.0, "india": 950.0, "russia": 600.0, "turkiye": 450.0, "iran": 250.0, "north_korea": 250.0},
	"submarine": {"usa": 4300.0, "uk": 2200.0, "russia": 400.0, "china": 450.0, "iran": 200.0, "north_korea": 100.0, "egypt": 450.0},
	"nuclearSub": {"usa": 9000.0, "uk": 7000.0, "russia": 1500.0, "china": 1800.0, "india": 1500.0},
	"carrier": {"usa": 13300.0, "china": 6000.0, "uk": 4300.0, "france": 4000.0, "india": 3100.0, "italy": 1500.0, "japan": 1200.0, "turkiye": 1000.0, "iran": 300.0},
}

## Military purchasing power against the market rate of exchange (Robertson 2019, table A1). The nations the table leaves out
## (Israel, Iran, Saudi Arabia, North Korea, Egypt, Pakistan, Iraq and the poorer ones) are estimates.
const LEVEL := {"usa": 1.0, "china": 0.62, "germany": 0.78, "iran": 0.3, "russia": 0.43, "india": 0.28, "japan": 0.86, "turkiye": 0.36, "israel": 0.9, "uk": 0.88, "south_korea": 0.74,
	"saudi": 0.6, "brazil": 0.66, "indonesia": 0.34, "ukraine": 0.24, "north_korea": 0.2, "egypt": 0.25, "australia": 1.08, "pakistan": 0.25, "iraq": 0.4, "syria": 0.2, "afghanistan": 0.2,
	"yemen": 0.25, "houthis": 0.2, "ethiopia": 0.3, "nigeria": 0.3, "sudan": 0.25, "south_sudan": 0.3, "france": 0.89, "italy": 0.78, "netherlands": 0.89}

## group (or one unit) -> the seller. "": bought here and there, from no one state. What is not named is made at home.
const IMPORTS := {
	"uk": {"drone": "usa", "mlrs": "usa", "himars": "usa", "stealthFighter": "usa", "gunship": "usa", "heavyLift": "usa", "maritimePatrol": "usa", "aewc": "usa", "tanker": "france"},
	"germany": {"stealthFighter": "usa", "heavyLift": "usa", "maritimePatrol": "usa", "samLauncher": "usa", "abmLauncher": "israel", "drone": "israel"},
	"france": {"aewc": "usa", "drone": "usa"},
	"italy": {"stealthFighter": "usa", "heavyLift": "usa", "drone": "usa", "aewc": "israel", "artillery": "germany"},
	"netherlands": {"air": "usa", "drone": "usa", "samLauncher": "usa", "abmLauncher": "usa", "armor": "germany", "artillery": "germany"},
	"japan": {"stealthFighter": "usa", "gunship": "usa", "drone": "usa", "aewc": "usa", "abmLauncher": "usa"},
	"south_korea": {"stealthFighter": "usa", "gunship": "usa", "heavyLift": "usa", "navalHelicopter": "usa", "maritimePatrol": "usa", "aewc": "usa", "abmLauncher": "usa"},
	"israel": {"air": "usa", "naval": "germany", "artillery": ""},
	"india": {"jet": "russia", "attackJet": "", "heavyLift": "usa", "navalHelicopter": "usa", "maritimePatrol": "usa", "drone": "israel", "towedHowitzer": "usa"},
	"turkiye": {"jet": "usa", "lightFighter": "usa", "heavyLift": "usa", "aewc": "usa", "tank": ""},
	"australia": {"air": "usa", "tank": "usa", "himars": "usa", "samLauncher": "usa", "artillery": "south_korea"},
	"saudi": {"air": "usa", "armor": "usa", "artillery": "france", "airDefence": "usa", "naval": "", "drone": "china"},
	"brazil": {"jet": "", "helicopter": "france", "naval": "", "airDefence": ""},
	"indonesia": {"air": "france", "armor": "germany", "artillery": "france", "airDefence": "", "drone": "china", "submarine": "south_korea"},
	"ukraine": {"air": "usa", "airDefence": "usa", "himars": "usa", "ifv": "usa"},
	"egypt": {"air": "france", "armor": "usa", "airDefence": "russia", "naval": "france", "drone": "china"},
	"pakistan": {"air": "china", "armor": "china", "airDefence": "china", "naval": "china"},
	"iraq": {"air": "usa", "armor": "usa", "artillery": "russia", "airDefence": "russia", "drone": "china"},
	"syria": {"armor": "", "artillery": "", "airDefence": ""}, "afghanistan": {"armor": "", "artillery": "", "airDefence": "", "air": ""},
	"yemen": {"armor": "", "artillery": "", "airDefence": ""}, "houthis": {"armor": "", "artillery": "iran", "airDefence": "iran"},
	"ethiopia": {"armor": "", "artillery": "china", "airDefence": "russia", "air": "russia", "drone": "turkiye"},
	"nigeria": {"armor": "china", "artillery": "china", "airDefence": "", "air": "pakistan", "drone": "china", "naval": ""},
	"sudan": {"armor": "", "artillery": "", "airDefence": "russia", "air": "russia", "drone": "iran"}, "south_sudan": {"armor": "", "artillery": "", "airDefence": "", "air": ""},
	"iran": {"jet": "russia"}, "north_korea": {"jet": "russia"},
}
const FROM_ABROAD := 1.06      # carriage, spares and the seller's share
const NO_LICENCE := 1.35       # at war with the seller: through other hands
const COLD := 1.15             # the seller sells, unwillingly
const FRIENDLY := 0.97

## [men in a rifle squad, weeks from recruit to rifleman, thousands of dollars to train and equip a man]
const SOLDIERS := {
	"usa": [9, 22.0, 67.0], "uk": [8, 28.0, 84.0], "germany": [10, 24.0, 75.0], "france": [8, 24.0, 65.0], "italy": [8, 20.0, 55.0], "netherlands": [8, 23.0, 70.0],
	"australia": [8, 26.0, 85.0], "japan": [8, 26.0, 60.0], "south_korea": [8, 10.0, 25.0], "israel": [10, 34.0, 45.0], "saudi": [9, 16.0, 50.0],
	"china": [9, 24.0, 25.0], "russia": [9, 4.0, 20.0], "ukraine": [8, 9.0, 15.0], "india": [10, 34.0, 15.0], "pakistan": [10, 26.0, 8.0], "turkiye": [9, 8.0, 15.0],
	"brazil": [9, 20.0, 20.0], "indonesia": [10, 20.0, 12.0], "iran": [10, 8.0, 8.0], "north_korea": [10, 12.0, 3.0], "egypt": [9, 12.0, 8.0], "iraq": [9, 10.0, 12.0],
	"syria": [8, 5.0, 4.0], "afghanistan": [8, 4.0, 2.0], "yemen": [8, 4.0, 2.0], "houthis": [8, 5.0, 2.0], "ethiopia": [9, 12.0, 3.0], "nigeria": [10, 24.0, 6.0],
	"sudan": [9, 6.0, 2.0], "south_sudan": [9, 5.0, 2.0],
}
const ANY_SOLDIER := [9, 16.0, 30.0]
## [men, their weapons in $ millions, how many times a rifleman's training costs, weeks on top of a rifleman's]
const TEAMS := {
	"soldier": [0, 0.0, 1.0, 0.0], "rocketSoldier": [3, 0.05, 1.2, 1.0], "machineGunTeam": [4, 0.04, 1.1, 1.0], "mortarTeam": [4, 0.08, 1.2, 4.0], "recoillessTeam": [3, 0.05, 1.1, 1.0],
	"atgmTeam": [3, 0.75, 1.3, 3.0], "manpads": [2, 0.9, 1.3, 5.0], "sniper": [2, 0.05, 3.0, 12.0], "scoutTeam": [4, 0.1, 1.8, 6.0], "medic": [2, 0.02, 1.6, 16.0],
	"fpvTeam": [3, 0.08, 1.2, 4.0], "shaheenDrone": [3, 0.04, 1.0, 2.0], "coastalDrone": [3, 0.4, 1.1, 3.0], "commando": [5, 0.2, 10.0, 70.0], "ctsGolden": [6, 0.15, 6.0, 40.0], "suicideSquad": [3, 0.05, 0.5, 0.0],
}
## Teams whose weapon a last man still serves; the fire of the others falls with their numbers.
const RIFLES := ["soldier", "commando", "ctsGolden"]
## A squad of nine takes more to finish than the lone man it replaces, and its fire thins as men fall.
const RIFLE_SQUAD_HP := 150.0
const SECONDS_A_ROOT_WEEK := 4.5

## Interceptors, $ millions a round. "": any other nation.
const ROUNDS := {
	"samSite": {"": 0.5, "usa": 4.2, "netherlands": 4.2, "saudi": 4.2, "japan": 4.2, "ukraine": 3.0, "germany": 0.5, "france": 2.0, "italy": 2.0, "uk": 0.4, "south_korea": 1.5, "israel": 1.0, "russia": 1.3, "china": 1.0,
		"india": 1.0, "turkiye": 0.8, "iran": 0.4, "egypt": 1.2, "pakistan": 0.8, "indonesia": 1.1, "australia": 1.1, "brazil": 0.15, "iraq": 0.15, "ethiopia": 0.15, "north_korea": 0.3, "sudan": 0.1, "houthis": 0.05},
	"samLauncher": {"": 0.5, "usa": 4.2, "germany": 4.2, "netherlands": 4.2, "saudi": 4.2, "ukraine": 3.0, "japan": 2.0, "france": 2.0, "italy": 2.0, "uk": 0.4, "south_korea": 1.1, "israel": 1.0, "russia": 1.3, "china": 1.0, "india": 0.4,
		"turkiye": 0.6, "iran": 0.4, "egypt": 1.2, "pakistan": 0.8, "indonesia": 1.1, "australia": 1.1, "brazil": 0.1, "ethiopia": 0.15, "north_korea": 0.3},
	"abmLauncher": {"": 4.2, "usa": 13.5, "israel": 3.0, "germany": 3.0, "japan": 12.5, "russia": 6.0, "china": 6.0, "india": 4.0, "france": 2.5, "italy": 2.5, "turkiye": 1.5, "uk": 1.5, "iran": 1.5},
	"saudiThaad": {"": 13.5}, "irisT": {"": 0.5}, "ironDome": {"": 0.05}, "aegisCruiser": {"": 4.3}, "type45": {"": 2.0}, "railgunShip": {"": 0.025}, "laserAD": {"": 0.000004}, "goldenDome": {"": 12.0},
	# Shoulder-launched and mounted on vehicles.
	"manpads": {"": 0.12, "usa": 0.48, "uk": 0.2, "germany": 0.48, "italy": 0.48, "netherlands": 0.48, "japan": 0.3, "france": 0.5}, "shortRangeSAM": {"": 0.3, "usa": 0.48},
	"aaVehicle": {"": 0.12, "usa": 0.48, "israel": 0.05, "russia": 0.1},
}
const SM3 := 12.5              # an Aegis ship's round for what comes from space (SM-3); SM-6 for the rest

static var _factors := {}

static func id_of(w: Node, owner: int) -> String:
	return preload("res://scripts/factions.gd").identity(w, owner)

# ---------------------------------------------------------------- money

static func money(millions: float) -> float:
	return AT_ONE_MILLION * pow(maxf(millions, 0.0), POWER)

static func round_money(millions: float) -> float:
	return maxf(LEAST_ROUND, snappedf(ROUND_AT_ONE_MILLION * pow(maxf(millions, 0.0), ROUND_POWER), 0.01))

## "$92 million", "$2.5 billion", "$600,000".
static func text(millions: float) -> String:
	if millions >= 1000.0: return "$%s billion" % String.num(millions / 1000.0, 1).trim_suffix(".0")
	if millions >= 1.0: return "$%s million" % (String.num(millions, 1).trim_suffix(".0") if millions < 10.0 else str(roundi(millions)))
	var thousands := maxi(1, roundi(millions * 1000.0))
	return "$%d,000" % (thousands if thousands < 100 else roundi(thousands / 10.0) * 10)

# ---------------------------------------------------------------- what a nation pays

static func soldier(id: String) -> Array:
	return SOLDIERS.get(id, ANY_SOLDIER)

## Men in one squad or team of `key`; 1 for whoever comes alone.
static func men(id: String, key: String) -> int:
	if not TEAMS.has(key): return 1
	return int(soldier(id)[0]) if key == "soldier" else int(TEAMS[key][0])

static func _team_millions(row: Array, count: int, team: Array) -> float:
	return float(team[1]) + count * float(row[2]) * float(team[2]) / 1000.0

## The seller nation `id` buys `key` from; null when it is made at home.
static func seller(id: String, key: String) -> Variant:
	var row: Dictionary = IMPORTS.get(id, {})
	var base: String = preload("res://scripts/additional_factions.gd").base(key)
	for name in [key, base, _group(key)]:
		if row.has(name): return row[name]
	return null

static func _group(key: String) -> String:
	if key in ["tank", "apc", "ifv", "heavyAPC", "bushmaster", "reconVehicle", "directFire"]: return "armor"
	if key in ["artillery", "k9", "mlrs", "himars", "towedHowitzer", "wheeledHowitzer", "heavyRocket", "tos1a"]: return "artillery"
	if key in ["aaVehicle", "samLauncher", "shortRangeSAM", "irisT", "abmLauncher", "saudiThaad"]: return "airDefence"
	if key in ["corvette", "destroyer", "asFrigate", "submarine", "landingShip", "missileBoat"]: return "naval"
	if key in ["jet", "lightFighter", "stealthFighter", "attackJet", "helicopter", "gunship", "heavyLift", "navalHelicopter", "aewc", "ewJet", "maritimePatrol", "tanker"]: return "air"
	return "drone" if key == "drone" else ""

## What `key` costs nation `id` in life, $ millions (0: no price of its own, such as a worker).
static func millions(id: String, key: String) -> float:
	if TEAMS.has(key):
		return _team_millions(soldier(id), men(id, key), TEAMS[key])
	if key == "missile": return 2.0 * float(LEVEL.get(id, 1.0))
	if not MILLIONS.has(key): return 0.0
	if NATIONAL.get(key, {}).has(id): return float(NATIONAL[key][id])
	return float(MILLIONS[key]) * (float(LEVEL.get(id, 1.0)) if seller(id, key) == null else 1.0)

static func generic(key: String) -> float:
	if key == "missile": return 2.0
	if TEAMS.has(key):
		return _team_millions(ANY_SOLDIER, int(ANY_SOLDIER[0]) if key == "soldier" else int(TEAMS[key][0]), TEAMS[key])
	return float(MILLIONS.get(key, 0.0))

## How many times the price of its kind nation `id` pays for `key`, whoever sells and however he feels.
static func home_factor(id: String, key: String) -> float:
	if not SOLDIERS.has(id): return 1.0
	var tag := id + "/" + key
	if not _factors.has(tag):
		var base := generic(key)
		_factors[tag] = 1.0 if base <= 0.0 else clampf(money(millions(id, key)) / money(base) * (1.0 if seller(id, key) == null else FROM_ABROAD), CHEAPEST, DEAREST)
	return _factors[tag]

## The same in this match: a seller who is at war with the buyer does not sell to him.
static func factor(w: Node, owner: int, key: String) -> float:
	var id := id_of(w, owner)
	return home_factor(id, key) * seller_mood(w, owner, key)

static func seller_mood(w: Node, owner: int, key: String) -> float:
	var from = seller(id_of(w, owner), key)
	if from == null or str(from) == "" or w.get("diplomacy") == null: return 1.0
	for other in range(w.map.nations.size()):
		if other == owner or id_of(w, other) != str(from) or w.diplomacy.defeated(other): continue
		if w.diplomacy.at_war(owner, other): return NO_LICENCE
		var warmth: float = w.diplomacy.rel(owner, other)
		return COLD if warmth < -20.0 else (FRIENDLY if warmth > 40.0 else 1.0)
	return 1.0

# ---------------------------------------------------------------- rounds

static func round_millions(id: String, kind: String, cls := "") -> float:
	if kind == "aegisCruiser" and cls in ["ballistic", "hypersonic", "icbm"]: return SM3
	var row: Dictionary = ROUNDS.get(kind, ROUNDS.samSite)
	return float(row.get(id, row[""]))

## What it costs `owner` to fire one interceptor of `kind` at a missile of class `cls`.
static func intercept(w: Node, owner: int, kind: String, cls := "") -> float:
	return round_money(round_millions(id_of(w, owner), kind, cls)) * (1.0 - (w.works.bonus(owner, "rounds") if w.get("works") != null else 0.0))   # (a national shield buys by the thousand)

## At one rocket of a barrage.
static func rocket_round() -> float:
	return round_money(ROUNDS.ironDome[""]) * ROCKET_SHARE

## And at an aircraft; -1 for a unit that fires no such missile.
static func anti_air(w: Node, owner: int, kind: String) -> float:
	return -1.0 if not ROUNDS.has(kind) else maxf(LEAST_ROUND, intercept(w, owner, kind) * AIR_SHARE)

# ---------------------------------------------------------------- training

static func weeks(id: String, key: String) -> float:
	return float(soldier(id)[1]) + float(TEAMS.get(key, [0, 0, 0, 0.0])[3])

static func seconds(id: String, key: String) -> float:
	return SECONDS_A_ROOT_WEEK * sqrt(weeks(id, key))

## How fast nation `id` turns out `key`, against the common time in the unit's definition.
static func pace(id: String, key: String) -> float:
	if not TEAMS.has(key): return 1.0
	return sqrt((float(ANY_SOLDIER[1]) + float(TEAMS[key][3])) / weeks(id, key))

## What the weeks are worth: how well a new man shoots. Four weeks 0.88, sixteen 1.0, thirty-four 1.07.
static func skill(id: String, key: String) -> float:
	return clampf(1.0 + 0.06 * log(float(soldier(id)[1]) / float(ANY_SOLDIER[1])) / log(2.0), 0.88, 1.08) if TEAMS.has(key) else 1.0

# ---------------------------------------------------------------- the commodity market

## A nation that digs a thing up buys it below the world price, and one that must ship it in pays above it. Never so low
## that it could buy and sell in a circle.
static func commodity(w: Node, owner: int, res: String, buy: float, sell: float) -> float:
	var Profile := preload("res://scripts/national_profile.gd")
	var mult: float = Profile.resource_mult(w, owner, res)
	if res == "food": mult *= 1.0 + float(Profile.bonuses(w, owner).get("foodPct", 0.0))
	var floor_at: float = sell * Profile.trade_mult(w, owner) * 1.05 / buy
	return maxf(clampf(1.0 / sqrt(maxf(mult, 0.1)), 0.85, 1.25), floor_at)

# ---------------------------------------------------------------- definitions

## The common price and training time of every unit, once, after every other definition. The nation's own share is in
## national_profile.cost_mult and additional_factions.train_mult, for the player and the rivals alike.
static func apply(w: Node) -> void:
	_factors.clear()
	for key in w.unit_defs:
		var def: Dictionary = w.unit_defs[key]
		if def.get("priced", false): continue
		def.priced = true
		var real := generic(key)
		if real > 0.0 and not def.get("cost", {}).is_empty():
			var was := _weighed(def.cost)
			def.cost = _scaled(def.cost, maxf(maxf(LEAST, money(real)), was * ONE_USE_FLOOR if key in ONE_USE else 0.0) / maxf(was, 1.0))
			# A warship now costs what a warship costs: it must also take what a warship takes.
			if def.get("naval", false) and float(def.hp) > 100.0:
				def.hp = roundf(float(def.hp) * clampf(sqrt(_weighed(def.cost) / was), 1.0, 1.7))
		if TEAMS.has(key):
			def.trainTime = SECONDS_A_ROOT_WEEK * sqrt(float(ANY_SOLDIER[1]) + float(TEAMS[key][3]))
	if w.unit_defs.has("soldier"):
		w.unit_defs.soldier.hp = RIFLE_SQUAD_HP
		w.unit_defs.soldier.name = "Rifle Squad" if w.unit_defs.soldier.name == "Soldier" else w.unit_defs.soldier.name
	for pair in [["sniper", "Sniper", "Sniper Pair"], ["commando", "Commando", "Commando Team"], ["medic", "Combat Medic", "Combat Medics"]]:
		if w.unit_defs.has(pair[0]) and w.unit_defs[pair[0]].name == pair[1]: w.unit_defs[pair[0]].name = pair[2]

static func _weighed(cost: Dictionary) -> float:
	return float(cost.get("money", 0)) + float(cost.get("iron", 0)) * 2.0 + float(cost.get("oil", 0)) * 3.0 + float(cost.get("silicon", 0)) * 4.0

static func _scaled(cost: Dictionary, by: float) -> Dictionary:
	var out := {}
	for res in cost:
		out[res] = roundf(float(cost[res]) * (by if res == "money" else clampf(by, 0.5, 1.6)))   # (steel and chips stay within what a nation can store)
	if by > 1.6: out.money = roundf(_weighed(cost) * by - (_weighed(out) - float(out.money)))
	return out

## Two lines for the unit's card: what it is in life, who makes it, how long it trains.
static func card(w: Node, owner: int, key: String) -> String:
	var id := id_of(w, owner)
	var real := millions(id, key)
	if real <= 0.0: return ""
	if TEAMS.has(key):
		return "%d men, %d weeks of training. In life about %s to train and equip." % [men(id, key), roundi(weeks(id, key)), text(real)]
	return "In life about %s, %s." % [text(real), source(w, owner, key)]

static func source(w: Node, owner: int, key: String) -> String:
	var from = seller(id_of(w, owner), key)
	if from == null: return "made at home"
	if str(from) == "": return "bought abroad"
	var mood := seller_mood(w, owner, key)
	return "bought from %s%s" % [_name(str(from)), " through other hands, for you are at war: dearer" if mood == NO_LICENCE else (", which sells unwillingly: dearer" if mood == COLD else "")]

static func _name(id: String) -> String:
	var name := str(preload("res://scripts/nation_registry.gd").data(id).get("name", id))
	return ("the " if id in ["usa", "uk", "netherlands"] and not name.begins_with("the ") else "") + name

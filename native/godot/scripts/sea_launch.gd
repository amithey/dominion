extends RefCounted
## Which ship or submarine of which nation fires a strategic missile, nuclear or hypersonic, as in life (2027-01-01).
## Sources, estimates and what is disputed: native/SEA-LAUNCH-2027-01-01.md. Ordinary missiles are not in here: any warship fires them.
##
## weapon -> nation -> ship -> [the missile, gate, its reach in km (0: that of missile_data.gd)]
##   gate ""        in service
##   "programme"    ordered or on trial: after the Future Arsenal discovery
##   any other      the ship itself must carry this mark (unit_quality.gd UPGRADES: a Yasen-M, not a Kilo)
const Catalog := "res://scripts/arsenal_catalog.gd"   # (loaded when asked: the catalogue and the missiles load each other)
const Factions := preload("res://scripts/factions.gd")
const PROGRAMME := "programme"

const BALLISTIC := {"usa": ["Trident II", "", 0.0], "uk": ["Trident II", "", 0.0], "france": ["M51", "", 0.0], "russia": ["Bulava", "", 0.0], "china": ["JL-3", "", 0.0], "india": ["K-4", "", 3500.0]}
const CARRIERS := {
	"hypersonic": {
		"russia": {"asFrigate": ["Zircon", "", 1000.0], "submarine": ["Zircon", "yasen", 1000.0]},
		"china": {"destroyer": ["YJ-20", "", 1500.0], "submarine": ["YJ-19", "", 1000.0]},
		"usa": {"submarine": ["Conventional Prompt Strike", PROGRAMME, 0.0]},
		"japan": {"submarine": ["submarine-launched hypersonic missile", PROGRAMME, 0.0]},
	},
	"nuke": {"north_korea": {"submarine": ["Pukguksong-3", PROGRAMME, 1900.0]}},   # and BALLISTIC
	"hydrogenBomb": {}, "nuclearEmp": {},                                            # BALLISTIC
	"mirv": {"china": {"nuclearSub": ["JL-3 with several warheads", PROGRAMME, 0.0]}, "usa": {"nuclearSub": ["Trident II", "", 0.0]}, "uk": {"nuclearSub": ["Trident II", "", 0.0]},
		"france": {"nuclearSub": ["M51", "", 0.0]}, "russia": {"nuclearSub": ["Bulava", "", 0.0]}},
	"tacticalNuke": {
		"usa": {"nuclearSub": ["Trident II, low yield", "", 10000.0]},
		"uk": {"nuclearSub": ["Trident II, low yield", "", 10000.0]},
		"russia": {"submarine": ["Kalibr", "", 1500.0], "destroyer": ["Kalibr", "", 1500.0], "asFrigate": ["Kalibr", "", 1500.0], "corvette": ["Kalibr", "", 1500.0]},
		"north_korea": {"destroyer": ["Hwasal-2", "", 1500.0], "corvette": ["Hwasal-2", "", 1500.0], "submarine": ["Pulhwasal-3-31", PROGRAMME, 1500.0]},
		"israel": {"submarine": ["submarine-launched cruise missile", "", 1500.0]},
		"pakistan": {"submarine": ["Babur-3", PROGRAMME, 450.0]},
	},
	"nuclearCruise": {
		"russia": {"submarine": ["Kalibr", "", 0.0], "destroyer": ["Kalibr", "", 0.0], "asFrigate": ["Kalibr", "", 0.0], "corvette": ["Kalibr", "", 0.0]},
		"usa": {"submarine": ["SLCM-N", PROGRAMME, 0.0]},
		"israel": {"submarine": ["submarine-launched cruise missile", "", 0.0]},
		"pakistan": {"submarine": ["Babur-3", PROGRAMME, 450.0]},
	},
	"poseidon": {"russia": {"nuclearSub": ["Poseidon", "", 0.0]}},
}
const FROM_SLBM := ["nuke", "hydrogenBomb", "nuclearEmp"]

## Whether the table decides for `key`: hypersonic and every nuclear weapon.
static func guards(w: Node, key: String) -> bool:
	return key == "hypersonic" or w.missiles.category(key) == "nuclear"

## ship -> row, for nation `owner`.
static func table(w: Node, owner: int, key: String) -> Dictionary:
	var id := Factions.identity(w, owner)
	var out: Dictionary = CARRIERS.get(key, {}).get(id, {}).duplicate()
	if key in FROM_SLBM and BALLISTIC.has(id): out["nuclearSub"] = BALLISTIC[id]
	# A nation the review does not know (a scenario's own): its strategic submarine.
	if out.is_empty() and (key in FROM_SLBM and not id in Factions.IDS or key == "poseidon"): out["nuclearSub"] = ["submarine-launched missile", "", 0.0]
	return out

## Whether this very ship carries `key` today.
static func carries(w: Node, ship: Dictionary, key: String) -> bool:
	var row: Array = table(w, int(ship.owner), key).get(str(ship.key), [])
	if row.is_empty(): return false
	match str(row[1]):
		"": return true
		PROGRAMME: return load(Catalog).programme_done(w, int(ship.owner))
	return bool(ship.get(row[1], false))

## Whether the ship has a place for any of them (an escort frigate does only where it is a real launcher).
static func armed(w: Node, ship: Dictionary) -> bool:
	return CARRIERS.keys().any(func(key): return carries(w, ship, key))

## Whether some ship of the nation could be given `key` (so that its shipyard stores it).
static func afloat(w: Node, owner: int, key: String) -> bool:
	var rows := table(w, owner, key)
	return rows.keys().any(func(ship): return (str(rows[ship][1]) != PROGRAMME or load(Catalog).programme_done(w, owner)) and preload("res://scripts/national_arsenal.gd").allowed(w, owner, ship))

## Its reach from this ship, km; 0: as from the ground.
static func km(w: Node, ship: Dictionary, key: String) -> float:
	return float(table(w, int(ship.owner), key).get(str(ship.key), ["", "", 0.0])[2]) if ship.get("naval", false) else 0.0

static func _named(w: Node, owner: int, ship: String, gate: String) -> String:
	if not gate in ["", PROGRAMME]:
		var up: Dictionary = preload("res://scripts/unit_quality.gd").UPGRADES.get(ship, {}).get(Factions.identity(w, owner), {})
		return str(up.get("name", ship))
	var own: String = preload("res://scripts/national_variants.gd").name_for(w, owner, ship)
	return own if own != "" else str(w.unit_defs.get(ship, {}).get("name", ship))

## The ships that fire it, by their names, each with its missile: ["Type 055 (YJ-20)", ...].
static func ships(w: Node, owner: int, key: String, planned := false) -> PackedStringArray:
	var out := PackedStringArray()
	var ready: bool = load(Catalog).programme_done(w, owner)
	var rows := table(w, owner, key)
	for ship in rows:
		if (str(rows[ship][1]) == PROGRAMME and not ready) != planned: continue
		if not preload("res://scripts/national_arsenal.gd").allowed(w, owner, ship): continue
		out.append("%s (%s)" % [_named(w, owner, ship, str(rows[ship][1])), rows[ship][0]])
	return out

static func line(w: Node, key: String) -> String:
	var now := ships(w, 0, key)
	var later := ships(w, 0, key, true)
	var out := "At sea: %s." % (", ".join(now) if not now.is_empty() else "none of your ships fires it")
	return out + ("" if later.is_empty() else " After Future Arsenal: %s." % ", ".join(later))

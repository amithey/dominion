extends RefCounted
## Battle groups and their commanders. Reasons, sources and numbers: native/BATTLE-GROUPS-2026-12-28.md.
##
## A nation buys as many groups as it can afford, on land, in the air or at sea, each dearer than the last. Every group
## brings one commander with two traits, chosen from three candidates of its branch (new ones every five minutes).
## The traits work for the units of that group and for nobody else, wherever they are. A unit belongs to one group.
## The commander gives no orders: the player moves the units as before.
##
## A land or naval commander rides with the strongest unit of the group (the flagship); an air commander sits at an
## airfield. Lose that unit or that airfield and the commander is killed half the time, and otherwise wounded; for two
## minutes the group fights without its traits. A commander of yours who is killed is followed by a deputy, who starts again.
## Kills by the group raise its commander: at 8 and at 20, each level a quarter more of the traits and room for more units.
##
## Every rival starts with two groups, buys more when it has the money and the units, and fills them itself.
## An assassination (espionage.gd) kills a rival's most senior commander.

const Factions := preload("res://scripts/factions.gd")
const Prices := preload("res://scripts/prices.gd")
const AI_GENERALS := 2
const CANDIDATES := 3
const REFRESH := 300.0
const WOUNDED := 120.0
const FIRST_PRICE := 600.0
const PRICE_STEP := 400.0          # each group after the first costs this much more
const LEVELS := [0, 8, 20]          # kills for levels 1, 2, 3
## branch -> its name, the name of a group, units a new commander can lead, and what one is called in a sentence
const BRANCHES := {
	"land": {"name": "Land", "group": "Battle Group", "size": 16, "units": "ground fighting units"},
	"air": {"name": "Air", "group": "Air Group", "size": 8, "units": "aircraft"},
	"sea": {"name": "Sea", "group": "Naval Group", "size": 6, "units": "ships"},
}
## Air forces that keep the ranks of the Royal Air Force.
const AIR_MARSHALS := ["uk", "australia", "india", "pakistan", "nigeria"]
const INITIALS := ["A", "B", "D", "H", "J", "K", "L", "M", "N", "R", "S", "T"]
## An air commander's seat, the best first.
const SEATS := ["airfield", "forwardBase", "helipad", "hq"]
const SUBMARINES := ["submarine", "nuclearSub", "orca"]
const SPENT := ["shahed", "wingman", "worker"]   # (and prices.ONE_USE) weapons and helpers, not units of a group
const ARTILLERY := ["artillery", "mlrs", "himars", "towedHowitzer", "wheeledHowitzer", "mortarTeam", "tos1a", "k9", "heavyRocket"]
const DRONES := ["drone", "loiterer", "fpvTeam", "seaDrone", "shahed", "harop", "akinci", "wingman", "interceptorDrone", "heavyBomberDrone", "carrierDrone", "coastalDrone", "combatUGV", "robotDog"]

## key -> name, what it does (in words), the branches that have it, and its numbers, all for the units of the group:
##   dmg {class: x}   damage of units of that class ("*" all)
##   vs {class: x}    damage against targets of that class
##   taken x          damage taken
##   xp x             experience earned
##   heal x           health a second (share of max) out of combat
const TRAITS := {
	"spearhead": {"name": "Armoured Spearhead", "desc": "Tanks and armour +15% damage", "in": ["land"], "dmg": {"armor": 0.15}},
	"gunner": {"name": "Master Gunner", "desc": "Artillery and rocket launchers +20% damage", "in": ["land"], "dmg": {"artillery": 0.2}},
	"fortress": {"name": "Defensive Genius", "desc": "12% less damage taken", "in": ["land", "sea"], "taken": -0.12},
	"infantry": {"name": "Infantry Commander", "desc": "Infantry +15% damage and 8% less damage taken", "in": ["land"], "dmg": {"infantry": 0.15}, "taken_infantry": -0.08},
	"logistician": {"name": "Logistician", "desc": "Units repair 0.4% of their health a second out of combat", "in": ["land", "sea"], "heal": 0.004},
	"inspiring": {"name": "Inspiring", "desc": "Units gain experience 50% faster", "in": ["land", "air", "sea"], "xp": 0.5},
	"reckless": {"name": "Reckless", "desc": "+12% damage, but 10% more damage taken", "in": ["land", "air", "sea"], "dmg": {"*": 0.12}, "taken": 0.1},
	"cautious": {"name": "Cautious", "desc": "12% less damage taken, but 4% less damage", "in": ["land", "air", "sea"], "dmg": {"*": -0.04}, "taken": -0.12},
	"drones": {"name": "Drone Warfare", "desc": "Drones and robots +20% damage", "in": ["land", "air"], "dmg": {"drone": 0.2}},
	"airpower": {"name": "Air Power", "desc": "All aircraft of the group +15% damage", "in": ["air"], "dmg": {"air": 0.15}},
	"ace": {"name": "Air Superiority", "desc": "+25% damage against aircraft", "in": ["air"], "vs": {"air": 0.25}},
	"interdiction": {"name": "Interdiction", "desc": "+20% damage against ground units", "in": ["air"], "vs": {"land": 0.2}},
	"admiral": {"name": "Fleet Gunnery", "desc": "Ships and submarines +15% damage", "in": ["sea"], "dmg": {"naval": 0.15}},
	"hunter": {"name": "Submarine Hunter", "desc": "+30% damage against submarines", "in": ["sea"], "vs": {"submarine": 0.3}},
	"coast": {"name": "Coastal Assault", "desc": "+20% damage against ground units", "in": ["sea"], "vs": {"land": 0.2}},
}
## The traits each nation's officer corps tends to (the rest are rarer).
const DOCTRINE := {
	"usa": ["airpower", "spearhead", "logistician"], "china": ["gunner", "admiral", "drones"],
	"russia": ["gunner", "reckless", "spearhead"], "germany": ["logistician", "cautious", "fortress"], "france": ["spearhead", "admiral", "cautious"], "italy": ["infantry", "admiral", "cautious"], "netherlands": ["admiral", "logistician", "cautious"],
	"iran": ["drones", "infantry", "fortress"], "india": ["gunner", "infantry", "fortress"],
	"japan": ["admiral", "cautious", "logistician"], "turkiye": ["drones", "spearhead", "infantry"],
	"israel": ["airpower", "ace", "inspiring", "spearhead"], "uk": ["admiral", "inspiring", "infantry"],
	"ukraine": ["drones", "inspiring", "fortress"], "north_korea": ["gunner", "reckless", "infantry"],
	"south_korea": ["spearhead", "fortress", "gunner"], "pakistan": ["infantry", "gunner", "fortress"],
	# The regional additions: Ethiopia and Sudan's army fought their recent wars with drones;
	# the Houthis with drones and dug-in infantry; Nigeria with air support against insurgents.
	"yemen": ["infantry", "fortress", "logistician"], "houthis": ["drones", "infantry", "fortress"],
	"ethiopia": ["drones", "infantry", "airpower"], "nigeria": ["infantry", "airpower", "logistician"],
	"sudan": ["drones", "gunner", "infantry"], "south_sudan": ["infantry", "reckless", "fortress"],
}
## Surnames for the generals a nation fields (invented officers).
const NAMES := {
	"usa": ["Hale", "Mercer", "Brooks", "Whitaker", "Calloway", "Dunn", "Reyes", "Holt", "Garrison", "Pike"],
	"china": ["Zhao", "Liu", "Chen", "Wang", "Sun", "Huang", "Ma", "Gao", "Lin", "Xu"],
	"russia": ["Volkov", "Sokolov", "Orlov", "Lebedev", "Morozov", "Kozlov", "Zaitsev", "Belov", "Gromov", "Titov"],
	"germany": ["Hoffmann", "Bauer", "Schneider", "Fischer", "Weber", "Wagner", "Becker", "Schulz", "Keller", "Richter"],
	"france": ["Girard", "Fontaine", "Roussel", "Lambert", "Bonnet", "Mercier", "Chevalier", "Garnier", "Perrin", "Vidal"],
	"italy": ["Rossi", "Ferrari", "Russo", "Bianchi", "Romano", "Colombo", "Ricci", "Marino", "Greco", "Bruno"],
	"netherlands": ["De Vries", "Jansen", "Van den Berg", "Bakker", "Visser", "Smit", "Meijer", "De Jong", "Mulder", "Bos"],
	"iran": ["Rahimi", "Karimi", "Hosseini", "Jafari", "Moradi", "Rostami", "Ahmadi", "Shirazi", "Tehrani", "Bagheri"],
	"india": ["Sharma", "Rathore", "Menon", "Singh", "Nair", "Chauhan", "Rao", "Thapa", "Iyer", "Bhatia"],
	"japan": ["Takeda", "Kuroda", "Sato", "Ishikawa", "Mori", "Fujita", "Ogawa", "Nakamura", "Hayashi", "Kondo"],
	"turkiye": ["Yilmaz", "Demir", "Kaya", "Celik", "Aydin", "Ozturk", "Arslan", "Kurt", "Polat", "Sahin"],
	"israel": ["Ben-Ari", "Levi", "Peretz", "Mizrahi", "Golan", "Avital", "Barak", "Shaked", "Carmel", "Eitan"],
	"uk": ["Ashworth", "Pembroke", "Hollis", "Kerr", "Fairfax", "Llewellyn", "Graham", "Stirling", "Hartley", "Blake"],
	"ukraine": ["Kovalenko", "Bondarenko", "Shevchuk", "Tkachenko", "Moroz", "Kravets", "Savchenko", "Lysenko", "Hnatiuk", "Melnyk"],
	"*": ["Kader", "Haddad", "Santos", "Lima", "Okafor", "Nasser", "Rahman", "Pratama", "Kim", "Park", "Khan", "Farouk"],
	"yemen": ["al-Hamdani", "al-Sanani", "Ba Salem", "al-Hadrami", "al-Awadhi", "al-Yafei", "al-Qadhi", "Bin Brik", "al-Shuaibi", "al-Maqtari"],
	"houthis": ["al-Kibsi", "al-Mutawakkil", "al-Wazir", "al-Daylami", "al-Shami", "al-Hutami", "al-Murtada", "al-Eryani", "al-Hamzi", "al-Sharafi"],
	"ethiopia": ["Tadesse", "Gebremariam", "Alemu", "Bekele", "Desta", "Tesfaye", "Wolde", "Abebe", "Kebede", "Girma"],
	"nigeria": ["Okafor", "Adeyemi", "Bello", "Abubakar", "Eze", "Ogunleye", "Musa", "Nwosu", "Ibrahim", "Oladipo"],
	"sudan": ["Osman", "Abdelrahman", "Hamid", "Babiker", "El-Tayeb", "Mahjoub", "Idris", "Fadlallah", "Suleiman", "Gaafar"],
	"south_sudan": ["Deng", "Malual", "Lual", "Wani", "Lado", "Majok", "Akol", "Nyok", "Ajak", "Bol"],
}

var w: Node
var roster: Array = []        # {id, name, owner, branch, number, traits, kills, level, unit, post, wounded_until, alive}
var candidates := {}          # the player's: branch -> [{name, traits}]
var _serial := 0
var _next_offer := 0.0
var _tick := 0.0
var _ai_next := 0.0
var _led := {}                # group id -> its commander, while he is fit to command (rebuilt each second)
var _men := {}                # group id -> its units (the same)
var _rng := RandomNumberGenerator.new()   # (its own, so that it does not shift the dice of everything else)

func _init(world: Node) -> void:
	w = world
	_rng.seed = randi()
	_start_staff()

func _start_staff() -> void:
	roster.clear()
	candidates.clear()
	_led.clear()
	_men.clear()
	_serial = 0
	_tick = 0.0
	_ai_next = 0.0
	_offer()
	for n in w.ai.nations:
		for i in range(AI_GENERALS):
			_enlist(int(n.id), _branch_for(int(n.id), i))

func ident(owner: int) -> String:
	return Factions.identity(w, owner)

## A rival's first group is on land, its second at sea or in the air where it has either.
func _branch_for(owner: int, i: int) -> String:
	if i % 2 == 0: return "land"
	var others: Array = ["sea", "air"].filter(func(b): return closed(owner, b) == "")
	return "land" if others.is_empty() else others[(owner + i / 2) % others.size()]

func _pick(list: Array) -> Variant:
	return list[_rng.randi() % list.size()]

func _name_for(owner: int, branch := "land") -> String:
	var pool: Array = NAMES.get(ident(owner), NAMES["*"])
	var rank := "Adm." if branch == "sea" else ("Air Marshal" if branch == "air" and ident(owner) in AIR_MARSHALS else "Gen.")
	var taken: Array = roster.filter(func(g): return g.alive).map(func(g): return _surname(g.name))
	for b in candidates: taken.append_array(candidates[b].map(func(c): return _surname(c.name)))   # different candidates are different people
	var fresh: Array = pool.filter(func(n): return not n in taken)
	if not fresh.is_empty(): return "%s %s" % [rank, _pick(fresh)]
	for i in range(30):
		var n := "%s. %s" % [_pick(INITIALS), _pick(pool)]   # (a nation with more commanders than names)
		if not n in taken: return "%s %s" % [rank, n]
	return "%s %s %d" % [rank, _pick(pool), _serial]

static func _surname(name: String) -> String:
	for rank in ["Gen. ", "Adm. ", "Air Marshal "]: name = name.trim_prefix(rank)
	return name

static func traits_of(branch: String) -> Array:
	return TRAITS.keys().filter(func(t): return branch in TRAITS[t]["in"])

func _traits_for(owner: int, branch := "land") -> Array:
	var all := traits_of(branch)
	var favoured: Array = DOCTRINE.get(ident(owner), []).filter(func(t): return t in all)
	var first: String = _pick(favoured) if not favoured.is_empty() and _rng.randf() < 0.75 else _pick(all)
	var second: String = first
	while second == first:
		second = _pick(favoured) if favoured.size() > 1 and _rng.randf() < 0.5 else _pick(all)
	return [first, second]

func _new(owner: int, name: String, traits: Array, branch := "land") -> Dictionary:
	_serial += 1
	var used: Array = of(owner, branch).map(func(o): return int(o.number))
	var number := 1
	while number in used: number += 1
	var g := {"id": _serial, "name": name, "owner": owner, "branch": branch, "number": number, "traits": traits, "kills": 0, "level": 1, "unit": null, "post": null, "wounded_until": 0.0, "alive": true}
	roster.append(g)
	return g

func _enlist(owner: int, branch := "land") -> Dictionary:
	return _new(owner, _name_for(owner, branch), _traits_for(owner, branch), branch)

## One more for the list of `branch`: another surname and another first skill than those already on it, so that there is a choice.
func _candidate(branch: String) -> Dictionary:
	var rows: Array = candidates.get(branch, [])
	var c := {}
	for i in range(40):
		c = {"name": _name_for(0, branch), "traits": _traits_for(0, branch)}
		if not rows.any(func(o): return o.traits[0] == c.traits[0] or o.name.get_slice(" ", o.name.get_slice_count(" ") - 1) == c.name.get_slice(" ", c.name.get_slice_count(" ") - 1)): break
	return c

func _offer() -> void:
	candidates.clear()
	for b in BRANCHES:
		candidates[b] = []
		for i in range(CANDIDATES): candidates[b].append(_candidate(b))
	_next_offer = w.game_time + REFRESH

# ---------------------------------------------------------------- buying a group

func hire_cost(owner := 0) -> float:
	return FIRST_PRICE + PRICE_STEP * of(owner).size()

## The groups of `owner`, of one branch or of all.
func of(owner: int, branch := "") -> Array:
	return roster.filter(func(g): return g.alive and int(g.owner) == owner and (branch == "" or g.branch == branch))

static func branch_of(u: Dictionary) -> String:
	return "air" if u.get("fly", false) else ("sea" if u.get("naval", false) else "land")

static func _counts(key: String) -> bool:
	return not key in SPENT and not key in Prices.ONE_USE

## Why `owner` has no groups of `branch`: a nation without ships has no admirals. "" when it has.
func closed(owner: int, branch: String) -> String:
	if branch == "land": return ""
	var kinds: Array = w.AIR if branch == "air" else w.NAVAL
	for key in kinds:
		if _counts(key) and w.unit_defs.has(key) and w.unit_allowed(owner, key): return ""
	if w.units.any(func(u): return not u.dead and int(u.owner) == owner and branch_of(u) == branch and _counts(u.key)): return ""
	return "Your nation has no %s." % ("combat aircraft" if branch == "air" else "warships")

## The player buys a group: candidate `index` takes command, and the chosen units that fit join.
func hire(index: int, branch := "land") -> String:
	var rows: Array = candidates.get(branch, [])
	if index < 0 or index >= rows.size(): return ""
	var why := closed(0, branch)
	if why != "": return why
	var cost := hire_cost()
	if not w.economy.pay({"money": cost}): return "Another group costs $%d." % int(cost)
	var c: Dictionary = rows[index]
	rows.remove_at(index)
	var g := _new(0, c.name, c.traits, branch)
	rows.append(_candidate(branch))
	var chosen: Array = w.units.filter(func(u): return u.get("selected", false) and int(u.get("battle_group", 0)) == 0 and blocked(g, u) == "")
	var joined := add(g, chosen)
	return "%s formed under %s%s" % [title(g), g.name, ", with the %d unit%s you had selected." % [joined, "" if joined == 1 else "s"] if joined > 0 else ". Now give it units."]

## The group is broken up; its units stay.
func dismiss(g: Dictionary) -> String:
	g.alive = false
	_release(g)
	for u in w.units:
		if int(u.get("battle_group", 0)) == int(g.id): u.erase("battle_group")
	_rebuild()
	return "%s is disbanded. Its units stay with you." % title(g)

static func title(g: Dictionary) -> String:
	var n := int(g.number)
	var suffix: String = "th" if n % 100 in [11, 12, 13] else str({1: "st", 2: "nd", 3: "rd"}.get(n % 10, "th"))
	return "%d%s %s" % [n, suffix, BRANCHES[g.branch].group]

# ---------------------------------------------------------------- its units

static func capacity(g: Dictionary) -> int:
	return roundi(int(BRANCHES[g.branch].size) * strength(g))

## Its units on the map. (Those aboard a transport are away until they land.)
func members(g: Dictionary) -> Array:
	return w.units.filter(func(u): return not u.dead and int(u.get("battle_group", 0)) == int(g.id) and int(u.owner) == int(g.owner))

func group_of(u: Dictionary):
	var id := int(u.get("battle_group", 0))
	if id == 0: return null
	for g in roster:
		if g.alive and int(g.id) == id and int(g.owner) == int(u.owner): return g
	return null

## Why `u` cannot belong to group `g`, or "".
func blocked(g: Dictionary, u) -> String:
	if u == null or u.dead or int(u.owner) != int(g.owner): return "Select your own units first."
	if branch_of(u) != g.branch or not _counts(u.key) or (g.branch == "land" and float(u.get("dmg", 0.0)) <= 0.0):
		return "%s takes only %s." % [title(g), BRANCHES[g.branch].units]
	if u.get("captive", false) or u.get("partisan", false) or u.has("convoy") or u.has("wave"): return "That unit is not free."
	return ""

## Units of `list` that fit join `g`, out of any other group, while there is room. How many joined.
func add(g: Dictionary, list: Array) -> int:
	var room := capacity(g) - _strength_on_paper(g)
	var n := 0
	for u in list:
		if n >= room: break
		if int(u.get("battle_group", 0)) == int(g.id) or blocked(g, u) != "": continue
		_leave(u)
		u.battle_group = int(g.id)
		n += 1
	if n > 0: _rebuild()
	return n

## Members on the map and aboard transports: a group does not fill up behind those who are at sea.
func _strength_on_paper(g: Dictionary) -> int:
	var n := 0
	for u in w.units:
		if u.dead or int(u.owner) != int(g.owner): continue
		if int(u.get("battle_group", 0)) == int(g.id): n += 1
		for c in u.get("cargo", []):
			if int(c.get("battle_group", 0)) == int(g.id): n += 1
	if w.get("divisions") != null:
		for d in w.divisions.all:
			if d.has("lift"):
				for c in d.lift.aboard:
					if int(c.get("battle_group", 0)) == int(g.id): n += 1
	return n

func remove(list: Array) -> int:
	var n := 0
	for u in list:
		if int(u.get("battle_group", 0)) > 0:
			_leave(u)
			n += 1
	if n > 0: _rebuild()
	return n

func _leave(u: Dictionary) -> void:
	var g = general_of(u)
	if g != null: _release(g)
	u.erase("battle_group")

## Units of `owner` that could join `g` and belong to no group, the nearest to it first.
func free_for(g: Dictionary) -> Array:
	var out: Array = w.units.filter(func(u): return int(u.owner) == int(g.owner) and int(u.get("battle_group", 0)) == 0 and blocked(g, u) == "")
	var at: Vector3 = place_of(g)
	if at != Vector3.INF: out.sort_custom(func(a, b): return a.node.position.distance_squared_to(at) < b.node.position.distance_squared_to(at))
	return out

## Where the group is: its commander's unit, any of its units, or its airfield.
func place_of(g: Dictionary) -> Vector3:
	if g.unit != null and not g.unit.dead: return g.unit.node.position
	var men := members(g)
	if not men.is_empty(): return men[0].node.position
	if g.post != null and not g.post.dead: return g.post.root.position
	return Vector3.INF

# ---------------------------------------------------------------- the commander

## Commander `g` leads from unit `u`, which joins the group.
func assign(g: Dictionary, u) -> String:
	var why := assign_blocked(g, u)
	if why != "": return why
	if int(u.get("battle_group", 0)) != int(g.id):
		_leave(u)
		u.battle_group = int(g.id)
	_release(g)
	g.unit = u
	u.general = g.id
	_rebuild()
	return "%s takes command from the %s." % [g.name, w.unit_defs.get(u.key, {}).get("name", u.key)]

func assign_blocked(g: Dictionary, u) -> String:
	if not g.alive: return "Gone."
	if float(g.wounded_until) > w.game_time: return "Out of action: %ds." % ceili(float(g.wounded_until) - w.game_time)
	if g.branch == "air": return "An air commander leads from an airfield."
	var why := blocked(g, u)
	if why != "": return why
	if int(u.get("battle_group", 0)) != int(g.id) and _strength_on_paper(g) >= capacity(g): return "%s is full." % title(g)
	if u.has("general") and int(u.general) != int(g.id): return "That unit already carries a commander."
	return ""

func _release(g: Dictionary) -> void:
	if g.unit != null:
		if int(g.unit.get("general", -1)) == int(g.id): g.unit.erase("general")
		for passenger in g.unit.get("cargo", []):
			if int(passenger.get("general", -1)) == int(g.id): passenger.general = -1
	g.unit = null

## The commander who rides with `u`.
func general_of(u: Dictionary):
	if not u.has("general"): return null
	for g in roster:
		if g.alive and int(g.id) == int(u.general): return g
	return null

## The commander whose traits work for `u`, or null.
func commander(u: Dictionary):
	var g = _led.get(int(u.get("battle_group", 0)))
	return g if g != null and int(g.owner) == int(u.get("owner", -1)) else null

## Once a second, and after every change: who belongs where, who leads from where, and who is fit to.
func _rebuild() -> void:
	_led.clear()
	_men.clear()
	var live := {}
	for g in roster:
		if g.alive:
			live[int(g.id)] = g
			_men[int(g.id)] = []
	for u in w.units:
		var id := int(u.get("battle_group", 0))
		if id == 0 or u.dead: continue
		if live.has(id) and int(u.owner) == int(live[id].owner): _men[id].append(u)
		else: u.erase("battle_group")   # its group is gone
	for id in live:
		var g: Dictionary = live[id]
		if g.branch == "land": _muster(g)
		if float(g.wounded_until) > w.game_time: continue
		if g.branch == "air":
			if g.post == null and not _men[id].is_empty(): g.post = _seat(int(g.owner))
			if g.post != null: _led[id] = g
			continue
		if g.unit == null or g.unit.dead:
			g.unit = null
			var best = null
			for u in _men[id]:
				if not u.has("general") and (best == null or _worth(u) > _worth(best)): best = u
			if best != null:
				g.unit = best
				best.general = g.id
		if g.unit != null: _led[id] = g

## A carrier is the flagship before anything else.
func _worth(u: Dictionary) -> float:
	return float(u.max_hp) + (1000000.0 if u.key == "carrier" else 0.0)

## A division led by a commander is his group: men who join it join the group, while there is room (divisions.gd).
func _muster(g: Dictionary) -> void:
	if g.unit == null or g.unit.dead or int(g.unit.get("division", 0)) == 0: return
	var id := int(g.unit.division)
	var room: int = capacity(g) - _strength_on_paper(g)
	for u in w.units:
		if room <= 0: return
		if int(u.get("division", 0)) == id and int(u.get("battle_group", 0)) == 0 and blocked(g, u) == "":
			u.battle_group = int(g.id)
			_men[int(g.id)].append(u)
			room -= 1

func _seat(owner: int) -> Variant:
	for key in SEATS:
		for b in w.buildings:
			if b.key == key and int(b.owner) == owner and b.built and not b.dead: return b
	return null

static func strength(g: Dictionary) -> float:
	return 1.0 + 0.25 * (int(g.level) - 1)

# ---------------------------------------------------------------- what the traits do

func _class(u: Dictionary) -> Array:
	var base: String = preload("res://scripts/additional_factions.gd").base(str(u.get("key", "")))
	var out := ["*"]
	if u.get("fly", false): out.append("air")
	elif u.get("naval", false):
		out.append("naval")
		if base in SUBMARINES: out.append("submarine")
	else:
		out.append("land")
		if base in w.infantry_keys: out.append("infantry")
		elif base in w.armor_keys: out.append("armor")
	if base in ARTILLERY: out.append("artillery")
	if base in DRONES: out.append("drone")
	return out

## The damage `source` deals to `target` (world.damage).
func damage_mult(source: Dictionary, target := {}) -> float:
	var g = commander(source)
	if g == null or source.get("is_building", false): return 1.0
	var m := 1.0
	var cls := _class(source)
	for t in g.traits:
		var dmg: Dictionary = TRAITS[t].get("dmg", {})
		for c in dmg:
			if c in cls: m += float(dmg[c]) * strength(g)
		if TRAITS[t].has("vs") and not target.is_empty():
			var against := _class(target)
			for c in TRAITS[t].vs:
				if c in against: m += float(TRAITS[t].vs[c]) * strength(g)
	return maxf(m, 0.5)

## The damage `target` takes.
func taken_mult(target: Dictionary) -> float:
	var g = commander(target)
	if g == null or target.get("is_building", false): return 1.0
	var m := 1.0
	for t in g.traits:
		m += float(TRAITS[t].get("taken", 0.0)) * strength(g)
		if TRAITS[t].has("taken_infantry") and "infantry" in _class(target): m += float(TRAITS[t].taken_infantry) * strength(g)
	return clampf(m, 0.5, 1.5)

func xp_mult(source: Dictionary) -> float:
	var g = commander(source)
	return 1.0 + float(TRAITS.inspiring.xp) * strength(g) if g != null and "inspiring" in g.traits else 1.0

## An enemy killed by a unit of a group: the commander's record.
func credit_kill(source: Dictionary) -> void:
	var g = commander(source)
	if g == null: return
	g.kills = int(g.kills) + 1
	var lvl := 1
	for i in range(LEVELS.size()):
		if int(g.kills) >= int(LEVELS[i]): lvl = i + 1
	if lvl > int(g.level):
		g.level = lvl
		if int(g.owner) == 0:
			w.hud.notice("%s of the %s rises to level %d after %d kills: traits +%d%%, room for %d units." % [g.name, title(g), lvl, int(g.kills), roundi((strength(g) - 1.0) * 100.0), capacity(g)])

# ---------------------------------------------------------------- losses

## The unit carrying a commander is gone (world.kill).
func unit_lost(u: Dictionary) -> void:
	for g in roster.duplicate():
		if g.alive and g.unit != null and is_same(g.unit, u):
			_lose_command(g)
	u.erase("general")
	u.erase("battle_group")
	_rebuild()

func _lose_command(g: Dictionary) -> void:
	var where := "airfield" if g.branch == "air" else ("flagship" if g.branch == "sea" else "command vehicle")
	g.unit = null
	g.post = null
	if _rng.randf() < 0.5:
		_fall(g, "killed in action")
	else:
		g.wounded_until = w.game_time + WOUNDED
		if int(g.owner) == 0:
			w.hud.notice("%s escaped the loss of the %s, wounded. The %s fights without its commander for 2 minutes." % [g.name, where, title(g)])

func _fall(g: Dictionary, how: String) -> void:
	g.alive = false
	g.unit = null
	var d: Node = w.diplomacy
	var owner: int = int(g.owner)
	if w.get("support") != null and w.support != null:
		w.support.change(owner, -4.0 * w.support.sensitivity(owner))
		for enemy in d.enemies_of(owner):
			w.support.change(enemy, 2.0)
	if owner == 0:
		var next := succeed(g)
		w.hud.notice("%s has been %s. %s takes over the %s in 2 minutes." % [g.name, how, next.name, title(next)])
	elif d.at_war(0, owner):
		w.hud.notice("%s of %s has been %s." % [g.name, d.name_of(owner), how])
	_rebuild()

## A deputy takes over the group of `g`, who is gone: one of the same traits, and a new start.
func succeed(g: Dictionary) -> Dictionary:
	g.alive = false
	_release(g)
	var branch: String = g.branch
	var other := _traits_for(int(g.owner), branch).filter(func(t): return t != g.traits[0])
	var next := _new(int(g.owner), _name_for(int(g.owner), branch), [g.traits[0], other[0]], branch)
	next.number = g.number
	next.wounded_until = w.game_time + WOUNDED
	for u in w.units:
		if int(u.get("battle_group", 0)) == int(g.id): u.battle_group = int(next.id)
		for c in u.get("cargo", []):
			if int(c.get("battle_group", 0)) == int(g.id): c.battle_group = int(next.id)
	if w.get("divisions") != null:
		for d in w.divisions.all:
			if d.has("lift"):
				for c in d.lift.aboard:
					if int(c.get("battle_group", 0)) == int(g.id): c.battle_group = int(next.id)
	_rebuild()
	return next

## An assassination (espionage.gd): the nation's most senior commander dies.
func assassinated(owner: int) -> String:
	var mine := of(owner)
	if mine.is_empty():
		return ""
	mine.sort_custom(func(a, b): return int(a.kills) > int(b.kills))
	var g: Dictionary = mine[0]
	var name: String = g.name
	_release(g)
	_fall(g, "assassinated")
	return name

# ---------------------------------------------------------------- time

## Once a second: the offer, wounds, airfields lost, healing under a Logistician, the rivals' groups.
func update(delta: float) -> void:
	_tick += delta
	if _tick < 1.0:
		return
	var dt := _tick
	_tick = 0.0
	if w.game_time >= _next_offer:
		_offer()
	preload("res://scripts/veterancy.gd").update(w, dt)   # Heroic units' field repairs
	for g in roster.duplicate():
		if g.alive and g.branch == "air" and g.post != null and (g.post.dead or int(g.post.owner) != int(g.owner)): _lose_command(g)
	_rebuild()
	for id in _led:
		var g: Dictionary = _led[id]
		if not "logistician" in g.traits: continue
		for u in _men[id]:
			if u.hp < u.max_hp and w.game_time - float(u.get("last_hit", -100.0)) >= 8.0:
				u.hp = minf(float(u.max_hp), float(u.hp) + float(u.max_hp) * float(TRAITS.logistician.heal) * strength(g) * dt)
	_ai_staff()

## The rivals: two groups for nothing, as from the start; more for the price you pay, when there are units to put in them.
func _ai_staff() -> void:
	if w.game_time < _ai_next or w.ai == null:
		return
	_ai_next = w.game_time + 20.0
	for n in w.ai.nations:
		var owner: int = int(n.id)
		if n.defeated:
			continue
		if of(owner).size() < AI_GENERALS and w.game_time - float(n.get("general_lost_at", -1000.0)) > 240.0:
			_enlist(owner, "land" if of(owner, "land").is_empty() else _branch_for(owner, 1))
			n.general_lost_at = w.game_time
		var left := {"land": 0, "air": 0, "sea": 0}   # units no group has room for
		for branch in BRANCHES:
			var groups := of(owner, branch)
			for g in groups: add(g, free_for(g))
			left[branch] = w.units.filter(func(u): return int(u.owner) == owner and int(u.get("battle_group", 0)) == 0 and branch_of(u) == branch and blocked({"owner": owner, "branch": branch, "number": 1}, u) == "").size()
		for branch in BRANCHES:
			if left[branch] * 2 < int(BRANCHES[branch].size) or float(n.money) < hire_cost(owner) * 3.0: continue
			n.money -= hire_cost(owner)
			var g := _enlist(owner, branch)
			add(g, free_for(g))
			break   # one at a time
	_rebuild()

func traits_text(g: Dictionary) -> String:
	return " · ".join(PackedStringArray(g.traits.map(func(t): return TRAITS[t].name)))

# ---------------------------------------------------------------- save

## (The units carry their group's number: save.gd, airlift.gd, projection.gd.)
func capture() -> Dictionary:
	var alive: Array = w.units.filter(func(u): return not u.dead)
	var out := []
	for g in roster:
		if not g.alive:
			continue
		out.append({"id": g.id, "name": g.name, "owner": g.owner, "branch": g.branch, "number": g.number, "traits": g.traits, "kills": g.kills, "level": g.level,
			"wounded_until": g.wounded_until, "unit": alive.find(g.unit) if g.unit != null else -1})
	return {"roster": out, "candidates": candidates, "serial": _serial, "next_offer": _next_offer}

func restore(data: Dictionary) -> void:
	for u in w.units: u.erase("general")
	_tick = 0.0
	_ai_next = 0.0
	if data.is_empty():
		for u in w.units: u.erase("battle_group")
		_start_staff()
		return
	roster.clear()
	var alive: Array = w.units.filter(func(u): return not u.dead)
	for s in data.get("roster", []):
		var i := int(s.get("unit", -1))
		var unit = alive[i] if i >= 0 and i < alive.size() else null
		# A save from before the battle groups: a general of the field becomes the commander of a group of one.
		var branch: String = str(s.get("branch", "sea" if unit != null and unit.get("naval", false) else ("air" if "airpower" in s.traits else "land")))
		if branch == "air": unit = null
		var traits: Array = Array(s.traits).filter(func(t): return TRAITS.has(t))
		var g := {"id": int(s.id), "name": str(s.name), "owner": int(s.owner), "branch": branch, "number": int(s.get("number", of(int(s.owner), branch).size() + 1)), "traits": traits, "kills": int(s.kills), "level": int(s.level),
			"unit": unit, "post": null, "wounded_until": float(s.get("wounded_until", 0.0)), "alive": true}
		if unit != null and not unit.get("cargo", []).any(func(c): return int(c.get("general", -1)) == int(g.id)):
			unit.general = g.id
			unit.battle_group = g.id
		roster.append(g)
	_serial = int(data.get("serial", roster.size()))
	_next_offer = float(data.get("next_offer", w.game_time + REFRESH))
	if data.get("candidates") is Dictionary: candidates = data.candidates.duplicate(true)
	else: _offer()
	_rebuild()

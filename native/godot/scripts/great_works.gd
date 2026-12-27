extends RefCounted
## Great national works: what a rich state does with its money (native/LATE-GAME-2026-12-27.md).
##
## Six works, one of each for a nation, two under way at most. Each is a building on its own hex, raised in four stages by
## contractors (no worker of yours) and paid for stage by stage out of the treasury. Like the real ones they seldom cost what
## was promised: after the groundworks an audit says what the rest will really come to, and the government pays or cuts the
## work back. A work can be bombed like anything else; what was learned makes the second one half as dear.
##
## Nearly all of what they give is not money (a treasury that grows by spending would only move the problem). What stands
## counts toward the reserve of an economic victory, up to half of it (victory.gd).
##
## A work that stands can be extended twice, as the real ones are: the next line, the next reactor. By then the builders know
## what it costs, so an extension does not run over.
##
## A World Expo or the Games can be held again and again, each dearer than the last: friends for money.
##
## Rivals set money aside for all this in years of peace (`fund`), and choose by their policy at home.

const Doctrine := preload("res://scripts/national_doctrine.gd")
const Factions := preload("res://scripts/factions.gd")
const Ladder := preload("res://scripts/progression.gd")
const STEP := 1.0
const MOST := 2                     # under way at once
const STAGES := ["Planning and design", "Groundworks", "Structure", "Commissioning"]
const SHARES := [0.15, 0.25, 0.35, 0.25]
const STAGE_TIME := 60.0
const CUT := 0.7                    # what a work that was cut back still gives
const AGAIN := 0.5                  # stages after the first, of one that was built before and destroyed
const RESERVE_SHARE := 0.5
## over: what these works run over on average. gives: the names of additional_powers.bonus, or this file's own readers.
const WORKS := {
	"workRail": {"name": "High-Speed Railway", "cost": 9000.0, "over": 0.45, "era": 3, "hp": 1500,
		"gives": {"rail": 1.0, "prodPct": 0.05},
		"text": "Every town of yours counts as joined to the capital by rail, whatever happens to the roads: factories there work 25% faster and are not cut off. All production +5%."},
	"workWater": {"name": "National Water Scheme", "cost": 7000.0, "over": 0.35, "era": 3, "hp": 1300,
		"gives": {"foodPct": 0.5, "happiness": 5.0, "health": 10.0},
		"text": "Farms yield half as much again. Health +10, happiness +5."},
	"workCapital": {"name": "New Capital District", "cost": 11000.0, "over": 0.4, "era": 3, "hp": 2000,
		"gives": {"homes": 700.0, "happiness": 8.0, "admin": 0.1},
		"text": "Homes for 700 people. Happiness +8, and the administration reaches 10% more of the taxes."},
	"workFusion": {"name": "Fusion Power Plant", "cost": 13000.0, "over": 0.75, "era": 4, "hp": 1800,
		"gives": {"heat": 1.0, "prodPct": 0.15, "buildPct": 0.2},
		"text": "600 MW, and homes that need no gas in winter. Production +15%, construction +20%."},
	"workSpaceport": {"name": "National Spaceport", "cost": 10000.0, "over": 0.5, "era": 4, "hp": 1300,
		"gives": {"researchPct": 0.25, "launch": 0.5},
		"text": "Research +25%. Satellites go up at half the price."},
	"workShield": {"name": "National Air Shield", "cost": 12000.0, "over": 0.6, "era": 4, "hp": 1900,
		"gives": {"interceptPct": 0.08, "rounds": 0.5},
		"text": "One command for every battery: each missile you fire at has 8 points more chance of being hit, and interceptors come at half the price."},
}
## Extensions: the first and the second, as a part of what the work was promised for. Each adds `gives` once more.
const EXTEND := [0.7, 1.1]
const EXTEND_TIME := 120.0
const EXTENSIONS := {
	"workRail": {"name": "Next line", "gives": {"prodPct": 0.04, "admin": 0.04}, "text": "Production +4%, and the administration reaches 4% more of the taxes."},
	"workWater": {"name": "Next plant", "gives": {"foodPct": 0.2, "happiness": 2.0, "health": 4.0}, "text": "Farms yield 20% more. Health +4, happiness +2."},
	"workCapital": {"name": "Next quarter", "gives": {"homes": 500.0, "happiness": 3.0, "admin": 0.03}, "text": "Homes for 500 more. Happiness +3, and 3% more of the taxes come in."},
	"workFusion": {"name": "Next reactor", "gives": {"prodPct": 0.06, "buildPct": 0.08}, "text": "Production +6%, construction +8%."},
	"workSpaceport": {"name": "Next launch pad", "gives": {"researchPct": 0.1, "launch": 0.1}, "text": "Research +10%, and satellites go up for another tenth less."},
	"workShield": {"name": "Next layer", "gives": {"interceptPct": 0.04, "rounds": 0.1}, "text": "Another 4 points of chance to hit each missile, and interceptors a tenth cheaper."},
}
## What nations call theirs. Names of real programmes; a nation without one builds under the plain name.
const NAMES := {
	"workRail": {"usa": "California High-Speed Rail", "uk": "High Speed 2", "france": "Grand Paris Express", "germany": "Stuttgart 21", "italy": "Turin-Lyon Base Tunnel", "japan": "Chuo Shinkansen",
		"china": "CR450 Network", "russia": "Moscow-St Petersburg High-Speed Line", "india": "Mumbai-Ahmedabad Bullet Train", "indonesia": "Whoosh Line", "saudi": "Saudi Landbridge", "iran": "Tehran-Isfahan High-Speed Line",
		"iraq": "Development Road", "australia": "Inland Rail", "israel": "Tel Aviv Metro", "pakistan": "Main Line 1", "netherlands": "HSL-Zuid", "nigeria": "Lagos-Kano Railway", "ethiopia": "Addis Ababa-Djibouti Railway", "south_korea": "Great Train Express"},
	"workWater": {"usa": "Delta Conveyance", "uk": "Thames Tideway", "netherlands": "Delta Works", "china": "South-North Water Transfer", "israel": "Sorek Desalination Works", "saudi": "Ras Al-Khair Works", "egypt": "New Delta Project",
		"india": "River Interlinking Project", "ethiopia": "Grand Renaissance Dam", "turkiye": "Southeastern Anatolia Project", "italy": "MOSE Barrier", "pakistan": "Diamer-Bhasha Dam", "iran": "Persian Gulf Water Transfer"},
	"workCapital": {"egypt": "New Administrative Capital", "indonesia": "Nusantara", "saudi": "NEOM", "china": "Xiong'an New Area", "south_korea": "Sejong City", "india": "Amaravati", "nigeria": "Eko Atlantic", "brazil": "Brasilia Extension", "iran": "Makran Capital"},
	"workFusion": {"usa": "SPARC Power Plant", "uk": "STEP Fusion", "france": "ITER", "china": "BEST Tokamak", "japan": "JT-60 Power Plant", "south_korea": "K-DEMO", "russia": "T-15 Power Plant", "germany": "Wendelstein Power Plant"},
	"workSpaceport": {"usa": "Cape Canaveral Complex", "france": "Guiana Space Centre", "russia": "Vostochny Cosmodrome", "china": "Wenchang Launch Site", "india": "Kulasekarapattinam Spaceport", "japan": "Tanegashima Space Centre",
		"uk": "SaxaVord Spaceport", "australia": "Bowen Spaceport", "brazil": "Alcantara Launch Centre", "iran": "Chabahar Space Centre", "south_korea": "Naro Space Centre", "israel": "Palmachim Launch Site", "north_korea": "Sohae Launching Station"},
	"workShield": {"usa": "Golden Dome", "turkiye": "Steel Dome", "germany": "European Sky Shield", "italy": "Michelangelo Dome", "india": "Sudarshan Chakra", "south_korea": "Korean Missile Defence"},
}
const FAIRS := ["World Expo", "International Games"]
const FAIR_COST := 5000.0
const FAIR_RISE := 1.5
const FAIR_TIME := 120.0
const FAIR_REST := 300.0
const KEEP := 1500.0                # a rival's treasury stays above this when it sets money aside
const FUND_MOST := 8000.0

var w: Node
var books := {}      # nation -> {key: {stage, paid, share, over, told, hold, waiting, done, ruined}}
var fairs := {}      # nation -> {held, left, next, paid}
var fund := {}       # rival -> money set aside for works, rebuilding and aid
var opened: Array = []   # [game time, nation, key]: the record of the match
var _sum := {}       # nation -> {stat: value} of what stands and works
var _t := 0.0
var _slow := 0.0
var told := false    # the hint about a full treasury was given

func _init(world: Node) -> void:
	w = world

static func is_work(key: String) -> bool:
	return WORKS.has(key)

## The building definitions (gameplay_rules.gd). What the site costs is the first stage; the others are paid as they come.
static func define(defs: Dictionary) -> void:
	for key in WORKS:
		var a: Dictionary = WORKS[key]
		var def: Dictionary = defs.techPark.duplicate(true)
		def.name = a.name
		def.desc = a.text
		def.hp = a.hp
		def.cost = {"money": roundf(float(a.cost) * float(SHARES[0]))}
		def.erase("base_cost")
		def.buildTime = STAGE_TIME * STAGES.size()
		def.trains = []
		def.provides = {}
		def.cat = "civic"
		def.unique = true
		defs[key] = def

func enabled() -> bool:
	return w.modes == null or not w.modes.active()

func name_for(owner: int, key: String) -> String:
	return str(NAMES.get(key, {}).get(Factions.identity(w, owner), WORKS[key].name))

func book(owner: int, key: String) -> Dictionary:
	return books.get(owner, {}).get(key, {})

func site(owner: int, key: String):
	for b in w.buildings:
		if b.key == key and b.owner == owner and not b.dead: return b
	return null

func under_way(owner: int) -> Array:
	return w.buildings.filter(func(b): return WORKS.has(b.key) and b.owner == owner and not b.dead and not b.built)

## Sites and extensions together: what the contractors have on their hands.
func busy(owner: int) -> int:
	return under_way(owner).size() + standing(owner).filter(func(b): return book(owner, b.key).has("extend")).size()

func standing(owner: int) -> Array:
	return w.buildings.filter(func(b): return WORKS.has(b.key) and b.owner == owner and not b.dead and b.built)

## Why `owner` may not begin this work now ("" when it may). The place itself is world.site_problem's business.
func blocked(owner: int, key: String) -> String:
	if not enabled(): return "Not in this kind of match"
	if Ladder.on(w) and Ladder.era_of(w, owner) < int(WORKS[key].era): return "Opens in the %s" % Ladder._name(w, int(WORKS[key].era))
	if site(owner, key) != null: return "You have it" if owner == 0 else "Built"
	if busy(owner) >= MOST: return "%d works are under way already" % MOST
	return ""

# ---------------------------------------------------------------- what they give

## Read from many places many times a second: only a look in a table.
func bonus(owner: int, stat: String) -> float:
	return float(_sum.get(owner, {}).get(stat, 0.0))

func refresh() -> void:
	_sum.clear()
	var counted := {}   # (a second one, taken in a war, adds nothing)
	for b in w.buildings:
		if not WORKS.has(b.key) or b.dead or not b.built or w.disabled(b) or b.has("holder") or counted.has([b.owner, b.key]): continue
		counted[[b.owner, b.key]] = true
		var mine: Dictionary = _sum.get_or_add(int(b.owner), {})
		var share := float(book(b.owner, b.key).get("share", 1.0))
		for stat in WORKS[b.key].gives: mine[stat] = float(mine.get(stat, 0.0)) + float(WORKS[b.key].gives[stat]) * share
		var more: Dictionary = EXTENSIONS[b.key].gives
		for stat in more: mine[stat] = float(mine.get(stat, 0.0)) + float(more[stat]) * int(book(b.owner, b.key).get("extended", 0))
		if b.key == "workRail" and b.owner > 0: mine.prodPct = float(mine.get("prodPct", 0.0)) + 0.15 * share   # (a rival has no factories by rail: ai.gd counts one pace for all)

## Paid into works that stand: part of a nation's wealth (victory.gd).
func invested(owner: int) -> float:
	var sum := 0.0
	for b in standing(owner): sum += float(book(owner, b.key).get("paid", 0.0))
	return sum

# ---------------------------------------------------------------- building one

## A site was laid out, and its first stage paid (world.build_site, _begin).
func begun(b: Dictionary, paid: float) -> void:
	var a: Dictionary = WORKS[b.key]
	var mine: Dictionary = books.get_or_add(int(b.owner), {})
	var again: bool = mine.get(b.key, {}).get("ruined", false)
	# Nine in ten run over, and some by far more than the average.
	var over := 0.0 if randf() < 0.1 else float(a.over) * randf_range(0.45, 1.55)
	mine[b.key] = {"stage": 0, "bought": 1, "paid": paid, "share": 1.0, "over": over * (0.5 if again else 1.0), "again": again, "told": false, "hold": false, "waiting": false, "done": false, "ruined": false, "extended": 0}
	var name := name_for(b.owner, b.key)
	if b.owner == 0: w.hud.notice("%s begins: %s. Contractors build it; each stage is paid from the treasury as it starts." % [name, STAGES[0].to_lower()], b.root.position)
	else: w.hud.notice("World news: %s begins a great work, %s." % [w.diplomacy.name_of(b.owner), name])

## What stage `i` costs, as far as anybody knows today.
func price(owner: int, key: String, i: int) -> float:
	var a: Dictionary = WORKS[key]
	var r := book(owner, key)
	if i == 0: return roundf(float(a.cost) * float(SHARES[0]))
	var cost := float(a.cost) * float(SHARES[i]) * (AGAIN if r.get("again", false) else 1.0)
	if i >= 2 and r.get("told", false): cost += float(a.cost) * float(r.over) * (AGAIN if r.get("again", false) else 1.0) * float(SHARES[i]) / (float(SHARES[2]) + float(SHARES[3]))
	return roundf(cost / 10.0) * 10.0

## All that is still to be paid.
func left(owner: int, key: String) -> float:
	var sum := 0.0
	for i in range(int(book(owner, key).get("bought", 0)), STAGES.size()): sum += price(owner, key, i)
	return sum

func _pay(owner: int, amount: float) -> bool:
	if owner == 0: return w.economy.pay({"money": amount})
	return spend(owner, amount)

func has(owner: int) -> float:
	if owner == 0: return float(w.economy.res.money)
	var n = w.market.ai_nation(owner)
	return float(fund.get(owner, 0.0)) + (maxf(0.0, float(n.money) - KEEP) if n != null else 0.0)

## A rival pays out of what it set aside, then out of what its treasury can spare.
func spend(owner: int, amount: float) -> bool:
	if has(owner) < amount: return false
	var saved := minf(amount, float(fund.get(owner, 0.0)))
	fund[owner] = float(fund.get(owner, 0.0)) - saved
	w.market.ai_nation(owner).money -= amount - saved
	return true

## Stop the contractors, or call them back: a stage that is paid for is paid for.
func hold(key: String) -> String:
	var r := book(0, key)
	if r.is_empty(): return ""
	r.hold = not r.hold
	return "%s: work %s." % [name_for(0, key), "stopped" if r.hold else "goes on"]

func may_cut(owner: int, key: String) -> bool:
	var r := book(owner, key)
	return r.get("told", false) and float(r.over) > 0.0 and int(r.bought) < STAGES.size() and float(r.share) == 1.0

## Smaller than it was promised, at the price that was promised.
func cut_back(owner: int, key: String) -> String:
	if not may_cut(owner, key): return "Too late to cut it back."
	var r := book(owner, key)
	r.over = 0.0
	r.share = CUT
	return "%s is cut back: no more overruns, and %d%% of what was promised." % [name_for(owner, key), roundi(CUT * 100.0)]

# ---------------------------------------------------------------- extending one that stands

func extend_price(owner: int, key: String) -> float:
	var i := int(book(owner, key).get("extended", 0))
	return roundf(float(WORKS[key].cost) * float(EXTEND[mini(i, EXTEND.size() - 1)]) / 10.0) * 10.0

func extend_blocked(owner: int, key: String) -> String:
	if not enabled(): return "Not in this kind of match"
	var b = site(owner, key)
	if b == null or not b.built: return "Build it first"
	var r := book(owner, key)
	if r.has("extend"): return "Being extended"
	if int(r.get("extended", 0)) >= EXTEND.size(): return "As large as it gets"
	if busy(owner) >= MOST: return "%d works are under way already" % MOST
	return ""

func extend(owner: int, key: String) -> String:
	var why := extend_blocked(owner, key)
	if why != "": return why + "."
	var cost := extend_price(owner, key)
	if not _pay(owner, cost): return "The extension costs $%d." % int(cost)
	var r: Dictionary = books.get_or_add(owner, {}).get_or_add(key, {"stage": STAGES.size(), "bought": STAGES.size(), "paid": 0.0, "share": 1.0, "over": 0.0, "told": true, "done": true, "extended": 0})   # (one taken in a war has no book of ours)
	r.extend = 0.0
	r.laid = cost
	if owner > 0: w.hud.notice("World news: %s extends %s." % [w.diplomacy.name_of(owner), name_for(owner, key)])
	return "%s is being extended: it takes two minutes." % name_for(owner, key)

func _extend(b: Dictionary, dt: float) -> void:
	var r := book(b.owner, b.key)
	if not r.has("extend") or w.disabled(b): return
	r.extend = float(r.extend) + dt * _skill(b.owner)
	if float(r.extend) < EXTEND_TIME: return
	r.erase("extend")
	r.extended = int(r.get("extended", 0)) + 1
	r.paid = float(r.paid) + float(r.get("laid", 0.0))
	r.laid = 0.0
	refresh()
	if w.support != null: w.support.change(b.owner, 3.0)
	if b.owner == 0: w.hud.notice("%s has grown. %s" % [name_for(0, b.key), EXTENSIONS[b.key].text], b.root.position)

func update(delta: float) -> void:
	if not enabled() or w.match_stopped(): return
	_t += delta
	if _t < STEP: return
	var dt := _t
	_t = 0.0
	refresh()
	if w.hud != null and w.hud.side_mode == "works": w.hud._mark_side_dirty()
	for b in w.buildings.duplicate():
		if not WORKS.has(b.key) or b.dead: continue
		if b.built: _extend(b, dt)
		else: _raise(b, dt)
	_fairs(dt)
	if not told and float(w.economy.res.money) >= 8000.0 and WORKS.keys().any(func(k): return blocked(0, k) == ""):
		told = true
		if standing(0).is_empty() and under_way(0).is_empty(): w.hud.notice("The treasury is full. National Works (N): great projects, towns to rebuild, and aid to friends.")
	_slow += dt
	if _slow >= 10.0:
		_slow = 0.0
		for n in w.ai.nations:
			if not n.defeated: _rival(n)

func _skill(owner: int) -> float:
	if owner == 0: return 1.0 + w.research.bonus("prodPct") + w.research.bonus("buildPct") + w.economy.plant_bonus()
	return maxf(0.4, float(w.market.ai_nation(owner).speed)) * (1.0 + preload("res://scripts/additional_powers.gd").bonus(w, owner, "buildPct"))

func _raise(b: Dictionary, dt: float) -> void:
	var owner: int = b.owner
	var r := book(owner, b.key)
	if r.is_empty() or r.get("done", false):   # taken half built with its town: what is raised is paid for, the rest is not
		begun(b, 0.0)
		r = book(owner, b.key)
		r.stage = floori(float(b.progress) * STAGES.size())
		r.bought = r.stage
		r.told = int(r.stage) >= 2
	b.builders = 0
	if r.hold or w.disabled(b): return
	if int(r.bought) <= int(r.stage):
		var cost := price(owner, b.key, int(r.stage))
		if not _pay(owner, cost):
			if owner == 0 and not r.waiting: w.hud.notice("%s stands still: the next stage costs $%d." % [name_for(0, b.key), int(cost)], b.root.position)
			r.waiting = true
			return
		r.paid = float(r.paid) + cost
		r.bought = int(r.stage) + 1
	r.waiting = false
	b.builders = 1   # (the cranes turn: construction.gd)
	var goal := (int(r.stage) + 1.0) / STAGES.size()
	b.progress = minf(goal, float(b.progress) + dt * _skill(owner) / (STAGE_TIME * STAGES.size()))
	if b.progress < goal: return
	r.stage = int(r.stage) + 1
	if int(r.stage) == 2: _audit(owner, b.key, r, b)
	if int(r.stage) >= STAGES.size(): _open(b, r)

func _audit(owner: int, key: String, r: Dictionary, b: Dictionary) -> void:
	r.told = true
	if owner > 0:
		if float(r.over) > 0.6 and randf() < 0.5: cut_back(owner, key)
		return
	if float(r.over) <= 0.0:
		w.hud.notice("Audit Office: %s is on budget, as one great work in ten is." % name_for(0, key), b.root.position)
		return
	w.hud.notice("Audit Office: %s will cost %d%% more than was promised, $%d in all still to pay. Pay on, or cut it back in National Works (N)." % [name_for(0, key), roundi(float(r.over) * 100.0), int(left(0, key))], b.root.position)

func _open(b: Dictionary, r: Dictionary) -> void:
	var owner: int = b.owner
	r.done = true
	w.finish_building(b)
	refresh()
	opened.append([int(w.game_time), owner, b.key])
	var name := name_for(owner, b.key)
	if w.support != null: w.support.change(owner, 8.0)
	if w.politics != null and w.politics.enabled: w.politics.please("citizens", 10.0, owner)
	if w.standoffs != null: w.standoffs.influence[owner] = minf(100.0, float(w.standoffs.influence[owner]) + 10.0)
	if owner == 0:
		w.hud.notice("%s opens. The country is proud of it." % name, b.root.position)
		return
	# What homes, water and heat do for a rival's people shows in its income (its citizens are not counted one by one).
	if b.key in ["workWater", "workCapital", "workFusion"] and w.disputes != null: w.disputes.growth[owner] = minf(0.3, w.disputes.income_bonus(owner) + 0.04)
	w.hud.notice("World news: %s opens %s." % [w.diplomacy.name_of(owner), name])

## Bombed: the money is gone, the plans are not (world.destroy_building).
func destroyed(b: Dictionary) -> void:
	if not WORKS.has(b.key): return
	var r := book(b.owner, b.key)
	r.merge({"ruined": int(r.get("stage", 0)) >= 2, "done": false, "bought": 0, "stage": 0, "extended": 0}, true)
	r.erase("extend")
	refresh()
	if w.support != null: w.support.change(b.owner, -6.0)
	if w.politics != null and w.politics.enabled: w.politics.please("citizens", -8.0, b.owner)

# ---------------------------------------------------------------- the Expo and the Games

func fair(owner: int) -> Dictionary:
	return fairs.get_or_add(owner, {"held": 0, "left": 0.0, "next": 0.0, "paid": 0.0})

func fair_name(owner: int) -> String:
	return FAIRS[int(fair(owner).held) % FAIRS.size()]

func fair_price(owner: int) -> float:
	return roundf(FAIR_COST * pow(FAIR_RISE, int(fair(owner).held)) / 100.0) * 100.0

func fair_blocked(owner: int) -> String:
	if not enabled(): return "Not in this kind of match"
	if Ladder.on(w) and Ladder.era_of(w, owner) < 3: return "Opens in the %s" % Ladder._name(w, 3)
	var f := fair(owner)
	if float(f.left) > 0.0: return "Being prepared: %d s" % int(f.left)
	if float(f.next) > w.game_time: return "The next can be held in %d s" % int(float(f.next) - w.game_time)
	if not w.diplomacy.enemies_of(owner).is_empty(): return "Nobody comes to a country at war"
	for other in fairs:
		if int(other) != owner and float(fairs[other].left) > 0.0: return "%s is host this year" % w.diplomacy.name_of(int(other))
	return ""

func host(owner: int) -> String:
	var why := fair_blocked(owner)
	if why != "": return why + "."
	var cost := fair_price(owner)
	if not _pay(owner, cost): return "Hosting it costs $%d." % int(cost)
	var f := fair(owner)
	f.left = FAIR_TIME
	f.paid = cost
	if owner > 0: w.hud.notice("World news: %s will host the %s." % [w.diplomacy.name_of(owner), fair_name(owner)])
	return "You host the %s: it opens in %d seconds, if there is still peace." % [fair_name(owner), int(FAIR_TIME)]

func _fairs(dt: float) -> void:
	for owner in fairs.keys():
		var f: Dictionary = fairs[owner]
		if float(f.left) <= 0.0: continue
		var name := fair_name(owner)
		if not w.diplomacy.enemies_of(owner).is_empty() or (int(owner) > 0 and w.diplomacy.defeated(owner)):
			f.left = 0.0
			f.next = w.game_time + FAIR_REST
			if int(owner) == 0: w.hud.notice("The %s is called off: no guests come to a country at war. The money is spent." % name)
			else: w.hud.notice("World news: war calls off the %s in %s." % [name, w.diplomacy.name_of(owner)])
			continue
		f.left = float(f.left) - dt
		if float(f.left) > 0.0: continue
		f.left = 0.0
		f.held = int(f.held) + 1
		f.next = w.game_time + FAIR_REST
		for i in range(w.diplomacy.n):
			if i == int(owner) or (i > 0 and w.diplomacy.defeated(i)): continue
			w.diplomacy.change(owner, i, 12.0)
			if w.disputes != null:
				var k: String = w.disputes.key(owner, i)
				w.disputes.base[k] = minf(60.0, float(w.disputes.base.get(k, 0.0)) + 4.0)
		if w.support != null: w.support.change(owner, 6.0)
		if w.politics != null and w.politics.enabled: w.politics.please("citizens", 12.0, owner)
		if w.standoffs != null: w.standoffs.influence[owner] = minf(100.0, float(w.standoffs.influence[owner]) + 15.0)
		if int(owner) == 0: w.hud.notice("The %s closes. The world went home impressed: relations with everybody are better, and you have influence." % name)
		else: w.hud.notice("World news: %s holds a fine %s, and makes friends." % [w.diplomacy.name_of(owner), name])

# ---------------------------------------------------------------- the rivals

## Every ten seconds: money set aside in peace, a work begun, the Games asked for. A war that empties the treasury takes the fund back.
func _rival(n: Dictionary) -> void:
	var id: int = n.id
	if w.MatchSetup.passive(w.match_config): return
	var saved := float(fund.get(id, 0.0))
	var war: bool = not w.diplomacy.enemies_of(id).is_empty()
	if war and float(n.money) < KEEP and saved > 0.0:
		var back := minf(saved, 400.0)
		fund[id] = saved - back
		n.money += back
		return
	var keep := KEEP * (2.0 if war else 1.0)
	if float(n.money) > keep and saved < FUND_MOST and (not Ladder.on(w) or Ladder.era_of(w, id) >= 2):   # (a young state needs it all to grow)
		var put := minf((float(n.money) - keep) * 0.3, FUND_MOST - saved)
		n.money -= put
		fund[id] = saved + put
	if busy(id) >= (MOST if has(id) > 5000.0 else 1): return
	var key := choose(id) if not war else ("workShield" if blocked(id, "workShield") == "" and float(n.get("no_work", {}).get("workShield", 0.0)) <= w.game_time else "")   # in a war, only what protects
	if war and key == "": return
	if key != "":
		if has(id) >= float(WORKS[key].cost) * (float(SHARES[0]) + float(SHARES[1])): _begin(n, key)
	elif fair_blocked(id) == "" and has(id) >= fair_price(id): host(id)
	else:
		for b in standing(id):
			if extend_blocked(id, b.key) == "" and has(id) >= extend_price(id, b.key):
				extend(id, b.key)
				return

## The work a rival's policy at home asks for next, or "".
func choose(id: int) -> String:
	var peace: Dictionary = Doctrine.home(w, id).peace
	var science := float(peace.get("science", 1.0))
	var economy := float(peace.get("economy", 1.0))
	var society := float(peace.get("society", 1.0))
	var fear: float = w.disputes.tension(id) / 50.0 if w.disputes != null else 0.5
	var worth := {"workRail": economy * 1.2, "workFusion": science * 0.6 + economy * 0.5, "workSpaceport": science * 1.1, "workWater": society * 1.1, "workCapital": society * 0.8 + 0.1, "workShield": 0.2 + fear}
	var n = w.market.ai_nation(id)
	var best := ""
	for key in worth:
		if blocked(id, key) != "" or float(n.get("no_work", {}).get(key, 0.0)) > w.game_time: continue
		if best == "" or float(worth[key]) > float(worth[best]): best = key
	return best

## Where the computer puts a work: a free lot by the plan of its towns, else one it clears. A grown country has no empty land
## left (a rival of 120 buildings held $5,000 and could build nothing), so something it has three of or more makes way.
const MAKES_WAY := ["park", "warehouse", "cottage", "workerHouse", "foodDepot", "housing", "residential", "farm", "barracks", "library", "market", "school", "apartments", "techPark", "powerPlant", "bank", "university"]
func room_for(owner: int, key: String):
	var home = w.ai.hq(owner)
	if home == null: return null
	var at = w.ai.find_spot(w.market.ai_nation(owner) if owner > 0 else {"id": 0}, home, key)
	if at != null: return at
	var own := {}
	for b in w.buildings:
		if b.owner == owner and b.built and not b.dead and b.key in MAKES_WAY and not b.has("holder") and b.queue.is_empty(): own.get_or_add(b.key, []).append(b)
	for old in MAKES_WAY:
		if own.get(old, []).size() < 3: continue
		var b: Dictionary = own[old][-1]   # the youngest: the old town stays
		at = w.snap_to_hex(b.root.position)
		w.demolish(b, true, owner)
		return at if w.site_problem(key, at, owner) == "" else null
	return null

func _begin(n: Dictionary, key: String) -> void:
	var at = room_for(n.id, key)
	if at == null:   # nowhere to put it: another one meanwhile
		n.get_or_add("no_work", {})[key] = w.game_time + 180.0
		return
	var cost := price(n.id, key, 0)
	if not spend(n.id, cost): return
	var b: Dictionary = w.place_building(key, at, n.id, false)
	w.close_navigation(b.root.position, w.DISTRICT_NAV_SIZE)
	w.refresh_streets()
	begun(b, cost)

# ---------------------------------------------------------------- saves

func capture() -> Dictionary:
	return {"books": books, "fairs": fairs, "fund": fund, "opened": opened, "told": told}.duplicate(true)

func restore(data: Dictionary) -> void:
	books.clear()
	fairs.clear()
	fund.clear()
	for id in data.get("books", {}):
		books[int(id)] = data.books[id].duplicate(true)
		for key in books[int(id)]:
			for k in ["stage", "bought", "extended"]: books[int(id)][key][k] = int(books[int(id)][key].get(k, 0))
	for id in data.get("fairs", {}):
		fairs[int(id)] = data.fairs[id].duplicate(true)
		fairs[int(id)].held = int(fairs[int(id)].held)
	for id in data.get("fund", {}): fund[int(id)] = float(data.fund[id])
	opened = data.get("opened", []).duplicate(true)
	told = bool(data.get("told", false))
	refresh()

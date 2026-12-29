extends RefCounted
## Great national works: what a rich state does with its money (native/LATE-GAME-2026-12-27.md).
##
## Every nation has its own list (national_projects.gd): what that country really builds, plans or argues about, at a price
## that follows the real one. Seventeen kinds of building stand for them; a nation can build the kinds on its list, one of
## each, two under way at most. Each is a building on its own hex, raised in four stages by contractors (no worker of yours)
## and paid for stage by stage. Like the real ones they seldom cost what was promised: after the groundworks an audit says
## what the rest will really come to, and the government pays or cuts the work back. A work can be bombed like anything else;
## what was learned makes the second one half as dear.
##
## Three things make them part of the nation's budget:
##   the investment line   a standing share of the income (`rate`) goes to an investment fund that pays the stages first
##   loans                 many are built on borrowed money, from whoever lends it in reality; it is paid back once the work
##                         stands, and what cannot be paid becomes state debt (home_politics.gd)
##   running costs         what stands has to be run; with an empty treasury it stands idle
##
## What stands, less what is still owed on it, counts toward the reserve of an economic victory, up to half of it (victory.gd).
##
## A work that stands can be extended twice, as the real ones are: the next line, the next reactor. By then the builders know
## what it costs, so an extension does not run over.
##
## A World Expo or the Games can be held again and again, each dearer than the last: friends for money.
##
## Rivals set money aside for all this in years of peace (`fund`), and choose by their policy at home.

const Doctrine := preload("res://scripts/national_doctrine.gd")
const Factions := preload("res://scripts/factions.gd")
const Projects := preload("res://scripts/national_projects.gd")
const Ladder := preload("res://scripts/progression.gd")
const STEP := 1.0
const MOST := 2                     # under way at once
const STAGES := ["Planning and design", "Groundworks", "Structure", "Commissioning"]
const SHARES := [0.15, 0.25, 0.35, 0.25]
const STAGE_TIME := 60.0
const CUT := 0.7                    # what a work that was cut back still gives
const AGAIN := 0.5                  # stages after the first, of one that was built before and destroyed
const RESERVE_SHARE := 0.5
const RATES := [0.0, 0.1, 0.2, 0.35]   # the investment line: what part of the income goes to the fund
const FUND_LIMIT := 15000.0         # the player's fund takes no more than this
const LOAN_TIME := 600.0            # a loan is paid back over this, from the day the work stands
const RUNNING := 0.00004            # of what a work was promised for, a second: staff, power and repairs
const SCALE := [0.5, 1.25]          # what a project gives follows its price, between these
## The kinds. cost: what a middling one costs; a nation's own has its own price (`cost`). over: what such works run over on
## average. gives: the names of additional_powers.bonus, or this file's own readers.
const WORKS := {
	"workRail": {"name": "High-Speed Railway", "cost": 9000.0, "over": 0.45, "era": 3, "hp": 1500, "gives": {"rail": 1.0, "prodPct": 0.05}},
	"workRoad": {"name": "Great Bridge and Motorway", "cost": 8500.0, "over": 0.3, "era": 3, "hp": 1500, "gives": {"buildPct": 0.12, "admin": 0.06, "spdGround": 0.06}},
	"workPort": {"name": "Deep-Sea Port", "cost": 8000.0, "over": 0.4, "era": 3, "hp": 1500, "gives": {"incomePct": 0.08, "prodPct": 0.04}},
	"workAirport": {"name": "International Airport", "cost": 8500.0, "over": 0.4, "era": 3, "hp": 1300, "gives": {"incomePct": 0.06, "admin": 0.03, "happiness": 4.0}},
	"workWater": {"name": "National Water Scheme", "cost": 7000.0, "over": 0.35, "era": 3, "hp": 1300, "gives": {"foodPct": 0.35, "happiness": 5.0, "health": 10.0}},
	"workFarm": {"name": "Great Irrigation Scheme", "cost": 6500.0, "over": 0.4, "era": 3, "hp": 1200, "gives": {"foodPct": 0.6, "incomePct": 0.03}},
	"workHomes": {"name": "National Housing Programme", "cost": 9000.0, "over": 0.3, "era": 3, "hp": 1600, "gives": {"homes": 900.0, "happiness": 6.0, "health": 4.0}},
	"workCapital": {"name": "New Capital District", "cost": 11000.0, "over": 0.4, "era": 3, "hp": 2000, "gives": {"homes": 700.0, "happiness": 8.0, "admin": 0.1}},
	"workDam": {"name": "Great Dam", "cost": 8500.0, "over": 0.75, "era": 3, "hp": 2400, "gives": {"power": 500.0, "prodPct": 0.08, "foodPct": 0.2}},
	"workNuclear": {"name": "Nuclear Power Station", "cost": 10000.0, "over": 0.85, "era": 3, "hp": 1900, "gives": {"power": 600.0, "prodPct": 0.12, "heat": 0.4}},
	"workEnergy": {"name": "Gas and Pipeline Programme", "cost": 9000.0, "over": 0.35, "era": 3, "hp": 1200, "gives": {"power": 300.0, "incomePct": 0.07, "heat": 0.6}},
	"workSolar": {"name": "Great Sun and Wind Park", "cost": 8500.0, "over": 0.1, "era": 3, "hp": 1000, "gives": {"power": 350.0, "prodPct": 0.07, "health": 5.0}},
	"workMine": {"name": "National Mining Project", "cost": 7000.0, "over": 0.35, "era": 3, "hp": 1300, "gives": {"extractPct": 0.3, "incomePct": 0.04}},
	"workIndustry": {"name": "National Industry Campus", "cost": 11000.0, "over": 0.35, "era": 4, "hp": 1500, "gives": {"researchPct": 0.12, "prodPct": 0.1}},
	"workFusion": {"name": "Fusion Power Plant", "cost": 9000.0, "over": 0.75, "era": 4, "hp": 1800, "gives": {"power": 600.0, "prodPct": 0.12, "researchPct": 0.08, "heat": 1.0}},
	"workSpaceport": {"name": "National Spaceport", "cost": 6500.0, "over": 0.5, "era": 4, "hp": 1300, "gives": {"researchPct": 0.2, "launch": 0.5}},
	"workShield": {"name": "National Air Shield", "cost": 9000.0, "over": 0.6, "era": 4, "hp": 1900, "gives": {"interceptPct": 0.08, "rounds": 0.5}},
}
## What a bonus is called on a card: [words, times]. `whole` ones do not shrink with the price.
const WORDS := {
	"rail": ["every town joined to the capital by rail, whatever happens to the roads", 0.0], "power": ["%+d MW", 1.0], "heat": ["%d%% of the homes warm in winter without gas", 100.0],
	"prodPct": ["production %+d%%", 100.0], "buildPct": ["construction %+d%%", 100.0], "researchPct": ["research %+d%%", 100.0], "incomePct": ["income %+d%%", 100.0],
	"foodPct": ["harvests %+d%%", 100.0], "extractPct": ["mines and wells %+d%%", 100.0], "homes": ["homes for %d", 1.0], "admin": ["%d%% more of the taxes come in", 100.0],
	"happiness": ["happiness %+d", 1.0], "health": ["health %+d", 1.0], "spdGround": ["vehicles %d%% faster", 100.0], "launch": ["satellites %d%% cheaper", 100.0],
	"interceptPct": ["%d points more chance to hit a missile", 100.0], "rounds": ["interceptors %d%% cheaper", 100.0]}
const MOST_OF := {"heat": 1.0, "launch": 0.7, "rounds": 0.7}
## Extensions: the first and the second, as a part of what the work was promised for. Each adds `gives` once more.
const EXTEND := [0.7, 1.1]
const EXTEND_TIME := 120.0
const EXTENSIONS := {
	"workRail": {"name": "Next line", "gives": {"prodPct": 0.04, "admin": 0.04}},
	"workRoad": {"name": "Next section", "gives": {"buildPct": 0.05, "admin": 0.03}},
	"workPort": {"name": "Next terminal", "gives": {"incomePct": 0.04}},
	"workAirport": {"name": "Next runway", "gives": {"incomePct": 0.03, "happiness": 2.0}},
	"workWater": {"name": "Next plant", "gives": {"foodPct": 0.2, "happiness": 2.0, "health": 4.0}},
	"workFarm": {"name": "Next canal", "gives": {"foodPct": 0.25}},
	"workHomes": {"name": "Next quarter", "gives": {"homes": 600.0, "happiness": 2.0}},
	"workCapital": {"name": "Next quarter", "gives": {"homes": 500.0, "happiness": 3.0, "admin": 0.03}},
	"workDam": {"name": "Next turbines", "gives": {"power": 200.0, "prodPct": 0.04}},
	"workNuclear": {"name": "Next reactor", "gives": {"power": 300.0, "prodPct": 0.05, "heat": 0.2}},
	"workEnergy": {"name": "Next field", "gives": {"power": 100.0, "incomePct": 0.03, "heat": 0.2}},
	"workSolar": {"name": "Next park", "gives": {"power": 200.0, "prodPct": 0.03, "health": 2.0}},
	"workMine": {"name": "Next deposit", "gives": {"extractPct": 0.12, "incomePct": 0.02}},
	"workIndustry": {"name": "Next plant", "gives": {"researchPct": 0.05, "prodPct": 0.04}},
	"workFusion": {"name": "Next reactor", "gives": {"power": 300.0, "prodPct": 0.06}},
	"workSpaceport": {"name": "Next launch pad", "gives": {"researchPct": 0.08, "launch": 0.1}},
	"workShield": {"name": "Next layer", "gives": {"interceptPct": 0.04, "rounds": 0.1}},
}
const FAIRS := ["World Expo", "International Games"]
const FAIR_COST := 5000.0
const FAIR_RISE := 1.5
const FAIR_TIME := 120.0
const FAIR_REST := 300.0
const KEEP := 1500.0                # a rival's treasury stays above this when it sets money aside
const FUND_MOST := 8000.0
const OWE_MOST := 12000.0           # a rival that owes this begins nothing new

var w: Node
var books := {}      # nation -> {key: {stage, paid, share, over, told, hold, waiting, done, ruined}}
var fairs := {}      # nation -> {held, left, next, paid}
var fund := {}       # nation -> money set aside (you: the investment fund, for works only; a rival: rebuilding and aid too)
var rate := 0.0      # the investment line of your budget: this part of the income goes to the fund, until you change it
var loans := {}      # nation -> {key: {lender, left, pay, from}}   (pay: a second, once the work stands)
var borrow := {}     # key -> false where you chose to pay for it all yourself
var idle := {}       # nation -> true while it cannot pay to run its works
var month := {"in": 0.0, "running": 0.0, "loans": 0.0}   # a second, for the budget card
var opened: Array = []   # [game time, nation, key]: the record of the match
var _sum := {}       # nation -> {stat: value} of what stands and works
var _t := 0.0
var _slow := 0.0
var _asking: Array = []
var told := false    # the hint about a full treasury was given

func _init(world: Node) -> void:
	w = world
	_adopt()

## The building cards of the player's own nation: its names, its prices.
func _adopt() -> void:
	if w.get("map") == null or w.map.get("nations", []).is_empty(): return
	for key in WORKS:
		if not w.building_defs.has(key): continue
		var def: Dictionary = w.building_defs[key]
		def.name = name_for(0, key)
		def.desc = describe(gives(0, key))
		def.cost = {"money": roundf(cost(0, key) * float(SHARES[0]))}

static func is_work(key: String) -> bool:
	return WORKS.has(key)

## The building definitions (gameplay_rules.gd). What the site costs is the first stage; the others are paid as they come.
static func define(defs: Dictionary) -> void:
	for key in WORKS:
		var a: Dictionary = WORKS[key]
		var def: Dictionary = defs.techPark.duplicate(true)
		def.name = a.name
		def.desc = describe(a.gives)
		def.hp = a.hp
		def.cost = {"money": roundf(float(a.cost) * float(SHARES[0]))}
		def.erase("base_cost")
		def.buildTime = STAGE_TIME * STAGES.size()
		def.trains = []
		def.provides = {}
		def.cat = "civic"
		def.unique = true
		def.coastal = key == "workPort"
		defs[key] = def

func enabled() -> bool:
	return w.modes == null or not w.modes.active()

## What the nation's own list says of this kind; {} when it plans none.
func plan(owner: int, key: String) -> Dictionary:
	return Projects.plans(Factions.identity(w, owner)).get(key, {})

## The kinds on its list, in the order they are listed.
func list(owner: int) -> Array:
	return Projects.plans(Factions.identity(w, owner)).keys()

func name_for(owner: int, key: String) -> String:
	return str(plan(owner, key).get("name", WORKS[key].name))

func cost(owner: int, key: String) -> float:
	return float(plan(owner, key).get("cost", WORKS[key].cost))

func over(owner: int, key: String) -> float:
	return float(plan(owner, key).get("over", WORKS[key].over))

func scale(owner: int, key: String) -> float:
	return clampf(cost(owner, key) / float(WORKS[key].cost), SCALE[0], SCALE[1])

func gives(owner: int, key: String, extension := false) -> Dictionary:
	var out := {}
	var from: Dictionary = EXTENSIONS[key].gives if extension else WORKS[key].gives
	for stat in from: out[stat] = float(from[stat]) * (1.0 if stat == "rail" else scale(owner, key))
	for stat in MOST_OF:
		if out.has(stat): out[stat] = minf(out[stat], MOST_OF[stat])
	return out

static func describe(what: Dictionary, share := 1.0) -> String:
	var out := PackedStringArray()
	for stat in what:
		var words: Array = WORDS[stat]
		out.append(words[0] if float(words[1]) == 0.0 else words[0] % roundi(float(what[stat]) * float(words[1]) * share))
	var text := ", ".join(out)
	return text.left(1).to_upper() + text.substr(1) + "."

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
	if plan(owner, key).is_empty(): return "Not among your country's plans" if owner == 0 else "Not among its plans"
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
		if idle.get(int(b.owner), false): continue
		var share := float(book(b.owner, b.key).get("share", 1.0))
		var first := gives(b.owner, b.key)
		for stat in first: mine[stat] = float(mine.get(stat, 0.0)) + float(first[stat]) * share
		var more := gives(b.owner, b.key, true)
		for stat in more: mine[stat] = float(mine.get(stat, 0.0)) + float(more[stat]) * int(book(b.owner, b.key).get("extended", 0))
		for stat in MOST_OF: if mine.has(stat): mine[stat] = minf(mine[stat], MOST_OF[stat])
		if b.key == "workRail" and b.owner > 0: mine.prodPct = float(mine.get("prodPct", 0.0)) + 0.15 * share   # (a rival has no factories by rail: ai.gd counts one pace for all)

## Megawatts from one work, for the grid (homefront.gd).
func power_of(b: Dictionary) -> float:
	if idle.get(int(b.owner), false): return 0.0
	return float(gives(b.owner, b.key).get("power", 0.0)) * float(book(b.owner, b.key).get("share", 1.0)) + float(gives(b.owner, b.key, true).get("power", 0.0)) * int(book(b.owner, b.key).get("extended", 0))

## Paid into works that stand, less what is owed on them: part of a nation's wealth (victory.gd).
func invested(owner: int) -> float:
	var sum := 0.0
	for b in standing(owner): sum += maxf(0.0, float(book(owner, b.key).get("paid", 0.0)) - float(loan(owner, b.key).get("left", 0.0)))
	return sum

# ---------------------------------------------------------------- building one

## A site was laid out, and its first stage paid (world.build_site, _begin).
func begun(b: Dictionary, paid: float) -> void:
	var mine: Dictionary = books.get_or_add(int(b.owner), {})
	var again: bool = mine.get(b.key, {}).get("ruined", false)
	# Nine in ten run over, and some by far more than the average.
	var runs := 0.0 if randf() < 0.1 else over(b.owner, b.key) * randf_range(0.45, 1.55)
	mine[b.key] = {"stage": 0, "bought": 1, "paid": paid, "share": 1.0, "over": runs * (0.5 if again else 1.0), "again": again, "told": false, "hold": false, "waiting": false, "done": false, "ruined": false, "extended": 0}
	_open_loan(b.owner, b.key, paid)
	var name := name_for(b.owner, b.key)
	if b.owner == 0: w.hud.notice("%s begins: %s. Contractors build it; each stage is paid from the treasury as it starts." % [name, STAGES[0].to_lower()], b.root.position)
	else: w.hud.notice("World news: %s begins a great work, %s." % [w.diplomacy.name_of(b.owner), name])

## What stage `i` costs, as far as anybody knows today.
func price(owner: int, key: String, i: int) -> float:
	var whole := cost(owner, key)
	var r := book(owner, key)
	if i == 0: return roundf(whole * float(SHARES[0]))
	var again := AGAIN if r.get("again", false) else 1.0
	var now := whole * float(SHARES[i]) * again
	if i >= 2 and r.get("told", false): now += whole * float(r.over) * again * float(SHARES[i]) / (float(SHARES[2]) + float(SHARES[3]))
	return roundf(now / 10.0) * 10.0

## All that is still to be paid.
func left(owner: int, key: String) -> float:
	var sum := 0.0
	for i in range(int(book(owner, key).get("bought", 0)), STAGES.size()): sum += price(owner, key, i)
	return sum

## The player's works are paid out of the investment fund first, then out of the treasury.
func _pay(owner: int, amount: float) -> bool:
	if owner > 0: return spend(owner, amount)
	var saved := minf(amount, float(fund.get(0, 0.0)))
	if amount - saved > 0.0 and not w.economy.pay({"money": amount - saved}): return false
	fund[0] = float(fund.get(0, 0.0)) - saved
	return true

func has(owner: int) -> float:
	if owner == 0: return float(w.economy.res.money) + float(fund.get(0, 0.0))
	var n = w.market.ai_nation(owner)
	return float(fund.get(owner, 0.0)) + (maxf(0.0, float(n.money) - KEEP) if n != null else 0.0)

## A rival pays out of what it set aside, then out of what its treasury can spare.
func spend(owner: int, amount: float) -> bool:
	if has(owner) < amount: return false
	var saved := minf(amount, float(fund.get(owner, 0.0)))
	fund[owner] = float(fund.get(owner, 0.0)) - saved
	w.market.ai_nation(owner).money -= amount - saved
	return true

## The fund back into the treasury: for a war, or for bread.
func withdraw() -> String:
	var back := float(fund.get(0, 0.0))
	fund[0] = 0.0
	w.economy.res.money += back
	return "$%d go back to the treasury." % int(back)

# ---------------------------------------------------------------- loans and running costs

func loan(owner: int, key: String) -> Dictionary:
	return loans.get(owner, {}).get(key, {})

## The nation of the match that lends, or -1: a bank, or a country that is not in it.
func _lender(who: String) -> int:
	for i in range(w.diplomacy.n):
		if Factions.identity(w, i) == who: return i
	return -1

func lender_name(owner: int, key: String) -> String:
	var who := str(plan(owner, key).get("lender", ""))
	var i := _lender(who)
	if i >= 0: return w.diplomacy.name_of(i).split(" · ")[0] if i > 0 else "you"
	return Projects.lender_words(who)

## What part of a stage is borrowed now: nothing when there is no lender, when you chose so, or when the lender fights you.
func lent(owner: int, key: String) -> float:
	var p := plan(owner, key)
	if not p.has("lender") or (owner == 0 and not borrow.get(key, true)): return 0.0
	var i := _lender(str(p.lender))
	if i == owner or (i >= 0 and (w.diplomacy.at_war(owner, i) or (i > 0 and w.diplomacy.defeated(i)) or w.diplomacy.rel(owner, i) < -40.0)): return 0.0
	return float(p.lent)

## The first stage was paid whole by whoever laid out the site (world.build_site): the lender gives its part back.
func _open_loan(owner: int, key: String, paid: float) -> void:
	var part := roundf(paid * lent(owner, key))
	if part <= 0.0: return
	_owe(owner, key, part)
	if owner == 0: w.economy.res.money += part
	else: fund[owner] = float(fund.get(owner, 0.0)) + part

func _owe(owner: int, key: String, part: float) -> void:
	var p := plan(owner, key)
	var l: Dictionary = loans.get_or_add(owner, {}).get_or_add(key, {"lender": p.lender, "left": 0.0, "pay": 0.0})
	l.left = float(l.left) + part * (1.0 + float(p.interest))
	l.pay = 0.0   # (the rate is set anew when the work stands)

func owed(owner: int) -> float:
	var sum := 0.0
	for key in loans.get(owner, {}): sum += float(loans[owner][key].left)
	return sum

func running(owner: int) -> float:
	var sum := 0.0
	for b in standing(owner): sum += cost(owner, b.key) * RUNNING * (1.0 + 0.5 * int(book(owner, b.key).get("extended", 0)))
	return sum

## What a second of loans costs now.
func instalments(owner: int) -> float:
	var sum := 0.0
	for key in loans.get(owner, {}): sum += float(loans[owner][key].pay)
	return sum

func _budget(dt: float) -> void:
	month["in"] = 0.0
	if rate > 0.0:
		var put: float = minf(minf(maxf(0.0, float(w.economy.rates.get("money", 0.0))) * rate, maxf(0.0, float(w.economy.res.money)) / dt), maxf(0.0, FUND_LIMIT - float(fund.get(0, 0.0))) / dt)
		month["in"] = put
		w.economy.res.money -= put * dt
		fund[0] = float(fund.get(0, 0.0)) + put * dt
	for owner in range(w.diplomacy.n):
		if owner > 0 and w.diplomacy.defeated(owner): continue
		var purse = w.economy.res if owner == 0 else w.market.ai_nation(owner)
		if purse == null: continue
		var run := running(owner)
		var stops: bool = run > 0.0 and float(purse.money) + 0.01 < run * (30.0 if idle.get(owner, false) else dt)
		if stops != idle.get(owner, false):
			idle[owner] = stops
			if owner == 0: w.hud.notice("The treasury is empty: your great works stand idle until they can be run." if stops else "The great works run again.")
		if not stops: purse.money -= run * dt
		var back := 0.0
		for key in loans.get(owner, {}).keys():
			var l: Dictionary = loans[owner][key]
			if float(l.pay) <= 0.0:
				var b = site(owner, key)
				if b != null and not b.built: continue   # (nothing is paid back while it is being built; of one that is gone, it is)
				l.pay = float(l.left) / LOAN_TIME
			var due := minf(float(l.left), float(l.pay) * dt)
			var paid := minf(due, maxf(0.0, float(purse.money)))
			purse.money -= paid
			if paid < due and owner == 0 and w.politics != null and w.politics.enabled: w.politics.state[0].debt = minf(6000.0, float(w.politics.state[0].debt) + due - paid)
			elif paid < due: due = paid   # (a rival pays later)
			l.left = float(l.left) - due
			back += due
			var to := _lender(str(l.lender))
			if to == 0: w.economy.res.money += paid
			elif to > 0 and not w.diplomacy.defeated(to): w.market.ai_nation(to).money += paid
			if float(l.left) <= 0.5:
				loans[owner].erase(key)
				if owner == 0: w.hud.notice("The loan for %s is paid back." % name_for(0, key))
				if to >= 0 and to != owner: w.diplomacy.change(owner, to, 6.0)
		if owner == 0:
			month.running = 0.0 if stops else run
			month.loans = back / dt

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
	return roundf(cost(owner, key) * float(EXTEND[mini(i, EXTEND.size() - 1)]) / 10.0) * 10.0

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
	var bill := extend_price(owner, key)
	if not _pay(owner, bill): return "The extension costs $%d." % int(bill)
	var r: Dictionary = books.get_or_add(owner, {}).get_or_add(key, {"stage": STAGES.size(), "bought": STAGES.size(), "paid": 0.0, "share": 1.0, "over": 0.0, "told": true, "done": true, "extended": 0})   # (one taken in a war has no book of ours)
	r.extend = 0.0
	r.laid = bill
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
	if b.owner == 0: w.hud.notice("%s has grown. %s" % [name_for(0, b.key), describe(gives(0, b.key, true))], b.root.position)

func update(delta: float) -> void:
	if not enabled() or w.match_stopped(): return
	_t += delta
	if _t < STEP: return
	var dt := _t
	_t = 0.0
	_budget(dt)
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
		_asking = w.ai.nations.filter(func(n): return not n.defeated)
	elif not _asking.is_empty(): _rival(_asking.pop_back())   # (one nation a second)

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
		var bill := price(owner, b.key, int(r.stage))
		var part := roundf(bill * lent(owner, b.key))
		if not _pay(owner, bill - part):
			if owner == 0 and not r.waiting: w.hud.notice("%s stands still: your part of the next stage is $%d." % [name_for(0, b.key), int(bill - part)], b.root.position)
			r.waiting = true
			return
		if part > 0.0: _owe(owner, b.key, part)
		r.paid = float(r.paid) + bill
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
	if w.disputes != null and gives(owner, b.key).keys().any(func(k): return k in ["foodPct", "homes", "heat", "admin", "incomePct", "extractPct"]): w.disputes.growth[owner] = minf(0.3, w.disputes.income_bonus(owner) + 0.04)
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
	var bill := fair_price(owner)
	if not (spend(owner, bill) if owner > 0 else w.economy.pay({"money": bill})): return "Hosting it costs $%d." % int(bill)
	var f := fair(owner)
	f.left = FAIR_TIME
	f.paid = bill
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
		if has(id) >= cost(id, key) * (float(SHARES[0]) + float(SHARES[1])) * (1.0 - lent(id, key)) and has(id) >= price(id, key, 0) and owed(id) < OWE_MOST: _begin(n, key)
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
	var worth := {"workRail": economy * 1.2, "workRoad": economy * 1.1, "workPort": economy * 1.15, "workAirport": economy, "workEnergy": economy * 1.1, "workMine": economy, "workSolar": economy * 0.5 + society * 0.4,
		"workNuclear": economy * 0.7 + science * 0.3, "workDam": economy * 0.6 + society * 0.5, "workIndustry": science * 0.8 + economy * 0.3, "workFusion": science * 0.6 + economy * 0.5, "workSpaceport": science * 1.05,
		"workWater": society * 1.1, "workFarm": society * 0.9 + 0.1, "workHomes": society, "workCapital": society * 0.8 + 0.1, "workShield": 0.2 + fear}
	# First on a country's list is what it is really set on.
	var mine := list(id)
	for i in range(mine.size()): worth[mine[i]] = float(worth[mine[i]]) * (1.3 - 0.06 * i)
	var n = w.market.ai_nation(id)
	var best := ""
	for key in mine:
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
	var bill := price(n.id, key, 0)
	if not spend(n.id, bill): return
	var b: Dictionary = w.place_building(key, at, n.id, false)
	w.close_navigation(b.root.position, w.DISTRICT_NAV_SIZE)
	w.streets_changed()
	begun(b, bill)

# ---------------------------------------------------------------- saves

func capture() -> Dictionary:
	return {"rate": rate, "loans": loans, "borrow": borrow, "books": books, "fairs": fairs, "fund": fund, "opened": opened, "told": told}.duplicate(true)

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
	loans.clear()
	for id in data.get("loans", {}): loans[int(id)] = data.loans[id].duplicate(true)
	borrow = data.get("borrow", {}).duplicate()
	rate = float(data.get("rate", 0.0))
	idle.clear()
	_adopt()
	opened = data.get("opened", []).duplicate(true)
	told = bool(data.get("told", false))
	refresh()

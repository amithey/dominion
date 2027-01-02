extends RefCounted
## National companies (native/FOURTEEN-2027-01.md, 8): somewhere to put a late treasury, and something to lose.
##
## The state founds a company in one of six branches and puts money into it, level by level. Its plants are the nation's own
## buildings of that branch: a company of level 3 needs three of them at work. A plant that is destroyed, cut off, knocked out or
## badly damaged does not work, and the company earns and gives that much less. Exports bring more with every trade pact and less
## with every enemy. Rivals found companies by the same rules, and theirs are hit the same way.

const Progression := preload("res://scripts/progression.gd")
const TICK := 1.0
const MOST := 5
const FIRST := 2000.0
const DEARER := 1.8             # each level against the last
const PAYS_BACK := 4000.0       # seconds until a company at full work has earned what was put in, without exports
const GROWTH := 60.0            # seconds for an expansion
const PACT := 0.08              # more from every trade pact, to 40%
const ENEMY := 0.1              # less for every enemy, to 40%
const RIVAL_EVERY := 45.0
const RIVAL_KEEPS := 2500.0     # a rival invests only what it has above this

## branch -> name, its plants, what one level gives at full work (a research.gd bonus, {} where trade itself is the gain), the words
const BRANCHES := {
	"energy": ["National Energy", ["powerPlant", "oilRefinery", "offshoreRig", "nuclearReactor", "solarFarm"], {"prodPct": 0.02}, "Production +2%"],
	"arms": ["National Arsenals", ["tankFactory", "shipyard", "ammoDepot"], {"costVehiclePct": -0.02}, "Vehicles and ships 2% cheaper"],
	"shipping": ["National Shipping Line", ["port", "fishingWharf", "warehouse"], {"tradeRoutes": 0.5}, "One more trade route for every two levels"],
	"works": ["National Construction", ["extractor", "mountainMine", "railwayStation"], {"buildPct": 0.03}, "Building 3% faster"],
	"electronics": ["National Electronics", ["university", "techPark", "chipFab"], {"researchPct": 0.03}, "Research +3%"],
	"food": ["National Farms", ["farm", "foodDepot"], {"happiness": 0.8}, "Happiness +0.8"],
}

var w: Node
var books := {}                 # nation -> {branch: {level, put, growing, earned}}
var asleep := false             # tests: the rivals found nothing
var _t := 0.0
var _output := {}               # "nation:branch" -> 0 to 1, as of this second
var _rival := {}
var _told := ""

func _init(world: Node) -> void:
	w = world

func of(id: int) -> Dictionary: return books.get_or_add(id, {})

func level(id: int, branch: String) -> int: return int(of(id).get(branch, {}).get("level", 0))

func plants(id: int, branch: String) -> Array:
	return w.buildings.filter(func(b): return int(b.owner) == id and not b.dead and b.built and b.key in BRANCHES[branch][1])

func works(b: Dictionary) -> float:
	if not b.get("supplied", true) or b.get("blackout", false) or w.disabled(b): return 0.0
	return clampf(float(b.hp) / maxf(float(b.max_hp), 1.0) * 1.25 - 0.25, 0.0, 1.0)   # (a quarter of its health left: nothing)

## How much of it is at work: 1 with a plant for every level.
func output(id: int, branch: String) -> float:
	return float(_output.get("%d:%s" % [id, branch], 0.0))

func _measure() -> void:
	_output.clear()
	var kinds := {}
	for branch in BRANCHES:
		for key in BRANCHES[branch][1]: kinds[key] = branch
	var sum := {}
	for b in w.buildings:
		if b.dead or not b.built or not kinds.has(b.key): continue
		var k := "%d:%s" % [int(b.owner), kinds[b.key]]
		sum[k] = float(sum.get(k, 0.0)) + works(b)
	for id in books:
		for branch in books[id]:
			var k := "%d:%s" % [id, branch]
			_output[k] = clampf(float(sum.get(k, 0.0)) / maxf(1.0, level(id, branch)), 0.0, 1.0)

func price(id: int, branch: String) -> float: return roundf(FIRST * pow(DEARER, level(id, branch)) / 100.0) * 100.0

func exports(id: int) -> float:
	var m := 1.0
	var pacts := 0
	for other in range(w.diplomacy.n):
		if other != id and not w.diplomacy.defeated(other) and w.diplomacy.pact[id][other]: pacts += 1
	m += minf(PACT * pacts, 0.4)
	return m - minf(ENEMY * w.diplomacy.enemies_of(id).size(), 0.4)

## Dollars a second.
func earns(id: int, branch: String) -> float:
	return float(of(id).get(branch, {}).get("put", 0.0)) / PAYS_BACK * output(id, branch) * exports(id)

func income(id: int) -> float:
	var sum := 0.0
	for branch in of(id): sum += earns(id, branch)
	return sum

func problem(id: int, branch: String) -> String:
	var at := level(id, branch)
	if at >= MOST: return "As large as it gets"
	if of(id).get(branch, {}).has("growing"): return "It is being expanded"
	if at == 0 and plants(id, branch).is_empty(): return "Needs one of its plants first"
	return ""

func invest(branch: String, id := 0) -> String:
	var why := problem(id, branch)
	if why != "": return why
	var cost := price(id, branch)
	if id == 0:
		if not w.economy.pay({"money": cost}): return "It takes $%d." % int(cost)
	else: w.market.ai_nation(id).money -= cost
	var c: Dictionary = of(id).get_or_add(branch, {"level": 0, "put": 0.0, "earned": 0.0})
	c.growing = GROWTH
	c.put = float(c.put) + cost
	if int(c.level) == 0:   # it opens its doors at once; the next levels take building
		c.level = 1
		c.erase("growing")
	_measure()
	return ""

func update(delta: float) -> void:
	_t += delta
	if _t < TICK: return
	var dt := _t
	_t = 0.0
	if w.match_stopped(): return
	_measure()
	for id in books:
		var nation = w.market.ai_nation(id) if id > 0 else null
		if id > 0 and (nation == null or nation.defeated): continue
		for branch in books[id]:
			var c: Dictionary = books[id][branch]
			if c.has("growing"):
				c.growing = float(c.growing) - dt
				if c.growing <= 0.0:
					c.erase("growing")
					c.level = int(c.level) + 1
					if id == 0: w.hud.notice("%s is now a company of level %d." % [BRANCHES[branch][0], c.level])
			var got := earns(id, branch) * dt
			c.earned = float(c.earned) + got
			if id == 0: w.economy.res.money += got
			else: nation.money += got
	_follow_player()
	if not asleep: _rivals(dt)

## The player's bonuses, recomputed only when they change.
func bonuses() -> Dictionary:
	var out := {}
	for branch in of(0):
		var fx: Dictionary = BRANCHES[branch][2]
		for k in fx: out[k] = float(out.get(k, 0.0)) + snappedf(float(fx[k]) * level(0, branch) * output(0, branch), 0.001)
	return out

func _follow_player() -> void:
	var now := JSON.stringify(bonuses())
	if now == _told: return
	_told = now
	if w.research != null: w.research._recompute()
	w.economy.recalculate()

## A plant of a company is gone (world.destroy_building).
func building_lost(b: Dictionary) -> void:
	for branch in BRANCHES:
		if not b.key in BRANCHES[branch][1] or level(int(b.owner), branch) == 0: continue
		var was := earns(int(b.owner), branch)
		_measure()
		var lost := was - earns(int(b.owner), branch)
		if lost < 0.05 or w.hud == null: return
		if int(b.owner) == 0: w.hud.notice("%s lost its %s: $%.1f a second less until it is replaced." % [BRANCHES[branch][0], b.def.name, lost], b.root.position)
		elif int(b.get("last_by", -1)) == 0: w.hud.notice("That %s belonged to the %s company of %s, which now earns $%.1f a second less." % [b.def.name, str(BRANCHES[branch][0]), w.diplomacy.name_of(int(b.owner)), lost], b.root.position)
		return

## A rival puts its spare money where it has the most plants for the level.
func _rivals(dt: float) -> void:
	if w.ai == null: return
	for n in w.ai.nations:
		_rival[n.id] = float(_rival.get(n.id, RIVAL_EVERY * randf_range(0.5, 1.5))) - dt * float(n.speed)
		if _rival[n.id] > 0.0 or n.defeated: continue
		_rival[n.id] = RIVAL_EVERY * randf_range(0.8, 1.3)
		var best := ""
		var room := 0.0
		for branch in BRANCHES:
			if problem(n.id, branch) != "" or float(n.money) - price(n.id, branch) < RIVAL_KEEPS: continue
			var spare := float(plants(n.id, branch).size()) / float(level(n.id, branch) + 1)
			if spare > room:
				room = spare
				best = branch
		if best != "" and room >= 1.0: invest(best, n.id)

func capture() -> Dictionary: return {"books": books}.duplicate(true)

func restore(data: Dictionary) -> void:
	books.clear()
	_rival.clear()
	_told = ""
	for id in data.get("books", {}):
		books[int(id)] = data.books[id].duplicate(true)
		for branch in books[int(id)].keys():
			if not BRANCHES.has(branch): books[int(id)].erase(branch)
			else: books[int(id)][branch].level = int(books[int(id)][branch].level)
	_measure()

extends RefCounted
## The high command: whom a government lets run its wars (native/HIGH-COMMAND-2026-12-27.md).
##
## Four posts. Nobody in them moves a soldier: they change how the war is run, what it costs, and what the government is told.
## (The commanders of divisions, air wings and fleets are generals.gd.)
##   Chief     of the General Staff: the way of the war, one measure of his or her own that waits for approval (`PLANS`), and
##             the judgement a government hears before it opens an operation or a war (`verdict`)
##   Land      the divisions: preparation, losses, men
##   Air       aircraft, interceptors and what every shot costs
##   Supply    fuel, depots and training
## A general has a school (`SCHOOLS`): what it gives grows with skill, what it costs does not. It takes a minute to take over.
## A blunt general is the abler one as a rule, tells the truth, and is less of a friend; a courtier always says it will go well.
## Fame comes with towns taken and operations that worked. Dismissing a famous general costs the army's temper and the nation's
## heart; one who is famous and no friend is a danger in office. An unfriendly one resigns.
## A post nobody was appointed to is held by a deputy, who changes nothing. The first appointment to each post is free.
##
## Rivals choose by their foreign policy. An autocracy at peace takes the loyal ones, and after five minutes of war the able.
## `desk` is plain numbers and words, so it is saved as it is.

const Doctrine := preload("res://scripts/national_doctrine.gd")
const Generals := preload("res://scripts/generals.gd")
const SETTLE := 60.0           # seconds a new general needs before anything changes
const REFRESH := 300.0         # new candidates
const OFFERED := 3
const REST := 300.0            # between two measures of a chief
const HARD_WAR := 300.0        # after so long at war an autocracy asks who is able, not who is loyal
const PATIENCE := 240.0        # a rival does not change a commander twice within this
const FAMOUS := 70.0
const COLD := 40.0             # loyalty below which a famous general is a danger
const LEAVES := 20.0           # and below which one resigns
const BLUNT := 65.0
const COURTIER := 40.0
const POSTS := {
	"chief": ["Chief of the General Staff", "The way of the war, and what you are told before one"],
	"land": ["Commander of Land Forces", "Divisions: preparation, losses, their men"],
	"air": ["Commander of Air and Missile Forces", "Aircraft, interceptors and the cost of a shot"],
	"supply": ["Chief of Logistics", "Fuel, depots and training"],
}
## post -> school -> name, words, fx (grows with skill), price (does not). `STATS` says what each number is.
const SCHOOLS := {
	"chief": {
		"movement": {"name": "War of movement", "words": "Strike before they are ready.", "fx": {"prepPct": 0.4, "prepMax": 0.05}, "price": {"orgLoss": 0.2}},
		"attrition": {"name": "War of attrition", "words": "The side with more men left wins.", "fx": {"trainPct": 0.12, "orgLoss": -0.2}, "price": {"lossPct": 0.3}},
		"limited": {"name": "Limited war", "words": "One aim, then home.", "fx": {"opOver": -0.35, "opPress": -8.0, "opSettle": 0.12}, "price": {"prepPct": -0.2}},
		"depth": {"name": "Defence in depth", "words": "Let them come, and break on it.", "fx": {"dugIn": -0.08, "orgGain": 0.25}, "price": {"prepPct": -0.25}},
	},
	"land": {
		"breakthrough": {"name": "Breakthrough", "words": "Everything at one point.", "fx": {"prepMax": 0.06}, "price": {"fuelPct": 0.25}},
		"methodical": {"name": "Step by step", "words": "No attack without fire first.", "fx": {"attackTaken": -0.08}, "price": {"prepPct": -0.2}},
		"soldiers": {"name": "The soldiers' general", "words": "Rest, rotation, and no wasted lives.", "fx": {"lossPct": -0.35, "orgGain": 0.15}, "price": {"prepMax": -0.04}},
	},
	"air": {
		"strike": {"name": "Offensive air power", "words": "Win it in their sky.", "fx": {"airDmg": 0.08}, "price": {"interceptPct": -0.03}},
		"shield": {"name": "Air defence first", "words": "Nothing gets through to the towns.", "fx": {"interceptPct": 0.05}, "price": {"airDmg": -0.05}},
		"thrift": {"name": "Full magazines", "words": "No costly round at a cheap target.", "fx": {"shotCost": -0.15}, "price": {"airDmg": -0.03}},
	},
	"supply": {
		"forward": {"name": "Depots at the front", "words": "Supply goes ahead of the army.", "fx": {"reach": 80.0, "supplyGain": 0.5}, "price": {"fuelPct": 0.15}},
		"reserves": {"name": "Trained reserves", "words": "There is always another brigade.", "fx": {"trainPct": 0.10, "orgGain": 0.1}, "price": {"reach": -40.0}},
		"thrift": {"name": "Lean columns", "words": "Every litre is counted.", "fx": {"fuelPct": -0.25}, "price": {"supplyGain": -0.3}},
	},
}
## What each number is in words, and whether more of it is good: "%" a share, "p" points as they are, "m" metres, "c" points of a hundred.
const STATS := {
	"prepPct": ["speed of preparing an attack", "%"], "prepMax": ["highest bonus of a prepared attack", "c"], "orgLoss": ["organisation lost in fighting", "%"],
	"orgGain": ["organisation regained at rest", "%"], "trainPct": ["speed of training", "%"], "lossPct": ["war support lost with every loss", "%"],
	"opOver": ["overreach in operations", "%"], "opPress": ["pressure on the other side to call it a war", "p"], "opSettle": ["chance that an operation settles the quarrel", "c"],
	"dugIn": ["damage taken by divisions dug in", "c"], "attackTaken": ["damage taken in a prepared attack", "%"], "fuelPct": ["fuel of vehicles and divisions", "%"],
	"airDmg": ["damage of aircraft", "%"], "interceptPct": ["chance of interception", "c"], "shotCost": ["price of shots and interceptors", "%"],
	"reach": ["reach of supply to divisions", "m"], "supplyGain": ["speed of resupply", "%"],
}
## The one measure each chief asks leave for. Only in a war or an operation.
const PLANS := {
	"movement": {"name": "Operation under silence", "words": "Attacks are prepared twice as fast, and the enemy does not notice.", "cost": 900.0, "time": 120.0, "fx": {"prepPct": 1.0}},
	"attrition": {"name": "Call up the reserves", "words": "Training 25% faster. War support falls by 5.", "cost": 600.0, "time": 120.0, "fx": {"trainPct": 0.25}, "support": -5.0},
	"limited": {"name": "A quiet channel", "words": "Officers of both sides talk. An operation is less likely to become a war, and more likely to settle the quarrel.", "cost": 500.0, "time": 180.0, "fx": {"opPress": -15.0, "opSettle": 0.2}},
	"depth": {"name": "Back to prepared lines", "words": "Divisions at rest recover twice as fast, and those dug in take less. Prepared attacks are weaker.", "cost": 700.0, "time": 120.0, "fx": {"orgGain": 1.0, "dugIn": -0.06, "prepMax": -0.1}},
}
## The chiefs a foreign policy prefers (national_doctrine.gd), the most likely first.
const PREFERS := {"guardian": ["limited", "movement"], "trader": ["limited", "depth"], "fortress": ["depth", "movement"], "claimant": ["attrition", "movement"],
	"nonaligned": ["depth", "attrition"], "rebuilding": ["depth", "limited"], "movement": ["attrition", "depth"]}
## Where a general from the field fits, by trait (generals.gd).
const FROM_FIELD := {"spearhead": "breakthrough", "reckless": "breakthrough", "drones": "breakthrough", "gunner": "methodical", "fortress": "methodical", "cautious": "methodical",
	"admiral": "methodical", "infantry": "soldiers", "inspiring": "soldiers", "logistician": "soldiers"}

var w: Node
var asleep := false            # (checks of other systems: test_kit.gd)
var desk := {}                 # nation -> {posts, used, plan, plan_until, plan_ready, war_since, changed}
var offers := {}               # post -> the player's candidates
var next_offer := 0.0
var _sum := {}                 # nation -> stat -> value
var _rng := RandomNumberGenerator.new()   # (its own, so that it does not shift the dice of everything else)
var _names := {}               # surnames in use
var _t := 0.0
var _slow := 0.0

func _init(world: Node) -> void:
	w = world
	_rng.seed = randi()
	_start()

func _start() -> void:
	desk.clear()
	_sum.clear()
	for id in range(w.map.nations.size()):
		desk[id] = _fresh()
		if id > 0:
			for post in POSTS: _choose(id, post)
			for post in POSTS: desk[id].posts[post].ready_at = 0.0
	_offer()
	refresh()

static func _fresh() -> Dictionary:
	return {"posts": {}, "used": [], "plan": "", "plan_until": 0.0, "plan_ready": 0.0, "war_since": -1.0, "changed": -1000.0}

# ---------------------------------------------------------------- people

func _name(id: int) -> String:
	var pool: Array = Generals.NAMES.get(Generals.Factions.identity(w, id), Generals.NAMES["*"])
	var free: Array = pool.filter(func(n): return not _names.has("%d:%s" % [id, n]))   # (a surname comes back only when all have been used)
	if free.is_empty():
		for n in pool: _names.erase("%d:%s" % [id, n])
		free = pool
	var surname: String = free[_rng.randi() % free.size()]
	_names["%d:%s" % [id, surname]] = true
	return "Gen. %s. %s" % ["ABDEGHIJKLMNRSTY"[_rng.randi() % 16], surname]

func make(id: int, post: String, school := "") -> Dictionary:
	if school == "": school = SCHOOLS[post].keys()[_rng.randi() % SCHOOLS[post].size()]
	var candour := _rng.randf_range(15.0, 95.0)
	var skill := clampi(roundi(1.0 + candour / 27.0 + _rng.randf_range(-1.0, 1.0)), 1, 5)
	return {"name": _name(id), "post": post, "school": school, "skill": skill, "candour": candour, "loyalty": clampf(95.0 - candour * 0.5 + _rng.randf_range(-10.0, 10.0), 0.0, 100.0),
		"fame": clampf(skill * 7.0 + _rng.randf_range(-6.0, 12.0), 0.0, 100.0), "ready_at": 0.0}

func _offer() -> void:
	for post in POSTS:
		var schools: Array = SCHOOLS[post].keys()
		while schools.size() > OFFERED: schools.remove_at(_rng.randi() % schools.size())
		offers[post] = schools.map(func(s): return make(0, post, s))   # (three different schools: a choice of ways, not of names)
	next_offer = w.game_time + REFRESH

## The general in a post, {} while a deputy holds it.
func holder(id: int, post: String) -> Dictionary:
	return desk.get(id, {}).get("posts", {}).get(post, {})

static func temper(g: Dictionary) -> String:
	if float(g.candour) >= BLUNT: return "Blunt: tells you the truth"
	return "Courtier: tells you what you want to hear" if float(g.candour) < COURTIER else "Careful: puts bad news gently"

func settled(g: Dictionary) -> bool:
	return not g.is_empty() and w.game_time >= float(g.ready_at)

func dangerous(g: Dictionary) -> bool:
	return not g.is_empty() and float(g.fame) >= FAMOUS and float(g.loyalty) < COLD

# ---------------------------------------------------------------- appointments

func price(g: Dictionary) -> float:
	return 0.0 if not str(g.post) in desk[0].used else 300.0 + 200.0 * int(g.skill)

func appoint(post: String, index: int) -> String:
	var row: Array = offers.get(post, [])
	if index < 0 or index >= row.size(): return ""
	var g: Dictionary = row[index]
	var cost := price(g)
	if cost > 0.0 and not w.economy.pay({"money": cost}): return "This appointment costs $%d." % int(cost)
	row.remove_at(index)
	_seat(0, g)
	return "%s takes over as %s. It takes a minute before anything changes." % [g.name, POSTS[post][0]]

func _seat(id: int, g: Dictionary) -> void:
	_part(id, holder(id, g.post))
	g.ready_at = w.game_time + SETTLE
	desk[id].posts[g.post] = g
	if not str(g.post) in desk[id].used: desk[id].used.append(str(g.post))
	refresh()

## What it costs to send somebody away: [war support, the army's temper].
static func parting(g: Dictionary) -> Array:
	return [float(g.fame) * 0.05, 4.0 + float(g.fame) * 0.1]

func _part(id: int, g: Dictionary) -> void:
	if g.is_empty(): return
	var cost := parting(g)
	if w.support != null: w.support.change(id, -cost[0])
	if w.politics != null: w.politics.please("army", -cost[1], id)
	_empty(id, g.post)

func _empty(id: int, post: String) -> void:
	desk[id].posts.erase(post)
	if post == "chief": desk[id].plan_until = 0.0   # (the measure was that chief's own)
	refresh()

func dismiss(post: String) -> String:
	var g := holder(0, post)
	if g.is_empty(): return ""
	_part(0, g)
	return "%s is relieved of command. A deputy holds the post." % g.name

## The post a general from the field is fit for, and the school.
static func seat_for(g: Dictionary) -> Array:
	if g.get("branch", "land") == "air": return ["air", "strike"]
	return ["land", FROM_FIELD.get(str(g.traits[0]), "methodical")]

## A commander from the field (generals.gd) joins the high command: no fee, and the fame of what was done there.
func promote(field: Dictionary) -> String:
	if not field.alive or int(field.level) < 2: return "Only a commander of the second level or higher."
	if field.get("branch", "land") == "sea": return "The high command has no post for an admiral."
	var seat := seat_for(field)
	var g := make(0, seat[0], seat[1])
	g.name = field.name
	g.skill = mini(5, 2 + int(field.level))
	g.fame = clampf(25.0 + int(field.kills) * 2.0, 0.0, 100.0)
	var deputy: Dictionary = w.generals.succeed(field)
	_seat(0, g)
	return "%s leaves the field to become %s.%s" % [g.name, POSTS[seat[0]][0], "" if deputy.is_empty() else " %s takes over the %s." % [deputy.name, w.generals.title(deputy)]]

# ---------------------------------------------------------------- what they change

static func gain(g: Dictionary) -> float:
	return 0.4 + 0.2 * int(g.skill)

## What your high command changes now, all posts together, in words; "" when it changes nothing.
func now_text(id := 0) -> String:
	var sum: Dictionary = _sum.get(id, {})
	return " · ".join(PackedStringArray(sum.keys().filter(func(k): return absf(float(sum[k])) > 0.001).map(func(k): return effect_text(k, float(sum[k])))))

## Read many times a second: only a look in a table.
func value(id: int, stat: String) -> float:
	return 0.0 if asleep else float(_sum.get(id, {}).get(stat, 0.0))

func refresh() -> void:
	var before: Dictionary = _sum.get(0, {})
	_sum = {}
	for id in desk:
		var out := {}
		for post in desk[id].posts:
			var g: Dictionary = desk[id].posts[post]
			if not settled(g): continue
			var s: Dictionary = SCHOOLS[post][g.school]
			for k in s.fx: out[k] = float(out.get(k, 0.0)) + float(s.fx[k]) * gain(g)
			for k in s.price: out[k] = float(out.get(k, 0.0)) + float(s.price[k])
		if plan_on(id):
			var fx: Dictionary = PLANS[desk[id].plan].fx
			for k in fx: out[k] = float(out.get(k, 0.0)) + float(fx[k])
		_sum[id] = out
	if _sum.get(0, {}) != before and w.get("research") != null: w.research._recompute()

## For the player's research bonuses (research._recompute); the rest is asked for where it matters.
func bonuses(id := 0) -> Dictionary:
	return {"trainPct": value(id, "trainPct")}

static func effect_text(stat: String, amount: float) -> String:
	var row: Array = STATS[stat]
	var sign := "+" if amount > 0.0 else "−"
	var n := absf(amount)
	var size: String = {"%": "%d%%" % roundi(n * 100.0), "c": "%d points" % roundi(n * 100.0), "p": "%d" % roundi(n), "m": "%d m" % roundi(n)}[row[1]]
	return "%s%s %s" % [sign, size, row[0]]

static func effects_text(g: Dictionary, which: String) -> String:
	var s: Dictionary = SCHOOLS[g.post][g.school][which]
	var times := gain(g) if which == "fx" else 1.0
	return " · ".join(PackedStringArray(s.keys().map(func(k): return effect_text(k, float(s[k]) * times))))

# ---------------------------------------------------------------- the chief's own measure

func plan_on(id: int) -> bool:
	return desk.has(id) and str(desk[id].plan) != "" and float(desk[id].plan_until) > w.game_time

func fighting(id: int) -> bool:
	return not w.diplomacy.enemies_of(id).is_empty() or (w.operations != null and w.operations.list.any(func(o): return id in [int(o.by), int(o.on)]))

func plan_blocked(id: int) -> String:
	var g := holder(id, "chief")
	if g.is_empty(): return "There is no chief"
	if plan_on(id): return "Under way"
	if not settled(g): return "The chief is still taking over"
	if float(desk[id].plan_ready) > w.game_time: return "Again in %d seconds" % ceili(float(desk[id].plan_ready) - w.game_time)
	if not fighting(id): return "Only in a war or an operation"
	return ""

func approve(id := 0) -> String:
	var why := plan_blocked(id)
	if why != "": return why
	var key: String = holder(id, "chief").school
	var p: Dictionary = PLANS[key]
	if id == 0:
		if not w.economy.pay({"money": p.cost}): return "This costs $%d." % int(p.cost)
	else:
		var n = w.market.ai_nation(id)
		if n == null or float(n.money) < float(p.cost): return "No money"
		n.money = float(n.money) - float(p.cost)
	if p.has("support") and w.support != null: w.support.change(id, float(p.support))
	desk[id].plan = key
	desk[id].plan_until = w.game_time + float(p.time)
	desk[id].plan_ready = w.game_time + float(p.time) + REST
	refresh()
	return "%s: approved, for %d seconds." % [p.name, int(p.time)]

## Whether the enemy fails to notice what `id` prepares (divisions.gd).
func unseen(id: int) -> bool:
	return not asleep and plan_on(id) and desk[id].plan == "movement"

# ---------------------------------------------------------------- what the government is told

func _power(id: int) -> float:
	return 1.0 + w.divisions.power(w.units.filter(func(u): return not u.dead and int(u.owner) == id and float(u.dmg) > 0.0))

## The chance the chief sees against `on`: [what is said, what is so]. A courtier adds to it.
func odds(id: int, on: int) -> Array:
	var mine := _power(id)
	var so := clampf(mine / (mine + _power(on)), 0.02, 0.98)
	var g := holder(id, "chief")
	var bias := maxf(0.0, BLUNT - float(g.candour)) * 0.006 if not g.is_empty() else 0.0
	return [clampf(so + bias, 0.02, 0.98), so]

## The chief's words before a war or an operation, "" from a deputy.
func verdict(on: int, id := 0) -> String:
	var g := holder(id, "chief")
	if g.is_empty() or asleep: return ""
	var p: float = odds(id, on)[0]
	var words := "We would win, and quickly." if p > 0.68 else ("We would probably win, at a price." if p > 0.54 else ("It could go either way." if p > 0.44 else ("We would probably lose." if p > 0.3 else "We would lose. Do not do it.")))
	var worry := ""
	if float(g.candour) >= COURTIER:
		if w.support != null and w.support.value(id) < 45.0: worry = "The people will not bear a long war."
		elif not w.diplomacy.enemies_of(id).filter(func(e): return e != on).is_empty(): worry = "But we are already fighting somebody else."
		elif id == 0 and w.economy != null and float(w.economy.res.oil) < 60.0: worry = "We have no fuel for it."
	return "%s, your chief of staff (%s): \"%s%s\"" % [g.name, temper(g).split(":")[0].to_lower(), words, " " + worry if worry != "" else ""]

## How a government told too well of its chances sees the other army: smaller than it is (disputes.gd).
func nerve(id: int) -> float:
	var g := holder(id, "chief")
	if asleep or g.is_empty(): return 1.0
	return 0.85 if float(g.candour) < COURTIER else (1.05 if float(g.candour) >= BLUNT else 1.0)

## What a chief adds to a government's own liking for operations over wars (military_operations.gd).
func leaning(id: int) -> float:
	var g := holder(id, "chief")
	return 0.0 if asleep or g.is_empty() else float({"limited": 0.2, "movement": -0.1, "attrition": -0.15}.get(g.school, 0.0))

# ---------------------------------------------------------------- success and failure

func renown(id: int, amount: float, posts := ["chief", "land"]) -> void:
	for post in posts:
		var g := holder(id, post)
		if not g.is_empty(): g.fame = clampf(float(g.fame) + amount, 0.0, 100.0)

func town_taken(from: int, by: int) -> void:
	if asleep: return
	renown(by, 10.0)
	renown(from, -12.0)
	if from > 0 and _rng.randf() < 0.5: _replace(from, "land" if _rng.randf() < 0.6 else "chief")

## An agent has killed the chief of defence (espionage.gd): a successor, who needs time.
func assassinated(id: int) -> void:
	if asleep or holder(id, "chief").is_empty(): return
	_empty(id, "chief")
	desk[id].changed = w.game_time
	if id > 0: _choose(id, "chief")

# ---------------------------------------------------------------- time

func update(delta: float) -> void:
	if asleep: return
	_t += delta
	if _t < 1.0: return
	var dt := _t
	_t = 0.0
	if w.game_time >= next_offer: _offer()
	for id in desk:
		if id > 0 and w.diplomacy.defeated(id): continue
		if w.diplomacy.enemies_of(id).is_empty(): desk[id].war_since = -1.0
		elif float(desk[id].war_since) < 0.0: desk[id].war_since = w.game_time
		for post in desk[id].posts.keys(): _live(id, post, dt)
	refresh()
	_slow += dt
	if _slow >= 10.0:
		_slow = 0.0
		_rivals()

func _live(id: int, post: String, dt: float) -> void:
	var g := holder(id, post)
	var on: bool = w.politics != null and w.politics.enabled
	var mood: float = w.politics.state[id].mood.army if on else 55.0
	var heart: float = w.support.value(id) if w.support != null else 60.0
	var goal := 54.0 + (mood - 50.0) * 0.6 + (heart - 50.0) * 0.2 - float(g.fame) * 0.25 + (50.0 - float(g.candour)) * 0.15
	g.loyalty = clampf(move_toward(float(g.loyalty), goal, dt * 0.06), 0.0, 100.0)
	if dangerous(g) and on:
		if w.politics.regime(id) == "autocracy": w.politics.state[id].plot = minf(100.0, float(w.politics.state[id].plot) + 0.6 * dt)   # (a quiet army forgets 0.4 a second)
		else: w.politics.gain_capital(-0.04 * dt, id)
		if id == 0 and not g.get("told", false):
			g.told = true
			w.hud.notice("%s is more popular than you, and no friend. %s" % [g.name, "Officers listen." if w.politics.regime(0) == "autocracy" else "The opposition listens."])
	if float(g.loyalty) < LEAVES and _rng.randf() < dt / 90.0:
		if w.support != null: w.support.change(id, -3.0)
		_empty(id, post)
		if id == 0: w.hud.notice("%s resigns as %s, and says why in public." % [g.name, POSTS[post][0]])

# ---------------------------------------------------------------- the rivals

func _choose(id: int, post: String) -> void:
	var liked: Array = PREFERS.get(Doctrine._row(w, id)[0], ["depth"])
	var row: Array = []
	for i in range(OFFERED):
		row.append(make(id, post, liked[0 if _rng.randf() < 0.65 else 1] if post == "chief" else ""))
	var hard: bool = float(desk[id].war_since) >= 0.0 and w.game_time - float(desk[id].war_since) > HARD_WAR
	var by := "loyalty" if w.support != null and w.support.regime(id) == "autocracy" and not hard else "skill"
	row.sort_custom(func(a, b): return float(a[by]) > float(b[by]))
	_seat(id, row[0])

func _replace(id: int, post: String) -> void:
	if w.game_time - float(desk[id].changed) < PATIENCE or holder(id, post).is_empty(): return
	var old: String = holder(id, post).name
	desk[id].changed = w.game_time   # (a vacancy filled is no dismissal, and does not count)
	_choose(id, post)
	if post == "chief" and w.diplomacy.at_war(0, id):
		w.hud.notice("%s dismisses %s. %s takes over: %s." % [w.diplomacy.name_of(id), old, holder(id, post).name, str(SCHOOLS.chief[holder(id, post).school].name).to_lower()])

func _rivals() -> void:
	for n in w.ai.nations:
		var id: int = int(n.id)
		if w.diplomacy.defeated(id) or not desk.has(id): continue
		for post in POSTS: if holder(id, post).is_empty(): _choose(id, post)
		if float(desk[id].war_since) >= 0.0 and w.support != null and w.support.value(id) < 35.0: _replace(id, "chief")
		elif float(desk[id].war_since) >= 0.0 and w.game_time - float(desk[id].war_since) > HARD_WAR and int(holder(id, "chief").skill) <= 2: _replace(id, "chief")
		if plan_blocked(id) == "" and float(n.money) > float(PLANS[holder(id, "chief").school].cost) * 2.0 and _wants_plan(id): approve(id)

func _wants_plan(id: int) -> bool:
	match str(holder(id, "chief").school):
		"limited": return w.operations != null and w.operations.busy(id)
		"movement": return w.divisions.of(id).any(func(d): return not d.plan.is_empty())
		"attrition": return w.support == null or w.support.value(id) > 45.0
	return w.divisions.of(id).any(func(d): return float(d.org) < 50.0)

# ---------------------------------------------------------------- save

func capture() -> Dictionary:
	return {"desk": desk, "offers": offers, "next_offer": next_offer}.duplicate(true)

func restore(data: Dictionary) -> void:
	_t = 0.0
	_slow = 0.0
	_start()
	if data.is_empty(): return
	next_offer = float(data.get("next_offer", next_offer))
	for post in POSTS: if data.get("offers", {}).has(post): offers[post] = data.offers[post].map(_read)
	for id in desk:
		var saved: Dictionary = data.get("desk", {}).get(str(id), data.get("desk", {}).get(id, {}))
		if saved.is_empty(): continue
		desk[id] = _fresh()
		desk[id].merge(saved.duplicate(true), true)
		for post in desk[id].posts: desk[id].posts[post] = _read(desk[id].posts[post])
	refresh()

static func _read(g: Dictionary) -> Dictionary:
	var out: Dictionary = g.duplicate(true)
	out.skill = int(out.skill)
	return out

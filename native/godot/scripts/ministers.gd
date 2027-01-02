extends RefCounted
## Work handed to ministers (native/FOURTEEN-2027-01.md, 7). The treasury and the interior were there before (home_politics.gd,
## regions.gd); here are research, trade and repairs. A minister starts when you trust them and stops the moment you do not: what
## they ordered stays, what they have not ordered is yours. None of them commands troops, builds, or makes peace and war.
## They leave RESERVE in the treasury. A better minister looks in more often.

const RESERVE := 400.0
const WORK := {
	"treasury": "Sets the taxes so that the budget stays balanced",
	"interior": "Answers the towns' requests for you, as well as their skill allows",
	"industry": "Keeps the research list full: what is nearest to done first, then the cheapest",
	"foreign": "Opens trade routes for what you have too much of or lack, and closes them when they are no longer needed",
	"defence": "Orders repairs for damaged vehicles, ships, aircraft and buildings out of the fight",
}
const EVERY := {"industry": 12.0, "foreign": 30.0, "defence": 6.0}
const QUEUE := 2                # projects kept waiting
const PLENTY := 0.6             # of the store: sold above, and no longer bought
const LACK := 0.2               # bought below, and no longer sold

var w: Node
var done := {"industry": 0, "foreign": 0, "defence": 0}   # orders given, for the cabinet
var said := {}                  # role -> what they did last
var _due := {}
var _t := 0.0

func _init(world: Node) -> void:
	w = world

func update(delta: float) -> void:
	_t += delta
	if _t < 1.0: return
	var dt := _t
	_t = 0.0
	if w.get("politics") == null or w.match_stopped(): return
	for role in EVERY:
		if not w.politics.delegated(role):
			_due.erase(role)
			continue
		_due[role] = float(_due.get(role, 2.0)) - dt
		if _due[role] > 0.0: continue
		_due[role] = EVERY[role] * (1.4 - 0.13 * float(w.politics.state[0].ministers[role].skill))
		match role:
			"industry": _research()
			"foreign": _trade()
			"defence": _repairs()

func _did(role: String, words: String) -> void:
	done[role] = int(done[role]) + 1
	said[role] = words

func _research() -> void:
	var r: Node = w.research
	if r == null or r.queue.size() >= QUEUE: return
	var best := ""
	var least := INF
	for key in r.discoveries:
		if key in r.queue or not r.shown(key) or not r.available(key): continue
		var left := 0.0
		for stage in range(r.stage_of(key), 3): left += r.stage_points(key, stage)
		if left < least:
			least = left
			best = key
	if best != "" and r.enqueue(best) == "": _did("industry", "Research: %s" % r.def_of(best).get("name", best))

func _repairs() -> void:
	if w.economy.res.money < RESERVE: return
	var n := 0
	for e in w.units + w.buildings:
		if int(e.owner) != 0 or e.dead or e.get("repairing", false) or float(e.hp) >= float(e.max_hp) * 0.9: continue
		if e.get("is_building", false):
			if not e.built or float(e.get("fire", 0.0)) > 0.001: continue
		elif not e.get("vehicle", false) or e.get("enemy") != null or e.has("convoy"): continue
		if w.game_time - float(e.get("last_hit", -100.0)) < 8.0: continue
		e.repairing = true
		n += 1
	if n > 0: _did("defence", "Repairs ordered: %d" % n)

func _trade() -> void:
	var m: Node = w.market
	var eco: Node = w.economy
	for r in m.routes.duplicate():   # their own routes only: yours are yours
		if not r.get("minister", false) or r.shipment != null: continue
		var full: float = float(eco.res.get(r.res, 0.0)) / maxf(m.cap_of(r.res), 1.0)
		if (r.dir == "export" and full < LACK) or (r.dir == "import" and full > PLENTY):
			m.close_route(r.id)
			_did("foreign", "Closed: %s" % r.res)
			return
	var lacks := []
	var plenty := []
	for res in m.cfg.price:
		if m.routes.any(func(r): return r.res == res) or res == "uranium": continue
		var cap: float = m.cap_of(res)
		if not is_finite(cap) or cap <= 0.0: continue
		var share: float = float(eco.res.get(res, 0.0)) / cap
		if share < LACK and float(eco.rates.get(res, 0.0)) <= 0.0: lacks.append([share, res])
		elif share > PLENTY and float(eco.rates.get(res, 0.0)) > 0.0: plenty.append([-share, res])
	lacks.sort()
	plenty.sort()
	for want in (lacks.map(func(x): return [x[1], "import"]) if eco.res.money > RESERVE else []) + plenty.map(func(x): return [x[1], "export"]):
		for nation in range(1, w.diplomacy.n):
			if m.route_problem(nation, want[0]) != "": continue
			m.open_route(nation, want[0], want[1], 25)
			m.routes[-1].minister = true
			_did("foreign", "%s %s %s %s" % ["Buys" if want[1] == "import" else "Sells", want[0], "from" if want[1] == "import" else "to", w.diplomacy.name_of(nation)])
			return

func capture() -> Dictionary: return {"done": done, "said": said}.duplicate(true)

func restore(data: Dictionary) -> void:
	for role in done: done[role] = int(data.get("done", {}).get(role, 0))
	said = data.get("said", {}).duplicate()
	_due.clear()

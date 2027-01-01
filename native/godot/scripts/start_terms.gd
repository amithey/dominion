extends RefCounted
## Where a match begins (native/FOURTEEN-2027-01.md, 11): its era, the wealth of the nations, and alliances that hold to the end.
## The same terms for every nation. They are part of match_config ("era", "wealth", "blocs"), and left out of it at their usual values.

const ERAS := [["Founding", 0], ["Regional", 1], ["Urban", 2], ["Industrial", 3], ["Global", 4]]
## name -> money every nation has more, and what share of the stores the player starts with
const WEALTH := {"poor": ["Poor", -1.0, 0.5], "normal": ["Ordinary", 0.0, 1.0], "rich": ["Rich", 5000.0, 2.5], "abundant": ["Abundant", 20000.0, 6.0]}
const BLOCS := {
	"open": ["Open diplomacy", "Nations make and leave alliances by themselves."],
	"friend": ["One ally for you", "You and the first rival on the list are allies to the end. The others make their own friends."],
	"two": ["Two blocs", "Every second nation stands with you, the rest against you. A bloc is attacked as one and wins as one; peace between the blocs is possible, friendship is not."],
	"alone": ["All against you", "Your rivals are one bloc. They are not at war with you at the start, but a war with one is a war with all."],
}
const ACROSS := 35.0          # relations between two blocs never grow past this
const WITHIN := 50.0          # and within one never fall below this

static func normalize(options: Dictionary, out: Dictionary) -> void:
	var at := clampi(int(options.era) if options.get("era") is int or options.get("era") is float else 0, 0, 4)
	if at > 0: out.era = at
	var means := str(options.get("wealth", "normal"))
	if WEALTH.has(means) and means != "normal": out.wealth = means
	var ties := str(options.get("blocs", "open"))
	if BLOCS.has(ties) and ties != "open" and not str(out.style) in ["defence", "frontline"] and not (ties != "friend" and int(out.players) < 3): out.blocs = ties

## The bloc of nation `id`, or -1 when it is free.
static func bloc(config: Dictionary, id: int) -> int:
	match str(config.get("blocs", "open")):
		"friend": return 0 if id <= 1 else -1
		"two": return 0 if id % 2 == 0 else 1
		"alone": return 0 if id == 0 else 1
	return -1

static func together(config: Dictionary, a: int, b: int) -> bool:
	return a != b and bloc(config, a) >= 0 and bloc(config, a) == bloc(config, b)

static func across(config: Dictionary, a: int, b: int) -> bool:
	return bloc(config, a) >= 0 and bloc(config, b) >= 0 and bloc(config, a) != bloc(config, b)

## At the start of a match (a loaded one overwrites all of it).
static func begin(w: Node) -> void:
	var at := int(w.match_config.get("era", 0))
	if at > 0 and w.research != null:
		w.research.era = maxi(w.research.era, at)
		for key in w.research.discoveries:
			if w.research.era_of(key) < at: w.research.progress[key] = {"stage": 3, "work": 0.0, "paid": true}
		w.research._recompute()
		for n in w.ai.nations: n.tech = maxf(float(n.get("tech", 0.0)), at * 2.0)
	var means: Array = WEALTH[str(w.match_config.get("wealth", "normal"))]
	if means[0] != "Ordinary":
		for res in w.economy.res:
			if res != "money": w.economy.res[res] = minf(float(w.economy.res[res]) * float(means[2]), w.market.cap_of(res) if w.market != null else 1e9)
		w.economy.res.money = float(w.economy.res.money) * 0.5 if means[1] < 0.0 else float(w.economy.res.money) + float(means[1])
		for n in w.ai.nations: n.money = float(n.money) * 0.25 if means[1] < 0.0 else float(n.money) + float(means[1])
	var d: Node = w.diplomacy
	for a in range(d.n):
		for b in range(a + 1, d.n):
			if together(w.match_config, a, b):
				for grid in [d.alliance, d.pact, d.nap]: d.set_flag(grid, a, b, true)
				d.set_score(a, b, 80.0)
			elif across(w.match_config, a, b): d.set_score(a, b, -25.0)

## Whether all who are left standing are on the player's side.
static func won(w: Node) -> bool:
	return not w.buildings.any(func(b): return b.owner > 0 and b.key == "hq" and not b.dead and not together(w.match_config, 0, b.owner))

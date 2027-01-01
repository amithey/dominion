extends RefCounted
## The nation's money in one place (READING-2026-12-29.md): what comes in, what goes out, what is left. The economy's own ledger
## knows only part of it: the lines of the state budget, the regions' share, the fund for great works, their upkeep and the loans
## are paid by their own systems. `net` is what the treasury really gains or loses each second.

const STEPS := ["Much less", "Less", "Normal", "More", "Much more"]
const TAXES := {"Relief": "Low", "Standard": "Normal", "Levy": "High"}

## [[words, dollars a second]], what comes in above zero and what goes out below it.
static func lines(w: Node) -> Array:
	var out: Array = w.economy.ledger.get("money", []).duplicate()
	var known := 0.0
	for l in out: known += float(l[1])
	var rest: float = float(w.economy.rates.get("money", 0.0)) - known
	if absf(rest) > 0.02: out.append(["Everything else", rest])
	return out + paid(w)

## What is paid besides the economy's own sums.
static func paid(w: Node) -> Array:
	var out := []
	var add := func(words: String, amount: float): if absf(amount) >= 0.005: out.append([words, amount])
	var p = w.get("politics")
	if p != null and p.enabled:
		var more := 0
		var less := 0
		for l in p.BUDGET:
			var step: int = int(p.state[0].budget[l])
			if step > 0: more += step
			else: less += step
		add.call("What you spend beyond the normal", -more * step_cost(w))
		add.call("Saved by spending less", -less * step_cost(w))
		add.call("Interest on your debt", -float(p.state[0].debt) * p.INTEREST)
		if float(p.state[0].debt) > 0.0 and w.economy.res.money > 600.0: add.call("Paying back your debt", -p.PAY_BACK)
	if w.get("regions") != null and w.regions.active(): add.call("Your regions", -w.regions.income)
	if w.get("companies") != null: add.call("Your national companies", w.companies.income(0))
	if w.get("works") != null and w.works.enabled():
		add.call("Set aside for great works", -float(w.works.month["in"]))
		if not w.works.idle.get(0, false): add.call("Running your great works", -w.works.running(0))
		add.call("Paying back loans", -w.works.instalments(0))
	if w.get("blocs") != null: add.call("Your trade community", w.blocs.income(0))
	if w.get("accords") != null: add.call("The treaties you signed", w.accords.income(0))
	if w.get("espionage") != null and w.espionage.clock < w.espionage.scandal_until: add.call("The spy scandal", -w.espionage.SCANDAL)
	if w.get("towns") != null and w.towns.enabled() and w.towns.hall != null:
		var towns := 0.0
		for b in w.towns.halls(0):
			var r: Dictionary = w.towns.of(b)
			if w.towns.hall.has_decree(r, "market"): towns += w.towns.hall.MARKET_PAYS
			if w.towns.hall.has_decree(r, "rebuild"): towns -= w.towns.hall.REBUILD_COSTS
			if str(r.policy) == "local" and w.towns.occupied(b): towns -= w.towns.LOCAL_COSTS
		add.call("Your orders in the towns", towns)
	return out

static func net(w: Node) -> float:
	var sum: float = w.economy.rates.get("money", 0.0)
	for l in paid(w): sum += float(l[1])
	return sum

## What one step of a budget line costs a second.
static func step_cost(w: Node) -> float:
	var p: RefCounted = w.politics
	return p.LINE_COST * maxf(8.0, p._gross(0))

## What a budget line gives at this step, in words.
static func effect(line: String, step: int) -> String:
	if step == 0: return {"army": "Stronger or weaker units", "welfare": "Happier or unhappier people", "infrastructure": "Faster or slower building", "research": "More or fewer research points",
		"intelligence": "Better or worse spies", "aid": "More or less influence abroad"}[line]
	var up := step > 0
	match line:
		"army": return "Units hit %d%% %s and stand %d%% %s" % [absi(step) * 2, "harder" if up else "weaker", absi(step), "more" if up else "less"]
		"welfare": return "Happiness %+d" % (step * 2)
		"infrastructure": return "Building is %d%% %s" % [absi(step) * 6, "faster" if up else "slower"]
		"research": return "%d%% %s research points" % [absi(step) * 10, "more" if up else "fewer"]
		"intelligence": return "Your spies succeed %d%% %s often, and you catch foreign ones %s often" % [absi(step) * 3, "more" if up else "less", "more" if up else "less"]
	return "Influence abroad %s" % ("grows faster" if up else "grows more slowly")

## Spends less until nothing is lost any more, the least painful things first. Returns what it changed, as a sentence.
static func balance(w: Node) -> String:
	var did := PackedStringArray()
	var left := net(w)
	var income := maxf(0.0, float(w.economy.rates.get("money", 0.0)))
	if left < 0.0 and w.get("works") != null and w.works.rate > 0.0:
		left += float(w.works.month["in"])
		w.works.rate = 0.0
		w.works.month["in"] = 0.0
		did.append("nothing more is set aside for great works")
	var p = w.get("politics")
	if p != null and p.enabled:
		var price := step_cost(w)
		for line in ["aid", "intelligence", "infrastructure", "research", "army", "welfare"]:
			var was: int = p.state[0].budget[line]
			while left < 0.0 and int(p.state[0].budget[line]) > 0:
				p.set_budget(line, int(p.state[0].budget[line]) - 1)
				left += price
			if int(p.state[0].budget[line]) != was: did.append("%s back to %s" % [str(p.BUDGET[line][0]).to_lower(), STEPS[int(p.state[0].budget[line]) + 2].to_lower()])
	if left < 0.0 and w.get("regions") != null and w.regions.active() and w.regions.rate() > 0.0:
		var smaller: Array = w.regions.SHARES.filter(func(v): return v < w.regions.rate())
		smaller.reverse()
		for v in smaller:
			left += (w.regions.rate() - v) * income
			w.regions.income = v * income
			w.regions.share = v
			if left >= 0.0: break
		did.append("the regions get %d%%" % roundi(w.regions.share * 100.0))
	if left < 0.0 and w.economy.tax_policy != "Levy" and (p == null or not p.delegated("treasury")):
		w.economy.tax_policy = "Levy"
		did.append("taxes are high")
	if did.is_empty(): return "There is nothing left to cut here. Sell goods, build markets, or keep fewer troops in the field."
	return "Done: %s." % ", ".join(did)

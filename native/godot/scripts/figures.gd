extends RefCounted
## What a figure is made of (CLARITY-2026-12-28.md). explain(key) answers "why?": what raises it, what lowers it, what the
## player can do about it. The parts come from the same sums the game runs on (economy.ledger, research.sources); whatever no
## part accounts for is shown as "Everything else", so the parts always add up to the figure.

const Progression := preload("res://scripts/progression.gd")
const Variants := preload("res://scripts/national_variants.gd")
const FIRST := {"money": "What you spend on everything.", "food": "Your people and soldiers eat it. At zero, people leave.",
	"iron": "For military buildings, vehicles and railways.", "oil": "For aircraft, warships and some buildings.",
	"silicon": "For high technology and missiles.", "uranium": "For reactors and the nuclear programme.",
	"gas": "Heats the homes in winter. Without it people fall ill and factories slow down."}

var hud: Node
var w: Node

func _init(hud_node: Node) -> void:
	hud = hud_node
	w = hud.world

## {title, value, about, unit, parts: [[words, amount, text]], total, aside: [[words, text]], do: [[words, action, tip, reason]]}
func explain(key: String) -> Dictionary:
	if hud.STRIP_STORES.has(key): return _store(key)
	return call("_" + key) if has_method("_" + key) else {}

func _card(title: String, value: String, about: String) -> Dictionary:
	return {"title": title, "value": value, "about": about, "parts": [], "aside": [], "do": [], "sum": ""}

static func _signed(v: float, digits := 1, unit := "") -> String:
	return ("%+." + str(digits) + "f%s") % [v, unit]

func _part(card: Dictionary, words: String, amount: float, text: String) -> void:
	card.parts.append([words, amount, text])

## A building the player can start from here, if the nation has it at all.
func _build(card: Dictionary, key: String, words: String) -> void:
	if not w.building_defs.has(key) or not Variants.builds(w, 0, key): return
	card.do.append([words, func(): w.begin_placement(key), str(w.building_defs[key].desc), Progression.building_blocked(w, 0, key)])

func _open(card: Dictionary, words: String, action: Callable, tip := "") -> void:
	card.do.append([words, action, tip, ""])

func _count(key: String) -> int:
	return w.economy.standing(key)

# ---------------------------------------------------------------- stores

func _store(key: String) -> Dictionary:
	var e: Node = w.economy
	var rate: float = e.rates.get(key, 0.0)
	var cap: float = float(e.caps.get(key, INF)) if key != "money" else INF
	var have: float = e.res.get(key, 0.0)
	var c := _card(hud.STRIP_STORES[key], "%s%s" % ["$" if key == "money" else "", hud.compact_number(have)], FIRST[key])
	var sum := 0.0
	for part in e.ledger.get(key, []):
		_part(c, part[0], part[1], _signed(part[1], 2))
		sum += float(part[1])
	if absf(rate - sum) > 0.02: _part(c, "Everything else", rate - sum, _signed(rate - sum, 2))
	c.sum = "%s a second" % _signed(rate, 2)
	if rate < -0.02 and have > 0.0: c.aside.append(["It lasts", _time(have / -rate)])
	elif rate > 0.02 and cap < INF and have < cap: c.aside.append(["The store is full in", _time((cap - have) / rate)])
	if cap < INF: c.aside.append(["Room in the store", "%s of %s" % [hud.compact_number(have), hud.compact_number(cap)]])
	match key:
		"money":
			var regions: float = w.regions.rate() if w.get("regions") != null else 0.0
			if regions > 0.0 and rate > 0.0: c.aside.append(["Of it, for your regions", "%d%%" % roundi(regions * 100.0)])
			var works: float = w.works.rate if w.get("works") != null else 0.0
			if works > 0.0 and rate > 0.0: c.aside.append(["Of it, for national projects", "%d%%" % roundi(works * 100.0)])
			_build(c, "market", "Build a Market")
			_build(c, "cottage", "Build homes for more taxpayers")
			_open(c, "Set the taxes", func(): _cabinet(), "The Cabinet: relief, standard or a levy")
			_open(c, "Sell goods", func(): hud.toggle_panel("market", true), "The world market")
		"food":
			_build(c, "farm", "Build a Farm")
			_build(c, "fishingWharf", "Build a Fishing Wharf")
			_open(c, "Buy food", func(): hud.toggle_panel("market", true), "The world market")
		"iron":
			_build(c, "extractor", "Dig on an iron deposit")
			_build(c, "mountainMine", "Build a Mountain Mine")
			_open(c, "Buy iron", func(): hud.toggle_panel("market", true), "The world market")
		_:
			_build(c, "extractor", "Build on a deposit")
			if key in ["oil", "gas"]: _build(c, "offshoreRig", "Build an Offshore Rig")
			_open(c, "Buy it on the market", func(): hud.toggle_panel("market", true), "The world market")
	if cap < INF and have >= cap * 0.9: _build(c, "foodDepot" if key == "food" else "warehouse", "Build more storage")
	return c

static func _time(seconds: float) -> String:
	if seconds > 5400.0: return "a long time"
	return "%d:%02d" % [int(seconds) / 60, int(seconds) % 60]

func _cabinet() -> void:
	if hud._cabinet == null or not hud._cabinet.visible: hud.toggle_cabinet()

# ---------------------------------------------------------------- the nation

func _army() -> Dictionary:
	var e: Node = w.economy
	var c := _card("Army", "%d of %d" % [e.pop_used, e.pop_cap], "Every unit needs housing. With none left, nothing more can be trained.")
	var room := {}
	for b in w.buildings:
		if b.owner != 0 or not b.built or b.dead or not b.get("supplied", true) or b.has("holder"): continue
		var beds := float(b.def.provides.get("pop", 0.0))
		if beds > 0.0: room[b.def.name] = float(room.get(b.def.name, 0.0)) + beds
	for k in room: _part(c, "Housing: " + k, room[k], "%+d" % int(room[k]))
	if e.garrison > 0: _part(c, "Housing: the garrison you began with", e.garrison, "%+d" % e.garrison)
	var used := {}
	for u in w.units:
		if u.owner == 0 and not u.dead and not u.has("convoy"):
			var name: String = w.unit_defs.get(u.key, {}).get("name", u.key)
			used[name] = int(used.get(name, 0)) + int(w.unit_defs.get(u.key, {}).get("pop", 1))
	var kinds := used.keys()
	kinds.sort_custom(func(a, b): return used[a] > used[b])
	for k in kinds: _part(c, k, -used[k], "-%d" % used[k])
	c.sum = "room for %d more" % maxi(0, e.pop_cap - e.pop_used)
	_build(c, "housing", "Build a Housing Block")
	_build(c, "barracks", "Build a Barracks")
	return c

func _citizens() -> Dictionary:
	var e: Node = w.economy
	var c := _card("People", "%d of %d" % [int(e.civilians), int(e.civ_cap)], "They pay the taxes. Their number grows while they are content, healthy, fed and have homes to move into.")
	var full: bool = e.civilians >= e.civ_cap - 0.5
	var sum := 0.0
	for part in e.ledger.get("citizens", []):
		_part(c, part[0], part[1], _signed(part[1] * 60.0, 1))
		sum += float(part[1])
	c.sum = "no free homes, so no growth" if full and sum > 0.0 else "%s a minute" % _signed(sum * 60.0)
	c.aside.append(["Happiness", "%d%%" % roundi(e.happiness)])
	c.aside.append(["Health", "%d%%" % roundi(e.health)])
	c.aside.append(["Free homes", str(maxi(0, int(e.civ_cap - e.civilians)))])
	_build(c, "cottage", "Build homes")
	_build(c, "hospital", "Build a Hospital")
	_open(c, "Why this happiness?", func(): hud.why("happiness"))
	return c

func _happiness() -> Dictionary:
	var e: Node = w.economy
	var c := _card("Happiness", "%d%%" % roundi(e.happiness), "How content people are with daily life: taxes, parks, food, warmth. Above 45 their number grows, below it people leave. What voters and generals think of the government is another figure, Political support.")
	_part(c, "Ordinary life", 60.0, "60")
	var tax := float(e.TAX_POLICIES[e.tax_policy].approval)
	if tax != 0.0: _part(c, "Low taxes" if tax > 0.0 else "High taxes", tax, _signed(tax, 0))
	var by := {}
	for b in w.buildings:
		if b.owner != 0 or not b.built or b.dead or not b.get("supplied", true) or b.has("holder"): continue
		var give := float(b.def.provides.get("happiness", 0.0))
		if give != 0.0: by[b.def.name] = float(by.get(b.def.name, 0.0)) + give
	for k in by: _part(c, k, by[k], _signed(by[k], 0))
	if w.research != null:
		for s in w.research.sources("happiness"): _part(c, s[0], s[1], _signed(s[1]))
	for lack in e.shortages:
		if lack != "winter heating": _part(c, "No %s in the shops" % lack, -e.SHORTAGE_UNREST, _signed(-e.SHORTAGE_UNREST, 0))
	if e.cold: _part(c, "Cold homes", -e.SHORTAGE_UNREST - e.COLD_UNREST, _signed(-e.SHORTAGE_UNREST - e.COLD_UNREST, 0))
	c.sum = "%d%% of 100" % roundi(e.happiness)
	_build(c, "park", "Build a Park")
	_build(c, "stadium", "Build a Stadium")
	_open(c, "Lower the taxes", func(): _cabinet(), "The Cabinet: relief costs a fifth of the taxes and adds 8")
	return c

func _research() -> Dictionary:
	var r: Node = w.research
	var e: Node = w.economy
	var c := _card("Research", hud.compact_number(r.points), "Points that turn into discoveries. They wait until you pick one.")
	var base: float = r.BASE_RATE
	_part(c, "Your country's scholars", base, _signed(base, 2))
	var by := {}
	for b in w.buildings:
		if b.owner != 0 or not b.built or b.dead or not b.get("supplied", true) or b.has("holder"): continue
		var give := float(b.def.provides.get("researchRate", 0.0))
		if give != 0.0: by[b.def.name] = float(by.get(b.def.name, 0.0)) + give
	for k in by:
		_part(c, k, by[k], _signed(by[k], 2))
		base += by[k]
	for s in r.sources("researchPct"): _part(c, s[0], s[1] * base, _signed(s[1] * base, 2))
	var shared: float = e.civil.partnerships(0, "University")
	if shared > 0.0: _part(c, "Universities abroad", shared, _signed(shared, 2))
	var sum := 0.0
	for p in c.parts: sum += float(p[1])
	if absf(r.rate - sum) > 0.02: _part(c, "Everything else", r.rate - sum, _signed(r.rate - sum, 2))
	c.sum = "%s a second" % _signed(r.rate, 2)
	c.aside.append(["Being studied", _studied()])
	_open(c, "Pick a discovery", func(): open_research())
	_build(c, "school", "Build a School")
	_build(c, "university", "Build a University")
	return c

func _studied() -> String:
	var q: Array = w.research.queue
	if q.is_empty(): return "nothing"
	var key := str(q[0])
	return str(w.research.def_of(key).get("name", key)) if not key.begins_with("track:") else key.trim_prefix("track:").capitalize()

func open_research() -> void:
	if hud._rs == null or not hud._rs.visible: hud.toggle_research()

func _support() -> Dictionary:
	var s = w.support
	if s == null: return {}
	var wars: Array = w.diplomacy.enemies_of(0)
	var c := _card("War support", "%d%%" % roundi(s.value(0)), "How far your people back the war. %s" % s.describe(s.tier(0)))
	var sum := 0.0
	for enemy in wars:
		var a: float = -s.FATIGUE * s.sensitivity(0) * 60.0 * (0.5 if s.defending.has(s._key(0, enemy)) else 1.0)
		_part(c, "War with %s%s" % [w.diplomacy.name_of(enemy), ", who attacked you" if s.defending.has(s._key(0, enemy)) else ""], a, _signed(a))
		sum += a
	for lack in w.economy.shortages:
		var a: float = -0.6 * s.sensitivity(0)
		_part(c, "No " + str(lack), a, _signed(a))
		sum += a
	if wars.is_empty() and absf(s.value(0) - s.baseline(0)) > 0.5:
		var a: float = s.RECOVERY * 60.0 * signf(s.baseline(0) - s.value(0))
		_part(c, "Peace brings it back to %d%%" % roundi(s.baseline(0)), a, _signed(a))
		sum += a
	c.sum = "%s a minute" % _signed(sum) if absf(sum) > 0.01 else "steady"
	c.aside.append(["Every unit you lose", "lowers it"])
	c.aside.append(["Enemy losses, towns you take", "raise it"])
	if not wars.is_empty(): _open(c, "Look for peace", func(): hud.toggle_panel("diplomacy", true))
	return c

func _defcon() -> Dictionary:
	var d = w.defcon
	var level: int = d.level()
	var c := _card("Nuclear alert", d.word(level), "How close the world is to nuclear war, from calm (5) to nuclear war (1). Now DEFCON %d. %s" % [level, d.DESC[level]])
	if d.cause() != "": c.aside.append(["Why", d.cause()])
	c.aside.append(["Your own forces", "%s (DEFCON %d)" % [d.WORDS[int(d.posture[0])], int(d.posture[0])]])
	c.aside.append(["Your nuclear weapons", "yes" if d.nuclear(0) else "none"])
	_open(c, "Your nuclear forces", func():
		hud._panels_ready().defence_tab = "nuclear"
		hud.toggle_panel("defence", true))
	return c

func _land() -> Dictionary:
	var y: Dictionary = w.territory.yields(0)
	var c := _card("Land", "%d hexes" % int(y.cells), "Land pays money and food, and gives you room to build. A town claims the land round it.")
	for kind in [["sovereign", "Your homeland"], ["integrated", "Joined to it"], ["occupied", "Taken in war"], ["contested", "Fought over"]]:
		if int(y[kind[0]]) > 0: _part(c, kind[1], 1.0 if kind[0] != "contested" else -1.0, str(int(y[kind[0]])))
	c.sum = "%s money and %s food a second" % [_signed(y.money, 1), _signed(y.food, 1)]
	_build(c, "villageCenter", "Found a Village")
	_open(c, "Show the borders", func(): hud.toggle_panel("territory", true))
	return c

func _missiles() -> Dictionary:
	var m = w.missiles
	var c := _card("Missiles", "%d of %d" % [m.stored("conventional", true), m.capacity()], "Missiles in store, and the room there is for them.")
	for kind in [["nuclear", "Nuclear weapons"], ["special", "Special weapons"]]:
		if m.stored(kind[0]) > 0: c.aside.append([kind[1], str(m.stored(kind[0]))])
	_open(c, "Choose a missile and a target", func(): hud.toggle_panel("ordnance", true))
	_build(c, "missileSilo", "Build a Missile Silo")
	_build(c, "ammoDepot", "Build an Ammo Depot")
	return c

# ---------------------------------------------------------------- politics

func _government(page: String) -> void:
	w.world_view.go_to(2)
	hud.zoom_ui.state.page = page

func _approval() -> Dictionary:
	var p = w.politics
	if not p.enabled: return {}
	var c := _card("Political support", "%d%%" % roundi(p.approval(0)), "What the groups that hold up your government think of it: the army, workers, industry and others, each by its weight. It feeds your political power, and it decides elections.")
	var ws: Dictionary = p.weights(0)
	var all := 0.0
	for b in ws: all += float(ws[b])
	_part(c, "Nobody for, nobody against", 50.0, "50")
	for b in ws:
		var a: float = float(ws[b]) / maxf(all, 1.0) * (float(p.state[0].mood[b]) - 50.0)
		_part(c, "%s (content %d%%)" % [p.BLOCS[b][0], roundi(p.state[0].mood[b])], a, _signed(a))
	c.sum = "%d%% of 100" % roundi(p.approval(0))
	_open(c, "See what each group wants", func(): _government("power"))
	_open(c, "Change the laws", func(): _government("laws"))
	return c

func _capital() -> Dictionary:
	var p = w.politics
	if not p.enabled: return {}
	var gain: float = 0.05 * p.approval(0) / 50.0 * 60.0
	var c := _card("Political power", "%d of 100" % roundi(p.state[0].capital), "You spend it on laws, ministers and favours. It comes with political support.")
	_part(c, "Political support of %d%%" % roundi(p.approval(0)), gain, _signed(gain))
	c.sum = "about %s a minute" % _signed(gain)
	_open(c, "Spend it on laws", func(): _government("laws"))
	_open(c, "Why this support?", func(): hud.why("approval"))
	return c

func _influence() -> Dictionary:
	var s = w.standoffs
	var d: Node = w.diplomacy
	var c := _card("Influence", "%d of 100" % roundi(s.influence[0]), "Your weight abroad. Crises, guarantees and sanctions are paid with it.")
	var trust: float = 0.5 + s.credibility_of(0) / 100.0
	var add := func(words: String, a: float) -> void:
		if absf(a) > 0.0001: _part(c, words, a * trust * 60.0, _signed(a * trust * 60.0, 2))
	add.call("Your place among nations", 0.05)
	for i in range(1, d.n):
		if d.defeated(i): continue
		if d.allied(0, i): add.call("Alliance with " + d.name_of(i), 0.025)
		elif d.pact[0][i]: add.call("Pact with " + d.name_of(i), 0.015)
	add.call("Embassies", 0.02 * mini(w.economy.owned("embassy"), 3))
	if w.politics.enabled:
		add.call("Money for aid abroad", 0.02 * int(w.politics.state[0].budget.aid))
		add.call("Your foreign minister", 0.008 * (float(w.politics.state[0].ministers.foreign.skill) - 3.0))
	c.sum = "%s a minute" % _signed(s.influence_rate(0) * 60.0, 2)
	c.aside.append(["Your word is believed", "%d%%" % roundi(s.credibility_of(0))])
	_build(c, "embassy", "Build an Embassy")
	_open(c, "Make friends", func(): hud.toggle_panel("diplomacy", true))
	return c

func _credibility() -> Dictionary:
	var c := _card("Your word", "%d%%" % roundi(w.standoffs.credibility_of(0)), "How far other nations believe what you say. It decides whether they give way in a crisis, and how fast influence comes.")
	c.aside.append(["A promise kept, a red line held", "raise it"])
	c.aside.append(["A threat you do not carry out", "lowers it"])
	c.aside.append(["A pact you break", "lowers it"])
	return c

func _election() -> Dictionary:
	var p = w.politics
	if not p.enabled: return {}
	var share: float = p.vote_share(0)
	var c := _card("Election", "%d%% would vote for you" % roundi(share), "Below 50% you lose the majority and part of your cabinet.")
	var mood: float = p.approval(0) * 0.65
	var war: float = (w.support.value(0) if w.support != null else 60.0) * 0.3
	_part(c, "Political support", mood, _signed(mood))
	_part(c, "War support", war, _signed(war))
	_part(c, "You are in office", 3.0, "+3.0")
	c.sum = "%d%% of the votes" % roundi(share)
	c.aside.append(["The vote is in", _time(maxf(0.0, float(p.state[0].next_vote) - w.game_time))])
	_open(c, "Win over a group", func(): _government("power"))
	return c

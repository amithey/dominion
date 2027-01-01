extends RefCounted
## The Budget window (hud.gd, key N): the nation's money (budget_panel.gd), its regions, the great works, towns to rebuild, help to other nations.
## Widgets come from hud.gd, as in side_panels.gd; the rules are in great_works.gd, recovery.gd and foreign_aid.gd.

const Works := preload("res://scripts/great_works.gd")

var hud: Node
var w: Node
var UI: GDScript
var panels: RefCounted
var tab := "budget"
var budget: RefCounted

func _init(owner: Node, side: RefCounted) -> void:
	hud = owner
	w = owner.world
	UI = owner.UI
	panels = side
	budget = preload("res://scripts/budget_panel.gd").new(self)

func draw() -> void:
	panels._tabs(hud.openings.tabs([["Budget", "budget"], ["Regions", "regions"], ["Companies", "companies"], ["Great works", "works"], ["Rebuilding", "rebuild"], ["Aid abroad", "aid"]], {"works": "great"}, tab), tab, func(v): tab = v)
	panels._opens_later({"works": "great"})
	if tab == "budget":
		budget.draw()
		return
	if tab == "companies":
		_companies()
		return
	if w.works == null or not w.works.enabled():
		_line(hud._side_rows, "In this kind of match there is no time for any of it.", UI.MUTED)
		return
	match tab:
		"regions": _regions()
		"rebuild": _rebuilding()
		"aid": _aid()
		_: _great_works()

func _line(parent: Control, text: String, colour: Color, size := 13) -> Label:
	var l: Label = hud._text(text, size, colour)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(l)
	return l

static func _money(amount: float) -> String:
	var digits := str(int(roundf(amount)))
	var out := ""
	while digits.length() > 3:
		out = "," + digits.right(3) + out
		digits = digits.left(-3)
	return "$" + digits + out

func _title(parent: Control, text: String, colour: Color) -> Label:
	var name: Label = hud._text(text, 17, colour, true)
	name.add_theme_font_size_override("font_size", 17)
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(name)
	return name

## The picture of a building beside its words. Returns the column for the words.
func _with_picture(card: Control, key: String, size := 92.0) -> VBoxContainer:
	var row: HBoxContainer = hud._row(card, 12)
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", UI.box(Color("171c1b"), Color("4b5755"), 1, 3, 2.0))
	frame.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var pic := TextureRect.new()
	pic.custom_minimum_size = Vector2(size, size)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud._set_portrait(pic, key)
	frame.add_child(pic)
	row.add_child(frame)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(col)
	return col

# ---------------------------------------------------------------- the regions and their budget

func _regions() -> void:
	var g: RefCounted = w.regions
	if not g.active():
		_line(hud._side_rows, "One town is governed from its own town hall. Found a village or a city, and your country has regions, with mayors who build and a budget day each season.", UI.MUTED)
		return
	var all: Array = g.list()
	var card: VBoxContainer = hud._card(UI.ministry("works"))
	_title(card, "Money for your regions", UI.CREAM)
	var row: HBoxContainer = hud._row(card, 8)
	_line(row, "How much of the income they get", UI.TEXT)
	hud._segments(row, g.SHARES.map(func(v): return ["None" if v == 0.0 else "%d%%" % roundi(v * 100.0), v]), g.rate(), func(v): g.share = v)
	_line(card, "$%.1f a second. The mayors choose what to build with it, and where. Once a year, on budget day, they tell you what they need: next in %d:%02d." % [g.income, int(g.left()) / 60, int(g.left()) % 60], UI.MUTED)
	if not g.last.is_empty():
		var change: int = int(g.last.people) - int(g.last.was)
		_line(card, "Last season: %s%d people, %d building%s for %s." % ["+" if change >= 0 else "", change, g.last.built, "" if int(g.last.built) == 1 else "s", _money(g.last.spent)], UI.MUTED)
	for r in all: _region_card(r)

func _region_card(r: Dictionary) -> void:
	var g: RefCounted = w.regions
	var p: Dictionary = g.plan(r.key)
	var card: VBoxContainer = hud._card(UI.GOLD if r.centre.key == "hq" else Color(0, 0, 0, 0))
	var head: HBoxContainer = hud._row(card, 6)
	_title(head, r.name, UI.CREAM)
	if r.centre.key == "hq": hud._pill(head, "CAPITAL", UI.GOLD)
	if w.towns.occupied(r.centre): hud._pill(head, "OCCUPIED", UI.BAD)
	hud._button(head, "Show", func(): w.cam_focus = r.centre.root.position)
	hud._meter(card, r.people, maxf(r.room, 1.0), UI.ministry("works"), "%d people, homes for %d" % [int(r.people), int(r.room)])
	var towns := PackedStringArray()
	for h in r.towns:
		var t: Dictionary = w.towns.of(h)
		var change := roundi(float(t.get("people", 0.0)) - float(t.get("people_was", t.get("people", 0.0))))
		towns.append("%s %d%s" % [t.name, int(t.get("people", 0.0)), "" if change == 0 else " (%+d)" % change])
	_line(card, ", ".join(towns), UI.MUTED)
	var money: HBoxContainer = hud._row(card, 8)
	_line(money, "This region gets", UI.TEXT)
	hud._segments(money, g.WEIGHTS.keys().map(func(k): return [k, g.WEIGHTS[k]]), float(p.weight), func(v): p.weight = v)
	var aims: HBoxContainer = hud._row(card, 8)
	hud._segments(aims, g.AIMS.keys().map(func(k): return [g.AIMS[k][0], k]), p.aim, func(v): p.aim = v)
	_line(card, g.AIMS[p.aim][1] + ".", UI.MUTED)
	var next: Array = g.choice(r)
	var words := "In hand %s" % _money(p.fund)
	if not next.is_empty() and next[0] != "": words += ", saving for %s (%s) in %s" % [str(w.building_defs[next[0]].name).to_lower(), _money(g.price(next[0])), w.towns.name_of(next[1])]
	_line(card, words + ".", UI.TEXT)
	if p.ask != "":
		var got: bool = p.built.any(func(k): return g.serves(k) == p.ask)
		_line(card, "This season it asks for %s%s." % [g.ASKS[p.ask], ", and has them" if got else ""], UI.GOOD if got else UI.GOLD)

# ---------------------------------------------------------------- the national companies

func _companies() -> void:
	var c: RefCounted = w.companies
	_line(hud._side_rows, "Put spare money to work. A company earns as long as its plants, your own buildings, stand and run: one for every level. Trade pacts raise what it sells abroad, wars lower it, and an enemy can bomb it.", UI.MUTED)
	if c.income(0) > 0.0: _line(hud._side_rows, "Together they bring $%.1f a second. Exports: %d%%." % [c.income(0), roundi(c.exports(0) * 100.0)], UI.GOOD, 15)
	for branch in c.BRANCHES:
		var row_of: Array = c.BRANCHES[branch]
		var at: int = c.level(0, branch)
		var own: Dictionary = c.of(0).get(branch, {})
		var card: VBoxContainer = hud._card(UI.ministry("works") if at > 0 else Color(0, 0, 0, 0))
		var head: HBoxContainer = hud._row(card, 6)
		_title(head, row_of[0], UI.CREAM if at > 0 else UI.MUTED)
		if at > 0: hud._pill(head, "LEVEL %d" % at, UI.GOLD)
		_line(card, "%s for each level." % row_of[3] if branch != "shipping" else row_of[3] + ".", UI.TEXT)
		var names := PackedStringArray()
		for key in row_of[1]:
			if w.building_defs.has(key) and preload("res://scripts/national_variants.gd").builds(w, 0, key): names.append(str(w.building_defs[key].name))
		var have: int = c.plants(0, branch).size()
		_line(card, "Plants: %s. You have %d." % [", ".join(names), have], UI.MUTED)
		if at > 0:
			var share: float = c.output(0, branch)
			hud._meter(card, share, 1.0, UI.GOOD if share > 0.95 else (UI.GOLD if share > 0.5 else UI.BAD), "At work %d%%  ·  $%.1f a second  ·  %s earned of %s put in" % [roundi(share * 100.0), c.earns(0, branch), _money(own.earned), _money(own.put)])
		if own.has("growing"):
			hud._meter(card, c.GROWTH - float(own.growing), c.GROWTH, UI.ministry("works"), "Expanding to level %d: %d seconds" % [at + 1, int(own.growing)])
			continue
		var why: String = c.problem(0, branch)
		var row: HBoxContainer = hud._row(card, 8)
		if at < c.MOST: _line(row, "%s %s, %d plant%s needed" % ["Found it for" if at == 0 else "Expand it for", _money(c.price(0, branch)), at + 1, "" if at == 0 else "s"], UI.TEXT)
		hud._button(row, why if why != "" else ("Found" if at == 0 else "Invest"), func():
			var no: String = c.invest(branch)
			if no != "": hud.notice(no), why == "" and float(w.economy.res.money) >= c.price(0, branch), "good" if why == "" else "")
	for id in range(1, w.diplomacy.n):
		if w.diplomacy.defeated(id) or c.of(id).is_empty() or (w.espionage != null and float(w.espionage.intel.get(id, 0.0)) < 10.0): continue
		var theirs := PackedStringArray()
		for branch in c.of(id): theirs.append("%s %d" % [str(c.BRANCHES[branch][0]).trim_prefix("National ").to_lower(), c.level(id, branch)])
		_line(hud._side_rows, "%s has companies too, by level: %s." % [w.diplomacy.name_of(id), ", ".join(theirs)], UI.MUTED)

# ---------------------------------------------------------------- the great works

func _great_works() -> void:
	var works: RefCounted = w.works
	_budget_card()
	_line(hud._side_rows, "What your country really plans. One of each, %d under way at most. Contractors build them, and each stage is paid as it starts. Most cost more than was promised. One that stands can be extended twice." % Works.MOST, UI.MUTED)
	var keys: Array = works.list(0)
	for b in works.standing(0): if not b.key in keys: keys.append(b.key)   # (taken in a war)
	var order := keys.duplicate()
	var rank := func(k: String) -> int:
		var b = works.site(0, k)
		if b != null: return 0 if not b.built else 2
		return 1 if works.blocked(0, k) == "" else 3
	keys.sort_custom(func(a, b): return rank.call(a) < rank.call(b) if rank.call(a) != rank.call(b) else order.find(a) < order.find(b))
	for key in keys: _work_card(key)
	_fair_card()

## The nation's money for all this: what comes in, what is set aside, what is owed.
func _budget_card() -> void:
	var works: RefCounted = w.works
	var card: VBoxContainer = hud._card(UI.ministry("works"))
	var head: HBoxContainer = hud._row(card, 6)
	_title(head, "Money for great works", UI.CREAM)
	if works.idle.get(0, false): hud._pill(head, "WORKS STAND IDLE", UI.BAD)
	var row: HBoxContainer = hud._row(card, 8)
	_line(row, "How much of the income to save for them", UI.TEXT)
	hud._segments(row, Works.RATES.map(func(v): return ["None" if v == 0.0 else "%d%%" % roundi(v * 100.0), v]), works.rate, func(v): works.rate = v)
	var saved: float = float(works.fund.get(0, 0.0))
	var fund: HBoxContainer = hud._row(card, 8)
	_line(fund, "Saved so far: %s%s. It is used before the treasury." % [_money(saved), "" if works.month["in"] <= 0.0 else ", and $%.1f a second more" % works.month["in"]], UI.TEXT)
	if saved >= 1.0: hud._button(fund, "Take it back", works.withdraw)
	var words := PackedStringArray()
	if works.running(0) > 0.0: words.append("Keeping them running costs $%.1f a second" % works.running(0))
	var owed: float = works.owed(0)
	if owed > 0.0: words.append("You owe %s on loans%s" % [_money(owed), "" if works.instalments(0) <= 0.0 else " and pay back $%.1f a second" % works.instalments(0)])
	_line(card, "%s." % ". ".join(words) if not words.is_empty() else "You owe nothing, and have none to keep running yet.", UI.MUTED)

## Who lends for a work, and what it will cost.
func _loan_line(card: Control, key: String) -> void:
	var works: RefCounted = w.works
	var p: Dictionary = works.plan(0, key)
	var l: Dictionary = works.loan(0, key)
	if not l.is_empty():
		_line(card, "Owed to %s: %s%s" % [Works.Projects.lender_words(str(l.lender)), _money(l.left), ", $%.1f a second." % float(l.pay) if float(l.pay) > 0.0 else ". It is paid back once the work stands."], UI.MUTED)
	var b = works.site(0, key)
	if not p.has("lender") or (b != null and b.built): return
	var row: HBoxContainer = hud._row(card, 8)
	var on: bool = works.borrow.get(key, true)
	var part: float = works.lent(0, key)
	var who: String = Works.Projects.lender_words(str(p.lender))
	if on and part <= 0.0:
		_line(row, "%s would lend %d%%, but not to you as things stand between you." % [who.left(1).to_upper() + who.substr(1), roundi(float(p.lent) * 100.0)], UI.BAD)
		return
	_line(row, "%s lend%s %d%%. With interest you pay back %d%% of that, over ten minutes from the opening." % [who.left(1).to_upper() + who.substr(1), "" if who.ends_with("s") else "s", roundi(float(p.lent) * 100.0), roundi((1.0 + float(p.interest)) * 100.0)] if on else "You pay for all of it yourself. %s would lend %d%%." % [who.left(1).to_upper() + who.substr(1), roundi(float(p.lent) * 100.0)], UI.TEXT)
	hud._segments(row, [["Borrow", true], ["Pay it all", false]], on, func(v): works.borrow[key] = v)

func _work_card(key: String) -> void:
	var works: RefCounted = w.works
	var b = works.site(0, key)
	var r: Dictionary = works.book(0, key)
	var why: String = works.blocked(0, key)
	var accent: Color = UI.ministry("works")
	var card: VBoxContainer = hud._card(UI.GOOD if b != null and b.built else (accent if b != null else Color(0, 0, 0, 0)))
	var col := _with_picture(card, key)
	var head: HBoxContainer = hud._row(col, 6)
	_title(head, works.name_for(0, key), UI.CREAM if b != null or why == "" else UI.MUTED)
	if b != null and b.built: hud._pill(head, "STANDS", UI.GOOD)
	elif b != null: hud._pill(head, "STOPPED" if r.get("hold", false) else ("NO MONEY" if r.get("waiting", false) else "UNDER WAY"), UI.BAD if r.get("waiting", false) else accent)
	elif r.get("ruined", false): hud._pill(head, "DESTROYED", UI.BAD)
	var real: Dictionary = works.plan(0, key)
	if real.has("words"): _line(col, real.words, UI.MUTED)
	_line(col, Works.describe(works.gives(0, key)), UI.TEXT)
	if b != null and not b.built:
		var i: int = mini(int(r.stage), Works.STAGES.size() - 1)
		hud._meter(card, float(b.progress), 1.0, accent, "Stage %d of %d: %s  ·  %d%%" % [i + 1, Works.STAGES.size(), Works.STAGES[i].to_lower(), int(b.progress * 100.0)])
		var words := "Paid so far %s. Still to pay %s" % [_money(r.paid), _money(works.left(0, key))]
		if r.told: words += "." if float(r.share) < 1.0 or float(r.over) <= 0.0 else ", with the %d%% it runs over." % roundi(float(r.over) * 100.0)
		else: words += ", if the promise holds: works like this run over by %d%% on average." % roundi(works.over(0, key) * 100.0)
		_line(card, words, UI.MUTED)
		if float(r.share) < 1.0: _line(card, "Cut back: it will give %d%% of what is written above." % roundi(float(r.share) * 100.0), UI.MUTED)
		var row: HBoxContainer = hud._row(card, 6)
		hud._button(row, "Go on" if r.hold else "Stop work", works.hold.bind(key), true, "good" if r.hold else "")
		if works.may_cut(0, key): hud._button(row, "Cut it back", works.cut_back.bind(0, key)).tooltip_text = "No overrun to pay, and %d%% of what it promised." % roundi(Works.CUT * 100.0)
		hud._button(row, "Show", func(): w.cam_focus = b.root.position)
	elif b != null:
		var row: HBoxContainer = hud._row(card, 6)
		if int(r.get("extended", 0)) > 0: hud._pill(head, "EXTENDED" if int(r.extended) == 1 else "EXTENDED TWICE", accent)
		var words := "%s went into it." % _money(r.get("paid", 0.0)) + (" It was cut back, and gives %d%%." % roundi(float(r.share) * 100.0) if float(r.get("share", 1.0)) < 1.0 else "")
		_line(row, words, UI.MUTED)
		hud._button(row, "Show", func(): w.cam_focus = b.root.position)
		if r.has("extend"): hud._meter(card, float(r.extend), Works.EXTEND_TIME, accent, "%s: %d%%" % [Works.EXTENSIONS[key].name, int(100.0 * float(r.extend) / Works.EXTEND_TIME)])
		elif int(r.get("extended", 0)) < Works.EXTEND.size():
			var no: String = works.extend_blocked(0, key)
			var cost: float = works.extend_price(0, key)
			var bigger: HBoxContainer = hud._row(card, 8)
			_line(bigger, "%s: %s" % [Works.EXTENSIONS[key].name, Works.describe(works.gives(0, key, true))], UI.TEXT)
			hud._button(bigger, "Extend  " + _money(cost), works.extend.bind(0, key), no == "" and works.has(0) >= cost, "good").tooltip_text = no
	else:
		var full: float = works.cost(0, key) * (1.0 if not r.get("ruined", false) else float(Works.SHARES[0]) + (1.0 - float(Works.SHARES[0])) * Works.AGAIN)
		var first := float(w.building_defs[key].cost.money)
		var row: HBoxContainer = hud._row(card, 8)
		_line(row, "%s promised, %s of it now" % [_money(full), _money(first)], UI.TEXT if why == "" else UI.MUTED)
		if why == "": hud._button(row, "Choose the site", func():
			hud._show_side("")
			w.begin_placement(key), works.has(0) >= first, "good")
		else: _line(row, why, UI.MUTED).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_loan_line(card, key)
	var others := PackedStringArray()
	for id in range(1, w.diplomacy.n):
		if w.diplomacy.defeated(id): continue
		var theirs = works.site(id, key)
		if theirs != null: others.append("%s with %s%s" % [w.diplomacy.name_of(id).split(" · ")[0], works.name_for(id, key), "" if theirs.built else " (building)"])
	if not others.is_empty(): _line(card, "Abroad: " + ", ".join(others), UI.MUTED)

func _fair_card() -> void:
	var works: RefCounted = w.works
	var f: Dictionary = works.fair(0)
	var card: VBoxContainer = hud._card(UI.ministry("works") if float(f.left) > 0.0 else Color(0, 0, 0, 0))
	var head: HBoxContainer = hud._row(card, 6)
	_title(head, "Host the %s" % works.fair_name(0), UI.CREAM)
	if int(f.held) > 0: hud._pill(head, "HELD %d" % int(f.held), UI.GOOD)
	_line(card, "Two minutes to prepare. If there is peace when it opens, relations with every nation improve by 12 and stay warmer, you gain influence, and your people are proud. War calls it off, and the money is gone. Each one costs half as much again as the last.", UI.TEXT)
	if float(f.left) > 0.0:
		hud._meter(card, Works.FAIR_TIME - float(f.left), Works.FAIR_TIME, UI.ministry("works"), "Opens in %d seconds" % int(f.left))
		return
	var why: String = works.fair_blocked(0)
	var row: HBoxContainer = hud._row(card, 8)
	_line(row, _money(works.fair_price(0)), UI.TEXT)
	hud._button(row, "Host it" if why == "" else why, works.host.bind(0), why == "" and float(w.economy.res.money) >= works.fair_price(0), "good" if why == "" else "")

# ---------------------------------------------------------------- rebuilding

func _rebuilding() -> void:
	_line(hud._side_rows, "One payment for a town: contractors mend it, clear the ruins, put back every lost building on its own lot and repair the roads. It costs a quarter more than doing it by hand, and the people see it: their mood rises, and in an occupied town resistance falls.", UI.MUTED)
	var any := false
	for j in w.recovery.jobs:
		if int(j.payer) != 0 and int(j.owner) != 0: continue
		any = true
		var town = w.recovery._hall(j)
		if town == null: continue
		var card: VBoxContainer = hud._card(UI.ministry("works"))
		var row: HBoxContainer = hud._row(card, 8)
		_title(row, w.towns.name_of(town), UI.CREAM)
		hud._pill(row, "BEING REBUILT", UI.ministry("works"))
		hud._button(row, "Show", func(): w.cam_focus = town.root.position)
		hud._meter(card, float(j.put), maxf(float(j.all), 1.0), UI.ministry("works"), "%d of %d lost buildings put back%s" % [int(j.put), int(j.all), "" if int(j.payer) == 0 else "  ·  paid by " + w.diplomacy.name_of(int(j.payer))])
	for s in w.recovery.needs(0):
		any = true
		_town_card(s, 0)
	var friends := []
	for id in range(1, w.diplomacy.n):
		if w.diplomacy.defeated(id) or w.diplomacy.at_war(0, id): continue
		for s in w.recovery.needs(id): if not s.lots.is_empty(): friends.append([id, s])
	if not any: _line(hud._side_rows, "Your towns stand as they were built. There is nothing to rebuild.", UI.TEXT, 14)
	if friends.is_empty(): return
	hud._heading("In other countries")
	for f in friends.slice(0, 6): _town_card(f[1], f[0])

func _town_card(s: Dictionary, owner: int) -> void:
	var town: Dictionary = s.town
	var card: VBoxContainer = hud._card(hud._nation_colour(owner) if owner > 0 else (UI.BAD if not s.lots.is_empty() else UI.ministry("works")))
	var head: HBoxContainer = hud._row(card, 8)
	_title(head, w.towns.name_of(town) + ("" if owner == 0 else ", " + w.diplomacy.name_of(owner)), UI.CREAM)
	if w.towns.occupied(town): hud._pill(head, "OCCUPIED", UI.BAD)
	var parts := PackedStringArray()
	if not s.lots.is_empty():
		var kinds := {}
		for e in s.lots: kinds[e.key] = int(kinds.get(e.key, 0)) + 1
		var names := PackedStringArray()
		for k in kinds: names.append(str(w.building_defs[k].name) + ("" if kinds[k] == 1 else " x%d" % kinds[k]))
		parts.append("Lost: " + ", ".join(names.slice(0, 6)) + (" and more" if names.size() > 6 else ""))
	if not s.damaged.is_empty(): parts.append("%d damaged" % s.damaged.size())
	if not s.roads.is_empty(): parts.append("%d broken road%s" % [s.roads.size(), "" if s.roads.size() == 1 else "s"])
	_line(card, ".  ".join(parts) + ".", UI.TEXT)
	var why: String = w.recovery.blocked(town)
	var row: HBoxContainer = hud._row(card, 8)
	_line(row, _money(s.cost) + ("" if why == "" else "  ·  " + why), UI.TEXT if why == "" else UI.MUTED)
	hud._button(row, "Show", func(): w.cam_focus = town.root.position)
	hud._button(row, "Rebuild" if owner == 0 else "Pay for it", w.recovery.start.bind(town, 0), why == "" and float(w.economy.res.money) >= float(s.cost), "good")

# ---------------------------------------------------------------- aid

func _aid() -> void:
	_line(hud._side_rows, "Money makes friends, and friends win wars and coalitions. Standing aid goes on until you stop it. Weapons go straight into their army, and their enemies will hold it against you.", UI.MUTED)
	var ids: Array = range(1, w.diplomacy.n).filter(func(i): return not w.diplomacy.defeated(i))
	ids.sort_custom(func(a, b): return w.diplomacy.rel(0, a) > w.diplomacy.rel(0, b))
	for id in ids: _aid_card(id)

func _aid_card(id: int) -> void:
	var aid: RefCounted = w.aid
	var d: Node = w.diplomacy
	var card: VBoxContainer = hud._card(hud._nation_colour(id))
	var head: HBoxContainer = hud._row(card, 6)
	_title(head, d.name_of(id), hud._nation_colour(id).lightened(0.4))
	if d.at_war(0, id):
		hud._pill(head, "AT WAR", UI.BAD)
		_line(card, "You are at war with them.", UI.MUTED)
		return
	if d.allied(0, id): hud._pill(head, "ALLY", UI.GOOD)
	if not d.enemies_of(id).is_empty(): hud._pill(head, "FIGHTS A WAR", UI.BAD)
	_line(card, "Relations %+d. Armies: %d units. %s" % [int(d.rel(0, id)), d.army_strength(id), "Their economy has grown %d%% by aid and by years of peace." % roundi(w.disputes.income_bonus(id) * 100.0) if w.disputes.income_bonus(id) >= 0.01 else ""], UI.TEXT)
	var row: HBoxContainer = hud._row(card, 6)
	_offer(row, "Aid package  " + _money(aid.PACKAGE), aid.package.bind(0, id), aid.blocked(0, id, "package"), aid.PACKAGE, "Relations +14 now and +4 for good. Their income grows by 3%, for good.")
	_offer(row, "Weapons  " + _money(aid.ARMS), aid.arms.bind(0, id), aid.blocked(0, id, "arms"), aid.ARMS, "Three units of the heaviest kind their crews know join their army. Relations +10. Whoever they are fighting will hold it against you.")
	var now: int = aid.rate(0, id)
	var steady: HBoxContainer = hud._row(card, 8)
	_line(steady, "Standing aid every ten seconds" + ("" if now == 0 else ": %s given" % _money(aid.streams[aid.key(0, id)].given)), UI.TEXT)
	hud._segments(steady, aid.RATES.map(func(v): return ["None" if v == 0 else "$%d" % v, v]), now, func(v): hud._say(aid.standing(0, id, v)))
	for s in w.recovery.needs(id):
		if s.lots.is_empty(): continue
		var town: HBoxContainer = hud._row(card, 8)
		_line(town, "%s has lost %d building%s." % [w.towns.name_of(s.town), s.lots.size(), "" if s.lots.size() == 1 else "s"], UI.TEXT)
		_offer(town, "Rebuild it  " + _money(s.cost), w.recovery.start.bind(s.town, 0), w.recovery.blocked(s.town), s.cost, "Relations +14 now and +6 for good.")
		break

func _offer(row: Control, text: String, action: Callable, why: String, cost: float, words: String) -> void:
	var b: Button = hud._button(row, text, action, why == "" and float(w.economy.res.money) >= cost, "good")
	b.tooltip_text = words + ("" if why == "" else "  (%s)" % why)

# ---------------------------------------------------------------- the briefing (ministry_brief.gd)

static func brief(world: Node, box: VBoxContainer, accent: Color, figure: Callable) -> void:
	if world.works == null: return
	var left: float = preload("res://scripts/budget.gd").net(world)
	figure.call(box, preload("res://scripts/budget_panel.gd").dollars(left), "left each second", accent, UI_BAD if left < 0.0 else Color(0, 0, 0, 0))
	var spent: float = world.works.invested(0)
	figure.call(box, "%d / %d" % [world.works.standing(0).size(), world.works.list(0).size()], "great works stand", accent)
	figure.call(box, _money(spent), "spent on them", accent)
	if world.works.owed(0) > 0.0: figure.call(box, _money(world.works.owed(0)), "owed on loans", accent, UI_BAD)
	var ruins: int = 0
	for s in world.recovery.needs(0): ruins += s.lots.size()
	figure.call(box, str(ruins), "lost buildings to put back", accent, UI_BAD if ruins > 0 else Color(0, 0, 0, 0))
	figure.call(box, _money(float(world.aid.given.get(0, 0.0))), "of aid given", accent)
	var most := ["", 0]
	for id in range(1, world.diplomacy.n):
		var count: int = world.works.standing(id).size()
		if count > int(most[1]): most = [world.diplomacy.name_of(id).split(" · ")[0], count]
	if int(most[1]) > 0: figure.call(box, most[0], "leads the rivals (%d work%s)" % [most[1], "" if int(most[1]) == 1 else "s"], accent)

const UI_BAD := preload("res://scripts/ui_theme.gd").BAD

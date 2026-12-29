extends RefCounted
## The AI tab of the Defence window (native/AI-CLEAR-2026-12-29.md):
##   What AI does  the next step with its button, then one card for each of the five fields it helps (ai_effects.gd)
##   Weapons       the weapons of this nation that carry AI (ai_weapons_data.gd)
##   Services      the AI services of the state (ai_applications_panel.gd)
##   How it is made  chips, computing power, level, AI systems and the split of the compute
##   Advanced      secret operations, the rules for autonomy, the AGI race, rivals

const POOL_HELP := {
	"military": "Autonomy, seekers, fusion cell, air defence",
	"economy": "Research, income, production",
	"intel": "Operations reserve, cyber defence, analysis",
	"frontier": "The next AI level; at your limit it makes AI systems",
	"products": "The end product: for weapons, services and sale",
}

static func _applications(sp, a) -> void:
	preload("res://scripts/ai_applications_panel.gd").draw(sp, a)

static func draw(sp) -> void:
	var hud = sp.hud
	var a = hud.world.get("directorate")
	if a == null:
		return
	# Only the pages this nation can use get a tab: a country whose limit is level 2 has no use for the AGI race.
	var limit: int = a.AIData.ceiling(hud.world, 0)
	var more := []
	if limit >= 2: more.append(["Secret operations", "operations"])
	if limit >= 3: more.append(["Rules", "doctrine"])
	if limit >= 4: more.append(["General intelligence", "agi"])
	more.append(["Other countries", "rivals"])
	var pages := [["What AI does", "overview"]]
	if not a.industry.rows(0).is_empty(): pages.append(["Weapons", "weapons"])
	if limit >= 1: pages += [["Services", "applications"], ["How it is made", "compute"]]
	pages.append(["Advanced", more[0][1]])
	var deep: bool = more.any(func(m): return m[1] == a.ui_tab)
	sp._tabs(pages, more[0][1] if deep else a.ui_tab, func(v): a.ui_tab = v)
	if deep and more.size() > 1: sp._tabs(more, a.ui_tab, func(v): a.ui_tab = v)
	match a.ui_tab:
		"applications":
			_applications(sp, a)
		"weapons":
			_weapons(sp, a)
		"agi":
			_agi(sp, a)
		"doctrine":
			_doctrine(sp, a)
		"operations":
			_operations(sp, a)
		"rivals":
			_rivals(sp, a)
		"compute":
			_made(sp, a, limit)
			_compute(sp, a)
		_:
			_overview(sp, a)

const LEVEL_GIVES := ["", "The first gains in every field.", "AI in air defence, in weapons and in cyber operations.",
	"Smarter drones and air defence, and the rules for autonomy.", "Top models: strong research and cyber. The AGI race begins.",
	"The AGI project: a technology victory, and the risk that comes with it."]
const LEVEL_NEEDS := {2: "Machine Learning", 3: "Military AI", 4: "Frontier Models"}

## The first page: the next step with its button, and what AI does for the country in each of the five fields.
static func _overview(sp, a) -> void:
	var hud = sp.hud
	var fx = a.effects
	var lvl: int = a.level(0)
	var limit: int = a.AIData.ceiling(hud.world, 0)
	var top: VBoxContainer = hud._card(hud.UI.GOLD)
	top.add_child(hud._text("Artificial intelligence: %s" % ("level %d of %d" % [lvl, limit] if limit > 0 else "out of reach"), 17, hud.UI.CREAM, true))
	var step: Dictionary = fx.next_step()
	var line: HBoxContainer = hud._row(top)
	var words: Label = sp._wrap(line, ("Next: " if limit > 0 else "") + str(step.text), 14, hud.UI.CREAM)
	words.custom_minimum_size.x = 300
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if step.has("button"): hud._button(line, step.button, step.do, true, "good").size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if limit <= 0: return
	if lvl > 0: sp._wrap(top, "%d AI systems in store. Weapons, services and gifts use them." % a.industry.systems(0), 13, hud.UI.GOLD)
	for area in fx.AREAS: _area(sp, a, area)
	if a.automation() > 0.0: _jobs(sp, a)

## One field: what AI gives it now. Open, also what it has done so far, what the next level brings and what can be done.
static func _area(sp, a, area: String) -> void:
	var hud = sp.hud
	var fx = a.effects
	var main: bool = fx.focus.get(0, "") == area
	var open: bool = a.ui_area == area
	var card: VBoxContainer = hud._card(hud.UI.GOLD if main else Color(0, 0, 0, 0))
	var head: HBoxContainer = hud._row(card)
	var title: Label = hud._text(fx.NAMES[area], 16, hud.UI.CREAM, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	if main: head.add_child(hud._text("Main effort", 13, hud.UI.GOLD))
	var fold: Button = hud._button(head, "Less" if open else "More", func(): a.ui_area = "" if open else area)
	fold.add_theme_font_size_override("font_size", 13)
	for look in ["normal", "hover", "pressed"]: fold.add_theme_stylebox_override(look, hud.UI.box(hud.UI.KEY_LOW, hud.UI.GOLD if look != "normal" else hud.UI.EDGE, 1, 3, 3.0))
	fold.tooltip_text = "Hide the details" if open else "What it has done, what comes next and what you can do"
	var now: String = fx.now(area)
	var then: String = fx.then(area)
	if now != "": sp._wrap(card, now + ".", 14, hud.UI.GOOD)
	elif a.level(0) > 0: sp._wrap(card, "Nothing now: this field gets no computing power.", 14, hud.UI.BAD)
	else: sp._wrap(card, "At level 1: %s." % _low(then), 14)
	if not open: return
	sp._wrap(card, fx.ABOUT[area], 13)
	var so_far: String = fx.so_far(area)
	if so_far != "": sp._wrap(card, "So far: %s." % so_far, 13, hud.UI.GOLD)
	if a.level(0) < 1: return
	if then != "": sp._wrap(card, "At level %d: %s." % [a.level(0) + 1, _low(then)], 13)
	var running := PackedStringArray()
	for key in preload("res://scripts/ai_applications_panel.gd").GROUPS[area]:
		if a.applications.factor(0, key) > 0.0: running.append(a.applications.Data.PROGRAMS[key].name)
	if not running.is_empty(): sp._wrap(card, "Services at work: %s." % ", ".join(running), 13, hud.UI.GOOD)
	var row: HBoxContainer = hud._row(card)
	if not main:
		var why: String = fx.focus_blocked()
		var b: Button = hud._button(row, "Make it the main effort", func(): return fx.set_focus(area), why == "", "good")
		b.tooltip_text = why if why != "" else "AI works half as hard again in this field. Only one field can be the main effort."
	if area == "arms":
		var rows: Dictionary = a.industry.rows(0)
		if rows.is_empty(): sp._wrap(card, "No weapon of your country carries AI in reality.", 13)
		else: hud._button(row, "Weapons with AI: %d of %d" % [a.industry.fitted.get(0, {}).size(), rows.size()], func(): a.ui_tab = "weapons")
		return
	hud._button(row, "Services for this", func():
		a.ui_tab = "applications"
		a.applications.category = area)
	if area == "foreign": _gift(sp, a, hud._row(card), card)

static func _low(text: String) -> String:
	return text.left(1).to_lower() + text.substr(1)

## AI given to another country: a friend for three systems.
static func _gift(sp, a, row: HBoxContainer, card: VBoxContainer) -> void:
	var hud = sp.hud
	var targets: Array = sp._targets(hud.world.diplomacy)
	if targets.is_empty(): return
	if not a.cyber_target in targets: a.cyber_target = targets[0]
	hud._choice(row, targets.map(func(id): return [hud.world.diplomacy.name_of(id), id]), a.cyber_target, func(v):
		a.cyber_target = int(v)
		hud.refresh_side())
	var why: String = a.effects.share_blocked(a.cyber_target)
	var b: Button = hud._button(row, "Give it AI (%d systems)" % a.effects.SHARE_SYSTEMS, func(): return a.effects.share(a.cyber_target), why == "", "good")
	b.tooltip_text = why if why != "" else "Relations +%d or more. It also helps their own AI along." % int(a.effects.SHARE_WARMTH)
	if why != "": sp._wrap(card, "Gift: %s" % why, 13)

## The price of AI at home: jobs, and the programme that finds people new ones.
static func _jobs(sp, a) -> void:
	var hud = sp.hud
	var card: VBoxContainer = hud._card(Color(0, 0, 0, 0) if a.retraining else hud.UI.BAD)
	card.add_child(hud._text("What it costs you: jobs", 16, hud.UI.CREAM, true))
	if a.retraining: sp._wrap(card, "Machines do %d%% of the work. Your retraining programme finds people new trades, so there is no anger ($%.1f a second)." % [roundi(a.automation() * 100.0), a.retraining_cost()], 13, hud.UI.GOOD)
	else: sp._wrap(card, "Machines do %d%% of the work. People who lost their jobs are angry: happiness -%d." % [roundi(a.automation() * 100.0), roundi(a.unrest())], 13, hud.UI.BAD)
	hud._button(hud._row(card), "End retraining" if a.retraining else "Start retraining ($%.1f a second)" % a.retraining_cost(), func(): return a.set_retraining(not a.retraining), true, "" if a.retraining else "good")

## How AI is made: the road from the chip to the product, the ladder of levels and why it ends where it does.
static func _made(sp, a, limit: int) -> void:
	var hud = sp.hud
	var world: Node = hud.world
	var lvl: int = a.level(0)
	var cap: int = a.cap(0)
	var nation: String = str(world.diplomacy.name_of(0)).split(" · ")[0]
	if limit > 0: _chain(sp, a, nation, limit)
	# The ladder.
	var ladder: VBoxContainer = hud._card()
	ladder.add_child(hud._text("Your level: %d, %s" % [lvl, a.LEVEL_NAMES[lvl]], 15, hud.UI.CREAM, true))
	for L in range(1, 6):
		var state := ""
		var colour: Color = hud.UI.TEXT
		if L <= lvl:
			state = "reached"
			colour = hud.UI.GOOD
		elif L > limit:
			state = "out of reach for %s" % nation
			colour = hud.UI.MUTED
		elif L > cap:
			state = "research %s first" % LEVEL_NEEDS[L] if LEVEL_NEEDS.has(L) else "needs compute: build an AI Data Centre"
		else:
			state = "next: training %d / %d compute" % [int(a.st[0].train), int(a.next_cost(0))] if L == lvl + 1 else "later"
		var row: Label = hud._text("%s  %d  %s: %s  (%s)" % ["✔" if L <= lvl else ("✖" if L > limit else "→"), L, a.LEVEL_NAMES[L], LEVEL_GIVES[L], state], 13, colour)
		row.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.custom_minimum_size.x = 440
		ladder.add_child(row)
	# Why this nation's limit is what it is.
	var why: VBoxContainer = hud._card()
	if limit > 0:
		why.add_child(hud._text("Why %s stops at level %d" % [nation, limit], 14, hud.UI.CREAM, true))
		sp._wrap(why, str(a.AIData.profile(world, 0).get("why", "")), 13, hud.UI.TEXT)
	else:
		why.add_child(hud._text("%s cannot field AI" % nation, 14, hud.UI.CREAM, true))
		sp._wrap(why, "It has no chips, data centres or research base to build on.", 13, hud.UI.TEXT)

## The road from the chip to the finished product, with this nation's own numbers, and what the product does for it now.
static func _chain(sp, a, nation: String, limit: int) -> void:
	var hud = sp.hud
	var world: Node = hud.world
	var ind = a.industry
	var id: String = a.Factions.identity(world, 0)
	var supply: Array = ind.supply_row(id)
	var card: VBoxContainer = hud._card()
	card.add_child(hud._text("From chip to product", 15, hud.UI.CREAM, true))
	var cut: bool = ind.cut_off(0)
	sp._wrap(card, "1. Chips: %s %s. %s Data centres work at %d%%." % [nation, ind.KIND_NAMES[supply[0]],
		"Your supplier has stopped selling to you: end the quarrel to get chips again." if cut else str(supply[3]), roundi(ind.chips(0) * a.chip_factor(0) * 100.0)], 13, hud.UI.BAD if cut else hud.UI.TEXT)
	var dc: int = a.data_centres(0)
	sp._wrap(card, "2. Computing power: %.1f a second, %d data centre%s." % [float(a.st[0].rate), dc, "" if dc == 1 else "s"], 13)
	sp._wrap(card, "3. The model: level %d of %d, built on %s." % [a.level(0), limit, ind.model_name(id)], 13)
	var flow: float = ind.making(0)
	var pace := "none being made"
	if ind.systems(0) >= int(ind.STORE): pace = "the store is full"
	elif flow > 0.0: pace = "one more every %d seconds" % ceili(ind.UNIT_COST / flow)
	elif a.level(0) <= 0: pace = "the first need AI level 1"
	sp._wrap(card, "4. The product, AI systems: %d in store, %s." % [ind.systems(0), pace], 13, hud.UI.GOLD)
	var rows: Dictionary = ind.rows(0)
	var services := 0
	for key in a.applications.rows.get(0, {}):
		if a.applications.factor(0, key) > 0.0: services += 1
	var weapons := "no weapon of %s carries AI" % nation if rows.is_empty() else "%d of %d weapons fitted" % [ind.fitted.get(0, {}).size(), rows.size()]
	sp._wrap(card, "5. In use: %s, %d service%s running." % [weapons, services, "" if services == 1 else "s"], 13)

const STATUS := {"own": "In service, made at home", "bought": "In service, bought abroad", "trial": "On order or on trial"}

## The weapons of this nation that carry AI in life: what it does in each, and a button to fit it.
static func _weapons(sp, a) -> void:
	var hud = sp.hud
	var ind = a.industry
	var top: VBoxContainer = hud._card(hud.UI.GOLD)
	top.add_child(hud._text("Weapons with AI", 17, hud.UI.CREAM, true))
	sp._wrap(top, "These are the weapons of your country that carry AI in reality. Fitting one covers every unit of its kind, those you have and those you will train.", 12)
	top.add_child(hud._text("AI systems in store: %d" % ind.systems(0), 14, hud.UI.GOLD))
	for key in ind.rows(0):
		var k: String = key
		var row: Array = ind.rows(0)[k]
		var what: Dictionary = ind.Weapons.FUNCTIONS[row[0]]
		var on: bool = ind.is_fitted(0, k)
		var card: VBoxContainer = hud._card(hud.UI.GOOD if on else Color(0, 0, 0, 0))
		card.add_child(hud._text("%s: %s" % [ind.unit_name(0, k), what.name.to_lower()], 15, hud.UI.CREAM, true))
		sp._wrap(card, "%s. %s." % [row[2], STATUS["trial" if k == "wingman" else row[1]]], 12, hud.UI.MUTED)
		sp._wrap(card, str(what.desc), 12)
		if on:
			sp._wrap(card, "Fitted, working at %d%%." % roundi(ind.strength(0, k, row[0]) * 100.0), 12, hud.UI.GOOD)
			continue
		var cost: Array = ind.price(0, k)
		var why: String = ind.blocked(0, k)
		hud._button(hud._row(card), "Fit: $%d%s" % [cost[0], "" if cost[1] == 0 else " and %d AI systems" % cost[1]], func(): return ind.fit(0, k), why == "", "good").tooltip_text = why
		if why != "": sp._wrap(card, why, 11, hud.UI.MUTED)

static func _compute(sp, a) -> void:
	var hud = sp.hud
	var lvl: int = a.level(0)
	var card: VBoxContainer = hud._card(hud.UI.GOLD)
	card.add_child(hud._text("AI level %d: %s" % [lvl, a.LEVEL_NAMES[lvl]], 18, hud.UI.CREAM, true))
	var cap: int = a.cap(0)
	var ceiling: int = a.AIData.ceiling(hud.world, 0)
	if lvl < 5 and lvl < cap:
		hud._meter(card, float(a.st[0].train), a.next_cost(0), hud.UI.GOLD, "Training run to level %d: %d / %d compute" % [lvl + 1, int(a.st[0].train), int(a.next_cost(0))])
	elif lvl >= ceiling and lvl < 4:
		sp._wrap(card, "As far as your nation can go." if ceiling > 0 else "Your nation cannot field AI.", 12)
	else:
		var next := {0: "Machine Learning", 2: "Military AI", 3: "Frontier Models"}
		sp._wrap(card, "Research %s to train further." % next.get(cap, "further") if lvl < 4 else "Your models are at the frontier.", 12)
	# The nation's own limit, and why (ai_data.gd).
	sp._wrap(card, "National ceiling: level %d (%s). %s" % [ceiling, a.LEVEL_NAMES[ceiling], str(a.AIData.profile(hud.world, 0).get("why", ""))], 12, hud.UI.MUTED)
	var dc: int = a.data_centres(0)
	var src := "%d data centre%s" % [dc, "" if dc == 1 else "s"]
	if a.researched(0, "machineLearning"):
		src += ", national industry +%.1f a second" % (a.AIData.rating(hud.world, 0, "compute") * a.NATIONAL)
	card.add_child(hud._text("Compute %.1f a second  (%s)" % [float(a.st[0].rate), src], 13, hud.UI.TEXT))
	if a.applications.projects.has(0):
		sp._wrap(card, "Local validation receives half the Training runs allocation; the rest trains models or feeds AGI.", 12, hud.UI.GOLD)
	sp._wrap(card, "Running applications reserve compute first. Running cost $%.1f a second." % a.applications.upkeep(), 11, hud.UI.MUTED)
	if a.chip_factor(0) < 1.0:
		sp._wrap(card, "Data centres at %d%%: %s." % [roundi(a.chip_factor(0) * 100.0), "export controls on you" + (" (smuggling)" if a.smuggling.has(0) else "") if a.controlled(0) else "a global chip shortage"], 12, hud.UI.BAD)
	if float(a.st[0].rate) <= 0.0:
		sp._wrap(card, "No compute yet: research Machine Learning and build an AI Data Centre." if ceiling > 0 else "No compute: your nation has no basis for AI.", 12)
	if ceiling <= 0:
		return   # nothing to split
	var split: VBoxContainer = hud._card()
	split.add_child(hud._text("Compute allocation", 15, hud.UI.CREAM, true))
	for pool in a.POOLS:
		var row: HBoxContainer = hud._row(split, 6)
		var name: Label = hud._text("%s  %d%%" % [a.POOL_NAMES[pool], roundi(a.share(0, pool) * 100.0)], 13, hud.UI.TEXT)
		name.custom_minimum_size.x = 190
		row.add_child(name)
		var p: String = pool
		hud._button(row, "-", func(): return a.set_alloc(p, -10.0), float(a.alloc[pool]) > 0.0).custom_minimum_size.x = 30
		hud._button(row, "+", func(): return a.set_alloc(p, 10.0), float(a.alloc[pool]) < 100.0).custom_minimum_size.x = 30
		var state: String = POOL_HELP[pool]
		if a.NEED.has(pool) and lvl > 0:
			state += ": %d%%" % roundi(a.power(0, pool) * 100.0)
		var help: Label = hud._text(state, 11, hud.UI.MUTED)
		help.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(help)

static func _doctrine(sp, a) -> void:
	var hud = sp.hud
	var lvl: int = a.level(0)
	var doc_card: VBoxContainer = hud._card(hud.UI.BAD if a.doctrine(0) == "out" else Color(0, 0, 0, 0))
	doc_card.add_child(hud._text("Autonomy doctrine", 15, hud.UI.CREAM, true))
	var drow: HBoxContainer = hud._row(doc_card, 4)
	for doc in a.DOCTRINES:
		var dd: String = doc
		var why: String = a.doctrine_blocked(doc)
		var b: Button = hud._button(drow, a.DOCTRINE_NAMES[doc].replace("Human ", ""), func(): return a.set_doctrine(dd), why == "" and a.doctrine(0) != doc, "bad" if doc == "out" else ("good" if a.doctrine(0) == doc else ""))
		b.tooltip_text = a.DOCTRINE_DESC[doc] + ("" if why == "" else "\n" + why)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp._wrap(doc_card, "%s: %s" % [a.DOCTRINE_NAMES[a.doctrine(0)], a.DOCTRINE_DESC[a.doctrine(0)]], 12)
	var rate_now: float = a.incident_rate(0)
	if rate_now > 0.0:
		sp._wrap(doc_card, "At war: about %d%% chance of an incident each minute. Incidents so far: %d." % [roundi(rate_now * 100.0), int(a.incidents.get(0, 0))], 12, hud.UI.BAD)
	if lvl >= 3 and a.doctrine(0) != "in":
		sp._wrap(doc_card, "Loitering munitions and interceptor drones choose their own targets.", 12, hud.UI.GOOD)
	if a.coordinated(0):
		sp._wrap(doc_card, "AI battle management: your batteries share targets and intercept %d%% more often." % roundi(a.bonuses().get("interceptPct", 0.0) * 100.0), 12, hud.UI.GOOD)
	if a.has_cca(0):
		sp._wrap(doc_card, "Collaborative Combat Aircraft: every fighter you train takes a loyal wingman.", 12, hud.UI.GOOD)
	var dc = hud.world.get("defcon")
	if dc != null and dc.nuclear(0):
		var ew: VBoxContainer = hud._card(hud.UI.BAD if a.early_warning.has(0) else Color(0, 0, 0, 0))
		ew.add_child(hud._text("Automated early warning: %s" % ("on" if a.early_warning.has(0) else "off"), 15, hud.UI.CREAM, true))
		sp._wrap(ew, "An AI watches for missile launches. Rivals are a third less likely to strike first and interception is +5%. It can raise a false alarm.", 12)
		if a.early_warning.has(0):
			sp._wrap(ew, "False alarms: about %d%% a minute while tension is 20 or more." % roundi(a.alarm_rate(0) * 100.0), 12, hud.UI.BAD)
		var why_e: String = a.warning_blocked()
		var eb: Button = hud._button(ew, "Return the watch to officers" if a.early_warning.has(0) else "Automate the early warning", func(): return a.set_early_warning(not a.early_warning.has(0)), a.early_warning.has(0) or why_e == "", "" if a.early_warning.has(0) else "bad")
		eb.tooltip_text = why_e
		if why_e != "" and not a.early_warning.has(0):
			sp._wrap(ew, why_e, 11, hud.UI.MUTED)
	var tr: VBoxContainer = hud._card()
	tr.add_child(hud._text("AI treaties", 15, hud.UI.CREAM, true))
	for t in a.TREATIES:
		var tt: String = t
		var row: HBoxContainer = hud._row(tr)
		var lab: Label = hud._text("%s  (%d signatories)" % [a.TREATIES[t].name, a.signatories(t).size()], 13, hud.UI.TEXT)
		lab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lab.tooltip_text = a.TREATIES[t].desc
		row.add_child(lab)
		if a.signatory(0, t):
			hud._button(row, "Withdraw", func(): return a.withdraw(tt), true, "bad")
		else:
			var why: String = a.sign_blocked(t)
			var sb: Button = hud._button(row, "Sign", func(): return a.sign(tt), why == "", "good")
			sb.tooltip_text = why
	sp._wrap(tr, "Treaty members keep a human in or on the loop. Fighting without one costs standing with them.", 11)

static func _operations(sp, a) -> void:
	var hud = sp.hud
	var d: Node = hud.world.diplomacy
	var targets: Array = sp._targets(d)
	var cy: VBoxContainer = hud._card()
	hud._meter(cy, a.reserve(0), a.OPS_CAP, Color("5ab0e0"), "Operations reserve %d / %d compute" % [int(a.reserve(0)), int(a.OPS_CAP)])
	if targets.is_empty():
		return
	if not a.get("cyber_target") in targets:
		a.cyber_target = targets[0]
	var trow: HBoxContainer = hud._row(cy)
	trow.add_child(hud._text("Target", 13, hud.UI.MUTED))
	var items := []
	for id in targets: items.append([d.name_of(id), id])
	hud._choice(trow, items, a.cyber_target, func(v):
		a.cyber_target = int(v)
		hud.refresh_side())
	var t: int = a.cyber_target
	var acts := [
		["AI cyber campaign (%d each)" % int(a.CYBER_COST), a.cyber_blocked(t), func(): return a.launch_cyber(t),
			"AI agents break in unseen: factories and construction stop for a minute or more. Reaches %d nation%s. It may be traced to you." % [a.cyber_reach(0), "" if a.cyber_reach(0) == 1 else "s"]],
		["Synthetic influence (%d)" % int(a.INFLUENCE_COST), a.influence_blocked(t), func(): return a.influence(0, t),
			"Deepfakes turn its people against the war: war support -8, stability -10. If traced to you: a scandal."],
		["Steal model weights ($%d)" % int(a.THEFT_COST.money), a.theft_blocked(t), func(): return a.steal(0, t),
			"Your agents chase a stronger rival's model: your AI level closes half the gap. If exposed: relations -30 and chip exports restricted."],
	]
	if a.can_control(0):
		acts.append(["Chip export controls", a.control_blocked(t), func(): return a.impose_controls(0, t),
			"Deny it advanced chips: its data centres run at half for 10 minutes, unless it smuggles some in. -15 relations."])
	if a.agi.has(t):
		acts.append(["Sabotage its AGI project (%d)" % int(a.SABOTAGE_COST), a.sabotage_blocked(t), func(): return a.sabotage(0, t),
			"Corrupt its training runs: 40% of its stage's work lost. If traced: -40 relations."])
	for act in acts:
		var row: HBoxContainer = hud._row(cy)
		var why: String = act[1]
		var b: Button = hud._button(row, act[0], act[2], why == "", "bad")
		b.custom_minimum_size.x = 230
		b.tooltip_text = act[3]
		var note: Label = hud._text(why if why != "" else "Ready.", 11, hud.UI.MUTED if why != "" else hud.UI.GOOD)
		note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(note)
	sp._wrap(cy, "Your cyber defence stops about %d%% of rivals' AI intrusions." % roundi(clampf(0.2 + a.cyber_defence(0), 0.05, 0.85) * 100.0), 12)
	if a.controlled(0):
		var ch: VBoxContainer = hud._card(hud.UI.BAD)
		ch.add_child(hud._text("Export controls on you: %ds left" % ceili(float(a.controls[0].until) - hud.world.game_time), 15, hud.UI.CREAM, true))
		var why_s: String = a.smuggle_blocked()
		var sm: Button = hud._button(ch, "Smuggle chips in ($%d)" % int(a.SMUGGLE_COST), func(): return a.smuggle(), why_s == "")
		sm.tooltip_text = (why_s + "\n" if why_s != "" else "") + "Through third countries: data centres back to 80%. If found out, the controls run 5 minutes longer."

static func _agi(sp, a) -> void:
	var hud = sp.hud
	var d: Node = hud.world.diplomacy
	var card: VBoxContainer = hud._card(hud.UI.GOLD)
	card.add_child(hud._text("The AGI project", 18, hud.UI.CREAM, true))
	var stage: int = a.agi_stage(0)
	if stage >= 3:
		sp._wrap(card, "General intelligence achieved.", 13, hud.UI.GOOD)
	elif not a.researched(0, "agiProject"):
		sp._wrap(card, "Research The AGI Project first. Three stages, paid in compute: %s; %s; %s" % [a.AGI_GAINS[0], a.AGI_GAINS[1].to_lower(), a.AGI_GAINS[2].to_lower()], 12)
	elif a.level(0) < 4:
		sp._wrap(card, "Your AI must reach level 4 first.", 12)
	else:
		var row: Dictionary = a.agi.get(0, {"progress": 0.0, "alignment": 0.0})
		hud._meter(card, float(row.progress), a.agi_cost(0), hud.UI.GOLD, "Stage %d of 3, %s: %d / %d compute" % [stage + 1, a.AGI_STAGES[stage][0], int(row.progress), int(a.agi_cost(0))])
		sp._wrap(card, "On completion: %s The Training runs share of compute feeds it." % a.AGI_GAINS[stage], 12)
		for i in range(stage):
			sp._wrap(card, "Achieved: %s. %s" % [a.AGI_STAGES[i][0], a.AGI_GAINS[i]], 11, hud.UI.GOOD)
	var safe: VBoxContainer = hud._card(hud.UI.BAD if a.runaway_rate(0) >= 0.03 else Color(0, 0, 0, 0))
	var srow: HBoxContainer = hud._row(safe, 6)
	var sl: Label = hud._text("Safety (alignment)  %d%%" % roundi(a.safety * 100.0), 14, hud.UI.CREAM)
	sl.custom_minimum_size.x = 210
	srow.add_child(sl)
	hud._button(srow, "-", func(): return a.set_safety(-0.1), a.safety > 0.0).custom_minimum_size.x = 30
	hud._button(srow, "+", func(): return a.set_safety(0.1), a.safety < 0.5).custom_minimum_size.x = 30
	sp._wrap(safe, "Compute on safety slows the project. Too little and it may run out of control: work halved, drones frozen, markets down. Risk now: about %d%% a minute." % roundi(a.runaway_rate(0) * 100.0), 12)
	var race: VBoxContainer = hud._card()
	race.add_child(hud._text("The race", 15, hud.UI.CREAM, true))
	var any := false
	for id in sp._targets(d):
		if not a.agi.has(id):
			continue
		any = true
		race.add_child(hud._text("%s: stage %d of 3%s" % [d.name_of(id), a.agi_stage(id), " (it lost control %d time%s)" % [int(a.runaways[id]), "" if int(a.runaways[id]) == 1 else "s"] if a.runaways.has(id) else ""], 12, hud._nation_colour(id).lightened(0.35)))
	if not any:
		race.add_child(hud._text("No rival has begun.", 12, hud.UI.MUTED))

static func _rivals(sp, a) -> void:
	var hud = sp.hud
	var d: Node = hud.world.diplomacy
	var rv: VBoxContainer = hud._card()
	rv.add_child(hud._text("Rivals' AI", 15, hud.UI.CREAM, true))
	var any := false
	for id in sp._targets(d):
		var national: Array = a.applications.country(id)
		sp._wrap(rv, "%s: %s. %s" % [d.name_of(id), national[0], national[1]], 11, hud.UI.MUTED)
		if a.level(id) <= 0:
			continue
		any = true
		var operational := []
		for key in a.applications.rows.get(id, {}):
			if a.applications.factor(id, key) > 0.0: operational.append(a.applications.Data.PROGRAMS[key].name)
		if not operational.is_empty(): sp._wrap(rv, "In service: " + ", ".join(operational), 11, hud.UI.GOOD)
		var extra := ""
		if a.controlled(id): extra += ", under export controls"
		if a.signatory(id, "laws"): extra += ", bound by the treaty"
		rv.add_child(hud._text("%s: level %d, %s%s" % [d.name_of(id), a.level(id), a.DOCTRINE_NAMES[a.doctrine(id)].to_lower(), extra], 12, hud._nation_colour(id).lightened(0.35)))
	if not any:
		rv.add_child(hud._text("No rival fields AI yet.", 12, hud.UI.MUTED))
	var lg: VBoxContainer = hud._card()
	lg.add_child(hud._text("Recent", 15, hud.UI.CREAM, true))
	if a.log.is_empty():
		lg.add_child(hud._text("Nothing yet.", 12, hud.UI.MUTED))
	for entry in a.log.slice(0, 5):
		sp._wrap(lg, str(entry.text), 11)

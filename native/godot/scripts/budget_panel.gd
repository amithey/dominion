extends RefCounted
## The Budget tab (hud.gd, key N): the first thing in the window about the nation's money. Three figures, where they come from,
## and every choice about money as one row: what it is, what it gives, less or more, what it costs. The sums are in budget.gd.

const Budget := preload("res://scripts/budget.gd")

var hud: Node
var w: Node
var UI: GDScript
var panel: RefCounted      # works_panel.gd: its lines and titles

func _init(owner: RefCounted) -> void:
	panel = owner
	hud = owner.hud
	w = owner.w
	UI = owner.UI

static func dollars(v: float) -> String:
	return "%s$%.1f" % ["-" if v < -0.049 else ("+" if v > 0.049 else ""), absf(v)]

func draw() -> void:
	_sums()
	_choices()
	_flows()
	_programmes()

func _sums() -> void:
	var all := Budget.lines(w)
	var into := 0.0
	var away := 0.0
	for l in all:
		if float(l[1]) > 0.0: into += float(l[1])
		else: away -= float(l[1])
	var left := Budget.net(w)
	var card: VBoxContainer = hud._card(UI.GOOD if left >= 0.0 else UI.BAD)
	card.name = "Sums"
	panel._title(card, "Your money, every second", UI.CREAM)
	var three: HBoxContainer = hud._row(card, 10)
	for f in [["Comes in", "$%.1f" % into, UI.TEXT], ["Goes out", "$%.1f" % away, UI.TEXT], ["Is left", dollars(left), UI.GOOD if left >= 0.0 else UI.BAD]]:
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 0)
		three.add_child(col)
		var v: Label = hud._text(f[1], 26, f[2], true)
		v.add_theme_font_size_override("font_size", 26)
		col.add_child(v)
		col.add_child(hud._text(f[0], 14, UI.MUTED))
	var have: float = w.economy.res.get("money", 0.0)
	if left < -0.05:
		panel._line(card, ("You spend more than you earn, but the treasury lasts a long time yet." if have / -left > 3600.0 else "You spend more than you earn. The treasury is empty in %s." % preload("res://scripts/figures.gd")._time(have / -left)) if have > 1.0 else "You spend more than you earn, and the treasury is empty.", UI.BAD, 15)
		hud._button(card, "Spend less for me", func(): return Budget.balance(w), true, "good").tooltip_text = "Cuts what hurts least, until nothing is lost any more"
	else: panel._line(card, "You earn more than you spend. What is left goes to the treasury: %s now." % ("$" + hud.compact_number(have)), UI.TEXT, 15)
	var debt: float = w.politics.state[0].debt if w.get("politics") != null and w.politics.enabled else 0.0
	if debt > 1.0: panel._line(card, "You owe %s. It is paid back by itself once the treasury holds more than $600." % panel._money(debt), UI.BAD, 14)

## Every line of it, the largest first.
func _flows() -> void:
	var all := Budget.lines(w)
	var card: VBoxContainer = hud._card()
	card.name = "Flows"
	panel._title(card, "Line by line, every second", UI.CREAM)
	var halves: HBoxContainer = hud._row(card, 18)
	for side in [["Where it comes from", 1.0], ["Where it goes", -1.0]]:
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.size_flags_stretch_ratio = 1.0
		col.custom_minimum_size.x = 100
		col.add_theme_constant_override("separation", 3)
		halves.add_child(col)
		col.add_child(hud._text(side[0], 14, UI.MUTED))
		var mine: Array = all.filter(func(l): return float(l[1]) * side[1] > 0.0)
		mine.sort_custom(func(a, b): return absf(a[1]) > absf(b[1]))
		if mine.is_empty(): col.add_child(hud._text("Nothing", 14, UI.TEXT))
		for l in mine:
			var row: HBoxContainer = hud._row(col, 6)
			panel._line(row, l[0], UI.TEXT, 14)
			var v: Label = hud._text(dollars(float(l[1])), 14, UI.GOOD if side[1] > 0.0 else UI.BAD)
			v.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			row.add_child(v)

# ---------------------------------------------------------------- the choices

func _choices() -> void:
	var card: VBoxContainer = hud._card(UI.ministry("works"))
	card.name = "Choices"
	panel._title(card, "What you decide", UI.CREAM)
	panel._line(card, "Press + to spend more and get more, − to save. On the right: what it does to your money each second.", UI.MUTED, 14)
	var eco: Node = w.economy
	var kinds: Array = Budget.TAXES.keys()
	var at: int = kinds.find(eco.tax_policy)
	var minister: bool = w.get("politics") != null and w.politics.delegated("treasury")
	var gain := 0.0
	for l in eco.ledger.get("money", []): if l[0] in ["Taxes from your people", "Markets, banks and ports", "Discoveries, laws and the mood of the country"]: gain += float(l[1])
	var factor: float = eco.TAX_POLICIES[eco.tax_policy].factor
	_choice("taxes", "Taxes", "Your minister sets them for you" if minister else ["Happiness +8, a fifth less money", "The usual taxes", "A quarter more money, happiness -10"][at], Budget.TAXES[eco.tax_policy], gain - gain / factor,
		func(d): eco.tax_policy = kinds[at + d], at > 0 and not minister, at < 2 and not minister, card)
	if w.get("politics") != null and w.politics.enabled:
		var price := Budget.step_cost(w)
		for l in w.politics.BUDGET:
			var step: int = w.politics.state[0].budget[l]
			_choice(l, w.politics.BUDGET[l][0], Budget.effect(l, step), Budget.STEPS[step + 2], -step * price, func(d): w.politics.set_budget(l, step + d), step > -2, step < 2, card)
	if w.get("regions") != null and w.regions.active():
		var shares: Array = w.regions.SHARES
		var i: int = maxi(0, shares.find(w.regions.rate()))
		_choice("regions", "Your regions", "Mayors build homes, farms and schools with it" if i > 0 else "The mayors build nothing by themselves", "%d%%" % roundi(shares[i] * 100.0), -w.regions.income, func(d): w.regions.share = shares[i + d], i > 0, i < shares.size() - 1, card)
	if w.get("works") != null and w.works.enabled() and hud.openings.open("great"):
		var rates: Array = w.works.RATES
		var i: int = maxi(0, rates.find(w.works.rate))
		_choice("works", "Great works", "Saved for the big projects: %s so far" % panel._money(w.works.fund.get(0, 0.0)), "%d%%" % roundi(rates[i] * 100.0), -float(w.works.month["in"]), func(d): w.works.rate = rates[i + d], i > 0, i < rates.size() - 1, card)

func _choice(key: String, name: String, gives: String, now: String, money: float, change: Callable, less: bool, more: bool, card: Control) -> void:
	var row: HBoxContainer = hud._row(card, 8)
	row.name = "Choice_" + key
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", 0)
	row.add_child(words)
	words.add_child(hud._text(name, 16, UI.CREAM))
	panel._line(words, gives, UI.MUTED, 14)
	for d in [-1, 1]:
		var b: Button = hud._button(row, "−" if d < 0 else "+", change.bind(d), less if d < 0 else more)
		b.name = "Less" if d < 0 else "More"
		b.custom_minimum_size = Vector2(38, 36)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.tooltip_text = "Less" if d < 0 else "More"
		b.set_meta("action_help", "%s: %s." % [name, "less" if d < 0 else "more"])
		if d < 0:
			var v: Label = hud._text(now, 15, UI.TEXT)
			v.custom_minimum_size.x = 82
			v.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			row.add_child(v)
	var cost: Label = hud._text(dollars(money) if absf(money) >= 0.05 else "-", 15, UI.GOOD if money >= 0.05 else (UI.BAD if money <= -0.05 else UI.MUTED))
	cost.custom_minimum_size.x = 52
	cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(cost)

# ---------------------------------------------------------------- paid once

func _programmes() -> void:
	var eco: Node = w.economy
	var card: VBoxContainer = hud._card()
	card.name = "Programmes"
	panel._title(card, "Paid once", UI.CREAM)
	if eco.programme_left > 0:
		panel._line(card, "%s: %d seconds left. %s" % [eco.civil_programme, eco.programme_left, eco.CIVIL_PROGRAMMES[eco.civil_programme].effect], UI.GOOD, 15)
		return
	panel._line(card, "One at a time. You pay when it starts, and it works for three minutes.", UI.MUTED, 14)
	for name in eco.CIVIL_PROGRAMMES:
		var plan: Dictionary = eco.CIVIL_PROGRAMMES[name]
		var row: HBoxContainer = hud._row(card, 8)
		var words := VBoxContainer.new()
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		words.add_theme_constant_override("separation", 0)
		row.add_child(words)
		words.add_child(hud._text(name, 16, UI.CREAM))
		panel._line(words, plan.effect, UI.MUTED, 14)
		hud._button(row, "Pay $%d" % plan.cost, func(): eco.fund_programme(name), eco.res.money >= plan.cost).size_flags_vertical = Control.SIZE_SHRINK_CENTER

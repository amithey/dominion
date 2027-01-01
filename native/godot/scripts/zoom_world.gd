extends RefCounted
## The world level's panels: the government desk (left: who supports you, the cabinet, laws, budget), the dossier pages added to
## World Affairs (demands and peace terms, pressure, sources and operations), and the desk of matters that wait (bottom).

const Panel_ := preload("res://scripts/zoom_panel.gd")
const UI := preload("res://scripts/ui_theme.gd")
const Budget := preload("res://scripts/budget.gd")
const PAGES := {"power": "Power", "cabinet": "Cabinet", "laws": "Laws", "budget": "Budget"}
const DOSSIER := {"talk": "Talk", "force": "Demand", "press": "Pressure", "reach": "Forces", "spy": "Secrets"}

var hud: Node
var world: Node
var desk: PanelContainer
var matters: PanelContainer
var page := "power"
var file := "talk"
var asked: Array = []        # the demands or terms ticked for the nation in the dossier
var asked_of := -1
var open_role := ""
var open_law := ""
var _matters_row: HBoxContainer
var _matters_was := ""

func _init(hud_node: Node) -> void:
	hud = hud_node
	world = hud.world
	desk = Panel_.new()
	desk.name = "GovernmentDesk"
	desk.width = 318.0
	desk.tier = 2
	desk.setup(hud, "The government", "cabinet")
	matters = PanelContainer.new()
	matters.name = "Matters"
	matters.visible = false
	matters.add_theme_stylebox_override("panel", UI.plate(Color(UI.PANEL_TOP, 0.95), Color(UI.PANEL_LOW, 0.95), UI.TRIM, 6.0, UI.LIFT, Color(0, 0, 0, 0), 0, 7))
	hud.add_child(matters)
	hud._windows.obstacles.append(matters)
	_matters_row = HBoxContainer.new()
	_matters_row.add_theme_constant_override("separation", 6)
	matters.add_child(_matters_row)

static func clock(seconds: float) -> String:
	return "%d:%02d" % [maxi(0, int(seconds)) / 60, maxi(0, int(seconds)) % 60]

# ---------------------------------------------------------------- the government desk

func sync_desk(top: float, bottom: float) -> void:
	var p: RefCounted = world.politics
	desk.title("The government")
	if not p.enabled:
		if desk.stale("off"): desk.label(desk.rows, "Politics are switched off in this match (New Game, Politics).", 13, UI.MUTED, true)
		desk.fit(top, bottom)
		return
	var s: Dictionary = p.state[0]
	var moods: Array = p.BLOCS.keys().map(func(b): return roundi(float(s.mood[b])))
	if desk.stale([page, moods, roundi(s.capital), int(world.standoffs.influence[0]), int(world.standoffs.credibility_of(0)), int(p.approval(0)), int(world.game_time) / 5, s.laws, s.budget, s.bill, open_role, open_law, s.ministers.keys().map(func(r): return [s.ministers[r].name, int(s.ministers[r].loyalty) / 5]), int(s.plot) / 5, s.rigged, s.delegate, world.ministers.said, int(float(s.next_vote) - world.game_time) / 10, roundi(p.budget_cost(0) * 10.0), [world.works.rate, roundi(world.works.owed(0) / 20.0), world.works.standing(0).size()] if world.works != null else []]):
		_figures(p, s)
		desk.tabs(desk.rows, PAGES.keys().map(func(k): return [k, PAGES[k], page == k, func(): page = k]))
		match page:
			"power": _power(p, s)
			"cabinet": _cabinet(p, s)
			"laws": _laws(p, s)
			"budget": _budget(p, s)
		desk.foot()
	desk.fit(top, bottom)

## What a government lives on, each figure with its name; a click says what it is made of (why_card.gd).
func _figures(p: RefCounted, s: Dictionary) -> void:
	var g: GridContainer = desk.grid(2)
	var list := [["approval", "Political support", "%d%%" % roundi(p.approval(0))], ["capital", "Political power", "%d" % roundi(s.capital)],
		["influence", "Influence", "%d" % roundi(world.standoffs.influence[0])], ["credibility", "Your word", "%d%%" % roundi(world.standoffs.credibility_of(0))]]
	if p.regime(0) != "autocracy": list.append(["election", "Next election", clock(float(s.next_vote) - world.game_time)])
	for f in list:
		var b: Button = desk.button(g, "%s  %s" % [f[1], f[2]], func(): hud.why(f[0], desk), "What %s is made of" % f[1].to_lower())
		b.name = "Figure_" + f[0]
		b.add_theme_font_override("font", UI.narrow())   # the word and its value must both fit half the desk
		b.icon = UI.icon({"approval": "approval"}.get(f[0], f[0]))
		b.expand_icon = true
		b.add_theme_constant_override("icon_max_width", 16)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT

func _power(p: RefCounted, s: Dictionary) -> void:
	desk.gauge("Support", p.approval(0), Color(0, 0, 0, 0), "Political support: the mood of every group below, by its weight")
	desk.pair("Regime", str(p.regime(0)).capitalize())
	if p.regime(0) != "autocracy":
		desk.pair("Election in", "%s, about %d%%" % [clock(float(s.next_vote) - world.game_time), roundi(p.vote_share(0))], desk.tone((p.vote_share(0) - 30.0) / 35.0), "Below 50% you lose the majority and part of your cabinet")
	if float(s.plot) > 20.0: desk.gauge("Coup plot", s.plot, UI.BAD, "Officers and ambitious ministers are talking. Please the army, change disloyal ministers, or declare an emergency.")
	desk.caption("Who holds you up")
	var ws: Dictionary = p.weights(0)
	var all := 0.0
	for b in ws: all += ws[b]
	var inside: Array = p.coalition(0)
	for b in p.BLOCS:
		var words: Array = p.BLOCS[b]
		var h: HBoxContainer = desk.line(desk.rows)
		h.tooltip_text = "%s want: %s.\nAt 70 and above: %s.\nBelow 25: %s.\n%s. Moving toward %d." % [words[0], words[1].to_lower(), words[2], words[3], "In your coalition" if b in inside else "Outside your coalition", roundi(p.want(0, b))]
		h.mouse_filter = Control.MOUSE_FILTER_PASS
		var name_label: Label = desk.label(h, words[0] + (" ●" if b in inside else ""), 13, UI.CREAM)
		name_label.custom_minimum_size.x = 118
		name_label.clip_text = true
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		desk.label(h, "%d%%" % roundi(ws[b] / all * 100.0), 11, UI.MUTED).custom_minimum_size.x = 26
		desk.bar(h, float(s.mood[b]) / 100.0, UI.BAD if s.mood[b] < p.ANGRY else (UI.GOOD if s.mood[b] >= p.HAPPY else UI.GOLD))
		var to: float = p.want(0, b)
		desk.label(h, "%d%s" % [roundi(s.mood[b]), "▲" if to > float(s.mood[b]) + 3.0 else ("▼" if to < float(s.mood[b]) - 3.0 else " ")], 12, UI.CREAM).custom_minimum_size.x = 30
		var favour: Button = desk.button(h, "+", func(): return p.court(b), "A favour: 12 political power, and they are friendlier for some minutes", "" if s.capital >= 12.0 else "Not enough political power")
		favour.size_flags_horizontal = Control.SIZE_SHRINK_END
		favour.custom_minimum_size = Vector2(24, 22)
	if p.regime(0) == "hybrid": desk.button(desk.rows, "Arrange the election", func(): return p.rig(), "15 political power: +15% of the vote. If it comes out, the citizens will not forgive it.", "It is arranged" if s.rigged else "")

func _cabinet(p: RefCounted, s: Dictionary) -> void:
	desk.label(desk.rows, "Each minister brings a bloc into the coalition, a skill, and their own ambitions.", 12, UI.MUTED, true)
	for role in p.MINISTERS:
		var m: Dictionary = s.ministers[role]
		var b: Button = desk.button(desk.rows, "%s · %s %s" % [p.MINISTERS[role][0], m.name, "★".repeat(int(m.skill))], func(): open_role = "" if open_role == role else role,
			"%s. Loyalty %d, ambition %d." % [p.BLOCS[m.bloc][0], roundi(m.loyalty), roundi(m.ambition)], "", open_role == role, UI.BAD if m.loyalty < 35.0 else UI.TEXT)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if open_role != role: continue
		desk.pair("Speaks for", p.BLOCS[m.bloc][0])
		desk.pair("Loyalty", "%d" % roundi(m.loyalty), desk.tone(m.loyalty / 100.0))
		desk.pair("Ambition", "%d" % roundi(m.ambition), UI.BAD if m.ambition > 65.0 else UI.CREAM)
		if world.ministers.WORK.has(role):
			var on: bool = p.delegated(role)
			desk.button(desk.rows, "Trusted with the daily work" if on else "Trust them with the daily work", func(): s.delegate[role] = not on, world.ministers.WORK[role] + ". Press again to take it back.", "", on)
			desk.label(desk.rows, world.ministers.WORK[role] + "." + (" Last: " + str(world.ministers.said[role]) + "." if on and world.ministers.said.has(role) else ""), 12, UI.MUTED, true)
		desk.label(desk.rows, "Replace with someone from (%d power):" % int(p.APPOINT_COST), 12, UI.MUTED)
		var g: GridContainer = desk.grid()
		for bloc in p.BLOCS: desk.button(g, p.BLOCS[bloc][0], func():
			open_role = ""
			return p.appoint(role, bloc), p.BLOCS[bloc][1], "" if s.capital >= p.APPOINT_COST else "Not enough political power")

func _laws(p: RefCounted, s: Dictionary) -> void:
	if not s.bill.is_empty():
		var b: Dictionary = s.bill
		desk.label(desk.rows, "Before parliament: %s, %s" % [p.LAWS[b.area][0], str(p.LAWS[b.area][1][int(b.option)][0]).to_lower()], 14, UI.BRIGHT, true)
		desk.pair("Readings", "%d for, %d against. 3 decide." % [int(b.passed), int(b.failed)])
		desk.gauge("The odds", p.odds(0, b.area, int(b.option), b.bought) * 100.0)
		var against: Array = p.BLOCS.keys().filter(func(x): return p.stance(0, x, b.area, int(b.option)) < 0.0 and not x in b.bought)
		if not against.is_empty():
			desk.label(desk.rows, "Bring them round (10 power each):", 12, UI.MUTED)
			var g: GridContainer = desk.grid()
			for x in against: desk.button(g, p.BLOCS[x][0], func(): return p.compromise(x), "", "" if s.capital >= 10.0 else "Not enough political power")
		var price := 12 if p.regime(0) == "autocracy" else 30
		desk.button(desk.rows, "Force it by decree (%d power)" % price, func(): return p.force(), "Law tonight. The citizens and the world take note.", "" if s.capital >= price else "Not enough political power", false, UI.BAD)
	for area in p.LAWS:
		var now: int = int(s.laws[area])
		var row: Button = desk.button(desk.rows, "%s: %s" % [p.LAWS[area][0], p.LAWS[area][1][now][0]], func(): open_law = "" if open_law == area else area, p.LAWS[area][1][now][3], "", open_law == area)
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if open_law != area: continue
		for o in range(3):
			if o == now: continue
			var words: Array = p.LAWS[area][1][o]
			var cost: float = p.bill_cost(0, area, o)
			var likes: Array = words[2].keys().filter(func(x): return words[2][x] > 0).map(func(x): return p.BLOCS[x][0])
			var hates: Array = words[2].keys().filter(func(x): return words[2][x] < 0).map(func(x): return p.BLOCS[x][0])
			desk.label(desk.rows, words[3], 12, UI.CREAM, true)
			desk.label(desk.rows, "For: %s. Against: %s." % [", ".join(PackedStringArray(likes)) if likes else "no one", ", ".join(PackedStringArray(hates)) if hates else "no one"], 12, UI.MUTED, true)
			desk.button(desk.rows, "Propose %s (%d power, %d%%)" % [str(words[0]).to_lower(), int(cost), roundi(p.odds(0, area, o) * 100.0)], func(): return p.propose(area, o), words[3], "Parliament is busy" if not s.bill.is_empty() else ("" if s.capital >= cost else "Not enough political power"))

func _budget(p: RefCounted, s: Dictionary) -> void:
	var cost: float = p.budget_cost(0)
	var left: float = Budget.net(world)
	desk.pair("Is left each second", preload("res://scripts/budget_panel.gd").dollars(left), UI.GOOD if left >= 0.0 else UI.BAD, "What the treasury really gains, after everything is paid")
	if absf(cost) > 0.05: desk.pair("These choices cost" if cost > 0.0 else "These choices save", "$%.1f" % absf(cost), UI.BAD if cost > 0.0 else UI.GOOD, "Against everything at normal")
	desk.button(desk.rows, "Open the full budget", func(): hud.open_works("budget"), "Where it comes from, where it goes, taxes and programmes")
	if float(s.debt) > 1.0: desk.pair("Debt", "$%d" % roundi(s.debt), UI.BAD, "Interest is paid every second; industrialists lose faith")
	for l in p.BUDGET:
		var words: Array = p.BUDGET[l]
		var step: int = int(s.budget[l])
		var h: HBoxContainer = desk.line(desk.rows)
		h.tooltip_text = "%s. Now: %s" % [words[3], Budget.effect(l, step).to_lower()]
		h.mouse_filter = Control.MOUSE_FILTER_PASS
		desk.label(h, words[0], 13, UI.CREAM).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for d in [-1, 1]:
			var b: Button = desk.button(h, "−" if d < 0 else "+", func(): p.set_budget(l, step + d), "", "" if absi(step + d) <= 2 else "That is the limit")
			b.size_flags_horizontal = Control.SIZE_SHRINK_END
			b.custom_minimum_size = Vector2(28, 24)
			if d < 0:
				var v: Label = desk.label(h, Budget.STEPS[step + 2], 12, UI.GOOD if step > 0 else (UI.BAD if step < 0 else UI.MUTED))
				v.custom_minimum_size.x = 74
				v.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var works: RefCounted = world.works
	if works != null and works.enabled():   # the great works of the nation (great_works.gd)
		if works.running(0) > 0.0: desk.pair("Running great works", "%.1f a second" % -works.running(0), UI.BAD, "Staff, power and repairs of what stands")
		if works.owed(0) > 0.0: desk.pair("Owed for great works", "$%d" % roundi(works.owed(0)), UI.BAD, "Paid back from the day each work stands: $%.1f a second now" % works.instalments(0))
		var h: HBoxContainer = desk.line(desk.rows)
		h.tooltip_text = "How much of the income is saved for great works, until you change it (Budget, N)."
		h.mouse_filter = Control.MOUSE_FILTER_PASS
		desk.label(h, "Great works", 13, UI.CREAM).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var at: int = maxi(0, works.RATES.find(works.rate))
		for d in [-1, 1]:
			var b: Button = desk.button(h, "−" if d < 0 else "+", func(): works.rate = works.RATES[at + d], "", "" if at + d >= 0 and at + d < works.RATES.size() else "That is the limit")
			b.size_flags_horizontal = Control.SIZE_SHRINK_END
			b.custom_minimum_size = Vector2(28, 24)
			if d < 0:
				var v: Label = desk.label(h, "%d%%" % roundi(works.rate * 100.0), 12, UI.GOOD if works.rate > 0.0 else UI.MUTED)
				v.custom_minimum_size.x = 50
				v.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

# ---------------------------------------------------------------- the dossier

## What the dossier's pages depend on, for World Affairs to know when to redraw.
func dossier_signature(id: int) -> String:
	if id <= 0: return ""
	var s: RefCounted = world.standoffs
	var out := "%s %s %d" % [file, asked, roundi(s.influence[0])]
	if file == "force": out += " %s %d %d" % [s.crisis.get("stage", ""), roundi(s.yield_chance() * 50.0) if not s.crisis.is_empty() else 0, roundi(s.score(0, id) / 2.0)] + str(s.crisis.get("sides", ""))
	if file == "press":
		var P := preload("res://scripts/faction_powers.gd")
		out += str(P.Policies.list(world).map(func(p): return [p.policy, p.by, p.at, P.Policies.words(world, p).get_slice(" in ", 0)]), ceili(P.ready_in(world, 0) / 5.0), world.diplomacy.at_war(0, id), world.diplomacy.allied(0, id))
	if file == "reach":
		var b: Dictionary = world.reach.blockade_of(id, 0)
		out += str(world.reach.base_with(id).size(), world.reach.base_blocked(id), roundi(world.reach.base_chance(id) * 20.0), world.joint.blocked(id), int(world.joint.of_ally(id).get("faith", -9.0)) / 3, world.reach.blockade_blocked(id), roundi(float(b.get("strength", -1.0)) * 20.0), world.diplomacy.allied(0, id))
	if file == "spy":
		out += str(world.rings.sources.get(id, {}).keys(), world.rings.placing.size(), world.rings.evidence.size(), world.espionage.ready_agents().size(), roundi(float(world.espionage.network.get(id, 0.0))), world.rings.running.map(func(r): return [r.op, r.stage]))
	return out

func tabs(card: Node, id: int) -> void:
	if asked_of != id:
		asked = []
		asked_of = id
	desk.tabs(card, DOSSIER.keys().map(func(k): return [{"talk": "talk", "force": "demand", "press": "pressure", "reach": "base", "spy": "secrets"}[k], DOSSIER[k], file == k, func():
		file = k
		world.world_view._signature = ""
		world.world_view._tick = 0.0]))

func _b(parent: Node, text: String, action: Callable, tip := "", reason := "", lit := false, colour := UI.TEXT) -> Button:
	return desk.button(parent, text, func():
		var answer = action.call()
		if answer is String and answer != "": world.world_view._say(answer)
		world.world_view._signature = ""
		world.world_view._tick = 0.0, tip, reason, lit, colour)

func _grid(card: Node) -> GridContainer:
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 5)
	g.add_theme_constant_override("v_separation", 5)
	card.add_child(g)
	return g

func dossier(card: Node, id: int) -> void:
	match file:
		"force": _peace(card, id) if world.diplomacy.at_war(0, id) else _demand(card, id)
		"press": _pressure(card, id)
		"reach": _reach(card, id)
		"spy": _secrets(card, id)

func _tick(card: Node, key: String, text: String, tip := "", reason := "") -> void:
	var on: bool = key in asked
	_b(card, ("☑ " if on else "☐ ") + text, func():
		if on: asked.erase(key)
		else: asked.append(key), tip, reason, on).alignment = HORIZONTAL_ALIGNMENT_LEFT

func _demand(card: Node, id: int) -> void:
	var s: RefCounted = world.standoffs
	var d: Node = world.diplomacy
	if not s.crisis.is_empty():
		_crisis(card)
		return
	desk.label(card, "A crisis: two minutes to gather friends and proof, forty-five seconds of silence, then they answer. A threat you do not mean costs your word.", 12, UI.MUTED, true)
	asked = asked.filter(func(k): return s.DEMANDS.has(k))
	for k in s.DEMANDS: _tick(card, k, s.DEMANDS[k][0])
	_b(card, "Open the crisis (10 influence)", func():
		var why: String = s.demand(id, asked)
		if why == "": asked = []
		return why, "", s.demand_blocked(id, asked), false, UI.BAD)
	var g := _grid(card)
	_b(g, "Guarantee it (%d)" % int(s.TOOLS.guarantee), func(): return s.guarantee(id), "Your public word that whoever attacks it answers to you, for fifteen minutes")
	_b(g, "Red line: war (%d)" % int(s.TOOLS.red_line), func(): return s.draw_line(id, "war"), "It must attack nobody. If it does and you stand by, your word is worth less.")
	_b(g, "Red line: border (%d)" % int(s.TOOLS.red_line), func(): return s.draw_line(id, "border"), "Its troops must keep off your land")

func _crisis(card: Node) -> void:
	var s: RefCounted = world.standoffs
	var d: Node = world.diplomacy
	var c: Dictionary = s.crisis
	desk.label(card, "%s against %s" % [_who(int(c.from)), _who(int(c.to)).to_lower() if int(c.to) == 0 else _who(int(c.to))], 15, UI.BRIGHT)
	desk.label(card, "Wanted: %s" % ", ".join(PackedStringArray(c.demands.map(func(k): return str(s.DEMANDS[k][0]).to_lower()))), 13, UI.TEXT, true)
	desk.label(card, "%s · %s left" % [{"manoeuvre": "Manoeuvre", "locked": "Positions locked", "decide": "Your decision"}.get(c.stage, ""), clock(float(c.until) - world.game_time)], 13, UI.GOLD, true)
	var h: HBoxContainer = desk.line(card)
	desk.label(h, "Will give way", 13, UI.MUTED)
	desk.bar(h, s.yield_chance(), UI.GOLD, 8.0)
	desk.label(h, "%d%%" % roundi(s.yield_chance() * 100.0), 13, UI.CREAM)
	if not s.involves(0):
		return
	var open: String = "" if c.stage == "manoeuvre" else "The positions are locked"
	var g := _grid(card)
	_b(g, "Move troops to border", func(): return s.mobilise(), "20 oil. Pressure everyone can see.", "Done" if c.moved else open)
	for e in world.rings.evidence.filter(func(x): return s.involves(int(x.on))).slice(0, 1): _b(g, "Publish the evidence", func(): return s.leak(e), "%s: %s" % [_who(int(e.on)), e.what], open)
	for i in range(1, d.n):
		if d.defeated(i) or s.involves(i): continue
		var side: String = s.side_of(i)
		if side != "":
			desk.label(card, "%s stands with %s" % [_who(i), "you" if side == s.side_of(0) else "them"], 12, UI.GOOD if side == s.side_of(0) else UI.BAD, true)
			continue
		var row: HBoxContainer = desk.line(card)
		desk.label(row, _who(i), 12, UI.CREAM).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_b(row, "Persuade (12)", func(): return s.court(i), "Influence", open)
		_b(row, "$400", func(): return s.court(i, true), "Promises of money work a little better", open)

func _who(id: int) -> String:
	return "You" if id == 0 else str(world.diplomacy.name_of(id))

func _peace(card: Node, id: int) -> void:
	var s: RefCounted = world.standoffs
	var points: float = s.score(0, id)
	desk.label(card, "The peace table. The war stands at %+d for you." % roundi(points), 13, UI.CREAM, true)
	asked = asked.filter(func(k): return s.TERMS.has(k))
	for k in s.TERMS:
		_tick(card, k, "%s (%+d)" % [s.TERMS[k][0], int(s.TERMS[k][1])], "What it costs in war score. Terms far beyond the score are refused, and bitter terms are remembered.")
	desk.label(card, "Asked: %d. They sign: %d%%" % [roundi(s.price(asked)), roundi(s.peace_chance(id, asked) * 100.0)], 13, UI.GOLD, true)
	_b(card, "Send the terms" if not asked.is_empty() else "Offer peace as things stand", func(): return s.offer(id, asked), "", "", false, UI.GOOD)

func _pressure(card: Node, id: int) -> void:
	var s: RefCounted = world.standoffs
	desk.label(card, "Influence %d. Its word is worth %d of 100." % [roundi(s.influence[0]), roundi(s.credibility_of(id))], 13, UI.CREAM, true)
	var have := func(cost: float) -> String: return "" if float(s.influence[0]) >= cost else "Not enough influence"
	var g := _grid(card)
	var out: bool = s.sanctioning(id)
	var shut: bool = s.sanctioning(id, "embargo")
	_b(g, "Lift sanctions" if out else "Sanctions (%d)" % int(s.TOOLS.sanction), func(): return s.sanction(id), "Its income falls 15% until you lift them", "" if out else have.call(s.TOOLS.sanction), out, UI.BAD)
	_b(g, "Lift controls" if shut else "Export controls (%d)" % int(s.TOOLS.embargo), func(): return s.embargo(id), "Its arms factories stop for 75 seconds, then work 25% slower until you lift them", "" if shut else have.call(s.TOOLS.embargo), shut, UI.BAD)
	_national_power(g, id)
	_b(g, "Lend $%d" % int(s.LOAN), func(): return s.lend(id), "Repaid with a quarter more in seven minutes. A debtor listens.")
	_b(g, "Arm its war ($350)", func(): return s.arm(id), "Weapons for somebody else's war with one of its enemies")
	_b(g, "United Nations", func(): hud.toggle_panel("un"))
	_b(g, "World market", func(): hud.toggle_panel("market"))
	var Policies := preload("res://scripts/national_policies.gd")
	var standing: Array = Policies.list(world).filter(func(p): return [p.by, p.at] in [[0, id], [id, 0]] or (p.at < 0 and p.by == id))
	if not standing.is_empty(): desk.label(card, "In force", 12, UI.GOLD)
	for p in standing:
		desk.label(card, "%s: %s: %s" % [_who(p.by), p.name, Policies.words(world, p, p.at if p.at >= 0 else 0)], 12, UI.CREAM if p.by == 0 else UI.BAD, true)
		if p.by != 0 and Policies.may_lift(p, 0): _b(card, "End it", func(): return Policies.lift(world, p.policy, p.by, p.at))

## Your nation's own power, used on this nation or lifted from it, and what stands between the two of you.
func _national_power(g: Node, id: int) -> void:
	var P := preload("res://scripts/faction_powers.gd")
	var power: Dictionary = P.power_of(world, 0)
	if power.is_empty() or not power.target: return
	var mine: String = P.identity(world, 0)
	if P.Policies.on(world, mine, 0, id):
		_b(g, "Lift: " + str(power.name), func(): return P.Policies.lift(world, mine, 0, id), str(power.desc), "", true, UI.GOLD)
	else:
		_b(g, str(power.name), func(): return P.use(world, 0, id), str(power.desc), P.blocked(world, 0, id), false, UI.GOLD)

## Troops where diplomacy sends them: a base on its soil, its army under your orders, your ships off its coast.
func _reach(card: Node, id: int) -> void:
	var r: RefCounted = world.reach
	var b: Dictionary = r.base_with(id)
	desk.label(card, "A base on its soil", 12, UI.GOLD)
	if b.is_empty():
		var why: String = r.base_blocked(id)
		_b(card, "Ask for a base (%d influence%s)" % [int(r.BASE_COST), ", %d%%" % roundi(r.base_chance(id) * 100.0) if why == "" else ""], func(): return r.ask_base(id),
			"Ground for your troops at $%.1f a second: lifts land there, troops heal, divisions are supplied, and its land is open to you. Its enemies resent it." % r.BASE_RENT, why)
	else:
		desk.label(card, "%s: $%.1f a second%s" % [b.name, r.BASE_RENT, ". They want you out" if float(b.warned) > 0.0 else ""], 13, UI.BAD if float(b.warned) > 0.0 else UI.CREAM, true)
		var g := _grid(card)
		_b(g, "Go there", func(): world.world_view.dive(b.at))
		_b(g, "Close it", func(): r.close_base(b, "%s is closed." % b.name))
	desk.label(card, "Joint command", 12, UI.GOLD)
	var d: Dictionary = world.joint.of_ally(id)
	if d.is_empty():
		_b(card, "Take command of its troops (%d influence)" % int(world.joint.COST), func(): return world.joint.ask(id), "Part of its army becomes one of your divisions. Beside yours it strikes 8% harder. Spend its men freely and it goes home.", world.joint.blocked(id))
	else:
		desk.label(card, "%s: %d units, faith in you %d" % [d.name, world.divisions.members(d).size(), roundi(d.faith)], 13, desk.tone((float(d.faith) - 20.0) / 60.0), true)
		var g := _grid(card)
		_b(g, "Show it", func():
			world.world_view.go_to(1)
			world.world_view.glide(world.divisions.centre(d))
			hud.zoom_ui.theatre.choose(d), "In the Region view, where it takes orders")
		_b(g, "Send it home", func(): world.joint.release(d, "%s goes back to its own command." % d.name))
		for foe in world.diplomacy.enemies_of(0):
			if foe != id and not world.diplomacy.at_war(id, foe): _b(g, "Join war on %s" % _who(foe), func(): return world.joint.join_war(id, foe), "Its troops fight only its own wars", "", false, UI.BAD)
	desk.label(card, "Blockade", 12, UI.GOLD)
	var c: Dictionary = r.blockade_of(id, 0)
	if c.is_empty():
		_b(card, "Close its sea (%s)" % ("war" if world.diplomacy.at_war(0, id) else "%d influence" % int(r.BLOCKADE_COST)), func(): return r.blockade(id),
			"Your warships go to its coast. Its sea trade stops and its income falls by up to 35%, more with every ship. It weighs in a crisis and at the peace table. Without cause the world disapproves, and it may answer with war.", r.blockade_blocked(id), false, UI.BAD)
	else:
		var h: HBoxContainer = desk.line(card)
		desk.label(h, "Hold on its ports", 13, UI.MUTED)
		desk.bar(h, c.strength, UI.GOLD, 8.0)
		desk.label(h, "%d%%" % roundi(c.strength * 100.0), 13, UI.CREAM)
		var g := _grid(card)
		_b(g, "Go there", func(): world.world_view.dive(c.at))
		_b(g, "Lift the blockade", func(): r.lift_blockade(c))

func _secrets(card: Node, id: int) -> void:
	var r: RefCounted = world.rings
	var spy: Node = world.espionage
	if not spy.has_agency():
		desk.label(card, "Build an Intelligence Agency to place sources and run operations.", 13, UI.MUTED, true)
		return
	desk.label(card, "Agents free: %d. Network here: %d." % [spy.ready_agents().size(), roundi(float(spy.network.get(id, 0.0)))], 13, UI.CREAM, true)
	desk.label(card, "Sources ($%d)" % int(r.PLACE_COST), 12, UI.GOLD)
	var g := _grid(card)
	for f in r.FIELDS:
		var on: bool = r.has_source(id, f)
		var working: bool = r.placing.any(func(p): return int(p.nation) == id and p.field == f)
		_b(g, ("● " if on else "") + r.FIELDS[f][0], func(): return r.place(id, f), r.FIELDS[f][2], "A source reports from here" if on else ("An agent is working on it" if working else ("No agent is free" if spy.ready_agents().is_empty() else "")), on)
	desk.label(card, "Operations, in three stages", 12, UI.GOLD)
	var o := _grid(card)
	for op in r.BIG:
		if not spy.ops().has(op): continue
		var def: Dictionary = spy.ops()[op]
		var why := "No agent is free" if spy.ready_agents().is_empty() else ""
		_b(o, "%s %d%%" % [def.name, roundi(spy.success_chance(op, id) * 100.0)], func(): return r.begin(op, id), str(def.get("desc", def.get("text", def.name))), why)
	for m in r.running.filter(func(x): return int(x.nation) == id): desk.label(card, "Under way: %s, stage %d of 3" % [spy.ops()[m.op].name, {"in": 1, "waiting": 2, "strike": 2, "out": 3}.get(m.stage, 1)], 12, UI.GOLD, true)
	for e in r.evidence.filter(func(x): return int(x.on) == id).slice(0, 2):
		desk.label(card, "Evidence: %s" % e.what, 12, UI.CREAM, true)
		var h: HBoxContainer = desk.line(card)
		_b(h, "To the UN", func(): return r.use(e, "un"))
		_b(h, "For money", func(): return r.use(e, "money"))

# ---------------------------------------------------------------- matters that wait

## [words, colour, what a click does, tip]
func waiting() -> Array:
	var out: Array = []
	var s: RefCounted = world.standoffs
	var p: RefCounted = world.politics
	if not s.crisis.is_empty():
		var other: int = int(s.crisis.from) if int(s.crisis.to) == 0 else int(s.crisis.to)
		out.append(["Crisis: %s and %s, %s" % [_who(int(s.crisis.from)), _who(int(s.crisis.to)), clock(float(s.crisis.until) - world.game_time)], UI.BAD, func(): _open(other, "force"), "Open the crisis"])
	for l in s.red_lines:
		if int(l.by) == 0 and l.get("crossed", false): out.append(["Red line crossed: %s, %s" % [_who(int(l.on)), clock(float(l.deadline) - world.game_time)], UI.BAD, func(): _open(int(l.on), "force"), "Answer by a crisis or by force"])
	if p.enabled:
		var g: Dictionary = p.state[0]
		if not g.bill.is_empty(): out.append(["Bill: %s, %d for %d against" % [p.LAWS[g.bill.area][0], int(g.bill.passed), int(g.bill.failed)], UI.GOLD, func(): _page("laws"), "Parliament votes every %d seconds" % int(p.READING)])
		if p.regime(0) != "autocracy" and float(g.next_vote) - world.game_time < 240.0: out.append(["Election in %s, about %d%%" % [clock(float(g.next_vote) - world.game_time), roundi(p.vote_share(0))], UI.GOLD, func(): _page("power"), "Who will vote for you"])
		if float(g.plot) > 45.0: out.append(["Talk of a coup: %d" % roundi(g.plot), UI.BAD, func(): _page("power"), "Please the army, or change ministers"])
		var low: Array = p.BLOCS.keys().filter(func(b): return float(g.mood[b]) < p.ANGRY)
		if not low.is_empty(): out.append(["%s: angry" % p.BLOCS[low[0]][0], UI.BAD, func(): _page("power"), p.BLOCS[low[0]][3]])
	if world.disputes != null:
		for i in range(1, world.diplomacy.n):
			if world.disputes.heat(0, i) >= world.disputes.TENSE and not world.diplomacy.at_war(0, i) and not s.involves(i): out.append(["%s is %s. %s" % [_who(i), "close to war with you" if world.disputes.heat(0, i) >= world.disputes.WAR else "angry with you", world.disputes.why(0, i)], UI.BAD if world.disputes.heat(0, i) >= world.disputes.WAR else UI.GOLD, func(): _open(i, "talk"), "A quarrel that can end in war. Settle it, or give way."])
	if world.operations != null:
		for o in world.operations.list:
			var foe: int = int(o.on) if int(o.by) == 0 else int(o.by)
			if 0 in [int(o.by), int(o.on)]: out.append([world.operations.line(o), UI.GOLD if int(o.by) == 0 else UI.BAD, func(): _open(foe, "talk"), "One aim, short of war"])
	if world.cells != null:
		for g in world.cells.groups:
			if int(g.host) == 0: out.append(["%s hides in your country" % ("The " + str(g.name).trim_prefix("the ")), UI.BAD, func(): world.world_view._say(world.cells.hunt(g)), "Hunt them: $%d" % int(world.cells.HUNT_COST)])
	for b in world.reach.blockades:
		if b.on == 0: out.append(["%s closes your sea: %d%%" % [_who(int(b.by)), roundi(b.strength * 100.0)], UI.BAD, func(): _open(int(b.by), "force"), "Your sea trade has stopped. Drive its ships off, or give way."])
		elif b.by == 0: out.append(["Blockade of %s: %d%%" % [_who(int(b.on)), roundi(b.strength * 100.0)], UI.GOLD if b.strength > 0.0 else UI.CREAM, func(): _open(int(b.on), "reach"), "More ships, more pressure"])
	for b in world.reach.bases:
		if b.owner == 0 and float(b.warned) > 0.0: out.append(["%s must close: %s" % [b.name, clock(float(b.warned) - world.game_time)], UI.BAD, func(): _open(int(b.host), "talk"), "Mend relations to keep it"])
	for r in world.rings.running:
		if r.get("asked", false) and str(r.stage) != "waiting": out.append(["Operation in %s waits" % _who(int(r.nation)), UI.GOLD, func(): _open(int(r.nation), "spy"), "It needs your word"])
	if not world.rings.evidence.is_empty():
		var e: Dictionary = world.rings.evidence[-1]
		out.append(["Evidence on %s" % _who(int(e.on)), UI.CREAM, func(): _open(int(e.on), "spy"), str(e.what).capitalize()])
	return out

func _page(which: String) -> void:
	page = which

func _open(id: int, which: String) -> void:
	file = which
	if world.world_view.picked != id and id > 0: world.world_view.pick_nation(id)

## Only as many matters as the screen has room for beside the minimap; the rest wait their turn.
func trim_matters(room: float) -> void:
	var kids: Array = _matters_row.get_children()
	for c in kids: c.visible = true
	for i in range(kids.size() - 1, 0, -1):
		if matters.get_combined_minimum_size().x <= room: break
		kids[i].visible = false

func sync_matters() -> void:
	var list := waiting().slice(0, 4)
	var sign := str(list.map(func(m): return m[0]))
	if sign == _matters_was or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT): return
	_matters_was = sign
	for c in _matters_row.get_children():
		_matters_row.remove_child(c)
		c.queue_free()
	if list.is_empty(): desk.label(_matters_row, "Nothing waits on your desk. Choose a nation for its dossier.", 13, UI.MUTED)
	for m in list:
		var b: Button = desk.button(_matters_row, m[0], m[2], m[3], "", false, UI.BRIGHT)
		b.clip_text = false
		b.custom_minimum_size.y = 46
		b.add_theme_font_size_override("font_size", 16)
		for state in ["normal", "hover"]:
			var look: StyleBoxFlat = UI.box(UI.KEY_LOW if state == "normal" else UI.KEY_TOP, m[1], 0, 2, 10.0)
			look.border_width_left = 4   # red for what will not wait
			b.add_theme_stylebox_override(state, look)

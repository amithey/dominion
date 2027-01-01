extends RefCounted
const UI := preload("res://scripts/ui_theme.gd")
## The side windows (hud.gd): Diplomacy, Intelligence, World market and
## Territory, redesigned.
## Each window has tabs along its top so nothing needs long scrolling:
##
## Diplomacy
##   Nations    one compact card per nation: the leader's portrait, name and
##              title, status tags, a relation gauge, whom they fight and whom
##              they stand with, and the actions (contact, declare war, call
##              an ally to war).
##   Relations  a chart of every nation against every other: war, alliance,
##              trade pact, non-aggression, or plain relations by colour.
##   Orders     the cabinet's standing orders for strikes short of war.
##
## Intelligence
##   Operations pick the target nation from coloured tabs, then an operation
##              from a list grouped by kind (each with cost and odds); the
##              chosen one opens in a briefing card with the Authorize button.
##   Agents     the service's agents and the missions under way.
##   Dossiers   what the service knows of each nation.
##   Reports    the latest reports.
##
## Gameplay calls are unchanged (diplomacy.gd, espionage.gd, engagement.gd);
## this only lays them out. Widgets come from hud.gd (_card, _row, _text,
## _button, _pill, _meter, _segments...).

const Gallery := preload("res://scripts/leader_gallery.gd")
const WAR := Color("e0574a")
const ALLY := Color("6fc46a")
const PACT := Color("d8b866")
const NAP := Color("6fa6d8")
const OP_GROUPS := [
	["Intelligence", ["openSources", "buildNetwork", "reconDossier", "counterSweep", "withdrawNetwork"]],
	["Economic warfare", ["stealFunds", "stealTech", "cyberAttack", "shipping"]],
	["Sabotage and subversion", ["sabotage", "influence", "proxyCell", "armRebels", "falseFlag"]],
	["Leadership", ["assassinate", "decapitationRaid"]],
]

var hud: Node
var diplomacy_tab := "nations"
var stats_metric := "overview"
var stats_hidden := {}
var intel_tab := "operations"
var defence_tab := "command"
var division_change := ""      # the division whose next commander is being chosen (divisions_panel.gd)
var ordnance_tab := "warheads"
var strike_target = null      # the enemy building the Missiles window is choosing a weapon for
var arsenal_country := ""
var arsenal_domain := "land"
var un_tab := "council"
var un_target := 1

func _init(owner: Node) -> void:
	hud = owner

## A row of tabs along the top of the window.
func _tabs(items: Array, selected: String, on_pick: Callable) -> void:
	var holder := HBoxContainer.new()
	holder.add_theme_constant_override("separation", 3)
	hud._side_rows.add_child(holder)
	for item in items:
		var b := Button.new()
		b.text = item[0]
		b.toggle_mode = true
		b.button_pressed = item[1] == selected
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 32
		b.add_theme_font_size_override("font_size", 15)
		var value: String = item[1]
		b.pressed.connect(func():
			on_pick.call(value)
			hud.refresh_side())
		holder.add_child(b)

# ---------------------------------------------------------------- diplomacy

func diplomacy() -> void:
	var d: Node = hud.world.diplomacy
	var wars := 0
	for id in range(1, d.n):
		if not d.defeated(id) and d.at_war(0, id):
			wars += 1
	_tabs([["Nations", "nations"], ["Relations", "world"], ["Blocs", "blocs"], ["Peace", "peace"], ["Statistics", "stats"], ["Orders", "orders"]], diplomacy_tab, func(v): diplomacy_tab = v)
	match diplomacy_tab:
		"world":
			_world_chart()
		"blocs":
			preload("res://scripts/peace_panel.gd").blocs(hud)
		"peace":
			preload("res://scripts/peace_panel.gd").peace(hud)
		"stats":
			preload("res://scripts/stats_view.gd").draw(self)
		"orders":
			hud._standing_orders()
		_:
			var line := "%d nations · %s" % [d.n - 1, ("at war with %d" % wars) if wars > 0 else "at peace with all"]
			hud._side_rows.add_child(hud._text(line, 13, hud.UI.MUTED))
			_power_card()
			for id in range(1, d.n):
				_nation_card(id)

func _portrait(id: int, size: float) -> Control:
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", hud.UI.box(Color("161a19"), hud._nation_colour(id), 2, 2, 6.0))
	frame.custom_minimum_size = Vector2(size, size)
	var leader: String = hud.world.espionage.person(id, "president")
	var path := Gallery.portrait(leader)
	if path != "":
		var pic := TextureRect.new()
		pic.texture = Gallery.face(leader, 1.0)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		pic.custom_minimum_size = Vector2(size - 6, size - 6)
		frame.add_child(pic)
	else:
		var initial: Label = hud._text(hud.world.diplomacy.name_of(id).substr(0, 1), int(size * 0.45), hud._nation_colour(id).lightened(0.4), true)
		initial.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		initial.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		frame.add_child(initial)
	frame.tooltip_text = leader
	return frame

func _nation_card(id: int) -> void:
	var d: Node = hud.world.diplomacy
	var card: VBoxContainer = hud._card(hud._nation_colour(id))
	var top: HBoxContainer = hud._row(card, 12)
	top.add_child(_portrait(id, 74))
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 4)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(info)
	var head: HBoxContainer = hud._row(info, 6)
	var name: Label = hud._text(d.name_of(id), 18, hud._nation_colour(id).lightened(0.4), true)
	name.add_theme_font_size_override("font_size", 18)
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(name)
	if d.defeated(id):
		hud._pill(head, "DEFEATED", hud.UI.MUTED)
		return
	var client: bool = hud.world.espionage.puppets.has(id)
	if client:
		var patron: int = int(hud.world.espionage.puppets[id].get("patron", 0))
		hud._pill(head, "US CLIENT STATE" if patron == 0 else "CLIENT OF %s" % d.name_of(patron), PACT)   # a puppet ruler (regime_change.gd)
	if d.at_war(0, id):
		hud._pill(head, "AT WAR", WAR)
	if d.allied(0, id) and not client:
		hud._pill(head, "ALLY", ALLY)
	if d.pact[0][id] and not client:
		hud._pill(head, "TRADE", PACT)
	if d.nap[0][id] and not client:
		hud._pill(head, "NON-AGGRESSION", NAP)
	if not (client or d.at_war(0, id) or d.allied(0, id) or d.pact[0][id] or d.nap[0][id]):
		hud._pill(head, "Peace", Color("9aa7ab"))
	info.add_child(hud._text(hud.world.espionage.person(id, "president"), 13, hud.UI.MUTED))
	var score: float = d.rel(0, id)
	var colour := Color("c0564a").lerp(Color("8a9396"), clampf((score + 100.0) / 100.0, 0.0, 1.0)) if score < 0.0 else Color("8a9396").lerp(Color("5fae63"), clampf(score / 100.0, 0.0, 1.0))
	hud._meter(info, score + 100.0, 200.0, colour, "%+d  ·  %s" % [int(score), hud._relation_word(score)])
	if hud.world.disputes != null and hud.world.disputes.enabled():   # its policies, and what is between you
		var Doctrine := preload("res://scripts/national_doctrine.gd")
		for row in [[Doctrine.of(hud.world, id), "Abroad"], [Doctrine.home(hud.world, id), "At home"]]:
			var policy: Label = hud._text("%s: %s. %s" % [row[1], row[0].name, row[0].words], 13, hud.UI.TEXT)
			policy.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			card.add_child(policy)
		if not d.at_war(0, id):
			var quarrel: Label = hud._text(hud.world.disputes.state_text(id), 13, hud.UI.BAD if hud.world.disputes.heat(0, id) >= hud.world.disputes.TENSE else hud.UI.MUTED)
			quarrel.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			card.add_child(quarrel)
			if hud.world.disputes.heat(0, id) >= 1.0:
				var settle: HBoxContainer = hud._row(card, 6)
				hud._button(settle, "Settle it (%d%%)" % roundi(hud.world.disputes.talks_chance(id) * 100.0), hud.world.disputes.talks.bind(id), hud.world.disputes.talks_blocked(id) == "", "good").tooltip_text = "Talks: %d influence. %s" % [int(hud.world.disputes.TALK_COST), hud.world.disputes.talks_blocked(id)]
				hud._button(settle, "Give way ($%d)" % int(hud.world.disputes.CONCESSION), hud.world.disputes.concede.bind(id), float(hud.world.economy.res.money) >= hud.world.disputes.CONCESSION)
	# Whom they fight and whom they stand with, among the other nations.
	var fights := PackedStringArray()
	var friends := PackedStringArray()
	for other in range(1, d.n):
		if other == id or d.defeated(other):
			continue
		if d.at_war(id, other):
			fights.append(d.name_of(other))
		elif d.allied(id, other):
			friends.append(d.name_of(other))
	var ties := PackedStringArray()
	if not fights.is_empty():
		ties.append("At war with " + ", ".join(fights))
	if not friends.is_empty():
		ties.append("Allied with " + ", ".join(friends))
	if not ties.is_empty():
		card.add_child(hud._text("   ·   ".join(ties), 13, hud.UI.TEXT))
	# Sanctions and other measures in force against it, and its crises (crisis.gd): what you did shows.
	for fx in preload("res://scripts/faction_powers.gd").effects_on(hud.world, id):
		var line: Label = hud._text(("You: " if int(fx[1]) == 0 else "") + str(fx[0]), 13, hud.UI.BAD)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		card.add_child(line)
	var C: RefCounted = hud.world.get("crisis")
	var published: Array = hud.world.stats.crises(id) if hud.world.stats != null else []   # (a rival's crises as published: a release late)
	if C != null and not published.is_empty():
		var names := PackedStringArray()
		for k in published: names.append(str(C.KINDS[k].title))
		var crises: Label = hud._text("In crisis: " + ", ".join(names), 13, Color(0.95, 0.72, 0.4))
		crises.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		card.add_child(crises)
	var actions: HBoxContainer = hud._row(card, 6)
	var contact: Button = hud._button(actions, "Contact", hud.open_diplomatic_contact.bind(id), true, "good")
	contact.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	contact.tooltip_text = "Open a channel to this government: proposals, firm language, trade."
	if not d.at_war(0, id) and hud.world.aid != null and hud.world.aid.enabled():
		hud._button(actions, "Aid", func(): hud.open_works("aid"), true).tooltip_text = "Money, weapons or rebuilding for this nation: Budget (N)."
	if not d.at_war(0, id):
		hud._button(actions, "Declare war", hud._declare.bind(id), true, "bad")
	var P := preload("res://scripts/faction_powers.gd")
	var power: Dictionary = P.power_of(hud.world, 0)
	if not power.is_empty() and power.target:
		var mine: String = P.identity(hud.world, 0)
		var on: bool = P.Policies.on(hud.world, mine, 0, id)   # in force: the same button lifts it
		var why: String = "" if on else P.blocked(hud.world, 0, id)
		var use_power := func() -> String:
			if on: P.Policies.lift(hud.world, mine, 0, id)
			else: P.use(hud.world, 0, id)
			return ""
		var use: Button = hud._button(actions, ("Lift: " if on else "") + str(power.name), use_power, why == "", "bad" if on else "good")
		use.tooltip_text = str(power.desc) + ("" if why == "" else "  (" + why + ")")
	if d.allied(0, id):
		for enemy in range(1, d.n):
			if d.at_war(0, enemy) and not d.at_war(id, enemy):
				hud._button(card, "Call them to war against %s" % d.name_of(enemy), d.request_joint_war.bind(id, enemy))
	preload("res://scripts/nation_profile_view.gd").append_to(card, str(hud.world.map.nations[id].get("id", "")), func(): hud._fit_window(hud._win_scroll.scroll_vertical))

## Your nation's political power (faction_powers.gd): what it does, when it is
## ready, and a button when it takes no target (the others are on each card).
func _power_card() -> void:
	var w: Node = hud.world
	var P := preload("res://scripts/faction_powers.gd")
	var p: Dictionary = P.power_of(w, 0)
	if p.is_empty():
		return
	var card: VBoxContainer = hud._card(hud.UI.GOLD)
	card.add_child(hud._text("Your nation: " + w.diplomacy.name_of(0), 13, hud.UI.MUTED))
	card.add_child(hud._text("National power: " + str(p.name), 16, hud.UI.CREAM, true))
	card.add_child(hud._text(str(p.desc), 13, hud.UI.TEXT))
	var wait: float = P.ready_in(w, 0)
	card.add_child(hud._text("Ready" if wait <= 0.0 else "Ready again in %d s" % int(ceilf(wait)), 13, hud.UI.GOOD if wait <= 0.0 else hud.UI.MUTED))
	if not p.target and not P.Policies.on(w, P.identity(w, 0), 0):
		var row: HBoxContainer = hud._row(card, 6)
		var why: String = P.blocked(w, 0)
		var button: Button = hud._button(row, "Use: " + str(p.name), func():
			P.use(w, 0)
			hud.refresh_side(), why == "", "good")
		button.tooltip_text = str(p.desc) + ("" if why == "" else " (" + why + ")")
		if why != "" and wait <= 0.0: card.add_child(hud._text(why, 13, hud.UI.MUTED))
	_policies(card)
	var active_until := 0.0
	for effect in w.power_effects:
		if not effect.has("policy") and int(effect.by) == 0 and str(effect.kind).begins_with("extra_") and effect.kind != "extra_food_aid":
			active_until = maxf(active_until, float(effect.until))
	if active_until > w.game_time:
		card.add_child(hud._text("Effect active for up to %d s" % ceili(active_until - w.game_time), 13, hud.UI.GOOD))
	if w.power_effects.any(func(e): return e.kind == "extra_food_aid" and int(e.by) == 0 and float(e.until) > w.game_time):
		card.add_child(hud._text("Food aid shipment in transit", 13, hud.UI.GOOD))
	# Your own strengths and weaknesses, in the same disclosure as the rivals' cards.
	preload("res://scripts/nation_profile_view.gd").append_to(card, preload("res://scripts/national_profile.gd").id_of(w, 0), func(): hud._fit_window(hud._win_scroll.scroll_vertical))

## The policies that stand: yours, each with the button that lifts it, and what others hold against you.
func _policies(card: VBoxContainer) -> void:
	var w: Node = hud.world
	var Policies := preload("res://scripts/national_policies.gd")
	var all: Array = Policies.list(w)
	for own in [true, false]:
		var some: Array = all.filter(func(p): return p.by == 0 if own else p.by != 0 and (p.at == 0 or p.policy == "gold"))
		if some.is_empty(): continue
		card.add_child(hud._text("In force until you lift it" if own else "In force on you", 13, hud.UI.GOLD))
		for p in some:
			var row: HBoxContainer = hud._row(card, 6)
			var who: String = "" if own and p.at < 0 else w.diplomacy.name_of(p.at if own else p.by) + ": "
			var line: Label = hud._text("%s%s, %s" % [who, p.name, Policies.words(w, p, 0 if p.at < 0 else p.at)], 13, hud.UI.TEXT if own else hud.UI.BAD)
			line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(line)
			if Policies.may_lift(p, 0):
				hud._button(row, "Lift" if Policies.against(p) else "End", func() -> String:
					Policies.lift(w, p.policy, p.by, p.at)
					return "", true, "bad")

## Every nation against every other, you included: one square per pair.
func _world_chart() -> void:
	var d: Node = hud.world.diplomacy
	var card: VBoxContainer = hud._card()
	card.add_child(hud._text("Who stands where", 16, hud.UI.CREAM, true))
	var ids: Array = range(0, d.n).filter(func(i): return not d.defeated(i))
	var cell := 44.0
	var label_w := 150.0
	var chart := Control.new()
	chart.custom_minimum_size = Vector2(label_w + cell * ids.size() + 4, 30 + cell * ids.size() + 4)
	card.add_child(chart)
	var font: Font = hud.UI.font(500)
	chart.draw.connect(func():
		for r in range(ids.size()):
			var a: int = ids[r]
			var who: String = "You" if a == 0 else d.name_of(a)
			chart.draw_string(font, Vector2(0, 30 + cell * r + cell * 0.62), who, HORIZONTAL_ALIGNMENT_LEFT, label_w - 8, 14, hud._nation_colour(a).lightened(0.35))
			for c in range(ids.size()):
				var b: int = ids[c]
				var box := Rect2(label_w + cell * c + 2, 30 + cell * r + 2, cell - 4, cell - 4)
				if r == 0:
					chart.draw_rect(Rect2(label_w + cell * c + 2, 4, cell - 4, 20), hud._nation_colour(b))
				if a == b:
					chart.draw_rect(box, Color("161a19"))
					continue
				var fill: Color
				var mark := ""
				if d.at_war(a, b):
					fill = WAR
					mark = "W"
				elif d.allied(a, b):
					fill = ALLY
					mark = "A"
				elif d.pact[a][b]:
					fill = PACT
					mark = "T"
				elif d.nap[a][b]:
					fill = NAP
					mark = "N"
				else:
					var s: float = d.rel(a, b)
					fill = Color("8a9396").lerp(Color("c0564a") if s < 0.0 else Color("5fae63"), clampf(absf(s) / 100.0, 0.0, 1.0) * 0.8)
					fill = fill.darkened(0.35)
				chart.draw_rect(box, fill)
				chart.draw_rect(box, Color(0, 0, 0, 0.5), false, 1.0)
				if mark != "":
					chart.draw_string(font, box.position + Vector2(0, cell * 0.64), mark, HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 16, Color(0.055, 0.095, 0.100)))
	var legend: HBoxContainer = hud._row(card, 8)
	hud._pill(legend, "W  war", WAR)
	hud._pill(legend, "A  alliance", ALLY)
	hud._pill(legend, "T  trade pact", PACT)
	hud._pill(legend, "N  non-aggression", NAP)
	card.add_child(hud._text("Other squares: relations, from red (hostile) through grey to green (friendly).", 12, hud.UI.MUTED))

# ---------------------------------------------------------------- intelligence

func intel() -> void:
	var e: Node = hud.world.espionage
	var d: Node = hud.world.diplomacy
	hud._intel_progress.clear()
	var ready: int = e.ready_agents().size()
	var busy: int = e.missions.size()
	_tabs(hud.openings.tabs([["Operations", "operations"], ["Agents (%d)" % e.agents.size(), "agents"], ["Dossiers", "dossiers"], ["Reports", "reports"], ["Space", "space"]], {"space": "space"}, intel_tab), intel_tab, func(v): intel_tab = v)
	_opens_later({"space": "space"})
	if intel_tab == "space":
		_space(d)
		return
	var status := PackedStringArray(["%d ready" % ready, "%d on missions" % busy])
	if e.security_until > e.clock:
		status.append("security review %ds" % ceili(e.security_until - e.clock))
	if e.scandal_until > e.clock:
		status.append("scandal $2 a second for %ds" % ceili(e.scandal_until - e.clock))
	hud._side_rows.add_child(hud._text("  ·  ".join(status), 13, hud.UI.MUTED))
	if not e.has_agency():
		hud._side_rows.add_child(hud._text("Build an Intelligence Agency (Civic & research) to recruit agents. Rival services already work against you.", 13, hud.UI.BAD))
	match intel_tab:
		"agents":
			_agents(e, d)
		"dossiers":
			_dossiers(e, d)
		"reports":
			_reports(e)
		_:
			_operations(e, d)

## The space tab (space.gd): your satellites, launches, what you watch from
## orbit, the debris, and the anti-satellite missile.
func _space(d: Node) -> void:
	var s = hud.world.space
	if s == null:
		return
	var card: VBoxContainer = hud._card(hud.UI.GOLD)
	card.add_child(hud._text("In orbit: %d satellite%s" % [s.total(0), "" if s.total(0) == 1 else "s"], 17, hud.UI.CREAM, true))
	var summary := PackedStringArray()
	for kind in s.KINDS:
		summary.append("%s %d" % [kind.capitalize(), s.count(0, kind)])
	card.add_child(hud._text("  ·  ".join(summary), 13, hud.UI.TEXT))
	var effects := PackedStringArray()
	if s.count(0, "recon") > 0:
		effects.append("an imaging pass over %s every %ds" % [d.name_of(int(s.watch.get(0, -1))) if int(s.watch.get(0, -1)) >= 0 else "no one", int(s.PASS_SECONDS / s.count(0, "recon"))])
	var nav: float = s.nav_factor(0)
	if nav > 1.0: effects.append("guided weapons +10% accuracy")
	elif nav < 1.0: effects.append("GPS denied: guided weapons -10% accuracy")
	if s.jam_factor(0) < 1.0: effects.append("drones half as easily jammed")
	if s.count(0, "warning") > 0: effects.append("+%d%% missile interception" % (5 * mini(s.count(0, "warning"), 2)))
	var fx: Label = hud._text("Now: " + ("; ".join(effects) if not effects.is_empty() else "nothing in orbit works for you yet."), 13, hud.UI.MUTED)
	fx.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fx.custom_minimum_size.x = 460
	card.add_child(fx)
	if s.debris > 0.0:
		hud._meter(card, s.debris, 100.0, hud.UI.BAD, "Debris in orbit %d: each satellite has a %.1f%% chance in 30 s of being struck" % [int(s.debris), s.debris / 10.0])
	# Launches.
	var pad: VBoxContainer = hud._card()
	pad.add_child(hud._text("Launch", 15, hud.UI.CREAM, true))
	var how := "From your Missile Silo." if s.ident(0) in s.LAUNCHERS else "Your nation has no launcher of its own: launches are bought abroad at +50%."
	pad.add_child(hud._text(how, 12, hud.UI.MUTED))
	var help := {"recon": "Sees the watched nation's towns through the fog",
		"nav": "Two or more: guided weapons +10% accuracy",
		"comms": "Two or more: drones half as easily jammed",
		"warning": "+5% missile interception each (up to two)"}
	for kind in s.KINDS:
		var row: HBoxContainer = hud._row(pad)
		var why: String = s.launch_blocked(kind)
		var k: String = kind
		var b: Button = hud._button(row, "%s  (%s)" % [s.NAMES[kind], hud.cost_text(s.price(kind))], func(): return s.launch(k), why == "", "good")
		b.tooltip_text = help[kind] + ("" if why == "" else "
" + why)
		b.custom_minimum_size = Vector2(330, 34)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var note: Label = hud._text(why if why != "" else help[kind], 12, hud.UI.BAD if why != "" else hud.UI.MUTED)
		note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(note)
	# What the recon satellites watch.
	var targets := _targets(d)
	if not targets.is_empty() and s.count(0, "recon") > 0:
		var wr: HBoxContainer = hud._row(pad)
		wr.add_child(hud._text("Watch", 14, hud.UI.MUTED))
		var items := []
		for id in targets: items.append([d.name_of(id), id])
		hud._choice(wr, items, int(s.watch.get(0, targets[0])), func(v):
			s.watch[0] = int(v)
			hud.refresh_side())
	# Rivals in orbit, and the anti-satellite missile.
	var foes: VBoxContainer = hud._card(hud.UI.BAD)
	foes.add_child(hud._text("Rivals in orbit", 15, hud.UI.CREAM, true))
	for id in targets:
		var row: HBoxContainer = hud._row(foes)
		var lab: Label = hud._text("%s: %d satellites%s" % [d.name_of(id), s.total(id), "  (watching you)" if int(s.watch.get(id, -1)) == 0 and s.count(id, "recon") > 0 else ""], 13, hud._nation_colour(id).lightened(0.35))
		lab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lab)
		var why: String = s.asat_blocked(id)
		var target: int = id
		if s.can_jam(0):
			var why_j: String = s.jam_blocked(id)
			var jb: Button = hud._button(row, "Jam ($%d)" % int(s.JAM_COST), func(): return s.jam(0, target), why_j == "")
			jb.tooltip_text = (why_j + "\n" if why_j != "" else "") + "Jam its satellites for 2 minutes. Nothing is destroyed and it is no act of war, but it is resented (-8)."
		var b: Button = hud._button(row, "Anti-satellite missile ($%d)" % int(s.ASAT_COST), func(): return s.fire_asat(0, target), why == "", "bad")
		b.tooltip_text = (why + "
" if why != "" else "") + "85% to destroy one satellite. An act of war; every other nation thinks less of you, and the debris threatens everyone's satellites, yours too."
	if preload("res://scripts/cbrn_data.gd").has(hud.world, 0, "nuclearAsat"):
		var why_n: String = s.orbital_nuke_blocked()
		var nb: Button = hud._button(foes, "Nuclear detonation in orbit ($%d)" % int(s.ORBITAL_NUKE_COST), func(): return s.orbital_nuke(0), why_n == "", "bad")
		nb.tooltip_text = (why_n + "
" if why_n != "" else "") + "Destroys about 70% of all satellites in orbit, yours too, and fills the orbit with debris. A nuclear detonation (DEFCON 1) and a breach of the Outer Space Treaty."

func _targets(d: Node) -> Array:
	var out := []
	for i in range(1, d.n):
		if not d.defeated(i):
			out.append(i)
	return out

func _operations(e: Node, d: Node) -> void:
	var nations := _targets(d)
	if nations.is_empty():
		return
	if not hud.spy_target in nations:
		hud.spy_target = nations[0]
	# The target: one tab per nation in its colour, with the network there.
	var pick: HBoxContainer = hud._row(hud._side_rows, 4)
	for id in nations:
		var b := Button.new()
		b.text = "%s  %d" % [d.name_of(id), int(e.network.get(id, 0.0))]
		b.tooltip_text = "Network %d · intelligence %d · heat %d" % [int(e.network.get(id, 0.0)), int(e.intel.get(id, 0.0)), int(e.heat.get(id, 0.0))]
		b.toggle_mode = true
		b.button_pressed = id == hud.spy_target
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 15)
		b.add_theme_color_override("font_color", hud._nation_colour(id).lightened(0.35))
		b.add_theme_color_override("font_pressed_color", hud._nation_colour(id).lightened(0.6))
		for state in ["pressed", "hover_pressed"]:
			b.add_theme_stylebox_override(state, hud.UI.box(Color("46504f"), hud._nation_colour(id).lightened(0.2), 2, 2, 9.0))
		var target: int = id
		b.pressed.connect(func():
			hud.spy_target = target
			hud.refresh_side())
		pick.add_child(b)
	var agent_bonus := 0.0
	if not e.ready_agents().is_empty():
		agent_bonus = (int(e.ready_agents()[0].skill) - 1) * float(e.cfg.skillBonus)
	# The chosen operation's briefing.
	var ops: Dictionary = e.ops()
	if not ops.has(hud.spy_op):
		hud.spy_op = ops.keys()[0]
	var op: Dictionary = ops[hud.spy_op]
	var needs_person: bool = op.get("needsPerson", false)
	var brief: VBoxContainer = hud._card(hud._nation_colour(hud.spy_target))
	var bh: HBoxContainer = hud._row(brief)
	var title: Label = hud._text("%s  →  %s" % [op.name, d.name_of(hud.spy_target)], 17, hud.UI.CREAM, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bh.add_child(title)
	var ready_n: int = e.ready_agents().size()
	hud.spy_team = clampi(hud.spy_team, 1, maxi(1, mini(e.MAX_TEAM, ready_n)))
	var team: int = hud.spy_team
	var chance := clampf(e.success_chance(hud.spy_op, hud.spy_target, team) + agent_bonus, 0.05, 0.97)
	hud._meter(brief, chance, 1.0, hud.UI.GOLD, "Success %d%%   ·   exposure risk %d%%" % [roundi(chance * 100), roundi(e.exposure_chance(hud.spy_op, hud.spy_target, team) * 100)])
	var detail: Label = hud._text(op.desc, 13, hud.UI.TEXT)
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.custom_minimum_size.x = 460
	brief.add_child(detail)
	if needs_person:
		var people := []
		for role in e.cfg.targets:
			people.append(["%s: %s" % [e.cfg.targets[role].label, e.person(hud.spy_target, role)], role])
		var pr: HBoxContainer = hud._row(brief)
		pr.add_child(hud._text("Target", 14, hud.UI.MUTED))
		hud._choice(pr, people, hud.spy_role, func(v):
			hud.spy_role = v
			hud.refresh_side())
		brief.add_child(hud._text(e.role_effect(hud.spy_role), 12, hud.UI.MUTED))
	brief.add_child(hud._text("$%d  ·  prepare %ds  ·  cooldown %ds  ·  needs intel %d" % [e.team_cost(hud.spy_op, team), int(e.team_duration(hud.spy_op, team)), e.PROGRAMS[hud.spy_op][1], e.PROGRAMS[hud.spy_op][3]], 13, hud.GOLD))
	# The team: more agents on one operation raise the odds and shorten the preparation, and cost more, leave more
	# tracks and put every one of them at risk.
	# Each agent can take a job of its own: choose who goes (or the best one ready).
	var pick_row: HBoxContainer = hud._row(brief, 6)
	pick_row.add_child(hud._text("Send", 14, hud.UI.MUTED))
	var chooser := OptionButton.new()
	chooser.focus_mode = Control.FOCUS_NONE
	chooser.add_theme_font_size_override("font_size", 15)
	chooser.add_item("The best agent ready", 0)
	var chosen_index := 0
	for a in e.ready_agents():
		chooser.add_item("%s  %s" % [a.name, "★".repeat(int(a.skill))], int(a.id) + 1)
		if int(a.id) == int(hud.spy_agent):
			chosen_index = chooser.item_count - 1
	chooser.select(chosen_index)
	if chosen_index == 0:
		hud.spy_agent = -1
	chooser.item_selected.connect(func(index: int):
		hud.spy_agent = int(chooser.get_item_id(index)) - 1
		hud.refresh_side())
	chooser.tooltip_text = "Pick the agent for this job. The others stay free for jobs of their own, even against the same nation (up to three at once)."
	pick_row.add_child(chooser)
	var team_row: HBoxContainer = hud._row(brief, 6)
	team_row.add_child(hud._text("Agents on it", 14, hud.UI.MUTED))
	var on_fewer := func():
		hud.spy_team = maxi(1, hud.spy_team - 1)
		hud.refresh_side()
		return ""
	var fewer: Button = hud._button(team_row, "−", on_fewer, team > 1)
	fewer.custom_minimum_size.x = 34
	team_row.add_child(hud._text("%d of %d ready" % [team, ready_n] if ready_n > 0 else "none ready", 14, hud.UI.CREAM, true))
	var on_more := func():
		hud.spy_team = mini(e.MAX_TEAM, hud.spy_team + 1)
		hud.refresh_side()
		return ""
	var more: Button = hud._button(team_row, "+", on_more, team < mini(e.MAX_TEAM, ready_n))
	more.custom_minimum_size.x = 34
	more.tooltip_text = "Up to %d agents. Each extra one improves the odds and speed, and costs 25%% more. Risk of exposure rises; a failure can lose them all." % e.MAX_TEAM
	if team > 1:
		brief.add_child(hud._text("A team of %d: +%d points of success, %d%% shorter preparation, intelligence and network gains +%d%%, exposure risk x%.2f." % [team, roundi(e.team_bonus(team) * 100.0), roundi((1.0 - e.team_duration(hud.spy_op, team) / float(e.PROGRAMS[hud.spy_op][0])) * 100.0), roundi(e.TEAM_YIELD * (team - 1) * 100.0), 1.0 + e.TEAM_EXPOSURE * (team - 1)], 12, hud.UI.MUTED))
	var reason: String = e.blocked_reason(hud.spy_op, hud.spy_target, hud.spy_role if needs_person else "", hud.spy_agent, team)
	if reason != "":
		brief.add_child(hud._text(reason, 13, hud.UI.BAD))
	var go: Button = hud._button(brief, "Authorize operation" if team == 1 else "Authorize operation (team of %d)" % team, func(): return e.run(hud.spy_op, hud.spy_target, hud.spy_role if needs_person else "", hud.spy_agent, -1.0, team), reason == "", "good")
	go.custom_minimum_size.y = 36
	# Standing orders: agents keep growing the network here and refreshing its
	# dossier on their own, one job at a time (espionage._standing_orders).
	var standing := CheckButton.new()
	standing.name = "StandingOrders"
	standing.text = "Standing orders on %s: grow the network to 60 and keep the dossier fresh ($160-180 a job)" % d.name_of(hud.spy_target)
	standing.button_pressed = e.standing.has(hud.spy_target)
	standing.focus_mode = Control.FOCUS_NONE
	standing.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	standing.add_theme_font_size_override("font_size", 15)
	var who: int = hud.spy_target
	standing.toggled.connect(func(on: bool):
		if on: e.standing[who] = true
		else: e.standing.erase(who)
		hud.notice("Standing orders on %s %s." % [d.name_of(who), "issued: your agents take the next job each time one is free" if on else "withdrawn"]))
	brief.add_child(standing)
	# Every operation, grouped, with its cost and odds against this target.
	var listed := {}
	for group in OP_GROUPS:
		var keys: Array = group[1].filter(func(k): return ops.has(k))
		if keys.is_empty():
			continue
		hud._heading(group[0])
		for key in keys:
			listed[key] = true
			_op_row(e, key, agent_bonus)
	var rest: Array = ops.keys().filter(func(k): return not listed.has(k))
	if not rest.is_empty():
		hud._heading("Other")
		for key in rest:
			_op_row(e, key, agent_bonus)

func _op_row(e: Node, key: String, agent_bonus: float) -> void:
	var op: Dictionary = e.ops()[key]
	var b := Button.new()
	b.theme_type_variation = "RowButton"
	b.toggle_mode = true
	b.button_pressed = key == hud.spy_op
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 38)
	b.tooltip_text = op.desc
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 10
	row.offset_right = -10
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(row)
	var why: String = e.blocked_reason(key, hud.spy_target, hud.spy_role, -1, hud.spy_team)
	var name: Label = hud._text(op.name, 14, hud.UI.CREAM if why == "" else hud.UI.MUTED)
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(name)
	var chance := clampf(e.success_chance(key, hud.spy_target, hud.spy_team) + agent_bonus, 0.05, 0.97)
	var odds: Label = hud._text("%d%%" % roundi(chance * 100), 13, Color("8fd18a") if chance >= 0.6 else (hud.GOLD if chance >= 0.35 else Color("e8836f")))
	odds.custom_minimum_size.x = 44
	odds.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(odds)
	var cost: Label = hud._text("$%d" % e.team_cost(key, hud.spy_team), 13, hud.GOLD)
	cost.custom_minimum_size.x = 56
	cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	cost.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(cost)
	b.pressed.connect(func():
		hud.spy_op = key
		hud.refresh_side())
	hud._side_rows.add_child(b)

func _agents(e: Node, d: Node) -> void:
	var service: VBoxContainer = hud._card()
	var head: HBoxContainer = hud._row(service)
	var st: Label = hud._text("Field agents", 16, hud.UI.CREAM, true)
	st.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(st)
	hud._button(head, "Recruit agent ($%d)" % e.recruit_cost(), e.recruit, e.has_agency(), "good")
	if e.agents.is_empty():
		service.add_child(hud._text("No agents yet.", 13, hud.UI.MUTED))
	for a in e.agents:
		var row: HBoxContainer = hud._row(service, 8)
		var badge: Label = hud._text(str(a.name).substr(0, 1), 16, hud.GOLD, true)
		badge.custom_minimum_size = Vector2(26, 0)
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		row.add_child(badge)
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 0)
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(col)
		col.add_child(hud._text("%s   %s" % [a.name, "★".repeat(int(a.skill)) + "☆".repeat(5 - int(a.skill))], 14, hud.UI.CREAM))
		col.add_child(hud._text("%s  ·  %d operations" % [e.rank(a), a.ops], 12, hud.UI.MUTED))
		if a.status == "captured":
			hud._pill(row, "CAPTURED by %s" % d.name_of(int(a.captured_by)), WAR)
			hud._button(row, "Ransom $%d" % int(e.cfg.ransom), e.ransom.bind(a.id))
		elif a.status == "ready":
			hud._pill(row, "READY", ALLY)
			var agent_id: int = int(a.id)
			var on_send := func():
				var role: String = hud.spy_role if e.ops().get(hud.spy_op, {}).get("needsPerson", false) else ""
				return e.run(hud.spy_op, hud.spy_target, role, agent_id)
			var send: Button = hud._button(row, "Send on the chosen operation", on_send, e.blocked_reason(hud.spy_op, hud.spy_target, "", agent_id) == "")
			send.tooltip_text = "Sends this agent alone on the operation and nation chosen in Operations (%s, %s)." % [e.ops().get(hud.spy_op, {}).get("name", hud.spy_op), hud.world.diplomacy.name_of(hud.spy_target)]
		else:
			hud._pill(row, ("RECOVERY %ds" % ceili(float(a.get("ready_at", e.clock)) - e.clock)) if a.status == "recovering" else str(a.status).to_upper(), hud.GOLD)
	if not e.missions.is_empty():
		hud._heading("Missions under way")
	for mission in e.missions:
		var card: VBoxContainer = hud._card(hud._nation_colour(int(mission.nation)))
		var remaining := maxi(0, ceili(float(mission.ends) - e.clock))
		var duration: float = float(mission.ends) - float(mission.started)
		var progress := 1.0 - float(remaining) / duration
		var title: String = "%s · %s%s" % [e.ops()[mission.op].name, d.name_of(int(mission.nation)), (" · team of %d" % e.mission_agents(mission).size()) if e.mission_agents(mission).size() > 1 else ""]
		var meter: Control = hud._meter(card, progress, 1.0, hud.UI.GOLD, "%s · %ds" % [title, remaining])
		hud._intel_progress.append({"bar": meter.get_child(1), "label": meter.get_child(0), "ends": mission.ends, "duration": duration, "title": title})
		hud._button(card, "Recall the team" if e.mission_agents(mission).size() > 1 else "Recall the agent", e.cancel_mission.bind(int(mission.agent)), true, "bad")
	for nation in e.proxies:
		var proxy: Dictionary = e.proxies[nation]
		var card: VBoxContainer = hud._card(hud._nation_colour(int(nation)))
		card.add_child(hud._text("Local partner in %s: strength %d · autonomy %d · $3 a second" % [d.name_of(int(nation)), proxy.strength, proxy.autonomy], 13, hud.GOLD))
		hud._button(card, "End partner funding", e.end_proxy.bind(int(nation)), true, "bad")

func _dossiers(e: Node, d: Node) -> void:
	for id in _targets(d):
		var level: float = e.intel.get(id, 0.0)
		var card: VBoxContainer = hud._card(hud._nation_colour(id))
		var top: HBoxContainer = hud._row(card, 12)
		top.add_child(_portrait(id, 56))
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(col)
		col.add_child(hud._text(d.name_of(id), 16, hud._nation_colour(id).lightened(0.4), true))
		hud._meter(col, level, 100.0, Color("6fa6d8"), "Intelligence %d  ·  network %d  ·  heat %d" % [int(level), int(e.network.get(id, 0.0)), int(e.heat.get(id, 0.0))])
		var tiers := PackedStringArray()
		for t in e.INTEL_TIERS:
			tiers.append(("✓ " if level >= float(t[0]) else "· ") + str(t[1]))
		card.add_child(hud._text("   ".join(tiers), 11, hud.UI.MUTED))
		var assessment: Label = hud._text(e.dossier_text(id), 13, hud.UI.TEXT)
		assessment.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		assessment.custom_minimum_size.x = 460
		card.add_child(assessment)
		var impact: String = e.impact_text(id)
		if impact != "":
			card.add_child(hud._text(impact, 13, hud.GOLD))

func _reports(e: Node) -> void:
	if e.reports.is_empty():
		hud._side_rows.add_child(hud._text("No reports yet.", 13, hud.UI.MUTED))
		return
	for r in e.reports.slice(0, 12):
		var card: VBoxContainer = hud._card(hud._nation_colour(int(r.get("nation", 0))) if int(r.get("nation", 0)) > 0 else Color(0, 0, 0, 0))
		var head: HBoxContainer = hud._row(card)
		var when: Label = hud._text("%ds ago" % maxi(0, int(e.clock - float(r.t))), 12, hud.UI.MUTED)
		head.add_child(when)
		var text: Label = hud._text(str(r.text), 13, hud.UI.TEXT)
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.custom_minimum_size.x = 460
		card.add_child(text)

# ---------------------------------------------------------------- world market
## World market tabs: Exchange (the selected commodity's chart and the deal
## desk over a list of every commodity) and Trade routes (the fleet, each
## route with its voyage, and a form for a new one).

var market_tab := "exchange"
var market_res := "oil"
const UP := Color("8fd18a")
const DOWN := Color("e8836f")

func market() -> void:
	var m: Node = hud.world.market
	hud._side_rows.add_child(hud._text(preload("res://scripts/war_costs.gd").summary(hud.world), 12, hud.UI.MUTED))
	var costs: Label = hud._text("Fuel is used by motor travel. Ammo and interceptors cost money when fired, misses too. Aircraft buy fuel per sortie.", 12, hud.UI.MUTED)
	costs.tooltip_text = "Tank: 3.5 oil per 100 m, $1.20 a shell. Artillery $2 a shell, MLRS $6 a salvo. SAM $5, ABM $18, laser $0.35. Aircraft: 4-12 oil a sortie."
	hud._side_rows.add_child(costs)
	_tabs([["Exchange", "exchange"], ["Trade routes (%d/%d)" % [m.routes.size(), m.route_cap()], "routes"]], market_tab, func(v): market_tab = v)
	if market_tab == "routes":
		_routes(m)
	else:
		_exchange(m)

func _trend(m: Node, res: String) -> Color:
	var moved: float = m.change(res, 60.0)
	return UP if moved > 0.01 else (DOWN if moved < -0.01 else hud.UI.MUTED)

## A price chart: the line, a soft fill under it, and the first price dotted.
func _chart(points: Array, colour: Color, size: Vector2) -> Control:
	var chart := Control.new()
	chart.custom_minimum_size = size
	chart.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var values: Array = points.slice(maxi(0, points.size() - 90))
	chart.draw.connect(func():
		var w := size.x
		var h := size.y
		chart.draw_style_box(UI.box(Color("1d2221"), Color("4b5755"), 1, 4, 0.0), Rect2(Vector2.ZERO, size))
		for tick in range(1, 4):
			var y := h * float(tick) / 4.0
			chart.draw_line(Vector2(1, y), Vector2(w - 1, y), Color(0.7, 0.8, 0.9, 0.1), 1.0)
		if values.size() < 2:
			chart.draw_line(Vector2(0, h * 0.5), Vector2(w, h * 0.5), Color(colour, 0.5), 1.0)
			return
		var lo := INF
		var hi := -INF
		for v in values:
			lo = minf(lo, float(v))
			hi = maxf(hi, float(v))
		var span := maxf(hi - lo, 0.02)
		var line := PackedVector2Array()
		for i in range(values.size()):
			line.append(Vector2(w * i / (values.size() - 1), h - 3.0 - (h - 6.0) * (float(values[i]) - lo) / span))
		var fill := PackedVector2Array(line)
		fill.append(Vector2(w, h))
		fill.append(Vector2(0, h))
		chart.draw_colored_polygon(fill, Color(colour, 0.14))
		var start_y: float = line[0].y
		for x in range(0, int(w), 8):
			chart.draw_line(Vector2(x, start_y), Vector2(x + 4, start_y), Color(1, 1, 1, 0.18), 1.0)
		chart.draw_polyline(line, colour, 2.0, true)
		chart.draw_circle(line[line.size() - 1], 4.0, Color("1d2221"))
		chart.draw_circle(line[line.size() - 1], 2.5, colour))
	return chart

func _exchange(m: Node) -> void:
	var eco: Node = hud.world.economy
	if not m.resources().has(market_res):
		market_res = m.resources()[0]
	var res: String = market_res
	if not m.has_market():
		hud._side_rows.add_child(hud._text("Build a Market to trade on the exchange. Prices still move with the world's trade.", 13, hud.UI.BAD))
	# The desk: the selected commodity.
	var desk: VBoxContainer = hud._card(_trend(m, res))
	var head: HBoxContainer = hud._row(desk, 10)
	head.add_child(hud._icon(res, 34))
	var title_col := VBoxContainer.new()
	title_col.add_theme_constant_override("separation", 0)
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title_col)
	title_col.add_child(hud._text(res.capitalize(), 18, hud.UI.CREAM, true))
	var cap: float = float(eco.caps.get(res, INF))
	title_col.add_child(hud._text("You hold %d%s" % [int(eco.res.get(res, 0.0)), (" of %d" % int(cap)) if cap < INF else ""], 12, hud.UI.MUTED))
	var price_col := VBoxContainer.new()
	price_col.add_theme_constant_override("separation", 0)
	head.add_child(price_col)
	var big: Label = hud._text("$%.2f" % m.price(res), 22, hud.UI.CREAM, true)
	big.add_theme_font_size_override("font_size", 22)
	big.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	price_col.add_child(big)
	var moved: float = m.change(res, 60.0)
	var longer: float = m.change(res, 180.0)
	var mv: Label = hud._text("%s %.1f%% in 1 min   %s %.1f%% in 3 min" % ["▲" if moved >= 0 else "▼", absf(moved) * 100, "▲" if longer >= 0 else "▼", absf(longer) * 100], 12, _trend(m, res))
	mv.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	price_col.add_child(mv)
	desk.add_child(_chart(m.history.get(res, []), _trend(m, res), Vector2(480, 72)))
	var qty_row: HBoxContainer = hud._row(desk, 8)
	qty_row.add_child(hud._text("Quantity", 13, hud.UI.MUTED))
	hud._segments(qty_row, m.cfg.qty.map(func(q): return [str(int(q)), int(q)]), hud.trade_qty, func(v): hud.trade_qty = v)
	var q: int = hud.trade_qty
	var sell_v := floori(m.quote(res, q, false))
	var buy_v := ceili(m.quote(res, q, true))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	qty_row.add_child(spacer)
	qty_row.add_child(hud._text("$%.2f / $%.2f a unit" % [float(sell_v) / q, float(buy_v) / q], 12, hud.UI.MUTED))
	var deal: HBoxContainer = hud._row(desk, 8)
	var sell: Button = hud._button(deal, "Sell %d  +$%d" % [q, sell_v], m.sell.bind(res, q), m.has_market(), "good")
	sell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sell.custom_minimum_size.y = 36
	var buy: Button = hud._button(deal, "Buy %d  -$%d" % [q, buy_v], m.buy.bind(res, q), m.has_market())
	buy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buy.custom_minimum_size.y = 36
	_note(desk, "A deal fills now; the price answers over the next seconds. Big blocks cost more a unit.")
	# Every commodity: click one to trade it.
	hud._heading("Commodities")
	for r in m.resources():
		var b := Button.new()
		b.theme_type_variation = "RowButton"
		b.toggle_mode = true
		b.button_pressed = r == res
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 40)
		b.tooltip_text = "Trade %s: its price, your stock and the trend. Click to select it." % r.capitalize()
		var row := HBoxContainer.new()
		row.set_anchors_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 8
		row.offset_right = -10
		row.add_theme_constant_override("separation", 10)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(row)
		row.add_child(hud._icon(r, 24))
		var name: Label = hud._text(r.capitalize(), 14, hud.UI.CREAM)
		name.custom_minimum_size.x = 76
		name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(name)
		var holder := CenterContainer.new()
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(_chart(m.history.get(r, []), _trend(m, r), Vector2(110, 24)))
		row.add_child(holder)
		var have: Label = hud._text("have %d" % int(eco.res.get(r, 0.0)), 12, hud.UI.MUTED)
		have.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		have.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(have)
		var ch: float = m.change(r, 60.0)
		var arrow: String = "▲" if ch > 0.01 else ("▼" if ch < -0.01 else "•")
		var pl: Label = hud._text("$%.2f  %s%.1f%%" % [m.price(r), arrow, absf(ch) * 100], 14, _trend(m, r) if absf(ch) > 0.01 else hud.UI.TEXT)
		pl.custom_minimum_size.x = 118
		pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		pl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(pl)
		var pick: String = r
		b.pressed.connect(func():
			market_res = pick
			hud.refresh_side())
		hud._side_rows.add_child(b)
	_arms_market()

## What this nation pays for its soldiers, its arms and its interceptors, and to whom (prices.gd).
func _arms_market() -> void:
	var w: Node = hud.world
	var Prices := preload("res://scripts/prices.gd")
	var id: String = Prices.id_of(w, 0)
	if not Prices.SOLDIERS.has(id): return
	hud._heading("Arms market · %s" % w.map.nations[0].name)
	var rows := [["Rifle squad", "%d men, %d weeks of training" % [Prices.men(id, "soldier"), roundi(Prices.weeks(id, "soldier"))], "soldier"]]
	for key in ["tank", "artillery", "jet", "stealthFighter", "drone", "samLauncher", "destroyer"]:
		if w.unit_defs.has(key) and w.unit_allowed(0, key): rows.append([w.unit_defs[key].name, Prices.source(w, 0, key), key])
	var card: VBoxContainer = hud._card(hud.UI.EDGE)
	for r in rows:
		var cost: Dictionary = w.research.unit_cost(r[2], w.unit_defs[r[2]].cost)
		_arms_row(card, r[0], "%s · in life about %s" % [r[1], Prices.text(Prices.millions(id, r[2]))], "$%d" % int(cost.get("money", 0)))
	_note(card, "Money only; the training list also shows the materials.")
	hud._heading("Interceptors · price of one shot")
	var shots: VBoxContainer = hud._card(hud.UI.EDGE)
	for r in [["Air defence missile", "samSite"], ["Missile defence interceptor", "abmLauncher"], ["Shoulder-launched missile", "manpads"]]:
		_arms_row(shots, r[0], "in life about %s" % Prices.text(Prices.round_millions(id, r[1])), "$%d" % roundi(Prices.intercept(w, 0, r[1])))
	_note(shots, "Against aircraft and helicopters a shot costs half. A price follows the seller: it rises when your relations with him are bad, and most of all in war.")
	var dear := []
	for res in hud.world.market.resources():
		var local: float = w.market.local_price(res)
		if absf(local - 1.0) > 0.02: dear.append("%s %+d%%" % [res, roundi((local - 1.0) * 100.0)])
	if not dear.is_empty(): _note(shots, "Your buying price against the world price: %s." % ", ".join(dear))

func _arms_row(parent: Control, title: String, line: String, price: String) -> void:
	var row: HBoxContainer = hud._row(parent, 8)
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", 0)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(words)
	words.add_child(hud._text(title, 14, hud.UI.CREAM))
	var small: Label = hud._text(line, 12, hud.UI.MUTED)
	small.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_child(small)
	var amount: Label = hud._text(price, 15, hud.UI.CREAM, true)
	amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(amount)

## A grey hint that wraps to the window's width.
func _note(parent: Control, text: String) -> void:
	var l: Label = hud._text(text, 12, hud.UI.MUTED)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 440
	parent.add_child(l)

## A small figure with its label, such as "2 / 4" over "routes in use".
func _stat(parent: Control, value: String, label: String, colour: Color) -> void:
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", hud.UI.box(Color("1f2322"), Color("444e4c"), 1, 3, 6.0))
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	box.add_child(col)
	var v: Label = hud._text(value, 18, colour, true)
	v.add_theme_font_size_override("font_size", 18)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(v)
	var l: Label = hud._text(label, 11, hud.UI.MUTED)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(l)
	parent.add_child(box)

func _routes(m: Node) -> void:
	var d: Node = hud.world.diplomacy
	var stats: HBoxContainer = hud._row(hud._side_rows, 6)
	_stat(stats, "%d" % m.ports(), "ports", hud.UI.CREAM)
	_stat(stats, "%d / %d" % [m.routes.size(), m.route_cap()], "routes in use", hud.UI.CREAM)
	_stat(stats, "%d%%" % roundi(m.risk() * 100), "loss at sea", DOWN if m.risk() > 0.05 else hud.GOLD)
	_stat(stats, "%d" % m.delivered, "delivered", UP)
	_stat(stats, "%d" % m.lost, "lost", DOWN if m.lost > 0 else hud.UI.MUTED)
	if m.ports() == 0 and m.land_links() == 0:
		hud._side_rows.add_child(hud._text("Trade needs a Commercial Port, or a road or railway to another nation's town.", 13, hud.UI.BAD))
	for r in m.routes:
		var card: VBoxContainer = hud._card(hud._nation_colour(r.nation))
		var head: HBoxContainer = hud._row(card, 8)
		head.add_child(hud._icon(r.res, 26))
		var arrow: String = "→" if r.dir == "export" else "←"
		var by: String = ("by " + (m.land_link(r.nation) if m.land_link(r.nation) != "" else "road")) if r.get("overland", false) else "by sea"
		var t: Label = hud._text("%s  %d %s  %s  %s  (%s)" % ["Export" if r.dir == "export" else "Import", r.qty, r.res, arrow, d.name_of(r.nation), by], 15, hud.UI.CREAM, true)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(t)
		hud._button(head, "Close trade route", m.close_route.bind(r.id), true, "bad")
		if r.shipment != null:
			var left: float = maxf(0.0, float(r.shipment.eta) - m._tick)
			hud._meter(card, 1.0 - left / float(m.cfg.voyage), 1.0, hud.GOLD, "%s  ·  worth $%d" % [r.status, int(r.shipment.value)])
		else:
			var status: String = str(r.status)
			var stalled: bool = status.begins_with("Stalled") or status.contains("lost") or status.contains("Sunk")
			card.add_child(hud._text(status, 13, DOWN if stalled else hud.UI.MUTED))
		card.add_child(hud._text("$%d traded on this route so far" % int(r.total), 12, hud.UI.MUTED))
	# A new route.
	var partners := []
	for i in range(1, d.n):
		if d.pact[0][i] and not d.at_war(0, i) and not d.defeated(i):
			partners.append([d.name_of(i), i])
	var form: VBoxContainer = hud._card(hud.GOLD)
	form.add_child(hud._text("New route", 15, hud.GOLD, true))
	if partners.is_empty():
		form.add_child(hud._text("No partners yet: sign a trade pact in Diplomacy (G).", 13, hud.UI.BAD))
		return
	if not partners.any(func(p): return p[1] == hud.route_nation):
		hud.route_nation = partners[0][1]
	var row: HBoxContainer = hud._row(form, 6)
	hud._segments(row, [["Export", "export"], ["Import", "import"]], hud.route_dir, func(v): hud.route_dir = v)
	hud._choice(row, m.resources().map(func(r): return [r.capitalize(), r]), hud.route_res, func(v): hud.route_res = v)
	hud._choice(row, partners, hud.route_nation, func(v): hud.route_nation = v)
	var value := roundi(hud.trade_qty * m.price(hud.route_res) * (float(m.cfg.importMarkup) if hud.route_dir == "import" else 1.0))
	_note(form, "%d units a voyage (worth about $%d), %d seconds at sea. Warships lower the losses." % [hud.trade_qty, value, int(m.cfg.voyage)])
	hud._button(form, "Open route", func(): return m.open_route(hud.route_nation, hud.route_res, hud.route_dir, hud.trade_qty), m.ports() > 0 or m.land_link(hud.route_nation) != "", "good")

# ---------------------------------------------------------------- territory
## Territory tabs: Your land (how firmly you hold it, what kind of land it is,
## what it yields, land for sale, the hex you clicked) and Nations (the
## island's land split between the nations: one bar, and a row each).

var territory_tab := "yours"
const STATUS_COLOURS := {"sovereign": Color("5fae63"), "integrated": Color("a7c35a"), "occupied": Color("d8b866"), "contested": Color("e0574a")}
const TERRAIN_COLOURS := [Color("3d6f9a"), Color("a7c35a"), Color("3f7d46"), Color("8a8f93"), Color("d9c38a")]

## A horizontal bar split into coloured shares: [[value, colour, label], ...].
func _split_bar(parent: Control, parts: Array, height := 22.0) -> void:
	var bar := Control.new()
	bar.custom_minimum_size = Vector2(0, height)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var total := 0.0
	for p in parts:
		total += float(p[0])
	var font: Font = hud.UI.font(600)
	bar.draw.connect(func():
		var w := bar.size.x
		var x := 0.0
		bar.draw_rect(Rect2(0, 0, w, height), Color("161a19"))
		for p in parts:
			var span: float = w * float(p[0]) / maxf(total, 0.001)
			if span <= 0.5:
				continue
			bar.draw_rect(Rect2(x, 0, span, height), p[1])
			if span > 34.0 and str(p[2]) != "":
				bar.draw_string(font, Vector2(x, height * 0.72), str(p[2]), HORIZONTAL_ALIGNMENT_CENTER, span, 12, Color(0.055, 0.095, 0.100))
			x += span
		bar.draw_rect(Rect2(0, 0, w, height), Color(0, 0, 0, 0.5), false, 1.0))
	parent.add_child(bar)

func territory() -> void:
	_tabs([["Your land", "yours"], ["Nations", "nations"]], territory_tab, func(v): territory_tab = v)
	if territory_tab == "nations":
		_territory_nations()
	else:
		_territory_yours()

func _legend(parent: Control) -> void:
	var legend: HBoxContainer = hud._row(parent, 6)
	for s in ["sovereign", "integrated", "occupied", "contested"]:
		hud._pill(legend, s.capitalize(), STATUS_COLOURS[s])

func _territory_nations() -> void:
	var t: Node = hud.world.territory
	var land: int = t.land_cells()
	var d: Node = hud.world.diplomacy
	var card: VBoxContainer = hud._card()
	card.add_child(hud._text("The island's land", 16, hud.UI.CREAM, true))
	var parts := []
	var held := 0
	for id in range(hud.world.map.nations.size()):
		if d.defeated(id):
			continue
		var cells: int = t.yields(id).cells
		held += cells
		parts.append([cells, hud._nation_colour(id), "%d%%" % roundi(100.0 * cells / maxf(land, 1))])
	parts.append([maxi(0, land - held), Color("2f3635"), "free"])
	_split_bar(card, parts, 26.0)
	_note(card, "Each nation's land is painted on the map in its colour; gold stripes mark contested fronts.")
	for id in range(hud.world.map.nations.size()):
		if d.defeated(id):
			continue
		var y: Dictionary = t.yields(id)
		var row_card: VBoxContainer = hud._card(hud._nation_colour(id))
		var row: HBoxContainer = hud._row(row_card, 10)
		var name: Label = hud._text("You" if id == 0 else d.name_of(id), 15, hud._nation_colour(id).lightened(0.4), true)
		name.custom_minimum_size.x = 150
		row.add_child(name)
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(col)
		_split_bar(col, [[y.sovereign, STATUS_COLOURS.sovereign, ""], [y.integrated, STATUS_COLOURS.integrated, ""], [y.occupied, STATUS_COLOURS.occupied, ""], [y.contested, STATUS_COLOURS.contested, ""]], 12.0)
		col.add_child(hud._text("%d hexes  ·  %d%% of the land%s" % [y.cells, roundi(100.0 * y.cells / maxf(land, 1)), ("  ·  %d contested" % y.contested) if y.contested > 0 else ""], 12, hud.UI.MUTED))
		if id > 0 and d.at_war(0, id):
			hud._pill(row, "AT WAR", WAR)
	_legend(hud._side_rows)

func _territory_yours() -> void:
	var t: Node = hud.world.territory
	var y: Dictionary = t.yields(0)
	var land: int = t.land_cells()
	# How firmly the land is held.
	var hold: VBoxContainer = hud._card(hud._nation_colour(0))
	var head: HBoxContainer = hud._row(hold, 8)
	var title: Label = hud._text("Your land", 16, hud.UI.CREAM, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	head.add_child(hud._text("%d hexes  ·  %d%% of the island" % [y.cells, roundi(100.0 * y.cells / maxf(land, 1))], 13, hud.UI.MUTED))
	_split_bar(hold, [[y.sovereign, STATUS_COLOURS.sovereign, str(y.sovereign)], [y.integrated, STATUS_COLOURS.integrated, str(y.integrated)], [y.occupied, STATUS_COLOURS.occupied, str(y.occupied)], [y.contested, STATUS_COLOURS.contested, str(y.contested)]], 24.0)
	_legend(hold)
	_note(hold, "Land yields more the firmer you hold it: sovereign 100%, integrated 75%, occupied 40%, contested 15%.")
	# What kind of land.
	var kinds := [0, 0, 0, 0, 0]
	for i in range(t.owner_of.size()):
		if t.owner_of[i] == 0:
			kinds[t.terrain[i]] += 1
	var terrain_card: VBoxContainer = hud._card()
	terrain_card.add_child(hud._text("Kinds of land", 15, hud.UI.CREAM, true))
	var tparts := []
	for k in range(1, 5):
		tparts.append([kinds[k], TERRAIN_COLOURS[k], ("%s %d" % [t.TERRAIN_NAMES[k], kinds[k]]) if kinds[k] > 0 else ""])
	_split_bar(terrain_card, tparts, 24.0)
	_note(terrain_card, "Plains grow food, forest and coast pay money, mountains give iron. Territorial waters: %d hexes." % kinds[0])
	# Yields.
	var yields: HBoxContainer = hud._row(hud._side_rows, 6)
	for item in [["money", y.money, "%.2f"], ["food", y.food, "%.2f"], ["iron", y.iron, "%.3f"], ["oil", y.oil, "%.3f"]]:
		var box := PanelContainer.new()
		box.add_theme_stylebox_override("panel", hud.UI.box(Color("1f2322"), Color("444e4c"), 1, 3, 6.0))
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var r := HBoxContainer.new()
		r.add_theme_constant_override("separation", 6)
		r.alignment = BoxContainer.ALIGNMENT_CENTER
		box.add_child(r)
		r.add_child(hud._icon(item[0], 22))
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 0)
		r.add_child(col)
		col.add_child(hud._text("+" + (item[2] % item[1]), 15, hud.UI.CREAM, true))
		col.add_child(hud._text("per second", 12, hud.UI.MUTED))
		yields.add_child(box)
	# Land for sale at your town halls.
	var sale: VBoxContainer = hud._card(hud.GOLD)
	sale.add_child(hud._text("Buying land", 15, hud.GOLD, true))
	var any := false
	for b in hud.world.buildings:
		if b.dead or not b.built or b.owner != 0 or not t.RINGS_MAX.has(b.key):
			continue
		any = true
		var row: HBoxContainer = hud._row(sale, 8)
		var n: Label = hud._text(b.def.name, 13, hud.UI.CREAM)
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(n)
		row.add_child(hud._text("%d of %d left  ·  %d on offer" % [t.purchases_left(b), t.PURCHASES, t.purchase_candidates(b).size()], 12, hud.UI.MUTED))
	sale.add_child(hud._text(("Select a capital, city or village centre and press Buy land: $%d a hex." % int(t.LAND_PRICE)) if any else "Found a village or city to buy land around it.", 12, hud.UI.MUTED))
	# The hex clicked on the map.
	var pick: VBoxContainer = hud._card()
	pick.add_child(hud._text("Selected hex", 15, hud.UI.CREAM, true))
	var pl: Label = hud._text(hud.territory_pick, 13, hud.UI.TEXT)
	pl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pl.custom_minimum_size.x = 460
	pick.add_child(pl)

# ---------------------------------------------------------------- defence

## The Defence window: the high command, the divisions, the units' ranks, and the nuclear
## alert (generals.gd, veterancy.gd, defcon.gd).
## The tabs of this window that are still to come, in a quiet line (openings.gd).
func _opens_later(keys: Dictionary) -> void:
	var words: String = hud.openings.later(keys)
	if words != "": hud._side_rows.add_child(hud._text(words, 13, hud.UI.MUTED))

func defence() -> void:
	var later := {"nuclear": "nuclear", "ai": "ai"}
	_tabs(hud.openings.tabs([["High command", "command"], ["Divisions", "generals"], ["Veterans", "veterans"], ["Nuclear", "nuclear"], ["AI", "ai"], ["Arsenal", "arsenal"]], later, defence_tab), defence_tab, func(v): defence_tab = v)
	_opens_later(later)
	match defence_tab:
		"arsenal":
			preload("res://scripts/arsenal_diversity_panel.gd").draw(self)
		"ai":
			preload("res://scripts/ai_panel.gd").draw(self)
		"command":
			preload("res://scripts/high_command_panel.gd").draw(self)
		"veterans":
			_veterans()
		"nuclear":
			_nuclear()
		_:
			preload("res://scripts/divisions_panel.gd").draw(self)

func _veterans() -> void:
	var V := preload("res://scripts/veterancy.gd")
	var c: Array = V.census(hud.world)
	var card: VBoxContainer = hud._card(hud.UI.GOLD)
	card.add_child(hud._text("Your forces by rank", 16, hud.UI.CREAM, true))
	for r in range(V.RANKS.size()):
		var row: HBoxContainer = hud._row(card)
		var lab: Label = hud._text("%s  %s" % [V.RANKS[r], "^".repeat(r)], 14, V.CHEVRON if r > 0 else hud.UI.TEXT)
		lab.custom_minimum_size.x = 150
		row.add_child(lab)
		var fx := "as it leaves the factory" if r == 0 else "+%d%% damage, %d%% less damage taken%s" % [roundi((V.DAMAGE[r] - 1.0) * 100.0), roundi((1.0 - V.TAKEN[r]) * 100.0), ", repairs itself out of combat" if r == 3 else ""]
		var effect: Label = hud._text("%d units  ·  %s" % [c[r], fx], 13, hud.UI.MUTED)
		effect.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		effect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		effect.custom_minimum_size.x = 240   # (without a width it wrapped letter by letter)
		row.add_child(effect)
	var how: Label = hud._text("Units earn experience from damage and kills. Veteran after dealing their own health in damage, Elite at 3 times, Heroic at 6. Rivals rank up too.", 12, hud.UI.MUTED)
	how.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	how.custom_minimum_size.x = 460
	card.add_child(how)
	var best: Array = hud.world.units.filter(func(u): return u.owner == 0 and not u.dead and float(u.get("xp", 0.0)) > 0.0)
	best.sort_custom(func(a, b): return float(a.xp) / float(a.max_hp) > float(b.xp) / float(b.max_hp))
	if not best.is_empty():
		var top: VBoxContainer = hud._card()
		top.add_child(hud._text("The most experienced", 15, hud.UI.CREAM, true))
		for u in best.slice(0, 6):
			var row: HBoxContainer = hud._row(top)
			var lab: Label = hud._text("%s  ·  %s  ·  %d xp" % [hud.world.unit_defs.get(u.key, {}).get("name", u.key), V.rank_name(u), int(u.xp)], 13, hud.UI.TEXT)
			lab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(lab)
			var unit: Dictionary = u
			hud._button(row, "Go to", func():
				hud.world.cam_focus = unit.node.position
				return "")

func _nuclear() -> void:
	var dc = hud.world.defcon
	if dc == null:
		return
	var lvl: int = dc.level()
	var card: VBoxContainer = hud._card(hud.UI.BAD if lvl <= 2 else hud.UI.GOLD)
	card.add_child(hud._text("Nuclear alert: %s (DEFCON %d)" % [dc.WORDS[lvl], lvl], 22, hud.UI.CREAM, true))
	card.add_child(hud._text(dc.DESC[lvl], 13, hud.UI.TEXT))
	var why: String = dc.cause()
	if why != "":
		card.add_child(hud._text("Cause: %s." % why, 13, hud.UI.MUTED))
	hud._meter(card, dc.tension, 100.0, hud.UI.BAD if lvl <= 2 else hud.UI.GOLD, "Nuclear tension %d  ·  DEFCON 4 at 20, 3 at 40, 2 at 60, 1 at 80" % roundi(dc.tension))
	var mine: VBoxContainer = hud._card()
	var p: int = int(dc.posture[0])
	mine.add_child(hud._text("Your forces: %s (DEFCON %d)" % [dc.WORDS[p], p], 16, hud.UI.CREAM, true))
	var armed: bool = dc.nuclear(0)
	mine.add_child(hud._text(dc.posture_text(p, armed), 13, hud.UI.TEXT))
	var row: HBoxContainer = hud._row(mine)
	var up: Button = hud._button(row, "Raise the alert", func(): return dc.raise_posture(), p > 2, "bad")
	if p > 2:
		up.tooltip_text = "DEFCON %d: %s%s" % [p - 1, dc.posture_text(p - 1, armed), (" Every nation will think less of you (%d)." % (-8 if armed else -4)) if p - 1 == 2 else (" Nuclear powers -4 relations." if p - 1 == 3 else "")]
	hud._button(row, "Stand down", func(): return dc.lower_posture(), p < 5)
	if p > 2:
		var auth_btn: Button = hud._button(row, "Authorise Nuclear Release (DEFCON 2)", func(): return dc.authorise_release(), true, "bad")
		auth_btn.tooltip_text = "Immediately set your forces to DEFCON 2 so nuclear warheads can be armed and launched."
	var release: String = dc.release_blocked()
	if armed:
		mine.add_child(hud._text("Nuclear release: %s" % ("AUTHORISED (weapons free)" if release == "" else release), 12, hud.UI.GOOD if release == "" else hud.UI.BAD))
	else:
		# No bomb, no release: a threshold state may still break out (wmd.gd).
		var threshold: bool = preload("res://scripts/cbrn_data.gd").THRESHOLD.has(preload("res://scripts/cbrn_data.gd").ident(hud.world, 0))
		_wrap(mine, "Nuclear weapons: none.%s Your alert is a conventional mobilisation and does not raise the world's nuclear tension." % (" A Nuclear Breakout could build them." if threshold else ""), 12, hud.UI.MUTED)
	if armed:
		mine.add_child(hud._text("Deterrent: %s" % ("ready (a second strike is possible)" if dc.deterrent(0) else "none: no nuclear missile stored and no nuclear submarine at sea"), 12, hud.UI.MUTED))
	var nt = hud.world.get("tests")
	if nt != null and dc.nuclear(0):
		var test: VBoxContainer = hud._card(hud.UI.BAD)
		test.add_child(hud._text("Nuclear test", 15, hud.UI.CREAM, true))
		var how: Label = hud._text("Proves your weapon works: rivals believe your deterrent for 15 minutes. The world condemns it. Open-air tests add fallout and twice the anger.", 12, hud.UI.MUTED)
		how.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		how.custom_minimum_size.x = 460
		test.add_child(how)
		if nt.believed(0):
			test.add_child(hud._text("Your deterrent is believed for %ds more (%d tests so far)." % [ceili(float(nt.deterred[0]) - hud.world.game_time), int(nt.count.get(0, 0))], 12, hud.UI.GOOD))
		var trow: HBoxContainer = hud._row(test)
		for kind in ["underground", "atmospheric"]:
			var test_blocked: String = nt.blocked(kind)
			var kk: String = kind
			var tb: Button = hud._button(trow, "%s (%s)" % [nt.KINDS[kind].name, hud.cost_text(nt.COST)], func(): return nt.conduct(0, kk), test_blocked == "", "bad")
			tb.tooltip_text = test_blocked
	var d: Node = hud.world.diplomacy
	var powers: VBoxContainer = hud._card()
	powers.add_child(hud._text("The nuclear powers", 15, hud.UI.CREAM, true))
	for i in range(1, d.n):
		if d.defeated(i) or not dc.nuclear(i):
			continue
		var state := "forces at DEFCON %d" % int(dc.posture[i])
		if dc.existential(i): state += ", fighting for its survival"
		if d.at_war(0, i): state += ", at war with you"
		powers.add_child(hud._text("%s: %s" % [d.name_of(i), state], 13, hud._nation_colour(i).lightened(0.35)))

# ---------------------------------------------------------------- united nations

## The UN window (un.gd): the Council and the draft before it, your own drafts,
## the General Assembly, the organisation (elections, the presidency, the
## Secretary-General, dues, peacekeepers, sanctions in force) and the record.
func united_nations() -> void:
	var u = hud.world.un
	if u == null:
		return
	var session_row: HBoxContainer = hud._row(hud._card(hud.UI.ministry("un")))
	hud._button(session_row, "Enter Council chamber", func(): hud.open_un_session("council"); return "")
	hud._button(session_row, "Enter Assembly chamber", func(): hud.open_un_session("assembly"); return "")
	_un_summary(u)
	_tabs([["Vote now", "council"], ["Propose", "draft"], ["Assembly", "assembly"], ["Agencies", "agencies"], ["Dues & members", "org"], ["History", "record"]], un_tab, func(v): un_tab = v)
	match un_tab:
		"agencies":
			preload("res://scripts/un_activity.gd").agencies(self)
		"draft":
			_un_draft(u)
		"assembly":
			_assembly(u)
		"org":
			_un_org(u)
		"record":
			_un_record(u)
		_:
			_council(u)

## The top of the UN window: your seat, what it takes to pass, whether you are under sanctions, and the vote in
## progress (or that there is none), before any tab.
func _un_summary(u) -> void:
	var Plain := preload("res://scripts/un_plain.gd")
	var tiles: HBoxContainer = hud._row(hud._card(hud.UI.ministry("un")), 8)
	var seat := "Permanent seat" if u.permanent(0) else ("Elected seat" if u.elected.has(0) else "No Council seat")
	var seat_note := "you can veto" if u.permanent(0) else ("for a few minutes" if u.elected.has(0) else "you can still attend")
	var needed: int = u.needed(u.current) if u.current != null else maxi(1, ceili(u.council().size() * u.PASS_SHARE))
	var under := false
	for m in ["targeted", "embargo", "economic", "voluntary"]:
		if u.under(0, m): under = true
	for tile in [[seat, seat_note, hud.UI.CREAM], ["%d yes" % needed, "needed to pass", hud.UI.CREAM], ["Under sanctions" if under else "No sanctions", "on you", hud.UI.BAD if under else hud.UI.GOOD]]:
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 0)
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_child(hud._text(str(tile[0]), 16, tile[2], true))
		box.add_child(hud._text(str(tile[1]), 12, hud.UI.MUTED))
		tiles.add_child(box)
	var now: VBoxContainer = hud._card(hud.UI.GOLD if u.current != null else Color(0, 0, 0, 0))
	if u.current == null:
		now.add_child(hud._text("No vote right now.", 15, hud.UI.CREAM, true))
		_wrap(now, "A message appears when one opens. You can start one yourself in Propose.", 13, hud.UI.MUTED)
	else:
		var dr: Dictionary = u.current
		now.add_child(hud._text("Vote in progress: %s" % Plain.name_of(dr.measure), 15, hud.UI.CREAM, true))
		_wrap(now, Plain.what(dr.measure), 13, hud.UI.TEXT)

func _wrap(parent: Control, text: String, size := 12, colour := Color(0, 0, 0, 0)) -> Label:
	var l: Label = hud._text(text, size, hud.UI.MUTED if colour.a == 0.0 else colour)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 460
	parent.add_child(l)
	return l

func _council(u) -> void:
	var d: Node = hud.world.diplomacy
	var seats: VBoxContainer = hud._card(hud.UI.GOLD)
	seats.add_child(hud._text("Security Council · %d members" % u.council().size(), 16, hud.UI.CREAM, true))
	for i in u.council():
		var tag := "permanent seat · can veto" if u.permanent(i) else "elected · %s · %s left" % [preload("res://scripts/un_data.gd").region(hud.world, i), preload("res://scripts/un_plain.gd").span(float(u.elected.get(i, 0.0)) - hud.world.game_time)]
		_wrap(seats, "%s%s  ·  %s" % ["You" if i == 0 else d.name_of(i), "  (President)" if i == u.president else "", tag], 13, hud._nation_colour(i).lightened(0.35) if i != 0 else hud.UI.CREAM)
	var how := _wrap(seats, "To pass: %d yes votes and no veto from a permanent member. Abstaining neither helps nor hurts." % ceili(u.council().size() * u.PASS_SHARE), 13)
	how.mouse_filter = Control.MOUSE_FILTER_STOP
	how.tooltip_text = "The real Council needs 9 of 15 votes; here it scales to the nations playing. A country in a dispute abstains. A statement needs everyone."
	var floor: VBoxContainer = hud._card(hud.UI.BAD if u.current != null else Color(0, 0, 0, 0))
	if u.current == null:
		floor.add_child(hud._text("Nothing is being voted on.", 14, hud.UI.MUTED))
	else:
		var dr: Dictionary = u.current
		var head := "Statement" if dr.measure == "statement" else "Proposal %d" % int(dr.number)
		floor.add_child(hud._text("%s  ·  %s" % [head, "talks before the vote" if dr.phase == "consult" else "voting now"], 16, hud.UI.CREAM, true))
		_wrap(floor, dr.title, 13, hud.UI.TEXT)
		_wrap(floor, "%s Proposed by %s." % [preload("res://scripts/un_plain.gd").what(dr.measure), "you" if int(dr.by) == 0 else ("the Secretary-General" if int(dr.by) < 0 else d.name_of(int(dr.by)))])
		var t: Dictionary = u.tally(dr, true)
		floor.add_child(hud._text("Votes so far: %d yes · %d no · %d abstain%s  ·  %s" % [t.yes, t.no, t.abstain, (" · veto by " + ", ".join(PackedStringArray(t.vetoes.map(func(v): return "you" if v == 0 else d.name_of(v))))) if not t.vetoes.is_empty() else "", "likely to pass" if t.passes else "likely to fail"], 13, hud.UI.GOOD if t.passes else hud.UI.BAD))
		var closes: float = (float(dr.opens) + u.CONSULT_SECONDS) if dr.phase == "consult" else float(dr.closes)
		floor.add_child(hud._text("%s in %s." % ["Voting opens" if dr.phase == "consult" else "Voting closes", preload("res://scripts/un_plain.gd").span(closes - hud.world.game_time)], 12, hud.UI.MUTED))
		if 0 in dr.get("electorate", u.council()):
			var row: HBoxContainer = hud._row(floor)
			row.add_child(hud._text("Your vote%s:" % (" (" + u.player_vote + ")" if u.player_vote != "" else ""), 14, hud.UI.CREAM))
			var can_vote: bool = dr.phase == "vote"
			hud._button(row, "Yes", func(): return u.cast("yes"), can_vote, "good")
			hud._button(row, "Veto" if u.permanent(0) else "No", func(): return u.cast("no"), can_vote, "bad")
			hud._button(row, "Abstain", func(): return u.cast("abstain"), can_vote)
		if int(dr.by) == 0 and dr.phase == "consult":
			var amend: HBoxContainer = hud._row(floor, 4)
			amend.add_child(hud._text("Change it to:", 12, hud.UI.MUTED))
			for m in ["economic", "embargo", "targeted", "condemn", "statement"]:
				var mm: String = m
				hud._button(amend, preload("res://scripts/un_plain.gd").name_of(m), func(): return u.amend(mm), dr.measure != m).set_meta("action_help", "Amend your draft during consultations. Proposed effect: " + str(preload("res://scripts/un_session_screen.gd").EFFECTS.get(m, "")))
		# Lobbying: aid to a member moves its vote one step.
		var lob: VBoxContainer = hud._card()
		lob.add_child(hud._text("Win a member over ($%d each)" % int(u.lobby_cost()), 13, hud.UI.CREAM, true))
		for i in u.council():
			if i == 0 or i == int(dr.target):
				continue
			var row: HBoxContainer = hud._row(lob, 4)
			var lab: Label = hud._text("%s: %s" % [d.name_of(i), u.vote_of(i, dr)], 12, hud.UI.TEXT)
			lab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(lab)
			var who: int = i
			hud._button(row, "Toward yes", func(): return u.lobby(who, 1), dr.phase == "consult")
			hud._button(row, "Toward no", func(): return u.lobby(who, -1), dr.phase == "consult")
	if not u.queue.is_empty():
		floor.add_child(hud._text("%d more proposal%s waiting." % [u.queue.size(), "" if u.queue.size() == 1 else "s"], 12, hud.UI.MUTED))
	for dm in u.demands:
		floor.add_child(hud._text("Demand in force: %s must stop the war on %s within %ds." % ["You" if int(dm.aggressor) == 0 else d.name_of(int(dm.aggressor)), "you" if int(dm.victim) == 0 else d.name_of(int(dm.victim)), maxi(0, ceili(float(dm.until) - hud.world.game_time))], 12, hud.UI.BAD))
	preload("res://scripts/un_activity.gd").council(self)

func _un_draft(u) -> void:
	var d: Node = hud.world.diplomacy
	var box: VBoxContainer = hud._card(hud.UI.GOLD)
	box.add_child(hud._text("Make a proposal", 16, hud.UI.CREAM, true))
	_wrap(box, "Pick a country, then what to do about it. The Council votes. Sanctions, the court and force need a reason on file.", 13)
	var nations := _targets(d)
	if nations.is_empty():
		return
	if not un_target in nations:
		un_target = nations[0]
	var pick: HBoxContainer = hud._row(box)
	pick.add_child(hud._text("About", 13, hud.UI.MUTED))
	var items := []
	for i in nations: items.append([d.name_of(i), i])
	hud._choice(pick, items, un_target, func(v):
		un_target = int(v)
		hud.refresh_side())
	var target: int = un_target
	var ga_row: HBoxContainer = hud._row(box)
	hud._button(ga_row, "Propose Assembly recommendation", func(): return u.assembly_draft(target))
	var cause: String = u.cause_against(target)
	box.add_child(hud._text("Reason on file: %s." % (cause if cause != "" else "none"), 12, hud.UI.TEXT))
	var foes: Array = nations.filter(func(o): return o != target and d.at_war(target, o)) + ([0] if d.at_war(target, 0) else [])
	for m in ["statement", "condemn", "targeted", "embargo", "economic", "nonproliferation", "icc", "force", "lift"]:
		var row: HBoxContainer = hud._row(box, 6)
		var why: String = u.draft_blocked(m, target)
		var mm: String = m
		var b: Button = hud._button(row, preload("res://scripts/un_plain.gd").name_of(m), func(): return u.draft(mm, target), why == "", "bad" if u.MEASURES[m].severity >= 3 else "")
		b.set_meta("action_help", "Put this draft to a vote. If adopted: " + str(preload("res://scripts/un_session_screen.gd").EFFECTS.get(m, "")))
		b.custom_minimum_size.x = 220
		var guess: Dictionary = u.tally({"kind": "player", "measure": m, "target": target, "other": -1, "by": 0, "cause": cause, "votes": {}, "lobby": {}}, true)
		var note: Label = hud._text(why if why != "" else "Likely: %d yes · %d no · %d abstain%s" % [guess.yes, guess.no, guess.abstain, "  (vetoed)" if not guess.vetoes.is_empty() else ("  (passes)" if guess.passes else "")], 12, hud.UI.BAD if why != "" else hud.UI.MUTED)
		note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(note)
	for o in foes:
		var other: int = o
		for m in ["ceasefire", "peacekeeping", "withdraw"]:
			var row: HBoxContainer = hud._row(box, 6)
			var why: String = u.draft_blocked(m, target, other)
			var mm: String = m
			var b: Button = hud._button(row, "%s: %s" % [preload("res://scripts/un_plain.gd").name_of(m), "you" if other == 0 else d.name_of(other)], func(): return u.draft(mm, target, other), why == "")
			b.custom_minimum_size.x = 220
			if why != "":
				row.add_child(hud._text(why, 12, hud.UI.BAD))

func _assembly(u) -> void:
	preload("res://scripts/un_activity.gd").assembly(self)

func _un_org(u) -> void:
	var d: Node = hud.world.diplomacy
	var Cb := preload("res://scripts/cbrn_data.gd")
	var org: VBoxContainer = hud._card(hud.UI.GOLD)
	org.add_child(hud._text("Members & dues", 16, hud.UI.CREAM, true))
	_wrap(org, "Secretary-General: offers to mediate, and brings a war that lasts over 5 minutes to the Council.", 13, hud.UI.TEXT)
	_wrap(org, "Council president: %s, for %s more. It passes to the next member in turn." % ["you" if u.president == 0 else (d.name_of(u.president) if u.president >= 0 else "nobody"), preload("res://scripts/un_plain.gd").span(u.presidency_ends - hud.world.game_time)], 13, hud.UI.TEXT)
	var el: HBoxContainer = hud._row(org)
	el.add_child(hud._text("Next Council election in %s." % preload("res://scripts/un_plain.gd").span(u.term_ends - hud.world.game_time), 13, hud.UI.TEXT))
	if not u.permanent(0) and not u.elected.has(0):
		hud._button(el, "Campaign for a seat ($1,500)", func(): return u.campaign())
	# Dues.
	var dues: VBoxContainer = hud._card(hud.UI.BAD if u.arrears > 0.0 else Color(0, 0, 0, 0))
	dues.add_child(hud._text("Your dues", 14, hud.UI.CREAM, true))
	var first: String = "First assessment in %ds, by your income." % maxi(0, ceili(u.next_dues - hud.world.game_time)) if u.assessment <= 0.0 else "Assessed $%d every 4 minutes, by your income." % int(u.assessment)
	_wrap(dues, "%s Arrears: $%d%s." % [first, int(u.arrears), " (vote lost, Art. 19)" if u.lost_vote() else ""], 12, hud.UI.TEXT)
	var drow: HBoxContainer = hud._row(dues)
	var withhold := CheckButton.new()
	withhold.text = "Do not pay my dues (the Assembly vote is lost after two missed bills)"
	withhold.button_pressed = u.withhold
	withhold.focus_mode = Control.FOCUS_NONE
	withhold.add_theme_font_size_override("font_size", 14)
	withhold.toggled.connect(func(on: bool): u.withhold = on)
	drow.add_child(withhold)
	if u.arrears > 0.0:
		hud._button(drow, "Pay arrears", func(): return u.pay_arrears(), true, "good")
	# Peacekeeping, sanctions, indictments.
	var state: VBoxContainer = hud._card()
	state.add_child(hud._text("In force", 14, hud.UI.CREAM, true))
	for m in u.missions:
		state.add_child(hud._text("Peacekeepers between %s and %s (%ds)" % ["you" if int(m.a) == 0 else d.name_of(int(m.a)), "you" if int(m.b) == 0 else d.name_of(int(m.b)), maxi(0, ceili(float(m.until) - hud.world.game_time))], 12, hud.UI.TEXT))
	for i in u.members():
		var under := PackedStringArray()
		for m in ["targeted", "embargo", "economic", "voluntary"]:
			if u.under(i, m): under.append(m)
		if not under.is_empty():
			state.add_child(hud._text("%s: %s" % ["You" if i == 0 else d.name_of(i), ", ".join(under)], 12, hud.UI.BAD))
	for t in u.indicted:
		state.add_child(hud._text("Situation in %s: referred to the ICC" % ("your country" if int(t) == 0 else d.name_of(int(t))), 12, hud.UI.BAD))
	for t in u.authorised:
		state.add_child(hud._text("Force authorised against %s" % ("you" if int(t) == 0 else d.name_of(int(t))), 12, hud.UI.BAD))
	# Your treaties.
	var law: VBoxContainer = hud._card()
	law.add_child(hud._text("Your treaties", 14, hud.UI.CREAM, true))
	var npt: String = {"nws": "a recognised nuclear-weapon state", "party": "a party (no nuclear weapons)", "outside": "never joined", "withdrawn": "withdrawn"}.get(str(Cb.treaty(hud.world, 0, "npt")), "")
	_wrap(law, "Non-Proliferation Treaty: %s.  Chemical Weapons Convention: %s.  Biological Weapons Convention: %s.  International Criminal Court: %s." % [npt, str(Cb.treaty(hud.world, 0, "cwc")), str(Cb.treaty(hud.world, 0, "bwc")), "party" if bool(Cb.treaty(hud.world, 0, "icc")) else "not a party"], 12, hud.UI.TEXT)

func _un_record(u) -> void:
	var d: Node = hud.world.diplomacy
	if u.record.is_empty():
		hud._side_rows.add_child(hud._text("No resolution has been voted yet.", 13, hud.UI.MUTED))
		return
	for i in range(u.record.size() - 1, maxi(-1, u.record.size() - 15), -1):
		var r: Dictionary = u.record[i]
		var tone: Color = hud.UI.GOOD if r.result in ["adopted", "in force"] else (hud.UI.BAD if r.result == "vetoed" else hud.UI.MUTED)
		var card: VBoxContainer = hud._card(tone)
		var head := ("Resolution %d" % int(r.number)) if int(r.number) > 0 else ("Presidential statement" if r.measure == "statement" else "In force")
		head += ": %s" % str(r.result).to_upper()
		if r.result == "vetoed":
			head += " by " + ", ".join(PackedStringArray(r.get("vetoed_by", []).map(func(v): return "you" if int(v) == 0 else d.name_of(int(v)))))
		card.add_child(hud._text(head, 14, hud.UI.CREAM, true))
		_wrap(card, "%s%s" % [r.title, "  (%d-%d-%d)" % [int(r.tally.yes), int(r.tally.no), int(r.tally.abstain)] if int(r.number) > 0 else ""], 12, hud.UI.TEXT)

func _ordnance_thumb(key: String, size_px: int = 44) -> PanelContainer:
	var frame := PanelContainer.new()
	frame.custom_minimum_size = Vector2(size_px, size_px)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.11, 0.14, 0.92)
	style.border_color = Color(0.28, 0.34, 0.42, 0.85)
	style.set_border_width_all(1)
	style.set_corner_radius_all(2)
	frame.add_theme_stylebox_override("panel", style)
	var pic := TextureRect.new()
	pic.custom_minimum_size = Vector2(size_px - 6, size_px - 6)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud._set_portrait(pic, "missile:" + key)
	frame.add_child(pic)
	return frame

## The shared reserve: conventional missiles that wait nowhere in particular, each with a way to put it in a place you choose.
func _reserve(w: Node, ms: Node, weapon_copy) -> void:
	var kinds: Array = ms.types().keys().filter(func(k): return not ms.local_weapon(k) and ms.pooled_available(k) > 0)
	var card: VBoxContainer = hud._card(hud.UI.GOLD)
	card.add_child(hud._text("Shared reserve  ·  %d of %d" % [ms.stored("conventional", true), ms.capacity()], 13, hud.UI.CREAM, true))
	_wrap(card, "Any launcher you have can fire these. To keep one at a silo, depot, port, airfield, ship or aircraft, choose its place." if not kinds.is_empty() else "Empty. New cruise, ballistic and other conventional missiles arrive here.", 12, hud.UI.MUTED)
	for key in kinds:
		var row: HBoxContainer = hud._row(card, 8)
		row.add_child(_ordnance_thumb(key, 36))
		var name: Label = hud._text("%s  ×%d" % [weapon_copy.display_name(w, key), ms.pooled_available(key)], 12, hud.UI.TEXT)
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name)
		var room: bool = not ms.reserve_destinations(key).is_empty()
		var put: Button = hud._button(row, "Choose place", func():
			w.begin_reserve_transfer(key)
			hud.refresh_side()
			return "", room)
		put.tooltip_text = "The places that can hold it light up green on the map" if room else "No place has room: build an Ammo Depot, or bring a ship to port or an aircraft to its airfield"

func _reserve_banner(w: Node, ms: Node, weapon_copy, key: String) -> void:
	var banner: VBoxContainer = hud._card(hud.UI.GOOD)
	var top: HBoxContainer = hud._row(banner)
	top.add_child(_ordnance_thumb(key, 48))
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(info)
	info.add_child(hud._text("Where should the %s wait?" % weapon_copy.display_name(w, key), 14, hud.UI.GOOD, true))
	_wrap(info, "Click a green place on the map, or choose it here. %d left in the reserve." % ms.pooled_available(key), 12, hud.UI.CREAM)
	hud._button(top, "Done", func():
		w.cancel_payload_transfer()
		hud.refresh_side()
		return "")
	for to in ms.reserve_destinations(key):
		var row: HBoxContainer = hud._row(banner, 6)
		var fires: bool = ms.strikes._all(key).any(func(p): return is_same(p, to))
		var said: Label = hud._text("%s  ·  %s  ·  room for %d" % [hud._facility_name(to), "can fire it" if fires else "stores it only", ms.free_storage(to)], 12, hud.UI.CREAM)
		said.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		said.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(said)
		hud._button(row, "Show", func():
			hud.focus_asset(to)
			return "")
		hud._button(row, "Keep here", func():
			var no: String = ms.place_from_reserve(key, to)
			if ms.reserve_destinations(key).is_empty(): w.cancel_payload_transfer()
			hud.refresh_side()
			return no if no != "" else "The %s will be kept at the %s." % [weapon_copy.display_name(w, key), hud._facility_name(to)], true, "good")

func _ordnance_place_banner(w: Node, ms: Node, weapon_copy) -> void:
	var pick: Dictionary = w.get("payload_pick") if w.get("payload_pick") != null else {}
	if pick.is_empty():
		return
	var src = pick.get("source")
	if src == null or not (src is Dictionary) or src.get("dead", true):
		w.cancel_payload_transfer()
		return
	var key: String = str(pick.get("key", ""))
	if pick.get("reserve", false):
		_reserve_banner(w, ms, weapon_copy, key)
		return
	var qty: int = maxi(1, int(pick.get("count", 1)))
	var banner: VBoxContainer = hud._card(hud.UI.GOOD)
	var top: HBoxContainer = hud._row(banner)
	top.add_child(_ordnance_thumb(key, 48))
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(info)
	info.add_child(hud._text("SELECT GREEN DESTINATION ON MAP · %s" % weapon_copy.display_name(w, key), 14, hud.UI.GOOD, true))
	_wrap(info, "Moving ×%d from %s. All valid launchers & storage sites are highlighted in GREEN on the map — click any green marker or pick below." % [qty, hud._facility_name(src)], 12, hud.UI.CREAM)
	hud._button(top, "Cancel", func():
		w.cancel_payload_transfer()
		hud.refresh_side()
		return "")
	var dests: Array = ms.valid_destinations(src, key, qty)
	if dests.is_empty():
		_wrap(banner, "No valid destination ready right now. Stop a Submarine/Warship near a supplied Shipyard, park a Bomber at an Airfield, or build/supply an Ammo Depot or Silo.", 12, hud.UI.GOLD)
	else:
		for dst_entity in dests:
			var row: HBoxContainer = hud._row(banner, 6)
			var role_tag: String = "[STORAGE]" if ms.is_storage_only(dst_entity) else "[LAUNCHER]"
			var via_hub: Dictionary = ms._hub_for_pair(src, dst_entity)
			var via_txt: String = (" via %s" % ms.asset_name(via_hub)) if not via_hub.is_empty() and not is_same(via_hub, src) and not is_same(via_hub, dst_entity) else ""
			var desc := "%s %s  ·  %d free slots%s  ·  ~%ds" % [role_tag, hud._facility_name(dst_entity), ms.free_storage(dst_entity), via_txt, ceili(ms.transfer_duration(src, dst_entity, qty))]
			var lbl: Label = hud._text(desc, 12, hud.UI.CREAM)
			lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			row.add_child(lbl)
			hud._button(row, "Show", func():
				hud.focus_asset(dst_entity)
				return "")
			hud._button(row, "Move Here", func():
				var err: String = ms.transfer_or_load(src, dst_entity, key, qty)
				w.cancel_payload_transfer()
				hud.refresh_side()
				return ("Transfer started -> %s" % hud._facility_name(dst_entity)) if err == "" else err, true, "good")
	var hints: Array = ms.blocked_candidate_hints(src, key, qty)
	for h in hints:
		var hrow: HBoxContainer = hud._row(banner, 6)
		var hlbl: Label = hud._text("%s — %s" % [hud._facility_name(h.entity), str(h.reason)], 11, hud.UI.GOLD)
		hlbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hlbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hrow.add_child(hlbl)
		var h_entity: Dictionary = h.entity
		hud._button(hrow, "Show", func():
			hud.focus_asset(h_entity)
			return "")

func _nuclear_status(w: Node) -> void:
	var dc = w.get("defcon")
	if dc == null: return
	var no: String = dc.release_blocked()
	var card: VBoxContainer = hud._card(hud.UI.GOOD if no == "" else hud.UI.GOLD)
	var row: HBoxContainer = hud._row(card)
	var said: Label = hud._text("Nuclear weapons: %s" % ("released, they fire on your word" if no == "" else "locked until you release them (DEFCON 2)"), 13, hud.UI.CREAM, true)
	said.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(said)
	if no != "":
		hud._button(row, "Release", func():
			var msg: String = dc.authorise_release()
			hud.refresh_side()
			return msg, true, "bad").tooltip_text = "Raise posture to DEFCON 2 so nuclear warheads can launch."

## Every weapon you have, one row each: how many, how far, whether it is ready, and one button. With a target chosen from the
## map the rows say what each would do to it, the best first.
func _missiles_fire(w: Node, ms: Node, weapon_copy) -> void:
	var goal = strike_target
	if goal != null and (goal.dead or not is_instance_valid(goal.root) or int(goal.owner) == 0):
		goal = null
		strike_target = null
	if goal != null:
		var head: VBoxContainer = hud._card(hud.UI.BAD)
		var top: HBoxContainer = hud._row(head)
		var name: Label = hud._text("Target: %s of %s" % [goal.def.name, w.diplomacy.name_of(int(goal.owner)).get_slice(" · ", 0)], 16, hud.UI.CREAM, true)
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(name)
		hud._button(top, "Show", func():
			hud.focus_position(goal.root.position)
			return "")
		hud._button(top, "Other target", func():
			strike_target = null
			hud.refresh_side()
			return "")
		_wrap(head, "Choose what to fire. Whatever is still in store is loaded and leaves by itself.", 13, hud.UI.TEXT)
	else:
		_wrap(hud._side_rows, "Pick a weapon, then click its target on the map. Or click an enemy building and press Missile strike.", 13, hud.UI.TEXT)
	for o in ms.strikes.orders:
		var wait: VBoxContainer = hud._card(hud.UI.GOLD)
		var line: HBoxContainer = hud._row(wait)
		var soon: int = ms.strikes.eta(o)
		var said: Label = hud._text("Loading: %s%s%s. %s" % [ms.def_of(o.key).name, " ×%d" % o.left if o.left > 1 else "", " for " + o.place if o.place != "" else "", "Fires in about %d s." % soon if soon > 0 else "Fires as soon as its launcher is ready."], 13, hud.UI.CREAM)
		said.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(said)
		hud._button(line, "Call off", func():
			var msg: String = ms.strikes.call_off(o)
			hud.refresh_side()
			return msg)
	var rows: Array = ms.strikes.options(goal)
	if rows.any(func(r): return ms.category(r.key) == "nuclear"): _nuclear_status(w)
	var best := ""
	for r in rows:
		if goal != null and best == "" and r.worth >= 1000.0: best = r.key
	for guarded in [false, true]:
		var part: Array = rows.filter(func(r): return ms.local_weapon(r.key) == guarded)
		if part.is_empty(): continue
		hud._side_rows.add_child(hud._text("Strategic weapons" if guarded else "Ordinary missiles", 15, hud.UI.GOLD if guarded else hud.UI.GOOD, true))
		_wrap(hud._side_rows, "Nuclear, hypersonic, chemical and biological. Each leaves only from where it lies: its base at home, or a launcher it was moved to." if guarded else "Fired at once from any launcher of yours in reach.", 12, hud.UI.MUTED)
		for r in part: _weapon_row(w, ms, weapon_copy, r, goal, r.key == best and best != "")
	if rows.is_empty(): _no_missiles(w, ms)

func _weapon_row(w: Node, ms: Node, weapon_copy, r: Dictionary, goal, best: bool) -> void:
	var key: String = r.key
	var plan: Dictionary = r.plan
	var can: int = int(plan.now) + int(plan.later)
	var nuclear: bool = ms.category(key) == "nuclear"
	var card: VBoxContainer = hud._card(hud.UI.GOOD if best else (hud.UI.BAD if nuclear else Color(0.24, 0.30, 0.36, 0.9)))
	card.set_meta("weapon", key)
	var row: HBoxContainer = hud._row(card, 10)
	row.add_child(_ordnance_thumb(key, 52))
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(col)
	var km: float = ms.Data.missile_km(w, 0, key)
	var title: Label = hud._text("%s  ×%d%s" % [weapon_copy.display_name(w, key), int(r.count), "   BEST CHOICE" if best else ""], 15, hud.UI.CREAM, true)
	title.tooltip_text = weapon_copy.summary(w, key)
	title.mouse_filter = Control.MOUSE_FILTER_PASS
	col.add_child(title)
	var state := "Ready to fire."
	var tone: Color = hud.UI.GOOD
	if can <= 0:
		state = plan.why
		tone = hud.UI.BAD if plan.far else hud.UI.MUTED
	elif int(plan.now) <= 0:
		state = ("Not on a launcher that reaches: it must be moved first, about %d s." if ms.local_weapon(key) else "In store: loads by itself, about %d s.") % ceili(maxf(plan.wait, 1.0))
		tone = hud.UI.GOLD
	var facts := "Reaches anywhere." if km >= ms.Data.INTERCONTINENTAL else ("Dropped over the target." if km <= 0.0 else "Reaches %s." % ms.Data.Scale.text(km))
	if goal == null: facts += " " + weapon_copy.role(ms.def_of(key), key)
	if goal != null and can > 0:
		facts = "One does no lasting damage to it." if r.need <= 0 else ("One is enough to destroy it." if r.need == 1 else "About %d to destroy it." % r.need)
		if r.stop > 0.005: facts += " Its air defences stop %d%%." % roundi(r.stop * 100.0)
	_wrap(col, facts, 13, hud.UI.TEXT)
	if ms.local_weapon(key): _wrap(col, "Lies at: %s." % ms.whereabouts(key), 13, hud.UI.TEXT)
	_wrap(col, state, 13, tone)
	if goal == null:
		var aim: Button = hud._button(row, "Choose target", func():
			w.begin_missile(key)
			if w.missile_aim == key: w.look_for_targets(key)
			return "", can > 0, "bad" if nuclear else "good")
		aim.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		aim.set_meta("action_help", "Then click the target on the map." if can > 0 else str(plan.why))
		aim.tooltip_text = aim.get_meta("action_help")
		return
	var fire: HBoxContainer = hud._row(row, 4)
	fire.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for n in ([1] if nuclear else [1, 2, 4]):
		if n > 1 and n > can: continue
		var b: Button = hud._button(fire, ("Move, then fire" if ms.local_weapon(key) and int(plan.now) <= 0 and can > 0 else "Fire") if n == 1 else "×%d" % n, func():
			w.strike(key, goal.root.position, n, null, str(goal.def.name))
			hud._mark_side_dirty()
			return "", can > 0, "bad" if nuclear else "good")
		b.set_meta("action_help", ("Fire %d at the %s." % [n, goal.def.name]) if can > 0 else str(plan.why))
		b.tooltip_text = b.get_meta("action_help")

## Nothing in store: what to do about it, in order.
func _no_missiles(w: Node, ms: Node) -> void:
	var card: VBoxContainer = hud._card(hud.UI.GOLD)
	card.add_child(hud._text("You have no missiles yet", 16, hud.UI.CREAM, true))
	var silo: bool = w.buildings.any(func(b): return not b.dead and b.owner == 0 and b.key == "missileSilo")
	var built: bool = w.buildings.any(func(b): return not b.dead and b.owner == 0 and b.key == "missileSilo" and b.built)
	_wrap(card, "1. Build a Missile Silo. While you place it, a ring shows how far its missiles will reach.%s" % ("  Done." if built else ("  Being built." if silo else "")), 13, hud.UI.GOOD if built else hud.UI.TEXT)
	_wrap(card, "2. Produce a missile. It goes into store by itself.", 13, hud.UI.TEXT)
	_wrap(card, "3. Come back here, press Choose target and click the enemy.", 13, hud.UI.TEXT)
	var row: HBoxContainer = hud._row(card)
	if not silo:
		var why: String = hud.build_blocked("missileSilo")
		var b: Button = hud._button(row, "Build a Missile Silo", func():
			hud._show_side("")
			w.begin_placement("missileSilo")
			return "", why == "", "good")
		b.tooltip_text = why
		if why != "": _wrap(card, why, 13, hud.UI.GOLD)
	elif built:
		hud._button(row, "Produce missiles", func():
			ordnance_tab = "produce"
			hud.refresh_side()
			return "", true, "good")

func _missiles_produce(w: Node, ms: Node, weapon_copy) -> void:
	var sites: Array = w.buildings.filter(func(b): return not b.dead and b.owner == 0 and b.built and b.key in ["strategicComplex", "missileSilo", "specialLab"])
	if sites.is_empty():
		_no_missiles(w, ms)
		return
	var seen := {}
	for site in sites:
		# One list for each kind of site; the work goes to the one with the shortest queue.
		if seen.has(site.key): continue
		seen[site.key] = true
		var same: Array = sites.filter(func(b): return b.key == site.key)
		same.sort_custom(func(a, b): return a.queue.size() < b.queue.size())
		var at: Dictionary = same[0]
		var waiting := 0
		for b in same: waiting += b.queue.size()
		hud._side_rows.add_child(hud._text("%s%s  ·  %d being made" % [str(site.def.name), " ×%d" % same.size() if same.size() > 1 else "", waiting], 15, hud.UI.GOLD, true))
		for m_key in ms.listed_at(site.key):
			var key: String = m_key
			var why: String = ms.locked(key)
			var card: VBoxContainer = hud._card()
			var row: HBoxContainer = hud._row(card, 10)
			row.add_child(_ordnance_thumb(key, 44))
			var col := VBoxContainer.new()
			col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(col)
			var km: float = ms.Data.missile_km(w, 0, key)
			col.add_child(hud._text(weapon_copy.display_name(w, key), 14, hud.UI.CREAM, true))
			_wrap(col, "%s %s  You have %d." % ["Reaches anywhere." if km >= ms.Data.INTERCONTINENTAL else ("Dropped over the target." if km <= 0.0 else "Reaches %s." % ms.Data.Scale.text(km)), why + "." if why != "" else "Costs %s." % hud.cost_text(ms.production_cost(key)), ms.strikes.stored(key)], 13, hud.UI.MUTED if why != "" else hud.UI.TEXT)
			var b: Button = hud._button(row, "Produce", func():
				var err: String = ms.produce(at, key)
				hud.refresh_side()
				return ("%s is being made." % weapon_copy.display_name(w, key)) if err == "" else err, why == "", "good")
			b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			b.tooltip_text = why if why != "" else weapon_copy.summary(w, key)

## The Missiles window: which weapon at which target. Storage and moving by hand have tabs of their own, for whoever wants them.
func ordnance() -> void:
	var w: Node = hud.world
	var ms: Node = w.missiles
	if ms == null:
		return
	var weapon_copy := preload("res://scripts/weapon_copy.gd")
	var own_jobs: Array = ms.transfers.filter(func(j): return j.owner == 0)
	_ordnance_place_banner(w, ms, weapon_copy)
	_tabs([["Fire", "warheads"], ["Produce", "produce"], ["Storage", "platforms"], ["On the road (%d)" % own_jobs.size(), "transfers"]], ordnance_tab, func(v): ordnance_tab = v)
	if ordnance_tab == "warheads":
		_missiles_fire(w, ms, weapon_copy)
		return
	if ordnance_tab == "produce":
		_missiles_produce(w, ms, weapon_copy)
		return

	if ordnance_tab == "transfers":
		if own_jobs.is_empty():
			hud._side_rows.add_child(hud._text("No active weapon transfers or loading operations.", 13, hud.UI.MUTED))
			return
		hud._side_rows.add_child(hud._text("ACTIVE TIMED TRANSFERS", 13, hud.UI.GOLD, true))
		for job in own_jobs:
			var card: VBoxContainer = hud._card(hud.UI.GOLD)
			var src_name: String = hud._facility_name(job.source) if job.source != null and not job.source.dead else "Lost source"
			var dst_name: String = hud._facility_name(job.destination) if job.destination != null and not job.destination.dead else "Lost destination"
			var row: HBoxContainer = hud._row(card, 10)
			row.add_child(_ordnance_thumb(str(job.key), 42))
			var col := VBoxContainer.new()
			col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(col)
			col.add_child(hud._text("%s ×%d" % [weapon_copy.display_name(w, str(job.key)), int(job.count)], 13, hud.UI.CREAM, true))
			_wrap(col, "%s -> %s  ·  %s (~%.0fs)" % [src_name, dst_name, str(job.status), maxf(0.0, float(job.remaining))], 12, hud.UI.TEXT)
			var jid := int(job.id)
			var jref2: Dictionary = job
			var ref_asset: Dictionary = job.destination if job.destination != null and not job.destination.dead else (job.source if job.source != null else {})
			var act_row: HBoxContainer = hud._row(col, 6)
			hud._button(act_row, "Show", func():
				hud.focus_position(jref2.position)
				return "")
			hud._button(act_row, "Cancel", func():
				var err: String = ms.cancel_transfer(jref2)
				hud.refresh_side()
				return "Transfer cancelled." if err == "" else err)
			hud._button(act_row, "Manage", func():
				hud._manage_payload_job(ref_asset, jid)
				return "")
		return

	# "platforms" tab: Strictly whitelisted storage sites & launch platforms (never civilian buildings).
	_wrap(hud._side_rows, "Choose where a missile waits, and fire it from there when you need it. You need not: a strike finds and loads what it uses.", 13, hud.UI.TEXT)
	for key in ms.types():
		if int(ms.unassigned.get(key, 0)) > 0: _wrap(hud._card(hud.UI.GOLD), "%s ×%d in reserve. Select a Strategic Complex, Special Lab or Ammo Depot to put it there." % [weapon_copy.display_name(w, key), int(ms.unassigned[key])], 13, hud.UI.CREAM)
	_reserve(w, ms, weapon_copy)
	var assets: Array = []
	for b in w.buildings:
		if not b.dead and b.owner == 0 and b.built and b.key in ms.STORAGE_FACILITIES and ms.storage_slots(b) > 0:
			assets.append(b)
	for u in w.units:
		if not u.dead and u.owner == 0 and u.key in ms.LAUNCH_UNITS and ms.storage_slots(u) > 0:
			assets.append(u)
	if assets.is_empty():
		hud._side_rows.add_child(hud._text("Build an Ammo Depot, Missile Silo, Strategic Complex, Special Lab, Shipyard, Airfield, or a missile-capable ship/aircraft.", 12, hud.UI.MUTED))
	for asset in assets:
		var slots: int = ms.storage_slots(asset)
		var free_s: int = ms.free_storage(asset)
		var used_s: int = maxi(0, slots - free_s)
		var has_nuke := false
		var items: Array = []
		for key in ms.types():
			var cnt: int = ms.local_count(asset, key)
			if cnt > 0:
				items.append([key, cnt])
				if ms.category(key) == "nuclear":
					has_nuke = true
		var role_txt: String = "Storage" if ms.is_storage_only(asset) else "Launcher"
		var card: VBoxContainer = hud._card(hud.UI.BAD if has_nuke else (hud.UI.GOOD if not items.is_empty() else Color(0.24, 0.30, 0.36, 0.9)))
		var status_bits := PackedStringArray([role_txt, "%d/%d used" % [used_s, slots]])
		if asset.get("is_building", false):
			if not asset.get("supplied", true):
				status_bits.append("unsupplied")
		elif asset.get("fly", false):
			var at_af: bool = not ms.service_hub_for(asset).is_empty()
			status_bits.append("at Airfield" if at_af else "%s — Needs Airfield" % str(asset.get("air_state", "airborne")).replace("taxi_in", "taxiing").replace("taxi_out", "taxiing"))
		elif asset.get("naval", false):
			var at_sy: bool = not ms.service_hub_for(asset).is_empty()
			status_bits.append("at Shipyard" if at_sy else "at Sea — Needs Shipyard")
		var top: HBoxContainer = hud._row(card)
		var title_lbl: Label = hud._text("%s  ·  %s" % [hud._facility_name(asset), ", ".join(status_bits)], 13, hud.UI.CREAM, true)
		title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(title_lbl)
		var target_asset: Dictionary = asset
		hud._button(top, "Show", func():
			hud.focus_asset(target_asset)
			return "")
		if items.is_empty():
			card.add_child(hud._text("Empty (%d free slot(s))" % free_s, 12, hud.UI.MUTED))
		for entry in items:
			var key: String = entry[0]
			var cnt: int = entry[1]
			var is_ready: bool = ms.ready_platforms(key).any(func(p): return is_same(p, target_asset))
			var row: HBoxContainer = hud._row(card, 8)
			row.add_child(_ordnance_thumb(key, 36))
			var w_lbl: Label = hud._text("%s  ×%d  (%s)" % [weapon_copy.display_name(w, key), cnt, "ready to fire" if is_ready else "stored"], 12, hud.UI.BAD if ms.category(key) == "nuclear" else hud.UI.TEXT)
			w_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(w_lbl)
			hud._button(row, "Move", func():
				w.begin_payload_transfer(target_asset, key)
				hud.refresh_side()
				return "")
			if not ms.local_weapon(key):
				var back: Button = hud._button(row, "To reserve", func():
					var no: String = ms.return_to_reserve(target_asset, key)
					hud.refresh_side()
					return no if no != "" else "The %s is back in the reserve." % weapon_copy.display_name(w, key))
				back.tooltip_text = "Puts one back in the shared reserve, which any launcher can fire."
			var lock_why: String = ms.locked(key)
			if is_ready:
				var lb: Button = hud._button(row, "Fire from here", func():
					w.begin_missile(key, target_asset)
					return "", lock_why == "", "good")
				lb.tooltip_text = lock_why if lock_why != "" else "Select a target on the map"
		if free_s > 0 and not target_asset.get("is_building", false) and not ms.service_hub_for(target_asset).is_empty():
			var load_row: HBoxContainer = null
			for key in ms.types():
				if not ms.storage_accepts(target_asset, key):
					continue
				var can_pull: bool = w.buildings.any(func(b): return not b.dead and b.owner == 0 and b.built and ms.local_count(b, key) > 0 and ms.transfer_blocked(b, target_asset, key) == "")
				if not can_pull:
					continue
				if load_row == null:
					load_row = hud._row(card)
				var k_load: String = key
				hud._button(load_row, "Load %s" % weapon_copy.display_name(w, k_load), func():
					var err: String = ms.quick_load_onto(target_asset, k_load, 1)
					hud.refresh_side()
					return "Loading %s onto %s." % [weapon_copy.display_name(w, k_load), hud._facility_name(target_asset)] if err == "" else err, true, "good")

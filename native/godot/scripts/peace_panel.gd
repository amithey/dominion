extends RefCounted
## Two pages of the Diplomacy window (side_panels.gd): "Blocs" and "Peace" (blocs.gd, accords.gd, peace_missions.gd).

static func _line(hud: Node, parent: Control, text: String, colour: Color, size := 13) -> Label:
	var l: Label = hud._text(text, size, colour)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(l)
	return l

static func _wrap(hud: Node, parent: Control) -> HFlowContainer:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", 6)
	f.add_theme_constant_override("v_separation", 6)
	f.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(f)
	return f

static func _do(hud: Node, parent: Control, text: String, action: Callable, why := "", tip := "", tone := "") -> void:
	var b: Button = hud._button(parent, text, action, why == "", tone)
	b.tooltip_text = why + "." if why != "" else tip
	b.set_meta("action_help", b.tooltip_text)

static func _past(hud: Node, log: Array) -> void:
	if log.is_empty(): return
	var card: VBoxContainer = hud._card()
	card.add_child(hud._text("What happened", 16, hud.UI.GOLD, true))
	log = log.duplicate()
	log.sort_custom(func(a, b): return float(a[0]) > float(b[0]))
	for h in log.slice(0, 7):
		var said: String = h[1]
		_line(hud, card, "%s  %s." % [hud.needs.clock(float(h[0])), said.left(1).to_upper() + said.substr(1)], hud.UI.MUTED)

# ---------------------------------------------------------------- blocs

static func blocs(hud: Node) -> void:
	var w: Node = hud.world
	var B: RefCounted = w.blocs
	if B == null or not B.enabled():
		hud._side_rows.add_child(hud._text("There are no blocs in this kind of match.", 14, hud.UI.MUTED))
		return
	for kind in B.KINDS:
		var k: Dictionary = B.KINDS[kind]
		var here: Array = B.list.filter(func(b): return b.kind == kind)
		for bloc in here: _bloc(hud, bloc)
		if B.of(0, kind).is_empty():
			var card: VBoxContainer = hud._card()
			card.add_child(hud._text(k.name, 16, hud.UI.GOLD, true))
			_line(hud, card, k.words, hud.UI.TEXT)
			var with: Array = B.partners(0, kind)
			if not with.is_empty(): _line(hud, card, "They would found one with you: %s." % B._names(with.slice(0, B.most() - 1)), hud.UI.BRIGHT)
			_do(hud, hud._row(card, 6), "Found one (%d influence)" % int(B.FOUND_COST), func(): return B.found(0, kind), B.found_blocked(0, kind), "You invite everyone who is close enough", "good")
	_past(hud, B.history)

static func _bloc(hud: Node, bloc: Dictionary) -> void:
	var w: Node = hud.world
	var B: RefCounted = w.blocs
	var mine: bool = 0 in bloc.members
	var card: VBoxContainer = hud._card(hud._nation_colour(int(bloc.lead)))
	var head: HBoxContainer = hud._row(card, 6)
	var name: Label = hud._text(bloc.name, 17, hud.UI.CREAM, true)
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(name)
	hud._pill(head, B.KINDS[bloc.kind].name, hud.UI.GOLD)
	var row := _wrap(hud, card)
	for m in bloc.members: hud._pill(row, w.diplomacy.name_of(m) if m > 0 else "You", hud._nation_colour(m))
	var c := float(bloc.cohesion)
	hud._meter(card, c, 100.0, Color("c0564a").lerp(Color("5fae63"), c / 100.0), "Cohesion %d%%" % roundi(c)).tooltip_text = "How firmly they stand together. Friendship, exercises and common decisions raise it; quarrels and broken promises lower it."
	if bloc.kind == "trade": _line(hud, card, "It pays each member $%.1f a second." % (B.pays(bloc) / B.TURN), hud.UI.TEXT)
	if mine and not B.meeting.is_empty() and int(B.meeting.bloc) == int(bloc.id):
		_line(hud, card, "The members meet. What should they decide? %d seconds." % maxi(0, int(float(B.meeting.until) - w.game_time)), hud.UI.BRIGHT, 14)
		for key in B.meeting.choices:
			_do(hud, hud._row(card, 6), B.words(bloc, key), B.vote.bind(key), "", B.words(bloc, key, 1), "good")
			_line(hud, card, B.words(bloc, key, 1), hud.UI.MUTED)
	elif mine: _line(hud, card, "Next meeting in about %d minutes." % maxi(1, ceili((float(bloc.meets) - w.game_time) / 60.0)), hud.UI.MUTED)
	if mine:
		_do(hud, hud._row(card, 6), "Leave", B.leave.bind(bloc, 0), "", "Relations with every member suffer, and the treaties it gave you end", "bad")
		return
	var against: Dictionary = B.against(bloc, 0)
	var blocked: String = B.join_blocked(bloc, 0)
	for m in against:
		var line: HBoxContainer = hud._row(card, 6)
		_line(hud, line, "%s votes no: %s." % [w.diplomacy.name_of(m), against[m]], hud.UI.BAD)
		if blocked == "": _do(hud, line, "Persuade (%d influence)" % int(B.PERSUADE_COST), B.persuade.bind(m), "" if float(w.standoffs.influence[0]) >= B.PERSUADE_COST else "Not enough influence", "Relations with them improve by %d" % int(B.WARMS))
	if against.is_empty() and blocked == "": _line(hud, card, "Every member would vote for you.", hud.UI.BRIGHT)
	_do(hud, hud._row(card, 6), "Ask to join", B.apply.bind(bloc), blocked, "Every member has to agree", "good" if against.is_empty() else "")

# ---------------------------------------------------------------- peace

static func peace(hud: Node) -> void:
	var w: Node = hud.world
	var M: RefCounted = w.missions
	var A: RefCounted = w.accords
	if A == null or not A.enabled():
		hud._side_rows.add_child(hud._text("There is no peace to keep in this kind of match.", 14, hud.UI.MUTED))
		return
	for m in M.list: _mission(hud, m)
	if M.list.is_empty(): hud._side_rows.add_child(hud._text("No call for your troops now.", 13, hud.UI.MUTED))
	_training(hud)
	_treaties(hud)
	_mediation(hud)
	_past(hud, M.history + A.history)

static func _mission(hud: Node, m: Dictionary) -> void:
	var w: Node = hud.world
	var M: RefCounted = w.missions
	var k: Array = M.KINDS[m.kind]
	var card: VBoxContainer = hud._card(Color("8fc7ee"))
	card.add_child(hud._text(M.title(m), 17, hud.UI.CREAM, true))
	_line(hud, card, M.words(m), hud.UI.TEXT)
	_line(hud, card, "%s, for %d seconds on the spot. %s." % [M.WHAT[m.kind], int(k[2]), k[5] if int(m.who) != 0 or m.kind != "relief" else "The damage is mended and your people stand behind you"], hud.UI.MUTED)
	if m.state == "going":
		hud._meter(card, float(m.held), float(k[2]), Color("5f9fc8"), "%d of %d units there · %d seconds left" % [int(m.here), M.need(m), M.seconds_left(m)])
	else: _line(hud, card, "They wait %d seconds for an answer." % M.seconds_left(m), hud.UI.MUTED)
	var row := _wrap(hud, card)
	_do(hud, row, "Send the nearest troops", M.send.bind(m), "", "Takes it on. Every nation at peace with you lets them through, and they come home afterwards", "good")
	_do(hud, row, "Show me", func():
		hud.close_windows()
		hud.needs._go(M.spot(m)), "", "Move the camera there")
	if m.kind == "relief" and int(m.who) != 0: _do(hud, row, "Send $%d" % int(M.MONEY), M.pay.bind(m), "" if float(w.economy.res.money) >= M.MONEY else "Not enough money", "Money instead of troops: worth less to them")
	if m.state == "open": _do(hud, row, "Not now", M.decline.bind(m))

static func _training(hud: Node) -> void:
	var w: Node = hud.world
	var M: RefCounted = w.missions
	var card: VBoxContainer = hud._card()
	card.add_child(hud._text("Train with a friend", 16, hud.UI.GOLD, true))
	_line(hud, card, "Three of your units and some of theirs, for a minute. %s." % M.KINDS.exercise[5], hud.UI.TEXT)
	var any := false
	for id in range(1, w.diplomacy.n):
		if w.diplomacy.defeated(id) or M.exercise_blocked(id).begins_with("It takes relations"): continue
		any = true
		var row: HBoxContainer = hud._row(card, 6)
		_line(hud, row, w.diplomacy.name_of(id), hud._nation_colour(id).lightened(0.4), 14)
		_do(hud, row, "Here", M.exercise.bind(id, false), M.exercise_blocked(id), "On your land, near the capital", "good")
		_do(hud, row, "There", M.exercise.bind(id, true), M.exercise_blocked(id), "On their land, near their capital")
	if not any: _line(hud, card, "Nobody is close enough: it takes relations of +25.", hud.UI.MUTED)

static func _treaties(hud: Node) -> void:
	var w: Node = hud.world
	var A: RefCounted = w.accords
	var c: Dictionary = A.conference
	var card: VBoxContainer = hud._card(hud.UI.GOLD if not c.is_empty() else Color(0, 0, 0, 0))
	card.add_child(hud._text("World conference" if not c.is_empty() else "Treaties of many nations", 16, hud.UI.GOLD, true))
	if not c.is_empty():
		_line(hud, card, "%s, called by %s. It closes in %d seconds; half of the world has to sign." % [A.TREATIES[c.key].name, A._name(int(c.host)), maxi(0, int(float(c.until) - w.game_time))], hud.UI.CREAM, 14)
		_line(hud, card, A.describe(c.key, int(c.limit)), hud.UI.TEXT)
		if c.key == "arms": _line(hud, card, "You have %d now." % A.army(0), hud.UI.BAD if A.army(0) > int(c.limit) else hud.UI.BRIGHT)
		for id in range(1, w.diplomacy.n):
			if w.diplomacy.defeated(id): continue
			var v: float = A.leaning(id)
			var row: HBoxContainer = hud._row(card, 6)
			_line(hud, row, "%s: %s" % [w.diplomacy.name_of(id), A.word_for(v) if id != int(c.host) else "the host"], hud.UI.BRIGHT if v > 0.0 else hud.UI.MUTED, 14)
			if v <= 0.3: _do(hud, row, "Talk to them (%d influence)" % int(A.PERSUADE_COST), A.persuade.bind(id), "" if float(w.standoffs.influence[0]) >= A.PERSUADE_COST else "Not enough influence", "Moves them toward signing")
		var mine: HBoxContainer = hud._row(card, 6)
		if int(c.mine) != 1: _do(hud, mine, "We will sign", A.sign_it.bind(true), "", "You are bound by it once it closes", "good")
		if int(c.mine) != 0: _do(hud, mine, "We will not sign", A.sign_it.bind(false))
		if int(c.mine) >= 0: _line(hud, card, "You sign." if int(c.mine) == 1 else "You do not sign.", hud.UI.BRIGHT)
		return
	for key in A.TREATIES:
		var t: Dictionary = A.TREATIES[key]
		if A.treaties.has(key):
			var now: Dictionary = A.treaties[key]
			_line(hud, card, "%s: in force." % t.name, hud.UI.CREAM, 14)
			_line(hud, card, "Signed by %s. %s" % [", ".join(PackedStringArray(now.members.map(A._name))), A.describe(key, int(now.limit))], hud.UI.TEXT)
			if A.signed(0, key): _do(hud, hud._row(card, 6), "Leave the treaty", A.withdraw.bind(0, key), "", "Relations and credibility suffer, but less than if you broke it", "bad")
		else:
			_line(hud, card, t.name, hud.UI.CREAM, 14)
			_line(hud, card, A.describe(key), hud.UI.TEXT)
			_do(hud, hud._row(card, 6), "Call a conference (%d influence)" % int(A.HOST_COST), A.convene.bind(0, key), A.call_blocked(0, key), "You are the host: it brings influence if the treaty is signed", "good")

static func _mediation(hud: Node) -> void:
	var w: Node = hud.world
	var A: RefCounted = w.accords
	var list: Array = A.troubles(0)
	var card: VBoxContainer = hud._card()
	card.add_child(hud._text("Make peace between others", 16, hud.UI.GOLD, true))
	if list.is_empty():
		_line(hud, card, "No two nations are in a quarrel or at war now.", hud.UI.MUTED)
		return
	for t in list.slice(0, 4):
		_line(hud, card, "%s and %s: %s" % [w.diplomacy.name_of(t.a), w.diplomacy.name_of(t.b), "at war" if t.war else "a quarrel"] + (" over %s." % t.over if t.over != "" else "."), hud.UI.BAD if t.war else hud.UI.CREAM, 14)
		var row := _wrap(hud, card)
		for how in A.WAYS:
			var way: Array = A.WAYS[how]
			var price := "%d influence" % int(way[1]) + (", $%d" % int(way[2]) if float(way[2]) > 0.0 else "")
			_do(hud, row, "%s (%d%%)" % [way[0], roundi(A.chance(t.a, t.b, how) * 100.0)], A.mediate.bind(t.a, t.b, how), A.mediate_blocked(t.a, t.b, how), "%s It costs %s" % [way[4], price])

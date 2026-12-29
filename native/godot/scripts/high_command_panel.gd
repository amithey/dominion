extends RefCounted
## The High Command tab of the Defence window (side_panels.gd, key K). The rules are in high_command.gd.

const Command := preload("res://scripts/high_command.gd")

static func _line(hud: Node, parent: Control, text: String, colour: Color, size := 13) -> Label:
	var l: Label = hud._text(text, size, colour)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(l)
	return l

static func draw(panels: RefCounted) -> void:
	var hud: Node = panels.hud
	var s: RefCounted = hud.world.staff
	if s == null: return
	_line(hud, hud._side_rows, "Four generals who run the whole war. What they give works for all your forces, and each has a price. They do not move your soldiers. A new one needs a minute to take over.", hud.UI.MUTED)
	_now(hud, s)
	_line(hud, hud._side_rows, "The commander of a single division is chosen under Divisions.", hud.UI.MUTED, 12)
	for post in Command.POSTS: _post(hud, s, post)
	_rivals(hud, s)

## All that they change at this moment, together.
static func _now(hud: Node, s: RefCounted) -> void:
	var text: String = s.now_text(0)
	_line(hud, hud._side_rows, "Now, for all your forces: " + text if text != "" else "Now: nothing yet. Appoint a general below.", hud.UI.CREAM if text != "" else hud.UI.MUTED)

static func _general(hud: Node, parent: Control, g: Dictionary) -> void:
	_line(hud, parent, "%s. %s" % [Command.SCHOOLS[g.post][g.school].name, Command.SCHOOLS[g.post][g.school].words], hud.UI.TEXT)
	_line(hud, parent, Command.effects_text(g, "fx"), hud.UI.GOOD)
	_line(hud, parent, Command.effects_text(g, "price"), hud.UI.BAD)

static func _post(hud: Node, s: RefCounted, post: String) -> void:
	var w: Node = hud.world
	var g: Dictionary = s.holder(0, post)
	var card: VBoxContainer = hud._card(hud.UI.GOLD if not g.is_empty() else Color(0, 0, 0, 0))
	card.add_child(hud._text(Command.POSTS[post][0], 16, hud.UI.CREAM, true))
	if g.is_empty():
		_line(hud, card, "Held by a deputy, who changes nothing. %s." % Command.POSTS[post][1], hud.UI.MUTED)
	else:
		var head: HBoxContainer = hud._row(card, 6)
		_line(hud, head, "%s  ·  skill %d of 5" % [g.name, int(g.skill)], hud.UI.CREAM, 15)
		if not s.settled(g): hud._pill(head, "Takes over in %d s" % ceili(float(g.ready_at) - w.game_time), hud.UI.GOLD)
		elif s.dangerous(g): hud._pill(head, "A DANGER TO YOU", hud.UI.BAD)
		_general(hud, card, g)
		_line(hud, card, "%s  ·  loyalty %d  ·  fame %d" % [Command.temper(g), int(g.loyalty), int(g.fame)], hud.UI.MUTED)
		if post == "chief": _chief(hud, s, card, g)
		var row: HBoxContainer = hud._row(card)
		var off: Button = hud._button(row, "Relieve of command", func(): return s.dismiss(post), true, "bad")
		var cost: Array = Command.parting(g)
		off.tooltip_text = "War support -%d, and the army's temper -%d: the more famous the general, the more." % [roundi(cost[0]), roundi(cost[1])]
	var rows: Array = s.offers.get(post, [])
	if rows.is_empty(): return
	card.add_child(hud._text("%s  ·  others in %ds" % ["To take over" if not g.is_empty() else "Candidates", maxi(0, ceili(s.next_offer - w.game_time))], 14, hud.UI.CREAM, true))
	for i in range(rows.size()):
		var c: Dictionary = rows[i]
		if i > 0 and g.is_empty(): card.add_child(HSeparator.new())
		var row: HBoxContainer = hud._row(card)
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(col)
		_line(hud, col, "%s  ·  skill %d  ·  %s" % [c.name, int(c.skill), Command.temper(c).split(":")[0].to_lower()], hud.UI.CREAM)
		if g.is_empty(): _general(hud, col, c)
		else: _line(hud, col, Command.SCHOOLS[post][c.school].name, hud.UI.TEXT)
		var fee: float = s.price(c)
		var index := i
		var b: Button = hud._button(row, "Appoint free" if fee <= 0.0 else "Appoint $%d" % int(fee), func(): return s.appoint(post, index), w.economy.res.money >= fee, "good")
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.tooltip_text = "%s\n%s\n%s" % [Command.temper(c), Command.effects_text(c, "fx"), Command.effects_text(c, "price")]

static func _chief(hud: Node, s: RefCounted, card: Control, g: Dictionary) -> void:
	var w: Node = hud.world
	var p: Dictionary = Command.PLANS[g.school]
	if s.plan_on(0):
		hud._meter(card, float(s.desk[0].plan_until) - w.game_time, float(p.time), hud.UI.GOLD, "%s: %d seconds left" % [p.name, ceili(float(s.desk[0].plan_until) - w.game_time)])
	else:
		_line(hud, card, "Asks leave for: %s. %s" % [p.name, p.words], hud.UI.TEXT)
		var why: String = s.plan_blocked(0)
		var b: Button = hud._button(hud._row(card), "Approve $%d" % int(p.cost), func(): return s.approve(0), why == "" and w.economy.res.money >= float(p.cost), "good")
		b.tooltip_text = why if why != "" else "For %d seconds." % int(p.time)
	for id in w.diplomacy.enemies_of(0): _line(hud, card, "On the war with %s: %s" % [w.diplomacy.name_of(id), s.verdict(id).get_slice(": ", 1)], hud.UI.CREAM)

## Who runs the wars of the others: as much of it as your intelligence knows.
static func _rivals(hud: Node, s: RefCounted) -> void:
	var w: Node = hud.world
	var card: VBoxContainer = hud._card(hud.UI.BAD)
	card.add_child(hud._text("Across the border", 16, hud.UI.CREAM, true))
	for id in range(1, w.diplomacy.n):
		var g: Dictionary = s.holder(id, "chief")
		if w.diplomacy.defeated(id) or g.is_empty(): continue
		var known: float = float(w.espionage.intel.get(id, 0.0)) if w.espionage != null else 0.0
		var words := "%s: %s, %s" % [w.diplomacy.name_of(id), g.name, str(Command.SCHOOLS.chief[g.school].name).to_lower()]
		if known >= 40.0: words += ". Skill %d. %s" % [int(g.skill), Command.temper(g).split(":")[0]]
		_line(hud, card, words, hud.UI.TEXT)
	_line(hud, card, "With intelligence of 40 on a nation you also learn how able its chief is, and whether the government hears the truth.", hud.UI.MUTED)

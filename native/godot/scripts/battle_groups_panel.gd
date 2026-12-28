extends RefCounted
## The Battle groups tab of the Defence window (side_panels.gd, key K). The rules are in generals.gd.

const Generals := preload("res://scripts/generals.gd")
const Line := preload("res://scripts/high_command_panel.gd")
const LISTED := 4   # kinds of unit named on a card before "and others"

static func draw(panels: RefCounted) -> void:
	var hud: Node = panels.hud
	var g: RefCounted = hud.world.generals
	if g == null: return
	Line._line(hud, hud._side_rows, "Buy as many groups as you can afford. Each brings a commander, whose skills work for the units of that group only. Commanders give no orders: you move the units.", hud.UI.MUTED)
	var tabs: HBoxContainer = hud._row(hud._side_rows, 3)
	for branch in Generals.BRANCHES:
		var b := Button.new()
		b.text = "%s (%d)" % [Generals.BRANCHES[branch].name, g.of(0, branch).size()]
		b.toggle_mode = true
		b.button_pressed = panels.group_branch == branch
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 32
		b.set_meta("action_help", "Your groups of %s, and new ones to buy." % Generals.BRANCHES[branch].units)
		b.pressed.connect(func():
			panels.group_branch = branch
			panels.group_buying = false
			hud.refresh_side())
		tabs.add_child(b)
	var branch: String = panels.group_branch
	var mine: Array = g.of(0, branch)
	var no: String = g.closed(0, branch)
	if no != "":
		if mine.is_empty(): Line._line(hud, hud._card(), no, hud.UI.MUTED)
	elif mine.is_empty() or panels.group_buying: _offer(panels, g, branch)
	else:
		var open: Button = hud._button(hud._row(hud._side_rows), "Buy another group: $%d" % int(g.hire_cost()), func(): panels.group_buying = true, true, "good")
		open.set_meta("action_help", "See the candidates to lead it.")
	for one in mine: _group(hud, g, one)
	_rivals(hud, g)

static func _traits(hud: Node, parent: Control, g: Dictionary) -> void:
	for t in g.traits: Line._line(hud, parent, "%s: %s" % [Generals.TRAITS[t].name, Generals.TRAITS[t].desc], hud.UI.TEXT, 12)

## "6 M1A2 Abrams, 3 Rifle Squad": what a group is made of.
static func _made_of(w: Node, men: Array) -> String:
	var count := {}
	for u in men:
		var name: String = str(w.unit_defs.get(u.key, {}).get("name", u.key))
		count[name] = int(count.get(name, 0)) + 1
	var kinds: Array = count.keys()
	kinds.sort_custom(func(a, b): return count[a] > count[b])
	var words := PackedStringArray(kinds.slice(0, LISTED).map(func(k): return "%d × %s" % [count[k], k]))
	return ", ".join(words) + (" and others" if kinds.size() > LISTED else "")

static func _group(hud: Node, g: RefCounted, one: Dictionary) -> void:
	var w: Node = hud.world
	var men: Array = g.members(one)
	var most: int = Generals.capacity(one)
	var away: int = g._strength_on_paper(one) - men.size()
	var hurt: bool = float(one.wounded_until) > w.game_time
	var card: VBoxContainer = hud._card(hud.UI.BAD if hurt else hud.UI.GOLD)
	var head: HBoxContainer = hud._row(card, 6)
	Line._line(hud, head, "%s  ·  %d of %d units" % [Generals.title(one), men.size() + away, most], hud.UI.CREAM, 16)
	if hurt: hud._pill(head, "NO COMMANDER: %d S" % ceili(float(one.wounded_until) - w.game_time), hud.UI.BAD)
	elif men.size() + away == 0: hud._pill(head, "NEEDS UNITS", hud.UI.GOLD)
	Line._line(hud, card, "%s  ·  level %d  ·  %d kills%s" % [one.name, int(one.level), int(one.kills), "  ·  skills +%d%%" % roundi((Generals.strength(one) - 1.0) * 100.0) if int(one.level) > 1 else ""], hud.UI.CREAM)
	_traits(hud, card, one)
	if not men.is_empty(): Line._line(hud, card, _made_of(w, men) + ".", hud.UI.MUTED, 12)
	if away > 0: Line._line(hud, card, "%d aboard transports." % away, hud.UI.MUTED, 12)
	if one.branch == "air" and one.post != null and not hurt: Line._line(hud, card, "Leads from your %s." % str(one.post.def.name), hud.UI.MUTED, 12)
	elif one.unit != null and not one.unit.dead: Line._line(hud, card, "%s your %s (%d%% health)." % ["Leads from" if one.branch == "sea" else "Rides with", w.unit_defs.get(one.unit.key, {}).get("name", one.unit.key), roundi(100.0 * one.unit.hp / one.unit.max_hp)], hud.UI.MUTED, 12)

	var room: int = most - men.size() - away
	var picked: Array = hud._selected_units().filter(func(u): return int(u.owner) == 0 and not u.dead)
	var fit: Array = picked.filter(func(u): return int(u.get("battle_group", 0)) != int(one.id) and g.blocked(one, u) == "")
	var free: Array = g.free_for(one) if room > 0 else []
	var full := "The group is full. Its commander can lead more at the next level." if room <= 0 else ""
	var row: HBoxContainer = hud._row(card)
	var join: Button = hud._button(row, "Add selected", func(): return "%d units joined the %s." % [g.add(one, fit), Generals.title(one)], room > 0 and not fit.is_empty(), "good")
	join.tooltip_text = full if full != "" else ("Select %s on the map first." % Generals.BRANCHES[one.branch].units if fit.is_empty() else "")
	var fill: Button = hud._button(row, "Take free units", func(): return "%d units joined the %s." % [g.add(one, g.free_for(one)), Generals.title(one)], room > 0 and not free.is_empty(), "good")
	fill.tooltip_text = full if full != "" else ("You have no %s outside a group." % Generals.BRANCHES[one.branch].units if free.is_empty() else "")
	var pick: Button = hud._button(row, "Select group", func(): _select(w, men), not men.is_empty())
	pick.tooltip_text = "" if not men.is_empty() else "The group has no units yet."
	var more: HBoxContainer = hud._row(card)
	hud._button(more, "Go to", func():
		var at: Vector3 = g.place_of(one)
		if at != Vector3.INF: w.cam_focus = at, g.place_of(one) != Vector3.INF)
	var inside: Array = picked.filter(func(u): return int(u.get("battle_group", 0)) == int(one.id))
	if not inside.is_empty(): hud._button(more, "Release selected", func(): return "%d units left the %s." % [g.remove(inside), Generals.title(one)])
	if one.branch == "land" and w.divisions != null and men.size() >= w.divisions.FEWEST and not men.any(func(u): return int(u.get("division", 0)) > 0):
		hud._button(more, "Form division", func():
			var d: Dictionary = w.divisions.form(men, 0)
			return "" if d.is_empty() else "The %s is now the %s. Command it from the theatre map." % [Generals.title(one), d.name])
	if int(one.level) >= 2 and one.branch != "sea" and w.staff != null:
		var up: Button = hud._button(more, "Promote", func(): return w.staff.promote(one))
		up.tooltip_text = "Becomes %s, without a fee." % w.staff.POSTS[w.staff.seat_for(one)[0]][0]
	hud._button(more, "Disband group", func(): return g.dismiss(one), true, "bad")

static func _select(w: Node, men: Array) -> void:
	for u in w.units:
		u.selected = false
		u.ring.visible = false
	for u in men:
		if u.dead: continue
		u.selected = true
		u.ring.visible = true
	w.select_building(null)

static func _offer(panels: RefCounted, g: RefCounted, branch: String) -> void:
	var hud: Node = panels.hud
	var w: Node = hud.world
	var cost: float = g.hire_cost()
	var card: VBoxContainer = hud._card()
	card.add_child(hud._text("Buy the next %s  ·  $%d" % [str(Generals.BRANCHES[branch].group).to_lower(), int(cost)], 15, hud.UI.CREAM, true))
	Line._line(hud, card, "Choose who leads it, up to %d %s. The units you have selected join at once. Each further group costs $%d more. Other candidates in %ds." % [Generals.BRANCHES[branch].size, Generals.BRANCHES[branch].units, int(Generals.PRICE_STEP), maxi(0, ceili(g._next_offer - w.game_time))], hud.UI.MUTED, 12)
	for i in range(g.candidates[branch].size()):
		var c: Dictionary = g.candidates[branch][i]
		var row: HBoxContainer = hud._row(card)
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(col)
		Line._line(hud, col, c.name, hud.UI.CREAM)
		_traits(hud, col, c)
		var index := i
		var b: Button = hud._button(row, "Buy group", func():
			panels.group_buying = false
			return g.hire(index, branch), w.economy.res.money >= cost, "good")
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.tooltip_text = "" if w.economy.res.money >= cost else "Another group costs $%d." % int(cost)

static func _rivals(hud: Node, g: RefCounted) -> void:
	var d: Node = hud.world.diplomacy
	var card: VBoxContainer = null
	for i in range(1, d.n):
		if d.defeated(i): continue
		for one in g.of(i):
			if card == null:
				card = hud._card(hud.UI.BAD)
				card.add_child(hud._text("Rival commanders", 15, hud.UI.CREAM, true))
			Line._line(hud, card, "%s, %s, %s: %s" % [d.name_of(i), Generals.title(one), one.name, g.traits_text(one)], hud.UI.TEXT, 12)

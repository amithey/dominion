extends RefCounted
## The Divisions tab of the Defence window (side_panels.gd, key K): form a division, an air wing or a fleet of the units
## you selected and choose who commands it, in one step; then a card for each one you have. Rules: generals.gd, divisions.gd.

const Generals := preload("res://scripts/generals.gd")
const Line := preload("res://scripts/high_command_panel.gd")
const LISTED := 4   # kinds of unit named on a card before "and others"
const GIVES := {
	"land": "A division takes one order as a whole: attack, defend, hold a line. It prepares its attacks and refills itself with new troops.",
	"air": "An air wing is a group of aircraft under one commander.",
	"sea": "A fleet is a group of ships under one commander."}

static func draw(panels: RefCounted) -> void:
	var hud: Node = panels.hud
	var g: RefCounted = hud.world.generals
	if g == null: return
	var picked: Array = hud._selected_units()
	var now: Dictionary = g.choice(picked)
	var all: Array = g.formations(0)
	Line._line(hud, hud._side_rows, "Units fight better together under a commander. The commander's two skills work for every unit of the division. You still give the orders.", hud.UI.MUTED)
	if now.can_form: _form(panels, g, now)
	else: _how(hud, now, all.is_empty())
	# What is selected on the map comes first.
	var first: String = str(now.whole.get("key", now.into.get("key", "")))
	all.sort_custom(func(a, b): return a.key == first and b.key != first)
	for f in all: _card(panels, g, f, picked)
	_reserve(hud, g)
	_rivals(hud, g)

## Nothing to form from: the way to do it.
static func _how(hud: Node, now: Dictionary, none: bool) -> void:
	var card: VBoxContainer = hud._card()
	card.add_child(hud._text("Form a division", 15, hud.UI.CREAM, true))
	var few: int = now.loose.size()
	if few > 0: Line._line(hud, card, "%d selected. A division takes at least %d ground units." % [few, Generals.BRANCHES.land.least], hud.UI.GOLD)
	Line._line(hud, card, "1. Select units on the map: ground units for a division, aircraft for an air wing, ships for a fleet.\n2. Choose a commander here. The division is formed at once.", hud.UI.TEXT)
	if none: Line._line(hud, card, "You have none yet.", hud.UI.MUTED, 12)

## The one step: these units, and who commands them.
static func _form(panels: RefCounted, g: RefCounted, now: Dictionary) -> void:
	var hud: Node = panels.hud
	var w: Node = hud.world
	var B: Dictionary = Generals.BRANCHES[now.branch]
	var card: VBoxContainer = hud._card(hud.UI.GOLD)
	card.add_child(hud._text("New %s  ·  %d units selected" % [str(B.group).to_lower(), now.loose.size()], 16, hud.UI.CREAM, true))
	Line._line(hud, card, made_of(w, now.loose) + ".", hud.UI.TEXT, 13)
	if now.loose.size() > int(B.size): Line._line(hud, card, "The first %d join: that is the most." % B.size, hud.UI.GOLD, 12)
	Line._line(hud, card, GIVES[now.branch], hud.UI.MUTED, 12)
	card.add_child(hud._text("Who commands it?", 15, hud.UI.CREAM, true))
	var units: Array = now.loose
	var branch: String = now.branch
	_people(panels, g, card, branch, units, func(who):
		return _done(hud, g.form(branch, units, who)))
	if branch == "land":
		var row: HBoxContainer = hud._row(card)
		Line._line(hud, row, "Nobody for now. The division works, without skills. You can choose a commander later.", hud.UI.MUTED, 12)
		var b: Button = hud._button(row, "No commander", func():
			return _done(hud, g.form("land", units)))
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER

## The new division is the chosen one. In the region view its orders come up at once, and the window makes way for them.
static func _done(hud: Node, out: Dictionary) -> String:
	if not out.get("division", {}).is_empty() and hud.zoom_ui != null and hud.zoom_ui.made():
		hud.zoom_ui.theatre.choose(out.division)
		if hud.zoom_ui.level == 1: hud._show_side("")
	return out.said

## The commanders to choose from for `units`: those in the reserve, who are free, and the candidates. `take` gets who.
static func _people(panels: RefCounted, g: RefCounted, card: Control, branch: String, units: Array, take: Callable) -> void:
	var hud: Node = panels.hud
	var w: Node = hud.world
	var cost: float = g.hire_cost()
	var rows: Array = g.reserve(branch).map(func(one): return [one, {"reserve": int(one.id)}, 0.0])
	for i in range(g.candidates[branch].size()): rows.append([g.candidates[branch][i], {"candidate": i}, cost])
	var no: String = g.closed(0, branch)
	if no != "":
		Line._line(hud, card, no, hud.UI.MUTED)
		return
	var best := 0
	for i in range(rows.size()):
		if g.suits(rows[i][0].traits, units) > g.suits(rows[best][0].traits, units) + 0.001: best = i
	for i in range(rows.size()):
		var one: Dictionary = rows[i][0]
		var who: Dictionary = rows[i][1]
		var price: float = rows[i][2]
		var row: HBoxContainer = hud._row(card)
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(col)
		var head: HBoxContainer = hud._row(col, 6)
		Line._line(hud, head, str(one.name) + ("  ·  level %d" % int(one.level) if int(one.get("level", 1)) > 1 else ""), hud.UI.CREAM)
		if i == best and rows.size() > 1: hud._pill(head, "BEST FOR THESE UNITS", hud.UI.GOOD)
		skills(hud, col, g, one.traits, units)
		var b: Button = hud._button(row, "Choose free" if price <= 0.0 else "Choose $%d" % int(price), func(): return take.call(who), w.economy.res.money >= price, "good")
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.set_meta("action_help", "%s takes command of these units." % one.name)
		b.tooltip_text = "" if w.economy.res.money >= price else "A new commander costs $%d." % int(price)
	Line._line(hud, card, "Each new commander costs $%d more than the last. Others apply in %ds." % [int(Generals.PRICE_STEP), maxi(0, ceili(g._next_offer - w.game_time))], hud.UI.MUTED, 12)

## What a commander gives, a line for each skill, with how many of `units` it helps.
static func skills(hud: Node, parent: Control, g: RefCounted, traits: Array, units: Array) -> void:
	for e in g.effects(traits, units):
		var whole: bool = units.is_empty() or int(e[1]) == units.size()
		var text: String = str(e[0]) if whole else "%s  (%d of %d units)" % [e[0], e[1], units.size()]
		Line._line(hud, parent, text, hud.UI.GOOD if whole or int(e[1]) > 0 else hud.UI.MUTED, 13)

## "6 × M1A2 Abrams, 3 × Rifle Squad".
static func made_of(w: Node, men: Array) -> String:
	var count := {}
	for u in men:
		var name: String = str(w.unit_defs.get(u.key, {}).get("name", u.key))
		count[name] = int(count.get(name, 0)) + 1
	var kinds: Array = count.keys()
	kinds.sort_custom(func(a, b): return count[a] > count[b])
	var words := PackedStringArray(kinds.slice(0, LISTED).map(func(k): return "%d × %s" % [count[k], k]))
	return ", ".join(words) + (" and others" if kinds.size() > LISTED else "")

static func _card(panels: RefCounted, g: RefCounted, f: Dictionary, picked: Array) -> void:
	var hud: Node = panels.hud
	var w: Node = hud.world
	var one: Dictionary = f.general
	var d: Dictionary = f.division
	var men: Array = f.units
	var away: int = g.away(f)
	var most := int(Generals.BRANCHES[f.branch].size)
	var hurt: bool = not one.is_empty() and float(one.wounded_until) > w.game_time
	var card: VBoxContainer = hud._card(hud.UI.BAD if hurt else hud.UI.GOLD)
	var head: HBoxContainer = hud._row(card, 6)
	Line._line(hud, head, "%s  ·  %d of %d units" % [f.name, men.size() + away, most], hud.UI.CREAM, 16)
	if hurt: hud._pill(head, "COMMANDER BACK IN %d S" % ceili(float(one.wounded_until) - w.game_time), hud.UI.BAD)
	elif one.is_empty(): hud._pill(head, "NO COMMANDER", hud.UI.GOLD)
	if not men.is_empty(): Line._line(hud, card, made_of(w, men) + ("." if away == 0 else ", and %d aboard transports." % away), hud.UI.MUTED, 12)
	if not one.is_empty():
		Line._line(hud, card, "%s gives them:" % one.name, hud.UI.CREAM)
		skills(hud, card, g, one.traits, men)
		var next: int = Generals.LEVELS[int(one.level)] if int(one.level) < Generals.LEVELS.size() else 0
		Line._line(hud, card, "Level %d%s  ·  %d kills%s" % [int(one.level), "" if int(one.level) == 1 else ": skills %d%% stronger" % roundi((Generals.strength(one) - 1.0) * 100.0), int(one.kills), ", next level at %d" % next if next > 0 else ""], hud.UI.MUTED, 12)
		if one.branch == "air" and one.post != null and not hurt: Line._line(hud, card, "Leads from your %s. If it is lost, so may the commander be." % str(one.post.def.name), hud.UI.MUTED, 12)
		elif one.unit != null and not one.unit.dead: Line._line(hud, card, "Rides in your %s (%d%% health). If it is lost, so may the commander be." % [w.unit_defs.get(one.unit.key, {}).get("name", one.unit.key), roundi(100.0 * one.unit.hp / one.unit.max_hp)], hud.UI.MUTED, 12)

	var room: int = most - men.size() - away
	var fit: Array = g.loose(picked, f.branch)
	var inside: Array = picked.filter(func(u): return men.any(func(m): return is_same(m, u)))
	var free: Array = g.free_near(f) if room > 0 else []
	var full := "It is full: %d units is the most." % most if room <= 0 else ""
	var row: HBoxContainer = hud._row(card)
	hud._button(row, "Select units", func(): _select(w, men), not men.is_empty())
	hud._button(row, "Go to", func(): hud.world.world_view.glide(men[0].node.position), not men.is_empty())
	if f.branch == "land":
		hud._button(row, "Give orders", func():
			w.world_view.go_to(1)
			w.world_view.glide(w.divisions.centre(d))
			if hud.zoom_ui != null and hud.zoom_ui.made(): hud.zoom_ui.theatre.choose(d), not men.is_empty(), "good")
	var more: HBoxContainer = hud._row(card)
	if not fit.is_empty(): hud._button(more, "Add %d selected" % fit.size(), func(): return "%d units joined the %s." % [g.join(f, fit), f.name], room > 0, "good").set_meta("action_help", full if full != "" else "The units you selected join it.")
	else:
		var fill: Button = hud._button(more, "Take free units", func(): return "%d units joined the %s." % [g.join(f, g.free_near(f)), f.name], room > 0 and not free.is_empty())
		fill.tooltip_text = full if full != "" else ("Every one of your %s belongs somewhere." % Generals.BRANCHES[f.branch].units if free.is_empty() else "")
	if not inside.is_empty() and inside.size() < men.size(): hud._button(more, "Release %d selected" % inside.size(), func(): return "%d units left the %s." % [g.remove(inside), f.name]).set_meta("action_help", "The units you selected leave it.")
	var changing: bool = panels.division_change == f.key
	hud._button(more, "Cancel" if changing else ("Choose commander" if one.is_empty() else "Change commander"), func(): panels.division_change = "" if changing else f.key, true, "good" if one.is_empty() and not changing else "")
	hud._button(more, "Disband", func(): return g.disband(f), not d.has("lift"), "bad").set_meta("action_help", "Break it up. The units stay with you, and the commander is free to lead others.")
	if not one.is_empty() and int(one.level) >= 2 and one.branch != "sea" and w.staff != null:
		var up: Button = hud._button(more, "Promote", func(): return w.staff.promote(one))
		up.tooltip_text = "Joins the high command as %s, without a fee. A deputy takes over here." % w.staff.POSTS[w.staff.seat_for(one)[0]][0]
	if changing:
		card.add_child(hud._text("Who takes over?" if not one.is_empty() else "Who commands it?", 15, hud.UI.CREAM, true))
		if not one.is_empty(): Line._line(hud, card, "%s goes to the reserve and can lead others, for nothing." % one.name, hud.UI.MUTED, 12)
		_people(panels, g, card, f.branch, men, func(who):
			panels.division_change = ""
			return g.give(f, who))

static func _select(w: Node, men: Array) -> void:
	for u in w.units:
		u.selected = false
		u.ring.visible = false
	for u in men:
		if u.dead: continue
		u.selected = true
		u.ring.visible = true
	w.select_building(null)

## Commanders of yours without units.
static func _reserve(hud: Node, g: RefCounted) -> void:
	var out: Array = g.of(0).filter(func(one): return g.idle(one))
	if out.is_empty(): return
	var card: VBoxContainer = hud._card()
	card.add_child(hud._text("Commanders without units", 15, hud.UI.CREAM, true))
	Line._line(hud, card, "They are paid for. Choose them for nothing when you form something new or change a commander.", hud.UI.MUTED, 12)
	for one in out: Line._line(hud, card, "%s (%s): %s" % [one.name, str(Generals.BRANCHES[one.branch].name).to_lower(), g.traits_text(one)], hud.UI.TEXT, 12)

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

extends RefCounted
## The report at the end of a match (native/FOURTEEN-2027-01.md, 4): how the nations rose and fell, the moments that turned it,
## what it cost each side, and who stood out. Filled into the end dialog by hud.show_end.
##
## The curtain is up: the lines are the true figures (world_stats.gd keeps them beside the published estimates), for every nation.

const UI := preload("res://scripts/ui_theme.gd")
const View := preload("res://scripts/stats_view.gd")
const Vet := preload("res://scripts/veterancy.gd")
const LINES := [["gdp", "Economy"], ["military", "Army"], ["land", "Land"], ["tech", "Technology"]]
const WIDE := 860.0
const COLOURS := {"war": "d98a5c", "capital": "e0b24a", "fallen": "e0b24a", "peace": "8fcf7e", "town": "d9d2bd", "battle": "d98a5c", "era": "8fb8d8"}

## world_stats.gd as it really was.
class Truth extends RefCounted:
	var stats: RefCounted
	func points(id: int, metric: String) -> Array:
		return stats.series.get(id, {}).get(metric, []).map(func(s): return {"t": s.t, "v": s.real})

static func clock(seconds: float) -> String:
	return "%d:%02d" % [int(seconds) / 60, int(seconds) % 60]

## Whether the match was long enough to have something to tell.
static func worth(w: Node) -> bool:
	return w.get("chronicle") != null and w.get("stats") != null and w.stats.series.get(0, {}).get("gdp", []).size() >= 3

static func fill(hud: Node, column: VBoxContainer) -> void:
	var w: Node = hud.world
	var line: Label = hud._text("%s  ·  %s of play  ·  Year %d" % [w.diplomacy.name_of(0), clock(w.game_time), preload("res://scripts/daylight.gd").year(w.game_time)], 14, UI.MUTED)
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(line)
	var halves := HBoxContainer.new()
	halves.add_theme_constant_override("separation", 18)
	column.add_child(halves)
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 480
	halves.add_child(left)
	_chart(hud, left)
	_moments(hud, halves)
	_table(hud, column)
	_stars(hud, column)

static func _chart(hud: Node, parent: Control) -> void:
	var w: Node = hud.world
	var truth := Truth.new()
	truth.stats = w.stats
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 4)
	parent.add_child(tabs)
	var room := VBoxContainer.new()
	parent.add_child(room)
	var group := ButtonGroup.new()
	var ids: Array = w.stats.series.keys()
	ids.sort()
	var draw := func(metric: String) -> void:
		for c in room.get_children():
			room.remove_child(c)
			c.queue_free()
		room.add_child(View.chart(hud, truth, metric, ids, Vector2(480, 210)))
	for pair in LINES:
		var b := Button.new()
		b.name = "Line_" + pair[0]
		b.text = pair[1]
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = pair[0] == "gdp"
		b.add_theme_font_size_override("font_size", UI.px(13))
		b.pressed.connect(func(): draw.call(pair[0]))
		tabs.add_child(b)
	draw.call("gdp")

static func _moments(hud: Node, parent: Control) -> void:
	var box := VBoxContainer.new()
	box.name = "Moments"
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 3)
	parent.add_child(box)
	box.add_child(hud._text("Turning points", 16, UI.CREAM, true))
	var list: Array = hud.world.chronicle.best(9)
	if list.is_empty(): box.add_child(hud._text("A quiet match: no war, and no town changed hands.", 13, UI.MUTED))
	for m in list:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		box.add_child(row)
		var at: Label = hud._text(clock(m.t), 12, UI.MUTED)
		at.custom_minimum_size.x = 44
		at.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(at)
		var what: Label = hud._text(str(m.text), 13, Color(COLOURS.get(m.kind, "d9d2bd")))
		what.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		what.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(what)

## A row for each nation: what it has, what it lost, what it took.
static func _table(hud: Node, parent: Control) -> void:
	var w: Node = hud.world
	var grid := GridContainer.new()
	grid.name = "Tally"
	grid.columns = 8
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 2)
	var hold := ScrollContainer.new()   # (a map of ten nations would push the buttons off the screen)
	hold.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	hold.custom_minimum_size.y = minf(24.0 + 21.0 * w.map.nations.size(), 130.0)
	hold.add_child(grid)
	parent.add_child(hold)
	for head in ["", "Economy", "Land", "Towns taken", "Towns lost", "Units lost", "Units destroyed", "Buildings lost"]:
		var l: Label = hud._text(head, 12, UI.MUTED)
		l.custom_minimum_size.x = 150 if head == "" else 84
		if head != "": l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		grid.add_child(l)
	for id in range(w.map.nations.size()):
		var t: Dictionary = w.chronicle.of(id)
		var gone: bool = w.diplomacy.defeated(id)
		var name: Label = hud._text(("You" if id == 0 else w.diplomacy.name_of(id)) + (" (fell)" if gone else ""), 13, hud._nation_colour(id).lightened(0.35), id == 0)
		name.clip_text = true
		name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		grid.add_child(name)
		var gdp: Array = w.stats.series.get(id, {}).get("gdp", [])
		for v in ["-" if gdp.is_empty() or gone else w.stats.format("gdp", float(gdp[gdp.size() - 1].real)), _land(w, id),
				str(int(t.taken)), str(int(t.towns_lost)), str(int(t.units)), str(int(t.killed)), str(int(t.buildings))]:
			var l: Label = hud._text(v, 13, UI.CREAM if id == 0 else UI.TEXT)
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			grid.add_child(l)

## Its share of all the land that anybody holds.
static func _land(w: Node, id: int) -> String:
	var held := {}
	for o in w.territory.owner_of if w.territory != null else []: held[o] = int(held.get(o, 0)) + 1
	var all := 0
	for o in held: if int(o) >= 0: all += int(held[o])
	return "%d%%" % roundi(float(held.get(id, 0)) / maxf(all, 1) * 100.0)

## The commander and the unit that did the most.
static func _stars(hud: Node, parent: Control) -> void:
	var w: Node = hud.world
	var said := []
	if w.generals != null:
		var mine: Array = w.generals.roster.filter(func(g): return int(g.owner) == 0 and int(g.get("kills", 0)) > 0)
		mine.sort_custom(func(a, b): return int(a.kills) > int(b.kills))
		if not mine.is_empty(): said.append("Your best commander: %s, %d kills." % [mine[0].name, int(mine[0].kills)])
	var vets: Array = w.units.filter(func(u): return int(u.owner) == 0 and not u.dead and Vet.rank(u) > 0)
	vets.sort_custom(func(a, b): return Vet.rank(a) > Vet.rank(b) if Vet.rank(a) != Vet.rank(b) else float(a.get("xp", 0.0)) > float(b.get("xp", 0.0)))
	if not vets.is_empty(): said.append("Most seasoned unit: %s, %s." % [w.unit_defs.get(vets[0].key, {}).get("name", vets[0].key), Vet.rank_name(vets[0]).to_lower()])
	if said.is_empty(): return
	var l: Label = hud._text("  ".join(PackedStringArray(said)), 13, UI.TEXT)
	l.name = "Stars"
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = WIDE
	parent.add_child(l)

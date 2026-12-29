extends RefCounted
## The briefing down the left of a ministry's window (hud.gd's side window):
## who runs the ministry, and its key figures in large type in the ministry's
## colour, the way a minister's morning note opens. Built again with the
## window, so it follows the game.

const UI := preload("res://scripts/ui_theme.gd")

## [the ministry's name, the office in charge (a key of the nation's "people")]
const OFFICES := {
	"diplomacy": ["Ministry of Foreign Affairs", "president"],
	"market": ["Treasury · World Market", "president"],
	"intel": ["Intelligence Directorate", "spymaster"],
	"territory": ["Ministry of the Interior", "president"],
	"works": ["The treasury, your regions and public works", "president"],
	"defence": ["Ministry of Defence · General Staff", "general"],
	"ordnance": ["Strategic Rocket & Ordnance Command", "general"],
	"un": ["Permanent Mission to the United Nations", "president"],
}

static func subtitle(mode: String) -> String:
	return OFFICES.get(mode, ["", ""])[0]

## Fills `box` with the briefing for `mode`.
static func fill(hud: Node, box: VBoxContainer, mode: String) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()
	var w: Node = hud.world
	var accent: Color = UI.ministry(mode)
	var title := _label(box, UI.caps("Briefing"), 13, accent.lightened(0.35), true)
	title.add_theme_font_size_override("font_size", 15)
	var me: Dictionary = w.map.nations[0]
	var office: String = OFFICES.get(mode, ["", "president"])[1]
	var who: String = str(me.get("people", {}).get(office, ""))
	if who != "":
		_label(box, who, 12, UI.MUTED)
	match mode:
		"diplomacy": _diplomacy(hud, box, accent)
		"market": _market(hud, box, accent)
		"intel": _intel(hud, box, accent)
		"territory": _territory(hud, box, accent)
		"works": preload("res://scripts/works_panel.gd").brief(w, box, accent, _figure)
		"defence": _defence(hud, box, accent)
		"ordnance": _ordnance(hud, box, accent)
		"un": _un(hud, box, accent)

static func _label(parent: Control, text: String, size := 14, colour := UI.TEXT, serif := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", UI.px(size))
	l.add_theme_color_override("font_color", colour)
	if serif: l.add_theme_font_override("font", UI.serif(600))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

## A key figure: a large number in the ministry's colour, its caption beneath.
static func _figure(box: VBoxContainer, value: String, caption: String, accent: Color, tone := Color(0, 0, 0, 0)) -> void:
	var card := PanelContainer.new()
	var s := StyleBoxFlat.new()
	s.bg_color = Color(accent, 0.10)
	s.border_color = accent if tone.a == 0.0 else tone
	s.border_width_left = 4
	s.set_corner_radius_all(2)
	s.content_margin_left = 12
	s.content_margin_right = 8
	s.content_margin_top = 6
	s.content_margin_bottom = 6
	card.add_theme_stylebox_override("panel", s)
	box.add_child(card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", -3)
	card.add_child(col)
	var v := _label(col, value, 26 if value.length() <= 9 else (20 if value.length() <= 14 else 16), (accent if tone.a == 0.0 else tone).lightened(0.35), true)
	v.autowrap_mode = TextServer.AUTOWRAP_OFF
	v.clip_text = true
	v.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	v.tooltip_text = value
	v.mouse_filter = Control.MOUSE_FILTER_PASS
	_label(col, caption, 12, UI.MUTED)

static func _diplomacy(hud: Node, box: VBoxContainer, accent: Color) -> void:
	var d: Node = hud.world.diplomacy
	var wars := 0
	var allies := 0
	var pacts := 0
	var sum := 0.0
	var count := 0
	var warmest := ["", -INF]
	var coldest := ["", INF]
	for i in range(1, d.n):
		if d.defeated(i): continue
		count += 1
		var r: float = d.rel(0, i)
		sum += r
		if d.at_war(0, i): wars += 1
		if d.allied(0, i): allies += 1
		if d.pact[0][i]: pacts += 1
		var name: String = d.name_of(i).split(" · ")[0]
		if r > warmest[1]: warmest = [name, r]
		if r < coldest[1]: coldest = [name, r]
	_figure(box, str(wars), "at war" if wars != 1 else "war", accent, UI.BAD if wars > 0 else Color(0, 0, 0, 0))
	_figure(box, "%d · %d" % [allies, pacts], "allies · trade pacts", accent)
	_figure(box, "%+d" % roundi(sum / maxf(count, 1)), "what the world thinks of you, from -100 to 100", accent)
	if count > 0:
		_figure(box, warmest[0], "likes you most (%+d)" % int(warmest[1]), accent, UI.GOOD)
		_figure(box, coldest[0], "likes you least (%+d)" % int(coldest[1]), accent, UI.BAD if coldest[1] < -25.0 else Color(0, 0, 0, 0))

static func _market(hud: Node, box: VBoxContainer, accent: Color) -> void:
	var w: Node = hud.world
	var eco: Node = w.economy
	var m: Node = w.market
	_figure(box, "$" + hud.compact_number(eco.res.get("money", 0.0)), "in the treasury", accent)
	var rate: float = preload("res://scripts/budget.gd").net(w)
	_figure(box, preload("res://scripts/budget_panel.gd").dollars(rate), "left each second", accent, UI.GOOD if rate >= 0.0 else UI.BAD)
	_figure(box, "%d / %d" % [m.routes.size(), m.route_cap()], "trade routes", accent)
	# The dearest goods on the exchange: what is worth selling.
	var best := ["", -INF]
	for r in m.cfg.price:
		var p: float = m.price(r)
		if p > best[1]: best = [r, p]
	if best[0] != "":
		_figure(box, "%s $%.2f" % [str(best[0]).capitalize(), best[1]], "the highest price now", accent)

static func _intel(hud: Node, box: VBoxContainer, accent: Color) -> void:
	var e: Node = hud.world.espionage
	var d: Node = hud.world.diplomacy
	_figure(box, str(e.agents.size()), "agents", accent)
	_figure(box, str(e.missions.size()), "operations under way", accent)
	var deepest := ["", -1.0]
	for k in e.network:
		if float(e.network[k]) > deepest[1] and int(k) > 0 and int(k) < d.n:
			deepest = [d.name_of(int(k)).split(" · ")[0], float(e.network[k])]
	_figure(box, deepest[0] if deepest[0] != "" else "None yet", "the deepest network (%d)" % int(maxf(deepest[1], 0.0)), accent)
	_figure(box, str(e.reports.size()), "reports on file", accent)

static func _un(hud: Node, box: VBoxContainer, accent: Color) -> void:
	var u = hud.world.un
	if u == null:
		return
	# (your seat, the votes needed and any sanctions on you are the tiles at the top of the window itself)
	_figure(box, str(u.record.filter(func(r): return int(r.get("number", 0)) > 0).size()), "votes held so far", accent)
	var d: Node = hud.world.diplomacy
	_figure(box, "You" if u.president == 0 else (d.name_of(u.president) if u.president >= 0 else "Nobody"), "Council president", accent)

static func _defence(hud: Node, box: VBoxContainer, accent: Color) -> void:
	var w: Node = hud.world
	if w.defcon != null:
		var lvl: int = w.defcon.level()
		_figure(box, w.defcon.word(lvl), "the world's nuclear alert (DEFCON %d)" % lvl, accent, UI.BAD if lvl <= 2 else Color(0, 0, 0, 0))
		_figure(box, w.defcon.word(int(w.defcon.posture[0])), "your forces' alert (DEFCON %d)" % int(w.defcon.posture[0]), accent)
	if w.generals != null:
		_figure(box, str(w.generals.formations(0).size()), "divisions, air wings and fleets", accent)
	if w.get("staff") != null: _figure(box, "%d / 4" % w.staff.desk[0].posts.size(), "posts of the high command filled", accent)
	var c: Array = preload("res://scripts/veterancy.gd").census(w)
	_figure(box, str(c[1] + c[2] + c[3]), "veteran units (%d elite, %d heroic)" % [c[2], c[3]], accent)

static func _ordnance(hud: Node, box: VBoxContainer, accent: Color) -> void:
	var ms: Node = hud.world.missiles
	if ms == null:
		return
	_figure(box, "%d / %d" % [ms.stored("conventional", true), ms.capacity()], "shared conventional stockpile", accent)
	_figure(box, str(ms.total_for("tactical")), "tactical missiles in local storage", accent)
	_figure(box, str(ms.stored("nuclear")), "nuclear warheads stored", accent, UI.BAD if ms.stored("nuclear") > 0 else Color(0, 0, 0, 0))
	var transit: int = ms.transfers.filter(func(j): return j.owner == 0).size()
	_figure(box, str(transit), "active payload transfers", accent)

static func _territory(hud: Node, box: VBoxContainer, accent: Color) -> void:
	var w: Node = hud.world
	var t: Node = w.territory
	var cells: int = int(t.yields(0).cells)
	_figure(box, str(cells), "hexes held", accent)
	_figure(box, "%d%%" % roundi(100.0 * cells / maxf(float(t.land_cells()), 1.0)), "of all the land", accent)
	var towns: int = w.buildings.filter(func(b): return b.owner == 0 and not b.dead and b.key in ["hq", "cityCenter", "villageCenter"]).size()
	_figure(box, str(towns), "settlements", accent)
	var biggest := ["", -1]
	for i in range(1, w.diplomacy.n):
		var c: int = int(t.yields(i).cells)
		if c > biggest[1]: biggest = [w.diplomacy.name_of(i).split(" · ")[0], c]
	if biggest[1] >= 0:
		_figure(box, biggest[0], "the largest rival (%d hexes)" % biggest[1], accent, UI.BAD if biggest[1] > cells else Color(0, 0, 0, 0))

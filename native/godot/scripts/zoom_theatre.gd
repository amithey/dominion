extends RefCounted
## The theatre level's panels: the order of battle (left), the command table of the chosen divisions (bottom), and the town or
## province under study (right), with its mood, mayor, requests, decrees and occupation.

const Panel_ := preload("res://scripts/zoom_panel.gd")
const UI := preload("res://scripts/ui_theme.gd")
const KEYS := {"attack": KEY_Q, "defend": KEY_E, "line": KEY_R, "encircle": KEY_F, "raid": KEY_C, "reserve": KEY_N, "withdraw": KEY_P, "sealift": KEY_BRACKETLEFT, "airlift": KEY_BRACKETRIGHT}
const LETTERS := {"attack": "Q", "defend": "E", "line": "R", "encircle": "F", "raid": "C", "reserve": "N", "withdraw": "P", "sealift": "[", "airlift": "]"}

const ICONS := {"attack": "advance", "defend": "defend", "line": "line", "encircle": "encircle", "raid": "flank", "reserve": "rest", "withdraw": "retreat", "sealift": "sealift", "airlift": "airlift"}

var hud: Node
var world: Node
var order_of_battle: PanelContainer
var table: PanelContainer
var place: PanelContainer
var picked: Array = []       # ids of the chosen divisions
var aim := ""                # the order that waits for a place on the map
var town = null              # the hall under study
var province := {}
var training := false        # the training list of that hall instead of its card
var _buttons := {}
var _hint: Label
var _tools: Array = []

func _init(hud_node: Node) -> void:
	hud = hud_node
	world = hud.world
	order_of_battle = Panel_.new()
	order_of_battle.name = "OrderOfBattle"
	order_of_battle.width = 292.0
	order_of_battle.tier = 1
	order_of_battle.setup(hud, "Your divisions", "defence")
	place = Panel_.new()
	place.name = "PlaceCard"
	place.width = 330.0
	place.tier = 1
	place.right = true
	place.setup(hud, "Town", "diplomacy")
	_build_table()

func _build_table() -> void:
	table = PanelContainer.new()
	table.name = "CommandTable"
	table.visible = false
	table.add_theme_stylebox_override("panel", UI.plate(Color(UI.PANEL_TOP, 0.95), Color(UI.PANEL_LOW, 0.95), UI.TRIM, 6.0, UI.LIFT, Color(0, 0, 0, 0), 0, 7))
	hud.add_child(table)
	hud._windows.obstacles.append(table)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	table.add_child(column)
	_hint = order_of_battle.label(column, "", 12, UI.MUTED)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	column.add_child(row)
	var orders: Dictionary = world.divisions.ORDERS
	for kind in orders:
		var b := UI.tile(Button.new(), ICONS[kind], orders[kind][0], LETTERS[kind], Vector2(52, 58), 26)
		b.name = "Order_" + kind
		b.toggle_mode = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.tooltip_text = "%s (%s)" % [orders[kind][1], LETTERS[kind]]
		b.pressed.connect(func(): press(kind))
		row.add_child(b)
		_buttons[kind] = b
	var second := HBoxContainer.new()
	second.add_theme_constant_override("separation", 4)
	column.add_child(second)
	for t in [["go", "Execute", "Begin every plan of the chosen divisions at once (Enter)", func(): execute()], ["cancel", "Drop plans", "Tear up the plans of the chosen divisions", func(): _each(func(d): world.divisions.cancel(d))],
			["way", "By road", "How they travel: by road, or by rail where two stations are joined", func(): _way()], ["add", "Reinforce", "Selected units outside a division join the first chosen one", func(): _reinforce()],
			["off", "Disband", "The units stay, the division is gone", func(): _each(func(d): world.joint.release(d, "%s goes back to its own command." % d.name) if d.has("joint") else ("" if d.has("lift") else world.divisions.disband(d)))]]:
		var b: Button = order_of_battle.button(second, t[1], t[3], t[2])
		b.set_meta("tool", t[0])
		_tools.append(b)

# ---------------------------------------------------------------- divisions

func chosen() -> Array:
	return world.divisions.commanded().filter(func(d): return int(d.id) in picked)

func _each(what: Callable) -> void:
	for d in chosen(): what.call(d)

func choose(d: Dictionary, add := false) -> void:
	if not add: picked.clear()
	if int(d.id) in picked: picked.erase(int(d.id))
	else: picked.append(int(d.id))
	for u in world.units:
		if u.owner != 0: continue
		u.selected = int(u.get("division", 0)) in picked and int(u.get("division", 0)) > 0
		u.ring.visible = u.selected
	world.select_building(null)

## Selected units make a division their own.
func follow_selection() -> void:
	var ids: Array = []
	for u in world.units:
		if u.selected and u.owner == 0 and not u.dead and int(u.get("division", 0)) > 0 and not int(u.division) in ids: ids.append(int(u.division))
	if not ids.is_empty(): picked = ids
	picked = picked.filter(func(id): return not world.divisions.by_id(id).is_empty())

func loose() -> Array:
	return world.drills.able(world.units.filter(func(u): return u.owner == 0 and u.selected and int(u.get("division", 0)) == 0))

func press(kind: String) -> bool:
	if chosen().is_empty():
		hud.notice("Choose a division first: form one from selected troops in the list of your divisions.")
		aim = ""
		sync_table()
		return false
	if kind in ["reserve", "withdraw"]:
		_each(func(d): _said(world.divisions.command(d, kind, null)))
		aim = ""
	else:
		aim = "" if aim == kind else kind
		if aim != "": world.order_mode = ""
	sync_table()
	return true

func _said(answer: String) -> void:
	if answer != "": hud.notice(answer)

## A click on the map while an order waits for its place.
func aim_at(point: Vector3) -> void:
	var kind := aim
	aim = ""
	var list := chosen()
	if list.is_empty(): return
	if kind in world.divisions.OFFENSIVE:
		var foe: int = _owner_at(point)
		if foe > 0 and not world.hostile(0, foe):
			world.engagement.authorize(foe, func(): _order(list, kind, point))
			return
		if foe > 0 and world.operations != null and world.operations.beyond(foe, {"at": point}):
			world.engagement.authorize(foe, func(): _order(list, kind, point), {"at": point, "target": "place"})
			return
	_order(list, kind, point)

func _order(list: Array, kind: String, point: Vector3) -> void:
	for d in list: _said(world.divisions.command(d, kind, point))
	if kind in world.divisions.OFFENSIVE and list.any(func(d): return not d.plan.is_empty()):
		hud.notice("The plan is drawn. The longer it is prepared, the harder it strikes (up to +20%). Execute when ready.")
	sync_table()

func _owner_at(point: Vector3) -> int:
	var i: int = world.territory.cell_of(point)
	return int(world.territory.owner_of[i]) if i >= 0 and i < world.territory.owner_of.size() else -1

func execute() -> void:
	var n := 0
	for d in chosen():
		if not d.plan.is_empty():
			var why: String = world.divisions.execute(d)
			if why == "": n += 1
			else: hud.notice(why)
	if n > 0: hud.notice("%d division%s on the move." % [n, "" if n == 1 else "s"])
	sync_table()

func _way() -> void:
	_each(func(d):
		if d.way == "rail": d.way = "road"
		elif world.divisions.rail_ready(0, world.divisions.centre(d)): d.way = "rail"
		else: hud.notice("%s stands too far from a railway station." % d.name))

func _reinforce() -> void:
	var list := chosen()
	var men := loose()
	if list.is_empty() or men.is_empty() or list[0].owner != 0 or list[0].has("lift"):
		hud.notice("Select troops that belong to no division, together with the division they should join.")
		return
	world.divisions.add(list[0], men)

func key(code: int) -> bool:
	if code in [KEY_ENTER, KEY_KP_ENTER]:
		if chosen().any(func(d): return not d.plan.is_empty()):
			execute()
			return true
		return false
	if chosen().is_empty(): return false
	for kind in KEYS:
		if KEYS[kind] == code: return press(kind)
	return false

func sync_table() -> void:
	var list := chosen()
	if list.is_empty():
		aim = ""
		return
	for kind in _buttons:
		_buttons[kind].set_pressed_no_signal(aim == kind or (aim == "" and list.size() == 1 and (str(list[0].plan.get("kind", "")) == kind or list[0].plan.is_empty() and list[0].order == kind)))
	var planned: Array = list.filter(func(d): return not d.plan.is_empty())
	for b in _tools:
		match str(b.get_meta("tool")):
			"go", "cancel": b.disabled = planned.is_empty()
			"way": b.text = world.divisions.WAYS[list[0].way][0]
			"add": b.disabled = loose().is_empty()
	var head: String = list[0].name if list.size() == 1 else "%d divisions" % list.size()
	if aim != "":
		var words := "%s, %s: click the place." % [head, str(world.divisions.ORDERS[aim][0]).to_lower()]
		var spot = world.ground_point(hud.get_viewport().get_mouse_position())
		if spot != null:
			if aim in ["sealift", "airlift"]:
				_hint.text = _lift_words(list[0], spot)
				return
			var e: Dictionary = world.divisions.estimate(list[0], aim, spot)
			words = "%s, %s: arrives in %s, %d oil, %s" % [head, str(world.divisions.ORDERS[aim][0]).to_lower(), _clock(e.eta), roundi(e.fuel), ("odds %d%% against %d seen" % [roundi(e.odds * 100.0), e.foes]) if e.seen else "enemy unknown there"]
		_hint.text = words
	elif not planned.is_empty():
		_hint.text = "%s: plan prepared +%d%%. Execute when ready." % [head, roundi(float(planned[0].prep) * 100.0)]
	else:
		_hint.text = "%s. %s" % [head, world.divisions.ORDERS[list[0].order][1] if list.size() == 1 and world.divisions.ORDERS.has(list[0].order) else "Give an order."]

func _lift_words(d: Dictionary, spot: Vector3) -> String:
	var why: String = world.reach.lift_blocked(d, aim, spot)
	if why != "": return why
	var price: Dictionary = world.reach.lift_cost(d, aim)
	var danger: int = world.reach.lift_danger(0, aim, world.reach.lift_way(d, aim, spot))
	return "%s, %s: lands in about %s, $%d and %d oil, %s" % [d.name, str(world.divisions.ORDERS[aim][0]).to_lower(), _clock(world.reach.lift_time(d, aim, spot)), price.money, price.oil, "%d threats on the way" % danger if danger > 0 else "no threat seen on the way"]

static func _clock(seconds: float) -> String:
	return "%d:%02d" % [int(seconds) / 60, int(seconds) % 60]

func sync_order_of_battle(top: float, bottom: float) -> void:
	var divs: Array = world.divisions.commanded()
	var free: Array = loose()
	order_of_battle.title("Your divisions · %d" % world.divisions.of(0).size())
	var sums := divs.map(func(d): return [d.id, world.divisions.members(d).size(), roundi(world.divisions.strength(d) * 20.0), int(d.org) / 5, int(d.supply) / 5, d.order, d.plan.get("kind", ""), int(d.prep * 50.0), d.cut, world.divisions.silent(d), d.name, world.generals.leader(d).get("name", ""), d.get("lift", {}).get("stage", ""), int(d.get("lift", {}).get("whole", 0.0)) / 5, int(d.get("faith", 0.0)) / 3])
	if order_of_battle.stale([sums, picked, free.size()]):
		for d in divs: _division_row(d)
		if divs.is_empty(): order_of_battle.label(order_of_battle.rows, "Select troops and form a division. You choose its commander, then give the whole division one order on the map.", 13, UI.MUTED, true)
		var short: String = "" if free.size() >= world.divisions.FEWEST else "Select at least %d fighting units that belong to no division" % world.divisions.FEWEST
		order_of_battle.button(order_of_battle.rows, "Form division (%d selected)" % free.size(), func(): hud.open_divisions(), "Choose who commands them, and they become a division that marches, digs in and attacks as one", short)
		var idle: Array = world.drills.able(world.units.filter(func(u): return u.owner == 0 and int(u.get("division", 0)) == 0 and u.get("garrisoned_in") == null and u.get("garrison_building") == null))
		order_of_battle.button(order_of_battle.rows, "Select unattached (%d)" % idle.size(), func():
			for u in world.units: u.selected = false
			for u in idle: if not u.dead: u.selected = true
			for u in world.units: u.ring.visible = u.selected
			picked.clear()
			world.select_building(null), "Every fighting unit on land outside a division", "" if not idle.is_empty() else "None")
	order_of_battle.fit(top, bottom)

func _division_row(d: Dictionary) -> void:
	var o := order_of_battle
	var b: Button = o.button(o.rows, "", func(): _click(d), _led_by(d) + "Click to choose, twice to go there. Shift adds.\nOrganisation is what keeps a division fighting; at 0 it stops.", "", int(d.id) in picked)
	b.custom_minimum_size.y = 74
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 6)
	column.add_theme_constant_override("separation", 1)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(column)
	var head: HBoxContainer = o.line(column)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var name_line: Label = o.label(head, d.name, 13, UI.BRIGHT)
	name_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_line.clip_text = true
	var word := "SILENT" if world.divisions.silent(d) else ("CUT OFF" if d.cut else ("PLAN +%d%%" % roundi(d.prep * 100.0) if not d.plan.is_empty() else str(world.divisions.ORDERS.get(d.order, ["Waiting"])[0])))
	if d.has("lift"): word = "BOARDING" if d.lift.stage == "board" else ("AT SEA" if d.lift.kind == "sealift" else "IN THE AIR")
	o.label(head, word, 12, UI.BAD if word in ["SILENT", "CUT OFF"] else UI.GOLD)
	var g: Dictionary = world.generals.leader(d)
	var count: int = d.lift.aboard.size() if d.has("lift") and d.lift.stage == "way" else world.divisions.members(d).size()
	if d.has("joint"): o.label(column, "Allied, %d units · faith in you %d" % [count, roundi(d.faith)], 12, o.tone((float(d.faith) - 20.0) / 60.0))
	else: o.label(column, "%s · %d units" % [g.name if not g.is_empty() else "No commander", count], 12, UI.MUTED)
	var bars: HBoxContainer = o.line(column, 8)
	bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for t in [["Str", world.divisions.strength(d)], ["Org", float(d.org) / 100.0], ["Sup", float(d.supply) / 100.0]]:
		var cell: VBoxContainer = VBoxContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_constant_override("separation", 0)
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bars.add_child(cell)
		o.label(cell, "%s %d" % [t[0], roundi(t[1] * 100.0)], 11, UI.MUTED)
		o.bar(cell, t[1], o.tone(t[1]), 4.0)

## What its commander gives, for the tooltip of its row.
func _led_by(d: Dictionary) -> String:
	var g: Dictionary = world.generals.leader(d)
	if g.is_empty(): return "" if d.has("joint") else "No commander: choose one in the Defence window (K), under Divisions.\n"
	return "%s gives them: %s.\n" % [g.name, ". ".join(PackedStringArray(world.generals.effects(g.traits, []).map(func(e): return e[0])))]

var _clicked := {"id": -1, "at": 0}
func _click(d: Dictionary) -> void:
	var now := Time.get_ticks_msec()
	if int(_clicked.id) == int(d.id) and now - int(_clicked.at) < 450:
		world.world_view.glide(world.divisions.centre(d))
		if not int(d.id) in picked: choose(d)
	else: choose(d, Input.is_key_pressed(KEY_SHIFT))
	_clicked = {"id": int(d.id), "at": now}

# ---------------------------------------------------------------- a town or a province

## What was clicked on the map: a hall, or bare land in a province.
func study(b, at := Vector3.INF) -> void:
	town = b
	province = world.towns.province_at(at) if b == null and at != Vector3.INF else {}
	place.said = ""

func sync_place(top: float, bottom: float, edge: float) -> bool:
	if town != null and (town.dead or not is_instance_valid(town.root) or world.fog != null and town.owner != 0 and not world.fog.shows(town)): town = null
	if town == null and province.is_empty(): return false
	if training and town != null and hud._prod.visible: return false
	if town != null: _town()
	else: _province()
	place.fit(top, bottom)
	place.position.x = edge - place.width - 12.0
	return true

func _nation(id: int) -> String:
	return "You" if id == 0 else ("No one" if id < 0 else str(world.diplomacy.name_of(id)))

func _province() -> void:
	var p := province
	var t: RefCounted = world.towns
	var who: int = t.holder(p)
	place.title(p.name)
	if not place.stale([p.name, who, int(p.get("hold", 0.0)), t.is_cut(0, int(p.cell))]): return
	place.pair("Kind", t.PROVINCE_KINDS[p.kind])
	place.pair("Held by", _nation(who), UI.GOOD if who == 0 else (UI.BAD if who > 0 and world.hostile(0, who) else UI.CREAM))
	place.pair("Land", "%d hexes" % p.cells.size())
	if who == 0 and t.is_cut(0, int(p.cell)): place.label(place.rows, "Cut off: no road, coast or land of yours joins it to a town. It yields nothing.", 13, UI.BAD, true)
	elif who != 0: place.label(place.rows, "Troops that stand alone on its centre take it hex by hex, from the centre outward.", 13, UI.MUTED, true)
	place.button(place.rows, "Go there", func(): world.world_view.dive(Vector3(p.at.x, world.height_at(p.at.x, p.at.z), p.at.z)))

func _town() -> void:
	var b: Dictionary = town
	var t: RefCounted = world.towns
	var r: Dictionary = t.of(b)
	var mine: bool = b.owner == 0
	var siege: Dictionary = t.taking(b)
	place.title(r.name)
	var streets: Dictionary = t.blocks.count(b) if t.blocks.held > 0 else {"held": 0, "all": 0}
	var groups := []
	for g in r.groups: groups.append(roundi(float(r.groups[g]) / 2.0))
	if not place.stale([r.name, int(r.get("people", 0.0) / 5.0), b.owner, r.policy, int(r.resistance), int(r.compliance), siege.get("by", -1), int(siege.get("left", 0.0)), streets.held, groups, r.mayor.name, roundi(r.mayor.loyalty / 3.0), r.decrees.keys(), r.has("promise"), world.hostile(0, b.owner), roundi(t.output_of(b) * 20.0), int(world.game_time / 5.0)]): return
	var rows: VBoxContainer = place.rows
	place.pair("Held by", _nation(b.owner), UI.GOOD if mine else (UI.BAD if world.hostile(0, b.owner) else UI.CREAM))
	if streets.held > 0: place.pair("Blocks in enemy hands" if mine else "Blocks taken", "%d of %d" % [streets.held, streets.all], UI.BAD if mine else UI.GOOD)
	if not siege.is_empty(): place.label(rows, "%s will hold it in %d seconds" % [_nation(siege.by), ceili(siege.left)], 14, UI.GOOD if siege.by == 0 else UI.BAD, true)
	if not mine:
		place.label(rows, "It falls to troops who were ordered to take it: a division's Attack, or Take town for the troops you select. They clear its centre and hold it alone. Troops that only stand near it take nothing.", 13, UI.MUTED, true)
		var standing: Array = t.orders._able(t.troops_near(b.root.position, 150.0).get(0, []))
		if not standing.is_empty() and not world.diplomacy.allied(0, int(b.owner)):
			place.button(rows, "Take it with the %d here" % standing.size(), func(): t.orders.request(standing, b), "Your troops within 150 metres of its hall go in and hold its centre until it falls")
		if world.hostile(0, b.owner):
			var two: GridContainer = place.grid()
			place.button(two, "Call to surrender (%d%%)" % roundi(t.surrender_chance(b, 0) * 100.0), func(): return t.summon(b, 0), "Cut off, outnumbered and tired towns open their gates")
			place.button(two, "Local ceasefire", func(): return t.local_ceasefire(b.root.position), "Two quiet minutes around this town, to bring out the wounded")
			place.button(two, "Swap prisoners", func(): return t.swap_prisoners(int(b.owner)))
			place.button(two, "Go there", func(): if is_instance_valid(b.root): world.world_view.dive(b.root.position))
		if hud.openings != null and hud.openings.open("missile"): place.button(rows, "Missile strike...", func(): hud.open_strike(b), "Which of your missiles reach it, and the button that fires")
		if b.key == "hq": place.button(rows, "Open talks", func(): hud.open_diplomatic_contact(int(b.owner)))
		return
	if t.occupied(b):
		place.caption("Occupied")
		place.gauge("Resistance", r.resistance, UI.BAD, "Above 25: sabotage. Above 50: armed cells. Above 75: revolt.")
		place.gauge("Compliance", r.compliance, UI.GOOD, "At 25 the town polices itself, at 60 it joins willingly.")
		var policies: GridContainer = place.grid()
		for k in t.POLICIES: place.button(policies, t.POLICIES[k].name, func(): return t.set_policy(b, k), t.POLICIES[k].text, "", r.policy == k)
		var why := ""
		if world.politics.enabled and not world.politics.may_annex(0, float(r.compliance) >= 60.0): why = "The law on occupied land does not allow it (the world level, Laws)"
		place.button(rows, "Annex", func(): return t.set_policy(b, "annex"), "It becomes yours for good. Against its will, the world protests.", why)
	if r.has("room"):
		var moved := roundi(float(r.people) - float(r.get("people_was", r.people)))
		place.pair("Residents", "%d of %d%s" % [int(r.people), int(r.room), "" if moved == 0 else " (%+d)" % moved], place.tone(clampf(float(r.people) / maxf(float(r.room), 1.0), 0.0, 1.0)), "Homes that are lived in, and the change since budget day")
		if world.regions.active(): place.pair("Region", str(world.regions.region_of(b).get("name", "")))
	var light: float = world.power_grid.light_of(b)
	place.pair("Works at", "%d%%" % roundi(t.output_of(b) * light * 100.0), place.tone(t.output_of(b) * light), "How much of its worth the town yields")
	if light < 1.0: place.pair("Electricity", "None" if light <= 0.0 else "%d%%" % roundi(light * 100.0), place.tone(light), "A town lives on power lines: press Power line below, or build a power station")
	place.caption("The people")
	for g in t.hall.GROUPS:
		var words: Array = t.hall.GROUPS[g]
		place.gauge(words[0], r.groups[g], Color(0, 0, 0, 0), "%s.\nHappy: %s. Angry: %s." % [words[1], words[2].to_lower(), words[3].to_lower()])
	if r.has("promise"): place.label(rows, "You promised: %s. %s left." % [str(t.hall.REQUESTS[int(r.promise.q)][3]).to_lower().replace(" within five minutes", ""), _clock(maxf(0.0, float(r.promise.until) - world.game_time))], 13, UI.GOLD, true)
	place.caption("The mayor")
	var kind: Array = t.hall.TRAITS[r.mayor.trait]
	place.pair(r.mayor.name, "%s, loyalty %d" % [kind[0].to_lower(), roundi(r.mayor.loyalty)], place.tone(r.mayor.loyalty / 100.0), "%s\nBelow 25 the mayor turns, and the town falls half as fast again." % kind[2])
	var seats: GridContainer = place.grid()
	place.button(seats, "Appoint my own", func(): return t.hall.appoint(b), "Loyal, and resented")
	place.button(seats, "Let them elect", func(): return t.hall.elect(b), "Popular, and their own")
	place.caption("Decrees · %d of 2" % r.decrees.size())
	var orders: GridContainer = place.grid()
	for k in t.hall.DECREES:
		var on: bool = t.hall.has_decree(r, k)
		place.button(orders, t.hall.DECREES[k].name + (" %s" % _clock(float(r.decrees[k]) - world.game_time) if on else ""), func(): return t.hall.decree(b, k), t.hall.DECREES[k].text, "" if on or r.decrees.size() < 2 else "Two decrees at once at most", on)
	var last: GridContainer = place.grid()
	place.button(last, "Go there", func(): world.world_view.dive(b.root.position))
	place.button(last, "Train", func():
		training = true
		world.select_building(b), "The town's training list, in place of this card", "" if not b.def.get("trains", []).is_empty() else "Nothing is trained here")
	if int(b.owner) == 0 and world.power_grid.state(b) in ["dark", "site"]:
		var line: Dictionary = world.power_grid.offer(b)
		place.button(last, "Power line · $%d" % int(line.cost.money) if not line.route.is_empty() else "Power line", func(): hud._say(world.power_grid.connect_town(b)),
			"Builds a line to the nearest place with power", "" if not line.route.is_empty() else "No other town of yours makes power: build a power station in this one")
	if b.key in world.territory.RINGS_MAX:
		var free_hexes: int = world.territory.purchases_left(b)
		place.button(last, "Buy land %d/%d" % [free_hexes, world.territory.PURCHASES], func(): hud._commands["Buy land"].pressed.emit(), "Free land next to this town", "" if free_hexes > 0 else "All of it is bought")
	place.foot()

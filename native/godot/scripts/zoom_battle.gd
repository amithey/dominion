extends RefCounted
## The battle level's own panels: the list of squads behind its button (top left) and the orders (bottom centre): six of them,
## Attack, Hold, Take cover, Retreat, Fortify and More, of which the last three open a tray with the rest. Every order the
## game has is in the bar or one click below it, and every key works as before. What an order would do is drawn on the ground
## (zoom_ground.gd).

const Panel_ := preload("res://scripts/zoom_panel.gd")
const UI := preload("res://scripts/ui_theme.gd")
const KEYS := {"suppress": KEY_Q, "bound": KEY_E, "flank": KEY_F, "assault": KEY_R, "breach": KEY_C, "fire": KEY_N, "ammo": KEY_BRACKETLEFT, "control": KEY_BRACKETRIGHT, "retreat": KEY_P}
const LETTERS := {"suppress": "Q", "bound": "E", "flank": "F", "assault": "R", "breach": "C", "fire": "N", "ammo": "[", "control": "]", "retreat": "P"}
const ORDERS := {"fire": ["At will", "Rules of fire: at will, only when shot at, or an ambush at close range with a double first volley (N)"],
	"ammo": ["Rounds", "What the crews load. Tanks: armour-piercing or high explosive. Guns and mortars: airburst or smoke. Anti-tank teams: tandem or bunker buster. Changing takes 4 seconds ([)"],
	"control": ["Lead", "Take one unit into your own hands: WASD drives, the mouse aims, the left button fires. It reloads and aims better under you. Right click or Esc hands it back (])"],
	"retreat": ["Run", "Run to the nearest town, taking no orders on the way, and heal there for money (P)"]}
## The orders of the bar and what stands in the trays: a name of hud._commands, or a drill or order of this panel.
const MAIN := [["hold", "hold", "Hold", "H", "Stop, stay here and keep firing (H)"], ["cover", "shelter", "Take cover", "", "Every squad on foot runs to the nearest wall, rock or trench"],
	["leave", "retreat", "Retreat", "", "Pull back, in order or at a run"], ["fortify", "trench", "Fortify", "", "Dig in, or close the ground to vehicles"], ["more", "menu", "More", "", "Drills, rules of fire and special orders"]]
const TRAYS := {"leave": ["Fall back", "retreat"], "fortify": ["Dig Trench", "Field Dugout", "Exit Trench", "Enter building", "Defence Line", "Hedgehog", "AT Ditch", "Lay Mines", "Take down"],
	"more": ["suppress", "bound", "flank", "assault", "breach", "Bombard", "Smoke", "Repair", "fire", "ammo", "control"]}
const TRAY_WORDS := {"leave": "Retreat: in order, one half covering the other, or at a run, straight to the nearest town.",
	"fortify": "Fortify: dig in where you stand, or close the ground to vehicles.", "more": "More orders. The letter in the corner is the key."}
const TILE := Vector2(84, 56)
const URGENT := [UI.MUTED, UI.GOLD, Color("f1a35f"), Color("ff6b55")]
const SHOWN := 8

var hud: Node
var world: Node
var roster: PanelContainer
var bar: PanelContainer
var _buttons := {}
var _main := {}              # the six orders
var _trays := {}             # name -> its grid
var _orders: HBoxContainer
var _tray := ""              # the open one
var _hint: Label
var _perks: HBoxContainer
var _perks_for := ""
var _last := {"unit": null, "at": 0}

func _init(hud_node: Node) -> void:
	hud = hud_node
	world = hud.world
	roster = Panel_.new()
	roster.name = "BattleRoster"
	roster.width = 268.0
	roster.setup(hud, "Squads", "defence")
	roster.folded = true
	_build_bar()

func _build_bar() -> void:
	bar = PanelContainer.new()
	bar.name = "CommandBar"
	bar.visible = false
	bar.add_theme_stylebox_override("panel", UI.plate(Color(UI.PANEL_TOP, 0.95), Color(UI.PANEL_LOW, 0.95), UI.TRIM, 6.0, UI.LIFT, Color(0, 0, 0, 0), 0, 7))
	hud.add_child(bar)
	hud._windows.obstacles.append(bar)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	bar.add_child(column)
	_hint = roster.label(column, "", 12, UI.MUTED)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_perks = HBoxContainer.new()
	_perks.visible = false
	column.add_child(_perks)
	var drills: Dictionary = world.drills.DRILLS
	for kind in drills.keys() + ORDERS.keys():
		var b := UI.tile(Button.new(), kind, drills[kind][0] if drills.has(kind) else ORDERS[kind][0], LETTERS[kind], TILE, 24)
		b.name = "Command_" + kind
		b.toggle_mode = drills.has(kind) or kind == "control"
		b.tooltip_text = ("%s (%s)" % [drills[kind][1], LETTERS[kind]]) if drills.has(kind) else ORDERS[kind][1]
		if kind == "retreat": UI.tile_look(b, true)
		b.pressed.connect(func(): press(kind))
		_buttons[kind] = b
	for tray in TRAYS:
		var grid := GridContainer.new()
		grid.name = "Tray_" + tray
		grid.visible = false
		grid.add_theme_constant_override("h_separation", 4)
		grid.add_theme_constant_override("v_separation", 4)
		column.add_child(grid)
		_trays[tray] = grid
		for order in TRAYS[tray]:
			var b: Button = _buttons[order] if _buttons.has(order) else hud._commands[order]
			b.custom_minimum_size = TILE
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			if b.get_parent() != null: b.get_parent().remove_child(b)
			grid.add_child(b)
	_orders = HBoxContainer.new()
	_orders.name = "Orders"
	_orders.add_theme_constant_override("separation", 4)
	column.add_child(_orders)
	var attack: Button = hud._commands["Attack-move"]
	attack.get_parent().remove_child(attack)
	attack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_orders.add_child(attack)
	var take: Button = hud._commands["Take town"]   # (only near a foreign town)
	take.get_parent().remove_child(take)
	take.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_orders.add_child(take)
	for m in MAIN:
		var b := UI.tile(Button.new(), m[1], m[2] + (" ▸" if TRAYS.has(m[0]) else ""), m[3], Vector2(74, 58), 26)
		b.name = "Order_" + m[0]
		b.toggle_mode = TRAYS.has(m[0])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.tooltip_text = m[4]
		if m[0] == "leave": UI.tile_look(b, true)
		b.pressed.connect(func(): _main_order(m[0]))
		_orders.add_child(b)
		_main[m[0]] = b

func _main_order(kind: String) -> void:
	var men: Array = hud._selected_units()
	match kind:
		"hold":
			world.field_command.stop(men)
			hud.notice("They hold this ground.")
		"cover":
			var n: int = world.drills.take_cover(men)
			hud.notice("%d to cover." % n if n > 0 else "There is no cover near them. Fortify digs some.")
		_: open_tray("" if _tray == kind else kind)
	if hud.zoom_ui != null: hud.zoom_ui.soon()

func open_tray(which: String) -> void:
	_tray = which
	sync_bar()

## An order that also belongs to a building (repair, demolish) goes to the unit card while a building is chosen.
func lend(order: String, to_card: bool) -> void:
	var b: Button = hud._commands[order]
	var home: Node = hud._card_orders if to_card else _trays[TRAYS.keys().filter(func(t): return order in TRAYS[t])[0]]
	if b.get_parent() == home: return
	b.get_parent().remove_child(b)
	home.add_child(b)
	if to_card: return
	var tray: String = str(home.name).trim_prefix("Tray_")
	home.move_child(b, mini(TRAYS[tray].find(order), home.get_child_count() - 1))

func chosen() -> Array:
	return world.drills.able(world.units.filter(func(u): return u.selected and u.owner == 0))

## A command by its button or its key.
func press(kind: String) -> bool:
	var men := chosen()
	if men.is_empty():
		hud.notice("Select fighting troops first.")
		sync_bar()
		return false
	match kind:
		"fire":
			var order: Array = world.drills.FIRE.keys()
			world.drills.set_fire(men, order[(order.find(str(men[0].get("fire_mode", "free"))) + 1) % order.size()])
		"ammo":
			var now: String = world.quarters.next_round(men)
			hud.notice("Loading: %s. Ready in %d s." % [now, roundi(world.quarters.SWAP)] if now != "" else "These troops carry one kind of round only.")
		"control":
			if world.quarters.lead != null: world.quarters.release()
			else:
				var who: Array = men.filter(func(u): return world.quarters.can_lead(u))
				if who.is_empty(): hud.notice("Select a squad or a vehicle on the ground to lead.")
				else:
					pick(who[0])
					world.quarters.take(who[0])
		"retreat":
			var n: int = world.drills.retreat(men)
			hud.notice("%d run to the nearest town." % n if n > 0 else "There is no town of yours to retreat to.")
		_:
			world.order_mode = "" if world.order_mode == "drill:" + kind else "drill:" + kind
	sync_bar()
	return true

func key(code: int) -> bool:
	for kind in KEYS:
		if KEYS[kind] == code:
			if chosen().is_empty(): return false
			return press(kind)
	return false

func sync_bar() -> void:
	var men := chosen()
	var all: Array = hud._selected_units()
	var close: bool = hud.zoom_ui != null and hud.zoom_ui.level == 0
	# The drills, the rules of fire and the wheel belong to the battle; from the theatre the plain orders are left.
	for kind in _buttons: _buttons[kind].visible = not men.is_empty() and (close or kind == "retreat")
	_main.hold.visible = not all.is_empty()
	_main.cover.visible = men.any(func(u): return world.drills.foot(u))
	for tray in _trays:
		var some: bool = _trays[tray].get_children().any(func(b): return b.visible)
		_main[tray].visible = some
		if _tray == tray and not some: _tray = ""
	for tray in _trays:
		_trays[tray].visible = _tray == tray
		_trays[tray].columns = maxi(3, int((bar.custom_minimum_size.x - 14.0) / (TILE.x + 4.0)))
		_main[tray].set_pressed_no_signal(_tray == tray)
	for kind in world.drills.DRILLS:
		_buttons[kind].set_pressed_no_signal(world.order_mode == "drill:" + kind)
		_buttons[kind].disabled = kind in ["assault", "breach"] and not men.any(func(u): return world.drills.foot(u))
	_buttons.control.set_pressed_no_signal(world.quarters.lead != null)
	_hint.text = TRAY_WORDS.get(_tray, "%d selected" % all.size())
	_hint.add_theme_color_override("font_color", UI.CREAM if _tray != "" else UI.MUTED)
	if men.is_empty():
		_perks.visible = false
		_perks_for = ""
		return
	var gunner := men.filter(func(u): return not world.quarters.loads(u).is_empty())
	_buttons.ammo.disabled = gunner.is_empty()
	_buttons.ammo.text = world.quarters.round_name(gunner[0]) if not gunner.is_empty() else "Rounds"
	var mode := str(men[0].get("fire_mode", "free"))
	_buttons.fire.text = world.drills.FIRE[mode]
	_buttons.fire.icon = UI.icon("ambush" if mode == "ambush" else ("hold" if mode != "free" else "fire"))
	var armed: String = str(world.order_mode).substr(6) if str(world.order_mode).begins_with("drill:") else ""
	if world.quarters.lead != null: _hint.text = "%s is in your hands. WASD drives, left button fires, right click hands it back." % world.drills.call_sign(world.quarters.lead)
	elif armed != "": _hint.text = "%s: click the place. Right click or Esc cancels." % world.drills.DRILLS[armed][0]
	elif str(world.order_mode) in ["take", "enter"]: _hint.text = "%s Right click or Esc cancels." % ("Take town: click the town they should capture." if world.order_mode == "take" else "Enter building: click one of your buildings.")
	elif _tray == "":
		var pinned: int = men.filter(func(u): return world.soldiers.pinned(u)).size()
		var covered: int = men.filter(func(u): return world.soldiers.in_cover(u)).size()
		_hint.text = "%d selected, %d in cover%s" % [men.size(), covered, ", %d PINNED" % pinned if pinned > 0 else ""]
	if armed != "" or str(world.order_mode) in ["take", "enter"]: _hint.add_theme_color_override("font_color", UI.BRIGHT)
	# A veteran's speciality is chosen here, where the squad stands.
	var who: Dictionary = {}
	for u in men:
		if not world.drills.choices(u).is_empty():
			who = u
			break
	var sign := "" if who.is_empty() else "%s %s" % [world.drills.call_sign(who), world.drills.choices(who)]
	if sign == _perks_for: return
	_perks_for = sign
	_perks.visible = sign != ""
	for c in _perks.get_children():
		_perks.remove_child(c)
		c.queue_free()
	if sign == "": return
	roster.label(_perks, "%s, veteran:" % world.drills.call_sign(who), 12, UI.GOLD)
	for perk in world.drills.choices(who):
		var words: Array = world.drills.PERKS[world.drills.branch(who)][perk]
		roster.button(_perks, words[0], func(): world.drills.choose(who, perk), words[1])

func sync_roster(top: float, bottom: float) -> void:
	var list: Array = world.units.filter(func(u): return u.owner == 0 and not u.dead and u.dmg > 0.0 and u.key != "worker" and not u.get("stowed", false))
	var near: Vector3 = world.cam_focus
	var marked := list.map(func(u): return [u, world.drills.state(u)])
	# Those here first; anyone in trouble elsewhere still shows, since that is what the list is for.
	marked.sort_custom(func(a, b): return _place(a, near) < _place(b, near))
	var trouble: int = marked.filter(func(m): return m[1][1] >= 3).size()
	roster.title("Squads · %d%s" % [list.size(), ", %d in trouble" % trouble if trouble > 0 else ""], URGENT[3] if trouble > 0 else UI.BRIGHT)
	if roster.folded:
		roster.fit(top, bottom)
		return
	var shown := marked.slice(0, SHOWN)
	shown.sort_custom(func(a, b): return a[1][1] > b[1][1] if a[1][1] != b[1][1] else int(a[0].node.get_instance_id()) < int(b[0].node.get_instance_id()))
	if roster.stale(shown.map(func(m): return [m[0].node.get_instance_id(), m[1], roundi(10.0 * m[0].hp / m[0].max_hp), m[0].selected])):
		for m in shown: _row(m[0], m[1])
		if marked.size() > shown.size(): roster.label(roster.rows, "and %d more away from here" % (marked.size() - shown.size()), 12, UI.MUTED)
		if list.is_empty(): roster.label(roster.rows, "No fighting troops yet. Train them at a Barracks.", 13, UI.MUTED, true)
	roster.fit(top, minf(bottom, top + hud.get_viewport().get_visible_rect().size.y * 0.5 - 8.0))   # never more than half the screen: the rest scrolls

static func _place(m: Array, near: Vector3) -> float:
	return m[0].node.position.distance_to(near) - (90.0 if m[1][1] >= 3 else (30.0 if m[1][1] == 2 else 0.0)) - (400.0 if m[0].selected else 0.0)

func _row(u: Dictionary, state: Array) -> void:
	var b: Button = roster.button(roster.rows, "", func(): pick(u), "%s: %s. Click to select, twice to go there." % [world.unit_defs.get(u.key, {}).get("name", u.key), str(state[0]).capitalize()], "", u.selected)
	b.custom_minimum_size.y = 40
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 5)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(row)
	var pic := TextureRect.new()
	pic.custom_minimum_size = Vector2(38, 28)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud._set_portrait(pic, u.key)
	row.add_child(pic)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 0)
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(left)
	var name_line: Label = roster.label(left, "%s · %s" % [world.drills.call_sign(u), world.unit_defs.get(u.key, {}).get("name", u.key)], 12, UI.CREAM)
	name_line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_line.clip_text = true
	roster.bar(left, float(u.hp) / maxf(float(u.max_hp), 1.0), roster.tone(float(u.hp) / maxf(float(u.max_hp), 1.0)), 4.0)
	var word: Label = roster.label(row, state[0], 11, URGENT[int(state[1])])
	word.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

func pick(u: Dictionary) -> void:
	if u.dead: return
	var now := Time.get_ticks_msec()
	if is_same(_last.unit, u) and now - int(_last.at) < 450:
		world.world_view.glide(u.node.position)
	_last = {"unit": u, "at": now}
	for other in world.units:
		if other.owner == 0 and not Input.is_key_pressed(KEY_SHIFT): other.selected = false
	u.selected = true
	for other in world.units: other.ring.visible = other.selected
	world.select_building(null)

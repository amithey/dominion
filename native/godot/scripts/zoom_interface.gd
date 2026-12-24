extends Node
## The interface that changes with the zoom (THREE-LEVELS.md). Close to the ground it is a squad leader's: a roster, drills, a
## small map of the fight. Over the theatre it is a general's: divisions, plans, towns and provinces. Over the world it is a head
## of government's: blocs, ministers, laws, crises and secrets. Time, notices, the minimap and the level buttons never move.

const UI := preload("res://scripts/ui_theme.gd")
const SLACK := 1.04          # the level changes only 4% past its height, so it never flickers at the edge
const FADE := 0.22
const EVERY := 0.25
## What the strip and the dock carry at each level. A screen that is open keeps its button.
const CHIPS := [["money", "oil"], ["money", "food", "iron", "oil", "silicon", "uranium", "gas"], ["money"]]
const EXTRAS := [["army", "missiles", "defcon"], ["army", "citizens", "land", "missiles", "support", "defcon"], ["research", "land", "support", "defcon"]]
const SCREENS := [["log", "defence", "menu"], ["diplomacy", "market", "intel", "defence", "land", "log", "menu"], ["cabinet", "research", "diplomacy", "market", "intel", "defence", "un", "log", "menu"]]

var hud: Node
var world: Node
var level := 0
var battle: RefCounted
var theatre: RefCounted
var state: RefCounted        # the world level
var ground: Control
var asks := [{}, {}, {}]     # level -> {text, at}: what needs you there
var _tick := 0.0
var _fade := 1.0
var _clock := 0.0
var _figures := {}           # political figures in the strip -> [label, chip]
var _seen_town = null

func setup(hud_node: Node) -> void:
	hud = hud_node
	world = hud.world
	name = "ZoomInterface"

## Once the match and its systems exist (world.start_match).
func begin() -> void:
	if battle != null: return
	ground = preload("res://scripts/zoom_ground.gd").new()
	hud.add_child(ground)
	ground.setup(self)
	hud.move_child(ground, 1)
	battle = preload("res://scripts/zoom_battle.gd").new(hud)
	theatre = preload("res://scripts/zoom_theatre.gd").new(hud)
	state = preload("res://scripts/zoom_world.gd").new(hud)
	for p in panels(): hud.move_child(p, hud._sel.get_index())   # beneath the unit card and every window
	_political_figures()
	level = level_at(0)
	_apply()
	_sync()

func panels() -> Array:
	return [battle.roster, battle.bar, theatre.order_of_battle, theatre.table, theatre.place, state.desk, state.matters]

func made() -> bool:
	return battle != null and world.divisions != null and world.towns != null and world.politics != null

func _political_figures() -> void:
	var row: Node = hud._chips.money[2].get_parent()
	for f in [["capital", "sovereign", "Political capital: laws, appointments, favours. It grows with approval."], ["influence", "diplomacy", "Influence abroad: crises, guarantees, sanctions. Allies, embassies and aid bring it."],
			["credibility", "un", "Credibility: how far your word is believed. Kept promises raise it, empty threats spend it."], ["approval", "citizens", "Approval at home, every bloc by its weight."], ["election", "log", "Time to the next election."]]:
		var chip := HBoxContainer.new()
		chip.add_child(hud._divider())
		chip.add_theme_constant_override("separation", 3)
		chip.tooltip_text = f[2]
		chip.mouse_filter = Control.MOUSE_FILTER_PASS
		chip.add_child(hud._icon(f[1], 18))
		var value: Label = hud._text("", 13, UI.CREAM)
		chip.add_child(value)
		chip.visible = false
		row.add_child(chip)
		_figures[f[0]] = [value, chip]

# ---------------------------------------------------------------- the level

## The level for the camera's height now, holding on to `now` within 4% of the edge.
func level_at(now: int) -> int:
	var d: float = world.cam_dist
	var view: Node = world.world_view
	var pick := func(dist: float) -> int: return 2 if view.blend_at(dist, float(world.map.mapSize)) > 0.5 else (1 if dist > view.THEATRE else 0)
	var to: int = pick.call(d)
	if to > now and pick.call(d / SLACK) <= now: return now
	if to < now and pick.call(d * SLACK) >= now: return now
	return to

func _process(delta: float) -> void:
	if not made() or world.camera == null: return
	var real: float = delta / maxf(Engine.time_scale, 0.001)
	_clock += real
	var to := level_at(level)
	if to != level:
		level = to
		_fade = 0.0
		theatre.aim = ""
		if str(world.order_mode).begins_with("drill:"): world.order_mode = ""
		_apply()
		_tick = 0.0
	if _fade < 1.0:
		_fade = minf(1.0, _fade + real / FADE)
		for p in panels(): p.modulate.a = _fade
	_flash()
	_tick -= real
	if _tick <= 0.0:
		_tick = EVERY
		_sync()

func soon() -> void:
	_tick = 0.0

## The dock and the strip of this level.
func _apply() -> void:
	var stores: bool = level == 1 or world.placing != "" or hud._prod.visible
	for k in hud._chips:
		hud._chips[k][2].visible = stores or k in CHIPS[level]
	for k in hud._extra:
		if k != "missiles": hud._extra[k][1].visible = k in EXTRAS[level]
	for k in hud._screen_buttons: hud._screen_buttons[k].visible = k in SCREENS[level] or hud._screen_buttons[k].button_pressed or (k == "un" and hud._un_sessions != null and not hud._un_sessions.pending.is_empty())
	var build: Node = hud._command_row.get_node_or_null("BuildDock")
	if build != null: build.visible = level < 2 or hud._prod.visible
	for k in _figures: _figures[k][1].visible = level == 2 and world.politics.enabled
	if world.politics.enabled and world.politics.regime(0) == "autocracy": _figures.election[1].visible = false
	hud._minimap.close = level == 0

## A screen covers the middle: this level's side panels step back.
func covered() -> bool:
	return (hud._win != null and hud._win.visible) or (hud._cabinet != null and hud._cabinet.visible) or (hud._rs != null and hud._rs.visible) \
		or (hud._un_sessions != null and hud._un_sessions.screen.visible) or (world.photo != null and world.photo.active)

func _sync() -> void:
	_apply()
	var view: Vector2 = hud.get_viewport().get_visible_rect().size
	var free: bool = not covered()
	var top := 120.0
	var low: float = view.y - 12.0
	if hud._sel.visible and hud._sel.position.x < 300.0: low = hud._sel.position.y - 8.0
	var room: bool = low - top > 110.0
	theatre.follow_selection()
	var men: Array = battle.chosen()
	_show(battle.roster, level == 0 and free and room)
	_show(battle.bar, level == 0 and not men.is_empty())
	_show(theatre.order_of_battle, level == 1 and free and room)
	_show(theatre.table, level == 1 and not theatre.chosen().is_empty())
	_show(state.desk, level == 2 and free and room)
	_show(state.matters, level == 2 and free and world.politics.enabled)
	if battle.roster.visible: battle.sync_roster(top, low)
	if battle.bar.visible:
		battle.sync_bar()
		_foot(battle.bar, 520.0, 700.0)
	if theatre.order_of_battle.visible: theatre.sync_order_of_battle(top, low)
	if theatre.table.visible:
		theatre.sync_table()
		_foot(theatre.table, 520.0, 700.0)
	if world.selected_building != null and not is_same(world.selected_building, _seen_town) and world.selected_building.key in world.towns.HALLS: theatre.study(world.selected_building)
	if not is_same(world.selected_building, _seen_town): theatre.training = false
	_seen_town = world.selected_building
	var place := false
	if level == 1 and free:
		# Left of the training list of a town of yours, where the screen is wide enough for both.
		var edge: float = hud._prod.get_global_rect().position.x if hud._prod.visible else view.x
		if edge > 1000.0: place = theatre.sync_place(134.0, view.y - 262.0, edge)
	_show(theatre.place, place)
	if state.desk.visible: state.sync_desk(top, low)
	if state.matters.visible:
		state.sync_matters()
		_foot(state.matters, 360.0, 760.0)
	if level == 2 and world.politics.enabled: _figure_values()
	_notices()
	_attention()

## The theatre commands divisions, not squads, and the world neither: their unit card stays away.
func hides_card(units: Array) -> bool:
	return made() and (level == 2 or level == 1 and units.all(func(u): return u.has("division") and int(u.division) > 0))

## A town at the theatre level: its card, not its training list.
func studies(b) -> bool:
	return made() and level == 1 and b != null and b.key in world.towns.HALLS and b.built and world.towns.enabled()

func _show(panel: Control, on: bool) -> void:
	if panel.visible != on: panel.visible = on

## A bar at the bottom centre, between the unit card and the minimap; above the card when there is no room beside it.
func _foot(bar: Control, least: float, most: float) -> void:
	var view: Vector2 = hud.get_viewport().get_visible_rect().size
	var right: float = view.x - hud.MINI - 36.0
	var left := 12.0
	var bottom: float = view.y - 12.0
	if hud._sel.visible and hud._sel.position.y + hud._sel.size.y > view.y - 120.0: left = hud._sel.position.x + hud._sel.size.x + 10.0
	if right - left < minf(least, 430.0):
		left = 12.0
		bottom = hud._sel.position.y - 8.0
	var width := clampf(right - left, minf(least, right - left), most)
	bar.custom_minimum_size.x = width
	bar.reset_size()
	bar.size.x = width
	bar.position = Vector2(clampf(view.x * 0.5 - bar.size.x * 0.5, left, maxf(left, right - bar.size.x)), bottom - bar.size.y)

## The feed of notices stands on the bar, when there is one.
func _notices() -> void:
	var lift := 14.0
	for bar in [battle.bar, theatre.table, state.matters]:
		if bar.visible: lift = maxf(lift, hud.get_viewport().get_visible_rect().size.y - bar.position.y + 8.0)
	# The idle workers' button steps up beside the level buttons when a bar stands in its place.
	var up: bool = lift > 14.0
	if level == 2: hud._idle_button.visible = false
	hud._idle_button.offset_left = -640.0 if up else -hud.MINI - 220.0
	hud._idle_button.offset_right = -452.0 if up else -hud.MINI - 34.0
	hud._idle_button.offset_top = -254.0 if up else -50.0
	hud._idle_button.offset_bottom = -222.0 if up else -14.0
	hud._notices.offset_bottom = -lift
	hud._notices.offset_top = -lift

func _figure_values() -> void:
	var s: Dictionary = world.politics.state[0]
	for k in _figures: _figures[k][1].get_child(1).visible = hud.get_viewport().get_visible_rect().size.x >= 1500.0   # (the icon goes first)
	_figures.capital[0].text = "Capital %d" % roundi(s.capital)
	_figures.influence[0].text = "Influence %d" % roundi(world.standoffs.influence[0])
	_figures.credibility[0].text = "Word %d" % roundi(world.standoffs.credibility_of(0))
	_figures.approval[0].text = "Approval %d%%" % roundi(world.politics.approval(0))
	_figures.election[0].text = "Vote " + state.clock(float(s.next_vote) - world.game_time)

## How far the dock of notices must keep from the right edge.
func right_edge() -> float:
	var view: float = hud.get_viewport().get_visible_rect().size.x - 12.0
	for p in [theatre.place, world.world_view._panel] if battle != null else []:
		if p.visible: view = minf(view, p.get_global_rect().position.x - 10.0)
	return view

# ---------------------------------------------------------------- what needs you at another level

func _attention() -> void:
	asks = [{}, {}, {}]
	for u in world.units:
		if u.owner == 0 and not u.dead and u.dmg > 0.0 and world.soldiers != null and (world.soldiers.pinned(u) or u.has("bailing")):
			asks[0] = {"text": "%s is pinned" % world.drills.call_sign(u), "at": u.node.position}
			break
	for b in world.towns.halls():
		var siege: Dictionary = world.towns.taking(b)
		if not siege.is_empty() and (b.owner == 0 or siege.by == 0):
			asks[1] = {"text": "%s is %s" % [world.towns.name_of(b), "falling" if b.owner == 0 else "about to be yours"], "at": b.root.position}
			break
	if asks[1].is_empty():
		for d in world.divisions.of(0):
			if d.cut: asks[1] = {"text": "%s is cut off" % d.name, "at": world.divisions.centre(d)}
	if world.politics.enabled:
		for m in state.waiting():
			if m[1] == UI.BAD:
				asks[2] = {"text": m[0], "do": m[2]}
				break

func _flash() -> void:
	for i in range(3):
		var b: Button = world.world_view._buttons[i]
		var call: bool = i != level and not asks[i].is_empty()
		b.modulate = Color(1, 1, 1).lerp(Color(1.7, 1.15, 0.7), 0.5 + 0.5 * sin(_clock * 5.0)) if call else Color.WHITE

## A level button: to that level, and to whatever waits there.
func jump(to: int) -> void:
	var ask: Dictionary = asks[to] if made() else {}
	var away: bool = to != level
	world.world_view.go_to(to)
	if ask.is_empty() or not away: return
	hud.notice(ask.text)
	if ask.has("at"): world.world_view.glide(ask.at)
	if ask.has("do"): ask.do.call()

# ---------------------------------------------------------------- the mouse and the keys

## Orders that wait for a place on the map, before the world hears the click.
func handle(event: InputEvent) -> bool:
	if not made() or level != 1 or theatre.aim == "" or not event is InputEventMouseButton or not event.pressed: return false
	if event.button_index == MOUSE_BUTTON_RIGHT:
		theatre.aim = ""
		soon()
		return true
	if event.button_index != MOUSE_BUTTON_LEFT: return false
	var spot = world.ground_point(event.position)
	if spot != null:
		theatre.aim_at(spot)
		world.dragging = false
	soon()
	return true

## Bare land clicked at the theatre level: its province.
func clicked(point: Vector3) -> void:
	if made() and level == 1 and world.selected_building == null:
		theatre.study(null, point)
		soon()

func key(event: InputEventKey) -> bool:
	if not made() or covered() or event.ctrl_pressed or event.alt_pressed: return false
	if event.physical_keycode == KEY_ESCAPE and theatre.aim != "":
		theatre.aim = ""
		soon()
		return true
	return battle.key(event.physical_keycode) if level == 0 else (theatre.key(event.physical_keycode) if level == 1 else false)

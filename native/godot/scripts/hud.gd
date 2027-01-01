extends CanvasLayer
## The in-game interface, laid out like a 4X game (Civilization):
## - a top bar of resources, each an icon with its stock and its rate (green
##   when rising, red when falling), the era, and buttons for the Research,
##   Diplomacy, Market, Intelligence and Territory screens and the menu;
## - on the right, the production list: a bar per building or unit with its
##   picture (rendered from the game's own model), name, what it does, cost in
##   resource icons and time, grouped in tabs, or the selected building's own
##   training and missiles;
## - bottom left, the selection panel: a large picture of the selected
##   building or unit group, health, status and the training queue;
## - bottom right, the minimap; notices appear as small cards at the top.
## Buttons call back into world.gd; the panels refresh four times a second.

const Prices := preload("res://scripts/prices.gd")
const Daylight := preload("res://scripts/daylight.gd")
const UI := preload("res://scripts/ui_theme.gd")
const Live := preload("res://scripts/live.gd")
const NewsDesk := preload("res://scripts/news_desk.gd")
const BUILD_MENU := {
	"Economy": ["villageCenter", "cityCenter", "farm", "cottage", "apartments", "luxuryVillas", "housing", "residential", "workerHouse", "warehouse", "foodDepot", "extractor", "offshoreRig", "fishingPlatform", "fishingWharf", "mountainMine", "market", "railwayStation", "stockExchange", "lighthouse", "port", "bank", "oilRefinery", "powerPlant", "solarFarm"],
	"Civic & research": ["school", "library", "university", "techPark", "chipFab", "aiDataCenter", "hospital", "waterTreatment", "museum", "park", "stadium", "cityHall", "tvStation", "policeStation", "fireStation", "worship", "prison", "embassy", "courthouse", "intelAgency", "nuclearReactor"],
	"Military": ["barracks", "tankFactory", "shipyard", "helipad", "airfield", "forwardBase", "ammoDepot", "missileSilo", "fusionCell", "strategicComplex", "specialLab", "samSite", "bunker", "commandCenter"],
}
## The build list in groups under each tab, in the order a city grows.
const BUILD_GROUPS := {
	"Economy": [["Food and resources", ["farm", "extractor", "mountainMine", "offshoreRig", "fishingPlatform", "fishingWharf", "foodDepot", "warehouse"]],
		["Homes", ["cottage", "apartments", "luxuryVillas", "housing", "residential", "workerHouse"]], ["Settlements", ["villageCenter", "cityCenter"]],
		["Trade and industry", ["market", "port", "railwayStation", "stockExchange", "lighthouse", "bank", "oilRefinery", "powerPlant", "solarFarm"]]],
	"Civic & research": [["Education and science", ["school", "library", "university", "techPark", "chipFab", "aiDataCenter"]],
		["Public services", ["hospital", "waterTreatment", "museum", "park", "stadium", "cityHall", "tvStation", "policeStation", "fireStation", "courthouse", "worship", "prison", "embassy"]], ["State", ["intelAgency", "nuclearReactor"]]],
	"Military": [["Training", ["barracks", "tankFactory", "shipyard", "helipad", "airfield", "forwardBase"]], ["Defence", ["bunker", "commandCenter", "samSite"]],
		["Strategic", ["ammoDepot", "missileSilo", "fusionCell"]], ["Weapons of mass destruction", ["strategicComplex", "specialLab"]]],
}
const RESOURCES := [
	["money", "money", "Treasury. Taxes from your citizens, markets and land; spent on everything."],
	["food", "food", "Food. Farms and farmland against what citizens and soldiers eat. At zero, growth stops."],
	["iron", "iron", "Iron. From mines on iron deposits and mountain land; for military buildings, vehicles and railways."],
	["oil", "oil", "Oil. From rigs on oil deposits; for aircraft and some buildings."],
	["silicon", "silicon", "Silicon. From silicon deposits; for high technology and missiles."],
	["uranium", "uranium", "Uranium. From uranium deposits; for the nuclear programme."],
	["gas", "gas", "Natural gas, for winter heating (the last season of each year). With none, homes freeze: unrest, deaths, slow factories."],
]
const GOLD := UI.GOLD
## What an order is called on its button.
const DEMOLISH_TIP := "Take this building down: half of its cost comes back (85% while it is still a building site). Click twice to confirm. Not for the capital or a town."
const ORDER_WORDS := {"Attack-move": "Attack", "Fall back": "In order", "Dig Trench": "Trench", "Field Dugout": "Bunker", "Hedgehog": "Tank barriers", "AT Ditch": "Tank ditch", "Lay Mines": "Mines", "Defence Line": "Draw a line"}
const RIGHT_W := 392.0
const MINI := 196.0

var world: Node
var economy: Node
var _selected = null      # building entity shown, or null
var _shown_key := ""
var _refresh := 0.0
var _side_dirty := false
var _last_side_auto_ms := 0
var _sel_fit_sig := ""
var build_tab := "Economy"
var transport_text := ""
var prod_open := false   ## the player opened the build list (the Build button or B)
var _build_search: LineEdit
var _unit_roster: HBoxContainer
var _roster_scroll: ScrollContainer
var _roster_signature := ""
var _intel_progress: Array = []

var _chips := {}          # resource -> [value Label, rate Label]
var _extra := {}          # "army" etc. -> Label
const STRIP_STORES := preload("res://scripts/top_strip.gd").STORES
var strip: RefCounted      # top_strip.gd: the figures along the top
var needs: Control         # needs_list.gd: what waits for the player
var openings: RefCounted  # openings.gd: the screens that open during a campaign
var _why: Control          # why_card.gd: what a figure is made of
var _era: Label
var _prod: PanelContainer
var _prod_title: Label
var _prod_hint: Label
var _tabs: HBoxContainer
var _list: VBoxContainer
var _sel: PanelContainer
var _sel_pic: TextureRect
var _sel_title: Label
var _sel_sub: Label
var _sel_hp: ProgressBar
var _sel_fuel: ProgressBar
var _sel_info: Label
var _city_tiles: GridContainer   # a town hall's accounts as tiles (Civilization style)
var _city_sig := ""
var _sel_queue: HFlowContainer
var _sel_scroll: ScrollContainer
var _sel_body: MarginContainer
var _sel_medal: Control
var _sel_wide: VBoxContainer   # under the picture, the whole width of the card: orders, cargo, queue
var _sel_compact := false   # several units: a smaller card
var _sel_stats: HBoxContainer
var _stat_values := {}    # caption -> [plate, value Label]
var _commands := {}       # every order by its name; those of troops stand in the bar (zoom_battle.gd)
var _card_orders: Container
var _missile_view := "production"
var _launch_row: HFlowContainer   # missile buttons when a missile ship is selected
var _refit_row: HFlowContainer    # kits for units standing by the works that made them (refits.gd)
var _refit_sig := ""
var _cargo_row: VBoxContainer     # troop transports: what is aboard, Unload / Land at; or Board for troops near one
var _cargo_sig := ""
var _garrison_row: VBoxContainer  # urban garrisons: squads fortified indoors and Evacuate button
var _garrison_sig := ""
var _division_row: HFlowContainer      # form a division of the selected units, add them to one, or open theirs (_fill_division)
var _division_button: Button
var _wing_row: VBoxContainer      # an aircraft carrier: its air wing (on deck, flying, rearming), its reach, and the buttons
var _wing_sig := ""
var _launch_sig := ""
var _health_color := Color.TRANSPARENT
var _notices: VBoxContainer
var strategic: Control           # strategic_strip.gd: a missile being aimed, counted down or incoming
var _sitrep_view: Control        # sitrep_view.gd: the alert banner and the report window's content
var _dock: Control               # notification_dock.gd: the icons for what happens, and the cards that stay open
var _log_button: Button
var _log_tabs := {}
var _fps: Label
var _help: PanelContainer
var _screen_buttons := {}
var _command_row: VBoxContainer   # the rail of screens down the left edge
var _cheats_button: Button = null   # the testing tools (cheats.gd)
var _waiting := {}        # portrait key -> [TextureRect]
var _windows: Node
var _un_sessions: Control
var zoom_ui: Node             # the panels that change with the zoom level (zoom_interface.gd)

func open_un_session(chamber := "council") -> void:
	if _un_sessions != null: _un_sessions.open_session(chamber)

func setup(world_node: Node, economy_node: Node) -> void:
	world = world_node
	economy = economy_node
	_windows = preload("res://scripts/window_manager.gd").new()
	add_child(_windows)
	world.portraits.portrait_ready.connect(_on_portrait)
	# Health bars over damaged units and why a unit stands idle (unit_overlay.gd), under the panels.
	_overlay = preload("res://scripts/unit_overlay.gd").new()
	add_child(_overlay)
	_overlay.setup(world)
	world.map_lenses = preload("res://scripts/map_lenses.gd").new()
	add_child(world.map_lenses)
	world.map_lenses.setup(world, self)
	world.world_view = preload("res://scripts/world_view.gd").new()
	add_child(world.world_view)
	world.world_view.setup(world, self)
	move_child(world.world_view, 0)   # names and counters lie on the map, under every panel
	_build_top_bar()
	_build_production()
	_build_selection()
	_build_minimap()
	# Notices are a feed along the bottom edge, in the lane between the unit card
	# and the minimap, newest at the bottom: out of the middle of the battlefield
	# (they used to stack under the strip, over the play area).
	_notices = VBoxContainer.new()
	_notices.anchor_left = 0.5
	_notices.anchor_right = 0.5
	_notices.anchor_top = 1.0
	_notices.anchor_bottom = 1.0
	_notices.offset_left = -260
	_notices.offset_right = 260
	_notices.offset_top = -14
	_notices.offset_bottom = -14
	_notices.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_notices.alignment = BoxContainer.ALIGNMENT_END
	_notices.add_theme_constant_override("separation", 6)
	_notices.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_notices)
	_dock = preload("res://scripts/notification_dock.gd").new()
	add_child(_dock)
	_dock.setup(self)
	_sitrep_view = preload("res://scripts/sitrep_view.gd").new()
	add_child(_sitrep_view)
	_sitrep_view.setup(self)
	strategic = preload("res://scripts/strategic_strip.gd").new()
	add_child(strategic)
	strategic.setup(self)
	_build_help()
	show_building(null)
	_build_diplomacy_panel()
	_un_sessions = preload("res://scripts/un_session_screen.gd").new()
	add_child(_un_sessions)
	_un_sessions.setup(self)
	var button_hints := preload("res://scripts/button_hints.gd").new()
	button_hints.name = "ButtonHints"
	add_child(button_hints)
	needs = preload("res://scripts/needs_list.gd").new()
	_dock.column.add_child(needs)
	_dock.column.move_child(needs, 0)
	needs.setup(self)
	openings = preload("res://scripts/openings.gd").new(world)
	zoom_ui = preload("res://scripts/zoom_interface.gd").new()
	add_child(zoom_ui)
	zoom_ui.setup(self)
	_why = preload("res://scripts/why_card.gd").new()
	add_child(_why)
	_why.setup(self)

## What a figure is made of, under the control that shows it (why_card.gd). "" lists what a narrow strip has no room for.
func why(key: String, under: Control = null) -> void:
	_why.open(key, under)

func _panels_ready() -> RefCounted:
	if _panels == null: _panels = preload("res://scripts/side_panels.gd").new(self)
	return _panels

func _box(_at: Vector2) -> PanelContainer:
	var box := PanelContainer.new()
	add_child(box)
	return box

func _icon(name: String, px := 22) -> TextureRect:
	var t := TextureRect.new()
	t.texture = UI.icon(name)
	t.custom_minimum_size = Vector2(px, px)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.modulate = UI.RESOURCE_TINT.get(name, UI.CREAM)
	return t

func _text(text: String, size := 15, colour := UI.TEXT, header := false) -> Label:
	var l := Label.new()
	l.text = UI.calm(text)
	l.add_theme_font_size_override("font_size", UI.px(size))
	l.add_theme_color_override("font_color", colour)
	if header:
		l.theme_type_variation = "HeaderLabel"
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func cost_text(cost: Dictionary) -> String:
	var parts := []
	for key in cost:
		parts.append(("$%d" % int(cost[key])) if key == "money" else ("%d %s" % [int(cost[key]), key]))
	return " · ".join(PackedStringArray(parts)) if not parts.is_empty() else "free"

## A row of cost chips: resource icon and amount, red when short.
func _cost_row(cost: Dictionary) -> HFlowContainer:
	var row := HFlowContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for key in cost:
		var chip := HBoxContainer.new()
		chip.add_theme_constant_override("separation", 2)
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.add_child(_icon(key, 16))
		var amount := _text("%d %s" % [int(cost[key]), str(key).capitalize()], 13, UI.CREAM)
		amount.set_meta("res", key)
		amount.set_meta("need", float(cost[key]))
		chip.add_child(amount)
		row.add_child(chip)
	return row

# ---------------------------------------------------------------- top bar

## A thin bronze divider, the way a 4X game parts one yield from the next.
func _divider(height := 24) -> Control:
	var holder := CenterContainer.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var line := ColorRect.new()
	line.color = Color(UI.TRIM, 0.55)
	line.custom_minimum_size = Vector2(1, height)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(line)
	return holder

## A figure in the condensed face of the headings.
func _figure(text: String, size := 16, colour := UI.CREAM) -> Label:
	var l := _text(text, size, colour)
	l.add_theme_font_override("font", UI.narrow())
	return l

func _build_top_bar() -> void:
	var bar := PanelContainer.new()
	# The yield strip: a lit band closed by a gold rule, as a 4X game wears it.
	var style := UI.plate(UI.PANEL_TOP, UI.PANEL_LOW, Color(0, 0, 0, 0), 3.0, UI.LIFT, UI.EDGE, 1)
	style.set_corner_radius_all(0)
	style.content_margin_left = 13
	style.content_margin_right = 400   # the speed buttons and the era cartouche (top_strip.gd RESERVED)
	bar.add_theme_stylebox_override("panel", style)
	bar.anchor_right = 1.0
	bar.offset_bottom = UI.STRIP
	add_child(bar)
	var row := HBoxContainer.new()
	bar.add_child(row)
	# The nation at the head of the strip: its leader in its colour; a click opens the Cabinet.
	row.add_child(_make_leader_face())
	strip = preload("res://scripts/top_strip.gd").new(self)
	strip.build(row)
	# The era is cut into a small brass cartouche pinned to the right end of the
	# strip, so a nation with every store full never pushes it off the screen.
	var cartouche := PanelContainer.new()
	cartouche.add_theme_stylebox_override("panel", UI.box(UI.KEY_LOW, UI.EDGE, 1, 2, 6.0))
	cartouche.tooltip_text = "The era your nation has reached. Press Y for the research tree."
	_era = _text("", 15, UI.BRIGHT, true)
	_era.add_theme_font_override("font", UI.narrow())   # the longest era must fit beside the figures (top_strip.gd RESERVED)
	_era.add_theme_font_size_override("font_size", 17)
	cartouche.add_child(_era)
	var right_end := HBoxContainer.new()
	right_end.name = "TimeControls"
	right_end.anchor_right = 1.0
	right_end.offset_right = -12
	right_end.offset_top = 6
	right_end.alignment = BoxContainer.ALIGNMENT_END
	right_end.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(right_end)
	right_end.add_child(_speed_controls())
	right_end.add_child(cartouche)
	# The rail: every screen of this level down the left edge, one silhouette and one word each; the open screen stays lit.
	var rack := PanelContainer.new()
	rack.name = "Rail"
	var ground := UI.plate(UI.PANEL_TOP, UI.PANEL_LOW, Color(0, 0, 0, 0), 2.0)
	ground.set_corner_radius_all(0)
	ground.border_width_right = 1
	ground.border_color = UI.EDGE
	rack.add_theme_stylebox_override("panel", ground)
	rack.anchor_bottom = 1.0
	rack.offset_top = UI.STRIP
	rack.offset_right = UI.RAIL
	add_child(rack)
	_command_row = VBoxContainer.new()
	_command_row.add_theme_constant_override("separation", 0)
	rack.add_child(_command_row)
	var build_button := UI.tile(Button.new(), "build", "Build", "B")
	build_button.name = "BuildDock"
	build_button.tooltip_text = "Build list (B): houses, farms, mines, factories and more"
	build_button.toggle_mode = true
	build_button.pressed.connect(func(): toggle_build())
	UI.ministry_button(build_button, "build")
	_command_row.add_child(build_button)
	# The same screens in the same places at every zoom level. The ones that open during a campaign (openings.gd) come last,
	# so none moves when they join.
	for b in [["research", "Research", "Y", "Research (Y): discoveries that make everything stronger", func(): toggle_research()],
			["market", "Market", "M", "World market (M): buy what you lack, sell what you have too much of", func(): toggle_panel("market")],
			["cabinet", "Overview", "", "Overview (Tab): paths to victory, your people, world news and trade deals", func(): toggle_cabinet()],
			["land", "Territory", "T", "Territory (T): your land, your towns and the borders", func(): toggle_panel("territory")],
			["diplomacy", "Diplomacy", "G", "Diplomacy (G): friends, enemies, treaties", func(): toggle_diplomacy()],
			["defence", "Defence", "K", "Defence (K): high command, divisions, veterans and your weapons", func(): toggle_panel("defence")],
			["un", "UN", "U", "United Nations (U): the Security Council and the General Assembly", func(): toggle_panel("un")],
			["capital", "Budget", "N", "Budget (N): what comes in, what goes out and what you decide; regions, great works, rebuilding, aid abroad", func(): toggle_panel("works")],
			["intel", "Intel", "I", "Intelligence (I): your spies and theirs", func(): toggle_panel("intel")],
			["missile", "Missiles", "P", "Missiles (P): choose a weapon and a target; the rest is done for you", func(): toggle_panel("ordnance")],
			["log", "Log", "L", "Situation report (L): what is happening to you, grouped, and every message of the match", func(): toggle_log()],
			["menu", "Menu", "", "Menu (Esc)", func(): world.menu.open_pause() if world.menu and world.menu._root != null else null]]:
		if b[0] == "log":
			var spring := Control.new()
			spring.name = "Spring"
			spring.size_flags_vertical = Control.SIZE_EXPAND_FILL
			spring.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_command_row.add_child(spring)
			# Testing tools (cheats.gd): shown only when switched on in Settings, Game.
			_cheats_button = UI.tile(Button.new(), "cheats", "Cheats")
			_cheats_button.name = "CheatsDock"
			_cheats_button.tooltip_text = "Testing tools: every era, money and stores, finish construction, lift the fog, peace"
			_cheats_button.pressed.connect(func(): if world.menu != null: world.menu.open_cheats())
			UI.ministry_button(_cheats_button, "menu")
			_command_row.add_child(_cheats_button)   # (not a screen: kept apart from _screen_buttons)
		var button := UI.tile(Button.new(), b[0], b[1], b[2])
		button.toggle_mode = not b[0] in ["menu", "log"]
		UI.ministry_button(button, b[0])
		_screen_buttons[b[0]] = button
		if b[0] == "log": _log_button = button
		button.tooltip_text = b[3]
		button.pressed.connect(b[4])
		_command_row.add_child(button)
	refresh_cheats()
	_fit_commands()
	refresh_speed()

## The rail holds every screen of the level on the lowest window: its keys grow and shrink with the height.
func _fit_commands() -> void:
	if _command_row == null: return
	# (counted with the screens that have not opened yet, so their keys keep their size when one joins)
	var shown := _command_row.get_children().filter(func(c): return c is Button and (c.visible or c != _cheats_button))
	var tall := floorf(clampf((get_viewport().get_visible_rect().size.y - UI.STRIP - 6.0) / maxf(shown.size(), 1.0), 38.0, 58.0))
	if shown.is_empty() or is_equal_approx(shown[0].custom_minimum_size.y, tall) and is_equal_approx(shown[-1].custom_minimum_size.y, tall): return
	for c in _command_row.get_children():
		if not c is Button: continue
		c.custom_minimum_size = Vector2(UI.RAIL - 6.0, tall)
		c.add_theme_constant_override("icon_max_width", 20 if tall < 46.0 else 26)

var _guide: Node

## The beginner's guide opens in a first campaign (until it is skipped or done).
func start_guide(force := false) -> void:
	if _guide != null and is_instance_valid(_guide):
		_guide.queue_free()
		_guide = null
	if not force and (world.game_time > 5.0 or not preload("res://scripts/beginner_guide.gd").wanted() or "--no-guide" in OS.get_cmdline_user_args()):
		return
	_guide = preload("res://scripts/beginner_guide.gd").new()
	add_child(_guide)
	move_child(_guide, world.map_lenses.get_index() + 1)   # beneath every window, over the marks drawn on the map (unit badges ran across its text)
	_guide.setup(world, self)

## Pause and speed, beside the era: Space pauses, + and - change the speed.
var _speed_buttons: Array = []
var _paused_banner: PanelContainer

func _speed_controls() -> Control:
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", UI.plate(UI.BAND_TOP, UI.BAND_LOW, Color(0, 0, 0, 0), 0.0))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	box.add_child(row)
	for entry in [[0.0, "II", "Pause (Space)"], [1.0, "1x", "Normal speed (-)"], [2.0, "2x", "Twice as fast (+)"], [4.0, "4x", "Four times as fast (+)"]]:
		var b := Button.new()
		b.text = entry[1]
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(34, 32)
		b.add_theme_font_override("font", UI.narrow())
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = entry[2]
		b.add_theme_font_size_override("font_size", 15)
		var speed: float = entry[0]
		b.pressed.connect(func(): world.set_speed(speed))
		row.add_child(b)
		_speed_buttons.append([speed, b])
	_paused_banner = PanelContainer.new()
	_paused_banner.add_theme_stylebox_override("panel", UI.plate(Color(UI.PANEL_TOP, 0.92), Color(UI.PANEL_LOW, 0.92), UI.GOLD, 6.0, UI.LIFT, Color(0, 0, 0, 0), 0, 10))
	_paused_banner.anchor_left = 0.5
	_paused_banner.anchor_right = 0.5
	_paused_banner.offset_left = -150
	_paused_banner.offset_right = 150
	_paused_banner.offset_top = UI.TOP + 28.0
	_paused_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var label := _text("Paused  ·  Space to go on", 18, UI.CREAM, true)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_paused_banner.add_child(label)
	_paused_banner.visible = false
	add_child(_paused_banner)
	return box

## The Cheats button follows the Testing tools setting.
func refresh_cheats() -> void:
	if _cheats_button != null:
		_cheats_button.visible = preload("res://scripts/cheats.gd").allowed(world)

func refresh_speed() -> void:
	var speed: float = world.game_speed
	for pair in _speed_buttons:
		pair[1].set_pressed_no_signal(is_equal_approx(pair[0], speed) or (pair[0] == 0.0 and speed <= 0.0))
	if _paused_banner != null:
		_paused_banner.visible = speed <= 0.0
		_stack_top()

func _top_centre() -> Array:
	var match_panel = world.modes.get("_panel") if world.get("modes") != null else null
	var lens = world.map_lenses.get("_banner") if world.get("map_lenses") != null else null   # what the colours of a lens mean
	return [strategic, match_panel, _guide, _paused_banner, lens].filter(func(p): return is_instance_valid(p) and p.is_visible_in_tree())

## How far to the right the panels at the top centre reach (0: there are none). PAUSED is too brief a guest to count.
func top_centre_end() -> float:
	var end := 0.0
	for p in _top_centre():
		if p is PanelContainer and p != _paused_banner: end = maxf(end, p.get_global_rect().end.x)
	return end

## What stands at the top centre stands one under the other: a missile's strip, the rules of the match, the guide, the
## word PAUSED (it used to lie across the guide's title).
func _stack_top() -> void:
	var y: float = UI.TOP
	for panel in _top_centre():
		if not is_equal_approx(panel.offset_top, y):
			var tall: float = panel.size.y
			panel.offset_top = y
			panel.offset_bottom = y + tall
		y += panel.size.y + 8.0

# ---------------------------------------------------------------- production list

func _make_leader_face() -> Button:
	_id_face = Button.new()
	_id_face.name = "LeaderFace"
	_id_face.custom_minimum_size = Vector2(40, 40)
	_id_face.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_id_face.focus_mode = Control.FOCUS_NONE
	_id_face.pressed.connect(func(): toggle_cabinet())
	var disc := preload("res://scripts/portrait_disc.gd").new()
	_id_face.add_child(disc)
	disc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	disc.offset_left = 3
	disc.offset_top = 3
	disc.offset_right = -3
	disc.offset_bottom = -3
	_id_picture = TextureRect.new()
	_id_picture.name = "LeaderPortrait"
	_id_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_id_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_id_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	disc.add_child(_id_picture)
	_id_picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dress_face()
	return _id_face

## The leader's portrait in the nation's colour (again when a save brings another nation).
func _dress_face() -> void:
	if _id_face == null or world == null or world.map == null or world.map.nations.is_empty():
		return
	var me: Dictionary = world.map.nations[0]
	var gallery := preload("res://scripts/leader_gallery.gd")
	var leader: String = gallery.nation_portrait_identity(me)
	var sig: String = leader + str(me.get("color", ""))
	if sig == _id_sig:
		return
	_id_sig = sig
	_id_picture.texture = gallery.badge(leader)
	var colour := Color(str(me.get("color", "#cdb584")))
	for state in ["normal", "hover", "pressed"]:
		var s := StyleBoxFlat.new()
		s.bg_color = UI.INK
		s.border_color = colour.lightened(0.25 if state != "normal" else 0.0)
		s.set_border_width_all(2 if state == "normal" else 3)
		s.set_corner_radius_all(20)
		s.set_content_margin_all(2)
		_id_face.add_theme_stylebox_override(state, s)
	_id_face.tooltip_text = "%s · %s\nOverview (Tab): paths to victory, your people, world news and trade deals." % [str(me.get("name", "")).split(" · ")[0], leader]

func _build_production() -> void:
	_prod = PanelContainer.new()
	_prod.anchor_left = 1.0
	_prod.anchor_right = 1.0
	_prod.anchor_bottom = 1.0
	_prod.offset_left = -RIGHT_W - 12
	_prod.offset_right = -12
	_prod.offset_top = UI.TOP
	_prod.offset_bottom = -UI.FOOT - 10.0
	# The panel itself carries no padding: the title band runs edge to edge.
	_prod.add_theme_stylebox_override("panel", UI.plate(Color(UI.PANEL_TOP, 0.97), Color(UI.PANEL_LOW, 0.97), UI.TRIM, 0.0, UI.LIFT, Color(0, 0, 0, 0), 0, 8))
	add_child(_prod)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	_prod.add_child(column)
	# The title band: letterspaced capitals on brass, closed by a gold rule.
	var head_band := PanelContainer.new()
	head_band.add_theme_stylebox_override("panel", UI.ministry_band("build"))
	column.add_child(head_band)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	head_band.add_child(head)
	_prod_title = _text(UI.caps("Build"), 18, UI.BRIGHT, true)
	_prod_title.add_theme_font_size_override("font_size", 18)
	_prod_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_prod_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(_prod_title)
	var hide := Button.new()
	hide.text = "—"
	hide.custom_minimum_size = Vector2(30, 24)
	hide.tooltip_text = "Hide the production list (the Build button brings it back)"
	hide.focus_mode = Control.FOCUS_NONE
	hide.pressed.connect(func():
		set_production_open(false)
		if _selected != null:
			world.select_building(null))
	head.add_child(hide)
	_windows.register_window(_prod, head_band, "production")
	# Everything under the band keeps its own margin.
	var body := MarginContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		body.add_theme_constant_override("margin_" + side, 10)
	column.add_child(body)
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 7)
	body.add_child(inner)
	_prod_hint = _text("", 13, UI.MUTED)
	_prod_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_prod_hint.custom_minimum_size = Vector2(RIGHT_W - 56, 0)
	inner.add_child(_prod_hint)
	_build_search = LineEdit.new()
	_build_search.placeholder_text = "Find a building..."
	_build_search.clear_button_enabled = true
	_build_search.text_changed.connect(func(_text):
		_shown_key = ""
		_update_panel())
	inner.add_child(_build_search)
	_tabs = HBoxContainer.new()
	_tabs.add_theme_constant_override("separation", 3)
	inner.add_child(_tabs)
	for tab in BUILD_MENU:
		var t := Button.new()
		t.text = tab
		t.theme_type_variation = "TabButton"
		t.toggle_mode = true
		t.button_pressed = tab == build_tab
		t.focus_mode = Control.FOCUS_NONE
		t.custom_minimum_size = Vector2(0, 30)
		t.add_theme_font_size_override("font_size", 15)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t.pressed.connect(func():
			build_tab = tab
			for other in _tabs.get_children():
				other.button_pressed = other.text == tab
			_shown_key = ""
			_update_panel())
		_tabs.add_child(t)
	# The list sits in a sunken trough, the way a 4X production list does.
	var trough := PanelContainer.new()
	trough.add_theme_stylebox_override("panel", UI.inset(5.0))
	trough.size_flags_vertical = Control.SIZE_EXPAND_FILL
	inner.add_child(trough)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	trough.add_child(scroll)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 4)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	# A button to reopen the list when it is hidden.
	var reopen := Button.new()
	reopen.name = "Reopen"
	reopen.text = "  Build"
	reopen.icon = UI.icon("build")
	reopen.expand_icon = false
	# Top right, under the resource strip: clear of the minimap at any size.
	reopen.anchor_left = 1.0
	reopen.anchor_right = 1.0
	reopen.anchor_top = 0.0
	reopen.anchor_bottom = 0.0
	reopen.offset_left = -150
	reopen.offset_right = -12
	reopen.offset_top = 56
	reopen.offset_bottom = 98
	reopen.expand_icon = true
	reopen.add_theme_constant_override("icon_max_width", 22)
	reopen.tooltip_text = "Open the build list (B)"
	reopen.focus_mode = Control.FOCUS_NONE
	reopen.visible = false   # the dock's Build button replaces it
	reopen.pressed.connect(func(): set_production_open(true))
	add_child(reopen)

## Opens or closes the build list. Opening it clears a selected building, so
## the list is what shows.
func set_production_open(on: bool) -> void:
	prod_open = on
	if on and _selected != null:
		world.select_building(null)
	_shown_key = ""
	_update_panel()

func toggle_build() -> void:
	set_production_open(not prod_open)

## What the right-hand panel shows: "actions" for your own building that
## produces something, "build" when the player opened the build list,
## otherwise nothing (selecting a soldier or clicking the ground no longer
## throws the build list up).
func _panel_mode() -> String:
	if _selected != null and _selected.owner == 0 and _selected.built and _has_actions(_selected):
		return "actions"
	if _selected != null and _selected.owner == 0 and not _selected.built and not _selected.dead and not _selected.def.get("water", false):
		return "site"  # an unfinished building: send workers to finish it
	if prod_open:
		return "build"
	return ""

## A heading inside the list: gold capitals with a hairline rule beneath.
func _section(title: String) -> void:
	var holder := VBoxContainer.new()
	holder.add_theme_constant_override("separation", 3)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := _text(UI.caps(title), 15, GOLD, true)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	holder.add_child(l)
	var rule := ColorRect.new()
	rule.color = Color(UI.TRIM, 0.75)
	rule.custom_minimum_size = Vector2(0, 1)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(rule)
	_list.add_child(holder)

## One production bar: picture, name, one line of what it does, cost chips,
## time. Disabled (dimmed) when it cannot be afforded or is locked.
func _bar(key: String, title: String, desc: String, cost: Dictionary, seconds: float, locked: String, action: Callable, action_label := "") -> void:
	var b := Button.new()
	b.theme_type_variation = "RowButton"
	b.focus_mode = Control.FOCUS_NONE
	var instruction_help: String = "Pick a site on the map." if world.building_defs.has(key) else ""
	if world.unit_defs.has(key):
		var men: int = Prices.men(Prices.id_of(world, 0), key)
		instruction_help = "Train one. The cost is paid now." if men <= 1 else "Trains one squad: its %d men come out together. The cost is paid now." % men
		var real: String = Prices.card(world, 0, key)
		if real != "": instruction_help += "\n" + real
	b.tooltip_text = "%s\n%s%s" % [instruction_help, desc, "\nUnavailable: " + locked if locked != "" else ""]
	b.set_meta("cost", cost)
	b.set_meta("locked", locked != "")
	b.pressed.connect(action)
	# Picture, name and price at a glance; the points and the whole description wait under the pointer.
	var text := VBoxContainer.new()
	text.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	text.offset_left = 8
	text.offset_right = -8
	text.offset_top = 8
	text.offset_bottom = -8
	text.add_theme_constant_override("separation", 4)
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(text)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.add_child(head)
	var pic := TextureRect.new()
	pic.custom_minimum_size = Vector2(70, 50)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_set_portrait(pic, key)
	var stage := PanelContainer.new()
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	stage.add_theme_stylebox_override("panel", UI.box(UI.INK, UI.EDGE, 1, 2, 2.0))
	stage.add_child(pic)
	head.add_child(stage)
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", 1)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(words)
	var name := _figure(title, 18, UI.BRIGHT)
	name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_child(name)
	# Units and buildings: their role in a line (brief.gd). Missile specifications remain whole.
	var Brief := preload("res://scripts/brief.gd")
	var short := {}
	if world.unit_defs.has(key) and desc == str(world.unit_defs[key].get("desc", "")):
		short = Brief.unit(world, key)
		b.tooltip_text = "%s\n%s" % ["\n".join(PackedStringArray(short.points.map(func(p): return "•  " + str(p)))), b.tooltip_text]
	elif not key.begins_with("missile:") and desc.length() > 100:
		short = Brief.shorten(desc)
	var line := _text(desc if short.is_empty() else str(short.role), 14, UI.MUTED)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	(text if key.begins_with("missile:") else words).add_child(line)
	if not cost.is_empty():
		var prices := _cost_row(cost)
		prices.name = "ProductionCost"
		text.add_child(prices)
	var verb: String = action_label
	if verb == "":
		verb = "Produce weapon" if key.begins_with("missile:") else ("Train unit" if world.unit_defs.has(key) else "Place building")
		if seconds <= 0.0: verb = title
	var instruction := _figure("%s%s" % [verb, "  ·  %d sec" % int(seconds) if seconds > 0.0 else ""], 14, UI.MUTED)
	instruction.name = "ActionLabel"
	instruction.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.add_child(instruction)
	if locked != "":
		var reason := _text("Unavailable: " + locked, 14, UI.BAD)
		reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.add_child(reason)
	text.minimum_size_changed.connect(func(): b.custom_minimum_size.y = text.get_combined_minimum_size().y + 18)
	b.custom_minimum_size.y = 110
	_list.add_child(b)

func _set_portrait(pic: TextureRect, key: String) -> void:
	pic.set_meta("portrait_key", key)
	var tex: Texture2D = world.portraits.get_portrait(key)
	if tex != null:
		pic.texture = tex
	else:
		pic.texture = UI.icon("missile" if key.begins_with("missile:") else ("army" if world.unit_defs.has(key) else "build"))
		if not _waiting.has(key):
			_waiting[key] = []
		_waiting[key].append(pic)

func _on_portrait(key: String, tex: Texture2D) -> void:
	for pic in _waiting.get(key, []):
		if is_instance_valid(pic) and tex != null:
			pic.texture = tex
	_waiting.erase(key)

# ---------------------------------------------------------------- selection panel

func _build_selection() -> void:
	_sel = PanelContainer.new()
	_sel.add_theme_stylebox_override("panel", UI.plate(Color(UI.PANEL_TOP, 0.97), Color(UI.PANEL_LOW, 0.97), UI.TRIM, 0.0, UI.LIFT, Color(0, 0, 0, 0), 0, 8))
	add_child(_sel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	_sel.add_child(column)
	# The name of what is selected rides its own band, as in a 4X portrait.
	var head_band := PanelContainer.new()
	head_band.add_theme_stylebox_override("panel", UI.band(8.0))
	column.add_child(head_band)
	_sel_title = _text("", 19, UI.BRIGHT, true)
	_sel_title.add_theme_font_size_override("font_size", 19)
	_sel_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	head_band.add_child(_sel_title)
	_windows.register_window(_sel, head_band, "selection")
	_sel_scroll = ScrollContainer.new()
	_sel_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_sel_scroll)
	var body := MarginContainer.new()
	_sel_body = body
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		body.add_theme_constant_override("margin_" + side, 10)
	_sel_scroll.add_child(body)
	_sel_wide = VBoxContainer.new()
	_sel_wide.add_theme_constant_override("separation", 8)
	body.add_child(_sel_wide)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_sel_wide.add_child(row)
	# The picture stands on its owner's colour.
	_sel_medal = Control.new()
	_sel_medal.set_script(preload("res://scripts/medallion.gd"))
	_sel_medal.custom_minimum_size = Vector2(96, 96)
	_sel_medal.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_sel_pic = TextureRect.new()
	_sel_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_sel_pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_sel_pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sel_pic.offset_top = 2
	_sel_pic.offset_bottom = 2
	_sel_medal.add_child(_sel_pic)
	row.add_child(_sel_medal)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 5)
	row.add_child(col)
	_sel_sub = _text("", 13, GOLD)
	_sel_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_sel_sub)
	_sel_hp = ProgressBar.new()
	_sel_hp.custom_minimum_size = Vector2(0, 14)
	_sel_hp.custom_minimum_size.y = 22
	_sel_hp.show_percentage = true
	_sel_hp.add_theme_stylebox_override("fill",UI.plate(Color("6fae7a"),Color("30684a"),Color(0,0,0,0),0.0,Color(1,1,1,0.25)))
	col.add_child(_sel_hp)
	# The aircraft's fuel, under its health: it flies home when this runs out.
	_sel_fuel = ProgressBar.new()
	_sel_fuel.custom_minimum_size = Vector2(0, 18)
	_sel_fuel.show_percentage = false
	_sel_fuel.max_value = 100.0
	_sel_fuel.add_theme_stylebox_override("fill", UI.plate(Color("e0a94a"), Color("9a6b22"), Color(0, 0, 0, 0), 0.0, Color(1, 1, 1, 0.25)))
	_sel_fuel.visible = false
	var fuel_label := _text("", 12, UI.BRIGHT)
	fuel_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	fuel_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	fuel_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	fuel_label.add_theme_constant_override("outline_size", 4)
	fuel_label.add_theme_color_override("font_outline_color", Color(0.039, 0.107, 0.120, 0.95))
	_sel_fuel.add_child(fuel_label)
	_sel_fuel.set_meta("label", fuel_label)
	col.add_child(_sel_fuel)
	# Stat plaques: a small caption over a large figure, as a 4X unit card shows them.
	_sel_stats = HBoxContainer.new()
	_sel_stats.add_theme_constant_override("separation", 4)
	col.add_child(_sel_stats)
	for caption in ["ATTACK", "ACCURACY", "RANGE", "SPEED", "HEALTH"]:
		var plate := PanelContainer.new()
		plate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		plate.add_theme_stylebox_override("panel", UI.box(UI.INK, Color(0, 0, 0, 0), 0, 2, 4.0))
		var stack := VBoxContainer.new()
		stack.add_theme_constant_override("separation", -2)
		plate.add_child(stack)
		var cap := _text(caption, 12, UI.MUTED)
		cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		stack.add_child(cap)
		var value := _figure("", 17)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		stack.add_child(value)
		_sel_stats.add_child(plate)
		_stat_values[caption] = [plate, value]
	var commands := HFlowContainer.new()   # what a building is told here; the orders of troops move to the bar (zoom_battle.gd)
	_card_orders = commands
	commands.add_theme_constant_override("h_separation", 4)
	commands.add_theme_constant_override("v_separation", 4)
	_sel_wide.add_child(commands)
	for action in ["Attack-move","Bombard","Smoke","Fall back","Repair","Dig Trench","Field Dugout","Hedgehog","AT Ditch","Lay Mines","Defence Line","Exit Trench","Enter building","Take town","Take down","Power line","Buy land","Demolish"]:
		var icon_of: Dictionary = {"Attack-move": "attack", "Bombard": "bombard", "Smoke": "smoke", "Fall back": "fallback", "Repair": "repair", "Dig Trench": "trench", "Field Dugout": "dugout", "Hedgehog": "hedgehog", "AT Ditch": "ditch", "Lay Mines": "mines", "Defence Line": "line", "Exit Trench": "shelter", "Enter building": "base", "Take town": "town", "Take down": "demolish", "Power line": "electricity", "Buy land": "buyland", "Demolish": "demolish"}
		var button := UI.tile(Button.new(), icon_of[action], ORDER_WORDS.get(action, action), {"Smoke": "V", "Fall back": "X"}.get(action, ""), Vector2(74, 54), 23)
		button.toggle_mode = action in ["Attack-move", "Bombard", "Lay Mines", "Defence Line", "Enter building", "Take town", "Take down"]
		button.tooltip_text = {
			"Attack-move":"Move to a destination and engage suitable targets along the way. Ctrl + right click.",
			"Bombard":"Fire at a ground position or infrastructure. Alt + right click. Requires a suitable weapon.",
			"Smoke":"Armoured vehicles fire a smoke screen toward the enemy: aimed fire cannot find what is behind it. Reloads in 45 seconds. V.",
			"Fall back":"Retreat in order, toward the nearest town, in two halves: one moves while the other fires. Armour covers it with smoke. X.",
			"Repair":"Repair damaged vehicles or completed buildings for $0.25 per HP. Pauses in combat. Workers right-clicked onto a damaged building mend it faster.",
			"Dig Trench":"Order selected infantry to dig a fighting trench where they stand: $20 for each stretch, with room for 10 men. They go in when it is done.",
			"Field Dugout":"Order selected infantry to build a forward bunker ($45 each). Room for 20 men, under a roof.",
			"Hedgehog":"Place steel anti-tank hedgehogs ($15 each). Blocks hostile tanks and vehicles; engineers must breach them.",
			"AT Ditch":"Dig an anti-tank ditch ($25 each). Blocks hostile tanks and vehicles until filled by engineers.",
			"Lay Mines":"Click on the battlefield to lay an anti-tank minefield ($30).",
			"Defence Line":"Click two points on the map to build a defensive line. Click again to cycle type (Hedgehogs, AT Ditch, Trenches, Bunkers, AT/AP Mines).",
			"Exit Trench":"Into the nearest trench or bunker of yours with room, or out of it. Right-clicking a trench sends them in too.",
			"Enter building":"Infantry go into one of your buildings and fire from its windows. Press this, then click the building. A plain right click beside or on a building only sends them to that spot.",
			"Take town":"The selected troops go into a foreign town, hold its centre and capture it. Press this, then click the town. Troops that only stand near a town never capture it.",
			"Take down":"Your troops take down your own trenches, bunkers, obstacles and minefields. Click one, or drag across several. Half the price comes back.",
			"Power line":"Build a power line from this town to the nearest place with electricity.",
			"Buy land":"Buy free land next to this settlement: $1000 a hex, up to 4 hexes.",
			"Demolish":DEMOLISH_TIP
		}[action]
		_commands[action] = button
		button.pressed.connect(func():
			if action=="Buy land":
				if _selected != null:
					world.begin_land_purchase(_selected)
			elif action=="Power line":
				if _selected != null: notice(world.power_grid.connect_town(_selected))
			elif action=="Smoke":
				world.field_command.smoke(_selected_units())
			elif action=="Fall back":
				world.field_command.fall_back(_selected_units())
			elif action=="Repair":
				world.Repairs.request(world,[_selected] if _selected!=null else _selected_units())
			elif action in ["Dig Trench", "Field Dugout", "Hedgehog", "AT Ditch"]:
				if world.fortifications != null:
					var kind: String = str({"Dig Trench": "trench", "Field Dugout": "dugout", "Hedgehog": "hedgehog", "AT Ditch": "atDitch"}[action])
					world.fortifications.order_dig(_selected_units(), kind)
			elif action=="Exit Trench":
				if world.fortifications != null:
					var sel_u := _selected_units()
					if sel_u.any(func(u): return u.get("garrisoned_in") != null):
						world.fortifications.order_exit(sel_u)
					else:
						var shelter: Dictionary = world.fortifications.nearest_open_shelter_for(sel_u, 28.0)
						if not shelter.is_empty():
							world.fortifications.order_enter(sel_u, shelter)
			elif action=="Lay Mines":
				if world.order_mode in ["mine", "apMine"]:
					world.order_mode = ""
					return
				world.order_mode = "apMine" if Input.is_key_pressed(KEY_SHIFT) else "mine"
				world.def_line_start = null
				notice("Lay Mines (%s): click on the battlefield to place a minefield ($30). Shift-click selects anti-personnel mines. Click again to cancel." % ("Anti-Personnel" if world.order_mode == "apMine" else "Anti-Tank"))
			elif action=="Defence Line":
				var cycle := ["hedgehog", "atDitch", "trench", "dugout", "atMine", "apMine"]
				var labels := {"hedgehog": "Anti-tank Hedgehogs ($15)", "atDitch": "Anti-tank Ditch ($25)", "trench": "Fighting Trenches ($20)", "dugout": "Forward Bunkers ($45)", "atMine": "Anti-tank Mines ($30)", "apMine": "Anti-personnel Mines ($30)"}
				var cur := str(world.order_mode).substr(5) if str(world.order_mode).begins_with("line:") else ""
				var next_kind: String = cycle[(cycle.find(cur) + 1) % cycle.size()] if cur in cycle else "hedgehog"
				world.order_mode = "line:" + next_kind
				world.def_line_start = null
				notice("Defence Line (%s): click start point, then end point, or drag from one to the other. Click button again to switch type." % labels[next_kind])
			elif action=="Demolish":
				if _selected != null:
					var now: float = Time.get_ticks_msec() / 1000.0
					if now - _demolish_armed < 4.0 and is_same(_demolish_target, _selected):
						_demolish_armed = -99.0
						var why: String = world.demolish(_selected)
						if why != "": notice(why)
					else:
						_demolish_armed = now
						_demolish_target = _selected
						notice("Click Demolish again to take down the %s." % _selected.def.name)
			elif action=="Take down":
				world.field_works.begin()
			elif action in ["Enter building", "Take town"]:
				var wanted: String = {"Enter building": "enter", "Take town": "take"}[action]
				world.order_mode = "" if world.order_mode == wanted else wanted
				if world.order_mode != "": notice("Enter building: click one of your buildings. Right-click cancels." if wanted == "enter" else "Take town: click the town they should capture. Right-click cancels.")
			else:
				var mode := "bombard" if action=="Bombard" else "attack"
				if world.order_mode == mode:
					world.order_mode = ""
					return
				world.order_mode = mode
				world.hud.notice("%s: click a place on the battlefield." % ORDER_WORDS.get(action, action)))
		commands.add_child(button)
	_launch_row = HFlowContainer.new()
	_launch_row.add_theme_constant_override("separation", 4)
	_launch_row.visible = false
	_sel_wide.add_child(_launch_row)
	_refit_row = HFlowContainer.new()
	_refit_row.visible = false
	_sel_wide.add_child(_refit_row)
	_cargo_row = VBoxContainer.new()
	_cargo_row.add_theme_constant_override("separation", 4)
	_cargo_row.visible = false
	_sel_wide.add_child(_cargo_row)
	_division_row = HFlowContainer.new()
	_division_row.visible = false
	_sel_wide.add_child(_division_row)
	_division_button = _button(_division_row, "", func(): _division_press(), true, "good")
	_garrison_row = VBoxContainer.new()
	_garrison_row.add_theme_constant_override("separation", 4)
	_garrison_row.visible = false
	_sel_wide.add_child(_garrison_row)
	_wing_row = VBoxContainer.new()
	_wing_row.add_theme_constant_override("separation", 4)
	_wing_row.visible = false
	_sel_wide.add_child(_wing_row)
	var health := Control.new()
	health.set_script(preload("res://scripts/health_overlay.gd"))
	world.health_overlay = health  # the feature probe can hide it
	health.world = world
	health.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(health)
	move_child(health,0)
	_sel_info = _text("", 13, UI.TEXT)
	_sel_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sel_info.custom_minimum_size = Vector2(200, 0)
	col.add_child(_sel_info)
	_city_tiles = GridContainer.new()
	_city_tiles.columns = 3
	_city_tiles.add_theme_constant_override("h_separation", 6)
	_city_tiles.add_theme_constant_override("v_separation", 6)
	_city_tiles.visible = false
	_sel_wide.add_child(_city_tiles)
	_sel_queue = HFlowContainer.new()
	_sel_queue.add_theme_constant_override("h_separation", 4)
	_sel_queue.add_theme_constant_override("v_separation", 4)
	_sel_wide.add_child(_sel_queue)
	_roster_scroll = ScrollContainer.new()
	_roster_scroll.custom_minimum_size.y = 76
	_roster_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_sel_wide.add_child(_roster_scroll)
	_unit_roster = HBoxContainer.new()
	_unit_roster.add_theme_constant_override("separation", 5)
	_roster_scroll.add_child(_unit_roster)
	_roster_scroll.hide()
	body.minimum_size_changed.connect(_layout_selection, CONNECT_DEFERRED)
	get_viewport().size_changed.connect(_layout_selection, CONNECT_DEFERRED)
	_sel.visible = false

func _build_minimap() -> void:
	var frame := PanelContainer.new()
	_windows.obstacles.append(frame)
	frame.anchor_left = 1.0
	frame.anchor_right = 1.0
	frame.anchor_top = 1.0
	frame.anchor_bottom = 1.0
	frame.offset_left = -MINI - 24
	frame.offset_right = -12
	frame.offset_top = -MINI - 24
	frame.offset_bottom = -12
	frame.add_theme_stylebox_override("panel", UI.plate(Color(UI.PANEL_TOP, 0.97), Color(UI.PANEL_LOW, 0.97), UI.TRIM, 5.0, UI.LIFT, Color(0, 0, 0, 0), 0, 7))
	add_child(frame)
	var well := PanelContainer.new()
	well.add_theme_stylebox_override("panel", UI.inset(2.0))
	frame.add_child(well)
	var map := preload("res://scripts/minimap.gd").new()
	_minimap = map
	map.custom_minimum_size = Vector2(MINI, MINI)
	well.add_child(map)
	map.setup(world)
	_fps = _text("", 11, Color(1, 1, 1, 0.4))
	_fps.anchor_left = 1.0
	_fps.anchor_right = 1.0
	_fps.anchor_top = 1.0
	_fps.anchor_bottom = 1.0
	_fps.offset_left = -MINI - 24
	_fps.offset_right = -16
	_fps.offset_top = -30
	_fps.offset_bottom = -14
	_fps.z_index = 1
	_fps.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(_fps)

func _build_help() -> void:
	_help = PanelContainer.new()
	_help.anchor_left = 0.5
	_help.anchor_right = 0.5
	_help.anchor_top = 0.5
	_help.anchor_bottom = 0.5
	_help.offset_left = -300
	_help.offset_right = 300
	_help.offset_top = -300
	_help.offset_bottom = 300
	_help.visible = false
	_help.add_theme_stylebox_override("panel", UI.plate(Color("282e2d"), Color("161918"), UI.TRIM, 0.0, UI.LIFT, Color(0, 0, 0, 0), 0, 9))
	add_child(_help)
	var sheet := VBoxContainer.new()
	sheet.add_theme_constant_override("separation", 0)
	_help.add_child(sheet)
	var head_band := PanelContainer.new()
	head_band.add_theme_stylebox_override("panel", UI.band(9.0))
	sheet.add_child(head_band)
	var head := _text(UI.caps("Controls"), 19, UI.BRIGHT, true)
	head.add_theme_font_size_override("font_size", 19)
	head_band.add_child(head)
	_windows.register_window(_help, head_band, "help")
	var body := MarginContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		body.add_theme_constant_override("margin_" + side, 14)
	sheet.add_child(body)
	var scroll := ScrollContainer.new()
	scroll.name = "HelpScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(scroll)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 5)
	scroll.add_child(col)
	for line in [["Move the camera", "W A S D or arrows, the screen edge, or Shift + middle mouse drag"],
			["Turn / tilt / zoom", "Hold the middle mouse button and drag to turn and tilt  ·  mouse wheel zooms toward the cursor"],
			["The whole world", "Keep rolling the wheel down (or press Z): armies become counters you can select and order, and nations can be clicked to talk, trade, ally or go to war. Roll up over a place, or double click it, to dive back to the battle."],
			["Select", "Click or drag a box  ·  Shift + click adds or removes  ·  double click: all of that kind on screen"],
			["Unit badges", "Far away: W worker · INF infantry · ARM armour · ART artillery · AA air defence · AIR aircraft · SEA ship. × = how many. Gold frame: selected."],
			["Overview", "Tab: paths to victory, your people, world news and trade deals"],
			["Orders", "Right click: move or attack  ·  Ctrl + right click: attack on the way  ·  Shift + right click: add a leg to the route  ·  H stop  ·  V smoke  ·  X retreat in order"],
			["Towns", "Troops stand where you send them, also beside a town. Take town: press it, then click a foreign town, and they go in and capture it. Enter building (under Fortify): infantry go into one of yours."],
			["What a figure means", "Click any figure in the strip at the top: what raises it, what lowers it, and what you can do"],
			["Groups", "Ctrl + 1 to 9: make a group of the selected units  ·  1 to 9: select it, twice to look at it"],
			["Bombard", "Alt + right click: fire at ground or infrastructure (armed vehicles)"],
			["Aircraft", "Limited salvos; empty aircraft return to a supplied airfield / helipad to rearm"],
			["Build", "B opens the list  ·  pick a building, then a green hex (Shift keeps placing)  ·  workers: right-click a site to build, Shift queues"],
			["Screens", "Y research  ·  G diplomacy  ·  M market  ·  I intelligence  ·  T territory"],
			["Game", "F5 quick save  ·  F9 quick load  ·  F7 clear view: only the land and the map  ·  F11 full screen  ·  Esc cancel / pause menu  ·  L message log  ·  U United Nations  ·  K defence  ·  F1 this help"],
			["Speed", "Space: pause  ·  + and -: 1x, 2x, 4x (the buttons beside the era do the same)"],
			["Windows", "Drag a window by its title to move it; its contents and pending decisions stay open"],
			["Minimap", "Click or drag on it to jump anywhere on the island"]]:
		var row := HBoxContainer.new()
		var k := _text(line[0], 14, GOLD)
		k.custom_minimum_size = Vector2(126, 0)
		row.add_child(k)
		var v := _text(line[1], 14, UI.TEXT)
		v.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(v)
		col.add_child(row)
	var replay := Button.new()
	replay.text = "Replay first steps"
	replay.focus_mode = Control.FOCUS_NONE
	replay.pressed.connect(func(): _help.hide(); start_guide(true))
	sheet.add_child(replay)
	var report := Button.new()
	report.text = "Report a problem"
	report.focus_mode = Control.FOCUS_NONE
	report.tooltip_text = "Writes a report with the version, your machine and the last messages, copies it and opens the folder with the game's log."
	report.pressed.connect(func():
		var folder: String = preload("res://scripts/diagnostics.gd").send(world)
		notice("A report was copied to the clipboard and saved in %s: paste it in your message and attach godot.log from the same folder." % folder))
	sheet.add_child(report)
	var close := Button.new()
	close.text = "Close (F1)"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(toggle_help)
	sheet.add_child(close)
	get_viewport().size_changed.connect(_fit_help)
	_fit_help.call_deferred()

func _fit_help() -> void:
	if not is_instance_valid(_help):
		return
	var view := get_viewport().get_visible_rect().size
	var dimensions := Vector2(minf(640.0, view.x - 24.0), minf(640.0, view.y - 84.0))
	_help.size = dimensions
	# Preserve a player's dragged position, while keeping the footer reachable.
	if not _windows.positions.has("help"):
		_windows._set_position(_help, (view - dimensions) * 0.5)
	_windows.reflow(_help)

func toggle_help() -> void:
	_help.visible = not _help.visible
	if _help.visible:
		_fit_help.call_deferred()

# ---------------------------------------------------------------- refresh

var hover_probe := Vector2.INF   # tests and screenshots: a point to hover instead of the mouse

## What the hover tag says about unit `u`: its name, whose it is, its health.
func hover_text(u: Dictionary) -> String:
	var who: String = "Yours" if int(u.owner) == 0 else world.diplomacy.name_of(int(u.owner))
	var name: String = preload("res://scripts/national_variants.gd").name_for(world, int(u.owner), u.key)
	return " %s  ·  %s  ·  %d / %d " % [name, who, int(maxf(u.hp, 0.0)), int(u.max_hp)]

## The visible unit under `mouse`, using the same hull and margin as clicks.
func unit_at_screen(mouse: Vector2) -> Variant:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null:
		return null
	# Hover and click must recognise the same hull, including a ship's bow.
	return world.Picking.pick(cam, world.units.filter(func(u):
		return not u.dead and u.node.is_visible_in_tree() and not u.get("stowed", false) and (world.fog == null or world.fog.shows(u))), mouse)

func idle_workers() -> Array:
	return world.units.filter(func(u): return u.owner == 0 and not u.dead and u.key == "worker" and u.get("build_site") == null and u.get("target") == null and u.get("build_queue", []).is_empty())

## Idle workers go to the buildings that wait for hands; with none waiting, the build list opens for a new one.
func put_idle_to_work() -> void:
	var idle := idle_workers()
	var sent := 0
	for site in world.buildings:
		if idle.is_empty(): break
		if site.owner != 0 or site.built or site.dead or world.GreatWorks.is_work(site.key) or int(site.get("builders", 0)) > 0: continue
		var at: Vector3 = site.root.position
		idle.sort_custom(func(a, b): return a.node.position.distance_squared_to(at) < b.node.position.distance_squared_to(at))
		world.order_build(idle.slice(0, 2), site)
		sent += mini(2, idle.size())
		idle = idle.slice(2)
	if sent > 0:
		notice("%d worker%s on the way to an unfinished building." % [sent, "" if sent == 1 else "s"])
		return
	if idle.is_empty(): return
	select_idle_workers()
	set_production_open(true)

func select_idle_workers() -> void:
	var idle := idle_workers()
	if idle.is_empty():
		return
	world.select_building(null)
	for u in world.units:
		u.selected = false
	for u in idle:
		u.selected = true
	world.cam_focus = idle[0].node.position
	notice("%d idle worker%s selected: right-click an unfinished building to send them." % [idle.size(), "" if idle.size() == 1 else "s"])

## The unit under the mouse, named in a small tag beside the cursor (players
## had no way to tell an enemy rifleman from an engineer without selecting it).
var _hover_tag: Label
var _hover_t := 0.0
func _hover_unit(delta: float) -> void:
	_hover_t += delta
	if _hover_t < 0.12:
		return
	_hover_t = 0.0
	if _hover_tag == null:
		_hover_tag = _text("", 13, UI.CREAM)
		_hover_tag.name = "HoverTag"
		var bg := UI.box(Color(0.059, 0.127, 0.140, 0.88), Color(0.85, 0.76, 0.54, 0.6), 1, 6, 4.0)
		_hover_tag.add_theme_stylebox_override("normal", bg)
		_hover_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_hover_tag.z_index = 50
		add_child(_hover_tag)
	var mouse: Vector2 = get_viewport().get_mouse_position() if hover_probe == Vector2.INF else hover_probe
	var over_ui: bool = get_viewport().gui_get_hovered_control() != null and hover_probe == Vector2.INF
	var best = null if over_ui or world.placing != "" else unit_at_screen(mouse)
	if best == null:
		_hover_tag.visible = false
		return
	_hover_tag.text = hover_text(best)
	_hover_tag.add_theme_color_override("font_color", UI.CREAM if int(best.owner) == 0 else (UI.BAD if world.diplomacy.at_war(0, int(best.owner)) else UI.TEXT))
	_hover_tag.reset_size()
	var at := mouse + Vector2(16, 18)
	var view: Vector2 = get_viewport().get_visible_rect().size
	at.x = minf(at.x, view.x - _hover_tag.size.x - 8.0)
	at.y = minf(at.y, view.y - _hover_tag.size.y - 8.0)
	_hover_tag.position = at
	_hover_tag.visible = true

func _process(delta: float) -> void:
	if economy == null:
		return
	var real_delta: float = delta / maxf(Engine.time_scale, 0.001)
	var holding_click: bool = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	_fit_commands()
	_hover_unit(real_delta)
	if _side_dirty and side_mode != "" and not holding_click and Time.get_ticks_msec() - _last_side_auto_ms >= 450:
		_side_dirty = false
		_last_side_auto_ms = Time.get_ticks_msec()
		refresh_side()
	_refresh += real_delta
	if _refresh < 0.25:
		return
	_refresh = 0.0
	_follow_divisions(holding_click)
	_stack_top()
	_command_row.get_node("BuildDock").set_pressed_no_signal(prod_open and _prod.visible)
	for screen in _screen_buttons:
		var active: bool = (_rs != null and _rs.visible) if screen == "research" else ((_cabinet != null and _cabinet.visible) if screen == "cabinet" else side_mode == {"land": "territory", "capital": "works", "missile": "ordnance"}.get(screen, screen))
		_screen_buttons[screen].set_pressed_no_signal(active)
	# Fit notices into the free lane between both docks, including when the
	# construction list and a diplomatic window are open at the same time.
	var viewport_width := get_viewport().get_visible_rect().size.x
	# The feed runs along the bottom between the unit card and the minimap, and
	# clear of a ministry window that reaches down that far.
	var feed_top: float = get_viewport().get_visible_rect().size.y - 14.0 - maxf(_notices.size.y, 120.0)
	# Floating windows can sit on either side. Find a free interval instead of
	# assuming ministries always stay left and production always stays right.
	var lanes: Array[Vector2] = [Vector2(UI.LEFT, viewport_width - 16.0)]
	for panel in _windows.windows.values() + _windows.obstacles:
		if not is_instance_valid(panel) or not panel.is_visible_in_tree(): continue
		var rect: Rect2 = panel.get_global_rect().grow(14.0)
		if rect.end.y <= feed_top: continue
		var remaining: Array[Vector2] = []
		for lane in lanes:
			if rect.end.x <= lane.x or rect.position.x >= lane.y:
				remaining.append(lane)
			else:
				if rect.position.x > lane.x: remaining.append(Vector2(lane.x, rect.position.x))
				if rect.end.x < lane.y: remaining.append(Vector2(rect.end.x, lane.y))
		lanes = remaining
	var best_lane := Vector2(UI.LEFT, viewport_width - MINI - 40.0)
	var widest := 0.0
	for lane in lanes:
		if lane.y - lane.x > widest:
			widest = lane.y - lane.x
			best_lane = lane
	if widest < 160.0: best_lane = Vector2(UI.LEFT, viewport_width - MINI - 40.0)
	var lane_left := best_lane.x
	var lane_right := best_lane.y
	var notice_width := minf(560.0, maxf(160.0, lane_right - lane_left))
	var notice_left := clampf(viewport_width * 0.5 - notice_width * 0.5, lane_left, maxf(lane_left, lane_right - notice_width))
	_notices.offset_left = notice_left - viewport_width * 0.5
	_notices.offset_right = _notices.offset_left + notice_width
	var clock: int = world.clock()
	_dress_face()
	if world.game_time - _history_at >= 5.0:
		_history_at = world.game_time
		var army: int = world.units.filter(func(u): return u.owner == 0 and not u.dead and u.key != "worker").size()
		for pair in [["money", economy.res.get("money", 0.0)], ["income", preload("res://scripts/budget.gd").net(world)], ["citizens", economy.civilians], ["army", float(army)], ["research", float(world.research.completed_count()) if world.research else 0.0]]:
			history[pair[0]].append(float(pair[1]))
			if history[pair[0]].size() > 144:
				history[pair[0]].pop_front()   # the last 12 minutes
	strip.refresh()
	openings.update(real_delta + 0.25)
	if world.research:
		_era.text = "%s  ·  Year %d  ·  %s" % [world.research.eras[world.research.era].name, Daylight.year(world.game_time), Daylight.season_name(world.game_time)]
		_era.tooltip_text = "%s. %s comes in %d min. In winter, homes burn natural gas.%s" % [Daylight.season_name(world.game_time), Daylight.season_name(world.game_time + Daylight.SEASON_LENGTH), ceili(Daylight.season_left(world.game_time) / 60.0), "\n" + world.conditions.report() if world.get("conditions") != null else ""]
	_fps.visible = world.show_fps
	_fps.text = "%d FPS" % Engine.get_frames_per_second()
	if _selected != null and _selected.dead:
		show_building(null)  # an enemy building stays selected: its card shows who holds it
	_update_panel()
	if side_mode == "diplomacy" and _panels.diplomacy_tab == "nations":
		var now: String = world.world_view.card_signature(_panels.nation_shown())
		if now != _card_was: _mark_side_dirty()
		_card_was = now
	if side_mode == "intel" and world.espionage != null:
		for item in _intel_progress:
			if not is_instance_valid(item.bar): continue
			var left := maxf(0, float(item.ends) - world.espionage.clock)
			item.bar.value = 1.0 - left / maxf(1, float(item.duration))
			item.label.text = "%s · %ds" % [item.title, ceili(left)]
	world.spent("hud", clock)

## Road or rail planning status (empty ends it).
func show_transport(text: String) -> void:
	transport_text = text
	_shown_key = ""
	_update_panel()

## null shows the build menu; a building entity shows its details and training.
var _diplomatic_contact_screen: Control
var _resource_site: PanelContainer

func open_resource_site(dep) -> void:
	if _resource_site == null:
		if dep == null: return
		_resource_site = preload("res://scripts/resource_site_panel.gd").new()
		add_child(_resource_site)
		_resource_site.setup(world)
	if dep == null:
		_resource_site.hide()
	else:
		_show_side("")
		_resource_site.open(dep)

var _field_work: PanelContainer

## The card of one of your trenches, obstacles or minefields; null closes it.
func open_field_work(work) -> void:
	if _field_work == null:
		if work == null: return
		_field_work = preload("res://scripts/field_work_card.gd").new()
		add_child(_field_work)
		_field_work.setup(world)
	_field_work.open(work)

func open_diplomatic_contact(nation: int) -> String:
	if _diplomatic_contact_screen == null:
		_diplomatic_contact_screen = preload("res://scripts/diplomatic_screen.gd").new()
		add_child(_diplomatic_contact_screen)
		_diplomatic_contact_screen.setup(world)
	_diplomatic_contact_screen.open(nation)
	return ""

func show_building(building) -> void:
	if building != null:
		prod_open = false
	if building != null and building.owner != 0 and building.built and not building.dead and building.key in ["hq", "cityHall", "cityCenter"]:
		if zoom_ui == null or not zoom_ui.studies(building):   # (the theatre level shows the town itself)
			open_diplomatic_contact(int(building.owner))
			return
	_selected = building
	_update_panel()

func _selected_units() -> Array:
	return world.units.filter(func(u): return u.selected and not u.dead and u.owner == 0)

func _update_panel() -> void:
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_update_health_color()
		_update_enabled()
		return
	_update_selection()
	_update_health_color()
	var mode := _panel_mode()
	if mode != "" and mode != "build" and zoom_ui != null and zoom_ui.studies(_selected) and not zoom_ui.theatre.training: mode = ""   # its town card stands there
	_prod.visible = mode != ""
	get_node("Reopen").visible = false   # the dock Build button opens the list
	if mode == "":
		return
	var key: String = ("menu:" + build_tab) if mode == "build" else "%s:%s:%d:%d" % [_selected.key, _selected.built, _selected.queue.size(), _selected.root.get_instance_id()]
	if _selected != null and world.missiles != null and (world.missiles.has_local_storage(_selected) or _selected.key == "specialLab"):
		key += ":%s:%d" % [str(world.missiles.stock), world.missiles.logistics_revision]
		for category in ["conventional", "nuclear", "special"]:
			key += ":%d:%d" % [world.missiles.capacity(category), world.missiles.queued(category)]
	if world.research:
		key += ":%d:%s" % [world.research.era, str(world.research.completed_count())]
	_tabs.visible = mode == "build"
	_build_search.visible = mode == "build"
	if key == _shown_key:
		_update_enabled()
		return
	_shown_key = key
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	if mode == "build":
		_prod_title.text = UI.caps("Build")
		_prod_hint.text = "Pick a building, then a green hex. Shift places several; right click cancels."
		_tabs.visible = true
		_building_bars()
	elif mode == "site":
		var site: Dictionary = _selected
		_prod_title.text = UI.caps(site.def.name)
		_prod_hint.text = "Under construction. Workers build it; you can also select workers and right-click the site."
		_bar("worker", "Resume construction", "Send the nearest free workers to finish this building.", {}, 0.0, "", func(): world.resume_construction(site))
	else:
		_prod_title.text = UI.caps(_selected.def.name)
		_prod_hint.text = "Choose what this building produces. Up to five orders queue here."
		if _selected.key in ["missileSilo", "strategicComplex", "specialLab"]:
			_prod_hint.text = "Produce adds a weapon to the queue. Stockpile / target uses weapons already in storage."
		_action_bars(_selected)
	_update_enabled()

func _has_actions(b: Dictionary) -> bool:
	return (world.missiles != null and world.missiles.has_local_storage(b)) or not b.def.get("trains", []).is_empty() or b.key in ["missileSilo", "strategicComplex", "specialLab", "market", "port", "intelAgency"] or b.key in world.research.LABS

func _building_bars() -> void:
	# Compact rows under group headings: picture, name, one line of what it
	# does, cost and build time (the whole description is the tooltip).
	var query := _build_search.text.strip_edges().to_lower()
	var listed := {}
	for group in BUILD_GROUPS.get(build_tab, []):
		var rows := []
		for b in group[1]:
			var def: Dictionary = world.building_defs.get(b, {})
			if def.is_empty() or not b in BUILD_MENU[build_tab] or not preload("res://scripts/national_variants.gd").builds(world, 0, b):
				continue
			if query != "" and not (str(def.name) + " " + str(def.desc)).to_lower().contains(query):
				continue
			rows.append(b)
		if rows.is_empty():
			continue
		_section(group[0])
		for b in rows:
			listed[b] = true
			_build_row(b)
	# Anything in the tab that no group names still appears.
	var rest: Array = BUILD_MENU[build_tab].filter(func(b): return not listed.has(b) and world.building_defs.has(b) and preload("res://scripts/national_variants.gd").builds(world, 0, b) and (query == "" or (str(world.building_defs[b].name) + " " + str(world.building_defs[b].desc)).to_lower().contains(query)))
	if not rest.is_empty():
		_section("Other")
		for b in rest:
			_build_row(b)
	if listed.is_empty() and rest.is_empty() and query != "":
		var empty := _text("No buildings match \"%s\" in %s. Try another tab or clear the search." % [_build_search.text.strip_edges(), build_tab], 15, UI.TEXT)
		empty.name = "BuildEmpty"
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty.custom_minimum_size.x = 280
		_list.add_child(empty)
		var clear := Button.new()
		clear.text = "Clear search"
		clear.focus_mode = Control.FOCUS_NONE
		clear.pressed.connect(func():
			_build_search.text = ""
			_shown_key = ""
			_update_panel())
		_list.add_child(clear)
	if build_tab == "Economy" and query == "":
		_section("Transport")
		for kind in ["road", "rail"]:
			var price: Dictionary = world.logistics.transport[kind]
			var cost := {"money": price.money, "iron": price.iron} if float(price.iron) > 0 else {"money": price.money}
			_bar("villageCenter", "Road" if kind == "road" else "Railway", "Per hex. Click a start hex, then a destination: links towns to the capital so they are supplied." + ("" if kind == "road" else " Railways add 25% production."),
				cost, 0.0, "", func(): world.begin_transport(kind))
		_bar("powerPlant", "Power line", "Per hex. Click a town with power, then the town that needs it. A town that no line joins to a power station is dark. Water costs three times as much.",
			world.power_grid.PRICE, 0.0, "", func(): world.begin_transport("power"))

## Why you cannot build `b` ("": you can, money apart).
func build_blocked(b: String) -> String:
	var def: Dictionary = world.building_defs[b]
	var why := ""
	if def.get("unique", false) and world.buildings.any(func(x): return x.owner == 0 and x.key == b and not x.dead):
		why = "Built (one per nation)"
	elif preload("res://scripts/progression.gd").building_blocked(world, 0, b) != "":
		why = preload("res://scripts/progression.gd").building_blocked(world, 0, b)
	elif def.get("reqDiscovery") != null and world.research != null and not world.research.done(str(def.reqDiscovery)):
		why = "Needs %s" % world.research.def_of(str(def.reqDiscovery)).get("name", def.reqDiscovery)
	return why

func _build_row(b: String) -> void:
	var def: Dictionary = world.building_defs[b]
	var why := build_blocked(b)
	var desc := str(def.desc)
	var first := desc.split(". ")[0].strip_edges()
	var row_desc := first if first.ends_with(".") else first + "."
	_bar(b, def.name, row_desc, def.cost, float(def.get("buildTime", 0)), why, func(): world.begin_placement(b))
	var row: Control = _list.get_child(_list.get_child_count() - 1)
	row.tooltip_text = "%s\n%s" % [def.name, desc if why == "" else "%s\n%s" % [why, desc]]

func _action_bars(b: Dictionary) -> void:
	if world.AirOperations.is_base(b):
		_bar(b.key, "Recall all assigned aircraft", "Order every aircraft assigned to this base to return and land in its slot.", {}, 0.0, "", func():
			var recalled := 0
			for aircraft in world.AirOperations.occupants(world, b):
				if aircraft != null and world.AirOperations.order_land(world, aircraft, b):
					recalled += 1
			notice("%d assigned aircraft returning to base." % recalled if recalled > 0 else "No aircraft are assigned to this base."))
	if world.missiles.has_local_storage(b) or b.key in ["missileSilo", "strategicComplex", "specialLab"]:
		_bar(b.key, "Your missiles", "Every weapon you have, how far it reaches, and a button that lets you choose its target.", {}, 0.0, "", func(): toggle_panel("ordnance", true), "Open Arsenal")
	if world.missiles.has_local_storage(b) and not b.key in ["missileSilo", "strategicComplex", "specialLab"]:
		_payload_storage(b)
	if b.key in ["missileSilo", "strategicComplex", "specialLab"]:
		var ms: Node = world.missiles
		var cat: String = {"missileSilo": "conventional", "strategicComplex": "nuclear", "specialLab": "special"}[b.key]
		var choices := HBoxContainer.new()
		_list.add_child(choices)
		for view in ["production", "stockpile"]:
			var tab := Button.new()
			tab.text = "Produce weapons" if view == "production" else "Stockpile / target"
			tab.toggle_mode = true
			tab.button_pressed = _missile_view == view
			tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			tab.pressed.connect(func():
				_missile_view = view
				_shown_key = ""
				_update_panel())
			choices.add_child(tab)
		if _missile_view == "stockpile":
			_section("Stockpile · select a target")
			var count := 0
			for m in ms.types():
				if b.key != "missileSilo" and ms.category(m) != cat:
					continue
				if ms.local_weapon(m) or ms.local_count(b, m) > 0:
					var local_here: int = ms.local_count(b, m)
					if local_here <= 0:
						continue
					count += 1
					var why_local: String = ms.locked(m)
					var can_fire_here: bool = ms.ready_platforms(m).any(func(p): return is_same(p, b))
					if can_fire_here:
						_bar("missile:" + m, "%s · ×%d here" % [preload("res://scripts/weapon_copy.gd").display_name(world, m), local_here], preload("res://scripts/weapon_copy.gd").summary(world, m), {}, 0.0, why_local, func(): world.begin_missile(m, b), "Choose target · fires 1 stored weapon")
						_list.get_child(_list.get_child_count() - 1).tooltip_text = preload("res://scripts/weapon_copy.gd").tooltip(world, m, false)
					_bar("missile:" + m, "Transfer %s · %d stored" % [preload("res://scripts/weapon_copy.gd").display_name(world, m), local_here], "Highlight valid green launch platforms & storage sites on the 3D map.", {}, 0.0, "", func(): world.begin_payload_transfer(b, m), "Transfer")
					_list.get_child(_list.get_child_count() - 1).tooltip_text = preload("res://scripts/weapon_copy.gd").tooltip(world, m, false)
					if ms.local_weapon(m): continue
				if int(ms.stock.get(m, 0)) <= 0:
					continue
				count += 1
				var why: String = ms.locked(m)
				if why == "" and ms.platforms_for(m).is_empty(): why = "Fired from " + ms.launchers_text(m)
				_bar("missile:" + m, "%s · %d in the reserve" % [preload("res://scripts/weapon_copy.gd").display_name(world, m), ms.stock[m]], preload("res://scripts/weapon_copy.gd").summary(world, m), {}, 0.0, why, func(): world.begin_missile(m), "Choose target · uses 1 stored weapon on launch")
				_list.get_child(_list.get_child_count() - 1).tooltip_text = preload("res://scripts/weapon_copy.gd").tooltip(world, m, false) + ("\nUnavailable: " + why if why != "" else "")
			if count == 0 and b.key in ["specialLab", "strategicComplex"]:
				var empty := _text("No weapons in storage. Open Produce weapons to add an item to the production queue.", 14, UI.MUTED)
				empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				_list.add_child(empty)
			return
		var title: String = {"conventional": "Conventional weapons", "nuclear": "Nuclear weapons", "special": "Special weapons"}[cat]
		if cat in ["nuclear", "special"]:
			_section("%s\nLocal slots free: %d / %d" % [title, ms.free_storage(b), ms.storage_slots(b)])
		else:
			_section("%s\nShared storage: %d / %d · Queued: %d" % [title, ms.stored(cat, true), ms.capacity(cat), ms.queued(cat, true)])
			if cat == "conventional":
				_section("Local tactical slots free: %d / %d" % [ms.free_storage(b), ms.storage_slots(b)])
		for m in ms.listed_at(b.key):
			var mdef: Dictionary = ms.def_of(m)
			var why: String = ms.locked(m)
			if why == "" and b.queue.size() >= 5: why = "Production queue full (5 / 5)"
			if why == "" and ms.local_weapon(m) and ms.free_storage(b) <= 0:
				why = "Local storage full or reserved"
			if why == "" and not ms.local_weapon(m) and ms.stored(cat, true) + ms.queued(cat, true) >= ms.capacity(cat):
				why = "Storage full · build Ammo Depots" if cat == "conventional" else "Storage full · build another production facility"
			_bar("missile:" + m, preload("res://scripts/weapon_copy.gd").display_name(world, m), preload("res://scripts/weapon_copy.gd").summary(world, m), ms.production_cost(m), ms.build_time(m), why, func(): _say(ms.produce(_selected, m)), "Produce 1 weapon → storage")
			_list.get_child(_list.get_child_count() - 1).tooltip_text = preload("res://scripts/weapon_copy.gd").tooltip(world, m, true) + ("\nUnavailable: " + why if why != "" else "")
		return
	if b.key in world.research.LABS:
		_bar("university", "Open the research tree", "Research points from this building flow into the discovery at the head of the queue.", {}, 0.0, "", toggle_research)
		return
	if b.key in ["market", "port", "intelAgency"]:
		var which: String = "intel" if b.key == "intelAgency" else "market"
		_bar(b.key, "Open %s" % ("the intelligence service" if which == "intel" else "the world market"), "", {}, 0.0, "", func(): toggle_panel(which, true))
		return
	_section("Train · Right-click the map to set a rally point")
	for u in b.def.trains:
		var def: Dictionary = world.unit_defs.get(u, {})
		if def.is_empty() or not world.unit_allowed(0, u):
			continue  # another nation's own weapon
		var cost: Dictionary = world.research.unit_cost(u, def.cost) if world.research else def.cost
		var locked: String = world.research.unit_locked(u) if world.research else ""
		var men: int = Prices.men(Prices.id_of(world, 0), u)
		_bar(u, def.name + (" · %d men" % men if men > 1 else ""), def.desc, cost, float(def.get("trainTime", 10)) / preload("res://scripts/additional_factions.gd").train_mult(world, 0, u), locked, func(): world.queue_unit(_selected, u))

func _update_enabled() -> void:
	for b in _list.find_children("*", "Button", true, false):
		if not b.has_meta("cost"):
			continue
		var cost: Dictionary = b.get_meta("cost")
		b.disabled = not economy.can_afford(cost) or b.get_meta("locked", false)
		for amount in b.find_children("*", "Label", true, false):
			if amount.has_meta("res"):
				var short: bool = economy.res.get(amount.get_meta("res"), 0.0) < float(amount.get_meta("need"))
				amount.add_theme_color_override("font_color", UI.BAD if short else UI.CREAM)

## The selection panel: a building, a group of units, or road planning.
func _update_selection() -> void:
	if _resource_site != null and (_selected != null or not _selected_units().is_empty()): _resource_site.hide()
	var units := _selected_units()
	_update_roster(units if _selected == null else [])
	var own_units: Array = units.filter(func(u):return u.owner==0 and not u.dead) if _selected==null else []
	var assets: Array = [_selected] if _selected!=null else own_units
	_commands["Attack-move"].disabled = own_units.is_empty() or not own_units.any(func(u):return u.dmg>0)
	_commands["Bombard"].disabled = not own_units.any(func(u):return world.can_bombard(u))
	var fc = world.get("field_command")
	_commands["Smoke"].disabled = fc == null or not own_units.any(func(u): return fc.can_smoke(u))
	_commands["Fall back"].disabled = fc == null or not own_units.any(func(u): return u.dmg > 0 and not u.get("fly", false) and not u.get("naval", false))
	_commands["Repair"].disabled = not assets.any(func(e):return e.owner==0 and not e.dead and e.hp<e.max_hp and (e.get("is_building",false) and e.get("built",false) or e.get("vehicle",false)))
	var can_dig: bool = _selected == null and own_units.any(func(u): return not u.vehicle and not u.get("fly", false) and not u.get("naval", false) and u.key != "worker")
	var can_obstacle: bool = _selected == null and own_units.any(func(u): return not u.get("fly", false) and not u.get("naval", false) and (not u.vehicle or u.key in ["worker", "mineLayer"]))
	var can_mine: bool = can_obstacle
	var has_garrisoned: bool = _selected == null and own_units.any(func(u): return u.get("garrisoned_in") != null)
	var can_enter_trench: bool = _selected == null and not has_garrisoned and can_dig and world.fortifications != null and not world.fortifications.nearest_open_shelter_for(own_units, 28.0).is_empty()
	var can_clear: bool = _selected == null and world.field_works != null and own_units.any(func(u): return world.field_works.able(u)) and not world.field_works.all(0).is_empty()
	_commands["Dig Trench"].disabled = not can_dig
	_commands["Field Dugout"].disabled = not can_dig
	_commands["Hedgehog"].disabled = not can_obstacle
	_commands["AT Ditch"].disabled = not can_obstacle
	_commands["Lay Mines"].disabled = not can_mine
	_commands["Lay Mines"].text = "Mines: troops" if world.order_mode == "apMine" else "Mines"
	_commands["Defence Line"].disabled = not can_obstacle
	_commands["Exit Trench"].disabled = not (has_garrisoned or can_enter_trench)
	_commands["Exit Trench"].text = "Exit Trench" if has_garrisoned else "Enter Trench"
	# Buying land happens at a settlement's town hall: the capital, a city or a village centre.
	var hall: bool = _selected != null and _selected.owner == 0 and _selected.built and world.territory.RINGS_MAX.has(_selected.key)
	_commands["Buy land"].visible = hall
	if hall:
		var left: int = world.territory.purchases_left(_selected)
		_commands["Buy land"].text = "Buy land %d/%d" % [left, world.territory.PURCHASES]
		_commands["Buy land"].disabled = left <= 0
	_commands["Attack-move"].set_pressed_no_signal(world.order_mode=="attack")
	_commands["Bombard"].set_pressed_no_signal(world.order_mode=="bombard")
	_commands["Lay Mines"].set_pressed_no_signal(world.order_mode in ["mine", "apMine"])
	_commands["Defence Line"].set_pressed_no_signal(str(world.order_mode).begins_with("line:"))
	for button in _commands.values():
		button.visible = transport_text==""
	_commands["Buy land"].visible = hall and transport_text==""
	var unlit: bool = hall and transport_text == "" and world.power_grid.state(_selected) in ["dark", "site"] and not world.power_grid.offer(_selected).route.is_empty()
	_commands["Power line"].visible = unlit
	if unlit: _commands["Power line"].text = "Power $%d" % int(world.power_grid.offer(_selected).cost.money)
	# Orders for an army only appear with an army selected: a selected barracks
	# used to offer Attack-move and Bombard, greyed out but there.
	_commands["Attack-move"].visible = _commands["Attack-move"].visible and not _commands["Attack-move"].disabled
	_commands["Bombard"].visible = _commands["Bombard"].visible and not _commands["Bombard"].disabled
	for extra in ["Smoke", "Fall back"]:
		_commands[extra].visible = _commands[extra].visible and not _commands[extra].disabled
	_commands["Repair"].visible = _commands["Repair"].visible and not _commands["Repair"].disabled
	_commands["Dig Trench"].visible = _commands["Dig Trench"].visible and not _commands["Dig Trench"].disabled
	_commands["Field Dugout"].visible = _commands["Field Dugout"].visible and not _commands["Field Dugout"].disabled
	_commands["Hedgehog"].visible = _commands["Hedgehog"].visible and not _commands["Hedgehog"].disabled
	_commands["AT Ditch"].visible = _commands["AT Ditch"].visible and not _commands["AT Ditch"].disabled
	_commands["Lay Mines"].visible = _commands["Lay Mines"].visible and not _commands["Lay Mines"].disabled
	_commands["Defence Line"].visible = _commands["Defence Line"].visible and not _commands["Defence Line"].disabled
	_commands["Exit Trench"].visible = _commands["Exit Trench"].visible and not _commands["Exit Trench"].disabled
	var building_demolishable: bool = _selected != null and _selected.owner == 0 and not _selected.dead and _selected.key != "hq" and _selected.def.get("settlement") == null
	_commands["Demolish"].visible = building_demolishable and transport_text == ""
	_commands["Demolish"].disabled = not building_demolishable
	_commands["Take down"].visible = can_clear and transport_text == ""
	_commands["Enter building"].visible = transport_text == "" and can_dig
	_commands["Enter building"].set_pressed_no_signal(world.order_mode == "enter")
	_commands["Take town"].visible = transport_text == "" and world.towns != null and world.towns.orders.offered(own_units.filter(func(u): return world.towns._fights(u)))
	_commands["Take town"].set_pressed_no_signal(world.order_mode == "take")
	_commands["Take down"].set_pressed_no_signal(world.order_mode == "clear")
	if zoom_ui != null and zoom_ui.made():
		zoom_ui.battle.lend("Repair", _selected != null)
		zoom_ui.battle.lend("Demolish", true)   # buildings only: the troops have Take down in their Fortify tray
	_sel_stats.visible = false
	_sel_compact = false
	_sel_medal.custom_minimum_size = Vector2(96, 96)
	_sel_fuel.visible = false
	_launch_row.visible = false
	_refit_row.visible = false
	_cargo_row.visible = false
	_garrison_row.visible = false
	_wing_row.visible = false
	_division_row.visible = false
	if transport_text != "":
		_sel.visible = true
		_sel_title.text = UI.caps(world.LINK_NAMES[world.transport_kind])
		_sel_sub.text = "Supply network" if world.transport_kind != "power" else "Electricity"
		_sel_hp.visible = false
		_sel_info.text = transport_text
		_show_pic("villageCenter")
		_fill_queue([])
		_fit_selection("transport:" + world.transport_kind)
		return
	if _selected != null:
		var b: Dictionary = _selected
		_sel.visible = true
		_show_pic(b.key)
		_medal_owner(b.owner)
		_sel_title.text = UI.caps(b.def.name if not world.GreatWorks.is_work(b.key) else world.works.name_for(b.owner, b.key))
		_sel_sub.text = "Under construction · " + world.Construction.stage_name(float(b.progress)) if not b.built else String(b.def.get("cat", "")).capitalize()
		if b.built and world.territory.RINGS_MAX.has(b.key):
			_sel_sub.text = {"hq": "Capital", "cityCenter": "City", "villageCenter": "Village"}[b.key]
		_sel_hp.visible = true
		if not b.built:
			_sel_hp.max_value = 1.0
			_sel_hp.value = b.progress
		else:
			_sel_hp.max_value = b.max_hp
			_sel_hp.value = b.hp
		var lines := []
		if not b.built:
			if world.GreatWorks.is_work(b.key):
				var r: Dictionary = world.works.book(b.owner, b.key)
				lines.append("%d%% built. %s. %s" % [int(b.progress * 100), world.works.STAGES[mini(int(r.get("stage", 0)), 3)], "Stopped." if r.get("hold", false) else ("Waiting for the money of this stage." if r.get("waiting", false) else "Contractors are at work.")])
			else:
				lines.append("%d%% built%s" % [int(b.progress * 100), "" if b.builders > 0 else " — waiting for a worker"])
		else:
			lines.append("Health %d/%d. %s" % [int(b.hp), int(b.max_hp), b.def.desc])
			if not b.get("supplied", true):
				if preload("res://scripts/convoys.gd").fed(world.logistics.settlement_of(b)):
					lines.append("OUT OF SUPPLY: production stopped. Link this town to the capital by road or rail.")
				else:
					lines.append("OUT OF SUPPLY: production stopped. The lorries do not get through: clear the road and guard them.")
			elif b.get("rail_supplied", false):
				lines.append("Rail supplied: +25% production.")
			if world.disabled(b):
				lines.append("EMP: systems down.")
			var homes: int = world.houses.of(b).size() if world.get("houses") != null else 0
			if homes > 1 and world.houses.broken(b):
				lines.append("%d of its %d houses stand. Repairs raise the others again." % [homes - b.fallen.size(), homes])
			if world.towns != null and world.towns.holder_of(b) >= 0:
				lines.append("Held by %s: it works for nobody. Troops alone beside it for %d seconds win it back." % ["your troops" if world.towns.holder_of(b) == 0 else world.diplomacy.name_of(world.towns.holder_of(b)), int(world.towns.TownBlocks.TAKE)])
			var fire_info: String = preload("res://scripts/building_fires.gd").hud_status(world, b)
			if fire_info != "":
				lines.append(fire_info)
			if world.get("homefront") != null:
				var hf_info: String = world.homefront.hud_status(b)
				if hf_info != "":
					lines.append(hf_info)
			if b.owner == 0 and world.territory.RINGS_MAX.has(b.key):
				_city_card(b)  # the town's accounts as tiles
				lines = lines.slice(1)
				if b.has("local_improvement"): lines.append("Local investment: %s" % b.local_improvement)
		_sel_info.text = "\n".join(PackedStringArray(lines))
		_sel_info.visible = _sel_info.text != ""
		if not (b.owner == 0 and b.built and world.territory.RINGS_MAX.has(b.key)):
			_city_tiles.visible = false
		if b.get("repairing",false):
			_sel_info.text += "\nRepairing · pauses for 6 s after a hit."
		_fill_garrison(b)
		_fill_strike(b)
		_fill_queue(b.queue, b.queue_prog)
		_fit_selection("b:%s:%s:%s:%s" % [str(b.key), str(b.built), str(_city_tiles.visible), str(_garrison_row.visible)])
		return
	if not units.is_empty():
		_city_tiles.visible = false
		_sel_info.visible = true
		_sel.visible = zoom_ui == null or not zoom_ui.hides_card(units)
		var counts := {}
		var hp := 0.0
		var max_hp := 0.0
		for u in units:
			counts[u.key] = counts.get(u.key, 0) + 1
			hp += u.hp
			max_hp += u.max_hp
		var main: String = counts.keys()[0]
		for k in counts:
			if counts[k] > counts[main]:
				main = k
		_show_pic(main)
		_medal_owner(units[0].owner)
		var lead: Dictionary = units.filter(func(u): return u.key == main)[0]
		# Attack after research and the nation's own system; accuracy from its fire control.
		# A carrier's numbers are its aircraft's: what a jet of the wing hits for, and how far the wing flies (its own guns only defend it).
		var shown_attack: float = float(world.unit_defs.get("carrierJet", {}).get("dmg", lead.dmg)) if lead.key == "carrier" else float(lead.dmg)
		var shown_range: float = preload("res://scripts/war_tools.gd").strike_reach(world, lead) if lead.key == "carrier" else float(lead.range)
		_show_stats({"ATTACK": "%d" % int(round(shown_attack * world.research.damage_mult(lead))), "ACCURACY": "%d%%" % mini(100, int(round(100.0 * float(lead.get("accuracy", 1.0))))), "RANGE": "%d m" % int(shown_range),
			"SPEED": "%.1f m/s" % float(lead.speed), "HEALTH": "%d%%" % int(round(100.0 * hp / maxf(max_hp, 1.0)))})
		# A group is a small card: the numbers of one of them say little about the rest, and the ground is needed.
		_sel_compact = units.size() > 1 and own_units.any(func(u): return u.dmg > 0)
		if _sel_compact:
			_sel_stats.visible = false
			_sel_medal.custom_minimum_size = Vector2(72, 72)
		var name: String = world.unit_defs.get(main, {}).get("name", main)
		_sel_title.text = UI.caps(name if units.size() == 1 else "%d units" % units.size())
		var parts := PackedStringArray()
		for k in counts:
			var unit_name: String = world.unit_defs.get(k, {}).get("name", k)
			parts.append(unit_name if int(counts[k]) == 1 else "%d %s" % [counts[k], unit_name if unit_name.ends_with("s") else unit_name + "s"])
		_sel_sub.text = ", ".join(parts)
		if units.size() == 1 and int(lead.owner) == 0 and world.directorate != null and world.directorate.industry.is_fitted(0, str(lead.key)): _sel_sub.text += "  ·  AI inside"
		_sel_hp.visible = true
		_sel_hp.max_value = max_hp
		_sel_hp.value = hp
		var def: Dictionary = world.unit_defs.get(main, {})
		var Brief := preload("res://scripts/brief.gd")
		_sel_info.text = Brief.text(Brief.unit(world, main)) if units.size() == 1 else ""
		_sel_info.tooltip_text = "%s\nRight-click: move or attack. Ctrl + right-click: attack-move. F1: controls." % str(def.get("desc", ""))
		if units.all(func(u): return u.key == "worker"):
			_sel_info.text = "B opens the build list. Right-click a site to construct it; Shift + right-click queues more."
		elif not own_units.any(func(u): return u.dmg > 0):
			_sel_info.text = "%s\nNo weapons." % Brief.text(Brief.unit(world, main))
		_fill_queue([])
		_fill_launch(own_units.filter(func(u): return u.get("fly", false) or u.get("naval", false)))
		_fill_cargo(own_units)
		_fill_refits(own_units)
		if units.size() == 1 and units[0].owner == 0 and world.refits != null and world.refits.line(units[0]) != "": _sel_info.text += "\n" + world.refits.line(units[0])
		_fill_wing(own_units)
		if units.size() == 1 and units[0].get("fly",false):
			var u: Dictionary = units[0]
			if not u.key in world.AirOperations.TUBE_LAUNCHED:
				var fuel: float = clampf(100.0 * float(u.get("sortie_left", 0.0)) / world.AirOperations.fuel_capacity(u), 0.0, 100.0)
				_sel_fuel.visible = true
				_sel_fuel.value = fuel
				(_sel_fuel.get_meta("label") as Label).text = "Fuel %d%%" % int(fuel)
				var home = u.get("carrier") if u.get("carrier") != null else u.get("air_base")
				if home != null and not home.dead:
					_sel_info.text += "\nRecovery: %s - ~%d m action radius" % [world.missiles.asset_name(home), roundi(world.AirOperations.action_radius(u))]
				if u.has("load"):
					_sel_info.text += "\n%s" % world.AirOperations.Frames.card(u.airframe)
					if u.has("offload"):
						_sel_info.text += "\nFuel to give: %d t" % roundi(float(u.offload))
				_sel_fuel.add_theme_stylebox_override("fill", UI.plate(Color("d85a4a") if fuel < 20.0 else Color("e0a94a"), Color("8a2a22") if fuel < 20.0 else Color("9a6b22"), Color(0, 0, 0, 0), 0.0, Color(1, 1, 1, 0.25)))
			if u.owner == 0:
				var range_line := "Map point: hover battlefield"
				if get_viewport().gui_get_hovered_control() == null:
					var point = world.ground_point(get_viewport().get_mouse_position())
					if point != null:
						if world.order_mode == "patrol":
							range_line = "Patrol time: ~%ds" % floori(world.AirOperations.patrol_seconds(world, u, point))
						else:
							var why: String = world.AirOperations.mission_blocked(world, u, point)
							range_line = "Map point: " + ("within flight range" if why == "" else why)
				_sel_info.text += "\n" + range_line
			var state: String = "refuelling and rearming %.0fs" % float(u.service_left) if u.air_state == "rearming" else str({"field": "landed in the field", "settling": "landing in the field", "refuel": "taking fuel" if u.get("on_pipe", false) else "going to the tanker", "rollout": "landing", "taxi_in": "taxiing", "taxi_out": "taxiing"}.get(u.air_state, u.air_state))
			if u.key == "scoutHelicopter":
				_sel_info.text = "Unarmed scout - %s" % state
			elif u.key == "tanker":
				_sel_info.text += "\nUnarmed tanker - %s" % state
			elif u.has("load"):
				var left: Dictionary = world.AirOperations.stores(u)
				var racks := []
				for row in [["air", "air-to-air"], ["ground", "ground"], ["gun", "gun"]]:
					if int(u.load[row[0]]) > 0:
						racks.append("%s %d/%d" % [row[1], int(left[row[0]]), int(u.load[row[0]])])
				if u.has("flares") and world.AirOperations.flares_of(u) > 0:
					racks.append("flares %d" % int(u.flares))
				_sel_info.text += ("\n" if _sel_info.text != "" else "") + "Passes: %s - %s" % [", ".join(racks) if not racks.is_empty() else "none", state]
			elif world.AirOperations.CAPACITY.has(u.key):
				_sel_info.text += ("\n" if _sel_info.text != "" else "") + "Ammo %d/%d - %s" % [u.ammo, world.AirOperations.CAPACITY[u.key], state]
		elif units.any(func(u): return world.can_bombard(u)):
			_sel_info.text += ("" if _sel_info.text == "" else "\n") + "Alt + right-click: bombard"
		for sys in [world.get("stations"), world.get("conditions")]:   # a standing patrol; what night and weather do to them
			var said: String = sys.line(units) if sys != null else ""
			if said != "": _sel_info.text += ("" if _sel_info.text == "" else "\n") + said
		if units.any(func(u): return u.get("repairing", false)):
			_sel_info.text += "\nRepair ordered"
		# Why a unit stands idle: no fuel or no ammunition money (war_costs.gd).
		var halted: Array = units.filter(func(u): return u.owner == 0 and str(u.get("operating_shortage", "")) != "")
		if not halted.is_empty():
			_sel_info.text += "\nHALTED (%d): %s. Buy it on the World market or restore your income." % [halted.size(), preload("res://scripts/unit_overlay.gd").shortage_text(str(halted[0].operating_shortage)).to_lower()]
		# The men of the squads chosen, and their replacements (squads.gd).
		var squads: Array = units.filter(func(u): return u.has("squad") and not u.dead)
		if not squads.is_empty() and world.squads != null:
			_sel_info.text += "\n" + world.squads.describe(squads)
		# Rank and general (veterancy.gd, generals.gd).
		if units.size() == 1:
			var V := preload("res://scripts/veterancy.gd")
			var one: Dictionary = units[0]
			var next: float = V.to_next(one)
			_sel_info.text += "
%s%s" % [V.rank_name(one), (" - %d xp to %s" % [ceili(next), V.RANKS[V.rank(one) + 1]]) if next >= 0.0 else " - top rank"]
			if world.generals != null:
				_sel_info.text += _division_text(world.generals.formation_of(one) if int(one.owner) == 0 else {}, [one])
		else:
			var V := preload("res://scripts/veterancy.gd")
			var ranked: int = units.filter(func(u): return V.rank(u) > 0).size()
			if ranked > 0:
				_sel_info.text += "
%d of them veterans or better." % ranked
			if world.generals != null and own_units.size() == units.size(): _sel_info.text += _division_text(world.generals.choice(units).whole, units)
		for fighter in units.filter(func(u): return u.key == "sixthGen"):
			var wing: int = world.Future.mates(world, fighter).size()
			_sel_info.text += "\nIts wingmen: %d of %d loyal wingmen in formation; they strike its target and meet whatever attacks them." % [wing, world.Future.WINGMEN]
			break
		_sel_info.text = _sel_info.text.strip_edges()   # (an empty line made the card taller)
		_fill_division(own_units)
		_fit_selection("u:%s:%s:%d:%s:%s:%s:%s:%s" % [_division_button.text if _division_row.visible else "", main, units.size(), str(_roster_scroll.visible), str(_launch_row.visible), str(_cargo_row.visible), str(_wing_row.visible), str(_sel_fuel.visible)])
		return
	_sel.visible = false
	_sel_fit_sig = ""

func _fit_selection(sig: String) -> void:
	if sig == _sel_fit_sig or _sel == null:
		return
	_sel_fit_sig = sig
	_sel_scroll.scroll_vertical = 0
	_sel_scroll.scroll_horizontal = 0
	_layout_selection()

func _layout_selection() -> void:
	if not is_instance_valid(_sel) or not _sel.visible: return
	var view := get_viewport().get_visible_rect().size
	var edge: float = _windows.EDGE
	var width := minf(424.0 if _sel_compact else 500.0, view.x - UI.LEFT - edge)
	var height_limit := minf(view.y * 0.48, view.y - _windows.TOP - edge)
	var chrome := _sel.get_combined_minimum_size()
	var height := minf(height_limit, chrome.y + _sel_body.get_combined_minimum_size().y)
	_sel.size = Vector2(width, height)
	if _windows.dragging != _sel and not _windows.positions.has("selection"):
		_sel.position = Vector2(UI.LEFT, view.y - _sel.size.y - edge)
	_windows.reflow(_sel)

## Electricity of a town (power_grid.gd) for its card: on, short, on the builders' generators or dark.
func _power_tile(b: Dictionary) -> Array:
	var net = world.power_grid.of(b)
	var made := "%d of %d MW" % [int(net.supply), int(net.demand)] if net != null else ""
	match world.power_grid.state(b):
		"short": return ["electricity", "%d%%" % roundi(net.share * 100.0), "Power", made, UI.GOLD, float(net.share)]
		"site": return ["electricity", "Generators", "Power", "for %d s" % maxi(0, int(world.power_grid.GRACE - world.game_time + float(b.power_since))), UI.GOLD, -1.0]
		"dark": return ["electricity", "None", "Power", "build a power line", Color("e8836f"), -1.0]
	return ["electricity", "On", "Power", made, Color("8fd18a"), -1.0]

## A town hall's accounts as tiles, as a 4X city screen shows them: residents
## with a housing bar, happiness with a mood word, the food balance, taxes,
## land rings with the residents the next ring needs, and supply.
func _city_card(b: Dictionary) -> void:
	var c: Dictionary = world.economy.city_report(b)
	var rings: int = world.territory.rings_of(b)
	var ring_max: int = int(world.territory.RINGS_MAX[b.key])
	var food: float = c.food_in - c.food_out
	var mood: String = "Joyful" if c.happiness >= 80 else ("Content" if c.happiness >= 60 else ("Restless" if c.happiness >= 45 else "Unhappy"))
	var mood_colour: Color = Color("8fd18a") if c.happiness >= 60 else (UI.GOLD if c.happiness >= 45 else Color("e8836f"))
	var need := int(ceilf(rings * world.territory.PEOPLE_PER_RING - c.residents))
	var tiles := [
		["citizens", "%d" % int(c.residents), "Residents", "of %d homes" % int(c.capacity), UI.CREAM, c.residents / maxf(c.capacity, 1.0)],
		["happiness", "%d%%" % int(c.happiness), mood, "amenities %+d" % int(c.amenities), mood_colour, c.happiness / 100.0],
		["food", "%+.1f" % food, "Food / s", "grows %.1f, eats %.1f" % [c.food_in, c.food_out], Color("8fd18a") if food >= 0.0 else Color("e8836f"), -1.0],
		["money", "+%.2f" % c.tax, "Taxes / s", "cut off: none" if not c.supplied else "from %d people" % int(c.residents), UI.GOLD if c.supplied else Color("e8836f"), -1.0],
		["land", "%d / %d" % [rings, ring_max], "Land rings", ("full" if rings >= ring_max else "%d more people" % maxi(need, 0)), UI.CREAM, float(rings) / ring_max],
		["supply", "Linked" if c.supplied else "Cut off", "Supply", ("%d of 3 loads" % preload("res://scripts/convoys.gd").store(b)) if world.get("convoys") != null and b.key != "hq" and world.convoys.at_war(0) else "rail +25%" if b.get("rail_supplied", false) else ("road" if c.supplied else "build a road"), Color("8fd18a") if c.supplied else Color("e8836f"), -1.0],
	]
	var power := _power_tile(b)
	tiles.insert(tiles.size() if power[1] == "On" else 0, power)   # a town without light says so first
	var sig := str(tiles)
	_city_tiles.visible = true
	if sig == _city_sig:
		return
	_city_sig = sig
	for child in _city_tiles.get_children():
		_city_tiles.remove_child(child)
		child.queue_free()
	for t in tiles:
		var tile := PanelContainer.new()
		tile.add_theme_stylebox_override("panel", UI.box(Color("1f2322"), Color(t[4], 0.45), 1, 5, 6.0))
		tile.custom_minimum_size = Vector2(128, 0)
		tile.tooltip_text = "%s: %s (%s)" % [t[2], t[1], t[3]]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		tile.add_child(row)
		row.add_child(_icon(t[0], 26))
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", -1)
		row.add_child(col)
		var value := _text(t[1], 17, t[4], true)
		value.add_theme_font_size_override("font_size", 17)
		col.add_child(value)
		col.add_child(_text(t[2], 11, UI.CREAM))
		col.add_child(_text(t[3], 12, UI.MUTED))
		if float(t[5]) >= 0.0:
			var bar := ProgressBar.new()
			bar.custom_minimum_size = Vector2(80, 4)
			bar.show_percentage = false
			bar.max_value = 1.0
			bar.value = clampf(float(t[5]), 0.0, 1.0)
			bar.add_theme_stylebox_override("fill", UI.plate(Color(t[4]).lightened(0.1), Color(t[4]).darkened(0.3), Color(0, 0, 0, 0), 0.0))
			col.add_child(bar)
		_city_tiles.add_child(tile)

func compact_number(value: float) -> String:
	if value >= 1000000: return "%.1fM" % (value / 1000000.0)
	if value >= 10000: return "%.0fk" % (value / 1000.0)
	if value >= 1000: return "%.1fk" % (value / 1000.0)
	return str(int(value))

func _update_roster(units: Array) -> void:
	_roster_scroll.visible = units.size() > 1
	var signature := ""
	for u in units: signature += str(u.node.get_instance_id()) + ","
	if signature == _roster_signature: return
	_roster_signature = signature
	for child in _unit_roster.get_children():
		_unit_roster.remove_child(child)
		child.queue_free()
	if units.size() < 2: return
	for u in units:
		var card := Button.new()
		card.custom_minimum_size = Vector2(68, 62)
		card.focus_mode = Control.FOCUS_NONE
		card.tooltip_text = "%s · HP %d/%d. Click to select this unit; Shift-click removes it from the group." % [world.unit_defs.get(u.key, {}).get("name", u.key), u.hp, u.max_hp]
		var picture := TextureRect.new()
		picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_set_portrait(picture, u.key)
		card.add_child(picture)
		card.pressed.connect(func():
			if Input.is_physical_key_pressed(KEY_SHIFT):
				u.selected = false
			else:
				for other in world.units: other.selected = is_same(other, u)
			for other in world.units: other.ring.visible = other.selected
			_update_panel())
		_unit_roster.add_child(card)

func _facility_name(entity: Dictionary) -> String:
	var position: Vector3 = entity.node.position
	return "%s (%d, %d)" % [world.missiles.asset_name(entity), roundi(position.x), roundi(position.z)]

func focus_position(pos: Vector3) -> void:
	world.cam_focus = Vector3(pos.x, 0.0, pos.z)
	world.cam_dist_target = minf(world.cam_dist_target, 95.0)

func focus_asset(asset) -> void:
	if asset == null or not (asset is Dictionary) or asset.get("dead", true) or asset.get("node") == null:
		return
	var pos: Vector3 = asset.node.position
	focus_position(pos)
	if asset.get("is_building", false):
		for u in world.units:
			u.selected = false
			if u.get("ring") != null:
				u.ring.visible = false
		world.select_building(asset)
		show_building(asset)
	else:
		world.select_building(null)
		show_building(null)
		for u in world.units:
			u.selected = is_same(u, asset)
			if u.get("ring") != null:
				u.ring.visible = u.selected
		_update_panel()

func _open_payload_picker(asset: Dictionary, key: String, direction: String, job = null) -> void:
	var ms: Node = world.missiles
	if direction == "send" and ms.local_count(asset, key) > 0:
		world.begin_payload_transfer(asset, key)
		return
	var options: Array = []
	if direction == "redirect":
		for other in world.buildings:
			if other.dead or other.owner != 0 or is_same(other, asset):
				continue
			if not other.get("built", true) or not other.get("supplied", true) or world.disabled(other):
				continue
			if not ms.storage_accepts(other, key) or ms.free_storage(other) < job.count:
				continue
			options.append(other)
	elif direction == "load":
		for other in world.buildings:
			if other.dead or other.owner != 0 or is_same(other, asset):
				continue
			if ms.transfer_blocked(other, asset, key) == "":
				options.append(other)
	if options.is_empty():
		var hint := ""
		if direction == "load" and not asset.get("is_building", false):
			hint = " Warships & submarines must stop near a friendly supplied Shipyard; aircraft must park at an Airfield."
		notice("No eligible destination or source.%s" % hint)
		return
	var dialog := ConfirmationDialog.new()
	dialog.title = "Redirect shipment" if direction == "redirect" else "Load payload"
	var column := VBoxContainer.new()
	dialog.add_child(column)
	var choices := ItemList.new()
	choices.custom_minimum_size = Vector2(420, 215)
	column.add_child(choices)
	for other in options:
		choices.add_item(_facility_name(other))
	var quantity := SpinBox.new()
	quantity.min_value = 1
	quantity.max_value = 1
	quantity.visible = direction != "redirect"
	column.add_child(quantity)
	var summary := Label.new()
	column.add_child(summary)
	var refresh := func(index: int):
		var other: Dictionary = options[index]
		var source := other if direction == "load" else asset
		var destination := asset if direction == "load" else other
		if direction == "redirect":
			summary.text = "%d weapons in shipment" % int(job.count)
		else:
			quantity.max_value = mini(ms.local_count(source, key), ms.free_storage(destination))
			quantity.value = 1
			summary.text = "%s · up to %d available · ~%ds for 1" % [ms.def_of(key).name, int(quantity.max_value), ceili(ms.transfer_duration(source, destination, 1))]
	quantity.value_changed.connect(func(amount):
		var selected := choices.get_selected_items()
		if selected.is_empty():
			return
		var other: Dictionary = options[selected[0]]
		var source := other if direction == "load" else asset
		var destination := asset if direction == "load" else other
		summary.text = "%s ×%d · ~%ds" % [ms.def_of(key).name, int(amount), ceili(ms.transfer_duration(source, destination, int(amount)))])
	choices.item_selected.connect(refresh)
	choices.select(0)
	refresh.call(0)
	dialog.confirmed.connect(func():
		var selected := choices.get_selected_items()
		if not selected.is_empty():
			var other: Dictionary = options[selected[0]]
			var result: String
			if direction == "redirect":
				result = ms.redirect_transfer(job, other)
			elif not asset.get("is_building", false):
				result = ms.quick_load_onto(asset, key, int(quantity.value), other)
			else:
				result = ms.start_transfer(other, asset, key, int(quantity.value))
			notice("Payload transfer started." if result == "" else result)
		dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_centered()

func _payload_storage(b: Dictionary) -> void:
	var ms: Node = world.missiles
	_section("Stored Warheads & Payloads · %d/%d slots free" % [ms.free_storage(b), ms.storage_slots(b)])
	for key in ms.types():
		var count: int = ms.local_count(b, key)
		if count > 0:
			var label: String = ms.def_of(key).name
			if ms.ready_platforms(key).any(func(p): return is_same(p, b)):
				_bar("missile:" + key, "Target & Launch: %s (×%d)" % [label, count], "Launch one stored warhead directly from this facility.", {}, 0.0, ms.locked(key), func(): world.begin_missile(key, b), "Choose target · fires 1 stored weapon")
			_bar("missile:" + key, "Place / Move: %s (×%d)" % [label, count], "Highlight valid green launch platforms & storage sites on the 3D map.", {}, 0.0, "", func(): world.begin_payload_transfer(b, key), "Select green target on map")
		var awaiting: int = int(ms.unassigned.get(key, 0))
		if awaiting > 0 and ms.storage_accepts(b, key):
			_bar("missile:" + key, "Assign %s · %d in reserve" % [ms.def_of(key).name, awaiting], "Place one weapon from reserve in this facility.", {}, 0.0, "", func(): _say(ms.assign_legacy(key, b)), "Assign 1")
	for job in ms.transfers:
		if job.owner != 0:
			continue
		var stranded: bool = not job.loading and (job.source == null or job.source.dead or job.source.owner != 0) and (job.destination == null or job.destination.dead or job.destination.owner != 0)
		if not stranded and not (is_same(job.source, b) or is_same(job.destination, b)):
			continue
		var title := "%s x%d · %s · %.0fs" % [ms.def_of(job.key).name, job.count, job.status, maxf(0.0, job.remaining)]
		var id := int(job.id)
		_bar("missile:" + str(job.key), title, "Manage shipment", {}, 0.0, "", func(): _manage_payload_job(b, id))

func _manage_payload_job(asset: Dictionary, id: int) -> void:
	var ms: Node = world.missiles
	var job = ms.transfer_job(id)
	if job == null:
		notice("Shipment already finished.")
		return
	var answers := [["Return / cancel", "", func(): _say(ms.cancel_transfer(job))]]
	if not job.loading:
		answers.append(["Redirect", "", func(): _open_payload_picker(asset, job.key, "redirect", job)])
		answers.append(["Abandon", "bad", func(): ms.abandon_transfer(job)])
	answers.append(["Close", "", func(): pass])
	choose("PAYLOAD SHIPMENT", "%s x%d · %s" % [ms.def_of(job.key).name, job.count, job.status], answers)

func _payload_button(label: String, action: Callable) -> void:
	var button := Button.new()
	button.text = label
	button.tooltip_text = "Choose a place to keep watch over. They take turns there until you order otherwise, and go after the enemy they meet." if label == "Patrol" else label
	button.add_theme_font_size_override("font_size", 15)
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	_launch_row.add_child(button)

## A rival's building: the way to the Missiles window with it as the target.
func _fill_strike(b: Dictionary) -> void:
	var on: bool = int(b.owner) > 0 and not b.dead and openings != null and openings.open("missile")
	_launch_row.visible = on
	if not on: return
	var signature := "strike:%s" % b.node.get_instance_id()
	if signature == _launch_sig: return
	_launch_sig = signature
	for child in _launch_row.get_children():
		_launch_row.remove_child(child)
		child.queue_free()
	_payload_button("Missile strike...", func(): open_strike(b))
	_launch_row.get_child(0).tooltip_text = "Which of your missiles reach it, how many it takes, and the button that fires"

func _fill_launch(chosen: Array) -> void:
	var ms: Node = world.missiles
	if chosen.is_empty():
		_launch_row.visible = false
		return
	var actions := []
	var signature := ""
	if chosen.any(func(u): return u.get("fly", false) and not u.key in world.AirOperations.TUBE_LAUNCHED and u.get("carrier") == null):
		actions.append(["Patrol", func():
			world.cancel_missile()
			world.order_mode = "patrol"
			notice("Click an area to patrol. Right click to cancel.")])
		signature = "patrol;"
		if chosen.any(func(u): return u.has("station")):
			actions.append(["End patrol", func():
				var n: int = world.stations.end(chosen)
				notice("Patrol ended: %d aircraft come home." % n)])
			signature += "end;"
	var fleet: Array = chosen.filter(func(u): return world.merchants.fit(u)) if world.merchants != null else []   # (null before a match has begun)
	if not fleet.is_empty():
		signature += "sea;"
		if not world.diplomacy.enemies_of(0).is_empty():
			signature += "raid;"
			actions.append(["Raid trade", func():
				notice("%d warship%s hunt the enemy's freighters. Any other order calls them off." % [world.merchants.order_raid(fleet), "" if fleet.size() == 1 else "s"])])
		if fleet.any(func(u): return u.has("trade")):
			signature += "free;"
			actions.append(["End raid or escort", func():
				notice("%d warships are free for other orders." % world.merchants.end(fleet))])
		if fleet.any(func(u): return world.WarTools.can_mine_sea(u)):
			signature += "mine;"
			actions.append(["Lay sea mines ($%d)" % int(world.WarTools.SEA_MINE_COST), func():
				world.cancel_missile()
				world.order_mode = "seaMine"
				notice("Click the water where the minefield goes. Right click to cancel.")])
	for key in ms.types():
		var local: bool = ms.local_weapon(key) or chosen.any(func(u): return ms.local_count(u, key) > 0)
		if not local and ms.pooled_available(key) <= 0 and ms.placed(key) <= 0:
			continue
		var loaded: bool = not local or chosen.any(func(u): return u.has("payloads") and ms.local_count(u, key) > 0)
		var ready: Array = ms.ready_platforms(key) if loaded else []
		for u in chosen:
			if ready.any(func(p): return is_same(p, u)) and (not local or ms.local_count(u, key) > 0):
				var count: int = ms.local_count(u, key) if local else ms.pooled_available(key)
				actions.append(["Target %s (%d)" % [ms.def_of(key).name, count], func(): world.begin_missile(key, u)])
				signature += "%s:%s:%d;" % [u.node.get_instance_id(), key, count]
				break
		if not local and ms.placed(key) <= 0 or chosen.size() != 1 or not ms.available_to(0, key):
			continue
		var unit: Dictionary = chosen[0]
		if ms.local_count(unit, key) > 0:
			var k_unload: String = key
			actions.append(["Move / Unload %s" % ms.def_of(k_unload).name, func(): world.begin_payload_transfer(unit, k_unload)])
			signature += "unload:" + k_unload + ":" + str(ms.local_count(unit, k_unload)) + ";"
		elif ms.storage_accepts(unit, key) and ms.free_storage(unit) > 0 and ms.service_hub_for(unit).size() > 0:
			var has_stored: bool = world.buildings.any(func(b):
				return b.owner == 0 and not b.dead and b.built and ms.local_count(b, key) > 0 and ms.transfer_blocked(b, unit, key) == "")
			if has_stored:
				var k_load: String = key
				actions.append(["Load %s" % ms.def_of(k_load).name, func():
					var err: String = ms.quick_load_onto(unit, k_load, 1)
					notice("Loading %s onto %s." % [ms.def_of(k_load).name, _facility_name(unit)] if err == "" else err)])
				signature += "qload:" + k_load + ";"
	if chosen.size() == 1 and chosen[0].key in ms.LAUNCH_UNITS and ms.free_storage(chosen[0]) > 0:
		var u_one: Dictionary = chosen[0]
		if ms.service_hub_for(u_one).is_empty():
			var dock_msg: String = "Park at a supplied Airfield to load or unload warheads." if u_one.get("fly", false) else "Stop near a friendly supplied Shipyard to load or unload warheads."
			var hint_lbl: String = "Needs Airfield" if u_one.get("fly", false) else "Needs Shipyard"
			if not actions.any(func(a): return a[0] == hint_lbl):
				actions.append([hint_lbl, func(): notice(dock_msg)])
				signature += "needhub;"
	_launch_row.visible = not actions.is_empty()
	if not chosen.is_empty():
		signature += "@%s" % chosen[0].node.get_instance_id()
	if signature == _launch_sig:
		return
	_launch_sig = signature
	for child in _launch_row.get_children():
		_launch_row.remove_child(child)
		child.queue_free()
	for action in actions:
		_payload_button(action[0], action[1])

## One button a kit, for those of the chosen that could have it where they stand.
func _fill_refits(own: Array) -> void:
	var offers: Array = world.refits.offers(own) if world.refits != null else []
	var busy: Array = own.filter(func(u): return u.has("refitting"))
	var sig := "%d;" % busy.size()
	for o in offers: sig += "%s:%d:%d;" % [o[0], o[1].size(), o[2]]
	for u in own.slice(0, 40): sig += str(u.node.get_instance_id())
	_refit_row.visible = not offers.is_empty() or not busy.is_empty()
	if sig == _refit_sig: return
	_refit_sig = sig
	for c in _refit_row.get_children():
		_refit_row.remove_child(c)
		c.queue_free()
	if not busy.is_empty():
		var stop: Button = _button(_refit_row, "Stop refit", func(): notice("%d refit%s stopped, the money is returned." % [world.refits.cancel(busy), "" if busy.size() == 1 else "s"]))
		stop.tooltip_text = "The money comes back."
	for o in offers:
		var b: Button = _button(_refit_row, "%s $%d" % [world.refits.KITS[o[0]][0], o[2]], func():
			var n: int = world.refits.order(o[1], o[0])
			notice("%d unit%s refitted with %s. Stay by the base for half a minute." % [n, " is being" if n == 1 else "s are being", str(world.refits.KITS[o[0]][0]).to_lower()] if n > 0 else "Not enough money."))
		b.tooltip_text = "%s. For %d of the chosen, %d seconds beside the base. They keep their experience; each has room for two kits." % [world.refits.KITS[o[0]][3], o[1].size(), int(world.refits.TIME)]

## Troop transports (airlift.gd): what is aboard and the buttons to put it ashore, pick up troops, or return to base,
## or, for troops standing near one, a button that boards the nearest.
func _fill_cargo(own: Array) -> void:
	var Air := preload("res://scripts/airlift.gd")
	var carriers: Array = own.filter(func(u): return Air.is_transport(u))
	var boarders: Array = own.filter(func(u): return not Air.is_transport(u) and not u.get("fly", false) and not u.get("naval", false))
	var nearest = Air.nearest_for(world, boarders) if not boarders.is_empty() else null
	var sig := ""
	for c in carriers:
		sig += "%d:%d:%d:%s:%s;" % [c.node.get_instance_id(), Air.used(c), c.get("cargo", []).size(), str(c.get("unload_go") != null), str(c.get("pickup_go") != null)]
	if nearest != null:
		sig += "board:%d:%d:%d" % [nearest.node.get_instance_id(), Air.room(nearest), boarders.size()]
	if not carriers.is_empty() or nearest != null:
		for u in boarders: sig += "/%d" % u.node.get_instance_id()
	_cargo_row.visible = sig != ""
	if sig == _cargo_sig:
		return
	_cargo_sig = sig
	for c in _cargo_row.get_children():
		_cargo_row.remove_child(c)
		c.queue_free()
	if sig == "":
		return
	if not carriers.is_empty():
		var any_room := false
		var any_aboard := false
		for c in carriers:
			var aboard: int = (c.get("cargo", []) as Array).size()
			if aboard > 0:
				any_aboard = true
			if Air.room(c) > 0:
				any_room = true
			var places := "%d of %d places" % [Air.used(c), int(Air.CAPACITY.get(c.key, 0))]
			var head := _text(("%d aboard - %s" % [aboard, places]) if aboard > 0 else ("Empty - " + places), 16, UI.GOOD if aboard > 0 else UI.MUTED, true)
			_cargo_row.add_child(head)
			if aboard > 0:
				var label := _text(Air.manifest(world, c), 14, UI.CREAM)
				label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				_cargo_row.add_child(label)
		var buttons := HFlowContainer.new()
		buttons.add_theme_constant_override("separation", 4)
		_cargo_row.add_child(buttons)
		if boarders.any(func(u): return carriers.any(func(t): return Air.can_board(world, t, u))):
			var b_sel := _button(buttons, "Board selected (%d)" % boarders.size(), func():
				var waiting := boarders.duplicate()
				for t in carriers:
					if not waiting.any(func(u): return Air.can_board(world, t, u)): continue
					Air.order_board(world, waiting, t)
					waiting = waiting.filter(func(u): return not u.get("stowed", false) and not is_same(u.get("board"), t))
				_cargo_sig = ""
				return "")
			b_sel.tooltip_text = "Board the selected ground troops onto the selected transports with room."
		if any_room:
			var load_btn := _button(buttons, "Load nearby", func():
				Air.load_nearby(world, carriers)
				_cargo_sig = ""
				return "")
			load_btn.tooltip_text = "Embark nearby friendly soldiers onto the transport."
			var pick_btn := _button(buttons, "Pick up at...", func():
				world.begin_pickup()
				return "")
			pick_btn.tooltip_text = "Click anywhere on the map (e.g. a battlefield) to fly there and extract friendly troops."
		var unload := _button(buttons, "Unload (J)", func():
			Air.unload_selected(world)
			_cargo_sig = ""
			return "")
		unload.tooltip_text = "Put everything aboard ashore here. A ship out at sea sails to the nearest coast first and unloads on arrival."
		var land := _button(buttons, "Land at...", func():
			world.begin_landing()
			return "")
		land.tooltip_text = "Click a place on the map: the transport sails or flies there and puts its load ashore."
		var rtb := _button(buttons, "Return & Unload at Base" if any_aboard else "Return to Base", func():
			Air.order_return_home(world, carriers)
			_cargo_sig = ""
			return "")
		rtb.tooltip_text = "Fly back to your home helipad/airfield/HQ, unload any troops aboard, and land."
	elif nearest != null:
		var board := _button(_cargo_row, "Board the %s" % world.unit_defs.get(nearest.key, {}).get("name", nearest.key), func():
			Air.order_board(world, world.units.filter(func(u): return u.selected and not u.dead and u.owner == 0), nearest)
			return "")
		board.tooltip_text = "The selected troops board the nearest transport (if it is a helicopter away from them, it will fly to pick them up)."

## An aircraft carrier's air wing (war_tools.gd): what is on deck, in the air and being rearmed, how far the wing
## flies, how to use it, and two buttons: automatic or orders only, and recall.
func _fill_garrison(b: Dictionary) -> void:
	var Garrison := preload("res://scripts/urban_garrison.gd")
	var cap := Garrison.capacity_of(b)
	var list := Garrison.occupants(b)
	var sig := "%d:%d:%d:%s" % [b.get("root", self).get_instance_id() if b.get("root") != null else 0, list.size(), cap, b.get("man_floor", "")]
	_garrison_row.visible = cap > 0 or not list.is_empty()
	if sig == _garrison_sig:
		return
	_garrison_sig = sig
	for c in _garrison_row.get_children():
		_garrison_row.remove_child(c)
		c.queue_free()
	if not _garrison_row.visible:
		return
	var head := _text("Garrison: %d of %d squads" % [list.size(), cap], 14, UI.GOOD if not list.is_empty() else UI.MUTED, true)
	_garrison_row.add_child(head)
	if not list.is_empty():
		var parts := PackedStringArray()
		for u in list:
			parts.append(world.unit_defs.get(str(u.get("key", "")), {}).get("name", u.key))
		var label := _text("Squads: " + ", ".join(parts), 12, UI.CREAM)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_garrison_row.add_child(label)
		if world.quarters != null and world.quarters.floors_of(b) > 1:
			var floors := HBoxContainer.new()
			floors.add_theme_constant_override("separation", 4)
			_garrison_row.add_child(floors)
			for f in [["", "All floors", "Spread over the building."], ["high", "Upper floors", "They see and shoot 10% farther, and suffer more from what falls from above."], ["low", "Ground floor", "Thicker walls: 15% less harm. They hold the doors."]]:
				var pick := _button(floors, f[1], func():
					world.quarters.man_floor(b, f[0])
					_garrison_sig = ""
					return "")
				pick.toggle_mode = true
				pick.set_pressed_no_signal(str(b.get("man_floor", "")) == f[0])
				pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				pick.tooltip_text = f[2]
		var btn := _button(_garrison_row, "Evacuate Garrison (J)", func():
			Garrison.evacuate(world, b, false)
			_garrison_sig = ""
			_update_selection()
			return "")
		btn.tooltip_text = "Deploy garrisoned squads outside the building onto the surrounding street."

## What the units belong to, who commands them and what that gives, for the text of the selection.
func _division_text(f: Dictionary, units: Array) -> String:
	if f.is_empty(): return ""
	var g: Dictionary = f.general
	if g.is_empty(): return "\n%s, without a commander." % f.name
	if float(g.wounded_until) > world.game_time: return "\n%s. %s is out of action for %d seconds." % [f.name, g.name, ceili(float(g.wounded_until) - world.game_time)]
	var gives: Array = world.generals.effects(g.traits, units).filter(func(e): return int(e[1]) > 0).map(func(e): return e[0])
	return "\n%s, commanded by %s%s%s." % [f.name, g.name, ", who rides here" if units.size() == 1 and units[0].has("general") else "", ". " + ". ".join(PackedStringArray(gives)) if not gives.is_empty() else ""]

## The one button between units and divisions: form one, join one, or open the one they are in.
func _fill_division(own: Array) -> void:
	var now: Dictionary = world.generals.choice(own) if world.generals != null and not own.is_empty() else {}
	var text := ""
	var help := ""
	if not now.is_empty():
		var group: String = str(world.generals.BRANCHES[now.branch].group).to_lower()
		if not now.into.is_empty():
			text = "Add %d to the %s" % [now.loose.size(), now.into.name]
			help = "The selected units that belong nowhere join it."
		elif now.can_form and own.size() > 1:
			text = "Form %s%s (%d)" % ["an " if group.begins_with("a") else "a ", group, now.loose.size()]
			help = "They become one %s. Next you choose who commands it." % group
		elif not now.whole.is_empty():
			text = "Open the %s" % now.whole.name if not now.whole.general.is_empty() else "Choose a commander"
			help = "Its units, its commander and what the commander gives." if not now.whole.general.is_empty() else "The %s has no commander. See who can lead it." % now.whole.name
	_division_row.visible = text != ""
	if text == "" or _division_button.text == text: return
	_division_button.text = text
	_division_button.set_meta("action_help", help)
	_division_button.tooltip_text = help

## The Divisions tab shows what is selected on the map, so it follows the selection.
var _divisions_seen := 0
func _follow_divisions(holding_click: bool) -> void:
	if side_mode != "defence" or _panels == null or _panels.defence_tab != "generals" or holding_click or world.generals == null: return
	var seen := [world.economy.res.money >= world.generals.hire_cost(), world.divisions.all.size(), world.generals.roster.size()]
	for u in world.units: if u.selected and not u.dead: seen.append(u.node.get_instance_id())
	if seen.hash() == _divisions_seen: return
	_divisions_seen = seen.hash()
	refresh_side()

func _division_press() -> Variant:
	var now: Dictionary = world.generals.choice(_selected_units())
	if not now.into.is_empty(): return "%d units joined the %s." % [world.generals.join(now.into, now.loose), now.into.name]
	if not now.whole.is_empty() and now.whole.general.is_empty() and _panels != null: _panels.division_change = now.whole.key
	open_divisions()
	return null

func _fill_wing(own: Array) -> void:
	var WT := preload("res://scripts/war_tools.gd")
	var carriers: Array = own.filter(func(u): return u.key == "carrier" and not u.dead)
	var sig := ""
	for c in carriers:
		sig += "%d:%s:%s;" % [c.node.get_instance_id(), WT.wing_text(world, c), str(WT.wing_info(world, c).auto)]
	_wing_row.visible = sig != ""
	if sig == _wing_sig:
		return
	_wing_sig = sig
	for c in _wing_row.get_children():
		_wing_row.remove_child(c)
		c.queue_free()
	if sig == "":
		return
	for c in carriers:
		var info: Dictionary = WT.wing_info(world, c)
		var head := _text("AIR WING  ·  strike reach %d m" % int(WT.strike_reach(world, c)), 16, UI.GOOD, true)
		head.tooltip_text = "How far from the carrier its aircraft fly to strike. The carrier's own guns (24 m) only defend it; the aircraft are its weapon."
		_wing_row.add_child(head)
		_wing_row.add_child(_text(WT.wing_text(world, c), 14, UI.CREAM))
		var how := _text("Right-click an enemy in reach: the wing strikes. The carrier moves only if it is out of reach. Aircraft rearm aboard.", 12, UI.MUTED)
		how.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		how.custom_minimum_size.x = 280
		_wing_row.add_child(how)
		var buttons := HFlowContainer.new()
		buttons.add_theme_constant_override("separation", 4)
		_wing_row.add_child(buttons)
		var carrier: Dictionary = c
		var mode := _button(buttons, "Launch: automatic" if info.auto else "Launch: orders only", func():
			WT.set_auto(carrier, not bool(WT.wing_info(world, carrier).auto))
			_wing_sig = ""
			return "Air wing: " + ("automatic launches." if bool(WT.wing_info(world, carrier).auto) else "orders only."))
		mode.tooltip_text = "Automatic: the wing takes off against the nearest enemy it can see within reach. Orders only: it takes off only against what you right-click."
		var recall := _button(buttons, "Recall wing", func():
			var n: int = WT.recall(world, carrier)
			_wing_sig = ""
			return ("%d aircraft returning to the carrier." % n) if n > 0 else "No aircraft are flying.")
		recall.tooltip_text = "Every aircraft of the wing breaks off and returns to the deck to rearm."

func _show_stats(values: Dictionary) -> void:
	_sel_stats.visible = true
	for caption in _stat_values:
		var shown: bool = values.has(caption)
		_stat_values[caption][0].visible = shown
		if shown:
			_stat_values[caption][1].text = values[caption]

func _medal_owner(owner: int) -> void:
	var colour := Color("363e3d")
	if owner < world.map.nations.size():
		colour = Color(world.map.nations[owner].color).darkened(0.35).lerp(Color("363e3d"), 0.35)
	if colour != _sel_medal.tint:
		_sel_medal.set_tint(colour)

func _update_health_color() -> void:
	var fraction := _sel_hp.value / maxf(_sel_hp.max_value,1.0)
	var color := UI.GOOD if fraction>0.6 else (UI.GOLD if fraction>0.3 else UI.BAD)
	if _selected!=null and not _selected.built:
		color = Color("82b2dc")
	if color != _health_color:
		_health_color = color
		_sel_hp.add_theme_stylebox_override("fill",UI.plate(color.lightened(0.15),color.darkened(0.3),Color(0,0,0,0),0.0,Color(1,1,1,0.25)))
	_sel_hp.tooltip_text = "%d / %d HP" % [int(_sel_hp.value),int(_sel_hp.max_value)] if _selected==null or _selected.built else "Construction progress"

var _pic_key := ""
func _show_pic(key: String) -> void:
	if key == _pic_key and _sel_pic.texture != null:
		return
	_pic_key = key
	_set_portrait(_sel_pic, key)

var _queue_sig := ""
func _fill_queue(queue: Array, progress := 0.0) -> void:
	var sig := str(queue)
	if sig != _queue_sig:
		_queue_sig = sig
		for child in _sel_queue.get_children():
			_sel_queue.remove_child(child)
			child.queue_free()
		for i in range(queue.size()):
			var item: String = queue[i]
			# Each order is a button: a click cancels it and refunds its cost.
			var slot := Button.new()
			slot.flat = true
			slot.focus_mode = Control.FOCUS_NONE
			slot.custom_minimum_size = Vector2(56, 48)
			var index := i
			slot.pressed.connect(func():
				if _selected != null and index < _selected.queue.size():
					world.cancel_queued(_selected, index))
			var column := VBoxContainer.new()
			column.add_theme_constant_override("separation", 1)
			column.mouse_filter = Control.MOUSE_FILTER_IGNORE
			column.set_anchors_preset(Control.PRESET_FULL_RECT)
			slot.add_child(column)
			var pic := TextureRect.new()
			pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			pic.custom_minimum_size = Vector2(56, 42)
			pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			_set_portrait(pic, item)
			slot.tooltip_text = "%s (click to cancel and refund)" % (world.missiles.def_of(item.substr(8)).name if item.begins_with("missile:") else world.unit_defs.get(item, {}).get("name", item))
			column.add_child(pic)
			var bar := ProgressBar.new()
			bar.custom_minimum_size = Vector2(56, 5)
			bar.show_percentage = false
			bar.max_value = 1.0
			bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
			column.add_child(bar)
			_sel_queue.add_child(slot)
	if not queue.is_empty() and _sel_queue.get_child_count() > 0:
		var first: ProgressBar = _sel_queue.get_child(0).get_child(0).get_child(1)
		first.value = progress

# ---------------------------------------------------------------- screens
# Diplomacy, the world market, intelligence and territory share one window,
# docked on the left under the screen buttons: a title bar with the screen's
# icon and a close button, then cards. It is only as tall as its content.

const SCREENS := {"diplomacy": ["diplomacy", "Diplomacy"], "market": ["market", "World market"],
	"intel": ["intel", "Intelligence"], "territory": ["land", "Territory"], "works": ["capital", "Budget"], "defence": ["defence", "Defence"], "ordnance": ["missile", "Missiles"], "un": ["un", "United Nations"]}

var _win: PanelContainer
var _win_icon: TextureRect
var _win_band: PanelContainer
var _win_sub: Label
var _id_face: Button            # the leader's portrait at the start of the strip (the Cabinet)
var _id_picture: TextureRect    # clipped to a disc, separately from the button's border
var _id_sig := ""
## The state over time for the Cabinet's charts: a sample every 5 s of game time.
var history := {"money": [], "income": [], "citizens": [], "army": [], "research": []}
var _history_at := -INF
var _cabinet: Control          # cabinet.gd: the whole state at a glance (Tab)
var _win_title: Label
var _win_scroll: ScrollContainer
var _side_rows: VBoxContainer
var side_mode := ""          # "", "diplomacy", "market", "intel" or "territory"
var _hooked := false
var _letters: Array = []     # pending [text, accept, decline]
var _letter_box: PanelContainer
# Choices kept across rebuilds of the screens.
var trade_qty := 25
var route_nation := -1
var route_res := "oil"
var route_dir := "export"
var _works_panel: RefCounted  # works_panel.gd: the Budget window
var _panels: RefCounted       # side_panels.gd: the Diplomacy and Intelligence windows
var spy_target := 1
var spy_op := "buildNetwork"
var spy_lead := false      # large operations stage by stage (spy_rings.gd)
var spy_role := "president"
var _demolish_armed := -99.0
var _demolish_target = null
var spy_team := 1
var spy_agent := -1   # the agent chosen for the operation (-1: the best one ready)   # agents sent on the chosen operation (espionage.gd teams)
var territory_pick := "Click anywhere on the map to see who holds that land."

func _build_diplomacy_panel() -> void:
	_win = PanelContainer.new()
	_win.offset_left = UI.LEFT
	_win.offset_top = UI.TOP
	_win.offset_right = UI.LEFT + 568
	_win.visible = false
	_win.add_theme_stylebox_override("panel", UI.plate(Color(UI.PANEL_TOP, 0.97), Color(UI.PANEL_LOW, 0.97), UI.TRIM, 0.0, UI.LIFT, Color(0, 0, 0, 0), 0, 8))
	add_child(_win)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	_win.add_child(column)
	# The title band: the screen's device, its name in capitals, and the way out.
	var head_band := PanelContainer.new()
	head_band.add_theme_stylebox_override("panel", UI.band(8.0))
	column.add_child(head_band)
	_win_band = head_band
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 10)
	head_band.add_child(bar)
	_win_icon = _icon("diplomacy", 34)
	bar.add_child(_win_icon)
	var titles := VBoxContainer.new()
	titles.add_theme_constant_override("separation", -2)
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(titles)
	_win_title = _text("", 22, UI.BRIGHT, true)
	_win_title.add_theme_font_size_override("font_size", 22)
	_win_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	titles.add_child(_win_title)
	_win_sub = _text("", 13, UI.MUTED)
	titles.add_child(_win_sub)
	var close := Button.new()
	close.text = "✕"
	close.tooltip_text = "Close"
	close.focus_mode = Control.FOCUS_NONE
	close.custom_minimum_size = Vector2(34, 28)
	close.pressed.connect(func(): _show_side(""))
	bar.add_child(close)
	_windows.register_window(_win, head_band, "ministry")
	var body := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		body.add_theme_constant_override("margin_" + side, 10)
	column.add_child(body)
	_win_scroll = ScrollContainer.new()
	_win_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_win_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(_win_scroll)
	_side_rows = VBoxContainer.new()
	_side_rows.add_theme_constant_override("separation", 8)
	_side_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_win_scroll.add_child(_side_rows)
	var vbar: VScrollBar = _win_scroll.get_v_scroll_bar()
	if vbar != null:
		vbar.value_changed.connect(_on_side_scroll_changed)

func toggle_diplomacy() -> void:
	toggle_panel("diplomacy")

func refresh_diplomacy() -> void:
	if side_mode == "diplomacy":
		refresh_side()

## Shows a message unless it is empty.
func _say(message: String) -> void:
	if message != "":
		notice(message)

## The rail shows the screens that have opened (openings.gd).
func show_screens() -> void:
	_screen_buttons.intel.visible = openings.open("intel")
	_screen_buttons.missile.visible = openings.open("missile")

## The Missiles window with `building` of a rival as the target: which of your weapons reach it, and the button that fires.
func open_strike(building) -> void:
	_panels_ready().strike_target = building
	_panels.ordnance_tab = "warheads"
	toggle_panel("ordnance", true)

func toggle_panel(mode: String, force_open := false) -> void:
	# At the world level the nations stand at the right already: the key opens and folds that list, not a second one.
	if mode == "diplomacy" and not force_open and side_mode == "" and zoom_ui != null and zoom_ui.made() and zoom_ui.level == 2 and not zoom_ui.covered():
		world.world_view.fold(not world.world_view.folded)
		return
	if mode == "intel" and openings != null and not openings.open("intel"):
		notice(openings.reason("intel"))
		return
	if mode == "ordnance" and not force_open:
		if openings != null and not openings.open("missile"):
			notice(openings.reason("missile"))
			return
		_panels_ready().strike_target = null
	if mode == "un" and not force_open and _un_sessions != null and not _un_sessions.pending.is_empty():
		var message: Dictionary = _un_sessions.pending[0]
		_un_sessions.open_proposal(message.chamber, message.draft)
		return
	_show_side("" if side_mode == mode and not force_open else mode)

## The Defence window at the divisions: form one of the selected units, and choose who commands it (divisions_panel.gd).
func open_divisions() -> void:
	toggle_panel("defence", true)
	_panels.defence_tab = "generals"
	refresh_side()

## F7: the panels beside the land step back until F7 again. The strip, the rail, the small map and the orders of whoever is
## selected stay.
var clear_view := false
func toggle_clear_view() -> void:
	clear_view = not clear_view
	world.world_view._clear_button.set_pressed_no_signal(clear_view)
	needs.sync()
	world.world_view._sync_panel()
	zoom_ui.soon()

## The Intelligence window at `nation`: everything about spies is there and nowhere else.
func open_intel(nation: int) -> void:
	spy_target = nation
	_panels_ready().intel_tab = "operations"
	toggle_panel("intel", true)

## The Budget window at one of its tabs: budget, regions, works, rebuild or aid (works_panel.gd).
func open_works(which: String) -> void:
	toggle_panel("works", true)
	_works_panel.tab = which
	refresh_side()

func _mark_side_dirty() -> void:
	if side_mode != "":
		_side_dirty = true

func _show_side(mode: String) -> void:
	if mode != "" and _resource_site != null: _resource_site.hide()
	if not _hooked and world.market != null:
		_hooked = true
		world.market.changed.connect(func(): if side_mode == "market": _mark_side_dirty())
		world.espionage.changed.connect(func(): if side_mode == "intel": _mark_side_dirty())
		world.territory.changed.connect(func(): if side_mode == "territory": _mark_side_dirty())
		world.diplomacy.changed.connect(func(): if side_mode == "diplomacy": _mark_side_dirty())
		if world.missiles != null:
			world.missiles.changed.connect(func(): if side_mode == "ordnance": _mark_side_dirty())
	_side_dirty = false
	side_mode = mode
	_win.visible = mode != ""
	if mode != "" and _rs != null:
		_rs.visible = false
	if world.territory:
		world.territory.set_visible_borders(mode == "territory")
	if mode != "":
		_win_icon.texture = UI.icon(SCREENS[mode][0])
		_win_title.text = UI.caps(SCREENS[mode][1])
		# The band, the device and the title in the ministry's colour.
		var accent: Color = UI.ministry(mode)
		_win_band.add_theme_stylebox_override("panel", UI.ministry_band(mode))
		_win_icon.modulate = accent.lightened(0.3)
		_win_title.add_theme_color_override("font_color", accent.lightened(0.5))
		_win_sub.text = preload("res://scripts/ministry_brief.gd").subtitle(mode)
	refresh_side()

var _card_was := ""
var _side_scroll_pending := -1
var _side_revision := 0
var _side_scroll_applying := false

func _on_side_scroll_changed(v: float) -> void:
	if _side_scroll_applying or _side_scroll_pending < 0 or _side_rows == null or not is_instance_valid(_win_scroll):
		return
	var bar: VScrollBar = _win_scroll.get_v_scroll_bar()
	if _side_rows.get_child_count() > 0 and bar != null and bar.max_value > bar.page:
		# Ignore ScrollContainer's transient clamp while children re-measure before final layout height.
		if v < float(_side_scroll_pending) and absf(v - maxf(0.0, bar.max_value - bar.page)) < 1.5:
			return
		_side_scroll_pending = int(roundf(v))

func refresh_side() -> void:
	if _win == null or side_mode == "":
		return
	var keep: int = _side_scroll_pending if _side_scroll_pending >= 0 else _win_scroll.scroll_vertical
	_side_scroll_pending = keep
	_side_revision += 1
	_side_scroll_applying = true
	# The rows are written on a page nobody sees, and only what differs is carried over (live.gd): nothing flickers.
	var shown := _side_rows
	_side_rows = Live.page(shown)
	_panels_ready()
	match side_mode:
		"diplomacy":
			_panels.diplomacy()  # side_panels.gd: tabs, nation cards, relations chart
		"market":
			_panels.market()  # side_panels.gd: exchange desk and trade routes
		"intel":
			_panels.intel()  # side_panels.gd: target tabs, grouped operations, agents, dossiers
		"territory":
			_panels.territory()  # side_panels.gd: your land and the nations' shares
		"works":
			if _works_panel == null: _works_panel = preload("res://scripts/works_panel.gd").new(self, _panels)
			_works_panel.draw()
		"defence":
			_panels.defence()  # side_panels.gd: high command, divisions, veterans, the nuclear alert
		"ordnance":
			_panels.ordnance()  # side_panels.gd: missiles, nuclear warheads, storage sites, transfers
		"un":
			_panels.united_nations()  # side_panels.gd: the Council, the Assembly, the record
	_dress_window()
	var stands := Live.turn(shown, _side_rows)
	_side_rows = shown
	for item in _intel_progress:
		item.bar = stands.get(item.bar, item.bar)
		item.label = stands.get(item.label, item.label)
	_side_scroll_applying = false
	_fit_window.call_deferred(keep, _side_revision)

## The window's contents in its ministry's colour: the tab row along the top;
## and a long line wraps instead of widening the window past the screen.
func _dress_window() -> void:
	# (Afghanistan's power, one long line, stretched the window past the right of the screen)
	for l in _side_rows.find_children("*", "Label", true, false):
		if l.get_theme_font_size("font_size") < 13:
			l.add_theme_font_size_override("font_size", 15)
		if l.autowrap_mode == TextServer.AUTOWRAP_OFF and not l.clip_text and l.text.length() > 40:
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if l.autowrap_mode != TextServer.AUTOWRAP_OFF:
			l.custom_minimum_size.x = minf(l.custom_minimum_size.x, 480.0)
	for row in _side_rows.get_children():
		if row is HBoxContainer and row.get_child_count() > 0 and row.get_children().all(func(b): return b is Button and b.toggle_mode):
			for b in row.get_children():
				UI.ministry_tab(b, side_mode)
				b.custom_minimum_size.y = 36
			break

# The window is as tall as its content, up to the space above the bottom panels.
func _fit_window(keep_scroll: int, revision := -1) -> void:
	if revision < 0:
		_side_revision += 1
		revision = _side_revision
		_side_scroll_pending = keep_scroll
	if revision != _side_revision or not is_inside_tree(): return
	var view := get_viewport().get_visible_rect().size
	var room := view.y - UI.TOP - 250.0
	var max_scroll_w := minf(540.0, maxf(320.0, view.x - UI.RAIL - 56.0))
	var content_h := maxf(_side_rows.get_combined_minimum_size().y, 120.0)
	var target_scroll := _side_scroll_pending if _side_scroll_pending >= 0 else keep_scroll
	_side_scroll_applying = true
	_win.custom_minimum_size = Vector2.ZERO
	_win_scroll.custom_minimum_size = Vector2(max_scroll_w, minf(content_h, maxf(room, 160.0)))
	_win.size = Vector2.ZERO
	_win.reset_size()
	# Never wider than the screen, whatever the contents ask for.
	var most: float = view.x - UI.LEFT - 12.0
	if _win.size.x > most:
		_win.size.x = most
	target_scroll = _side_scroll_pending if _side_scroll_pending >= 0 else target_scroll
	_win_scroll.scroll_vertical = target_scroll
	_side_scroll_applying = false
	# Container layout can clamp the scroll during reset_size. Restore after
	# its queued layout update as well, when the content height is final.
	call_deferred("_apply_pending_side_scroll", revision)
	_windows.reflow(_win)
	_settle_side_scroll(target_scroll, revision)

func _apply_pending_side_scroll(revision: int) -> void:
	if revision != _side_revision or not is_instance_valid(_win_scroll): return
	if _side_scroll_pending < 0: return
	_side_scroll_applying = true
	_win_scroll.scroll_vertical = _side_scroll_pending
	_side_scroll_applying = false

func _settle_side_scroll(keep_scroll: int, revision: int) -> void:
	# Removing old rows briefly leaves an empty scroll range. Multiple live
	# refreshes must retain the requested position until layout has settled.
	if not is_inside_tree(): return   # the match was closed meanwhile
	await get_tree().process_frame
	if not is_inside_tree(): return
	await get_tree().process_frame
	if not is_inside_tree(): return
	await get_tree().process_frame
	if revision != _side_revision or not is_instance_valid(_win_scroll): return
	# Wrapped lines are measured too tall before they know their width, and a window does not shrink by itself: it reached
	# past the bottom of the screen with nothing in its lower part.
	var spare: float = _win.size.y - _win.get_combined_minimum_size().y
	if spare > 1.0:
		_win.size.y -= spare
		_windows.reflow(_win)
	var target := _side_scroll_pending if _side_scroll_pending >= 0 else keep_scroll
	_side_scroll_applying = true
	_win_scroll.scroll_vertical = target
	_side_scroll_applying = false
	_side_scroll_pending = -1

# ---------------------------------------------------------------- widgets

func _label(parent: Control, text: String, colour := UI.TEXT, size := 14) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(500, 0)
	l.add_theme_color_override("font_color", colour)
	l.add_theme_font_size_override("font_size", UI.px(size))
	parent.add_child(l)
	return l

## A heading in a screen: gold capitals over a hairline rule.
func _heading(text: String) -> void:
	var holder := VBoxContainer.new()
	holder.add_theme_constant_override("separation", 3)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var accent: Color = UI.ministry(side_mode) if side_mode != "" else GOLD
	var l := _text(UI.caps(text), 15, accent.lightened(0.3) if side_mode != "" else GOLD, true)
	l.add_theme_font_size_override("font_size", 16)
	holder.add_child(l)
	var rule := ColorRect.new()
	rule.color = Color(accent, 0.6) if side_mode != "" else Color(UI.TRIM, 0.7)
	rule.custom_minimum_size = Vector2(0, 1)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(rule)
	_side_rows.add_child(holder)

## A card: a raised panel, with a stripe down the left in `stripe` if given.
func _card(stripe := Color(0, 0, 0, 0)) -> VBoxContainer:
	var card := PanelContainer.new()
	var style := UI.box(Color("2d3433"), Color("4b5755"), 1, 6, 10.0, 3)
	if stripe.a > 0.0:
		style.border_color = Color(stripe, 0.95)
		style.border_width_left = 5
		style.border_width_top = 0
		style.border_width_right = 0
		style.border_width_bottom = 0
		style.content_margin_left = 14
	card.add_theme_stylebox_override("panel", style)
	_side_rows.add_child(card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 5)
	card.add_child(col)
	return col

## A small rounded tag, like "AT WAR" or "ALLY".
func _pill(parent: Control, text: String, colour: Color) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UI.box(Color(colour, 0.22), Color(colour, 0.9), 1, 3, 4.0))
	var said: String = UI.calm(text)
	if said == said.to_upper() and said.length() > 3: said = said.left(1) + said.substr(1).to_lower()   # "AT WAR" reads "At war"
	var l := _text(said, 12, colour.lightened(0.3))
	p.add_child(l)
	parent.add_child(p)

## A bar with a caption over it: relation, chance, intelligence, land share.
func _meter(parent: Control, value: float, max_value: float, colour: Color, caption: String) -> Control:
	var holder := VBoxContainer.new()
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	holder.add_theme_constant_override("separation", 4)
	parent.add_child(holder)
	var l := _text(caption, 14, UI.TEXT)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	holder.add_child(l)
	var bar := ProgressBar.new()
	bar.custom_minimum_size.y = 8
	bar.show_percentage = false
	bar.max_value = max_value
	bar.value = value
	bar.add_theme_stylebox_override("fill", UI.box(colour, Color.TRANSPARENT, 0, 3, 0.0))
	holder.add_child(bar)
	return holder

func _row(parent: Control, gap := 8) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", gap)
	parent.add_child(r)
	return r

func _button(parent: Control, text: String, action: Callable, enabled := true, tone := "") -> Button:
	var b := Button.new()
	b.text = text
	if side_mode == "defence" and _panels != null and _panels.defence_tab == "ai":
		if text == "Resume": b.set_meta("action_help", "Restart this commissioned AI application. Its compute demand and running cost resume.")
		if text in ["+", "-"]:
			var safety: bool = world.directorate != null and world.directorate.ui_tab == "agi"
			b.set_meta("action_help", ("Increase" if text == "+" else "Decrease") + (" the AGI safety share by 10 percentage points. More safety slows development but reduces runaway risk." if safety else " this pool's compute allocation by 10 percentage points. Available compute remains shared between pools."))
	b.disabled = not enabled
	b.focus_mode = Control.FOCUS_NONE
	if tone == "good":
		b.add_theme_stylebox_override("normal", UI.plate(Color("27553a"), Color("122a1d"), Color("6fae7a"), 9.0))
		b.add_theme_stylebox_override("hover", UI.plate(Color("37724d"), Color("1a3a28"), UI.BRIGHT, 9.0, Color(1, 1, 1, 0.18)))
	elif tone == "bad":
		b.add_theme_stylebox_override("normal", UI.plate(Color("5a2a24"), Color("2a1210"), Color("b06a58"), 9.0))
		b.add_theme_stylebox_override("hover", UI.plate(Color("7a382f"), Color("3a1a16"), UI.BRIGHT, 9.0, Color(1, 1, 1, 0.18)))
	b.pressed.connect(func():
		var said = action.call()   # what happened, for the player; an action with nothing to say returns nothing
		if said is String: _say(said)
		refresh_side())
	parent.add_child(b)
	return b

## Buttons side by side, one of them lit: a compact choice.
func _segments(parent: Control, items: Array, selected, on_pick: Callable) -> void:
	var row := _row(parent, 2)
	for item in items:
		var b := Button.new()
		b.text = item[0]
		b.toggle_mode = true
		b.button_pressed = item[1] == selected
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 15)
		var value = item[1]
		b.pressed.connect(func():
			on_pick.call(value)
			refresh_side())
		row.add_child(b)

## A drop-down of [[label, value], ...]; on_pick receives the value.
func _choice(parent: Control, items: Array, selected, on_pick: Callable) -> OptionButton:
	var o := OptionButton.new()
	o.focus_mode = Control.FOCUS_NONE
	for i in range(items.size()):
		o.add_item(items[i][0], i)
		if items[i][1] == selected:
			o.select(i)
	o.item_selected.connect(func(i): on_pick.call(items[i][1]))
	parent.add_child(o)
	return o

func _nation_colour(id: int) -> Color:
	return Color(world.map.nations[id].color)

# ---------------------------------------------------------------- diplomacy

func _relation_word(score: float) -> String:
	if score >= 60.0: return "Friendly"
	if score >= 25.0: return "Cordial"
	if score > -25.0: return "Neutral"
	if score > -60.0: return "Unfriendly"
	return "Hostile"

## The cabinet's standing orders. A soldier carries out the order he is given;
## what the shot is called is decided here, by the state.
func _standing_orders() -> void:
	var e = world.engagement
	if e == null:
		return
	var card := _card(GOLD)
	card.add_child(_text(UI.caps("Standing orders"), 14, GOLD, true))
	_label(card, "How your government labels an attack on a nation you are not at war with. Your soldiers obey either way; the label decides how they react.", UI.MUTED, 13)
	_segments(card, [["Military operation", "limited"], ["All-out war", "war"]], e.policy, func(v):
		e.policy = v
		notice("Standing orders: %s." % e.doctrine_text()))
	_label(card, "Operation: each attack asks for one aim, a place and three minutes, without a declaration of war. They may contain it, answer in kind or call it war." if e.policy == "limited" else "Full war: the strike comes with a declaration of war, and their allies may join them.",
		UI.TEXT, 13)
	var running := PackedStringArray()
	for id in range(1, world.diplomacy.n):
		if e.left(id) > 0.0:
			running.append("%s · %ds left · %d incident(s)" % [world.diplomacy.name_of(id), int(e.left(id)), int(e.incidents.get(str(id), 0))])
	if not running.is_empty():
		_label(card, "Operations under way: " + "   ".join(running), UI.BRIGHT, 13)

## A military operation against `id`: which aim. `only` skips the choice.
func _operation(id: int, only := "") -> String:
	var ops = world.operations
	var d: Node = world.diplomacy
	var why: String = ops.blocked(0, id)
	if why != "":
		notice(why + ".")
		return why + "."
	if only != "":
		if ops.open(0, id, only).is_empty(): notice("Your services know of no such target in %s." % d.name_of(id))
		return ""
	var answers := []
	var words := PackedStringArray()
	for aim in ops.AIMS:
		var mark: Dictionary = ops.target_for(aim, 0, id)
		if mark.is_empty(): continue
		words.append("%s: %s" % [ops.AIMS[aim].name, mark.target])
		answers.append([ops.AIMS[aim].name, "", func(): ops.open(0, id, aim), ops.AIMS[aim].words])
	if answers.is_empty():
		notice("Your services know of no target in %s. Scout it first." % d.name_of(id))
		return ""
	answers.append(["Cancel", "", func(): pass])
	choose("MILITARY OPERATION", "One aim in %s, a place and three minutes, and no declaration of war. Point at an aim to read what it takes.\n\n%s\n\n%s" % [d.name_of(id), ops.case_text(0, id), "\n".join(words)], answers)
	return ""

func _declare(id: int) -> String:
	var d: Node = world.diplomacy
	var allies: Array = range(1, d.n).filter(func(i): return i != id and not d.defeated(i) and d.allied(i, id)) if d.has_method("allied") else []
	choose("DECLARE WAR", "All-out war with %s? Everything of theirs becomes a target, towns change hands, and it ends with a treaty or with one of you. For one aim there is a military operation.%s The Security Council may take it up.%s" % [d.name_of(id), (" Its allies may join it: %s." % ", ".join(PackedStringArray(allies.map(func(i): return d.name_of(i))))) if not allies.is_empty() else "", "\n\n" + world.operations.case_text(0, id) if world.operations != null else ""],
		[["Cancel", "", func(): pass], ["Declare war", "bad", func(): d.declare_war(0, id)]])
	return ""

const LETTER_SECONDS := 60.0
## A foreign government's proposal, as a letter in the middle of the screen.
func ask(text: String, accept: Callable, decline: Callable, title := "FOREIGN OFFICE") -> void:
	_letters.append([text, accept, decline, title, []])
	if _letter_box == null:
		_show_letter()

## A letter with more than two answers, for a decision that is not a yes or a
## no: each answer is [label, tone ("good", "bad" or ""), what it does].
func choose(title: String, text: String, answers: Array) -> void:
	_letters.append([text, func(): pass, func(): pass, title, answers])
	if _letter_box == null:
		_show_letter()

func _show_letter() -> void:
	if _letters.is_empty():
		return
	var letter: Array = _letters.pop_front()
	_letter_box = PanelContainer.new()
	_letter_box.add_theme_stylebox_override("panel", UI.plate(Color("313837"), Color("141716"), UI.GOLD, 0.0, UI.LIFT, Color(0, 0, 0, 0), 0, 10))
	# On the right edge under the Build button, not over the middle of the battlefield.
	_letter_box.anchor_left = 1.0
	_letter_box.anchor_right = 1.0
	_letter_box.anchor_top = 0.0
	_letter_box.offset_left = -416
	_letter_box.offset_right = -12
	_letter_box.offset_top = UI.TOP
	add_child(_letter_box)
	var sheet := VBoxContainer.new()
	sheet.add_theme_constant_override("separation", 0)
	_letter_box.add_child(sheet)
	var head_band := PanelContainer.new()
	head_band.add_theme_stylebox_override("panel", UI.band(10.0))
	sheet.add_child(head_band)
	var head := _row(head_band, 10)
	head.add_child(_icon("diplomacy", 30))
	var heading := _text(UI.caps(letter[3]), 19, UI.BRIGHT, true)
	heading.add_theme_font_size_override("font_size", 19)
	heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(heading)
	_windows.register_window(_letter_box, head_band, "alert")
	var margins := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margins.add_theme_constant_override("margin_" + side, 18)
	sheet.add_child(margins)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	margins.add_child(column)
	var body := _text(letter[0], 16, UI.CREAM)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size = Vector2(360, 0)
	column.add_child(body)
	var buttons: Container
	if letter.size() > 4 and letter[4].size() > 3:
		buttons = HFlowContainer.new()   # (four answers do not fit on one line)
		column.add_child(buttons)
	else:
		buttons = _row(column, 10)
		buttons.alignment = BoxContainer.ALIGNMENT_END
	var strike: bool = letter[3]=="AUTHORIZE STRIKE"
	var answers: Array = letter[4] if letter.size() > 4 else []
	# A letter from abroad does not wait for ever: it used to stay on the screen
	# all game. After a minute of game time a yes-or-no letter is refused; a
	# letter with several answers is set aside. Your own decisions (a strike to
	# authorise, a war to declare) wait for you.
	var own_decision: bool = strike or letter[3] in ["DECLARE WAR", "MILITARY OPERATION", "NUCLEAR RELEASE", "CLEARING THE SITE"] or str(letter[0]).begins_with("The route crosses")
	if not own_decision:
		var box := _letter_box
		var several: bool = not answers.is_empty()
		var clock := _text("Reply within 60 s: %s." % ("or it is set aside" if several else "no answer counts as a refusal"), 12, UI.MUTED)
		column.add_child(clock)
		column.move_child(clock, column.get_child_count() - 2)
		var timer := Timer.new()
		timer.wait_time = LETTER_SECONDS
		timer.one_shot = true
		box.add_child(timer)
		var decline: Callable = letter[2]
		timer.timeout.connect(func():
			if _letter_box != box:
				return
			if not several:
				decline.call()
			_letter_box.queue_free()
			_letter_box = null
			notice("No answer was sent: %s" % str(letter[0]).trim_suffix(".").to_lower().left(90) + (" - set aside." if several else " - taken as a refusal."))
			refresh_diplomacy()
			_show_letter())
		timer.start()
		box.set_meta("expires", timer)
	if answers.is_empty():
		answers = [["Cancel" if strike else "Decline", "bad", letter[2]], ["Authorize" if strike else "Accept", "good", letter[1]]]
	for answer in answers:
		var choice := [answer[0], answer[2], answer[1]]
		var b := Button.new()
		b.text = choice[0]
		b.custom_minimum_size = Vector2(120, 38)
		if answer.size() > 3: b.tooltip_text = str(answer[3])
		b.focus_mode = Control.FOCUS_NONE
		# Green for the agreeable answer, red for the grave one; anything else
		# keeps the ordinary plate.
		var tone: String = choice[2]
		if tone != "":
			var good: bool = tone == "good"
			b.add_theme_stylebox_override("normal", UI.plate(Color("27553a") if good else Color("5a2a24"), Color("122a1d") if good else Color("2a1210"), Color("6fae7a") if good else Color("b06a58"), 9.0))
			b.add_theme_stylebox_override("hover", UI.plate(Color("37724d") if good else Color("7a382f"), Color("1a3a28") if good else Color("3a1a16"), UI.BRIGHT, 9.0, Color(1, 1, 1, 0.18)))
		var action: Callable = choice[1]
		b.pressed.connect(func():
			action.call()
			_letter_box.queue_free()
			_letter_box = null
			refresh_diplomacy()
			_show_letter())
		buttons.add_child(b)
	_windows.place_alert.call_deferred(_letter_box)

## Victory or defeat: the screen dims and a banner says how it ended.
var _end_dim: ColorRect
var _end_box: PanelContainer

func end_visible() -> bool:
	return is_instance_valid(_end_box) and not _end_box.is_queued_for_deletion()

func modal_input_active() -> bool:
	return end_visible() or (_un_sessions != null and _un_sessions.screen.visible) or (is_instance_valid(_diplomatic_contact_screen) and _diplomatic_contact_screen.is_visible_in_tree())

func close_end() -> void:
	for control in [_end_box, _end_dim]:
		if is_instance_valid(control):
			control.hide()
			remove_child(control)
			control.queue_free()
	_end_box = null
	_end_dim = null

func _focus_end(control: Button) -> void:
	if is_instance_valid(control) and control.is_inside_tree(): control.grab_focus()

func show_end(title: String, subtitle: String) -> void:
	if world.get("audio") != null:
		world.audio.scene_mix.cue("victory" if world.game_over=="victory" else "loss")
	close_end()
	var dim := ColorRect.new()
	dim.name = "EndShade"
	_end_dim = dim
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0, 0, 0, 0.45)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.z_index = 100
	add_child(dim)
	var box := PanelContainer.new()
	box.name = "EndDialog"
	_end_box = box
	box.z_index = 101
	box.add_theme_stylebox_override("panel", UI.plate(Color("2b3130"), Color("131615"), UI.GOLD if title == "VICTORY" else UI.BAD, 26.0, UI.LIFT, Color(0, 0, 0, 0), 0, 10))
	box.anchor_left = 0.5
	box.anchor_right = 0.5
	box.anchor_top = 0.5
	box.anchor_bottom = 0.5
	box.offset_left = -300
	box.offset_right = 300
	box.offset_top = -120
	add_child(box)
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 12)
	box.add_child(column)
	var big := _text(title, 56, UI.BRIGHT if title == "VICTORY" else UI.BAD, true)
	big.add_theme_font_size_override("font_size", 56)
	big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(big)
	var small := _text(subtitle, 17, UI.TEXT)
	small.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	small.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	small.custom_minimum_size.x = 540
	column.add_child(small)
	var Report := preload("res://scripts/end_report.gd")
	if Report.worth(world):   # how it went (end_report.gd)
		big.add_theme_font_size_override("font_size", 40)
		column.add_theme_constant_override("separation", 8)
		box.offset_left = -450
		box.offset_right = 450
		Report.fill(self, column)
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.offset_top = 0
	box.offset_bottom = 0
	var buttons := _row(column, 10)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	var menu := Button.new()
	menu.text = "Main menu"
	menu.custom_minimum_size = Vector2(170, 44)
	menu.add_theme_font_size_override("font_size", 16)
	menu.focus_mode = Control.FOCUS_ALL
	menu.pressed.connect(func():
		world.get_tree().paused = false
		world.get_tree().reload_current_scene())
	buttons.add_child(menu)
	var stay := Button.new()
	stay.text = "Continue playing"
	stay.custom_minimum_size = Vector2(190, 44)
	stay.add_theme_font_size_override("font_size", 16)
	stay.focus_mode = Control.FOCUS_ALL
	stay.pressed.connect(func():
		world.continue_after_end()
		close_end())
	buttons.add_child(stay)
	_focus_end.call_deferred(stay)

## Every message of the match, newest last (the feed shows only the latest).
var notice_log: Array[String] = []
var _overlay: Control
var _minimap: Control
var _log_box: PanelContainer
var _log_rows: VBoxContainer

## A message. The news desk (news_desk.gd) decides where it shows: a card that opens by itself, an icon of the dock,
## the Log alone, or, for the answer to what you just did, the feed along the bottom edge: a slim, see-through line,
## three at most, each gone after 5 s.
const LOG_KEEPS := 240
var _recent_notices := {}   # text -> when it last appeared (real seconds)

## `urgent`: the subject (news_desk.gd) under which it opens a card whatever its wording, for a caller who knows its weight.
func notice(text: String, at := Vector3.INF, urgent := "") -> void:
	var now: float = Time.get_ticks_msec() / 1000.0
	for previous in _recent_notices.keys():
		if now - float(_recent_notices[previous]) >= 20.0:
			_recent_notices.erase(previous)
	# The same message twice within 20 seconds is one message.
	if now - float(_recent_notices.get(text, -100.0)) < 20.0:
		return
	_recent_notices[text] = now
	var t: int = int(world.game_time) if world != null else 0
	var event: Dictionary = {}
	if world != null and world.get("sitrep") != null:
		event = world.sitrep.from_notice(text, at, urgent)
	notice_log.append("%02d:%02d   %s" % [t / 60, t % 60, text])
	if notice_log.size() > LOG_KEEPS:
		notice_log.pop_front()
	if _log_box != null and _log_box.visible:
		_fill_log()
	if _dock != null and event.has("desk"):
		var desk: Dictionary = event.desk
		if desk.level == NewsDesk.LOG and not world.all_messages: return
		if desk.level != NewsDesk.REPLY:
			_dock.post(desk.subject, str(event.cat), str(desk.sev), text, at, NewsDesk.SUBJECTS[desk.subject], desk.level == NewsDesk.URGENT and event.cat != "warning")   # (a warning has its red banner)
			return
	var card := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(UI.INK, 0.94)
	style.border_color = Color(UI.GOLD, 0.9)
	style.border_width_left = 3
	style.set_corner_radius_all(2)
	style.shadow_size = 4
	style.shadow_color = Color(0, 0, 0, 0.3)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 4
	style.content_margin_bottom = 4
	card.add_theme_stylebox_override("panel", style)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if at != Vector3.INF:
		# A message about a place: click it to look there.
		card.mouse_filter = Control.MOUSE_FILTER_STOP
		card.tooltip_text = "Click to look at the place"
		card.gui_input.connect(func(e):
			if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
				world.cam_focus = Vector3(at.x, world.cam_focus.y, at.z)
				world.clamp_camera())
	var label := Label.new()
	label.text = text + ("  (click to look)" if at != Vector3.INF else "")
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.max_lines_visible = 3
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_color_override("font_color", UI.TEXT)
	card.add_child(label)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_notices.add_child(card)
	while _notices.get_child_count() > 3:
		_notices.get_child(0).free()  # the oldest goes
	var tween := card.create_tween()
	tween.tween_interval(4.4)
	tween.tween_property(card, "modulate:a", 0.0, 0.6)
	tween.tween_callback(card.queue_free)

# ---------------------------------------------------------------- world market

# ---------------------------------------------------------------- intelligence

# ---------------------------------------------------------------- territory

func pick_territory(text: String) -> void:
	territory_pick = text
	if side_mode == "territory":
		refresh_side()

# ---------------------------------------------------------------- research screen
# A screen of its own (Y). Along the top: points, rate, era and discoveries
# as figures, then the six eras as a strip with the next era's goals as
# progress chips. The tree fills the middle (research_tree.gd); on the right,
# the chosen discovery's card with its three stages, and the queue with live
# progress. Along the bottom, the four research tracks with level pips.

const BRANCH_COLOURS := {"society": Color("6fa6d8"), "economy": Color("d8b866"), "army": Color("8a9a5b"), "air": Color("8fb8d8"),
	"navy": Color("4f8fb0"), "hightech": Color("a78bd8"), "strategic": Color("d8745a"), "politics": Color("c98fb0")}

var _rs: PanelContainer
var _rs_head: Label
var _rs_era: Label
var _rs_stats: HBoxContainer
var _rs_eras: HBoxContainer
var _rs_goals: HBoxContainer
var _tree: Control
var _tree_scroll: ScrollContainer
var _rs_detail: VBoxContainer
var _rs_queue: VBoxContainer
var _rs_tracks: HBoxContainer
var _rs_sel := ""
var _rs_sig := ""
var _rs_live: Array = []   # [Control, callable] refreshed every second without rebuilding

## Esc: closes whatever window is open (a side window, the research tree, the
## help, the build list). True when one was, so Esc does not also pause.
func close_windows() -> bool:
	var closed := false
	if _why != null and _why.visible:
		_why.close()
		return true
	if _log_box != null and _log_box.visible:
		_log_box.hide()
		closed = true
	if _cabinet != null and _cabinet.visible:
		_cabinet.close()
		closed = true
	if side_mode != "" and _win != null and _win.visible:
		_show_side("")
		closed = true
	if _rs != null and _rs.visible:
		toggle_research()
		closed = true
	if _help != null and _help.visible:
		toggle_help()
		closed = true
	if prod_open:
		set_production_open(false)
		closed = true
	return closed

## The Cabinet: the whole state at a glance (cabinet.gd).
func toggle_cabinet() -> void:
	if _resource_site != null: _resource_site.hide()
	if _cabinet == null:
		_cabinet = preload("res://scripts/cabinet.gd").new()
		add_child(_cabinet)
		_cabinet.setup(self)
	if _cabinet.visible:
		_cabinet.close()
	else:
		_show_side("")
		if _rs != null and _rs.visible: toggle_research()
		_cabinet.open()

func toggle_research() -> void:
	if _resource_site != null: _resource_site.hide()
	if _rs == null:
		_build_research()
		_rs.visible = false
	_rs.visible = not _rs.visible
	if _rs.visible:
		_windows.raise_window(_rs)   # (over the card of the chosen unit)
		_show_side("")
		_rs_sig = ""
		_fit_tree.call_deferred()
		_refresh_research()

func _fit_tree() -> void:
	if _tree_scroll != null and _tree_scroll.size.x > 100.0:
		_tree.fit(_tree_scroll.size.x - 14.0)
	else:
		_tree.layout()

func _build_research() -> void:
	_rs = _box(Vector2.ZERO)
	_rs.anchor_bottom = 1.0
	_rs.offset_left = UI.LEFT
	var wide := func(): _rs.offset_right = UI.LEFT + maxf(880.0, (get_viewport().get_visible_rect().size.x - UI.LEFT) * 0.64)   # the land, the small map and what needs you stay in sight
	wide.call()
	get_viewport().size_changed.connect(wide)
	_rs.offset_top = 56
	_rs.offset_bottom = -16
	_rs.add_theme_stylebox_override("panel", UI.plate(UI.PANEL_TOP, UI.PANEL_LOW, UI.TRIM, 0.0, UI.LIFT, Color(0, 0, 0, 0), 0, 9))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	_rs.add_child(column)
	# Title band: the icon, the title, the figures, Close.
	var head_band := PanelContainer.new()
	head_band.add_theme_stylebox_override("panel", UI.ministry_band("research"))
	column.add_child(head_band)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	head_band.add_child(top)
	top.add_child(_icon("research", 30))
	_rs_head = _text(UI.caps("Research"), 20, UI.BRIGHT, true)
	_rs_head.add_theme_font_size_override("font_size", 20)
	_rs_head.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top.add_child(_rs_head)
	_rs_stats = HBoxContainer.new()
	_rs_stats.add_theme_constant_override("separation", 6)
	_rs_stats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rs_stats.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_child(_rs_stats)
	var close := Button.new()
	close.text = "Close (Y)"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(toggle_research)
	top.add_child(close)
	var body := MarginContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		body.add_theme_constant_override("margin_" + side, 12)
	column.add_child(body)
	column = VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	body.add_child(column)
	# The eras, and the next era's goals.
	_rs_eras = HBoxContainer.new()
	_rs_eras.add_theme_constant_override("separation", 4)
	column.add_child(_rs_eras)
	_rs_goals = HBoxContainer.new()
	_rs_goals.add_theme_constant_override("separation", 6)
	column.add_child(_rs_goals)
	_rs_era = Label.new()  # kept for older callers; the goals are chips now
	_rs_era.visible = false
	column.add_child(_rs_era)
	var split := HBoxContainer.new()
	split.add_theme_constant_override("separation", 12)
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(split)
	var tree_frame := PanelContainer.new()
	tree_frame.add_theme_stylebox_override("panel", UI.box(Color("161a19"), Color("363e3c"), 1, 4, 4.0))
	tree_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(tree_frame)
	_tree_scroll = ScrollContainer.new()
	_tree_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tree_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tree_frame.add_child(_tree_scroll)
	_tree = preload("res://scripts/research_tree.gd").new()
	_tree.setup(world.research)
	_tree.colours = BRANCH_COLOURS
	_tree.picked.connect(func(key):
		_rs_sel = key
		_rs_sig = ""
		_refresh_research())
	_tree_scroll.add_child(_tree)
	_tree_scroll.resized.connect(_fit_tree)
	var side := ScrollContainer.new()
	side.custom_minimum_size = Vector2(304, 0)
	side.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	split.add_child(side)
	var side_col := VBoxContainer.new()
	side_col.custom_minimum_size = Vector2(290, 0)
	side_col.add_theme_constant_override("separation", 10)
	side.add_child(side_col)
	_rs_detail = VBoxContainer.new()
	_rs_detail.add_theme_constant_override("separation", 6)
	side_col.add_child(_rs_detail)
	_rs_queue = VBoxContainer.new()
	_rs_queue.add_theme_constant_override("separation", 6)
	side_col.add_child(_rs_queue)
	var tracks_hint := _text("Fields raise a whole area for every unit and building, one level at a time. Single discoveries are in the tree above.", 12, UI.MUTED)
	tracks_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(tracks_hint)
	_rs_tracks = HBoxContainer.new()
	_rs_tracks.add_theme_constant_override("separation", 8)
	column.add_child(_rs_tracks)
	world.research.changed.connect(func(): if _rs.visible: _refresh_research())

func _rs_label(parent: Control, text: String, colour := Color("b9c4c8"), size := 14) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(300, 0)
	l.add_theme_color_override("font_color", colour)
	l.add_theme_font_size_override("font_size", UI.px(size))
	parent.add_child(l)
	return l

## A figure in the title band: value over label.
func _rs_stat(value: String, label: String, colour: Color) -> Label:
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", UI.box(Color(0, 0, 0, 0.28), Color(UI.TRIM, 0.5), 1, 3, 5.0))
	box.custom_minimum_size.x = 118
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", -2)
	box.add_child(col)
	var v := _text(value, 17, colour, true)
	v.add_theme_font_size_override("font_size", 17)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(v)
	var l := _text(label, 11, UI.MUTED)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(l)
	_rs_stats.add_child(box)
	return v

## A rounded panel for the side column.
func _rs_card(parent: Control, stripe := Color(0, 0, 0, 0)) -> VBoxContainer:
	var card := PanelContainer.new()
	var style := UI.box(Color("272c2b"), Color("444e4c"), 1, 3, 10.0)
	if stripe.a > 0.0:
		style.border_color = stripe
		style.border_width_left = 4
		style.border_width_top = 0
		style.border_width_right = 0
		style.border_width_bottom = 0
		style.content_margin_left = 14
	card.add_theme_stylebox_override("panel", style)
	parent.add_child(card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 5)
	card.add_child(col)
	return col

func _rs_bar(parent: Control, value: float, max_value: float, colour: Color, height := 8.0) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(0, height)
	bar.show_percentage = false
	bar.max_value = maxf(max_value, 0.001)
	bar.value = value
	bar.add_theme_stylebox_override("fill", UI.plate(colour.lightened(0.15), colour.darkened(0.25), Color(0, 0, 0, 0), 0.0, Color(1, 1, 1, 0.2)))
	parent.add_child(bar)
	return bar

func _refresh_research() -> void:
	var r: Node = world.research
	# Figures (rebuilt each refresh: cheap, and they change every second).
	for child in _rs_stats.get_children():
		_rs_stats.remove_child(child)
		child.queue_free()
	_rs_stat("%d" % int(r.points), "points stored", UI.CREAM)
	_rs_stat("+%.2f a second" % r.rate, "research rate", Color("8fd18a") if r.rate > 0.5 else UI.GOLD)
	_rs_stat("%d / %d" % [r.completed_count(), r.discoveries.size()], "discoveries", UI.CREAM)
	_rs_stat("%d" % r.labs(), "schools and labs", UI.CREAM)
	_research_eras()
	_tree.queue_redraw()
	var sig := "%s|%s|%s|%d|%s" % [_rs_sel, str(r.queue), str(r.tracks), r.era, "" if _rs_sel == "" else "%d:%s" % [r.stage_of(_rs_sel), r.blocker(_rs_sel)]]
	if sig == _rs_sig:
		for live in _rs_live:
			live[1].call(live[0])
		return
	_rs_sig = sig
	_rs_live.clear()
	for box in [_rs_detail, _rs_queue, _rs_tracks]:
		for child in box.get_children():
			box.remove_child(child)
			child.queue_free()
	_research_detail()
	_research_queue()
	_research_tracks()

## The six eras as a strip, then the next era's goals as chips with bars.
func _research_eras() -> void:
	var r: Node = world.research
	for child in _rs_eras.get_children():
		_rs_eras.remove_child(child)
		child.queue_free()
	for e in range(r.eras.size()):
		var past: bool = e < r.era
		var now: bool = e == r.era
		var chip := PanelContainer.new()
		var fill := Color("173a2c") if past else (Color("343c3b") if now else Color("1d2120"))
		var edge := Color("5fd39a") if past else (UI.ministry("research") if now else Color("404948"))
		chip.add_theme_stylebox_override("panel", UI.box(fill, edge, 2 if now else 1, 3, 6.0))
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var l := _text(("✓ " if past else "") + str(r.eras[e].name), 13, UI.BRIGHT if now else (Color("b9d8b5") if past else UI.MUTED), now)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		chip.add_child(l)
		chip.tooltip_text = str(r.eras[e].desc)
		_rs_eras.add_child(chip)
	for child in _rs_goals.get_children():
		_rs_goals.remove_child(child)
		child.queue_free()
	if r.era + 1 >= r.eras.size():
		_rs_goals.add_child(_text("Your nation has reached the final era.", 13, UI.GOLD, true))
		return
	var goals := _rs_goals
	var nxt: Dictionary = r.eras[r.era + 1]
	var label := _text("Next, the %s:" % nxt.name, 13, UI.GOLD, true)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	goals.add_child(label)
	for q in r.era_requirements(r.era + 1):
		var pct: bool = q[0] == "Share of the land"
		var met: bool = q[1] >= q[2]
		var chip := PanelContainer.new()
		chip.add_theme_stylebox_override("panel", UI.box(Color("1f2322"), Color("8fd18a") if met else Color("444e4c"), 1, 3, 5.0))
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 2)
		chip.add_child(col)
		var have: String = ("%d%%" % roundi(q[1] * 100)) if pct else str(int(q[1]))
		var need: String = ("%d%%" % roundi(q[2] * 100)) if pct else str(int(q[2]))
		col.add_child(_text("%s%s  %s / %s" % ["✓ " if met else "", q[0], have, need], 12, Color("b9d8b5") if met else UI.CREAM))
		_rs_bar(col, minf(float(q[1]), float(q[2])), float(q[2]), Color("8fd18a") if met else UI.GOLD, 5.0)
		goals.add_child(chip)
	var reward := _text("Reward $%d, %d research" % [int(nxt.reward.get("money", 0)), int(nxt.reward.get("research", 0))], 12, UI.MUTED)
	reward.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	goals.add_child(reward)

func _research_detail() -> void:
	var r: Node = world.research
	if _rs_sel == "":
		var hint := _rs_card(_rs_detail)
		_rs_label(hint, "Pick a discovery in the tree.", UI.CREAM, 15)
		_rs_label(hint, "Three stages each. Points from the capital, schools, libraries, universities and tech parks feed the first project that can advance.", UI.MUTED, 13)
		return
	var key := _rs_sel
	var def: Dictionary = r.def_of(key)
	var colour: Color = BRANCH_COLOURS.get(def.branch, UI.GOLD)
	var card := _rs_card(_rs_detail, colour)
	_rs_label(card, def.name, UI.BRIGHT, 19)
	var tags := HBoxContainer.new()
	tags.add_theme_constant_override("separation", 6)
	card.add_child(tags)
	_pill(tags, r.BRANCH_NAMES[def.branch], colour)
	_pill(tags, r.eras[r.era_of(key)].name, UI.GOLD)
	_pill(tags, "%d research" % int(def.cost), Color("9aa7ab"))
	_rs_label(card, r.desc_of(key), Color("dfe6e8"), 14)
	# Requirements as ticked lines.
	if def.get("reqDiscovery") != null:
		var ok: bool = r.done(def.reqDiscovery)
		_rs_label(card, "%s  %s" % ["✓" if ok else "✗", r.def_of(def.reqDiscovery).name], Color("8fd18a") if ok else Color("e8836f"), 13)
	if def.get("reqBuilding") != null:
		var ok: bool = world.economy.owned(def.reqBuilding) > 0
		_rs_label(card, "%s  %s (for the %s)" % ["✓" if ok else "✗", world.building_defs.get(def.reqBuilding, {"name": def.reqBuilding}).name, r.stage_names(key)[1].to_lower()], Color("8fd18a") if ok else Color("e8836f"), 13)
	# The buttons come first among the card's buttons (the UI test presses the first).
	var stage: int = r.stage_of(key)
	if stage < 3:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		card.add_child(row)
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 34
		if key in r.queue:
			b.text = "Remove from queue"
			b.pressed.connect(func(): r.dequeue(key))
		else:
			b.text = "Research now" if r.queue.is_empty() else "Add to queue"
			var why: String = r.blocker(key)
			b.disabled = why != "" and not why.contains(" needs a ")
			b.tooltip_text = why
			if r.queue.size() >= r.QUEUE_MAX:
				b.disabled = true
				b.tooltip_text = "The research queue is full (%d projects). Remove a project first." % r.QUEUE_MAX
			b.pressed.connect(func(): _say(r.enqueue(key)))
		row.add_child(b)
		if key in r.queue and r.queue[0] != key:
			var front := Button.new()
			front.text = "Do this first"
			front.focus_mode = Control.FOCUS_NONE
			front.pressed.connect(func():
				r.queue.erase(key)
				r.queue.push_front(key)
				r.changed.emit())
			row.add_child(front)
		var why_now: String = r.blocker(key)
		if why_now != "":
			_rs_label(card, why_now, Color("e8a86f"), 12)
	# The three stages.
	for s in range(3):
		var cost: Dictionary = r.stage_cost(key, s)
		var done: bool = s < stage
		var current: bool = s == stage and stage < 3
		var now: bool = current and r.active_item() == key
		var sc := PanelContainer.new()
		sc.add_theme_stylebox_override("panel", UI.box(Color("173a2c") if done else (Color("343c3b") if now else Color("1f2322")), Color("5fd39a") if done else (UI.ministry("research") if now else Color("404948")), 1, 5, 7.0))
		card.add_child(sc)
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 3)
		sc.add_child(col)
		var head := HBoxContainer.new()
		col.add_child(head)
		var t := _text("%d. %s" % [s + 1, r.stage_names(key)[s]], 14, Color("b9d8b5") if done else (UI.BRIGHT if now else UI.CREAM), true)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(t)
		var state: String = "✓ done" if done else ""
		if current:
			state = r.stage_status(key)
		var state_label := _text(state, 12, Color("8fd18a") if done else UI.GOLD)
		head.add_child(state_label)
		if current:
			_rs_live.append([state_label, func(l): l.text = world.research.stage_status(key)])
		col.add_child(_text("%d research%s%s" % [int(r.stage_points(key, s)), "" if cost.is_empty() else "  +  " + cost_text(cost), "   · half the effect" if s == 1 else ("   · full effect and unlocks" if s == 2 else "")], 12, UI.MUTED))
		if current:
			var bar := _rs_bar(col, r.progress[key].work, r.stage_points(key, s), UI.GOLD, 9.0)
			_rs_live.append([bar, func(b): b.value = world.research.progress[key].work])

func _research_queue() -> void:
	var r: Node = world.research
	var card := _rs_card(_rs_queue)
	var head := HBoxContainer.new()
	card.add_child(head)
	var t := _text("Queue", 16, UI.CREAM, true)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	head.add_child(_text("%d / %d" % [r.queue.size(), r.QUEUE_MAX], 13, UI.MUTED))
	if r.queue.is_empty():
		_rs_label(card, "Nothing in development: points are piling up. Click a discovery, then Research now. Develop starts a field below.", Color("e8a86f"), 13)
	for i in range(r.queue.size()):
		var item: String = r.queue[i]
		var track: bool = item.begins_with("track:")
		var name: String = r.tracks_cfg[item.substr(6)].name if track else r.def_of(item).name
		var colour: Color = UI.GOLD if track else BRANCH_COLOURS.get(r.def_of(item).branch, UI.GOLD)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		card.add_child(row)
		var n := _text(str(i + 1), 16, colour, true)
		n.custom_minimum_size.x = 18
		row.add_child(n)
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 2)
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(col)
		col.add_child(_text(name, 14, UI.CREAM))
		var status := _text(r.status_of(item), 12, UI.MUTED)
		col.add_child(status)
		_rs_live.append([status, func(label): label.text = world.research.status_of(item)])
		if not track and r.stage_of(item) < 3:
			var bar := _rs_bar(col, r.progress[item].work, r.stage_points(item, r.stage_of(item)), colour, 5.0)
			_rs_live.append([bar, func(b):
				if world.research.stage_of(item) < 3:
					b.max_value = world.research.stage_points(item, world.research.stage_of(item))
					b.value = world.research.progress[item].work])
		var x := Button.new()
		x.text = "✕"
		x.tooltip_text = "Take it off the queue"
		x.focus_mode = Control.FOCUS_NONE
		x.pressed.connect(func(): r.dequeue(item))
		row.add_child(x)

func _research_tracks() -> void:
	var r: Node = world.research
	for key in r.tracks_cfg:
		var t: Dictionary = r.tracks_cfg[key]
		var level: int = r.tracks[key]
		var why: String = r.track_blocker(key)
		var queued: bool = ("track:" + key) in r.queue
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UI.box(Color("272c2b"), Color(UI.GOLD, 0.8) if queued else Color("444e4c"), 1, 3, 8.0))
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.tooltip_text = t.desc
		_rs_tracks.add_child(card)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		card.add_child(row)
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 3)
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(col)
		col.add_child(_text(t.name, 14, UI.CREAM, true))
		var pips := HBoxContainer.new()
		pips.add_theme_constant_override("separation", 3)
		col.add_child(pips)
		for i in range(int(t.max)):
			var pip := ColorRect.new()
			pip.custom_minimum_size = Vector2(22, 6)
			pip.color = UI.GOLD if i < level else Color(1, 1, 1, 0.12)
			pips.add_child(pip)
		col.add_child(_text("Maxed" if why == "Maxed" else (("Level %d: %d research" % [level + 1, int(r.track_cost(key))]) if why == "" else why), 11, UI.MUTED if why == "" or why == "Maxed" else Color("e8a86f")))
		var b := Button.new()
		b.text = "Queued" if queued else "Develop"
		b.focus_mode = Control.FOCUS_NONE
		b.disabled = why != "" or queued
		if not queued and r.queue.size() >= r.QUEUE_MAX:
			b.disabled = true
			b.tooltip_text = "The research queue is full (%d projects). Remove a project first." % r.QUEUE_MAX
		b.pressed.connect(func(): _say(r.enqueue("track:" + key)))
		row.add_child(b)

# ---------------------------------------------------------------- message log

## The situation report (L): what has happened to you, grouped by kind with the live attacks first
## (sitrep.gd), and, on the second tab, every message of the match, newest first, with its time.
func toggle_log() -> void:
	if _log_box == null:
		_log_box = PanelContainer.new()
		_log_box.name = "MessageLog"
		_log_box.add_theme_stylebox_override("panel", UI.plate(UI.PANEL_TOP, UI.PANEL_LOW, Color(UI.TRIM, 0.8), 6.0, UI.LIFT, UI.GOLD, 1, 10))
		_log_box.anchor_left = 0.0
		_log_box.anchor_top = 0.0
		_log_box.anchor_bottom = 1.0
		_log_box.offset_left = UI.LEFT
		_log_box.offset_top = UI.TOP
		_log_box.offset_right = UI.LEFT + 560
		_log_box.offset_bottom = -250
		add_child(_log_box)
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 8)
		_log_box.add_child(column)
		var head := _row(column, 10)
		var title := _text("Situation report", 19, UI.BRIGHT, true)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(title)
		var shut := Button.new()
		shut.text = "Close  (L)"
		shut.focus_mode = Control.FOCUS_NONE
		shut.pressed.connect(func(): _log_box.hide())
		head.add_child(shut)
		_windows.register_window(_log_box, head, "log")
		var tabs := _row(column, 6)
		for t in [["summary", "Summary"], ["all", "All messages"]]:
			var tab_button := Button.new()
			tab_button.text = t[1]
			tab_button.toggle_mode = true
			tab_button.focus_mode = Control.FOCUS_NONE
			tab_button.button_pressed = t[0] == _sitrep_view.tab
			var which: String = t[0]
			tab_button.pressed.connect(func(): set_log_tab(which))
			tabs.add_child(tab_button)
			_log_tabs[which] = tab_button
		var scroll := ScrollContainer.new()
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		column.add_child(scroll)
		_log_rows = VBoxContainer.new()
		_log_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_log_rows.add_theme_constant_override("separation", 6)
		scroll.add_child(_log_rows)
		_sitrep_view.rows = _log_rows
		_log_box.hide()
	_log_box.visible = not _log_box.visible
	if _log_box.visible:
		if world != null and world.sitrep != null:
			world.sitrep.mark_read()
		_fill_log()

func set_log_tab(tab: String) -> void:
	_sitrep_view.tab = tab
	for key in _log_tabs:
		_log_tabs[key].set_pressed_no_signal(key == tab)
	_fill_log()

func _fill_log() -> void:
	_sitrep_view.rows = _log_rows
	_sitrep_view.fill()

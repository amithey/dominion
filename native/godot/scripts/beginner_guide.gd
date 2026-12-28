extends PanelContainer
## The beginner's guide: a short card at the start of a campaign that walks a new player through the first minutes and ticks
## each step off as the game shows it done. A nation that begins as a standing country has farms and towns, so its steps
## start with what it owns; one that starts from nothing begins with its first farm. Skip it once and it never returns
## (user://beginner_guide.cfg).

const UI := preload("res://scripts/ui_theme.gd")
const FILE := "user://beginner_guide.cfg"

var world: Node
var hud: Node
var step := 0
var base := {}
var _title: Label
var _detail: Label
var _count: Label
var _action: Button
var _finished_at := -1.0
var _clock := 0.0
var steps: Array = []         # [title, words, whether it is done, what the button says, what it does]
var _asked_why := false

static func wanted() -> bool:
	var cfg := ConfigFile.new()
	return cfg.load(FILE) != OK or not bool(cfg.get_value("guide", "done", false))

static func finish() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("guide", "done", true)
	cfg.save(FILE)

func setup(w: Node, h: Node) -> void:
	world = w
	hud = h
	base = {"farm": _count_of("farm", false), "farm_built": _count_of("farm", true), "home": _homes(), "speed": w.game_speed, "level": _level(),
		"sites": _own(false), "built": _own(true)}
	steps = _first_steps() + [
		["Start a discovery", "Click Research on the left edge (Y), pick a discovery, then Develop. Discoveries make everything stronger.",
			func(): return not world.research.queue.is_empty() or world.research.progress.values().any(func(p): return int(p.stage) > 0 or float(p.points) > 0.0),
			"Open Research · Y", func(): if hud._rs == null or not hud._rs.visible: hud.toggle_research()],
		["Give your soldiers an order", "Click a squad, or drag a box round several. Six orders open at the bottom; right-click the ground to move.",
			func(): return not _chosen().is_empty(), "Show me a squad", func(): _pick_squad()],
		["Look from higher up", "Roll the mouse wheel, or use the three buttons above the small map: Battle, Region and World.",
			func(): return _level() != int(base.level), "Go up to the Region", func(): world.world_view.go_to(1)],
		["Meet your neighbours", "Click Diplomacy on the left edge (G): see who is friendly, who is cold, and what you can offer.",
			func(): return hud.side_mode == "diplomacy", "Open Diplomacy · G", func(): hud.toggle_panel("diplomacy", true)],
		["Control the pace", "Press Space to pause, + and - to change speed, or use the buttons at the top right.",
			func(): return not is_equal_approx(world.game_speed, base.speed), "Try 2× speed", func(): world.set_speed(2.0)],
	]
	mouse_filter = Control.MOUSE_FILTER_PASS
	add_theme_stylebox_override("panel", UI.plate(Color(UI.PANEL_TOP, 0.95), Color(UI.PANEL_LOW, 0.95), UI.GOLD, 10.0, UI.LIFT, Color(0, 0, 0, 0), 0, 8))
	anchor_left = 0.5
	anchor_right = 0.5
	offset_left = -165
	offset_right = 165
	offset_top = UI.TOP
	custom_minimum_size = Vector2(330, 0)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	add_child(col)
	var head := HBoxContainer.new()
	col.add_child(head)
	var tag := Label.new()
	tag.text = UI.caps("First steps")
	tag.add_theme_color_override("font_color", UI.GOLD)
	tag.add_theme_font_size_override("font_size", 13)
	tag.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(tag)
	_count = Label.new()
	_count.add_theme_font_size_override("font_size", 13)
	_count.add_theme_color_override("font_color", UI.MUTED)
	head.add_child(_count)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 18)
	_title.add_theme_color_override("font_color", UI.CREAM)
	col.add_child(_title)
	_detail = Label.new()
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.custom_minimum_size.x = 300
	_detail.add_theme_font_size_override("font_size", 14)
	_detail.add_theme_color_override("font_color", UI.TEXT)
	col.add_child(_detail)
	_action = Button.new()
	_action.custom_minimum_size.y = 34
	_action.focus_mode = Control.FOCUS_NONE
	_action.pressed.connect(_take_action)
	col.add_child(_action)
	var skip := Button.new()
	skip.text = "Skip the guide"
	skip.focus_mode = Control.FOCUS_NONE
	skip.size_flags_horizontal = Control.SIZE_SHRINK_END
	skip.pressed.connect(close)
	col.add_child(skip)
	_show()
	_position_guide()

## What comes first: a country with farms looks at what it has, one without builds a farm.
func _first_steps() -> Array:
	var finish := func():
		var sites: Array = world.buildings.filter(func(b): return b.owner == 0 and not b.built and not b.dead)
		if not sites.is_empty(): world.resume_construction(sites[-1])
	if int(base.farm) > 0:
		return [
			["See what you live on", "The strip at the top shows what you have and what comes in each second. Click any figure to see what it is made of.",
				func(): return _asked_why, "Where does my money come from?", func(): if not hud._why.visible: hud.why("money", hud._chips.money[2])],
			["Build something new", "Click Build on the left edge (B), pick a building, then a green hex of your land. A Market or a School is a good start.",
				func(): return _own(false) > int(base.sites), "Open Build · B", func(): hud.set_production_open(true)],
			["Let a worker finish it", "Workers build on their own. If the site stays empty, click a worker, then right-click the site.",
				func(): return _own(true) > int(base.built), "Send workers to it", finish],
		]
	return [
		["Open the build list", "Click Build on the left edge, or press B.", func(): return hud.prod_open or world.placing != "" or _count_of("farm", false) > base.farm,
			"Open Build · B", func(): hud.set_production_open(true)],
		["Place a Farm", "Pick Farm in the list, then click a green hex in your territory. Food keeps your people and soldiers alive.",
			func(): return _count_of("farm", false) > base.farm, "Place a Farm", func(): world.begin_placement("farm")],
		["Let a worker finish it", "Workers build on their own. If the site stays empty, click a worker, then right-click the site.",
			func(): return _count_of("farm", true) > base.farm_built, "Send workers to the Farm", finish],
		["Make room for more people", "Build a Cottage Row (or another home) so your people can grow in number.", func(): return _homes() > base.home,
			"Place Cottage Row", func(): world.begin_placement("cottage")],
	]

func _own(built_only: bool) -> int:
	return world.buildings.filter(func(b): return b.owner == 0 and not b.dead and (b.built or not built_only)).size()

func _level() -> int:
	return hud.zoom_ui.level if hud.zoom_ui != null else 0

func _chosen() -> Array:
	return hud._selected_units().filter(func(u): return float(u.dmg) > 0.0)

func _pick_squad() -> void:
	var men: Array = world.units.filter(func(u): return u.owner == 0 and not u.dead and float(u.dmg) > 0.0 and not u.get("fly", false) and not u.get("naval", false))
	if men.is_empty():
		hud.notice("You have no troops yet. A Barracks trains them.")
		return
	men.sort_custom(func(a, b): return a.node.position.distance_squared_to(world.cam_focus) < b.node.position.distance_squared_to(world.cam_focus))
	hud.zoom_ui.battle.pick(men[0])
	world.world_view.glide(men[0].node.position)

func _position_guide() -> void:
	var viewport_width := get_viewport_rect().size.x
	var left := clampf(maxf((viewport_width - size.x) * 0.5, hud._sel.get_rect().end.x + 8.0), 0.0, maxf(viewport_width - size.x, 0.0))
	position.x = left

func _count_of(key: String, built_only: bool) -> int:
	var n := 0
	for b in world.buildings:
		if b.owner == 0 and not b.dead and b.key == key and (b.built or not built_only):
			n += 1
	return n

func _homes() -> int:
	return world.buildings.filter(func(b): return b.owner == 0 and not b.dead and float(b.def.provides.get("civCap", 0)) > 0).size()

func _show() -> void:
	_action.visible = step < steps.size()
	if step >= steps.size():
		_title.text = "You are under way"
		_detail.text = "The list on the right, What needs you, says what waits for you next. Click any figure at the top to see why it is what it is."
		_count.text = ""
		return
	_title.text = steps[step][0]
	_detail.text = steps[step][1]
	_count.text = "%d / %d" % [step + 1, steps.size()]
	_action.text = steps[step][3]

## These buttons use the same commands as the normal HUD. Nothing is granted
## or completed for the player, and repeat clicks never toggle a panel shut.
func _take_action() -> void:
	if step < steps.size(): steps[step][4].call()

func close() -> void:
	finish()
	queue_free()

func _process(delta: float) -> void:
	_clock += delta
	if _clock < 0.4 or world == null:
		return
	_clock = 0.0
	_position_guide()
	_asked_why = _asked_why or (hud._why != null and hud._why.visible)
	if step < steps.size():
		if steps[step][2].call():
			step += 1
			_show()
			if step >= steps.size():
				_finished_at = Time.get_ticks_msec() / 1000.0
	elif Time.get_ticks_msec() / 1000.0 - _finished_at > 15.0:
		close()

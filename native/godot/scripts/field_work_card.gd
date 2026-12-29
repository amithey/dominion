extends PanelContainer
## The card of a field work of yours, beside the work itself (field_works.gd): what it is, who is inside, and what can be done.
const UI := preload("res://scripts/ui_theme.gd")
const Works := preload("res://scripts/field_works.gd")
const Forts := preload("res://scripts/fortifications.gd")
var world: Node
var work = null
var _title: Label
var _about: Label
var _take: Button
var _in: Button
var _out: Button

func setup(w: Node) -> void:
	world = w
	name = "FieldWorkCard"
	z_index = 12
	add_theme_stylebox_override("panel", UI.plate(UI.PANEL_TOP, UI.PANEL_LOW, UI.GOLD, 10.0, UI.LIFT, Color.TRANSPARENT, 0, 8))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	add_child(col)
	_title = Label.new()
	_title.theme_type_variation = "HeaderLabel"
	col.add_child(_title)
	_about = Label.new()
	_about.add_theme_font_size_override("font_size", 16)
	col.add_child(_about)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	col.add_child(row)
	_in = _button(row, "Send a squad in", "The nearest free squad goes inside.", _send_in)
	_out = _button(row, "Come out", "Everyone inside comes out.", func():
		world.fortifications.order_exit_all(work)
		refresh())
	_take = _button(row, "Take down", "The nearest free soldiers or workers take it down by hand. Part of its price comes back.", func():
		if world.field_works.send_for(work): open(null))
	hide()

func _button(row: Node, words: String, tip: String, act: Callable) -> Button:
	var b := Button.new()
	b.name = words.replace(" ", "")
	b.text = words
	b.tooltip_text = tip
	b.pressed.connect(act)
	row.add_child(b)
	return b

func open(which) -> void:
	work = which
	world.field_works.picked = which
	visible = which != null
	if visible: refresh()

func _send_in() -> void:
	var best = null
	var nearest := INF
	for u in world.units:
		if int(u.owner) != 0 or u.dead or u.vehicle or u.get("fly", false) or u.get("naval", false) or u.key == "worker" or u.get("stowed", false): continue
		if u.get("target") != null or u.get("enemy") != null or u.get("garrisoned_in") != null or u.get("garrison_building") != null or u.has("clearing") or u.has("convoy"): continue
		if not world.fortifications.fits(work, u): continue
		var d: float = u.node.position.distance_to(work.pos)
		if d < nearest:
			nearest = d
			best = u
	if best == null or nearest > Works.HELP: world.hud.notice("No free squad within %d m that fits inside." % int(Works.HELP))
	else: world.fortifications.order_enter([best], work)

func refresh() -> void:
	if work == null or work.get("dead", false) or int(work.owner) != 0 or world.world_view != null and world.hud.zoom_ui != null and world.hud.zoom_ui.level > 0:
		open(null)
		return
	var name_: String = Works.title(work)
	_title.text = name_.left(1).to_upper() + name_.substr(1)
	var shelter: bool = not Works.is_mine(work) and work.built and Forts.is_shelter(work.kind)
	var taken: int = world.fortifications.places_taken(work) if shelter else 0
	if Works.is_mine(work): _about.text = "%d mines left. Your own troops walk through safely." % int(work.charges)
	elif not work.built: _about.text = "Unfinished: %d%%. Right-click it with soldiers to go on." % int(work.progress * 100.0)
	elif shelter: _about.text = "Condition %d%%. %d of %d places taken." % [roundi(100.0 * work.hp / work.max_hp), taken, Forts.ROOM[work.kind]]
	else: _about.text = "Condition %d%%. Stops enemy vehicles, not yours." % roundi(100.0 * work.hp / work.max_hp)
	_in.visible = shelter and taken < int(Forts.ROOM[work.kind])
	_out.visible = taken > 0
	_take.text = "Take down · $%d back" % roundi(Works.refund(work))

func _process(_delta: float) -> void:
	if not visible: return
	refresh()
	if not visible or world.camera == null: return
	var top: Vector3 = Works.at(work) + Vector3.UP * 3.5
	if world.camera.is_position_behind(top):
		open(null)
		return
	reset_size()
	var view := get_viewport_rect().size
	var at: Vector2 = world.camera.unproject_position(top) - Vector2(size.x * 0.5, size.y + 14.0)
	position = at.clamp(Vector2(UI.LEFT, UI.TOP), (view - size - Vector2(12, 12)).max(Vector2(UI.LEFT, UI.TOP)))

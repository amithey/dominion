extends PanelContainer
## What needs you (CLARITY-2026-12-28.md): at most three things that wait for the player, the most pressing first, at the head
## of the notification dock at every zoom level. Each is a sentence that says what is wrong and why, and a button that does
## something about it. The cross puts one away for a few minutes; a click on the title folds the list.

const UI := preload("res://scripts/ui_theme.gd")
const Variants := preload("res://scripts/national_variants.gd")
const EVERY := 1.0
const MOST := 3
const QUIET := 240.0          # seconds a thing that was put away stays away

var hud: Node
var world: Node
var folded := false
var tight := false            # no room beside an open panel: only the title
var aside := false            # another card stands at the right edge, so this one lies over the land: one thing only
var items: Array = []         # everything that waits: {key, sev, icon, text, button, do}
var _shown: Array = []
var _away := {}               # key -> game time until which it is put away
var _rows: VBoxContainer
var _title: Label
var _labels := {}
var _tick := 0.0

func setup(hud_node: Node) -> void:
	hud = hud_node
	world = hud.world
	name = "NeedsYou"
	visible = false
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_stylebox_override("panel", UI.plate(Color(UI.PANEL_TOP, 0.95), Color(UI.PANEL_LOW, 0.95), UI.TRIM, 8.0, UI.LIFT, Color(0, 0, 0, 0), 0, 7))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 5)
	add_child(column)
	_title = hud._text("", 16, UI.CREAM)
	_title.add_theme_font_override("font", UI.serif())
	_title.mouse_filter = Control.MOUSE_FILTER_STOP
	_title.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_title.tooltip_text = "Click to fold or open the list"
	_title.gui_input.connect(func(event):
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			folded = not folded
			sync())
	column.add_child(_title)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 5)
	column.add_child(_rows)

func _process(delta: float) -> void:
	if world == null or world.economy == null or not world.nav_ready: return
	_tick -= delta / maxf(Engine.time_scale, 0.001)
	if _tick > 0.0: return
	_tick = EVERY
	sync()

func sync() -> void:
	items = wants().filter(func(i): return float(_away.get(i.key, -1.0)) < world.game_time)
	items.sort_custom(func(a, b): return a.sev < b.sev)
	visible = not items.is_empty() and world.game_over == "" and not hud.clear_view
	if not visible: return
	_title.text = "What needs you%s  %s" % [" · %d" % items.size() if items.size() > 1 else "", "▸" if folded or tight else "▾"]
	_rows.visible = not folded and not tight
	if folded or tight: return
	var now := items.slice(0, room())
	if now.map(func(i): return i.key) == _shown.map(func(i): return i.key):
		for i in now: _labels[i.key].text = i.text   # the same things with newer figures: the buttons stay under the mouse
		_shown = now
		return
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT): return
	_shown = now
	_labels.clear()
	for c in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	for i in now: _row(i)

## How many fit above the small map, beside the UN's invitation and the live alerts.
func room() -> int:
	var others := 0.0
	for c in get_parent().get_children():
		if c != self and c is Control and c.visible: others += c.get_combined_minimum_size().y + 6.0
	return clampi(int((get_viewport_rect().size.y - UI.TOP - UI.FOOT - others - 50.0) / 64.0), 1, 1 if aside else MOST)

func _row(item: Dictionary) -> void:
	var colour: Color = UI.BAD if item.sev < 20 else (UI.GOLD if item.sev < 50 else UI.EDGE)
	var plate := PanelContainer.new()
	plate.name = "Need_" + item.key
	var look := UI.box(Color(UI.KEY_LOW, 0.9), colour, 0, 2, 6.0)
	look.border_width_left = 4
	plate.add_theme_stylebox_override("panel", look)
	_rows.add_child(plate)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	plate.add_child(h)
	var icon: TextureRect = hud._icon(item.icon, 24)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.modulate = UI.CREAM
	h.add_child(icon)
	var words: Label = hud._text(item.text, 14, UI.CREAM)
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.custom_minimum_size.x = 120.0
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(words)
	_labels[item.key] = words
	# (the button beside the words, not under them: a row is two lines high, and the list leaves the field free)
	var b := Button.new()
	b.text = item.button
	b.name = "Do"
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(104, 28)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.add_theme_font_size_override("font_size", 14)
	b.set_meta("action_help", item.tip)
	b.tooltip_text = item.tip
	b.pressed.connect(func(): press(item.key))
	h.add_child(b)
	var shut := Button.new()
	shut.text = "×"
	shut.name = "NotNow"
	shut.flat = true
	shut.focus_mode = Control.FOCUS_NONE
	shut.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	shut.set_meta("action_help", "Not now: put this away for some minutes")
	shut.tooltip_text = "Not now: put this away for some minutes"
	shut.pressed.connect(func(): put_away(item.key))
	h.add_child(shut)

func press(key: String) -> void:
	for i in items:
		if i.key == key:
			i.do.call()
			_tick = 0.0
			return

func put_away(key: String) -> void:
	_away[key] = world.game_time + QUIET
	sync()

# ---------------------------------------------------------------- what waits

func _need(out: Array, key: String, sev: int, icon: String, text: String, button: String, action: Callable, tip: String, of_world := false) -> void:
	out.append({"world": of_world, "key": key, "sev": sev, "icon": icon, "text": text, "button": button, "do": action, "tip": tip})

func _go(at: Vector3) -> void:
	world.world_view.go_to(1 if hud.zoom_ui.level == 2 else hud.zoom_ui.level)
	world.world_view.glide(at)

func _build(key: String) -> void:
	world.begin_placement(key)

static func clock(seconds: float) -> String:
	return "%d:%02d" % [maxi(0, int(seconds)) / 60, maxi(0, int(seconds)) % 60]

## Whether the list already says what a message says: it is then not said twice (notification_dock.gd).
func says(text: String) -> bool:
	if not visible or folded or tight: return false
	for i in _shown:
		if text.begins_with(str(i.text).get_slice(". ", 0)): return true
	return false

## Everything that waits for the player now, in no order. Below 20 it cannot wait, below 50 it should not.
func wants() -> Array:
	var out: Array = []
	if hud.zoom_ui == null or not hud.zoom_ui.made(): return out
	_dangers(out)
	_quarrels(out)
	_peace(out)
	_abroad(out)
	_economy(out)
	_people(out)
	_ai(out)
	return out

func _dangers(out: Array) -> void:
	var s: RefCounted = world.standoffs
	if not s.crisis.is_empty() and int(s.crisis.to) == 0:
		var from: int = int(s.crisis.from)
		_need(out, "crisis", 1, "crisis", "%s demands an answer. In %s it decides for itself." % [world.diplomacy.name_of(from), clock(float(s.crisis.until) - world.game_time)],
			"See the demand", func(): _dossier(from, "force"), "Their demand, and what you can answer", true)
	if world.towns.enabled():
		for b in world.towns.halls():
			var siege: Dictionary = world.towns.taking(b)
			if b.owner != 0 or siege.is_empty(): continue
			_need(out, "town", 2, "town", "%s is taking %s. It falls in %s unless your troops stand there." % [world.diplomacy.name_of(int(siege.by)), world.towns.name_of(b), clock(siege.left)],
				"Go there", func(): _go(b.root.position), "Move the camera to the town")
			break
	for u in world.units:
		if u.owner == 0 and not u.dead and u.dmg > 0.0 and world.soldiers != null and world.soldiers.pinned(u):
			_need(out, "pinned", 12, "suppress", "%s cannot move under enemy fire." % world.drills.call_sign(u), "Go there", func(): _go(u.node.position), "Then smoke, cover or a retreat")
			break
	if world.politics.enabled:
		var g: Dictionary = world.politics.state[0]
		if float(g.plot) > 45.0: _need(out, "coup", 6, "cabinet", "Officers talk of a coup. The army is not content with you.", "See who is angry", func(): hud.why("approval"), "The groups that hold up your government", true)
		elif world.politics.regime(0) != "autocracy" and float(g.next_vote) - world.game_time < 240.0 and world.politics.vote_share(0) < 50.0:
			_need(out, "election", 24, "election", "Election in %s. Only %d%% would vote for you." % [clock(float(g.next_vote) - world.game_time), roundi(world.politics.vote_share(0))],
				"Win over a group", func(): _government("power"), "The government's desk")
		var angry: Array = world.politics.BLOCS.keys().filter(func(b): return float(g.mood[b]) < world.politics.ANGRY)
		if not angry.is_empty() and float(g.plot) <= 45.0:
			var who: Array = world.politics.BLOCS[angry[0]]
			_need(out, "bloc", 40, "capital", "%s: angry with the government. They want %s." % [who[0], str(who[1]).to_lower()], "See what helps", func(): _government("power"), who[3])

func _government(page: String) -> void:
	hud.close_windows()
	world.world_view.go_to(2)
	hud.zoom_ui.state.page = page

func _dossier(id: int, which: String) -> void:
	hud.close_windows()
	world.world_view.go_to(2)
	hud.zoom_ui.state._open(id, which)

func _quarrels(out: Array) -> void:
	var q = world.disputes
	if q == null: return
	var worst := 0
	for i in range(1, world.diplomacy.n):
		if world.diplomacy.defeated(i) or world.diplomacy.at_war(0, i) or world.standoffs.involves(i): continue
		if q.heat(0, i) >= q.TENSE and (worst == 0 or q.heat(0, i) > q.heat(0, worst)): worst = i
	if worst == 0: return
	var name: String = world.diplomacy.name_of(worst)
	var close: bool = q.heat(0, worst) >= q.WAR
	_need(out, "quarrel%d" % worst, 8 if close else 30, "talk", "%s %s. %s" % [name, "is close to war with you" if close else "is angry with you", q.why(0, worst)],
		"Talk to them", func(): hud.open_diplomatic_contact(worst), "Talks and concessions cool a quarrel")

## Peacetime work (peace_missions.gd, blocs.gd, accords.gd): one line for each kind of thing at most.
func _peace(out: Array) -> void:
	var m = world.missions
	if m == null or not m.enabled(): return
	for c in m.running():
		if int(c.here) >= m.need(c): continue
		_need(out, "mission%d" % int(c.id), 18, m.KINDS[c.kind][4], "%s: %d of %d units there, %s left." % [m.title(c), int(c.here), m.need(c), clock(m.seconds_left(c))], "Send troops", func(): hud._say(m.send(c)), "The nearest units that are free")
		break
	for c in m.open_calls():
		_need(out, "call%d" % int(c.id), 34, m.KINDS[c.kind][4], "%s. They ask for help (%s)." % [m.title(c), clock(m.seconds_left(c))], "See the call", open_peace.bind("peace"), m.KINDS[c.kind][5])
		break
	if not world.blocs.meeting.is_empty():
		_need(out, "meeting", 28, "diplomacy", "The %s meets. Vote within %s." % [world.blocs.by_id(int(world.blocs.meeting.bloc)).get("name", "bloc"), clock(float(world.blocs.meeting.until) - world.game_time)], "Vote", open_peace.bind("blocs"), "What your bloc decides together")
	var talk: Dictionary = world.accords.conference
	if not talk.is_empty() and int(talk.mine) < 0:
		_need(out, "conference", 29, "un", "A conference on the %s closes in %s. Will you sign?" % [world.accords.TREATIES[talk.key].name, clock(float(talk.until) - world.game_time)], "See the treaty", open_peace.bind("peace"), "What it forbids and what it gives")

func open_peace(tab: String) -> void:
	hud.toggle_panel("diplomacy", true)
	hud._panels.diplomacy_tab = tab
	hud.refresh_side()

## What waits beyond the borders: it had a bar of its own at the foot of the world level, which said half of this list again.
func _abroad(out: Array) -> void:
	var s: RefCounted = world.standoffs
	var name := func(id: int) -> String: return world.diplomacy.name_of(id)
	if not s.crisis.is_empty() and int(s.crisis.from) == 0:
		var other: int = int(s.crisis.to)
		_need(out, "my_crisis", 20, "crisis", "Your crisis with %s: %s left." % [name.call(other), clock(float(s.crisis.until) - world.game_time)], "See it", func(): _dossier(other, "force"), "Gather friends and proof before the time is up")
	for l in s.red_lines:
		if int(l.by) != 0 or not l.get("crossed", false): continue
		_need(out, "red_line", 4, "crisis", "%s crossed your red line. Answer in %s, or your word is worth less." % [name.call(int(l.on)), clock(float(l.deadline) - world.game_time)], "Answer", func(): _dossier(int(l.on), "force"), "By a crisis or by force", true)
		break
	if world.cells != null:
		for g in world.cells.groups:
			if int(g.host) != 0: continue
			_need(out, "cell", 16, "secrets", "%s hides in your country." % ("The " + str(g.name).trim_prefix("the ")), "Hunt them $%d" % int(world.cells.HUNT_COST), func(): world.world_view._say(world.cells.hunt(g)), "Before they strike", true)
			break
	if world.reach != null:
		for b in world.reach.blockades:
			if b.on != 0: continue
			_need(out, "blockade", 7, "base", "%s closes your sea: %d%% of your trade is stopped." % [name.call(int(b.by)), roundi(b.strength * 100.0)], "Answer", func(): _dossier(int(b.by), "force"), "Drive its ships off, or give way", true)
			break
		for b in world.reach.bases:
			if b.owner != 0 or float(b.warned) <= 0.0: continue
			_need(out, "base", 28, "base", "%s must close in %s." % [b.name, clock(float(b.warned) - world.game_time)], "See why", func(): _dossier(int(b.host), "talk"), "Mend relations to keep it")
			break
	if world.operations != null:
		for o in world.operations.list:
			if int(o.on) != 0 and int(o.by) != 0: continue
			var foe: int = int(o.on) if int(o.by) == 0 else int(o.by)
			_need(out, "operation%d" % int(o.id), 32 if int(o.by) == 0 else 9, "demand", world.operations.line(o), "See it", func(): _dossier(foe, "talk"), "One aim, short of war", int(o.by) != 0)
			break
	if world.rings != null and not world.rings.evidence.is_empty():
		var e: Dictionary = world.rings.evidence[-1]
		_need(out, "evidence", 48, "secrets", "You hold evidence on %s." % name.call(int(e.on)), "Use it", func(): hud.open_intel(int(e.on)), str(e.what).capitalize())

func _economy(out: Array) -> void:
	var e: Node = world.economy
	var food: float = e.rates.get("food", 0.0)
	if food < -0.05 and e.res.food / -food < 240.0:
		_need(out, "food", 5 if e.res.food < 1.0 else 15, "food", "People are hungry and leave. Your farms feed fewer than you have." if e.res.food < 1.0 else "Food runs out in %s. Your people and soldiers eat more than your farms give." % clock(e.res.food / -food),
			"Build a Farm", func(): _build("farm"), "Then click a green hex of your land")
	var money: float = preload("res://scripts/budget.gd").net(world)
	if money < -0.05 and e.res.money / -money < 240.0:
		_need(out, "money", 14, "money", "The money runs out in %s. You spend more than you earn." % clock(e.res.money / -money), "Open the budget", func(): hud.open_works("budget"), "What comes in, what goes out, and what you can change")
	if e.cold: _need(out, "gas", 10, "gas", "Homes are cold. It is winter and you have no gas.", "Buy gas", func(): hud.toggle_panel("market", true), "The world market")
	for b in world.buildings:
		if b.owner != 0 or b.dead or not b.built or b.get("supplied", true) or b.def.get("settlement") == null or b.has("holder"): continue
		_need(out, "supply", 22, "supply", "%s gets no supplies, so nothing works there. No open road joins it to the capital." % world.towns.name_of(b), "Build a road", func(): world.begin_transport("road"), "Click a hex beside the town, then the capital")
		break
	_electricity(out)
	var idle: int = hud.idle_workers().size()
	if idle > 0: _need(out, "workers", 45, "idle", "%s nothing to do." % ("One worker has" if idle == 1 else "%d workers have" % idle), "Put them to work", func(): hud.put_idle_to_work(), "Send them to an unfinished building, or choose a new one")
	if e.pop_used >= e.pop_cap: _need(out, "army", 60, "army", "You cannot train more troops: all %d places are taken." % e.pop_cap, "Build housing", func(): _build("housing"), "A Housing Block gives room for more units")

## Towns without a power line, and a grid that is asked for more than it has (power_grid.gd).
func _electricity(out: Array) -> void:
	var grid: Node = world.power_grid
	if grid == null or not grid.enabled(): return
	for h in world.towns.halls(0):
		var state: String = grid.state(h)
		if not h.built or state not in ["dark", "site"] or h.has("holder"): continue
		var name: String = world.towns.name_of(h)
		var text: String = "%s is dark. Without electricity its shops, schools and factories stand still." % name if h.key != "villageCenter" else "%s has no electricity, and works at half." % name
		if state == "site": text = "%s lives on the builders' generators. They leave in %s." % [name, clock(grid.GRACE - world.game_time + float(h.power_since))]
		var o: Dictionary = grid.offer(h)
		if o.route.is_empty(): _need(out, "power", 20 if state == "dark" else 34, "electricity", text, "Go there", func(): _go(h.root.position), "No other town of yours makes power: build a power station in this one")
		else: _need(out, "power", 20 if state == "dark" else 34, "electricity", text, "Power line · $%d" % int(o.cost.money), func(): hud._say(grid.connect_town(h)), "Builds a line to the nearest place with power")
		return
	for net in grid.nets.get(0, []):
		if net.dark or net.share >= 1.0: continue
		if grid.dry_tanks:
			_need(out, "power", 21, "electricity", "Your power stations have no fuel, and there is no money to buy it.", "Open the budget", func(): hud.open_works("budget"), "What comes in and what goes out")
		elif preload("res://scripts/progression.gd").building_blocked(world, 0, "powerPlant") == "":
			_need(out, "power", 21, "electricity", "Not enough electricity: %d MW made, %d needed. Districts take turns in the dark." % [int(net.supply), int(net.demand)], "Build a Power Plant", func(): _build("powerPlant"), "In any town that a power line joins to the others")
		return

func _people(out: Array) -> void:
	var e: Node = world.economy
	var r: Node = world.research
	if e.happiness < 45.0: _need(out, "happiness", 26, "happiness", "Your people are unhappy (%d%%), and some are leaving." % roundi(e.happiness), "Why?", func(): hud.why("happiness", hud._extra.happiness[1]), "What makes them unhappy")
	elif e.civilians >= e.civ_cap - 1.0: _need(out, "homes", 55, "citizens", "Every home is full, so your people cannot grow in number.", "Build homes", func(): _build("cottage"), "More people pay more taxes")
	if r != null and r.queue.is_empty() and r.discoveries.keys().any(func(k): return r.available(k)):
		_need(out, "research", 35, "research", "No research is running." + (" %d points wait." % int(r.points) if r.points >= 2.0 else " Your schools work for nothing."), "Pick a discovery", func(): hud._why.figures.open_research(), "Research (Y)")

## Artificial intelligence (ai_effects.gd): the first step, the main effort, and a weapon that can have it.
func _ai(out: Array) -> void:
	var a = world.directorate
	if a == null or world.research == null or not hud.openings.open("ai") or a.AIData.ceiling(world, 0) <= 0: return
	var step: Dictionary = a.effects.next_step()
	if a.level(0) >= 1 and not a.effects.focus.has(0):
		_need(out, "ai_focus", 52, "research", "Your AI works. Choose what it should help most: army, foreign policy, politics, science or weapons.", "Choose", open_ai, "The AI page of Defence")
	elif step.has("key"):
		_need(out, "ai_weapon", 53, "research", "You have enough AI systems. %s" % step.text, step.button, func(): hud._say(step.do.call()), "It works in the ones you have and the ones you will train")
	elif a.level(0) < 1 and step.has("button") and (not step.has("research") or world.research.available(step.research)):
		_need(out, "ai_start", 54, "research", "AI can help your army, diplomacy, politics and science. %s" % step.text, step.button, func():
			var said = step.do.call()
			if said != "": hud._say(said), "The first step to artificial intelligence")

func open_ai() -> void:
	hud.toggle_panel("defence", true)
	hud._panels.defence_tab = "ai"
	world.directorate.ui_tab = "overview"
	hud.refresh_side()

extends RefCounted
## Two other ways to play a match, chosen under Rules on the New Game screen (match_config "style"):
##
##   Defence     time to dig in, then ten growing waves against your capital. Hold it to win.
##   Front line  the land between you and one rival is a chain of sectors. Troops take only the
##               sector at the front, so the line moves; whoever holds them all wins.
##
## In both the first rival is the enemy, at war with you from the start, and this script commands its
## attacks (ai.gd does the rest: its economy, its training, its defence at home). The other nations
## keep to themselves, and the slow paths to victory (victory.gd) do not run.

const TICK := 0.5
const MODES := ["defence", "frontline"]
# Tuned from whole matches: native/BALANCE-2026-12-25.md.
const ENEMY_STRENGTH := {"easy": 0.65, "normal": 1.0, "hard": 1.3}

# Defence.
const WAVES := 10
const PREPARE := 150.0
const REST := 60.0           # after a wave is beaten
const WAVE_LIMIT := 180.0    # the next one comes anyway
const WAVE_POINTS := [4.0, 3.3]    # the price of a wave: so much, and so much more for each one (FORCES)
const WAVE_PAY := [700, 180]       # dollars for beating a wave, on the same plan
const LAST_LIMIT := 300.0
const WAVE_CAP := 36
const SPAWN_AT := [105.0, 90.0, 125.0, 75.0, 150.0]
# What a wave is made of: [unit, its price in wave points, the first wave it appears in, how common it is].
const FORCES := [["soldier", 1.0, 1, 6], ["rocketSoldier", 1.5, 2, 3], ["machineGunTeam", 1.5, 2, 2], ["apc", 3.0, 3, 2],
	["ifv", 3.5, 4, 2], ["tank", 5.0, 4, 3], ["mortarTeam", 2.5, 5, 1], ["artillery", 5.0, 7, 1], ["mlrs", 6.0, 8, 1]]

# Front line.
const SECTORS := 7
const HOLD_RADIUS := 26.0
const TAKE := 40.0           # seconds for a lone squad to take a sector
# You start with tanks, guns and bombers. The enemy starts dug in on its own sectors, with something against each of
# them: without this the line fell in three minutes on every level.
const GARRISON := [
	["soldier", "rocketSoldier", "tank", "machineGunTeam", "aaVehicle", "soldier", "rocketSoldier", "soldier", "ifv", "mortarTeam"],
	["soldier", "tank", "rocketSoldier", "samLauncher", "machineGunTeam", "ifv", "soldier", "rocketSoldier", "tank", "soldier"],
	["rocketSoldier", "tank", "samLauncher", "artillery", "soldier", "tank", "aaVehicle", "machineGunTeam", "soldier", "rocketSoldier"]]
const GARRISON_SIZE := 5     # of those, times the enemy's strength
const RESERVES := 5          # soldiers who come up at once, with a tank, for a side that has lost a sector
const LULL := 90.0           # after a sector has changed hands both sides dig in: no other can be taken so long
const PUSH_EVERY := 80.0
const PUSH_SIZE := 4.0        # who goes with the first push, times the enemy's strength
const PUSH_GROWS := 0.8      # and how many more with each minute played
const RELIEF_EVERY := 90.0
const RELIEF_CAP := 45       # no more reinforcements for a side with this many units
const HOME_GUARD := 3
const SECTOR_INCOME := 1.2   # dollars a second for each sector held

const OURS := Color("5fd08a")
const THEIRS := Color("f0604a")
const NOBODY := Color("e8d9a8")

var w: Node
var style := "standard"
var enemy := -1
var _t := 0.0
# Defence.
var wave := 0
var countdown := PREPARE
var fighting := 0.0          # seconds since the wave landed, 0 between waves
var origins: Array = []      # where they come from
# Front line.
var sectors: Array = []      # {"at": Vector3, "side": Vector3, "owner": 0 / enemy / -1, "progress": 0..1, "by": owner, "contested": bool}
var push_in := PUSH_EVERY
var lull := 0.0
var relief_in := RELIEF_EVERY
# What is shown.
var _panel: PanelContainer
var _title: Label
var _line: Label
var _go: Button
var _row: HBoxContainer
var _pips: Array = []
var _mesh: ImmediateMesh
var _instance: MeshInstance3D
var _labels: Array = []

func _init(world: Node) -> void:
	w = world

func active() -> bool:
	return style in MODES

func strength() -> float:
	return float(ENEMY_STRENGTH.get(w.match_difficulty, 1.0))

## Sets the match's mode up. Called at the start of a match, and by restore().
func begin(fresh := true) -> void:
	clear()
	style = str(w.match_config.get("style", "standard"))
	if not active() or w.ai.nations.is_empty():
		style = "standard"
		return
	enemy = int(w.ai.nations[0].id)
	if not fresh:
		return
	if style == "defence":
		origins = _find_origins()
		w.economy.refund({"money": 3000, "iron": 300})
	else:
		_lay_sectors()
		_man_sectors()
	if (style == "defence" and origins.is_empty()) or (style == "frontline" and sectors.is_empty()):
		var why := "No land route reaches your capital here" if style == "defence" else "No land route joins you to a rival here"
		w.hud.notice("%s: this match follows the standard rules." % why)
		w.match_config.style = "standard"
		style = "standard"
		return
	w.diplomacy.declare_war(enemy, 0)
	if style == "defence":
		w.hud.notice("Defence: %s is coming for your capital. Dig in: hold through %d waves to win." % [w.diplomacy.name_of(enemy), WAVES], _hq(0))
	else:
		w.hud.notice("Front line: take the sectors between you and %s, one after another. Hold all %d to win." % [w.diplomacy.name_of(enemy), sectors.size()], sectors[next_for(0)].at)
	_refresh()

func clear() -> void:
	style = "standard"
	enemy = -1
	_t = 0.0
	wave = 0
	countdown = PREPARE
	fighting = 0.0
	origins = []
	sectors = []
	push_in = PUSH_EVERY
	lull = 0.0
	relief_in = RELIEF_EVERY
	_pips = []
	_labels = []
	if _panel != null and is_instance_valid(_panel):
		_panel.queue_free()
	_panel = null
	if _instance != null and is_instance_valid(_instance):
		_instance.queue_free()
	_instance = null

func update(delta: float) -> void:
	if not active() or w.match_stopped():
		return
	_t += delta
	if _t < TICK:
		return
	var dt := _t
	_t = 0.0
	if w.game_over == "":
		if w.diplomacy.defeated(enemy):
			_win("VICTORY", "%s has fallen: the attacks are over." % w.diplomacy.name_of(enemy))
			return
		if not w.diplomacy.at_war(enemy, 0):
			w.diplomacy.declare_war(enemy, 0)   # there is no separate peace in these matches
		if style == "defence":
			_defence(dt)
		else:
			_front(dt)
	_refresh()

func _win(title: String, text: String) -> void:
	w.game_over = "victory" if title == "VICTORY" else "defeat"
	w.hud.show_end(title, text)

func _hq(owner: int) -> Vector3:
	var home = w.ai.hq(owner)
	return home.root.position if home != null else Vector3.INF

static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

static func _compass(d: Vector3) -> String:
	return ["east", "south-east", "south", "south-west", "west", "north-west", "north", "north-east"][posmod(roundi(atan2(d.z, d.x) / (PI / 4.0)), 8)]

func _ground(owner: int) -> Array:
	return w.units.filter(func(u): return not u.dead and int(u.owner) == owner and u.dmg > 0.0 and not u.get("fly", false) and not u.get("naval", false) and not u.get("stowed", false) and not u.has("captive") and not u.has("casualty"))

# ---------------------------------------------------------------- defence

## Up to three places on land round your capital that an army can walk in from.
func _find_origins() -> Array:
	var out: Array = []
	var home := _hq(0)
	if not home.is_finite():
		return out
	for reach in SPAWN_AT:
		for i in range(16):
			var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 16.0)
			var p: Vector3 = home + way * reach
			if not w.open_ground(p) or out.any(func(o): return _flat(o, p) < reach * 0.9):
				continue
			if w.buildings.any(func(b): return not b.dead and _flat(b.root.position, p) < 30.0):
				continue
			var path: PackedVector3Array = w.path_between(p, home)
			if path.is_empty() or _flat(path[path.size() - 1], home) > 30.0:
				continue
			p.y = w.height_at(p.x, p.z)
			out.append(p)
			if out.size() == 3:
				return out
	return out

## Waves come from one side at first, from all of them later.
func sides(number: int) -> Array:
	if number >= 7:
		return origins
	if number >= 4 and origins.size() > 1:
		return [origins[(number - 1) % origins.size()], origins[number % origins.size()]]
	return [origins[(number - 1) % origins.size()]]

func alive() -> Array:
	return w.units.filter(func(u): return not u.dead and u.has("wave") and not u.get("stowed", false))

func call_wave() -> void:
	if style == "defence" and fighting <= 0.0 and wave < WAVES:
		countdown = 0.0

func _defence(dt: float) -> void:
	if fighting > 0.0:
		fighting += dt
		var left := alive()
		if left.is_empty():
			fighting = 0.0
			countdown = REST
			var pay := {"money": WAVE_PAY[0] + WAVE_PAY[1] * wave, "iron": 40 + 10 * wave}
			w.economy.refund(pay)
			if wave >= WAVES:
				_win("VICTORY", "Your capital stood through every wave.")
				return
			w.hud.notice("Wave %d beaten: $%d and %d iron. The next comes from the %s." % [wave, pay.money, pay.iron, _from(wave + 1)], _hq(0))
		elif fighting > (LAST_LIMIT if wave >= WAVES else WAVE_LIMIT):
			if wave >= WAVES:
				_win("VICTORY", "Your capital stood through every wave.")
				return
			_launch()
		else:
			for u in left:
				if u.target == null and u.enemy == null:
					w.order_move([u], _hq(0), true)
		return
	countdown -= dt
	if countdown <= 0.0:
		_launch()

func _from(number: int) -> String:
	var home := _hq(0)
	var names: Array = []
	for o in sides(number):
		var name := _compass(o - home)
		if name not in names:
			names.append(name)
	return " and the ".join(names)

## What wave `number` holds, as unit keys.
func force(number: int) -> Array:
	var points := (WAVE_POINTS[0] + WAVE_POINTS[1] * number) * strength()
	var pool: Array = []
	for f in FORCES:
		if number >= int(f[2]) and w.unit_defs.has(f[0]) and w.unit_allowed(enemy, f[0]):
			for i in range(int(f[3])):
				pool.append(f)
	var out: Array = []
	while points > 0.0 and out.size() < WAVE_CAP and not pool.is_empty():
		var f: Array = pool[randi() % pool.size()]
		out.append(f[0])
		points -= float(f[1])
	return out

func _launch() -> void:
	wave += 1
	fighting = 0.01
	var from := sides(wave)
	var squads := {}
	var keys := force(wave)
	for i in range(keys.size()):
		var side: int = i % from.size()
		var row: Array = squads.get_or_add(side, [])
		var spot: Vector3 = _free_spot(from[side], row.size())
		var u: Dictionary = w.spawn_unit(keys[i], spot, enemy)
		u.wave = wave
		row.append(u)
	for side in squads:
		w.order_move(squads[side], _hq(0), true)
	w.hud.notice("Wave %d of %d: %d units from the %s." % [wave, WAVES, keys.size(), _from(wave)], from[0])

func _free_spot(at: Vector3, index: int) -> Vector3:
	for k in range(index, index + 40):
		var p := at + Vector3(sin(k * 2.4), 0, cos(k * 2.4)) * 3.2 * sqrt(k)
		if w.open_ground(p):
			return p
	return at

# ---------------------------------------------------------------- the front line

func _lay_sectors() -> void:
	# The nearest rival that can be reached over land is the enemy.
	var home := _hq(0)
	var best := PackedVector3Array()
	var shortest := INF
	for n in w.ai.nations:
		var there := _hq(int(n.id))
		if not home.is_finite() or not there.is_finite():
			continue
		var path: PackedVector3Array = w.path_between(home, there)
		if path.is_empty() or _flat(path[path.size() - 1], there) > 30.0:
			continue
		var whole := PackedVector3Array([home])
		whole.append_array(path)
		var long := _length(whole)
		if long < shortest:
			shortest = long
			best = whole
			enemy = int(n.id)
	if best.is_empty():
		return
	for i in range(SECTORS):
		var a := _along(best, shortest * (i + 1.0) / (SECTORS + 1.0))
		var ahead := _along(best, shortest * (i + 1.0) / (SECTORS + 1.0) + 20.0) - _along(best, shortest * (i + 1.0) / (SECTORS + 1.0) - 20.0)
		ahead.y = 0.0
		ahead = ahead.normalized() if ahead.length() > 0.1 else (_hq(enemy) - home).normalized()
		a.y = w.height_at(a.x, a.z)
		var half := SECTORS / 2
		sectors.append({"at": a, "side": Vector3(-ahead.z, 0, ahead.x), "owner": 0 if i < half else (enemy if i > half else -1), "progress": 0.0, "by": -1, "contested": false})

func _man_sectors() -> void:
	var line := 0
	for s in sectors:
		if int(s.owner) != enemy: continue
		var keys: Array = GARRISON[line % GARRISON.size()].slice(0, clampi(roundi(GARRISON_SIZE * strength()), 3, 10))
		for i in range(keys.size()):
			w.spawn_unit(keys[i] if w.unit_defs.has(keys[i]) and w.unit_allowed(enemy, keys[i]) else "soldier", _free_spot(s.at, i), enemy)
		line += 1

static func _length(path: PackedVector3Array) -> float:
	var sum := 0.0
	for i in range(path.size() - 1):
		sum += _flat(path[i], path[i + 1])
	return sum

static func _along(path: PackedVector3Array, distance: float) -> Vector3:
	var left := distance
	for i in range(path.size() - 1):
		var step := _flat(path[i], path[i + 1])
		if left <= step and step > 0.0:
			return path[i].lerp(path[i + 1], maxf(left, 0.0) / step)
		left -= step
	return path[path.size() - 1]

func held(owner: int) -> int:
	return sectors.filter(func(s): return int(s.owner) == owner).size()

## The sector `owner` must take next: only the first beyond its own line. -1: it holds them all.
func next_for(owner: int) -> int:
	if owner == 0:
		for i in range(sectors.size()):
			if int(sectors[i].owner) != 0:
				return i
	else:
		for i in range(sectors.size() - 1, -1, -1):
			if int(sectors[i].owner) != owner:
				return i
	return -1

func _front(dt: float) -> void:
	var mine := _ground(0)
	var theirs := _ground(enemy)
	var ours_next := next_for(0)
	var theirs_next := next_for(enemy)
	lull = maxf(0.0, lull - dt)
	for i in range(sectors.size()):
		var s: Dictionary = sectors[i]
		s.contested = false
		if i != ours_next and i != theirs_next:
			s.progress = 0.0
			continue
		var a: int = mine.filter(func(u): return _flat(u.node.position, s.at) < HOLD_RADIUS).size()
		var b: int = theirs.filter(func(u): return _flat(u.node.position, s.at) < HOLD_RADIUS).size()
		s.contested = a > 0 and b > 0
		if s.contested or lull > 0.0:
			continue   # both are there: it is settled by fighting
		var by := 0 if a > 0 else (enemy if b > 0 else -1)
		if by < 0 or by == int(s.owner) or (by == 0 and i != ours_next) or (by == enemy and i != theirs_next):
			s.progress = maxf(0.0, s.progress - dt / TAKE)
			continue
		if int(s.by) != by:
			s.by = by
			s.progress = 0.0
		s.progress += dt / TAKE * clampf(sqrt(maxi(a, b) / 3.0), 0.6, 2.0)
		if s.progress >= 1.0:
			_take(i, by)
			if w.game_over != "":
				return
			break   # the line moved: the rest is judged against the new one
	var pay := held(0) * SECTOR_INCOME * dt
	w.economy.res.money += pay
	var n := _nation()
	if not n.is_empty():
		n.money += held(enemy) * SECTOR_INCOME * dt * strength()
	push_in -= dt
	if push_in <= 0.0:
		push_in = PUSH_EVERY / strength() * randf_range(0.8, 1.2)
		push()
	relief_in -= dt
	if relief_in <= 0.0:
		relief_in = RELIEF_EVERY
		relieve(0)
		relieve(enemy)

func _nation() -> Dictionary:
	for n in w.ai.nations:
		if int(n.id) == enemy:
			return n
	return {}

func _take(i: int, by: int) -> void:
	var s: Dictionary = sectors[i]
	var lost := by != 0 and int(s.owner) == 0
	var loser := int(s.owner)
	s.owner = by
	s.progress = 0.0
	s.by = -1
	lull = LULL
	if held(0) == sectors.size():
		_win("VICTORY", "Your line reached %s: every sector is yours." % w.diplomacy.name_of(enemy))
	elif held(enemy) == sectors.size():
		_win("DEFEAT", "%s broke through your whole line." % w.diplomacy.name_of(enemy))
	elif by == 0:
		w.economy.refund({"money": 250})
		w.hud.notice("Sector %d taken: the line moves forward. $250 found there." % (i + 1), s.at)
	else:
		w.hud.notice("%s took sector %d%s" % [w.diplomacy.name_of(enemy), i + 1, " from you: the line falls back." if lost else "."], s.at)
	if w.game_over == "" and loser >= 0:
		_send_up(loser, RESERVES if loser == 0 else roundi(RESERVES * strength()))
		var post := next_for(enemy if loser == 0 else 0)   # the loser's sector nearest the front
		if post >= 0 and int(sectors[post].owner) == loser and w.unit_allowed(loser, "tank"): w.spawn_unit("tank", _free_spot(sectors[post].at, 8), loser)

## The enemy goes for its next sector with all it can spare. Returns who went.
func push() -> Array:
	var goal := next_for(enemy)
	if goal < 0:
		return []
	var home := _hq(enemy)
	var army := _ground(enemy).filter(func(u): return w.ai.available(u) and u.enemy == null and u.get("garrison_building") == null)
	army.sort_custom(func(a, b): return _flat(a.node.position, home) > _flat(b.node.position, home))
	army = army.slice(0, mini(maxi(0, army.size() - HOME_GUARD), roundi((PUSH_SIZE + PUSH_GROWS * w.game_time / 60.0) * strength())))
	if army.size() >= 2:
		w.order_move(army, sectors[goal].at, true)
	return army

## A squad joins `owner`'s last sector: larger for the side that holds less, so a lost battle is not a lost match.
func relieve(owner: int) -> void:
	if w.units.filter(func(u): return not u.dead and int(u.owner) == owner).size() >= RELIEF_CAP:
		return
	var squad := 3 + (2 if held(owner) < sectors.size() / 2 else 0)
	if owner == enemy: squad = roundi(squad * strength())
	_send_up(owner, squad)

## `squad` soldiers appear at the sector of `owner` nearest the front.
func _send_up(owner: int, squad: int) -> void:
	var last := -1
	for i in range(sectors.size()):
		if int(sectors[i].owner) == owner and (owner == 0 or last < 0):
			last = i
	var at: Vector3 = sectors[last].at if last >= 0 else _hq(owner) + Vector3(14, 0, 14)
	for i in range(squad):
		w.spawn_unit("rocketSoldier" if i % 3 == 2 and w.unit_allowed(owner, "rocketSoldier") else "soldier", _free_spot(at, i), owner)
	if owner == 0:
		w.hud.notice("%d soldiers reached your front line." % squad, at)

# ---------------------------------------------------------------- what the player sees

func headline() -> String:
	if style == "defence":
		if fighting > 0.0:
			return "WAVE %d OF %d" % [wave, WAVES]
		return "WAVE %d OF %d IN %d:%02d" % [wave + 1, WAVES, int(ceilf(countdown)) / 60, int(ceilf(countdown)) % 60]
	return "FRONT LINE   %d : %d" % [held(0), held(enemy)]

func detail() -> String:
	if style == "defence":
		if fighting > 0.0:
			var n := alive().size()
			return "%d attacker%s left" % [n, "" if n == 1 else "s"]
		return "They come from the %s" % _from(wave + 1)
	if lull > 0.0: return "The line is settling: %d s" % ceili(lull)
	for i in [next_for(0), next_for(enemy)]:
		if i >= 0:
			var s: Dictionary = sectors[i]
			if s.contested:
				return "Sector %d is contested" % (i + 1)
			if s.progress > 0.0:
				return "%s taking sector %d: %d%%" % ["You are" if int(s.by) == 0 else w.diplomacy.name_of(enemy) + " is", i + 1, int(s.progress * 100.0)]
	var goal := next_for(0)
	return "Next to take: sector %d" % (goal + 1) if goal >= 0 else ""

func colour(owner: int) -> Color:
	return OURS if owner == 0 else (THEIRS if owner == enemy else NOBODY)

func _build_panel() -> void:
	const UI := preload("res://scripts/ui_theme.gd")
	_panel = PanelContainer.new()
	_panel.name = "GameMode"
	_panel.add_theme_stylebox_override("panel", UI.box(Color(UI.BG, 0.9), Color(UI.GOLD, 0.6), 1, 5, 10.0))
	_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	w.hud.add_child(_panel)
	w.hud.move_child(_panel, 0)   # beneath every window
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 3)
	_panel.add_child(col)
	_title = Label.new()
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 16)
	_title.add_theme_color_override("font_color", UI.CREAM)
	col.add_child(_title)
	if style == "frontline":
		_row = HBoxContainer.new()
		_row.alignment = BoxContainer.ALIGNMENT_CENTER
		_row.add_theme_constant_override("separation", 4)
		col.add_child(_row)
		for i in range(sectors.size()):
			var pip := Button.new()
			pip.custom_minimum_size = Vector2(34, 22)
			pip.focus_mode = Control.FOCUS_NONE
			pip.text = str(i + 1)
			pip.add_theme_font_size_override("font_size", 12)
			pip.tooltip_text = "Show sector %d" % (i + 1)
			var at: Vector3 = sectors[i].at
			pip.pressed.connect(func(): w.hud.focus_position(at))
			_row.add_child(pip)
			_pips.append(pip)
	_line = Label.new()
	_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_line.add_theme_font_size_override("font_size", 13)
	_line.add_theme_color_override("font_color", UI.TEXT)
	col.add_child(_line)
	if style == "defence":
		_go = Button.new()
		_go.name = "CallWave"
		_go.text = "Start the wave now"
		_go.focus_mode = Control.FOCUS_NONE
		_go.tooltip_text = "Ready early? The wave comes at once."
		_go.pressed.connect(call_wave)
		col.add_child(_go)

func _refresh() -> void:
	if not active() or w.hud == null:
		return
	if _panel == null or not is_instance_valid(_panel):
		_build_panel()
	_panel.offset_top = preload("res://scripts/ui_theme.gd").TOP
	_panel.offset_bottom = _panel.offset_top
	_title.text = headline()
	_line.text = detail()
	if style == "defence":
		_go.visible = fighting <= 0.0 and wave < WAVES
		return
	const UI := preload("res://scripts/ui_theme.gd")
	for i in range(_pips.size()):
		var tint := colour(int(sectors[i].owner))
		var box: StyleBox = UI.box(tint.darkened(0.45), Color.WHITE if i == next_for(0) else tint, 2 if i == next_for(0) else 1, 3, 2.0)
		for state in ["normal", "hover", "pressed"]:
			_pips[i].add_theme_stylebox_override(state, box)
	_draw_line()

## Where the line runs now: halfway between your last sector and the next one.
func line_points() -> PackedVector3Array:
	var out := PackedVector3Array()
	var goal := next_for(0)
	if goal < 0:
		return out
	var s: Dictionary = sectors[goal]
	var back: Vector3 = sectors[goal - 1].at if goal > 0 else _hq(0)
	if not back.is_finite():
		return out
	var mid: Vector3 = back.lerp(s.at, 0.5)
	for k in range(-20, 21):
		var p: Vector3 = mid + s.side * (k * 5.0)
		p.y = maxf(w.height_at(p.x, p.z), float(w.map.seaLevel)) + 0.5
		out.append(p)
	return out

func _draw_line() -> void:
	if _instance == null or not is_instance_valid(_instance):
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.vertex_color_use_as_albedo = true
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mesh = ImmediateMesh.new()
		_instance = MeshInstance3D.new()
		_instance.mesh = _mesh
		_instance.material_override = mat
		_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		w.add_child(_instance)
		for i in range(sectors.size()):
			var label := Label3D.new()
			label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			label.no_depth_test = true
			label.fixed_size = true
			label.pixel_size = 0.0011
			label.font_size = 30
			label.outline_size = 10
			label.text = str(i + 1)
			label.position = sectors[i].at + Vector3(0, 7, 0)
			_instance.add_child(label)
			_labels.append(label)
	_mesh.clear_surfaces()
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var line := line_points()
	for i in range(line.size() - 1):
		# Our side of the line green, theirs red.
		var over: Vector3 = (line[i + 1] - line[i]).cross(Vector3.UP).normalized()
		var fade := 0.85 * (1.0 - absf(i / float(line.size() - 1) * 2.0 - 1.0) * 0.8)
		for half in [[over * 0.9, OURS], [over * -0.9, THEIRS]]:
			_quad(line[i], line[i + 1], line[i + 1] + half[0], line[i] + half[0], Color(half[1], fade))
	for i in range(sectors.size()):
		var s: Dictionary = sectors[i]
		var tint := colour(int(s.owner))
		_labels[i].modulate = tint
		var front: bool = i == next_for(0) or i == next_for(enemy)
		_ring(s.at, HOLD_RADIUS if front else 6.0, 0.7, Color(tint, 0.75 if front else 0.4), 1.0)
		if s.progress > 0.0:
			_ring(s.at, HOLD_RADIUS - 1.6, 1.3, Color(colour(int(s.by)), 0.9), s.progress)
	_mesh.surface_end()

func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color) -> void:
	for p in [a, b, c, a, c, d]:
		_mesh.surface_set_color(tint)
		_mesh.surface_add_vertex(p)

func _ring(at: Vector3, radius: float, width: float, tint: Color, share: float) -> void:
	var steps := 48
	var last := []
	for k in range(int(ceilf(steps * share)) + 1):
		var way := Vector3(sin(TAU * k / steps), 0, -cos(TAU * k / steps))
		var pair := []
		for r in [radius, radius - width]:
			var p: Vector3 = at + way * r
			p.y = maxf(w.height_at(p.x, p.z), float(w.map.seaLevel)) + 0.4
			pair.append(p)
		if not last.is_empty():
			_quad(last[0], pair[0], pair[1], last[1], tint)
		last = pair

# ---------------------------------------------------------------- saves

func capture() -> Dictionary:
	if not active():
		return {}
	return {"enemy": enemy, "wave": wave, "countdown": countdown, "fighting": fighting, "push_in": push_in, "lull": lull, "relief_in": relief_in,
		"origins": origins.map(func(o): return [o.x, o.y, o.z]),
		"sectors": sectors.map(func(s): return {"at": [s.at.x, s.at.y, s.at.z], "side": [s.side.x, s.side.z], "owner": s.owner, "progress": s.progress, "by": s.by})}

func restore(data: Dictionary) -> void:
	begin(data.is_empty())
	if data.is_empty() or not active():
		return
	enemy = int(data.get("enemy", enemy))
	wave = int(data.get("wave", 0))
	countdown = float(data.get("countdown", PREPARE))
	fighting = float(data.get("fighting", 0.0))
	push_in = float(data.get("push_in", PUSH_EVERY))
	lull = float(data.get("lull", 0.0))
	relief_in = float(data.get("relief_in", RELIEF_EVERY))
	origins = data.get("origins", []).map(func(o): return Vector3(o[0], o[1], o[2]))
	sectors = data.get("sectors", []).map(func(s): return {"at": Vector3(s.at[0], s.at[1], s.at[2]), "side": Vector3(s.side[0], 0, s.side[1]),
		"owner": int(s.owner), "progress": float(s.progress), "by": int(s.by), "contested": false})
	_refresh()

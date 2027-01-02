extends RefCounted
## The close detail of the battle level (native/THREE-LEVELS.md):
##
##   Walls       A building stands in sections: four sides by its floors. A hit weakens the section it lands on. An open
##               one covers nobody, hurts whoever was behind it, and on the ground floor it is a way in. Two open ground
##               sections side by side bring down the corner above them. The garrison mans the side the enemy is on, on
##               the floor you choose; a gun can be told which piece of wall to shoot at.
##   Rounds      A crew loads what fits the target: armour-piercing or high explosive, airburst or smoke, a tandem
##               charge or a bunker buster. Changing takes a few seconds.
##   Lead        One squad under your own hands: WASD drives it, the mouse aims, the left button fires.
##   Facing      Troops drawn up on a line look the way the line was drawn.
const Garrison := preload("res://scripts/urban_garrison.gd")
const Firepower := preload("res://scripts/firepower.gd")
const Vet := preload("res://scripts/veterancy.gd")
const FLOOR := 4.2               # metres
const MOST_FLOORS := 4
const SECTION := 0.15            # the share of a building's strength that one section takes before it is open
const OPEN_COVER := 0.85         # what a man behind an open section still takes (urban_garrison.COVER_MULT behind a sound one)
const ENTRY := 1.7               # breaking in through a hole goes this much faster
const CORNER := 0.08             # what a fallen corner costs the building
const SWAP := 4.0                # seconds to change the round
const LEAD_RELOAD := 0.8
const LEAD_AIM := 1.15
const SIDES := ["front", "right side", "rear", "left side"]
## What each kind of weapon can load: name, what it is for, and its effect on armour, men, buildings.
const ROUNDS := {
	"gun": {"ap": ["AP", "Armour-piercing: for tanks. Goes straight through soft targets.", 1.25, 0.6, 0.6], "he": ["HE", "High explosive: for men and walls. Little use against armour.", 0.55, 1.3, 1.3]},
	"arc": {"air": ["Airburst", "Bursts above the ground: finds men, in trenches too. Little use against walls and armour.", 0.4, 1.4, 0.35], "smoke": ["Smoke", "No harm to anyone: hides what is behind it.", 0.0, 0.0, 0.0]},
	"tube": {"tandem": ["Tandem", "Two charges in one: for heavy armour.", 1.25, 0.6, 0.7], "buster": ["Buster", "Bunker buster: for buildings and trenches, and whoever is inside.", 0.5, 1.2, 1.6]},
}
const LOADS := {"shell": "gun", "shell_arc": "arc", "mortar": "arc", "rocket_salvo": "arc", "rocket": "tube", "atgm": "tube"}

var w: Node
var lead = null                  # the unit under your own hands
var aim_at := Vector3.INF        # where the mouse points while leading
var _trigger := false
var pad := {}                    # what pushes and fires besides the keyboard and mouse: {way, fire: a place}
var _mark: Node3D
var _slow := 0.0
var _faced: Array = []

func _init(world: Node) -> void:
	w = world

# ---------------------------------------------------------------- the walls

func floors_of(b: Dictionary) -> int:
	if not b.has("floors_"):
		var tall: float = w.wounds.bounds(b).size.y if w.wounds != null and not w.wounds.walls(b).is_empty() else FLOOR
		b.floors_ = clampi(roundi(tall / FLOOR), 1, MOST_FLOORS)
	return b.floors_

## The building's sections: [side][floor] -> 1 whole .. 0 open.
func sections(b: Dictionary) -> Array:
	if not b.has("sections"):
		b.sections = []
		for s in range(4):
			var row := []
			row.resize(floors_of(b))
			row.fill(1.0)
			b.sections.append(row)
	return b.sections

## Which section a point on (or a line toward) the building belongs to: [side, floor].
func section_at(b: Dictionary, at: Vector3, normal := Vector3.ZERO) -> Array:
	var here: Vector3 = b.root.to_local(at)
	var out: Vector3 = b.root.global_transform.basis.inverse() * normal
	out.y = 0.0
	if out.length() < 0.4: out = Vector3(here.x, 0, here.z)
	return [side_of(out), clampi(floori(here.y / FLOOR), 0, floors_of(b) - 1)]

static func side_of(dir: Vector3) -> int:
	return posmod(roundi(atan2(dir.x, dir.z) / (PI * 0.5)), 4)

func side_toward(b: Dictionary, at: Vector3) -> int:
	return side_of(b.root.to_local(at) * Vector3(1, 0, 1))

func is_open(b: Dictionary, side: int, level: int) -> bool:
	return b.has("sections") and float(b.sections[side][mini(level, b.sections[side].size() - 1)]) <= 0.0

func ground_open(b: Dictionary, from: Vector3) -> bool:
	return is_open(b, side_toward(b, from), 0)

## A hit went home at `hit` (building_wounds.strike).
func struck(b: Dictionary, hit: Dictionary, amount: float) -> void:
	var at := section_at(b, hit.at, hit.normal)
	b.struck_at = at
	var rows := sections(b)
	var was: float = rows[at[0]][at[1]]
	if was <= 0.0: return
	rows[at[0]][at[1]] = maxf(0.0, was - amount / (float(b.max_hp) * SECTION))
	b.section_hp = float(b.hp)
	if rows[at[0]][at[1]] <= 0.0: _opened(b, at[0], at[1])

func _opened(b: Dictionary, side: int, level: int) -> void:
	for u in Garrison.occupants(b):
		if u.get("post", [-1, -1]) == [side, level]: _hurt(u, 0.3)
	if int(b.owner) == 0 or w.fog == null or w.fog.shows(b):
		if w.hud != null and w.hud.get("zoom_ui") != null and w.hud.zoom_ui.level == 0:
			w.hud.notice("%s: the %s is open%s." % [b.def.name, SIDES[side], ", a way in" if level == 0 else " on floor %d" % (level + 1)], b.root.position)
	if level > 0 or b.get("corner_down", false) or floors_of(b) < 2: return
	for next in [posmod(side + 1, 4), posmod(side - 1, 4)]:
		if float(b.sections[next][0]) > 0.0: continue
		b.corner_down = true
		for s in [side, next]:
			for f in range(1, floors_of(b)): b.sections[s][f] = 0.0
		for u in Garrison.occupants(b):
			if int(u.get("post", [0, 0])[1]) > 0 and int(u.post[0]) in [side, next]: _hurt(u, 0.45)
		b.hp = maxf(1.0, float(b.hp) - float(b.max_hp) * CORNER)
		b.section_hp = b.hp
		if w.wounds != null: w.wounds.shed_corner(b)
		return

## Falling masonry: it hurts and stuns, and leaves a man alive.
func _hurt(u: Dictionary, share: float) -> void:
	u.hp = maxf(1.0, float(u.hp) - float(u.max_hp) * share)
	u.suppressed = 1.0
	u.last_hit = w.game_time

## Where the garrison stands: each man on the side his enemy is on, on the floor that was ordered, behind a sound wall if there is one.
func _man(b: Dictionary) -> void:
	var men := Garrison.occupants(b)
	if men.is_empty(): return
	var top := floors_of(b) - 1
	var danger := -1
	var nearest := 70.0
	for u in w.soldiers._near(b.root.position, nearest):
		var d: float = u.node.position.distance_to(b.root.position)
		if d < nearest and w.hostile(int(b.owner), int(u.owner)):
			nearest = d
			danger = side_toward(b, u.node.position)
	for i in range(men.size()):
		var u: Dictionary = men[i]
		var side: int = side_toward(b, u.enemy.node.position) if u.enemy != null and is_instance_valid(u.enemy.get("node")) else (danger if danger >= 0 else i % 4)
		var level: int = {"high": top, "low": 0}.get(str(b.get("man_floor", "")), i % (top + 1))
		if is_open(b, side, level):
			for other in range(top + 1):
				if not is_open(b, side, other):
					level = other
					break
		if u.get("post", []) == [side, level]: continue
		if u.has("post") and int(u.post[0]) != side: u.reload = maxf(float(u.reload), 1.2)   # he runs across the building
		u.post = [side, level]
	if b.get("man_floor", "") != b.get("man_floor_was", ""):
		b.man_floor_was = b.get("man_floor", "")
	for u in men:
		if u.has("pre_garrison_range"): u.range = float(u.pre_garrison_range) * Garrison.RANGE_BONUS * (1.1 if b.get("man_floor", "") == "high" and top > 0 else 1.0)

func man_floor(b: Dictionary, which: String) -> void:
	b.man_floor = which
	_man(b)

## What gets through the walls to a man inside (world.damage).
func wall_cover(u: Dictionary, source: Dictionary) -> float:
	var b = u.get("garrison_building")
	if b == null or not b.get("is_building", false): return Garrison.COVER_MULT
	var m := Garrison.COVER_MULT
	if u.has("post") and b.has("sections") and is_open(b, int(u.post[0]), int(u.post[1])) and is_instance_valid(source.get("node")) and side_toward(b, source.node.position) == int(u.post[0]): m = OPEN_COVER
	if b.get("man_floor", "") == "low": m *= 0.85
	elif b.get("man_floor", "") == "high" and str(source.get("munition", "")) in Firepower.PLUNGING: m *= 1.25
	return m

## A man's part of what shakes the whole building: more for those behind the wall that was struck (urban_garrison.on_building_hit).
func bleed_share(b: Dictionary, u: Dictionary) -> float:
	if not b.has("struck_at") or not u.has("post"): return 1.0
	return 1.6 if u.post == b.struck_at else (1.0 if int(u.post[0]) == int(b.struck_at[0]) else 0.7)

## Repairs close the sections as they give the building its strength back.
func _mend(b: Dictionary) -> void:
	var up := float(b.hp) - float(b.get("section_hp", b.hp))
	b.section_hp = float(b.hp)
	if up <= 0.0: return
	if float(b.hp) >= float(b.max_hp) - 0.5:
		for key in ["sections", "struck_at", "corner_down"]: b.erase(key)
		return
	for row in b.sections:
		for f in range(row.size()): row[f] = minf(1.0, row[f] + up / (float(b.max_hp) * 0.6))

## The piece of wall under the mouse, for guns that are told to fire at it.
func wall_under(b: Dictionary, screen: Vector2) -> Dictionary:
	if w.wounds == null or w.camera == null: return {}
	return w.wounds.meet(b, w.camera.project_ray_origin(screen), w.camera.project_ray_normal(screen), 1200.0)

func aim_wall(list: Array, b: Dictionary, hit: Dictionary) -> void:
	for u in list: u.wall = {"of": b, "at": b.root.to_local(hit.at), "normal": hit.normal}

## The point `u` fires at on building `b`: the piece it was told, if it can see that side; else `otherwise`.
func wall_aim(u: Dictionary, b: Dictionary, otherwise: Vector3) -> Vector3:
	if not u.has("wall") or not is_same(u.wall.of, b): return otherwise
	var at: Vector3 = b.root.to_global(u.wall.at)
	var way: Vector3 = u.node.position - at
	way.y = 0.0
	return at if way.normalized().dot(u.wall.normal) > 0.1 or u.wall.normal.y > 0.8 else otherwise

# ---------------------------------------------------------------- rounds

func loads(u: Dictionary) -> Dictionary:
	if u.get("fly", false) or u.get("naval", false) or u.get("is_building", false) or float(u.get("dmg", 0.0)) <= 0.0: return {}
	var weapon: String = Firepower.weapon_of(w, str(u.key))
	if weapon == "": return ROUNDS.gun if u.get("vehicle", false) and u.get("turret") != null else {}
	return ROUNDS.get(LOADS.get(weapon, ""), {})

func load_round(u: Dictionary, kind: String) -> bool:
	if u.dead or kind != "" and not loads(u).has(kind) or str(u.get("round", "")) == kind: return false
	if kind == "": u.erase("round")
	else: u.round = kind
	u.reload = maxf(float(u.reload), SWAP)
	return true

func round_name(u: Dictionary) -> String:
	return str(loads(u)[u.round][0]) if u.has("round") and loads(u).has(u.round) else "Standard"

## The same button takes a mixed group through the rounds: every crew that can load the next kind does.
func next_round(list: Array) -> String:
	var able: Array = list.filter(func(u): return not loads(u).is_empty())
	if able.is_empty(): return ""
	var order: Array = [""] + loads(able[0]).keys()
	var step: int = (order.find(str(able[0].get("round", ""))) + 1) % order.size()
	for u in able: load_round(u, ([""] + loads(u).keys())[step])
	return round_name(able[0])

func round_mult(source: Dictionary, target: Dictionary) -> float:
	if not source.has("round") or not source.has("key"): return 1.0
	var row: Array = ROUNDS.get(LOADS.get(str(source.get("munition", "")), ""), {}).get(source.round, [])
	if row.is_empty(): return 1.0
	if target.get("is_building", false): return row[4]
	var m: float = row[2] if w.target_class(target) in ["armor", "vehicle", "naval"] else row[3]
	if source.round == "air" and target.get("garrisoned_in") != null: m *= 1.5
	if source.round == "buster" and (target.get("garrisoned_in") != null or target.get("garrison_building") != null): m *= 1.5
	return m

## A smoke round hides instead of hurting (firepower.detonate). True when it did.
func smoke_burst(shooter: Dictionary, munition: String, at: Vector3) -> bool:
	if shooter.get("round", "") != "smoke" or LOADS.get(munition, "") != "arc": return false
	if not w.field_command.clouds.any(func(c): return c.at.distance_to(at) < 5.0 and float(c.until) - w.game_time > 6.0): w.field_command.screen(at)
	return true

## A rival's seasoned crew loads for what is in front of it.
func _rival_round(u: Dictionary) -> void:
	if Vet.rank(u) < 1 or u.enemy == null: return
	var kinds := loads(u)
	if kinds.is_empty() or kinds.has("smoke"): return
	var column := 4 if u.enemy.get("is_building", false) else (2 if w.target_class(u.enemy) in ["armor", "vehicle"] else 3)
	var best := ""
	for k in kinds:
		if float(kinds[k][column]) > 1.0: best = k
	load_round(u, best)

# ---------------------------------------------------------------- a line, and the way it faces

## The places on a line from `a` to `b` for each of `list`: [{unit, at}], the men in the order they stand so that nobody crosses.
func line_places(list: Array, a: Vector3, b: Vector3) -> Dictionary:
	var men: Array = list.filter(func(u): return not u.dead and not u.get("fly", false) and not u.get("naval", false))
	var along := Vector3(b.x - a.x, 0, b.z - a.z)
	var out := {"slots": [], "facing": Vector3.FORWARD}
	if men.is_empty() or along.length() < 1.0: return out
	var dir := along.normalized()
	var middle := (a + b) * 0.5
	var from: Vector3 = w.drills._centre(men)
	var facing := Vector3(-dir.z, 0, dir.x)
	if facing.dot(Vector3(middle.x - from.x, 0, middle.z - from.z)) < 0.0: facing = -facing   # away from where they come
	out.facing = facing
	men.sort_custom(func(p, q): return p.node.position.dot(dir) < q.node.position.dot(dir))
	# No room for all in one rank: more ranks, vehicles needing twice the front.
	var need := 0.0
	for u in men: need += 5.5 if u.get("vehicle", false) else 2.2
	var ranks := clampi(ceili(need / maxf(along.length(), 1.0)), 1, 6)
	var front := ceili(men.size() / float(ranks))
	for i in range(men.size()):
		var column := i / ranks
		var share := (column + 0.5) / front if front > 1 else 0.5
		var at: Vector3 = a + along * share - facing * (i % ranks) * 5.0
		at.y = w.height_at(at.x, at.z)
		out.slots.append({"unit": men[i], "at": at if w.open_ground(at) else w.drills._open(at)})
	return out

func order_line(list: Array, a: Vector3, b: Vector3) -> int:
	var plan := line_places(list, a, b)
	if plan.slots.is_empty(): return 0
	var men: Array = plan.slots.map(func(s): return s.unit)
	w.order_move(men, (a + b) * 0.5)
	var slots: Array = plan.slots.filter(func(s): return s.unit.target != null)
	for s in slots:
		s.unit.target = s.at
		s.unit.face = atan2(plan.facing.x, plan.facing.z)
	w.drills.take_places(slots, plan.facing)
	_faced = w.units.filter(func(u): return u.has("face"))
	return slots.size()

func _face(delta: float) -> void:
	for i in range(_faced.size() - 1, -1, -1):
		var u: Dictionary = _faced[i]
		if u.dead or not u.has("face"):
			_faced.remove_at(i)
			continue
		if u.target != null or u.enemy != null or u.get("moving", false) or u.get("garrison_building") != null: continue
		if absf(angle_difference(u.heading, u.face)) < 0.02: continue
		u.heading = rotate_toward(u.heading, u.face, delta * (1.1 if u.get("vehicle", false) else 5.0))
		w.place_on_ground(u, u.node.position)

# ---------------------------------------------------------------- your own hands

func can_lead(u: Dictionary) -> bool:
	return not u.dead and int(u.owner) == 0 and float(u.dmg) > 0.0 and not u.get("fly", false) and not u.get("naval", false) and not u.get("stowed", false) and u.get("garrison_building") == null and not u.has("retreating")

func take(u: Dictionary) -> bool:
	if not can_lead(u): return false
	release()
	w.order_move([u], u.node.position)
	u.target = null
	u.led = true
	lead = u
	return true

func release() -> void:
	if lead == null: return
	lead.erase("led")
	if not lead.dead:
		lead.target = null
		lead.path = PackedVector3Array()
		if lead.enemy != null and not lead.enemy.has("max_hp"): lead.enemy = null
	lead = null
	_trigger = false
	pad = {}
	aim_at = Vector3.INF

## The way the keys push, seen from the camera.
func _push() -> Vector3:
	var push := Vector2.ZERO
	if preload("res://scripts/keys.gd").down(KEY_W): push.y += 1.0
	if preload("res://scripts/keys.gd").down(KEY_S): push.y -= 1.0
	if preload("res://scripts/keys.gd").down(KEY_D): push.x += 1.0
	if preload("res://scripts/keys.gd").down(KEY_A): push.x -= 1.0
	return Vector3(cos(w.view_yaw), 0, -sin(w.view_yaw)) * push.x + Vector3(-sin(w.view_yaw), 0, -cos(w.view_yaw)) * push.y

func drive(way: Vector3) -> void:
	var u: Dictionary = lead
	if way.length() < 0.1:
		if u.target != null:
			u.target = null
			u.path = PackedVector3Array()
		return
	way = way.normalized()
	for turn in [0.0, 0.5, -0.5, 1.0, -1.0]:
		var to: Vector3 = u.node.position + way.rotated(Vector3.UP, turn) * 7.0
		if not w.open_ground(to): continue
		to.y = w.height_at(to.x, to.z)
		u.target = to
		u.attack_move = false
		u.path = PackedVector3Array([to])
		u.path_goal = to
		u.repath = 0.8
		u.best_rem = INF
		u.stall = 0.0
		u.stuck = 0
		return
	u.target = null

## The trigger: at an enemy under the mouse, or at the place itself.
func shoot(at: Vector3, foe = null) -> void:
	var u: Dictionary = lead
	if foe != null and w.hostile(0, int(foe.owner)) and w.effectiveness(u, foe) > 0.01:
		u.enemy = foe
		u.forced = true
		return
	if not is_instance_valid(_mark):
		_mark = Node3D.new()
		w.add_child(_mark)
	var out: Vector3 = at - u.node.position   # beyond its reach the round falls as far that way as it can go
	var reach: float = float(u.range) * w.TacticsTerrain.range_mult(w, u) * 0.97
	if out.length() > reach: at = u.node.position + out.normalized() * reach
	_mark.position = at
	if u.get("vehicle", false):
		if u.enemy == null or not is_same(u.enemy.get("node"), _mark):
			u.enemy = {"node": _mark, "root": _mark, "dead": false, "owner": 0, "vehicle": true, "is_building": true, "footprint": 1.0, "key": "", "def": {}}
		u.ground_attack = at
	else:
		u.suppressing = {"at": at, "until": w.game_time + 0.4}

func handle(event: InputEvent) -> bool:
	if lead == null or not event is InputEventMouseButton: return false
	if event.button_index == MOUSE_BUTTON_LEFT:
		_trigger = event.pressed
		w.dragging = false
		return true
	if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		release()
		return true
	return false

func _lead(_delta: float) -> void:
	var u: Dictionary = lead
	if u.dead or not can_lead(u) or not u.get("led", false):
		release()
		if u.dead and w.hud != null: w.hud.notice("%s is lost. You are back in command of the whole field." % w.drills.call_sign(u), u.node.position)
		return
	if w.get_viewport().gui_get_focus_owner() is LineEdit: return
	drive(pad.get("way", _push()))
	w.cam_focus = w.cam_focus.lerp(Vector3(u.node.position.x, 0, u.node.position.z), 0.12)
	var mouse: Vector2 = w.get_viewport().get_mouse_position()
	var spot = w.ground_point(mouse) if w.camera != null else null
	if spot != null: aim_at = spot
	if pad.has("fire"): shoot(pad.fire)
	elif _trigger and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT): shoot(aim_at, w.enemy_under(mouse))
	else:
		_trigger = false
		if u.has("ground_attack"):
			u.erase("ground_attack")
			u.enemy = null

func damage_mult(source: Dictionary) -> float:
	return LEAD_AIM if source.get("led", false) else 1.0

func reload_mult(u: Dictionary) -> float:
	return LEAD_RELOAD if u.get("led", false) else 1.0

# ---------------------------------------------------------------- orders, time, saves

## A new order from elsewhere (combat_drills.ordered).
func ordered(u: Dictionary) -> void:
	u.erase("face")
	u.erase("wall")
	if u.get("led", false): release()

func update(delta: float) -> void:
	if lead != null: _lead(delta)
	if not _faced.is_empty(): _face(delta)
	_slow += delta
	if _slow < 0.5: return
	_slow = 0.0
	for b in w.buildings:
		if b.dead: continue
		if not (b.get("garrison", []) as Array).is_empty(): _man(b)
		if b.has("sections"): _mend(b)
	for u in w.units:
		if not u.dead and int(u.owner) != 0 and u.enemy != null: _rival_round(u)

func clear() -> void:
	release()
	_faced.clear()
	if is_instance_valid(_mark): _mark.queue_free()

func capture() -> Dictionary:
	return {}   # the sections go with their building, the round and the facing with their unit (save.gd)

func restore(_data: Dictionary) -> void:
	clear()
	_faced = w.units.filter(func(u): return u.has("face"))

static func keep_building(b: Dictionary) -> Dictionary:
	var out := {}
	for key in ["sections", "corner_down", "man_floor", "section_hp"]:
		if b.has(key): out[key] = b[key]
	return out

func put_back(b: Dictionary, saved: Dictionary) -> void:
	for key in saved: b[key] = saved[key]
	if b.has("sections") and (b.sections.size() != 4 or b.sections[0].size() != floors_of(b)): b.erase("sections")

extends RefCounted
## Handling troops in the field, and what a hit does to a hull.
##
##   Groups        Ctrl + 1..9 makes a group of the selected units, 1..9 selects it, the same key
##                 twice looks at it. A unit belongs to one group; the groups are saved.
##   Routes        Shift + right click adds a leg to the route instead of replacing it (with Ctrl,
##                 an attacking leg).
##   Smoke         Armoured vehicles fire a smoke screen that hides what stands in it or behind it
##                 from aimed fire for a while. A crew under fire and badly hurt does it by itself.
##   Fall back     The group withdraws in two halves, one moving while the other fires, behind smoke.
##   Facing        A tank's front turns shells better than its flanks, and its rear is weakest.
##   Tracks        A hit may break a track or a wheel: the vehicle stands where it is, still able to
##                 shoot, until its crew mends it. A recovery vehicle beside it does it sooner.

const Tactics := preload("res://scripts/tactics.gd")
const SMOKE_RADIUS := 8.0
const SMOKE_SECONDS := 14.0
const SMOKE_AGAIN := 45.0
const FACING_KINDS := ["shell", "railgun", "rocket"]   # what strikes the side it is fired at (a top attack does not)
const FRONT := 0.85
const SIDE := 1.15
const REAR := 1.4
const TRACK_KINDS := ["shell", "railgun", "rocket", "atgm", "fpv", "shell_arc", "mortar", "guided"]
const TRACK_CHANCE := 0.1
const TRACK_SECONDS := 22.0
const TRACK_QUIET := 4.0       # the crew gets out to mend it only this long after the last hit
const BOUND := 20.0            # metres of each bound when falling back
const BOUNDS := 3              # one half, the other past it, the first past that: about 50 m in all

var w: Node
var clouds: Array = []         # {at, radius, from, until}
var withdrawals: Array = []    # {halves: [[u..], [u..]], mover, to, left}
var _tapped := 0
var _tapped_at := -10.0
var _puff := 0.0

func _init(world: Node) -> void:
	w = world

static func hull(u: Dictionary) -> bool:
	return u.get("vehicle", false) and not u.get("fly", false) and not u.get("naval", false) and not u.get("is_building", false)

# ---------------------------------------------------------------- groups

func _own(list: Array) -> Array:
	return list.filter(func(u): return not u.dead and int(u.owner) == 0 and not u.get("stowed", false))

func assign(number: int, list: Array) -> int:
	list = _own(list)
	if list.is_empty():
		return 0
	for u in w.units:
		if int(u.get("group", 0)) == number:
			u.erase("group")
	for u in list:
		u.group = number
	return list.size()

func members(number: int) -> Array:
	return _own(w.units).filter(func(u): return int(u.get("group", 0)) == number)

## Selects a group; pressed twice in a row it also moves the camera there.
func select(number: int) -> int:
	var list := members(number)
	if list.is_empty():
		return 0
	w.select_building(null)
	for u in w.units:
		u.selected = int(u.get("group", 0)) == number and not u.dead and int(u.owner) == 0 and not u.get("stowed", false)
		u.ring.visible = u.selected
	var now := Time.get_ticks_msec() / 1000.0
	if _tapped == number and now - _tapped_at < 0.5:
		var centre := Vector3.ZERO
		for u in list:
			centre += u.node.position
		centre /= list.size()
		w.cam_focus = Vector3(centre.x, 0.0, centre.z)
	_tapped = number
	_tapped_at = now
	return list.size()

## A number key (world._unhandled_input). True when it did something.
func key(number: int, ctrl: bool) -> bool:
	if ctrl:
		var n := assign(number, w.units.filter(func(u): return u.selected))
		if n > 0:
			w.hud.notice("Group %d: %d unit%s. Press %d to select." % [number, n, "" if n == 1 else "s", number])
		return n > 0
	return select(number) > 0

# ---------------------------------------------------------------- routes

## Adds a leg to where `list` is going (Shift + right click).
func add_leg(list: Array, point: Vector3, attack: bool) -> void:
	list = _own(list)
	var idle: Array = list.filter(func(u): return u.target == null and (u.get("legs", []) as Array).is_empty())
	var going: Array = list.filter(func(u): return not (u.target == null and (u.get("legs", []) as Array).is_empty()))
	if not idle.is_empty():
		w.order_move(idle, point, attack)
	for u in going:
		u.get_or_add("legs", []).append({"at": point, "attack": attack})

func _next_legs() -> void:
	# Units whose leg is done and that have the same next leg go on together, in formation.
	var ready := {}
	for u in w.units:
		if u.dead or not u.has("legs"):
			continue
		if (u.legs as Array).is_empty():
			u.erase("legs")
			continue
		if u.target != null or (u.enemy != null and u.legs[0].attack):
			continue
		var leg: Dictionary = u.legs[0]
		var key := "%.1f,%.1f,%s" % [leg.at.x, leg.at.z, leg.attack]
		ready.get_or_add(key, []).append(u)
	for key in ready:
		var group: Array = ready[key]
		var rest: Array = group.map(func(u): return (u.legs as Array).slice(1))
		var leg: Dictionary = group[0].legs[0]
		if w.get("drills") != null:
			w.drills._issuing = true   # (the next leg of a flanking march is part of its drill)
		w.order_move(group, leg.at, leg.attack)
		if w.get("drills") != null:
			w.drills._issuing = false
		for i in range(group.size()):
			if not rest[i].is_empty():
				group[i].legs = rest[i]

## A new order from the player (or the AI) replaces the route and any withdrawal.
func ordered(u: Dictionary) -> void:
	u.erase("legs")
	if u.has("falling_back") and not _bounding:
		u.erase("falling_back")

func stop(list: Array) -> void:
	list = _own(list).filter(func(u): return not u.get("fly", false))
	for u in list:
		w.order_move([u], u.node.position)
		u.target = null
		u.erase("taking")   # (told to stay here: no longer to take the town)

# ---------------------------------------------------------------- smoke

func can_smoke(u: Dictionary) -> bool:
	return not u.dead and hull(u) and (w.target_class(u) == "armor" or u.key in ["ifv", "apc", "heavyAPC", "reconVehicle"]) and w.game_time >= float(u.get("smoke_at", 0.0))

## Fires the smoke launchers of `list`; returns how many did.
func smoke(list: Array) -> int:
	var n := 0
	for u in list:
		if not can_smoke(u):
			continue
		n += 1
		u.smoke_at = w.game_time + SMOKE_AGAIN
		var ahead := Vector3(sin(u.heading), 0, cos(u.heading))
		var foe = u.get("enemy")
		if foe != null and is_instance_valid(foe.get("node")):
			ahead = foe.node.position - u.node.position
			ahead.y = 0.0
			ahead = ahead.normalized()
		screen(u.node.position + ahead * 9.0)
	return n

func screen(at: Vector3, radius := SMOKE_RADIUS, seconds := SMOKE_SECONDS) -> void:
	at.y = w.height_at(at.x, at.z)
	clouds.append({"at": at, "radius": radius, "from": w.game_time, "until": w.game_time + seconds, "node": _cloud(at, radius, seconds)})

## The cloud itself: soft puffs that swell, drift and thin out.
func _cloud(at: Vector3, radius: float, seconds: float) -> Node3D:
	var p := GPUParticles3D.new()
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = radius * 0.55
	m.direction = Vector3.UP
	m.spread = 60.0
	m.initial_velocity_min = 0.2
	m.initial_velocity_max = 0.9
	m.gravity = Vector3(0.12, 0.05, 0.0)
	m.damping_min = 0.2
	m.damping_max = 0.5
	m.angle_min = -180.0
	m.angle_max = 180.0
	m.scale_min = 0.8
	m.scale_max = 1.4
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.25))
	grow.add_point(Vector2(0.25, 0.85))
	grow.add_point(Vector2(1, 1.25))
	var grow_t := CurveTexture.new()
	grow_t.curve = grow
	m.scale_curve = grow_t
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.12, 0.65, 1.0])
	fade.colors = PackedColorArray([Color(1.0, 1.0, 1.0, 0.0), Color(1.0, 1.0, 1.0, 0.75), Color(0.97, 0.97, 0.97, 0.55), Color(0.95, 0.95, 0.95, 0.0)])
	var fade_t := GradientTexture1D.new()
	fade_t.gradient = fade
	m.color_ramp = fade_t
	p.process_material = m
	p.draw_pass_1 = w.effects._quad(radius * 1.05, w.effects._smoke_mesh.material)
	p.amount = 34
	p.lifetime = seconds * 0.62
	p.one_shot = true
	p.explosiveness = 0.55
	p.visibility_aabb = AABB(Vector3(-radius * 2, -2, -radius * 2), Vector3(radius * 4, radius * 3, radius * 4))
	w.add_child(p)
	p.global_position = at + Vector3.UP * radius * 0.3
	p.emitting = true
	return p

## Whether smoke stands between two points (or round either of them).
func hides(a: Vector3, b: Vector3) -> bool:
	var line := Vector2(b.x - a.x, b.z - a.z)
	var len2 := maxf(line.length_squared(), 0.0001)
	var now: float = w.game_time
	for c in clouds:
		var to := Vector2(c.at.x - a.x, c.at.z - a.z)
		var off := to - line * clampf(to.dot(line) / len2, 0.0, 1.0)
		var r: float = c.radius * 0.8
		if off.length_squared() < r * r and now - float(c.from) >= 0.8:
			return true
	return false

## Whether `u` has no aimed shot at `target` because of smoke (tactics.gd, world.update_combat). Aircraft
## look down past it, and what lobs its shells at a map square does not need to see.
func blinded(u: Dictionary, target: Dictionary) -> bool:
	if clouds.is_empty() or u.get("fly", false) or target.get("fly", false) or u.has("ground_attack"):
		return false
	if u.node.position.distance_to(target.node.position) < 7.0:
		return false   # face to face in the smoke
	return not _lobs(u) and hides(u.node.position, target.node.position)

func _lobs(u: Dictionary) -> bool:
	return preload("res://scripts/firepower.gd").weapon_of(w, u.key) in ["shell_arc", "rocket_salvo", "mortar", "guided", "thermobaric", "hgv", "brahmos", "swarm"]

# ---------------------------------------------------------------- falling back

var _bounding := false

## The group withdraws toward the nearest friendly town, by halves.
func fall_back(list: Array) -> int:
	list = list.filter(func(u): return not u.dead and not u.get("fly", false) and not u.get("naval", false) and u.get("garrison_building") == null)
	if list.is_empty():
		return 0
	var centre := Vector3.ZERO
	for u in list:
		centre += u.node.position
	centre /= list.size()
	var way := _way_back(centre, int(list[0].owner))
	if way == Vector3.ZERO:
		return 0
	smoke(list)
	list.sort_custom(func(a, b): return a.node.position.dot(way) < b.node.position.dot(way))   # those nearest the enemy first
	var halves := [[], []]
	for i in range(list.size()):
		halves[i % 2].append(list[i])
	withdrawals.append({"halves": halves, "mover": 0, "way": way, "left": BOUNDS, "wait": 0.0})
	for u in list:
		u.falling_back = true
		u.erase("legs")
		u.erase("resume")
	_bound(withdrawals[-1])
	return list.size()

func _way_back(from: Vector3, owner: int) -> Vector3:
	var home = null
	var best := INF
	for b in w.buildings:
		if b.dead or not b.built or int(b.owner) != owner or b.def.get("settlement") == null:
			continue
		var d: float = b.root.position.distance_to(from)
		if d < best:
			best = d
			home = b
	var away := Vector3.ZERO
	for u in w.units:
		if not u.dead and w.hostile(owner, u.owner) and not u.get("fly", false):
			var gap: Vector3 = from - u.node.position
			gap.y = 0.0
			if gap.length() < 70.0 and gap.length() > 0.1:
				away += gap.normalized() / maxf(gap.length(), 5.0)
	if away.length() > 0.0001:
		away = away.normalized()
	if home != null and best > 15.0:
		var to: Vector3 = home.root.position - from
		to.y = 0.0
		to = to.normalized()
		away = (away * 1.4 + to).normalized() if to.dot(away) > -0.6 or away == Vector3.ZERO else away
	return away

func _bound(r: Dictionary) -> void:
	var half: Array = r.halves[int(r.mover)].filter(func(u): return not u.dead and u.has("falling_back"))
	r.wait = 0.0
	r.left -= 1
	if half.is_empty():
		return
	_bounding = true
	var step: float = BOUND * (1.0 if r.left == BOUNDS - 1 else 2.0)   # after the first, each half passes through the other
	for u in half:
		var to: Vector3 = u.node.position + r.way * step
		if not w.open_ground(to):
			for turn in [0.5, -0.5, 1.0, -1.0]:
				var other: Vector3 = u.node.position + (r.way as Vector3).rotated(Vector3.UP, turn) * step
				if w.open_ground(other):
					to = other
					break
		w.order_move([u], to)
	_bounding = false

func _step_withdrawals(delta: float) -> void:
	for i in range(withdrawals.size() - 1, -1, -1):
		var r: Dictionary = withdrawals[i]
		r.wait += delta
		var moving: Array = r.halves[int(r.mover)].filter(func(u): return not u.dead and u.has("falling_back") and u.target != null)
		if not moving.is_empty() and r.wait < 14.0:
			continue
		if r.left <= 0:
			for half in r.halves:
				for u in half:
					u.erase("falling_back")
			withdrawals.remove_at(i)
			continue
		r.mover = 1 - int(r.mover)
		_bound(r)

# ---------------------------------------------------------------- armour and tracks

## Damage by the side a round strikes.
func facing_mult(u: Dictionary, source: Dictionary) -> float:
	if not hull(u) or not str(source.get("munition", "")) in FACING_KINDS or source.get("fly", false) or source.get("is_building", false) or w.target_class(u) != "armor":
		return 1.0
	var from = source.get("node")
	if not is_instance_valid(from) or not (from is Node3D):
		return 1.0
	var to: Vector3 = from.position - u.node.position
	to.y = 0.0
	if to.length() < 0.5:
		return 1.0
	var c := to.normalized().dot(Vector3(sin(u.heading), 0, cos(u.heading)))
	return FRONT if c > 0.64 else (REAR if c < -0.7 else SIDE)

## A hit that went in (world.damage): it may break a track, and a crew in trouble pops smoke.
func struck(u: Dictionary, amount: float, source: Dictionary) -> void:
	if u.dead or u.hp <= 0.0 or not hull(u):
		return
	if amount > u.max_hp * 0.05 and str(source.get("munition", "")) in TRACK_KINDS and not immobile(u):
		if randf() < TRACK_CHANCE * (1.5 if facing_mult(u, source) >= SIDE else 1.0):
			break_track(u)
	if w.get("drills") != null:
		w.drills.part_hit(u, amount, source)
		if u.dead:
			return
	if u.hp < u.max_hp * 0.45 and u.enemy != null and can_smoke(u):
		smoke([u])

func break_track(u: Dictionary) -> void:
	u.track_left = TRACK_SECONDS
	w.effects.debris.scatter(u.node.position + Vector3.UP * 0.4, 5, 4.0, 0.3, Color(0.12, 0.11, 0.1), 0.5)
	if int(u.owner) == 0 and w.hud != null:
		w.hud.notice("Your %s has a %s: the crew is mending it." % [str(w.unit_defs.get(u.key, {}).get("name", u.key)), broken_name(u)], u.node.position)

static func broken_name(u: Dictionary) -> String:
	return "broken wheel" if (u.get("tracks", []) as Array).is_empty() and not (u.get("axles", []) as Array).is_empty() else "broken track"

static func immobile(u: Dictionary) -> bool:
	return float(u.get("track_left", 0.0)) > 0.0

func _mend(delta: float) -> void:
	for u in w.units:
		if u.dead or not u.has("track_left"):
			continue
		if w.game_time - float(u.get("last_hit", -100.0)) < TRACK_QUIET:
			continue
		var rate := 1.0
		for other in w.units:
			if other.key == "recoveryVehicle" and not other.dead and other.owner == u.owner and not is_same(other, u) and other.node.position.distance_to(u.node.position) < 16.0:
				rate = 3.0
				break
		u.track_left -= delta * rate
		if u.track_left <= 0.0:
			u.erase("track_left")

# ---------------------------------------------------------------- every tick

func update(delta: float) -> void:
	for i in range(clouds.size() - 1, -1, -1):
		if w.game_time > float(clouds[i].until):
			var node = clouds[i].node
			if is_instance_valid(node):
				w.get_tree().create_timer(6.0).timeout.connect(node.queue_free)
			clouds.remove_at(i)
	_mend(delta)
	_step_withdrawals(delta)
	_puff += delta
	if _puff > 0.2:
		_puff = 0.0
		_next_legs()

func clear() -> void:
	for c in clouds:
		if is_instance_valid(c.node):
			c.node.queue_free()
	clouds.clear()
	withdrawals.clear()

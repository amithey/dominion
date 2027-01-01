extends Node3D
## The men of a squad around their leader (squads.gd), who is the unit's own model. Each keeps his own place on the ground and has
## a body with weight: he gathers speed and slows, follows in the leader's own tracks in two files, goes round hulls, trees and
## comrades, leaps out of the way of a vehicle, walks, runs, or runs bent double under fire, lies down and gets up again. In a fight
## the squad opens into a line; at rest it keeps watch all round. A blast knocks men down or throws them through the air, and
## they lie where they fell. All of this is for the eye: the rules know only the leader. They are drawn many in one call: the clips
## of a soldier's model are baked once, frame by frame, into a texture (shaders/squad.gdshader), so sixty squads cost a
## few draws and not five hundred skeletons. Only squads near the camera and in its view have men at all.
const People := preload("res://scripts/people.gd")
const Prices := preload("res://scripts/prices.gd")
const FieldFinish := preload("res://scripts/field_finish.gd")
const Welded := preload("res://scripts/welded.gd")
const ROLES := 24              # rows of the palette in shaders/squad.gdshader
const SEE := 190.0             # metres from the camera
const NEAR := 42.0             # the full model within this, a coarser one beyond
const SHADOWS := 80.0
const WIDTH := 1024            # of the baked textures; the shader knows it too
## [clip, from (share of the clip), to, frames, kneeling]
const SHEET := [["run_gun", 0.0, 1.0, 16, false], ["idle_gun", 0.0, 1.0, 4, false], ["idle_shoot", 0.0, 1.0, 4, false],
	["idle_shoot", 0.0, 1.0, 4, true], ["idle_gun", 0.0, 1.0, 2, true], ["death", 0.0, 1.0, 12, false],
	["walk_gun", 0.0, 1.0, 12, false], ["run_low", 0.0, 1.0, 12, false], ["idle_scan", 0.0, 1.0, 10, false], ["get_down", 0.0, 1.0, 8, false],
	["prone_shoot", 0.0, 1.0, 4, false], ["thrown", 0.0, 1.0, 6, false], ["death_front", 0.0, 1.0, 12, false], ["death_side", 0.0, 1.0, 12, false]]
const ONCE := ["death", "get_down", "death_front", "death_side"]   # played once: the last frame is the clip's end
const RUN := 0
const IDLE := 16
const SHOOT := 20
const KNEEL_SHOOT := 24
const KNEEL := 28
const DEATH := 30
const DEATH_FRAMES := 12
const WALK := 42
const LOW := 54
const SCAN := 66
const DOWN := 76
const DOWN_FRAMES := 8
const PRONE := 84
const THROWN := 88
const DEATH_FRONT := 94
const DEATH_SIDE := 106
const FRAMES := {RUN: 16, IDLE: 4, SHOOT: 4, KNEEL_SHOOT: 4, KNEEL: 2, WALK: 12, LOW: 12, SCAN: 10, PRONE: 4, THROWN: 6}
const RUNS_FROM := 2.3         # m/s: slower than this he walks
const ACCEL := 15.0            # m/s² of a man's legs
const LYING := [DOWN, PRONE, DEATH, DEATH_FRONT, DEATH_SIDE]
const LIE_DOWN := 0.6          # seconds to the ground
const GET_UP := 0.9
const FADE := 0.16             # seconds from one clip into the next
const GRAVITY := 16.0          # as of the debris and the leader (motion.gd)
const LIE := 14.0              # seconds a fallen man lies before the ground takes him
## Who stands beside the leader of each kind of squad, in order (unit keys of people.gd); the last repeats.
const BESIDE := {
	"soldier": ["machineGunTeam", "soldier", "rocketSoldier", "soldier", "soldier", "soldier", "machineGunTeam", "soldier"],
	"commando": ["commando"], "ctsGolden": ["commando"], "sniper": ["scoutTeam"], "scoutTeam": ["scoutTeam", "soldier"], "medic": ["medic"],
	"rocketSoldier": ["soldier"], "machineGunTeam": ["soldier"], "mortarTeam": ["soldier"], "atgmTeam": ["soldier"],
}
## Places beside the leader, metres to the side and back: two loose ranks (halted, or going in to attack).
const SLOTS := [[1.7, -0.3], [-1.7, -0.2], [0.8, -2.3], [-0.9, -2.4], [3.3, -0.7], [-3.4, -0.6], [2.6, -2.6], [-2.5, -2.7], [0.1, -4.3], [1.9, -4.5]]
## On the march: two staggered files in his tracks.
const FILES := [[1.25, -1.5], [-1.25, -2.4], [1.25, -3.3], [-1.25, -4.2], [1.25, -5.1], [-1.25, -6.0], [1.25, -6.9], [-1.25, -7.8], [1.25, -8.7], [-1.25, -9.6]]
## In a fight: a line toward the enemy, the second rank firing between the men of the first.
const LINE := [[1.8, -0.1], [-1.8, -0.1], [0.9, -2.5], [-0.9, -2.6], [3.6, -0.5], [-3.6, -0.4], [2.7, -2.8], [-2.7, -2.7], [4.5, -2.9], [-4.5, -2.8]]
const TRAIL_STEP := 0.7        # metres between the marks the leader leaves for them
const TRAIL := 18
const BAKE_TIME := 2000        # microseconds a frame for a kind of man first seen in the middle of the match
const REST_EVERY := 5
const HALF_RATE := 48.0        # metres from the camera beyond which the men think every other frame
const OBSTACLES := 12          # a squad looks at, at most

class Man:
	var pos := Vector3.ZERO
	var yaw := 0.0
	var key := "soldier"
	var place := 0
	var loose := Vector3.ZERO  # his own small distance from the exact place
	var tight := 1.0           # his place drawn in towards the leader, where a wall stands in it
	var phase := 0.0
	var odd := false
	var tone := 0.0
	var pace := 0.0            # how fast he goes
	var v := Vector3.ZERO      # and which way
	var push := Vector3.ZERO   # out of the way of comrades, hulls and trees
	var flees := false         # a hull is coming at him: his place in the squad can wait
	var legs := 1.0            # some are quicker than others
	var wait := 0.0            # before he sets off after the leader
	var down := 0.0            # 0 on his feet, 1 flat on the ground
	var dazed := 0.0           # seconds he stays down after a blast
	var air := false
	var spin := 0.0
	var turned := 0.0
	var tilt := Vector3.RIGHT
	# What was drawn last, to go over smoothly into the next clip.
	var group := -1
	var rate := 0.0
	var still_at := -1.0
	var lain := Vector3.INF        # where he lies, and how the ground slopes there
	var slope := Vector3.UP
	var batch: Dictionary          # where he is drawn, for this owner and this distance
	var level := -1
	var owner := -1
	var frame := 0.0
	var was := 0.0
	var fade := 0.0

var w: Node
var on := true
var drawing := true            # off in a check without a renderer: the men move and nothing is drawn
var fallen: Array = []         # {man, owner, t, scale}
var drawn := 0
var _sheets := {}              # person key -> {near, far, places, normals, rows, parts}
var _batches := {}
var _turn := 0
var _mustered := 0
var _share := 1.0              # this frame's part of the time a squad is catching up on
var _baking := {}              # person key -> the work so far, one kind at a time
var _step := 0.0

func setup(world: Node) -> void:
	w = world
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	on = DisplayServer.get_name() != "headless"
	if on:   # a quarter of a second each: while the match loads, not in its first battle
		for key in ["soldier", "machineGunTeam", "rocketSoldier"]: _sheet(key)

func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if not on or camera == null: return
	_turn += 1
	for key in _baking.keys():
		var until := Time.get_ticks_usec() + BAKE_TIME
		var done := false
		while not done and Time.get_ticks_usec() < until: done = _bake_on(_baking[key])
		if done: _bake_end(key)
	_step = 0.0 if w.match_stopped() else delta
	for b in _batches.values(): b.n = 0
	drawn = 0
	var view: Transform3D = camera.global_transform.affine_inverse()
	var size: Vector2 = get_viewport().get_visible_rect().size
	var up: float = tan(deg_to_rad(camera.fov) * 0.5)
	var across: float = up * size.x / maxf(size.y, 1.0)
	var still: bool = w.match_stopped()
	for u in w.units:
		if not u.has("squad") or (u.dead and not u.get("captive", false)): continue
		if not u.node.visible or u.get("garrison_building") != null or u.get("stowed", false) or not u.model.visible:   # (inside a building or a bunker)
			if u.has("mates"): u.erase("mates")
			continue
		var from: Vector3 = view * u.node.position
		if from.z > 8.0 or -from.z > SEE or absf(from.x) > -from.z * across + 9.0 or absf(from.y) > -from.z * up + 9.0:
			continue
		var far := from.length()
		# From far off the men think every other frame, and men at rest now and then; between, each goes on as he was going.
		var every := 1
		if not still and u.has("mates") and not u.has("blast"):
			if u.get("mates_rest", false) and not u.get("moving", false) and u.get("enemy") == null: every = REST_EVERY
			elif far > HALF_RATE: every = 2
		var owed: float = u.get("mates_owed", 0.0) + delta
		if every > 1 and (_turn + int(u.get("mates_turn", 0))) % every != 0:
			u.mates_owed = owed
			_coast(u, delta, far)
			continue
		u.mates_owed = 0.0
		owed = minf(owed, 0.15)
		_share = delta / owed if owed > 0.0 else 1.0
		_squad(u, 0.0 if still else owed, far, every)
		_share = 1.0
	_fallen(0.0 if still else delta, view)
	for b in _batches.values():
		b.mm.visible_instance_count = b.n
		if b.shade == null: continue
		if b.n == 0:
			b.shade.visible_instance_count = 0
			continue
		if b.shade.instance_count != b.mm.instance_count: b.shade.instance_count = b.mm.instance_count
		b.shade.visible_instance_count = b.n
		b.shade.buffer = b.mm.buffer

## A frame between two thoughts of a squad: everyone goes on as he was going.
func _coast(u: Dictionary, delta: float, far: float) -> void:
	var owner: int = u.owner
	var scale_by: float = u.model.scale.y
	for m in u.mates:
		if m.group < 0: continue
		_draw(m, owner, far, scale_by, m.group, m.rate * delta, m.still_at, m.v * float(u.mates_owed) if m.pace > 0.02 else Vector3.ZERO)

func _squad(u: Dictionary, delta: float, far: float, every := 1) -> void:
	var at: Vector3 = u.node.position
	var living: int = preload("res://scripts/squads.gd").men(u) if not u.dead else 1
	var men: Array = u.get("mates", [])
	if not u.has("mates") or (not men.is_empty() and w.game_time - float(u.get("mates_seen", 0.0)) > 1.0):
		men = _muster(u, living - 1)
	u.mates_seen = w.game_time
	var blast = u.get("blast")
	if blast != null:
		if w.game_time - float(blast.time) > 0.3: blast = null
		u.erase("blast")
	while men.size() > living - 1 and not u.dead:
		var i := _nearest(men, blast.at) if blast != null else randi() % men.size()
		_fall(u, men.pop_at(i), blast)
	while men.size() < living - 1:
		var new := _man(u, men)
		var door = u.get("joined_at")
		new.pos = at + ((door - at).normalized() * 6.0 if door != null and door.distance_to(at) > 6.0 else Vector3.ZERO)
		men.append(new)
	if men.is_empty(): return
	if blast != null:
		for m in men: _struck(m, blast, u.get("moving", false))
	var turned_by := 1.0 - exp(-2.5 * delta)
	u.squad_yaw = lerp_angle(float(u.get("squad_yaw", u.heading)), float(u.heading), turned_by)
	var turn := Basis(Vector3.UP, u.squad_yaw)
	var enemy = u.get("enemy")
	var fighting: bool = enemy != null and not enemy.get("dead", false) and is_instance_valid(enemy.get("node") if enemy.has("node") else null)
	var kneeling: bool = is_instance_valid(u.get("stance_mod")) and u.stance_mod.blend > 0.3
	var pinned: bool = w.soldiers != null and w.soldiers.pinned(u)
	var speed: float = float(u.get("cur_speed", u.speed))
	var marching: bool = u.get("moving", false) and speed > 0.6
	var top: float = maxf(speed, 3.0) * 1.35 + 1.0
	if pinned: top *= 0.6
	var scale_by: float = u.model.scale.y
	# In a trench, or busy at one, each man has his own place along it (fortifications.gd).
	var post: Dictionary = w.fortifications.ground_of(u) if w.fortifications != null else {}
	var covered: bool = not post.is_empty() or (w.soldiers != null and w.soldiers.in_cover(u))
	if delta > 0.0: u.mates_still = 0.0 if marching or fighting else float(u.get("mates_still", 0.0)) + delta
	if fighting and not marching: u.mates_fight = float(u.get("mates_fight", 0.0)) + delta
	else: u.mates_fight = 0.0
	var form := LINE if fighting else (FILES if marching and not u.get("attack_move", false) else SLOTS)
	if not marching and not fighting and u.mates_still < 0.8: form = u.get("mates_form", SLOTS)   # (they run up before they spread out)
	u.mates_form = form
	var trail: PackedVector3Array = _trail(u, at, marching)
	if (_turn + int(u.get("mates_turn", 0))) % 15 < every or not u.has("mates_around"): u.mates_around = _around(u, at)
	var around: Array = u.mates_around
	var danger := false            # a hull on the move close by
	for o in around: danger = danger or (o[5] != null and float(o[5].get("cur_speed", 0.0)) > 1.0)
	var resting: bool = not marching and not fighting and not pinned and not danger and float(u.mates_still) > 6.0
	var clip_speed: float = float(u.get("clip_speed", 3.2))
	for i in range(men.size()):
		var m: Man = men[i]
		if m.air:
			_fly(m, delta)
			if m.air:
				_draw(m, int(u.owner), far, scale_by, THROWN, 6.0 * delta)
				continue
			m.down = 1.0
		var slot := Vector3(form[m.place % form.size()][0], 0, form[m.place % form.size()][1]) + m.loose
		if (_turn + i * 5) % 24 < every:
			m.tight = 1.0 if w.open_ground(at + turn * slot) else 0.3
		var to: Vector3
		if not post.is_empty(): to = w.fortifications.seat_at(post.ent, int(post.first) + 1 + i, int(post.count))
		elif marching and trail.size() > 1: to = _behind(trail, at, -slot.z, slot.x * m.tight)
		else: to = at + turn * (slot * m.tight)
		if post.is_empty() and (_turn + i) % (3 if marching or danger or m.pace > 0.0 or m.push != Vector3.ZERO else 16) < every: m.push = _room(m, men, i, at, around, u)
		if post.is_empty() and not marching: to = _clear_of(to, around)
		var gap := to - m.pos
		gap.y = 0.0
		var d := gap.length()
		# Does he lie down? Under fire in the open everyone does; in a long fight one in four chooses to; after a blast for a moment.
		m.dazed = maxf(0.0, m.dazed - delta)
		var far_off: bool = d > (2.6 if pinned else 1.4)
		var lies: bool = m.dazed > 0.0 or (post.is_empty() and not marching and not far_off and ((pinned and not covered) or (float(u.mates_fight) > 1.6 + m.place * 0.3 and m.place % 4 == 3 and not covered)))
		m.down = move_toward(m.down, 1.0 if lies else 0.0, delta / (LIE_DOWN if lies else GET_UP))
		var pace := 0.0
		if d > (0.25 if m.pace > 0.3 else (0.9 if post.is_empty() else 0.35)) and m.down <= 0.0:
			if m.pace <= 0.3 and marching and m.wait > 0.0: m.wait -= delta   # the word goes round: not all are off at once
			else: pace = minf(d * 2.4, top * m.legs * (1.0 if d < 7.0 else 1.3))
		elif not marching: m.wait = 0.08 + 0.4 * m.tone * m.tone
		var want := Vector3.ZERO
		if d > 0.01: want = gap / d * pace
		if m.flees: want = Vector3.ZERO
		if m.down < 0.5: want += m.push
		m.v = m.v.move_toward(want, ACCEL * delta)
		m.pace = m.v.length()
		if m.pace > 0.02:
			var step := m.v * delta
			if pace > 0.0 and m.push == Vector3.ZERO and step.length() > d: step = gap
			m.pos += step
		var face: float = u.heading
		if m.pace > 0.7: face = atan2(m.v.x, m.v.z)
		elif fighting: face = atan2(enemy.node.position.x - m.pos.x, enemy.node.position.z - m.pos.z)
		elif post.is_empty() and float(u.mates_still) > 2.0: face = float(u.squad_yaw) + atan2(slot.x, slot.z + 1.6)   # all-round watch
		m.yaw = lerp_angle(m.yaw, face, 1.0 - exp(-(9.0 if m.down < 0.5 else 3.0) * delta))
		m.pos.y = w.height_at(m.pos.x, m.pos.z)
		if m.down > 0.0 and m.down < 1.0:
			_draw(m, int(u.owner), far, scale_by, DOWN, 0.0, m.down * (DOWN_FRAMES - 1))
		elif m.down >= 1.0:
			_draw(m, int(u.owner), far, scale_by, PRONE, delta * 8.0 if fighting else 0.0)
		elif m.pace > 0.7:
			# The feet keep to the ground: each gait covers so much of it in one round of its clip.
			if pinned: _draw(m, int(u.owner), far, scale_by, LOW, delta * m.pace * 12.0 / (0.717 * clip_speed))
			elif m.pace < (RUNS_FROM if m.group == RUN else RUNS_FROM + 0.5): _draw(m, int(u.owner), far, scale_by, WALK, delta * m.pace * 12.0 / (0.667 * clip_speed))
			else: _draw(m, int(u.owner), far, scale_by, RUN, delta * m.pace * 16.0 / clip_speed)
		elif fighting:
			var low: bool = false if not post.is_empty() else (kneeling or m.odd)   # behind a parapet he stands to fire
			_draw(m, int(u.owner), far, scale_by, KNEEL_SHOOT if low else SHOOT, delta * 8.0)
		else:
			var low: bool = not post.is_empty() or kneeling or (float(u.mates_still) > 3.0 + m.place * 0.4 and m.place % 3 == 1)
			if low: _draw(m, int(u.owner), far, scale_by, KNEEL, delta)
			elif float(u.mates_still) > 1.5: _draw(m, int(u.owner), far, scale_by, SCAN, delta * (1.3 + 0.4 * m.tone))
			else: _draw(m, int(u.owner), far, scale_by, IDLE, delta * 2.0)
		if m.pace > 0.0 or m.down > 0.0 or m.push != Vector3.ZERO: resting = false
	u.mates_rest = resting

## The marks the leader leaves as he goes, the newest last: his men follow them round the corners he took.
func _trail(u: Dictionary, at: Vector3, marching: bool) -> PackedVector3Array:
	var trail: PackedVector3Array = u.get("mates_trail", PackedVector3Array())
	if trail.is_empty() or trail[-1].distance_squared_to(at) > 400.0:
		# Nothing walked yet: as if he had come from straight behind.
		trail.clear()
		var back := Vector3(sin(float(u.heading)), 0, cos(float(u.heading))) * TRAIL_STEP
		for i in range(TRAIL, 0, -1): trail.append(at - back * i)
		u.mates_trail = trail
	elif marching and trail[-1].distance_squared_to(at) > TRAIL_STEP * TRAIL_STEP:
		trail.append(at)
		if trail.size() > TRAIL: trail.remove_at(0)
		u.mates_trail = trail
	return trail

## The point `back` metres behind the leader along his tracks, and `side` metres to the side of them.
static func _behind(trail: PackedVector3Array, at: Vector3, back: float, side: float) -> Vector3:
	var from := at
	var left := back
	var way := Vector3.ZERO
	for i in range(trail.size() - 1, -1, -1):
		var leg := from - trail[i]
		leg.y = 0.0
		var long := leg.length()
		if long < 0.01: continue
		way = leg / long
		if long >= left:
			from -= way * left
			left = 0.0
			break
		left -= long
		from = trail[i]
	from -= way * left
	return from + Vector3(way.z, 0, -way.x) * side

## What a man has to go round: [middle, along its length, half the length, half the width, its speed along it, the hull's node].
func _around(u: Dictionary, at: Vector3) -> Array:
	var out := []
	var cx := floori(at.x / w.GRID)
	var cz := floori(at.z / w.GRID)
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			for other in w.grid.get(Vector2i(cx + dx, cz + dz), []):
				if other.get("vehicle", false) and not other.get("fly", false) and not other.get("naval", false) and out.size() < OBSTACLES:
					out.append([other.node.position, Vector3(sin(other.heading), 0, cos(other.heading)), 4.0, 2.2, 0.0, other])
	if w.soldiers != null:
		for t in w.soldiers.trees_near(at, 9.0):
			if out.size() >= OBSTACLES: break
			out.append([t, Vector3.FORWARD, 0.75, 0.75, 0.0, null])
	return out

## The push on a man out of what he stands in or what comes at him, in m/s.
func _room(m: Man, men: Array, i: int, leader: Vector3, around: Array, _u: Dictionary) -> Vector3:
	var push := Vector3.ZERO
	m.flees = false
	for k in range(-1, men.size()):
		if k == i or (k >= 0 and men[k].air): continue
		var away: Vector3 = m.pos - (leader if k < 0 else men[k].pos)
		away.y = 0.0
		var d2 := away.length_squared()
		if d2 > 0.81: continue
		if d2 < 0.0001:
			away = Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * 0.01
			d2 = 0.0001
		var d := sqrt(d2)
		push += away / d * (0.9 - d) * 3.2
	for o in around:
		var hull = o[5]
		if hull != null and is_instance_valid(hull.get("node")):
			o[0] = hull.node.position
			o[1] = Vector3(sin(hull.heading), 0, cos(hull.heading)) * float(hull.get("gear", 1.0))
			o[4] = float(hull.get("cur_speed", 0.0)) if not hull.dead or hull.get("coasting", false) else 0.0
		var rel: Vector3 = m.pos - o[0]
		var along: float = rel.dot(o[1])
		if o[4] > 1.0 and along > 0.0: along = maxf(0.0, along - o[4] * 0.7)   # it will be there in a moment
		var side: Vector3 = Vector3(o[1].z, 0, -o[1].x)
		var across: float = rel.dot(side)
		var e := sqrt(along * along / (o[2] * o[2]) + across * across / (o[3] * o[3]))
		if e >= 1.0: continue
		if o[4] > 1.0:   # he jumps clear of it
			m.flees = true
			push += side * (1.0 if across >= 0.0 else -1.0) * (3.0 + 3.0 * (1.0 - e))
		else:
			var out := Vector3(rel.x, 0, rel.z)
			push += (out.normalized() if out.length() > 0.05 else side) * (1.0 - e) * 5.0
	return push.limit_length(6.0)

## A place to stand, moved out of a hull or a tree that stands in it.
static func _clear_of(to: Vector3, around: Array) -> Vector3:
	for o in around:
		var rel: Vector3 = to - o[0]
		rel.y = 0.0
		var side: Vector3 = Vector3(o[1].z, 0, -o[1].x)
		var along: float = rel.dot(o[1])
		var across: float = rel.dot(side)
		var e := sqrt(along * along / (o[2] * o[2]) + across * across / (o[3] * o[3]))
		if e < 1.05:
			if e < 0.05: to = o[0] + side * (o[3] * 1.05)
			else: to = o[0] + rel * (1.05 / e)
	return to

# ---------------------------------------------------------------- blasts

static func _nearest(men: Array, at: Vector3) -> int:
	var best := 0
	for i in range(men.size()):
		if men[i].pos.distance_squared_to(at) < men[best].pos.distance_squared_to(at): best = i
	return best

## How hard the blast that reached the leader (motion.gd shove) strikes this man, where he stands.
static func _force(m: Man, blast: Dictionary) -> float:
	return clampf(float(blast.strength) * pow((float(blast.far) + 2.0) / (m.pos.distance_to(blast.at) + 2.0), 1.6), 0.0, 1.2)

func _struck(m: Man, blast: Dictionary, marching: bool) -> void:
	var k := _force(m, blast)
	if k > 0.5: _throw(m, blast.at, k * 0.75)
	elif k > 0.25 and not marching: m.dazed = maxf(m.dazed, 0.5 + k * 2.0 + randf() * 0.6)   # (on the move they run on, low)

## Off his feet and through the air, turning over.
static func _throw(m: Man, at: Vector3, k: float) -> void:
	var away := m.pos - at
	away.y = 0.0
	away = away.normalized() if away.length() > 0.05 else Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized()
	m.v = away.rotated(Vector3.UP, randf_range(-0.35, 0.35)) * randf_range(3.0, 5.5) * k + Vector3.UP * randf_range(5.0, 7.5) * k
	m.air = true
	m.spin = randf_range(3.0, 7.0) * (1.0 if randf() < 0.5 else -1.0) * k
	m.turned = 0.0
	m.tilt = Vector3(away.z, 0, -away.x)
	m.dazed = 0.4 + randf() * 1.1
	m.yaw = atan2(away.x, away.z) + (PI if randf() < 0.5 else 0.0)

## One step of his flight: an arc, a bounce, a slide to rest.
func _fly(m: Man, delta: float) -> void:
	m.v.y -= GRAVITY * delta
	m.pos += m.v * delta
	m.turned += m.spin * delta
	var floor_y: float = w.height_at(m.pos.x, m.pos.z)
	if m.pos.y > floor_y or m.v.y > 0.0: return
	m.pos.y = floor_y
	if m.v.y < -6.5:
		m.v = Vector3(m.v.x * 0.55, -m.v.y * 0.22, m.v.z * 0.55)
		m.spin *= 0.5
		return
	m.air = false
	m.v = Vector3(m.v.x, 0, m.v.z) * 0.6
	m.pace = m.v.length()

## The whole squad in its places, with nobody running up: when the camera comes to it.
func _muster(u: Dictionary, count: int) -> Array:
	var men := []
	for i in range(count): men.append(_man(u, men))
	u.mates = men
	_mustered += 1
	u.mates_turn = _mustered       # (so that they don't all think in the same frame)
	u.squad_yaw = u.heading
	return men

func _man(u: Dictionary, men: Array) -> Man:
	var taken := {}
	for other in men: taken[other.place] = true
	var place := 0
	while taken.has(place): place += 1
	var m := Man.new()
	m.place = place
	var base: String = u.key if BESIDE.has(u.key) else preload("res://scripts/additional_factions.gd").base(u.key)
	var kinds: Array = BESIDE.get(base, [base if People.has(base) else "soldier"])
	m.key = kinds[mini(place, kinds.size() - 1)]
	var s: Array = SLOTS[place % SLOTS.size()]
	m.loose = Vector3(randf_range(-0.28, 0.28), 0, randf_range(-0.35, 0.35))
	m.legs = randf_range(0.93, 1.07)
	m.pos = u.node.position + Basis(Vector3.UP, u.heading) * (Vector3(s[0], 0, s[1]) + m.loose)
	m.yaw = u.heading
	m.phase = randf()
	m.odd = place % 2 == 0
	m.tone = randf_range(-1.0, 1.0)
	return m

# ---------------------------------------------------------------- the fallen

func _fall(u: Dictionary, m: Man, blast = null) -> void:
	if fallen.size() > 160: fallen.pop_front()
	var f := {"man": m, "owner": int(u.owner), "t": 0.0, "scale": u.model.scale.y, "of": u, "clip": DEATH, "flat": m.down > 0.4}
	# He falls the way the round that hit him went: over backwards, round on his side, or on his face if it came from behind or he was running.
	var from = u.get("hit_from")
	var way := Vector3(sin(m.yaw), 0, cos(m.yaw))
	var facing := 1.0 if from == null else way.dot((from - m.pos).normalized())
	var r := randf()
	if m.pace > 2.0: f.clip = DEATH_FRONT if r < 0.65 else DEATH_SIDE
	elif facing < -0.2: f.clip = DEATH_FRONT
	elif r < 0.45: f.clip = DEATH_SIDE
	if f.flat: f.clip = DEATH_FRONT
	if blast != null: _hurl(f, blast)
	fallen.append(f)

func _hurl(f: Dictionary, blast: Dictionary) -> void:
	var k := _force(f.man, blast)
	if k < 0.28: return
	_throw(f.man, blast.at, clampf(k * 1.1, 0.5, 1.15))
	f.clip = DEATH_FRONT if randf() < 0.5 else DEATH
	f.flat = true   # he lands lying

func wiped_out(u: Dictionary) -> void:
	if not on or u.get("captive", false): return
	for m in u.get("mates", []): _fall(u, m)
	u.erase("mates")

func _fallen(delta: float, view: Transform3D) -> void:
	for i in range(fallen.size() - 1, -1, -1):
		var f: Dictionary = fallen[i]
		var m: Man = f.man
		if f.t < 0.3 and f.of != null and f.of.get("blast") != null:   # (the blast that killed the squad is told only after its death)
			if w.game_time - float(f.of.blast.time) < 0.3 and not m.air: _hurl(f, f.of.blast)
			f.of = null
		if m.air: _fly(m, delta)
		else:
			f.t += delta
			if m.pace > 0.05:   # his own way carries him a step further
				m.pos += m.v * delta
				m.v = m.v.move_toward(Vector3.ZERO, 7.0 * delta)
				m.pace = m.v.length()
				m.pos.y = w.height_at(m.pos.x, m.pos.z)
		if f.t > LIE + 4.0:
			fallen.remove_at(i)
			continue
		var from: Vector3 = view * m.pos
		if from.z > 4.0 or -from.z > SEE: continue
		var sunk: float = maxf(0.0, f.t - LIE) * 0.3
		m.pos.y -= sunk
		if m.air: _draw(m, f.owner, from.length(), f.scale, THROWN, 6.0 * delta)
		else: _draw(m, f.owner, from.length(), f.scale, f.clip, 0.0, float(DEATH_FRAMES - 1) * (1.0 if f.flat else minf(f.t / 1.35, 1.0)))
		m.pos.y += sunk

func muzzle(u: Dictionary, leader: Vector3, dir: Vector3) -> Vector3:
	if not on or not u.has("mates") or u.mates.is_empty() or w.game_time - float(u.get("mates_seen", -10.0)) > 0.5: return leader
	var i: int = randi() % (int(u.mates.size()) + 1)
	if i == u.mates.size() or u.mates[i].pace > 0.8 or u.mates[i].air: return leader
	return u.mates[i].pos + Vector3.UP * (0.35 if u.mates[i].down > 0.5 else (1.0 if u.mates[i].odd and u.get("garrisoned_in") == null else 1.45)) + dir * (1.5 if u.mates[i].down > 0.5 else 0.75)

# ---------------------------------------------------------------- drawing

## Draws `m` in the clip that begins at frame `group` of the sheet, `on_by` frames further than last time, or at frame `at_frame` of it.
## Going from one clip into another his limbs pass over in a moment instead of jumping.
func _draw(m: Man, owner: int, far: float, scale_by: float, group: int, on_by: float, at_frame := -1.0, ahead := Vector3.ZERO) -> void:
	if group != m.group:
		if m.group >= 0:
			m.was = m.frame
			m.fade = 1.0
			var count_was: int = FRAMES.get(m.group, 0)
			var count_new: int = FRAMES.get(group, 0)
			m.phase = m.phase / count_was * count_new if count_was >= 12 and count_new >= 12 else (randf() * count_new)   # (from a walk into a run he keeps step)
		else: m.phase = randf() * float(FRAMES.get(group, 1))
		m.group = group
	var a: float
	var b: float
	var mix_by: float
	if at_frame >= 0.0:
		a = group + floorf(at_frame)
		b = group + ceilf(at_frame)
		mix_by = at_frame - floorf(at_frame)
	else:
		var count: int = FRAMES[group]
		m.phase = fposmod(m.phase + on_by * _share, count)
		a = group + int(m.phase) % count
		b = group + (int(m.phase) + 1) % count
		mix_by = m.phase - floorf(m.phase)
	if _step > 0.0: m.rate = on_by * _share / _step
	m.still_at = at_frame
	m.frame = b if mix_by > 0.5 else a
	if m.fade > 0.0:
		b = m.frame
		a = m.was
		mix_by = 1.0 - m.fade
		m.fade = maxf(0.0, m.fade - _step / FADE)
	if not drawing: return
	if not _sheets.has(m.key):
		if not _baking.has(m.key) and _baking.is_empty(): _baking[m.key] = _bake_start(m.key)
		return
	var level := 0 if far < NEAR else (1 if far < SHADOWS else 2)
	if m.level != level or m.owner != owner:
		var tag := "%s|%d|%d" % [m.key, owner, level]
		if not _batches.has(tag): _batches[tag] = _batch(m.key, owner, level)
		m.batch = _batches[tag]
		m.level = level
		m.owner = owner
	var batch: Dictionary = m.batch
	if batch.n >= batch.mm.instance_count:
		if batch.n >= 1024: return
		var kept: PackedFloat32Array = batch.mm.buffer
		batch.mm.instance_count = batch.n * 2   # (growing it empties it)
		kept.append_array(kept)   # (twice as long, and white all through)
		batch.mm.buffer = kept
	var stands := Basis(Vector3.UP, m.yaw).scaled(Vector3.ONE * scale_by)
	if not m.air and group in LYING:   # he lies along the slope, not level in it
		if m.lain.distance_squared_to(m.pos) > 0.04:
			m.lain = m.pos
			m.slope = w.normal_at(m.pos.x, m.pos.z)
		stands = preload("res://scripts/dead_weight.gd").laid(stands, m.slope, m.down if group == DOWN else 1.0)
	if m.air:   # he turns over about his middle
		var over := Basis(m.tilt, m.turned)
		batch.mm.set_instance_transform(batch.n, Transform3D(over * stands, m.pos + Vector3.UP * (1.0 + 0.25) - over * Vector3.UP * 1.0 + ahead))
	else: batch.mm.set_instance_transform(batch.n, Transform3D(stands, m.pos + ahead))
	batch.mm.set_instance_custom_data(batch.n, Color(a, b, mix_by, m.tone))
	batch.n += 1
	drawn += 1

func _batch(key: String, owner: int, level: int) -> Dictionary:
	var sheet := _sheet(key)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true   # (left out, the OpenGL renderer reads the instance colour as black: black men)
	mm.use_custom_data = true
	mm.mesh = sheet.near if level == 0 else sheet.far
	mm.instance_count = 32
	for i in range(32): mm.set_instance_color(i, Color.WHITE)
	mm.visible_instance_count = 0
	mm.custom_aabb = AABB(Vector3(-8000, -200, -8000), Vector3(16000, 600, 16000))   # which men are in view is settled above
	var worn := _dress(key, owner, sheet)
	var shade: MultiMesh = null
	_stand(mm, worn, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	if level < 2:   # the shadow of a man needs far fewer triangles, and is drawn once more for every split of the sun's shadow
		shade = mm.duplicate()
		shade.mesh = sheet.shade
		_stand(shade, worn, GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY)
	return {"mm": mm, "shade": shade, "n": 0}

func _stand(mm: MultiMesh, worn: Material, shadow: GeometryInstance3D.ShadowCastingSetting) -> void:
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = worn
	node.cast_shadow = shadow
	add_child(node)

func _person(key: String, owner: int) -> Node3D:
	return w.dressed_person(key, owner, 0.0)

## The palette of one nation's `key`, read from the material the leader himself wears: a row for each role of the welded figure
## (welded.gd people_material; import/weld_unit.gd marks every vertex with its role).
func _dress(key: String, owner: int, sheet: Dictionary) -> ShaderMaterial:
	var person := _person(key, owner)
	var worn: ShaderMaterial = person.find_children("*", "MeshInstance3D", true, false)[0].get_surface_override_material(0)
	var paint: PackedColorArray = worn.get_shader_parameter("role_paint")
	var finish: PackedVector4Array = worn.get_shader_parameter("role_kind")
	var tone := PackedVector4Array()
	var nature := PackedVector4Array()
	tone.resize(ROLES)
	nature.resize(ROLES)
	for role in range(paint.size()):
		var c := paint[role].srgb_to_linear()
		var k := finish[role]
		tone[role] = Vector4(c.r, c.g, c.b, 1.0 if Welded.PEOPLE_ROLES[role] == "skin" else 0.0)
		nature[role] = Vector4(0.0, 0.0, 1.0 - k.y, k.x) if k.w > 1.5 else Vector4(1.0, k.x, k.y, 0.0)
	var out := ShaderMaterial.new()
	out.shader = preload("res://shaders/squad.gdshader")
	for name in ["camo_kind", "camo_b", "camo_c", "noise_tex", "soil"]:
		if worn.get_shader_parameter(name) != null: out.set_shader_parameter(name, worn.get_shader_parameter(name))
	person.free()
	out.set_shader_parameter("tone", tone)
	out.set_shader_parameter("nature", nature)
	out.set_shader_parameter("places", sheet.places)
	out.set_shader_parameter("normals", sheet.normals)
	out.set_shader_parameter("rows", sheet.rows)
	return out

## The model of `key` as one mesh, with every frame of its clips in two textures. Made once: at the start of the match for the common
## kinds, and for the others a few poses a frame from the first time such a man is seen (all at once it held the game up).
func _sheet(key: String) -> Dictionary:
	if not _sheets.has(key):
		if not _baking.has(key): _baking[key] = _bake_start(key)
		while not _bake_on(_baking[key]): pass
		_bake_end(key)
	return _sheets[key]

func _bake_start(key: String) -> Dictionary:
	var person := _person(key, 0)
	add_child(person)
	var player: AnimationPlayer = person.find_children("*", "AnimationPlayer", true, false)[0]
	var rig: Skeleton3D = person.find_children("*", "Skeleton3D", true, false)[0]
	var kneel := preload("res://scripts/soldier_stance.gd").new()
	kneel.active = false
	rig.add_child(kneel)
	player.active = true
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	person.visible = false
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	return {"person": person, "player": player, "rig": rig, "kneel": kneel, "parts": person.find_children("*", "MeshInstance3D", true, false),
		"arrays": arrays, "places": PackedVector3Array(), "normals": PackedVector3Array(), "rows": 0, "row": 0, "frame": 0}

## One more pose. True when there are no more.
func _bake_on(job: Dictionary) -> bool:
	if job.row >= SHEET.size(): return true
	var row: Array = SHEET[job.row]
	var player: AnimationPlayer = job.player
	var rig: Skeleton3D = job.rig
	var clip: String = w.find_clip(player, [row[0]])
	if clip == "": clip = w.find_clip(player, ["idle_gun"])
	var length: float = player.get_animation(clip).length
	rig.reset_bone_poses()   # (the clips turn the bones and never move them: a kneel would stay)
	player.play(clip)
	player.seek(length * job.frame / (row[3] - 1 if row[0] in ONCE else row[3]), true)
	if row[4]:
		job.kneel.want = 1.0
		job.kneel.blend = 1.0
		job.kneel._process_modification_with_delta(0.0)
	rig.force_update_all_bone_transforms()
	rig.notification(Skeleton3D.NOTIFICATION_UPDATE_SKELETON)   # the bake reads what the renderer was last told
	var at := PackedVector3Array()
	var up := PackedVector3Array()
	var arrays: Array = job.arrays
	var first := arrays[Mesh.ARRAY_VERTEX] == null
	for mi in job.parts:
		var posed: ArrayMesh = mi.bake_mesh_from_current_skeleton_pose()
		var place := _within(mi, job.person)
		for s in range(posed.get_surface_count()):
			var a := posed.surface_get_arrays(s)
			if first: _join(arrays, a, mi.mesh.surface_get_arrays(s), at.size())
			at.append_array(place * (a[Mesh.ARRAY_VERTEX] as PackedVector3Array))
			up.append_array(Transform3D(place.basis.orthonormalized(), Vector3.ZERO) * (a[Mesh.ARRAY_NORMAL] as PackedVector3Array))
	if first:
		job.rows = ceili(at.size() / float(WIDTH))
		arrays[Mesh.ARRAY_VERTEX] = at.duplicate()
		arrays[Mesh.ARRAY_NORMAL] = up.duplicate()
	at.resize(job.rows * WIDTH)
	up.resize(job.rows * WIDTH)
	job.places.append_array(at)
	job.normals.append_array(up)
	job.frame += 1
	if job.frame >= row[3]:
		job.frame = 0
		job.row += 1
	return job.row >= SHEET.size()

func _bake_end(key: String) -> void:
	var job: Dictionary = _baking[key]
	_baking.erase(key)
	job.person.queue_free()
	remove_child(job.person)
	var sheet := {"rows": job.rows, "places": _texture(job.places), "normals": _texture(job.normals)}
	sheet.near = _mesh(job.arrays, job.arrays[Mesh.ARRAY_INDEX])
	sheet.far = _mesh(job.arrays, _coarse(job.arrays, 0.2))
	sheet.shade = _mesh(job.arrays, _coarse(job.arrays, 0.05))
	_sheets[key] = sheet

func _within(mi: Node3D, top: Node3D) -> Transform3D:
	# (a skinned part stands where its skeleton stands, whatever its own place)
	var t := Transform3D.IDENTITY
	var n: Node = mi.get_node(mi.skeleton) if mi is MeshInstance3D and mi.skin != null else mi
	while n != top:
		if n is Node3D: t = (n as Node3D).transform * t
		n = n.get_parent()
	return t

func _join(into: Array, a: Array, original: Array, first: int) -> void:
	var count: int = (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var uv = original[Mesh.ARRAY_TEX_UV] if original[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
	uv.resize(count)
	var colour = original[Mesh.ARRAY_COLOR]
	if colour == null:
		colour = PackedColorArray()
		colour.resize(count)
		colour.fill(Color.WHITE)
	var number := PackedVector2Array()
	number.resize(count)
	var marks: PackedByteArray = original[Mesh.ARRAY_CUSTOM0]   # the role each vertex wears (welded.gd)
	for i in range(count): number[i] = Vector2(marks[i * 4], first + i)
	var index := PackedInt32Array(a[Mesh.ARRAY_INDEX])
	for i in range(index.size()): index[i] += first
	for pair in [[Mesh.ARRAY_TEX_UV, uv], [Mesh.ARRAY_COLOR, colour], [Mesh.ARRAY_TEX_UV2, number], [Mesh.ARRAY_INDEX, index]]:
		if into[pair[0]] == null: into[pair[0]] = pair[1]
		else: into[pair[0]].append_array(pair[1])

func _mesh(arrays: Array, index: PackedInt32Array) -> ArrayMesh:
	var a := arrays.duplicate()
	a[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return mesh

## Fewer triangles, no less than `share` of them, over the same vertices, so that the same textures move them.
func _coarse(arrays: Array, share: float) -> PackedInt32Array:
	var tool := ImporterMesh.new()
	tool.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
	tool.generate_lods(60.0, 25.0, [])
	var whole: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var best := whole
	for i in range(tool.get_surface_lod_count(0)):
		var index := tool.get_surface_lod_indices(0, i)
		if index.size() < best.size() and index.size() >= whole.size() * share: best = index
	return best

func _texture(points: PackedVector3Array) -> ImageTexture:
	var image := Image.create_from_data(WIDTH, points.size() / WIDTH, false, Image.FORMAT_RGBF, points.to_byte_array())
	image.convert(Image.FORMAT_RGBAH)
	return ImageTexture.create_from_image(image)

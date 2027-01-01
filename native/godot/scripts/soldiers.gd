extends RefCounted
## How foot soldiers look after themselves in a fight.
##
##   Cover        A squad in a firefight steps behind the nearest wall, hull, wreck or tree that
##                stands between it and its enemy and still leaves it a shot. Behind it, direct
##                fire from that side does 40% less.
##   Suppression  Rounds passing close and shells bursting near pin soldiers down: they hunch,
##                crawl instead of running, shoot slower and miss more, but are harder to hit.
##                It wears off in a few seconds; veterans shake it off sooner.
##   Wounded      About a third of the soldiers who fall are wounded, not killed. A medic (or the
##                nearest idle comrade) runs out, drags the wounded man back and patches him up;
##                he rejoins with part of his health. Unreached, he dies in under a minute.
##   Surrender    A badly hurt, pinned squad with no friend near and the enemy all round it lays
##                down its arms. Prisoners tell what they know (espionage.gd), and can be exchanged
##                (diplomatic_contacts.gd).
##
## The player and every rival live by the same rules. Orders always win: a squad told to move moves.
const COVER_REACH := 9.0        # how far a squad goes for cover
const COVER_TAKEN := 0.6        # damage from the covered side
const COVER_HOLD := 1.2         # it is still in cover this close to its spot
const COVER_EVERY := 2.5        # seconds between looks for cover
const PINNED := 0.55            # suppression from which a squad is pinned
const CALM := 0.22              # suppression lost each second
const PINNED_TAKEN := 0.8
const PINNED_AIM := 0.6
const PINNED_RELOAD := 1.35
const PINNED_PACE := 0.45
const WOUNDED_SHARE := 0.34     # of soldiers shot
const WOUNDED_BLAST := 0.16     # of soldiers caught by a blast
const BLEED := 55.0             # seconds a wounded man lasts
const MEDIC_REACH := 60.0
const MATE_REACH := 24.0
const TREAT := {true: 2.5, false: 5.0}   # by a medic, by a comrade
const DRAG := 9.0               # metres he is dragged back before he is treated
const BACK_HP := 0.4
const MAX_WOUNDED := 40
const SURRENDER_HP := 0.4
const SURRENDER_REACH := 20.0
const TREE_CELL := 8.0
const Gait := preload("res://scripts/gait.gd")
const Stance := preload("res://scripts/soldier_stance.gd")
const Vet := preload("res://scripts/veterancy.gd")

var w: Node
var wounded: Array = []          # {unit, left, helper, stage: "wait"|"drag"|"treat", t, to}
var prisoners := {}              # captor -> {nation: count}
var rescued := 0                 # men brought back this match (all sides)
var _trees := {}                 # cell -> [Vector3]
var _solid := {}                 # the same, of what really stands in the way: trunks and boulders, not ferns
var _trees_ready := false
var _tick := 0.0

func _init(world: Node) -> void:
	w = world

static func is_foot(u: Dictionary) -> bool:
	return not u.get("vehicle", false) and not u.get("is_building", false) and not u.get("fly", false) and not u.get("naval", false)

static func _sheltered(u: Dictionary) -> bool:
	return u.get("garrison_building") != null or u.get("garrisoned_in") != null or u.get("digging") != null

# ---------------------------------------------------------------- suppression

func pinned(u: Dictionary) -> bool:
	return float(u.get("suppressed", 0.0)) >= PINNED

func suppress(u: Dictionary, amount: float) -> void:
	if u.dead or not is_foot(u):
		return
	var share := 1.0 - 0.18 * float(Vet.rank(u))
	if _sheltered(u):
		share *= 0.35
	elif in_cover(u):
		share *= 0.7
	if u.has("retreating"):
		share *= 0.4
	u.suppressed = minf(1.0, float(u.get("suppressed", 0.0)) + amount * share)

## A burst of small-arms fire at `target`, hit or miss: the men round it keep their heads down.
func shot_at(shooter: Dictionary, target: Dictionary) -> void:
	if target.get("is_building", false) or not is_foot(target):
		return
	var amount := 0.24 if str(shooter.key) in ["machineGunTeam", "ifv", "apc", "heavyAPC"] else 0.09
	if shooter.has("suppressing"):
		amount *= 1.8   # told to keep heads down (combat_drills.gd)
	if in_cover(target) and not covered_from(target, shooter):
		amount *= 2.0   # from the flank: his cover is on the wrong side
	suppress(target, amount)

## A shell, rocket or bomb bursting at `at`.
func burst(at: Vector3, radius: float, by: int) -> void:
	var reach := radius * 1.8 + 2.0
	for u in _near(at, reach):
		if not is_foot(u) or not w.hostile(by, u.owner):
			continue
		var d: float = u.node.position.distance_to(at)
		if d < reach:
			suppress(u, 0.65 * (1.0 - d / reach) + 0.1)

## How much of its aim, rate of fire and pace a squad keeps under fire.
func aim_mult(u: Dictionary) -> float:
	return PINNED_AIM if pinned(u) else 1.0

func reload_mult(u: Dictionary) -> float:
	return PINNED_RELOAD if pinned(u) else 1.0

# ---------------------------------------------------------------- cover

func in_cover(u: Dictionary) -> bool:
	var c = u.get("cover")
	if c == null or u.get("moving", false):
		return false
	return Vector2(u.node.position.x - c.spot.x, u.node.position.z - c.spot.z).length() < COVER_HOLD

## Whether what `u` hides behind stands between it and `source`.
func covered_from(u: Dictionary, source: Dictionary) -> bool:
	if source.get("fly", false) or not is_instance_valid(source.get("node")) or not (source.node is Node3D):
		return false
	var from: Vector3 = source.node.position - u.node.position
	from.y = 0.0
	return from.length_squared() > 1.0 and from.normalized().dot(u.cover.toward) > 0.35

## The share of a hit a squad takes: less behind cover on the side the shot came from, less when flat on the ground.
func taken_mult(u: Dictionary, source: Dictionary) -> float:
	if u.get("is_building", false) or not is_foot(u):
		return 1.0
	var m := 1.0
	if pinned(u) and not _sheltered(u):
		m *= PINNED_TAKEN
	if in_cover(u) and covered_from(u, source):
		m *= 0.4 if u.cover.get("heavy", false) else COVER_TAKEN   # a wall or a hull; a tree
	return m

## A new order: it leaves its cover (and whoever it was helping) and goes.
func ordered(u: Dictionary) -> void:
	u.erase("cover")
	u.erase("resume")
	if w.get("drills") != null:
		w.drills.ordered(u)
	if u.has("helping"):
		_release(u.helping)

func _tree_key(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / TREE_CELL), floori(p.z / TREE_CELL))

func _read_trees() -> void:
	_trees_ready = true
	_trees.clear()
	_solid.clear()
	for k in w.tree_parts:
		var at := Vector3(k.x, w.height_at(k.x, k.y), k.y)
		_trees.get_or_add(_tree_key(at), []).append([at, k])
		if not w.tree_parts[k].is_empty() and w.tree_parts[k][0][0].has_meta("stands"):
			_solid.get_or_add(_tree_key(at), []).append([at, k])

## Things near `at` that stop a bullet: [position, half-width].
func _screens(u: Dictionary, reach: float) -> Array:
	return screens_at(u.node.position, int(u.owner), reach)

## What grows round `at`, near enough for a hull there to touch: the keys of world.tree_parts.
func growth_near(at: Vector3) -> Array:
	if not _trees_ready:
		_read_trees()
	var out := []
	var c := _tree_key(at)
	var right := 1 if fposmod(at.x, TREE_CELL) > TREE_CELL * 0.5 else -1
	var down := 1 if fposmod(at.z, TREE_CELL) > TREE_CELL * 0.5 else -1
	for cell in [c, c + Vector2i(right, 0), c + Vector2i(0, down), c + Vector2i(right, down)]:
		for t in _trees.get(cell, []):
			out.append(t[1])
	return out

## Trunks and boulders within `reach` of `at`: what a man on foot goes round.
func trees_near(at: Vector3, reach: float) -> Array:
	var out := []
	if not _trees_ready:
		_read_trees()
	var span := ceili(reach / TREE_CELL)
	var c := _tree_key(at)
	for dz in range(-span, span + 1):
		for dx in range(-span, span + 1):
			for t in _solid.get(Vector2i(c.x + dx, c.y + dz), []):
				if t[0].distance_squared_to(at) < reach * reach and not (w.tree_parts.get(t[1], []) as Array).is_empty():
					out.append(t[0])
	return out

func screens_at(at: Vector3, owner: int, reach: float) -> Array:
	var out := []
	if not _trees_ready:
		_read_trees()
	var span := ceili(reach / TREE_CELL)
	var c := _tree_key(at)
	for dz in range(-span, span + 1):
		for dx in range(-span, span + 1):
			for t in _trees.get(Vector2i(c.x + dx, c.y + dz), []):
				if not (w.tree_parts.get(t[1], []) as Array).is_empty():   # (still standing)
					out.append([t[0], 0.5])
	for other in w.units:
		if not other.get("vehicle", false) or other.get("fly", false) or other.get("naval", false) or other.get("moving", false):
			continue
		if other.dead and other.get("wreck_retiring", false):
			continue
		if other.node.position.distance_squared_to(at) < (reach + 4.0) * (reach + 4.0) and (other.dead or other.owner == owner):
			out.append([other.node.position, 2.2])
	for b in w.buildings:
		if b.dead:
			continue
		var half: float = float(b.footprint) * 0.5
		if b.root.position.distance_squared_to(at) < (reach + half) * (reach + half):
			out.append([b.root.position, half])
	if w.fortifications != null:
		for e in w.fortifications.entries:
			if e.kind == "hedgehog" and e.built and e.pos.distance_squared_to(at) < reach * reach:
				out.append([e.pos, 1.0])
	return out

## Where `u` can stand with something solid between it and `threat`, a shot at it, and a short run: {spot, toward}, or {}.
func find_cover(u: Dictionary, threat: Dictionary) -> Dictionary:
	var at: Vector3 = u.node.position
	var foe: Vector3 = threat.node.position
	var best := {}
	var best_cost := COVER_REACH
	for s in _screens(u, COVER_REACH):
		var away: Vector3 = s[0] - foe
		away.y = 0.0
		if away.length() < 6.0:
			continue
		away = away.normalized()
		var spot: Vector3 = s[0] + away * (float(s[1]) + 0.9)
		if float(s[1]) > 1.5:
			spot += Vector3(-away.z, 0, away.x) * (float(s[1]) * 0.8 * (1.0 if fposmod(float(u.phase), 2.0) < 1.0 else -1.0))   # at the corner, to shoot round it
		var run := Vector2(spot.x - at.x, spot.z - at.z).length()
		if run >= best_cost or not w.open_ground(spot) or not w.clear_line(at, spot):
			continue
		if Vector2(spot.x - foe.x, spot.z - foe.z).length() - (float(threat.footprint) * 0.45 if threat.get("is_building", false) else 0.0) > float(u.range) * 0.97:
			continue
		if _taken(u, spot):
			continue
		best_cost = run
		spot.y = w.height_at(spot.x, spot.z)
		best = {"spot": spot, "toward": -away, "heavy": float(s[1]) > 0.8}
	return best

func _taken(u: Dictionary, spot: Vector3) -> bool:
	for other in _near(spot, 1.6):
		if not is_same(other, u) and is_foot(other):
			return true
		if not is_same(other, u) and other.get("cover") != null and other.cover.spot.distance_to(spot) < 2.8:
			return true
	return false

func _near(at: Vector3, reach: float) -> Array:
	var out := []
	var span := ceili(reach / w.GRID)
	var cx := floori(at.x / w.GRID)
	var cz := floori(at.z / w.GRID)
	for dz in range(-span, span + 1):
		for dx in range(-span, span + 1):
			for u in w.grid.get(Vector2i(cx + dx, cz + dz), []):
				if not u.dead and u.node.position.distance_to(at) < reach:
					out.append(u)
	return out

func _seek_cover(u: Dictionary) -> void:
	# Only a squad that is free to choose its ground: standing, or stopped by a fight on an attack-move.
	if u.key == "worker" or u.has("helping") or _sheltered(u) or u.get("moving", false) or u.get("forced", false) or u.has("ground_attack"):
		return
	if u.get("garrison_order") != null or u.get("board") != null or u.get("entering_fort") != null or u.get("digging_target") != null or u.has("clearing"):
		return
	if u.target != null and not (u.attack_move and u.get("holding", false)):
		return
	if u.enemy.dead or not is_instance_valid(u.enemy.node): return   # a ruin already cleared away
	if w.gap_to(u, u.enemy) > float(u.range):
		return
	if w.game_time < float(u.get("cover_at", 0.0)):
		return
	u.cover_at = w.game_time + COVER_EVERY + randf()
	var foe: Vector3 = u.enemy.node.position - u.node.position
	foe.y = 0.0
	if in_cover(u) and foe.normalized().dot(u.cover.toward) > 0.35:
		return
	var c := find_cover(u, u.enemy)
	if c.is_empty():
		return
	u.cover = c
	if Vector2(c.spot.x - u.node.position.x, c.spot.z - u.node.position.z).length() < 0.6:
		return
	if u.target != null:
		u.resume = u.target   # the attack-move goes on once the fight here is over
	u.target = c.spot
	u.attack_move = false
	u.path = PackedVector3Array()
	u.pace = INF
	u.best_rem = INF
	u.stall = 0.0
	u.stuck = 0
	u.holding = false

# ---------------------------------------------------------------- the wounded

## A soldier has fallen (world.kill): wounded rather than dead? True when he lies there for help to come.
func fallen(u: Dictionary, expended: bool) -> bool:
	if expended or u.get("stowed", false) or not is_foot(u) or not w.infantry_keys.has(u.key) or wounded.size() >= MAX_WOUNDED:
		return false
	if u.get("captive", false) or w.height_at(u.node.position.x, u.node.position.z) < float(w.map.seaLevel) + 0.3:
		return false
	var share := WOUNDED_BLAST if float(u.get("suppressed", 0.0)) > 0.0 and str(u.get("hit_by", "")) != "bullet" else WOUNDED_SHARE
	if randf() >= share:
		return false
	lay_down(u, BLEED)
	return true

func lay_down(u: Dictionary, left: float) -> void:
	u.casualty = true
	wounded.append({"unit": u, "left": left, "helper": null, "stage": "wait", "t": 0.0, "to": Vector3.INF})

func _release(c: Dictionary) -> void:
	if c.helper != null:
		c.helper.erase("helping")
		c.helper = null
	if c.stage != "treat":
		c.stage = "wait"

func _drop(c: Dictionary) -> void:
	_release(c)
	for i in range(wounded.size()):
		if is_same(wounded[i], c):   # by identity: these records refer to each other
			wounded.remove_at(i)
			return

func _helper_for(c: Dictionary) -> Variant:
	var man: Dictionary = c.unit
	var best = null
	var best_d := INF
	for u in _near(man.node.position, MEDIC_REACH):
		if u.owner != man.owner or not is_foot(u) or u.key == "worker" or u.has("helping") or _sheltered(u) or w.disabled(u):
			continue
		if u.target != null or u.get("board") != null or pinned(u):
			continue
		var medic: bool = u.key == "medic"
		var d: float = u.node.position.distance_to(man.node.position)
		if not medic and (d > MATE_REACH or u.get("forced", false) or (u.enemy != null and not _covered_by_mates(u))):
			continue
		d -= 100.0 if medic else 0.0
		if d < best_d:
			best_d = d
			best = u
	return best

## Someone else keeps the enemy busy while this one goes.
func _covered_by_mates(u: Dictionary) -> bool:
	var firing := 0
	for other in _near(u.node.position, 18.0):
		if other.owner == u.owner and other.enemy != null and not is_same(other, u) and other.dmg > 0.0 and not other.has("helping"):
			firing += 1
	return firing >= 2

func _step_wounded(c: Dictionary, delta: float) -> void:
	var man: Dictionary = c.unit
	if not is_instance_valid(man.get("node")) or not man.get("casualty", false):
		_drop(c)
		return
	if c.stage != "treat":
		c.left -= delta
	if c.left <= 0.0:
		man.erase("casualty")
		man.dead_time = 5.0    # he is gone: the body lies a moment longer (world.update_dead)
		_drop(c)
		return
	var h = c.helper
	if h != null and (h.dead or not h.has("helping") or w.disabled(h)):
		h.erase("helping")
		c.helper = null
		c.stage = "wait"
		h = null
	if h == null:
		c.t -= delta
		if c.t <= 0.0:
			c.t = 1.0
			h = _helper_for(c)
			if h != null:
				c.helper = h
				h.helping = c
				h.erase("cover")
				_send(h, man.node.position)
			elif _taken_prisoner(man):
				_drop(c)
		return
	var at: Vector3 = man.node.position
	match c.stage:
		"wait":
			if h.node.position.distance_to(at) < 1.8:
				c.stage = "drag"
				c.to = _shelter_from_fire(man)
				_send(h, c.to)
			elif h.target == null:
				_send(h, at)
		"drag":
			var back: Vector3 = at - h.node.position
			back.y = 0.0
			if back.length() > 1.1:
				var next: Vector3 = h.node.position + back.normalized() * 1.1
				man.node.position = Vector3(next.x, w.height_at(next.x, next.z), next.z)
			if h.target == null or h.node.position.distance_to(c.to) < 1.2:
				h.target = null
				c.stage = "treat"
				c.t = float(TREAT[h.key == "medic"])
		"treat":
			c.t -= delta
			if c.t <= 0.0:
				_recover(c)

func _send(h: Dictionary, to: Vector3) -> void:
	h.target = to
	h.attack_move = false
	h.enemy = null
	h.path = PackedVector3Array()
	h.pace = INF
	h.best_rem = INF
	h.stall = 0.0
	h.stuck = 0

## A few metres back from the nearest enemy, or where he lies when none is near.
func _shelter_from_fire(man: Dictionary) -> Vector3:
	var at: Vector3 = man.node.position
	var foe = null
	var best := 70.0
	for u in w.units:
		if u.dead or not w.hostile(man.owner, u.owner) or u.get("fly", false):
			continue
		var d: float = u.node.position.distance_to(at)
		if d < best:
			best = d
			foe = u
	if foe == null:
		return at
	var away: Vector3 = at - foe.node.position
	away.y = 0.0
	away = away.normalized() if away.length() > 0.1 else Vector3.BACK
	for turn in [0.0, 0.6, -0.6, 1.2, -1.2]:
		var p: Vector3 = at + away.rotated(Vector3.UP, turn) * DRAG
		if w.open_ground(p) and w.clear_line(at, p):
			return p
	return at

func _recover(c: Dictionary) -> void:
	var man: Dictionary = c.unit
	var at: Vector3 = man.node.position
	_drop(c)
	rescued += 1
	var u: Dictionary = w.spawn_unit(str(man.key), at, int(man.owner))
	u.hp = maxf(1.0, float(u.max_hp) * BACK_HP)
	u.heading = man.heading
	if float(man.get("xp", 0.0)) > 0.0:
		Vet.set_xp(u, float(man.xp))
	if man.has("group"):
		u.group = man.group
	if man.get("foreign_recruit", false):
		u.foreign_recruit = true
	w.place_on_ground(u, at)
	if w.support != null:
		w.support.saved(u)
	man.erase("casualty")
	man.node.visible = false
	man.dead_time = 999.0   # the old body is cleared away
	if int(u.owner) == 0 and w.hud != null:
		w.hud.notice("A wounded %s is back on his feet." % str(w.unit_defs.get(u.key, {}).get("name", u.key)).to_lower(), at)

# ---------------------------------------------------------------- prisoners

## Enemies stand over a wounded man and no friend is near: he is carried off.
func _taken_prisoner(man: Dictionary) -> bool:
	var captor := -1
	for u in _near(man.node.position, 9.0):
		if u.owner == man.owner:
			return false
		if is_foot(u) and u.dmg > 0.0 and w.hostile(u.owner, man.owner):
			captor = u.owner
	if captor < 0:
		return false
	man.erase("casualty")
	man.node.visible = false
	man.dead_time = 999.0
	_captured(captor, int(man.owner), man.node.position)
	return true

func _captured(captor: int, nation: int, at: Vector3) -> void:
	var held: Dictionary = prisoners.get_or_add(captor, {})
	held[nation] = int(held.get(nation, 0)) + 1
	var spies = w.espionage
	if captor == 0:
		if spies != null and spies.intel.has(nation):
			spies.add_report(nation, "military", "A prisoner talks: what they saw of %s's positions." % w.diplomacy.name_of(nation), 4.0)
		if w.hud != null:
			w.hud.notice("%s soldiers taken prisoner (%d held). They are being questioned." % [w.diplomacy.name_of(nation), held[nation]], at)
	elif nation == 0 and w.hud != null:
		w.hud.notice("Your soldiers have been taken prisoner by %s. Diplomacy can bring them home." % w.diplomacy.name_of(captor), at)

func held_by(captor: int, nation: int) -> int:
	return int((prisoners.get(captor, {}) as Dictionary).get(nation, 0))

## Both sides send the other's prisoners home (diplomatic_contacts.gd). Returns how many went home on both sides.
func exchange(a: int, b: int) -> int:
	var n := held_by(a, b) + held_by(b, a)
	for pair in [[a, b], [b, a]]:
		if prisoners.has(pair[0]):
			prisoners[pair[0]].erase(pair[1])
	return n

func _consider_surrender(u: Dictionary) -> void:
	if u.key in ["worker", "commando"] or not pinned(u) or u.hp > u.max_hp * SURRENDER_HP or _sheltered(u) or u.has("general"):
		return
	var captor := -1
	var foes := 0
	for other in _near(u.node.position, SURRENDER_REACH):
		if is_same(other, u):
			continue
		if other.owner == u.owner:
			if other.dmg > 0.0:
				return   # someone still stands with him
		elif is_foot(other) and other.dmg > 0.0 and w.hostile(u.owner, other.owner):
			foes += 1
			captor = other.owner
	if foes < 3 or randf() > 0.25:
		return
	surrender(u, captor)

## Arms laid down: the squad is out of the fight and stands with its captors until it is led away.
func surrender(u: Dictionary, captor: int) -> void:
	u.captive = true
	w.kill(u)
	u.erase("fall")
	if u.get("player") != null and u.idle_clip != "":
		u.player.speed_scale = 0.3
		u.player.play(u.idle_clip, 0.2)
	_captured(captor, int(u.owner), u.node.position)

# ---------------------------------------------------------------- every tick

func update(delta: float) -> void:
	for c in wounded.duplicate():
		_step_wounded(c, delta)
	_tick += delta
	for u in w.units:
		if u.dead or u.get("vehicle", false) or not is_foot(u):
			continue
		var s: float = float(u.get("suppressed", 0.0))
		if s > 0.0:
			u.suppressed = maxf(0.0, s - CALM * (1.0 + 0.25 * float(Vet.rank(u))) * delta)
		var kneel := 0.0
		if not u.moving and (in_cover(u) or pinned(u) or (u.has("helping") and u.helping.stage == "treat") or (u.get("garrisoned_in") != null and u.enemy == null)):
			kneel = 1.0
		u.dazed = maxf(0.0, float(u.get("dazed", 0.0)) - delta)
		if Gait.step(w, u, s >= PINNED, delta): kneel = 0.0   # flat on the ground, he does not kneel
		Stance.hold(u, kneel, s >= PINNED)
		if not w.thinks(u):
			continue
		if s >= PINNED:
			_consider_surrender(u)
			if u.dead:
				continue
		if u.get("cover") != null and u.target == null and not in_cover(u):
			u.erase("cover")   # it was moved off its spot
		if u.enemy != null:
			_seek_cover(u)
		elif u.has("resume") and u.target == null and u.search > 0.0 and s <= 0.0:
			u.target = u.resume    # nobody left to fight here: on with the attack
			u.attack_move = true
			u.path = PackedVector3Array()
			u.erase("resume")
			u.erase("cover")

func clear() -> void:
	wounded.clear()
	prisoners.clear()
	_trees_ready = false
	rescued = 0

func capture() -> Dictionary:
	var men := []
	for c in wounded:
		var u: Dictionary = c.unit
		men.append({"key": u.key, "owner": u.owner, "pos": [u.node.position.x, u.node.position.y, u.node.position.z], "heading": u.heading, "xp": u.get("xp", 0.0), "left": c.left})
	var held := {}
	for a in prisoners:
		held[str(a)] = {}
		for b in prisoners[a]:
			held[str(a)][str(b)] = prisoners[a][b]
	return {"wounded": men, "prisoners": held}

func restore(data: Dictionary) -> void:
	clear()
	for a in data.get("prisoners", {}):
		prisoners[int(a)] = {}
		for b in data.prisoners[a]:
			prisoners[int(a)][int(b)] = int(data.prisoners[a][b])
	for m in data.get("wounded", []):
		var u: Dictionary = w.spawn_unit(str(m.key), Vector3(m.pos[0], m.pos[1], m.pos[2]), int(m.owner))
		u.heading = float(m.heading)
		if float(m.get("xp", 0.0)) > 0.0:
			Vet.set_xp(u, float(m.xp))
		u.hp = 0.0
		u.dead = true
		u.killed = true
		u.ring.visible = false
		if u.player != null and u.get("death_clip", "") != "":
			u.player.get_animation(u.death_clip).loop_mode = Animation.LOOP_NONE
			u.player.play(u.death_clip)
			u.player.advance(10.0)
		lay_down(u, float(m.left))

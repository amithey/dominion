## How units fight and march as a body.
##
## Firing positions: a unit closing on an enemy does not run to the enemy's
## own spot (where the whole squad used to meet and jam). It heads for a point
## inside its weapon range on its own bearing, fanned out from its comrades,
## so a squad spreads into a firing line and everyone has a shot.
##
## Target choice: prefer what is already in range, what this weapon hurts most,
## and what is already wounded (so fire concentrates and kills). A target that
## cannot be reached (a ship, an aircraft out of range) is not chased, and a
## chase that makes no progress is abandoned for a while.
##
## Formations: a group move becomes ranks across the line of march (armour in
## front, infantry behind, artillery at the back); slots are handed out in the
## order units already stand in, so lines do not cross; and the group marches
## at the pace of its slowest member, arriving together.
extends RefCounted

const RETARGET := 1.2        # seconds between looks for a better target
const CHASE_LIMIT := 12.0    # seconds of chasing without closing in before giving up
const IGNORE_FOR := 10.0     # how long an abandoned target is ignored
const MAN_BESIDE_HULL := 2.4   # metres from a hull's centre line a man on foot keeps (half its width and a pace)
const MAN_AHEAD_OF_HULL := 4.3  # and from its middle fore and aft (half a hull's length and a pace)
const SUPPORT := ["artillery", "mlrs", "samLauncher", "aaVehicle", "himars", "ewVehicle", "laserAD", "abmLauncher", "df17", "shahedLauncher", "irisT", "hpmVehicle", "tos1a", "brahmos"]
const _Modern := preload("res://scripts/modern_warfare.gd")
const _WarTools := preload("res://scripts/war_tools.gd")
const _AddFactions := preload("res://scripts/additional_factions.gd")

## Where `unit` should stand to shoot at `enemy`.
static func firing_spot(w: Node, unit: Dictionary, enemy: Dictionary) -> Vector3:
	var e: Vector3 = enemy.node.position
	var away: Vector3 = unit.node.position - e
	away.y = 0.0
	if away.length() < 0.1:
		away = -Vector3(sin(unit.heading), 0, cos(unit.heading))
	# Each unit keeps its own fixed bearing offset, so a squad fans out.
	# A unit that found its spot blocked has moved its bearing on (unit.bearing).
	var spread := (fposmod(float(unit.phase) * 7.31, 1.0) - 0.5) * 1.1 + float(unit.get("bearing", 0.0))
	var dir := away.normalized().rotated(Vector3.UP, spread)
	var stand: float = unit.range * 0.78 + (float(enemy.footprint) * 0.45 if enemy.get("is_building", false) else 0.0)
	for shrink in [1.0, 0.8, 0.6]:
		var p: Vector3 = e + dir * stand * shrink
		if w.height_at(p.x, p.z) > float(w.map.seaLevel) + 0.4:
			p.y = w.height_at(p.x, p.z)
			return p
	return e

## Can a ground unit ever get this target into range by walking?
static func reachable(unit: Dictionary, target: Dictionary) -> bool:
	if unit.get("fly", false) or unit.get("naval", false):
		return true
	return not (target.get("naval", false) or target.get("fly", false))

## Best hostile target within `radius`, or null. Lower score is better.
## Ground units read only the grid buckets in reach (plus the short list of
## ships and aircraft); the cheap tests (owner, distance) run before the
## costly ones (hostility, the damage table).
## `engaged_with` >= 0: only an enemy now fighting that nation (world.update_combat:
## an idle unit answers a fight beside it), and no buildings.
static func pick_target(w: Node, unit: Dictionary, radius: float, engaged_with := -1) -> Variant:
	var own: int = unit.owner
	var foes: Array = w.diplomacy.enemies_of(own) if w.diplomacy != null else []
	var limited: Array = w.operations.foes_of(own) if w.get("operations") != null and not w.operations.list.is_empty() else []   # an operation, with its limits
	foes = foes + limited
	if foes.is_empty():
		return null
	var best = null
	var best_score := INF
	var ignore: Dictionary = unit.get("ignore", {})
	var at: Vector3 = unit.node.position
	# Another aircraft is seen and shot at from as far as the air-to-air missiles reach (missile_data.gd).
	var far := maxf(radius, float(unit.get("air_range", 0.0)))
	var r2 := far * far
	# An aeroplane that holds over a place flies a circle far wider than it looks: it guards the place, not where it happens to be.
	var post = unit.get("orbit") if unit.has("load") and unit.get("target") == null and unit.key in w.FIXED_WING else null
	var lists: Array = []
	if w.perf_opts and not (unit.get("fly", false) or unit.get("naval", false)):
		var span := ceili(radius / w.GRID)
		var grid_cells := (2 * span + 1) * (2 * span + 1)
		if grid_cells <= 49 and grid_cells < w.units.size():
			var cx := floori(at.x / w.GRID)
			var cz := floori(at.z / w.GRID)
			# Only the buckets of the sides it is at war with (world.side_grid).
			for foe in foes:
				var side = w.side_grid.get(foe)
				if side == null:
					continue
				for dz in range(-span, span + 1):
					for dx in range(-span, span + 1):
						var bucket = side.get(Vector2i(cx + dx, cz + dz))
						if bucket != null:
							lists.append(bucket)
			lists.append(w.air_sea)
		else:
			lists.append(w.units)
	else:
		lists.append(w.units)
	var smoke_up: bool = w.get("field_command") != null and not w.field_command.clouds.is_empty()
	var fog_on: bool = w.fog != null and w.fog.enabled
	var my_sight: float = float(w.fog.sight_of(unit)) if fog_on else INF
	for list in lists:
		for other in list:
			if other.owner == own or other.dead or not other.owner in foes:
				continue
			var op: Vector3 = other.node.position
			var d2 := (op.x - at.x) * (op.x - at.x) + (op.z - at.z) * (op.z - at.z)
			var seen2 := d2
			if post != null:
				d2 = minf(d2, (op.x - post.x) * (op.x - post.x) + (op.z - post.z) * (op.z - post.z))
			if d2 > r2:
				continue
			if engaged_with >= 0:
				var fighting = other.get("enemy")
				if not (fighting is Dictionary) or int(fighting.get("owner", -1)) != engaged_with:
					continue
			if not limited.is_empty() and other.owner in limited and w.operations.barred(own, other):
				continue
			if not ignore.is_empty() and float(ignore.get(other.node.get_instance_id(), -1.0)) > w.game_time:
				continue
			var d := sqrt(d2)
			if d > radius and not w.airborne(other):
				continue
			var reach: float = w.reach_of(unit, other)
			if d > reach and not reachable(unit, other):
				continue
			# Fog of war: the player's units fire on what their side sees, or what
			# is within their own sight (fog_of_war.gd).
			# (Its own sight first: the side's view is the costlier test, and is worked out
			# once a tick per target however many units are looking: fog_of_war.shows_now.)
			if fog_on and seen2 > my_sight * my_sight:
				if own == 0 and not w.fog.shows_now(other):
					continue
				if own > 0 and int(other.owner) == 0 and not w.fog.rival_spots(own, other):
					continue
			var eff: float = w.effectiveness(unit, other)
			if eff <= 0.01:
				continue
			if (other.get("fly", false) or other.get("naval", false)) and _Modern.hidden(w, other, sqrt(seen2), far, own):
				continue  # a stealth aircraft or submarine is seen only close in
			var score: float = d / maxf(reach, 1.0) - eff * 0.5 - (1.0 - other.hp / maxf(other.max_hp, 1.0)) * 0.4
			if d <= reach:
				score -= 1.0
			if int(other.get("escorted", 0)) > 0:
				score += 1.5   # its loyal wingmen draw the fire (future_weapons.command)
			# Smoke last, and only for one that would be chosen: it is the costliest test (field_command.gd).
			if score < best_score and not (smoke_up and w.field_command.blinded(unit, other)):
				best_score = score
				best = other
	if best != null or engaged_with >= 0:
		return best
	var best_d := radius
	var b_lists: Array = []
	var use_b_grid := false
	if w.perf_opts:
		var bspan := ceili((radius + 20.0) / w.GRID)
		var bcells := (2 * bspan + 1) * (2 * bspan + 1)
		if bcells <= 49 and bcells < w.buildings.size():
			use_b_grid = true
			var bcx := floori(at.x / w.GRID)
			var bcz := floori(at.z / w.GRID)
			for dz in range(-bspan, bspan + 1):
				for dx in range(-bspan, bspan + 1):
					var bucket = w.b_grid.get(Vector2i(bcx + dx, bcz + dz))
					if bucket != null:
						b_lists.append(bucket)
		else:
			b_lists.append(w.buildings)
	else:
		b_lists.append(w.buildings)
	var seen_b := {}
	for b_list in b_lists:
		for b in b_list:
			if b.dead or b.owner == own or not (b.owner in foes):
				continue
			if use_b_grid:
				var bid: int = b.root.get_instance_id()
				if seen_b.has(bid):
					continue
				seen_b[bid] = true
			var bp: Vector3 = b.root.position
			if absf(bp.x - at.x) > radius + 20.0 or absf(bp.z - at.z) > radius + 20.0:
				continue
			if not w.hostile(own, b.owner) or w.effectiveness(unit, b) <= 0.01 or (b.owner in limited and w.operations.barred(own, b)):
				continue
			if own == 0 and fog_on and not w.fog.shows(b):
				continue
			if own > 0 and w.fog != null and not w.fog.rival_knows(own, b):
				continue
			if w.get("towns") != null and w.towns.spares(unit, b):
				continue   # a town is worth more standing: it is taken, not levelled (towns.gd)
			var d: float = w.gap_to(unit, b)
			if d < best_d:
				best_d = d
				best = b
	return best

## Called every combat tick for a unit with an enemy: drops targets that are
## gone, no longer hostile, unreachable, or not being closed on; swaps for a
## better one in range. Returns false when the enemy was dropped.
static func keep_target(w: Node, unit: Dictionary, delta: float) -> bool:
	var enemy: Dictionary = unit.enemy
	if unit.has("ground_attack"):
		return true  # a bombardment order holds until another order
	if enemy.dead or not w.hostile(unit.owner, enemy.owner) or (w.get("operations") != null and w.operations.barred(unit.owner, enemy, unit.get("forced", false))):
		drop(unit)
		return false
	var gap: float = w.gap_to(unit, enemy)
	var reach: float = w.reach_of(unit, enemy)
	if gap > reach and not reachable(unit, enemy):
		drop(unit)
		return false
	# A jet pulls out 80 to 120 m to turn for a new pass (world.move_craft): it
	# keeps its target through the turn instead of forgetting it half way.
	var leash: float = maxf(unit.aggro, reach) * 1.6 + (maxf(100.0, float(unit.speed) * 5.5) if unit.key in w.FIXED_WING else 0.0)
	if unit.key == "carrier":
		leash = maxf(leash, _WarTools.strike_reach(w, unit) * 1.2)   # its aircraft reach far
	if not unit.get("forced", false) and gap > leash:
		drop(unit)
		return false
	# A chase that does not close the distance is given up for a while.
	# Aircraft are exempt: they fly through, turn and come back by design.
	if gap > reach and not unit.get("fly", false) and not (unit.key == "carrier" and gap <= _WarTools.strike_reach(w, unit)):   # (a carrier stands off on purpose)
		if not is_same(unit.get("chase_of"), enemy) or gap < float(unit.get("chase_best", INF)) - 1.5:
			unit.chase_of = enemy
			unit.chase_best = gap
			unit.chase_since = w.game_time
		elif w.game_time - float(unit.chase_since) > CHASE_LIMIT:
			var ignore: Dictionary = unit.get("ignore", {})
			ignore[enemy.node.get_instance_id()] = w.game_time + IGNORE_FOR
			unit.ignore = ignore
			drop(unit)
			return false
	# Now and then look for something better that is already in range.
	unit.retarget = float(unit.get("retarget", 0.0)) - delta
	if unit.retarget <= 0.0 and not unit.get("forced", false):
		unit.retarget = RETARGET
		var better = pick_target(w, unit, maxf(unit.aggro, unit.range))
		if better != null and not is_same(better, enemy) and w.gap_to(unit, better) <= w.reach_of(unit, better) and (gap > reach or better.hp < enemy.hp * 0.5):
			unit.enemy = better
	return true

static func drop(unit: Dictionary) -> void:
	unit.enemy = null
	unit.forced = false
	unit.chase_of = null
	unit.holding = false

# ---------------------------------------------------------------- formations

## Slot for every unit of `selected` around `point`, in ranks across the line
## of march. Returns an Array of Vector3 in the order of `selected`.
static func formation(selected: Array, point: Vector3) -> Array:
	var centre := Vector3.ZERO
	for u in selected:
		centre += u.node.position
	centre /= maxf(selected.size(), 1)
	var forward: Vector3 = point - centre
	forward.y = 0.0
	forward = forward.normalized() if forward.length() > 1.0 else Vector3.FORWARD
	var side := Vector3(-forward.z, 0, forward.x)
	# Armour leads, infantry follows, support fires from the back. Groups hold
	# indices into `selected`: unit records refer to each other (targets), so
	# they are never used as keys or compared by value.
	var groups := [[], [], []]
	for i in range(selected.size()):
		var u: Dictionary = selected[i]
		groups[2 if preload("res://scripts/additional_factions.gd").base(u.key) in SUPPORT else (0 if u.vehicle else 1)].append(i)
	var result := []
	result.resize(selected.size())
	var depth := 0.0
	var extent := 0.0   # how far behind the front rank the last rank stands
	for g in range(3):
		var members: Array = groups[g]
		if members.is_empty():
			continue
		var spacing := 8.5 if g != 1 else (5.6 if members.any(func(i): return selected[i].has("squad")) else 2.8)   # hulls keep 6.5 m apart: slots must be wider; a squad is five men across
		var width := maxi(1, ceili(sqrt(members.size() * (1.0 if g != 1 else 2.2))))
		# Hand out slots left to right in the order units already stand across
		# the line of march, so nobody crosses a comrade's path.
		members.sort_custom(func(a, b): return side.dot(selected[a].node.position) < side.dot(selected[b].node.position))
		var rows := ceili(float(members.size()) / width)
		for k in range(members.size()):
			var row := k / width
			var in_row := mini(width, members.size() - row * width)
			var across := (k % width - (in_row - 1) / 2.0) * spacing
			# A body in the field keeps its ranks loosely: each stands a pace off his exact place, always the same way.
			var loose := 0.55 if g == 1 else 0.7
			var own := float(selected[members[k]].get("phase", 0.0))
			result[members[k]] = point + side * (across + sin(own * 5.3) * loose) - forward * (depth + row * spacing + cos(own * 3.7) * loose)
		extent = depth + (rows - 1) * spacing
		depth += rows * spacing + 1.5
	# Centre the whole block, first rank to last, on the point clicked.
	var shift := forward * extent * 0.5
	for i in range(result.size()):
		result[i] += shift
	return result

# ---------------------------------------------------------------- crowding

## When the crowd pushes straight back against where a unit is going, it
## steps round the obstruction instead (always to the same side for the
## same unit, so two units facing each other pass rather than dance).
## A man who stalls there tries the other side: beside a parked tank with a house wall behind him, his one side could be the
## side where the push, the wall and his own step cancel out, and he ran on the spot until he gave the march up.
static func sidestep(unit: Dictionary, travel: Vector3, push: Vector3) -> Vector3:
	if travel.length_squared() < 0.000001 or push.length_squared() < 0.000001:
		return push
	var along := push.dot(travel.normalized())
	if along >= -0.3 * push.length():
		return push
	var side := Vector3(-travel.z, 0, travel.x).normalized() * (1.0 if fposmod(float(unit.phase) + int(unit.get("stuck", 0)), 2.0) < 1.0 else -1.0)
	return push + side * push.length() * 0.9

## A chasing unit that has not got anywhere for a moment takes a new bearing
## round its target and a fresh route.
static func unjam(w: Node, unit: Dictionary, delta: float) -> void:
	unit.jam_t = float(unit.get("jam_t", 0.0)) + delta
	if unit.jam_t < 1.5:
		return
	unit.jam_t = 0.0
	var was: Vector3 = unit.get("jam_at", Vector3.INF)
	unit.jam_at = unit.node.position
	if was != Vector3.INF and was.distance_to(unit.node.position) < 0.8:
		unit.bearing = float(unit.get("bearing", 0.0)) + (0.7 if fposmod(float(unit.phase), 2.0) < 1.0 else -0.7)
		unit.path = PackedVector3Array()

## Push that separates a ground unit at `at` from its neighbours. A unit standing still passes
## `still`: units walking past do not shove it (they go round it instead), only others standing do.
static func crowd_push(w: Node, unit: Dictionary, at: Vector3, still := false) -> Vector3:
	var push := Vector3.ZERO
	var cx := floori(at.x / w.GRID)
	var cz := floori(at.z / w.GRID)
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var bucket = w.grid.get(Vector2i(cx + dx, cz + dz)) if w.perf_opts else (w.units if dx == 0 and dz == 0 else null)
			if bucket == null:
				continue
			for other in bucket:
				# Distance first: most of the nine buckets lie beyond the widest clearance (6.5 m).
				var gap: Vector3 = at - other.node.position
				gap.y = 0
				var d2 := gap.length_squared()
				if d2 >= 42.25 or is_same(other, unit) or other.dead or other.get("fly", false) or other.get("naval", false) or other.get("garrison_building") != null:
					continue
				var yield_share := 1.0
				var passing: bool = still and other.owner == unit.owner and other.get("moving", false) and other.get("target") != null
				if passing and other.node.position.distance_to(other.target) > 5.0:
					yield_share = 0.2   # a friend on its way hardly shoves one that stands: it steers round it
				# Hulls are about seven metres long: two vehicles keep 6.5 m apart.
				var clearance: float = ((2.6 if unit.has("squad") and other.has("squad") else 1.1) if not (unit.vehicle or other.vehicle) else 3.4) + (3.1 if unit.vehicle and other.vehicle else 0.0)
				if d2 < clearance * clearance and passing and other.vehicle:
					# A hull driving past is held off by hard_push at a shorter distance than this clearance, so pushed
					# along the line between them the one standing was bulldozed ahead of it, at walking pace, all the
					# way to (and past) the mover's mark. It steps aside out of the mover's lane instead.
					var ofwd := Vector3(sin(other.heading), 0, cos(other.heading))
					var oside := Vector3(ofwd.z, 0, -ofwd.x)
					var lat := gap.dot(oside)
					if absf(lat) < 0.3:
						lat = 1.0 if fposmod(float(unit.phase), 2.0) < 1.0 else -1.0
					push += oside * signf(lat) * (clearance - sqrt(d2)) * yield_share
					continue
				if unit.vehicle != other.vehicle and d2 > 0.000001:
					# A man beside a hull: the hull is long and narrow, so the room it needs is an oval along it (half a
					# hull's width plus a pace to the side, half its length plus a pace fore and aft), not a 3.4 m circle.
					# The circle closed a street between a parked tank and a wall to infantry: a worker sent past one
					# ran on the spot for minutes, shoved back into the wall every step (gameplay-100 "workers build a park").
					var hull: Dictionary = other if other.vehicle else unit
					var fwd := Vector3(sin(float(hull.heading)), 0, cos(float(hull.heading)))
					var lon := gap.dot(fwd)
					var lat := gap.dot(Vector3(fwd.z, 0, -fwd.x))
					var e := sqrt(lat * lat / (MAN_BESIDE_HULL * MAN_BESIDE_HULL) + lon * lon / (MAN_AHEAD_OF_HULL * MAN_AHEAD_OF_HULL))
					if e < 1.0:
						var d := sqrt(d2)
						push += gap / d * (d / e - d) * yield_share
					continue
				if d2 < clearance * clearance:
					if d2 < 0.000001:
						# Exactly on top of each other: split along a fixed per-unit direction.
						var a: float = float(unit.phase) * 12.9
						gap = Vector3(cos(a), 0, sin(a)) * 0.001
						d2 = gap.length_squared()
					var d := sqrt(d2)
					push += gap / d * (clearance - d) * yield_share
	return push

# ---------------------------------------------------------------- vehicle traffic

## A point `ahead` metres along the unit's route (pure pursuit): steering at
## it instead of at the next corner keeps a hull on a smooth line.
static func look_ahead(unit: Dictionary, ahead: float) -> Vector3:
	var pos: Vector3 = unit.node.position
	var path: PackedVector3Array = unit.path
	if path.is_empty():
		return pos
	var left := ahead
	var from := pos
	for p in path:
		var seg := Vector2(p.x - from.x, p.z - from.z).length()
		if seg >= left:
			return from.lerp(p, left / maxf(seg, 0.001))
		left -= seg
		from = p
	return path[path.size() - 1]

## How a vehicle drives among others: `dir` is the direction to steer, `cap`
## the speed it may not exceed. A vehicle ahead going the same way is
## followed at its pace; one stopped or crossing is steered round on the side
## with more room. Nothing pushes a hull sideways (see hard_push).
static func traffic(w: Node, unit: Dictionary, to: Vector3, remaining := INF) -> Dictionary:
	var dir := to.normalized() if to.length() > 0.001 else Vector3(sin(unit.heading), 0, cos(unit.heading))
	# The lane runs along the route, not along the hull: turning away from an
	# obstacle does not make it vanish from the lane (which used to flip the
	# manoeuvre on and off five times a second); only driving past it does.
	var fwd := dir
	var right := Vector3(fwd.z, 0, -fwd.x)
	var at: Vector3 = unit.node.position
	var cap := INF
	var swerve := 0.0
	# While already going round something, the lane is a little wider, so the
	# hull does not drop the manoeuvre halfway and swing back into it.
	var widen: float = 1.0 + 0.4 * clampf(absf(float(unit.get("swerve", 0.0))), 0.0, 1.0)
	var cx := floori(at.x / w.GRID)
	var cz := floori(at.z / w.GRID)
	# A queue can close into a ring (each hull waiting on the next): a hull held
	# at a standstill for a little over a second stops queuing for three and edges round.
	var impatient: bool = int(unit.get("impatient_until", -1)) > w.sim_tick
	for dz in range(-2, 3):
		for dx in range(-2, 3):
			var bucket = w.grid.get(Vector2i(cx + dx, cz + dz))
			if bucket == null:
				continue
			for other in bucket:
				if is_same(other, unit) or other.dead or other.get("garrison_building") != null:
					continue
				var rel: Vector3 = other.node.position - at
				rel.y = 0.0
				var ahead := rel.dot(fwd)
				var lateral := rel.dot(right)
				var lane: float = (2.8 if other.vehicle else 1.9) * widen
				# Something standing past the end of this unit's own route is no
				# obstacle (the front rank at rest, just ahead of a rear-rank slot).
				if ahead <= 0.0 or ahead > 11.0 or absf(lateral) > lane or ahead > remaining + 1.0:
					continue
				var other_fwd := Vector3(sin(other.heading), 0, cos(other.heading)) * float(other.get("gear", 1.0))   # (the way it goes: one backing up goes tail first)
				var other_speed: float = other.get("cur_speed", 0.0) if other.get("moving", false) else 0.0
				# Only a hull that is in front by its own heading too is followed:
				# two hulls converging on one gap each saw the other "ahead" and
				# both waited behind the other for good.
				if other_speed > 0.3 and other_fwd.dot(fwd) > 0.5 and rel.dot(other_fwd) > 0.0 and not impatient:
					# Same way: keep moving smoothly in column without coming to dead stops in streets.
					var follow := other_speed + (ahead - 5.5) * 0.9
					cap = minf(cap, maxf(follow, float(unit.speed) * 0.28 if ahead > 3.6 else 0.0))
				else:
					# Stopped, crossing or oncoming: steer round it, slowing a little.
					var urgency := clampf((13.0 - ahead) / 8.0, 0.0, 1.0) * clampf((lane - absf(lateral)) / lane + 0.3, 0.0, 1.0)
					var away := -1.0 if lateral > 0.0 else 1.0
					var held: float = unit.get("swerve", 0.0)
					if absf(lateral) < 0.6:
						# Dead ahead: keep the side already chosen, else this unit's own side.
						away = signf(held) if absf(held) > 0.05 else (1.0 if fposmod(float(unit.phase), 2.0) < 1.0 else -1.0)
					swerve += away * urgency
					cap = minf(cap, float(unit.speed) * (1.0 - 0.45 * urgency))
	var crawling: bool = float(unit.get("cur_speed", 0.0)) < 0.8
	if crawling and cap < float(unit.speed) * 0.5:
		if int(unit.get("queued_since", -1)) < 0:
			unit.queued_since = w.sim_tick
		elif w.sim_tick - int(unit.queued_since) > 72:   # a little over a second behind a crawling hull, then round it
			unit.impatient_until = w.sim_tick + 180
			unit.queued_since = -1
	elif not crawling:
		unit.queued_since = -1
	# The swerve eases in and out instead of switching.
	var eased: float = lerpf(float(unit.get("swerve", 0.0)), clampf(swerve, -1.0, 1.0), 0.35)
	unit.swerve = eased
	if absf(eased) > 0.01:
		dir = dir.rotated(Vector3.UP, -eased * 0.6).normalized()
	return {"dir": dir, "cap": cap}

## Only real overlap is resolved for a vehicle: two hulls closer than they can
## physically be are separated. Soft crowding is handled by traffic().
static func hard_push(w: Node, unit: Dictionary, at: Vector3) -> Vector3:
	var push := Vector3.ZERO
	var cx := floori(at.x / w.GRID)
	var cz := floori(at.z / w.GRID)
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var bucket = w.grid.get(Vector2i(cx + dx, cz + dz))
			if bucket == null:
				continue
			for other in bucket:
				var gap: Vector3 = at - other.node.position
				gap.y = 0.0
				var d2 := gap.length_squared()
				if d2 >= 27.04 or d2 <= 0.000001 or is_same(other, unit) or other.dead or other.get("garrison_building") != null:   # distance first: beyond the widest overlap (5.2 m)
					continue
				var hard: float = 5.2 if other.vehicle else 2.4
				if d2 < hard * hard:
					var d := sqrt(d2)
					push += gap / d * (hard - d)
	return push

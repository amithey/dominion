extends RefCounted
## The battle level (native/THREE-LEVELS.md): what a squad can be told to do, and what is known about it.
##
##   State words   One word per unit for the roster: PINNED, UNDER FIRE, IN COVER, AMBUSH, MOVING...
##   Positions     A move order puts each soldier behind what is near his place, on the side away from
##                 the enemy. Heavy cover (a wall, a hull) stops more than light (a tree, a hedge);
##                 fire from the flank passes it by and pins twice as fast; a road offers none.
##   Drills        Suppress, bound, flank, assault and breach: one order that a whole squad carries
##                 out in stages, drawn on the ground before it is given. Each can fail.
##   Fire orders   Free fire, return fire, or hold for an ambush: the first volley hits twice as hard.
##   Hulls         Besides a track, a hit can break the sights or jam the turret; a crew in a burning
##                 hull bails out, and whoever reaches the vehicle first has it.
##   Retreat       A run to the nearest town. The squad obeys no one until it is there and made whole.
##   Names         Every squad has a call sign, a tally, and a speciality chosen when it is promoted.
##
## Rival armies flank, retreat, take over hulls and choose specialities by the same rules.
const Tactics := preload("res://scripts/tactics.gd")
const Soldiers := preload("res://scripts/soldiers.gd")
const Vet := preload("res://scripts/veterancy.gd")
const Costs := preload("res://scripts/war_costs.gd")
const HEAVY := 0.4               # what gets through heavy cover (light: soldiers.COVER_TAKEN)
const OPEN_ROAD := 1.25
const POSITION_REACH := 6.0      # how far from his place in the formation a man goes for cover
const AMBUSH_RANGE := 0.6        # an ambush waits until the enemy is this close, of its range
const AMBUSH_VOLLEY := 2.0
const VOLLEY_SECONDS := 2.5
const PART_SECONDS := 30.0       # to mend sights or a turret
const BAIL_AT := 0.22
const BAIL_CHANCE := 0.22
const CAPTURE_SECONDS := 6.0
const GRENADE_AGAIN := 40.0
const HEAL_COST := 0.4           # money for each point of health made good after a retreat
const LINKED := 7.6              # metres between two stretches of one trench
const TRENCH_GRENADES := 12.0    # seconds until the party has the next grenades ready
const COVER_REACH := 26.0        # how far a soldier runs when told to take cover
const DRILLS := {
	"suppress": ["Suppress", "Keep firing at one place: whoever is there cannot move or aim. Click the place."],
	"bound": ["Advance in turns", "Half the squad fires while the other half advances, turn by turn. Click where to go. Fails when the enemy is on the flank."],
	"flank": ["Flank", "Part of the squad pins the enemy, the rest goes round and attacks from the side, past his cover. Click the enemy. Fails when the way round is seen."],
	"assault": ["Assault", "Smoke, grenades and a rush onto the position. Click it. Costly unless the defender is pinned first."],
	"breach": ["Clear building", "Infantry break into an enemy building, faster through a hole in its ground floor, or roll up a trench from its end, grenade by grenade, while the heavy weapons fire ahead of them. Click it. Slow against a strong garrison; stuck when the men are pinned."],
}
const FIRE := {"free": "Fire at will", "return": "Return fire", "ambush": "Ambush"}
const PERKS := {
	"infantry": {"urban": ["City fighters", "Breach and clear buildings twice as fast"], "hunter": ["Hunters", "Ambush volleys hit half as hard again"]},
	"armor": {"gunner": ["Marksmen", "Range +12%"], "breaker": ["Breakthrough", "Takes 12% less damage"]},
	"support": {"crew": ["Drilled crew", "Reloads 15% faster"], "spotter": ["Forward spotters", "Range +10%"]},
}
const CALLS := ["Alpha", "Bravo", "Charlie", "Delta", "Echo", "Foxtrot", "Hotel", "Kilo", "Lima", "Mike", "Oscar", "Romeo", "Sierra", "Tango", "Victor", "Zulu"]

var w: Node
var running: Array = []          # {kind, owner, base, movers, at, route, target, stage, t, meter}
var derelicts: Array = []        # {key, node, at, heading, share, by, t, from}
var _bailing: Array = []
var _issuing := false
var _tick := 0.0
var _think := 0.0
var _serial := 0

func _init(world: Node) -> void:
	w = world

static func foot(u: Dictionary) -> bool:
	return Soldiers.is_foot(u) and str(u.get("key", "")) != "worker"

# ---------------------------------------------------------------- what is known about a unit

## [word, how urgent 0..3]
func state(u: Dictionary) -> Array:
	if u.has("retreating"): return ["RECOVERING" if u.retreating.get("home", false) else "RETREATING", 2]
	if w.soldiers != null and w.soldiers.pinned(u): return ["PINNED", 3]
	if w.field_command != null and w.field_command.immobile(u): return ["TRACK BROKEN", 3]
	if u.has("optics_left"): return ["SIGHTS BROKEN", 2]
	if u.has("turret_left"): return ["TURRET JAMMED", 2]
	if float(u.hp) < float(u.max_hp) * 0.35: return ["BADLY HURT", 3]
	if str(u.get("operating_shortage", "")) != "": return ["NO SUPPLIES", 2]
	if float(u.get("suppressed", 0.0)) > 0.15 or w.game_time - float(u.get("last_hit", -100.0)) < 3.0: return ["UNDER FIRE", 2]
	if u.get("garrison_building") != null: return ["IN BUILDING", 0]
	if u.get("garrisoned_in") != null: return ["DUG IN", 0]
	if u.get("enemy") != null: return ["FIRING", 1]
	if str(u.get("fire_mode", "free")) == "ambush" and not u.get("moving", false): return ["AMBUSH", 0]
	if u.get("moving", false): return ["MOVING", 0]
	if w.soldiers != null and w.soldiers.in_cover(u): return ["IN COVER", 0]
	return ["NO COVER" if foot(u) else "READY", 0]

func call_sign(u: Dictionary) -> String:
	if not u.has("call_sign"):
		u.call_sign = "%s %d" % [CALLS[_serial % CALLS.size()], 1 + _serial / CALLS.size()]
		_serial += 1
	return u.call_sign

static func branch(u: Dictionary) -> String:
	if u.get("fly", false) or u.get("naval", false) or u.get("is_building", false) or float(u.get("dmg", 0.0)) <= 0.0: return ""
	if str(u.key) in preload("res://scripts/generals.gd").ARTILLERY: return "support"
	return "armor" if u.get("vehicle", false) else "infantry"

## The specialities a unit may choose now: one as a Veteran, the other as a Hero.
func choices(u: Dictionary) -> Array:
	var kind := branch(u)
	if kind == "" or u.dead: return []
	var had: Array = u.get("perks", [])
	var allowed := 2 if Vet.rank(u) >= 3 else (1 if Vet.rank(u) >= 1 else 0)
	return PERKS[kind].keys().filter(func(k): return not k in had) if had.size() < allowed else []

func choose(u: Dictionary, perk: String) -> bool:
	if not perk in choices(u): return false
	u.get_or_add("perks", []).append(perk)
	_perk_range(u, perk)
	return true

func _perk_range(u: Dictionary, perk: String) -> void:
	var m: float = {"gunner": 1.12, "spotter": 1.1}.get(perk, 1.0)
	for key in ["range", "pre_garrison_range", "clear_range"]:
		if u.has(key): u[key] = float(u[key]) * m

static func has_perk(u: Dictionary, perk: String) -> bool:
	return perk in u.get("perks", [])

# ---------------------------------------------------------------- cover

## Where each soldier of `list` would stand on a move to `point`: [{unit, at, toward, quality}], quality 2 heavy,
## 1 light, 0 none, -1 on a road. Vehicles are left out.
func positions(list: Array, point: Vector3) -> Array:
	var men: Array = list.filter(func(u): return foot(u) and not u.dead)
	if men.is_empty() or w.soldiers == null: return []
	return covers(men, Tactics.formation(men, point), point, _threat(men, point), POSITION_REACH)

## Cover for `men` near their `slots`, against danger from the way `threat` points.
func covers(men: Array, slots: Array, point: Vector3, threat: Vector3, reach: float) -> Array:
	var spread := 0.0
	for s in slots: spread = maxf(spread, s.distance_to(point))
	var screens: Array = w.soldiers.screens_at(point, int(men[0].owner), spread + reach)
	var used: Array = []
	var out := []
	for i in range(men.size()):
		var best := {"unit": men[i], "at": slots[i], "toward": threat, "quality": 0}
		var best_score := -INF
		for s in screens:
			var spot: Vector3 = s[0] - threat * (float(s[1]) + 0.9)
			if float(s[1]) > 1.5:
				spot += Vector3(-threat.z, 0, threat.x) * float(s[1]) * (0.8 if i % 2 == 0 else -0.8)
			var run := Vector2(spot.x - slots[i].x, spot.z - slots[i].z).length()
			var quality := 2 if float(s[1]) > 0.8 else 1
			var score := quality * 2.0 - run
			if run > reach + float(s[1]) or score <= best_score or not w.open_ground(spot): continue
			if used.any(func(p): return p.distance_to(spot) < 1.4): continue
			best_score = score
			spot.y = w.height_at(spot.x, spot.z)
			best = {"unit": men[i], "at": spot, "toward": threat, "quality": quality}
		if best.quality == 0 and on_road(best.at): best.quality = -1
		best.at.y = w.height_at(best.at.x, best.at.z)
		used.append(best.at)
		out.append(best)
	return out

## The way the danger lies from `point`: the nearest enemy in sight, else onward along the march.
func _threat(men: Array, point: Vector3) -> Vector3:
	var best := 95.0
	var dir := point - _centre(men)
	for u in w.units:
		if u.dead or not w.hostile(int(men[0].owner), int(u.owner)) or u.get("fly", false) or not _seen(int(men[0].owner), u): continue
		var d: float = u.node.position.distance_to(point)
		if d < best and d > 1.0:
			best = d
			dir = u.node.position - point
	dir.y = 0.0
	return dir.normalized() if dir.length() > 0.5 else Vector3.FORWARD

func _seen(owner: int, u: Dictionary) -> bool:
	return owner != 0 or w.fog == null or not w.fog.enabled or w.fog.shows(u)

func on_road(p: Vector3) -> bool:
	if w.logistics == null: return false
	for e in w.logistics.edges.values():
		var a: Vector3 = w.logistics.hex_center(e.a)
		if absf(a.x - p.x) > 45.0 or absf(a.z - p.z) > 45.0: continue
		var b: Vector3 = w.logistics.hex_center(e.b)
		if Geometry2D.get_closest_point_to_segment(Vector2(p.x, p.z), Vector2(a.x, a.z), Vector2(b.x, b.z)).distance_to(Vector2(p.x, p.z)) < 2.6: return true
	return false

## After a move order: every man to the cover beside his place.
func take_positions(list: Array, point: Vector3) -> int:
	var n := 0
	for s in positions(list, point):
		if s.quality <= 0 or s.unit.target == null: continue
		s.unit.target = s.at
		s.unit.cover = {"spot": s.at, "toward": s.toward, "heavy": s.quality == 2}
		n += 1
	return n

## The order to take cover: every soldier to the nearest cover from where the danger lies. How many found some.
func take_cover(list: Array) -> int:
	var men: Array = able(list).filter(func(u): return foot(u) and u.get("garrisoned_in") == null and u.get("garrison_building") == null)
	if men.is_empty() or w.soldiers == null: return 0
	var at := _centre(men)
	var n := 0
	for s in covers(men, men.map(func(u): return u.node.position), at, _threat(men, at + Vector3(0, 0, 0.01)), COVER_REACH):
		if s.quality <= 0: continue
		w.order_move([s.unit], s.at)
		if s.unit.target == null: continue
		s.unit.target = s.at
		s.unit.cover = {"spot": s.at, "toward": s.toward, "heavy": s.quality == 2}
		n += 1
	return n

## The same for a line that was drawn (close_quarters.gd): nobody strays far from his place on it.
func take_places(slots: Array, facing: Vector3) -> void:
	var on: Array = slots.filter(func(s): return foot(s.unit))
	if on.is_empty(): return
	for s in covers(on.map(func(p): return p.unit), on.map(func(p): return p.at), on[on.size() / 2].at, facing, 3.5):
		if s.quality <= 0: continue
		s.unit.target = s.at
		s.unit.cover = {"spot": s.at, "toward": facing, "heavy": s.quality == 2}

## On top of soldiers.taken_mult.
func taken_mult(u: Dictionary, source: Dictionary) -> float:
	var m := 1.0
	if u.get("exposed", false) and foot(u) and not w.soldiers.in_cover(u) and not Soldiers._sheltered(u): m *= OPEN_ROAD
	if has_perk(u, "breaker"): m *= 0.88
	if has_perk(u, "urban") and u.get("garrison_building") != null: m *= 0.85
	if u.has("retreating"): m *= 0.8
	return m

func damage_mult(source: Dictionary) -> float:
	var m := 1.0
	if w.game_time < float(source.get("volley_until", -1.0)): m *= AMBUSH_VOLLEY * (1.5 if has_perk(source, "hunter") else 1.0)
	if source.has("suppressing"): m *= 0.5   # volume, not aim
	return m

func reload_mult(u: Dictionary) -> float:
	var m := 1.0
	if u.has("suppressing"): m *= 0.6
	if u.has("turret_left"): m *= 1.8
	if has_perk(u, "crew"): m *= 0.85
	if foot(u) and float(u.get("suppressed", 0.0)) > 0.25 and not w.soldiers.pinned(u): m *= 1.15
	return m

# ---------------------------------------------------------------- fire orders

func set_fire(list: Array, mode: String) -> void:
	for u in list:
		if mode == "free": u.erase("fire_mode")
		else: u.fire_mode = mode
		if mode != "free" and not u.get("forced", false): u.enemy = null

## Whether `u`, by its fire orders, opens fire on the target it found.
func vet(u: Dictionary, foe) -> Variant:
	if foe == null: return null
	match str(u.get("fire_mode", "free")):
		"return":
			return foe if w.game_time - float(u.get("last_hit", -100.0)) < 8.0 or float(u.get("suppressed", 0.0)) > 0.1 else null
		"ambush":
			var hit: bool = w.game_time - float(u.get("last_hit", -100.0)) < 5.0
			if not hit and w.gap_to(u, foe) > float(u.range) * AMBUSH_RANGE: return null
			if not hit: u.volley_until = w.game_time + VOLLEY_SECONDS
	return foe

# ---------------------------------------------------------------- drills

func _centre(list: Array) -> Vector3:
	var c := Vector3.ZERO
	for u in list: c += u.node.position
	return c / maxf(list.size(), 1.0)

func able(list: Array) -> Array:
	return list.filter(func(u): return not u.dead and u.dmg > 0.0 and u.key != "worker" and not u.get("fly", false) and not u.get("naval", false) and not u.has("retreating") and not u.get("stowed", false))

func _foes(owner: int, at: Vector3, reach: float) -> Array:
	return w.units.filter(func(u): return not u.dead and w.hostile(owner, int(u.owner)) and not u.get("fly", false) and u.node.position.distance_to(at) < reach)

func _known(owner: int, at: Vector3, reach: float) -> Array:
	return _foes(owner, at, reach).filter(func(u): return _seen(owner, u))

## What a drill would do, for the drawing on the ground and for doing it: {ok, base, movers, route, note, odds}.
func plan(kind: String, list: Array, point: Vector3) -> Dictionary:
	var men := able(list)
	var out := {"kind": kind, "ok": false, "at": point, "base": [], "movers": [], "route": PackedVector3Array(), "note": "", "target": null}
	if men.is_empty():
		out.note = "Select fighting troops first."
		return out
	var owner := int(men[0].owner)
	var from := _centre(men)
	var ahead := point - from
	ahead.y = 0.0
	ahead = ahead.normalized() if ahead.length() > 0.5 else Vector3.FORWARD
	var side := Vector3(-ahead.z, 0, ahead.x)
	var foes := _known(owner, point, 14.0)
	var pinned: int = foes.filter(func(u): return w.soldiers.pinned(u)).size()
	out.ok = true
	match kind:
		"suppress":
			out.base = men
			out.route = PackedVector3Array([from, point])
			out.note = "%d firing for 12 s" % men.size()
		"bound":
			for i in range(men.size()): (out.base if i % 2 else out.movers).append(men[i])
			out.route = PackedVector3Array([from, point])
			var flankers := _known(owner, from + ahead * 15.0, 45.0).filter(func(u): return absf((u.node.position - from).normalized().dot(side)) > 0.8)
			out.note = "Enemy on the flank: risky" if not flankers.is_empty() else "%d move, %d cover" % [out.movers.size(), out.base.size()]
		"flank":
			men.sort_custom(func(a, b): return _weight(a) > _weight(b))   # the heavy weapons stay and fire
			var stay := ceili(men.size() / 2.0) if men.size() > 1 else 0
			out.base = men.slice(0, stay)
			out.movers = men.slice(stay)
			var best := INF
			for way in [1.0, -1.0]:
				var a: Vector3 = _open(from + side * way * 26.0 + ahead * 4.0)
				var b: Vector3 = _open(point + side * way * 24.0)
				var watched := _known(owner, (a + b) * 0.5, 26.0).size() + (0 if w.open_ground(a) and w.open_ground(b) else 5)
				if watched < best:
					best = watched
					out.route = PackedVector3Array([from, a, b, point])
			out.note = "The way round is watched" if best > 0 else "%d pin him, %d go round unseen" % [out.base.size(), out.movers.size()]
		"assault":
			out.movers = men.filter(func(u): return foot(u))
			out.base = men.filter(func(u): return not foot(u))
			out.route = PackedVector3Array([from, point])
			out.ok = not out.movers.is_empty()
			out.note = "Assaults are for infantry." if not out.ok else ("Defender pinned: go" if not foes.is_empty() and pinned * 2 >= foes.size() else "Defender not pinned: costly")
		"breach":
			out.movers = men.filter(func(u): return foot(u))
			out.target = target_at(owner, point)
			out.ok = not out.movers.is_empty() and out.target != null
			if out.ok:
				out.at = _place(out.target)
				out.route = PackedVector3Array([from, out.at])
				var line := trench_line(out.target, from)
				if line.size() > 0:
					# Along the trench from its near end; machine guns and hulls stay out and fire ahead of the party.
					out.line = line
					var heavy: Array = men.filter(func(u): return _weight(u) >= 1.5)
					if out.movers.any(func(u): return _weight(u) < 1.5):
						out.base = heavy
						out.movers = out.movers.filter(func(u): return _weight(u) < 1.5)
					out.at = line[0].pos
					out.route = PackedVector3Array([from] + line.map(func(e): return e.pos))
					var inside := 0
					for e in line: inside += _holders(e).size()
					out.note = "%d stretches, %d inside; in from the end" % [line.size(), inside] if line.size() > 1 else "%d inside" % inside
				else:
					var hole: bool = w.quarters != null and w.quarters.ground_open(out.target, from)
					out.note = "Garrison %d, about %d s%s" % [_holders(out.target).size(), ceili(100.0 / _breach_rate(out.movers, out.target)), ": the wall is open" if hole else ""]
			else:
				out.note = "Breaching is for infantry." if out.movers.is_empty() else "Point at an enemy building, bunker or trench."
	return out

static func _weight(u: Dictionary) -> float:
	return 3.0 if str(u.key) == "machineGunTeam" else (2.0 if u.get("vehicle", false) else (1.5 if str(u.key) in ["mortarTeam", "sniper", "atgmTeam"] else 1.0))

func _open(p: Vector3) -> Vector3:
	if w.open_ground(p): return p
	for r in [6.0, 12.0]:
		for k in range(8):
			var q: Vector3 = p + Vector3.FORWARD.rotated(Vector3.UP, k * PI / 4.0) * r
			if w.open_ground(q): return q
	return p

## An enemy building or a manned trench at `point`.
func target_at(owner: int, point: Vector3):
	if w.fortifications != null:
		for e in w.fortifications.entries:
			if e.built and e.kind in ["trench", "dugout"] and w.hostile(owner, int(e.owner)) and e.pos.distance_to(point) < 7.0: return e
	var best = null
	var reach := INF
	for b in w.buildings:
		if b.dead or not b.built or not w.hostile(owner, int(b.owner)) or (owner == 0 and w.fog != null and not w.fog.shows(b)): continue
		var d: float = b.root.position.distance_to(point) - float(b.footprint) * 0.5
		if d < 4.0 and d < reach:
			best = b
			reach = d
	return best

static func _place(target: Dictionary) -> Vector3:
	return target.root.position if target.get("is_building", false) else target.pos

## The stretches of the trench that `target` is part of, from the end nearest to `from` on: [] for a building.
func trench_line(target: Dictionary, from: Vector3) -> Array:
	if target.get("is_building", false): return []
	var linked := [target]
	for e in linked:   # (it grows as it goes)
		if linked.size() >= 12: break
		for other in w.fortifications.entries:
			if not other.dead and other.built and other.kind in ["trench", "dugout"] and int(other.owner) == int(target.owner) and other.pos.distance_to(e.pos) < LINKED \
				and not linked.any(func(k): return is_same(k, other)): linked.append(other)
	# Its two ends are the pair farthest apart; go in at the one that is nearer.
	var ends := [linked[0], linked[0]]
	for a in linked:
		for b in linked:
			if a.pos.distance_to(b.pos) > ends[0].pos.distance_to(ends[1].pos): ends = [a, b]
	var at: Dictionary = ends[0] if ends[0].pos.distance_to(from) <= ends[1].pos.distance_to(from) else ends[1]
	var out := []
	while not linked.is_empty():
		var next = null
		for e in linked:
			if next == null or e.pos.distance_to(at.pos) < next.pos.distance_to(at.pos): next = e
		linked = linked.filter(func(e): return not is_same(e, next))
		out.append(next)
		at = next
	return out

func _holders(target: Dictionary) -> Array:
	if target.get("is_building", false): return preload("res://scripts/urban_garrison.gd").occupants(target)
	return w.units.filter(func(u): return not u.dead and is_same(u.get("garrisoned_in"), target))

func _breach_rate(men: Array, target: Dictionary) -> float:
	var power := 0.0
	for u in men:
		if not u.dead and not w.soldiers.pinned(u): power += float(u.hp) / float(u.max_hp) * (2.0 if has_perk(u, "urban") else 1.0)
	var against := 1.0
	for u in _holders(target): against += 1.4 * float(u.hp) / float(u.max_hp)
	var hole: bool = w.quarters != null and target.get("is_building", false) and not men.is_empty() and w.quarters.ground_open(target, _centre(men))
	return clampf(9.0 * power / against * (w.quarters.ENTRY if hole else 1.0), 0.5, 25.0)

func order(kind: String, list: Array, point: Vector3, quiet := false) -> bool:
	var p := plan(kind, list, point)
	var mine: bool = not quiet and w.hud != null
	if not p.ok:
		if mine: w.hud.notice(p.note)
		return false
	var men: Array = p.base + p.movers
	if int(men[0].owner) == 0 and p.target != null and p.target.get("is_building", false) and not w.hostile(0, int(p.target.owner)): return false
	_leave(men)
	p.merge({"owner": int(men[0].owner), "stage": 0, "t": 0.0, "meter": 0.0, "mover": 0})
	_issuing = true
	match kind:
		"suppress":
			_suppress(p.base, point, 12.0)
		"bound":
			w.order_move(p.base, _centre(p.base), true)
			_bound(p)
		"flank":
			_suppress(p.base, point, 40.0)
			w.order_move(p.movers, p.route[1])
			for u in p.movers: u.legs = [{"at": p.route[2], "attack": false}]
		"assault":
			var way: Vector3 = (point - p.route[0]).normalized()
			if p.movers.any(func(u): return w.game_time >= float(u.get("grenade_at", 0.0))):
				w.field_command.screen(point - way * 9.0, 7.0, 10.0)
			w.order_move(p.movers, point - way * 9.0)
			if not p.base.is_empty(): _suppress(p.base, point, 15.0)
		"breach":
			if not p.base.is_empty(): _suppress(p.base, point, 40.0)
			for i in range(p.movers.size()):
				w.order_move([p.movers[i]], w._approach_candidate(p.target, p.movers[i].node.position, i) if p.target.get("is_building", false) else p.at)
	_issuing = false
	for u in men: u.drill = kind
	running.append(p)
	if mine: w.hud.notice("%s: %s." % [DRILLS[kind][0], p.note])
	return true

func _suppress(list: Array, at: Vector3, seconds: float) -> void:
	for u in list:
		u.suppressing = {"at": at, "until": w.game_time + seconds}
		if Vector2(u.node.position.x - at.x, u.node.position.z - at.z).length() > float(u.range) * 0.95:
			w.order_move([u], at + (u.node.position - at).normalized() * float(u.range) * 0.85)

func _bound(p: Dictionary) -> void:
	var half: Array = (p.movers if p.mover == 0 else p.base).filter(func(u): return not u.dead)
	p.t = 0.0
	if half.is_empty(): return
	var c := _centre(half)
	var left: float = Vector2(p.at.x - c.x, p.at.z - c.z).length()
	_issuing = true
	w.order_move(half, c + (p.at - c).normalized() * minf(left, 14.0 if p.stage == 0 else 26.0))
	_issuing = false
	p.stage += 1

## Orders from elsewhere take a unit out of its drill (soldiers.ordered).
func ordered(u: Dictionary) -> void:
	if w.quarters != null: w.quarters.ordered(u)
	if _issuing: return
	u.erase("suppressing")
	if u.has("drill"): _leave([u])

func _leave(men: Array) -> void:
	for u in men:
		u.erase("suppressing")
		if not u.has("drill"): continue
		u.erase("drill")
		for p in running:
			p.base = p.base.filter(func(o): return not is_same(o, u))
			p.movers = p.movers.filter(func(o): return not is_same(o, u))

func _finish(p: Dictionary) -> void:
	running.erase(p)
	for u in p.base + p.movers:
		u.erase("drill")
		u.erase("suppressing")

func _tell(p: Dictionary, text: String) -> void:
	if p.owner == 0 and w.hud != null: w.hud.notice(text, p.at)

func _step(p: Dictionary, dt: float) -> void:
	p.base = p.base.filter(func(u): return not u.dead)
	p.movers = p.movers.filter(func(u): return not u.dead)
	p.t += dt
	if (p.base + p.movers).is_empty() or p.t > 90.0:
		_finish(p)
		return
	match p.kind:
		"suppress":
			if p.t > 12.0 or not p.base.any(func(u): return u.has("suppressing")): _finish(p)
		"bound":
			var half: Array = p.movers if p.mover == 0 else p.base
			if half.any(func(u): return u.target != null) and p.t < 12.0: return
			if (p.base + p.movers).all(func(u): return u.node.position.distance_to(p.at) < 16.0) or p.stage > 14:
				_finish(p)
				return
			p.mover = 1 - p.mover
			_bound(p)
		"flank":
			var men: Array = p.movers
			if men.is_empty():
				_finish(p)
				return
			if men.filter(func(u): return w.soldiers.pinned(u)).size() * 2 > men.size():
				_tell(p, "The flanking party was seen and is pinned down.")
				_finish(p)
				return
			if _centre(men).distance_to(p.route[2]) < 12.0 or men.all(func(u): return u.target == null and not u.has("legs")):
				_issuing = true
				_charge(men, p)
				_issuing = false
				_tell(p, "Flank: the party is in place and attacks from the side.")
				for u in men: u.erase("drill")
				p.movers = []
				p.kind = "suppress"
				p.t = 4.0   # the base of fire keeps on a little longer
		"assault":
			if p.movers.is_empty():
				_finish(p)
			elif p.stage == 0 and (_centre(p.movers).distance_to(p.at) < 13.0 or p.movers.all(func(u): return u.target == null)):
				p.stage = 1
				_grenades(p)
				_issuing = true
				_charge(p.movers, p)
				_issuing = false
				_finish(p)
		"breach":
			_step_breach(p, dt)

func _charge(men: Array, p: Dictionary) -> void:
	var foes := _known(p.owner, p.at, 16.0)
	if foes.is_empty():
		w.order_move(men, p.at, true)
		return
	for i in range(men.size()): w.order_attack([men[i]], foes[i % foes.size()])

func _grenades(p: Dictionary) -> void:
	var ready: Array = p.movers.filter(func(u): return foot(u) and w.game_time >= float(u.get("grenade_at", 0.0)))
	if ready.is_empty(): return
	for u in ready: u.grenade_at = w.game_time + GRENADE_AGAIN
	var hand: Dictionary = ready[0].duplicate()   # (its own weapon's name must not follow the grenade)
	hand.munition = "mortar"
	w.effects.explosion(p.at + Vector3.UP * 0.4, 1.3, true)
	w.soldiers.burst(p.at, 5.0, p.owner)
	for foe in _foes(p.owner, p.at, 6.0):
		if foot(foe) and foe.get("garrison_building") == null: w.damage(foe, minf(12.0 * ready.size(), 55.0), hand)

func _step_breach(p: Dictionary, dt: float) -> void:
	if p.has("line"):
		_step_trench(p, dt)
		return
	var t: Dictionary = p.target
	if p.movers.is_empty() or t.get("dead", false) or not w.hostile(p.owner, int(t.owner)):
		_finish(p)
		return
	var reach: float = (w.site_reach(t) + 4.0) if t.get("is_building", false) else 9.0
	var near: Array = p.movers.filter(func(u): return Vector2(u.node.position.x - p.at.x, u.node.position.z - p.at.z).length() < reach)
	if near.is_empty():
		if p.t > 60.0: _finish(p)
		return
	if p.stage == 0:
		p.stage = 1
		w.effects.explosion(near[0].node.position.lerp(p.at, 0.4) + Vector3.UP, 1.2, false)
		if t.get("is_building", false):
			var charge: Dictionary = near[0].duplicate()
			charge.munition = "rocket"
			w.damage(t, float(t.max_hp) * 0.04, charge)   # the hole in the wall stays
	p.t = 1.0
	p.meter += _breach_rate(near, t) * dt
	t.breach = {"by": p.owner, "meter": p.meter}
	for h in _holders(t):
		if randf() < dt * 0.6: w.soldiers.suppress(near[randi() % near.size()], 0.2)
	if p.meter < 100.0: return
	t.erase("breach")
	for h in _holders(t):
		if t.get("is_building", false): w.UrbanGarrison.exit_unit(w, h, t)
		else: w.fortifications.exit_unit(h)
		h.suppressed = 1.0
		w.damage(h, float(h.max_hp) * 0.55, near[0])
	if t.get("is_building", false): t.cleared_by = {"owner": p.owner, "until": w.game_time + 60.0}
	else: t.owner = p.owner
	_tell(p, "%s cleared." % (t.def.name if t.get("is_building", false) else "Enemy position"))
	_finish(p)

## Rolling up a trench: a grenade round the corner, in after it, and on to the next stretch with the enemy running before them.
func _step_trench(p: Dictionary, dt: float) -> void:
	while not p.line.is_empty() and (p.line[0].dead or int(p.line[0].owner) == int(p.owner)): p.line.pop_front()
	if p.line.is_empty():
		_tell(p, "The trench is cleared.")
		_finish(p)
		return
	if p.movers.is_empty():
		_finish(p)
		return
	if p.movers.filter(func(u): return w.soldiers.pinned(u)).size() * 2 > p.movers.size():
		_tell(p, "The trench party is pinned down. What it has taken it keeps.")
		_finish(p)
		return
	var e: Dictionary = p.line[0]
	if not is_same(p.target, e):
		p.target = e
		p.at = e.pos
		p.stage = 0
		p.t = 0.0
		_issuing = true
		for u in p.movers:
			var inside = u.get("garrisoned_in")
			if inside != null: w.fortifications.exit_unit(u)
			w.order_move([u], e.pos)
		_issuing = false
		for u in p.base:
			if u.has("suppressing"): u.suppressing = {"at": p.line[mini(1, p.line.size() - 1)].pos, "until": w.game_time + 20.0}   # ahead of the party
	var near: Array = p.movers.filter(func(u): return Vector2(u.node.position.x - e.pos.x, u.node.position.z - e.pos.z).length() < 8.0)
	if near.is_empty(): return
	if p.stage == 0:
		p.stage = 1
		if w.game_time >= float(p.get("grenades", 0.0)):
			p.grenades = w.game_time + TRENCH_GRENADES
			var hand: Dictionary = near[0].duplicate()
			hand.munition = "grenade"
			hand.erase("round")
			w.effects.explosion(e.pos + Vector3.UP * 0.4, 0.9, true)
			for h in _holders(e):
				w.soldiers.suppress(h, 1.5)
				w.damage(h, 30.0, hand)
			p.meter += 25.0
	p.t = 1.0
	p.meter += _breach_rate(near, e) * dt * 1.4
	if randf() < dt * 0.5 and not _holders(e).is_empty(): w.soldiers.suppress(near[randi() % near.size()], 0.2)
	if p.meter < 100.0: return
	p.meter = 35.0   # they are moving: the next stretch starts with the enemy off balance
	var next: Dictionary = p.line[1] if p.line.size() > 1 else {}
	for h in _holders(e):
		w.fortifications.exit_unit(h)
		w.damage(h, float(h.max_hp) * 0.35, near[0])
		if h.dead: continue
		h.suppressed = 1.0
		if not next.is_empty() and w.fortifications._seat_unit_immediately(h, next): continue   # he runs along the trench
	e.owner = p.owner

# ---------------------------------------------------------------- hulls

## A hit that went in (field_command.struck).
func part_hit(u: Dictionary, amount: float, source: Dictionary) -> void:
	if amount < u.max_hp * 0.05: return
	var roll := randf()
	if roll < 0.05 and not u.has("optics_left"):
		u.optics_left = PART_SECONDS
		u.clear_range = float(u.range)
		u.range = float(u.range) * 0.6
		_part_word(u, "sights are broken: it sees and shoots only close in")
	elif roll > 0.95 and u.get("turret") != null:
		u.turret_left = PART_SECONDS
		_part_word(u, "turret is jammed: it fires slowly")
	if u.hp < u.max_hp * BAIL_AT and randf() < BAIL_CHANCE and not u.has("general") and (u.get("cargo", []) as Array).is_empty():
		u.dead = true   # out of the fight at once; laid out as a derelict on the next tick
		u.killed = true
		_bailing.append(u)

func _part_word(u: Dictionary, what: String) -> void:
	if int(u.owner) == 0 and w.hud != null: w.hud.notice("%s (%s): the %s." % [call_sign(u), w.unit_defs.get(u.key, {}).get("name", u.key), what], u.node.position)

func _bail(u: Dictionary) -> void:
	w.units.erase(u)
	u.selected = false
	u.ring.visible = false
	u.enemy = null
	u.target = null
	if u.get("dust") != null: u.dust.emitting = false
	if u.get("engine") is Node and is_instance_valid(u.engine): u.engine.queue_free()
	if w.support != null: w.support.lost(u)
	if w.fog != null: u.node.visible = true
	derelicts.append({"key": u.key, "node": u.node, "at": u.node.position, "heading": u.heading, "share": float(u.hp) / float(u.max_hp), "from": int(u.owner), "by": -1, "t": 0.0, "until": w.game_time + 240.0})
	if w.hud != null and (int(u.owner) == 0 or _seen(0, u)):
		w.hud.notice("The crew of %s %s bailed out. Infantry that reaches it can take it over." % ["your" if int(u.owner) == 0 else "an enemy", w.unit_defs.get(u.key, {}).get("name", u.key)], u.node.position)

func _derelicts(dt: float) -> void:
	for d in derelicts.duplicate():
		if w.game_time > float(d.until):
			if is_instance_valid(d.node): d.node.queue_free()
			derelicts.erase(d)
			continue
		var by := -1
		for u in w.soldiers._near(d.at, 6.0):
			if not foot(u): continue
			if by >= 0 and by != int(u.owner):
				by = -2
				break
			by = int(u.owner)
		if by < 0 or not w.unit_allowed(by, d.key) and by != d.from:
			d.t = 0.0
			continue
		d.t = d.t + dt if d.by == by else 0.0
		d.by = by
		if d.t < CAPTURE_SECONDS: continue
		derelicts.erase(d)
		if is_instance_valid(d.node): d.node.queue_free()
		var u: Dictionary = w.spawn_unit(d.key, d.at, by)
		u.heading = d.heading
		u.hp = float(u.max_hp) * maxf(0.3, d.share)
		if w.hud != null and (by == 0 or d.from == 0):
			w.hud.notice(("Your infantry took over a %s." if by == 0 else "The enemy took over your abandoned %s.") % w.unit_defs.get(d.key, {}).get("name", d.key), d.at)

func _mend(u: Dictionary, dt: float) -> void:
	if w.game_time - float(u.get("last_hit", -100.0)) < 4.0: return
	for part in ["optics_left", "turret_left"]:
		if not u.has(part): continue
		u[part] -= dt
		if u[part] <= 0.0:
			u.erase(part)
			if part == "optics_left":
				u.range = float(u.clear_range)
				u.erase("clear_range")

# ---------------------------------------------------------------- retreat

func _home(u: Dictionary):
	var best = null
	var reach := INF
	for b in w.buildings:
		if b.dead or not b.built or int(b.owner) != int(u.owner) or b.def.get("settlement") == null and b.key != "hq": continue
		var d: float = b.root.position.distance_to(u.node.position)
		if d < reach:
			reach = d
			best = b
	return best

func retreat(list: Array) -> int:
	var n := 0
	for u in able(list):
		var home = _home(u)
		if home == null: continue
		_leave([u])
		if u.get("garrison_building") != null or u.get("garrisoned_in") != null: u.target = u.node.position
		w.order_move([u], w._approach_candidate(home, u.node.position, n))
		u.retreating = {"town": home, "until": w.game_time + 100.0}
		n += 1
	return n

func _step_retreat(u: Dictionary, dt: float) -> void:
	var r: Dictionary = u.retreating
	if r.town.dead or w.game_time > float(r.until) and not r.get("home", false):
		u.erase("retreating")
		return
	if not r.get("home", false):
		r.home = Vector2(u.node.position.x - r.town.root.position.x, u.node.position.z - r.town.root.position.z).length() < w.site_reach(r.town) + 12.0
		if not r.home and u.target == null:
			_issuing = true   # (a retreating squad is deaf to every order but this one)
			w.order_move([u], w._approach_candidate(r.town, u.node.position, 0))
			_issuing = false
		if not r.home: u.retreating = r
		return
	var need := minf(float(u.max_hp) - float(u.hp), float(u.max_hp) * 0.05 * dt)
	if need > 0.01:
		if int(u.owner) != 0 or w.economy.pay({"money": need * HEAL_COST}): u.hp += need
		else: u.erase("retreating")
	if float(u.hp) >= float(u.max_hp) - 0.5:
		u.hp = u.max_hp
		u.erase("retreating")
		if int(u.owner) == 0 and w.hud != null: w.hud.notice("%s is back to full strength." % call_sign(u), u.node.position)

## Orders pass a retreating squad by.
func deaf(u: Dictionary) -> bool:
	return u.has("retreating") and int(u.owner) == 0

# ---------------------------------------------------------------- every tick

func update(delta: float) -> void:
	for u in _bailing: _bail(u)
	_bailing.clear()
	_tick += delta
	if _tick < 0.25: return
	var dt := _tick
	_tick = 0.0
	for p in running.duplicate(): _step(p, dt)
	_derelicts(dt)
	for u in w.units:
		if u.dead: continue
		if u.has("suppressing"): _fire_on(u)
		if u.has("optics_left") or u.has("turret_left"): _mend(u, dt)
		if u.has("retreating"): _step_retreat(u, dt)
		if float(u.get("suppressed", 0.0)) > 0.0 and w.game_time >= float(u.get("exposed_at", 0.0)):
			u.exposed_at = w.game_time + 1.5
			u.exposed = on_road(u.node.position)
	_think -= dt
	if _think <= 0.0:
		_think = 4.0
		_rivals()

func _fire_on(u: Dictionary) -> void:
	var s: Dictionary = u.suppressing
	if w.game_time > float(s.until):
		u.erase("suppressing")
		return
	if u.target != null: return
	if u.enemy != null and u.enemy.node.position.distance_to(s.at) < 12.0: return
	var foes := _known(int(u.owner), s.at, 9.0)
	for foe in foes:
		if w.effectiveness(u, foe) > 0.01 and w.gap_to(u, foe) <= float(u.range):
			u.enemy = foe
			u.forced = true
			return
	u.enemy = null
	# Nobody in sight there: fire at the place itself. It keeps down whoever hides in it.
	if u.reload > 0.0 or w.soldiers.pinned(u) or Vector2(u.node.position.x - s.at.x, u.node.position.z - s.at.z).length() > float(u.range) * 1.05: return
	if not Costs.shot(w, u, ""):
		u.erase("suppressing")
		return
	u.reload = float(u.cooldown)
	u.last_fire = w.game_time
	var spot: Vector3 = s.at + Vector3(randf_range(-2.5, 2.5), 0.8, randf_range(-2.5, 2.5))
	w.effects.tracer(u.node.position + Vector3.UP * 1.5, spot)
	for foe in _foes(int(u.owner), s.at, 6.0): w.soldiers.suppress(foe, 0.25 if _weight(u) >= 2.0 else 0.12)

## Rival squads use the same ground: they go round a pinned enemy or rush him, keep down one in cover, break into a building
## that is held against them, and pull a broken squad out.
func _rivals() -> void:
	var on := {}
	var held := {}
	var covered := {}
	for u in w.units:
		if u.dead or int(u.owner) == 0 or not foot(u): continue
		for perk in choices(u).slice(0, 1): choose(u, choices(u)[randi() % choices(u).size()])
		if u.has("drill") or u.has("retreating") or Soldiers._sheltered(u) or u.enemy == null: continue
		if float(u.hp) < float(u.max_hp) * 0.3 and w.game_time - float(u.get("last_hit", -100.0)) < 4.0 and randf() < 0.35:
			retreat([u])
		elif u.enemy.get("is_building", false):
			if not _holders(u.enemy).is_empty(): held.get_or_add("%d %d" % [u.owner, u.enemy.node.get_instance_id()], []).append(u)
		elif foot(u.enemy):
			(on if w.soldiers.pinned(u.enemy) else covered).get_or_add("%d %d" % [u.owner, u.enemy.node.get_instance_id()], []).append(u)
	for key in on:
		if on[key].size() >= 3:
			var men: Array = on[key].slice(0, 8)
			var at: Vector3 = men[0].enemy.node.position
			order("assault" if men.size() >= 5 and _centre(men).distance_to(at) < 40.0 and randf() < 0.4 else "flank", men, at, true)
			return
	for key in held:
		if held[key].size() >= 5 and held[key].size() > _holders(held[key][0].enemy).size() and randf() < 0.5:
			order("breach", held[key].slice(0, 10), held[key][0].enemy.root.position, true)
			return
	for key in covered:
		if covered[key].size() >= 4 and w.soldiers.in_cover(covered[key][0].enemy) and randf() < 0.3:
			var men: Array = covered[key].slice(0, 8)
			men.sort_custom(func(a, b): return _weight(a) > _weight(b))
			order("suppress", men.slice(0, ceili(men.size() / 2.0)), men[0].enemy.node.position, true)
			return

# ---------------------------------------------------------------- saves

const KEPT := ["call_sign", "perks", "kills", "fire_mode", "optics_left", "turret_left", "round", "face"]

static func keep(u: Dictionary) -> Dictionary:
	var out := {}
	for key in KEPT:
		if u.has(key): out[key] = u[key]
	return out

static func put_back(u: Dictionary, saved: Dictionary) -> void:
	for key in KEPT:
		if saved.has(key): u[key] = saved[key]
	if u.has("optics_left"):
		u.clear_range = float(u.range)   # (the saved range is the whole one)
		u.range = float(u.range) * 0.6

func capture() -> Dictionary:
	return {"serial": _serial, "derelicts": derelicts.map(func(d): return {"key": d.key, "at": [d.at.x, d.at.y, d.at.z], "heading": d.heading, "share": d.share, "from": d.from, "left": float(d.until) - w.game_time})}

func clear() -> void:
	running.clear()
	_bailing.clear()
	for d in derelicts:
		if is_instance_valid(d.node): d.node.queue_free()
	derelicts.clear()

func restore(data: Dictionary) -> void:
	clear()
	_serial = int(data.get("serial", 0))
	for d in data.get("derelicts", []):
		var u: Dictionary = w.spawn_unit(str(d.key), Vector3(d.at[0], d.at[1], d.at[2]), int(d.from))
		u.heading = float(d.heading)
		u.node.rotation.y = u.heading
		w.units.erase(u)
		u.dead = true
		derelicts.append({"key": u.key, "node": u.node, "at": u.node.position, "heading": u.heading, "share": float(d.share), "from": int(d.from), "by": -1, "t": 0.0, "until": w.game_time + float(d.left)})

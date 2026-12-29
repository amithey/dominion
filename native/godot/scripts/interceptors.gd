extends RefCounted
## Interceptors in flight. A battery that sees a missile works out where the two can meet, fires so as to be there at that
## moment, and the missile flies on until its interceptor reaches it: struck, it breaks up and its wreckage falls burning;
## missed, the interceptor destroys itself behind it. The odds of an engagement are modern_warfare.gd's, the reach and speed
## of each system missile_data.gd's. Lasers strike at once.
##
## Israel's Iron Dome and the lasers also shoot down artillery rockets (effects.gd projectiles whose `by` is hostile), and
## leave alone those that will fall on open ground.
##
## Nothing here is saved: a missile whose interceptor was on its way when the match was saved is engaged again on loading.
const Data := preload("res://scripts/missile_data.gd")
const Ordnance := preload("res://scripts/ordnance.gd")
const Prices := preload("res://scripts/prices.gd")
const LOOK_AHEAD := 9.0       # seconds: no battery plans an engagement farther off
const EVERY := 0.1            # seconds between two looks at a missile
## body, its size, flame (m), how steeply it leaves (radians above the ground), its smoke (as in Ordnance.FLIGHTS).
const KINDS := {
	"tamir": {"body": "tamir", "k": 1.3, "flame": 2.4, "up": 1.2, "trail": [0.9, 0.3, 1.7, 4.5, 0.6, 0.95]},
	"sam": {"body": "sam", "k": 1.3, "flame": 4.2, "up": 1.35, "trail": [1.0, 0.5, 2.9, 5.0, 0.66, 0.93]},
	"pac3": {"body": "pac3", "k": 1.3, "flame": 4.6, "up": 1.0, "trail": [1.0, 0.5, 2.8, 5.5, 0.66, 0.94]},
	"abm": {"body": "abm", "k": 1.4, "flame": 7.0, "up": 1.45, "trail": [1.2, 0.9, 4.6, 9.0, 0.72, 0.95]},
}
var w: Node
var shots: Array = []     # {m or rocket, d, node, from, turn, to, t, dur, hit, kind, id, first}
var _rockets := 0.0

func _init(world: Node) -> void:
	w = world

func clear() -> void:
	for s in shots:
		if is_instance_valid(s.node): s.node.queue_free()
	shots.clear()

static func kind_of(world: Node, d: Dictionary) -> String:
	if d.kind in ["abmLauncher", "saudiThaad", "aegisCruiser", "goldenDome"]: return "abm"
	if Data.iron_dome(world, int(d.owner), str(d.kind)) or d.kind == "ironDome": return "tamir"
	var id: String = preload("res://scripts/factions.gd").identity(world, int(d.owner))
	return "pac3" if id in ["usa", "japan", "netherlands", "saudi", "germany", "ukraine", "south_korea"] and d.kind in ["samSite", "samLauncher"] else "sam"

# ---------------------------------------------------------------- the magazine

static func rounds(world: Node, d: Dictionary) -> int:
	var full := Data.magazine(world, int(d.owner), str(d.kind))
	if full <= 0: return 99
	if not d.ent.has("rounds"): return full
	return mini(full, int(d.ent.rounds) + int((world.game_time - float(d.ent.rounds_at)) / Data.restock(str(d.kind))))

static func spend(world: Node, d: Dictionary, n: int) -> void:
	var left := rounds(world, d)
	if left >= 99: return
	d.ent.rounds = maxi(0, left - n)
	d.ent.rounds_at = world.game_time

# ---------------------------------------------------------------- where the two meet

## Seconds from now at which an interceptor of `d` can meet missile `m`, or -1. `m.fly_at(seconds)` is missiles.where().
func meeting(d: Dictionary, m: Dictionary, reach: float, speed: float, space: bool) -> float:
	var left: float = m.dur - m.t
	var from: Vector3 = d.node.position
	var step := 0.2
	var s := 0.4
	while s < minf(left - 0.12, LOOK_AHEAD):
		var f: float = w.missiles.share(m, m.t + s)
		if allowed(m, f, space):
			var p: Vector3 = w.missiles.position_at(m, f)
			if Vector2(p.x - from.x, p.z - from.z).length() <= reach and flight_time(from, p, speed) <= s:
				return s
		s += step
	return -1.0

static func flight_time(from: Vector3, to: Vector3, speed: float) -> float:
	return 0.35 + from.distance_to(to) * 1.06 / speed

## Whether a battery may meet the missile at the share `f` of its way: on a high arc only an exo-atmospheric one before the dive.
static func allowed(m: Dictionary, f: float, space: bool) -> bool:
	var path := str(m.get("path", ""))
	if path == "glide":
		return f > (0.3 if space else 0.72)
	if m.arc:
		return f > (0.3 if space else 0.6)
	return f > 0.08

## Every battery that can meets missile `m`; called from its flight. Lasers settle it at once: true when it is destroyed.
func consider(m: Dictionary, at: Vector3, f: float) -> bool:
	if float(m.get("look_at", -1.0)) > w.missiles.clock:
		return false
	m.look_at = w.missiles.clock + EVERY
	var Modern := preload("res://scripts/modern_warfare.gd")
	var Costs := preload("res://scripts/war_costs.gd")
	if not m.has("engaged"): m.engaged = {}
	if Modern.dome_ready(w, m, f):
		var s := 1.1
		if m.t + s < m.dur:
			var there: Vector3 = w.missiles.position_at(m, w.missiles.share(m, m.t + s))
			var chance: float = Modern.dome_pay(w, m)
			if chance > 0.0:
				_fire({"kind": "goldenDome", "owner": 0}, m, there + Vector3(randf_range(-40, 40), 120.0, randf_range(-40, 40)), there, s, randf() < chance, 1)
	var cls: String = Modern.class_of(m)
	for d in Modern.defenders(w):
		var id: int = d.node.get_instance_id()
		if m.engaged.has(id) or not w.hostile(d.owner, int(m.owner)):
			continue
		var chance: float = Modern.intercept_chance(w, d.kind, m, d.owner)
		if chance <= 0.0 or Modern.reloading(w, d) or rounds(w, d) <= 0:
			continue
		var aloft := Data.radar_aloft(w, int(d.owner), d.node.position)
		var reach := Data.defence_reach(w, int(d.owner), d.kind, cls, aloft)
		var gap := Vector2(d.node.position.x - at.x, d.node.position.z - at.z).length()
		var instant: bool = d.kind in ["laserAD", "railgunShip"]
		var when := 0.0
		if instant:
			if gap > reach * 0.9 or not allowed(m, f, false): continue
		else:
			if cls in Data.LOW and gap > reach * 1.35: continue      # not over the horizon yet
			when = meeting(d, m, reach, Data.interceptor_speed(w, int(d.owner), d.kind), Data.in_space(w, int(d.owner), d.kind))
			if when < 0.0: continue
		if not Costs.pay(w, int(d.owner), Prices.intercept(w, int(d.owner), d.kind, cls), 0.0, "intercepts"):
			Costs.blocked(w, d.ent, "interceptor budget")
			continue
		m.engaged[id] = true
		Modern.start_reload(w, d)
		var from: Vector3 = d.node.position + Vector3.UP * (5.0 if d.kind == "samSite" else 3.0)
		var roll := randf()
		var hit := roll < chance
		if w.get("directorate") != null: w.directorate.effects.rolled(int(d.owner), d.kind, chance, roll)
		if instant:
			if d.kind == "laserAD": w.effects.beam(from, at)
			else:
				w.effects.shots.muzzle(Ordnance.GUNS.railgun, from, at - from)
				w.effects.gun_sound(Ordnance.GUNS.railgun, from)
				w.effects.shots.air.round_to(from, at, 0.12, Color(0.55, 0.78, 1.0), {"len": 60.0, "width": 0.16})
			Modern.settle(w, m, d, hit)
			if hit:
				broken(m, at)
				return true
			continue
		# Two interceptors against a warhead that falls at kilometres a second, one against anything slower.
		var salvo := 2 if cls in Data.FALLING else 1
		spend(w, d, salvo)
		var there: Vector3 = w.missiles.position_at(m, w.missiles.share(m, m.t + when))
		var first_kills := randf() < 0.7
		for i in range(salvo):
			_fire(d, m, from, there, when + i * 0.28, hit and (i == salvo - 1 or first_kills), salvo, i * 0.28)
	return false

func _fire(d: Dictionary, m: Dictionary, from: Vector3, to: Vector3, dur: float, hit: bool, salvo: int, delay := 0.0) -> void:
	var look: Dictionary = KINDS[kind_of(w, d)]
	var node := Node3D.new()
	var body := MeshInstance3D.new()
	body.mesh = Ordnance.body(look.body)
	body.scale = Vector3.ONE * look.k
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(body)
	var plume := Ordnance.plume(look.flame)
	plume.position.z = Ordnance.body_length(look.body) * 0.5 * look.k
	node.add_child(plume)
	node.visible = delay <= 0.0
	w.missiles.add_child(node)
	node.global_position = from
	var flat := Vector3(to.x - from.x, 0.0, to.z - from.z).normalized()
	var ahead: Vector3 = flat * cos(look.up) + Vector3.UP * sin(look.up)
	if from.y > to.y + 60.0: ahead = (to - from).normalized()     # from orbit
	shots.append({"m": m, "d": d, "node": node, "look": look, "from": from, "ahead": ahead, "to": to, "t": -delay, "dur": dur - delay, "hit": hit,
		"last": delay > 0.0 or salvo == 1, "was": from})

# ---------------------------------------------------------------- flight

func step(delta: float) -> void:
	for i in range(shots.size() - 1, -1, -1):
		var s: Dictionary = shots[i]
		s.t += delta
		if s.t < 0.0: continue
		if not s.get("gone", false):
			s.gone = true
			s.node.visible = true
			w.effects.shots.backblast(s.from, s.ahead, 2.2 if s.look.body == "abm" else 1.5)
			if w.effects.audio: w.effects.audio.play("missile_launch", s.from, -3.0, 2.0)
		var alive: bool = s.has("rocket") and w.effects._projectiles.any(func(p): return is_same(p, s.rocket)) or s.has("m") and w.missiles.is_flying(s.m)
		var u: float = minf(s.t / s.dur, 1.0)
		if alive:
			# It is steered to where its target will be when it gets there.
			s.to = _ahead_of(s, maxf(s.dur - s.t, 0.0))
		var dist: float = s.from.distance_to(s.to)
		var k := u * (0.45 + 0.55 * u) if u < 1.0 else 1.0
		var turn: Vector3 = s.from + s.ahead * dist * 0.45
		var p: Vector3 = s.from.lerp(turn, k).lerp(turn.lerp(s.to, k), k)
		var was: Vector3 = s.was
		s.was = p
		s.node.global_position = p
		if p.distance_to(was) > 0.01:
			var way := (p - was).normalized()
			s.node.look_at(p + way, Vector3.UP if absf(way.y) < 0.98 else Vector3.RIGHT)
			var burns := u < 0.72
			(s.node.get_node("Plume") as Node3D).visible = burns
			var tail: Vector3 = way * Ordnance.body_length(s.look.body) * 0.5 * s.look.k
			w.effects.shots.trail(s.look.trail if burns else [2.0, 0.2, 1.0, 2.5, 0.2, 0.95], was - tail, p - tail, delta, s, clampf((0.72 - u) / 0.08, 0.0, 1.0) if burns else 1.0)
		if u < 1.0: continue
		s.node.queue_free()
		shots.remove_at(i)
		if s.has("rocket"):
			if alive and s.hit:
				w.effects.shoot_down(s.rocket)
				_burst(p, 0.8)
				_wreck(p, Vector3(s.rocket.to) - Vector3(s.rocket.from), 3, 0.5)
			else: _burst(p + Vector3(randf_range(-3, 3), 3.0, randf_range(-3, 3)), 0.5)
			continue
		if not alive:
			_burst(p, 0.5)        # its target is gone: it destroys itself
			continue
		if s.hit:
			preload("res://scripts/modern_warfare.gd").settle(w, s.m, s.d, true)
			broken(s.m, p)
			w.missiles.shot_down(s.m)
		else:
			_burst(p + way_past(s.m) + Vector3(randf_range(-4, 4), randf_range(1, 5), randf_range(-4, 4)), 0.6)
			if s.last: preload("res://scripts/modern_warfare.gd").settle(w, s.m, s.d, false)
	_rockets += delta
	if _rockets >= EVERY:
		_rockets = 0.0
		_watch_rockets()

func _ahead_of(s: Dictionary, seconds: float) -> Vector3:
	if s.has("rocket"):
		var p: Dictionary = s.rocket
		return Ordnance.place(p.f, p, Ordnance.progress(p.f, minf((p.t + seconds) / p.time, 1.0)))
	return w.missiles.position_at(s.m, w.missiles.share(s.m, s.m.t + seconds))

func way_past(m: Dictionary) -> Vector3:
	var f: float = w.missiles.share(m, m.t)
	return (w.missiles.position_at(m, f) - w.missiles.position_at(m, maxf(f - 0.01, 0.0))).normalized() * -5.0

## The interceptors on their way to `m` from the battery `id` (missiles.capture).
func pending(m: Dictionary, id) -> bool:
	return shots.any(func(s): return s.has("m") and is_same(s.m, m) and (s.d.node.get_instance_id() == id if s.d.has("node") else id is String))

# ---------------------------------------------------------------- what is seen

func _burst(at: Vector3, size: float) -> void:
	w.effects.blast("flak", at, size, {"on_ground": false, "crater": false})

## A missile destroyed in the air: a hard flash, and pieces that go on falling along its way, burning and smoking.
func broken(m: Dictionary, at: Vector3) -> void:
	var f: float = w.missiles.share(m, m.t)
	var way: Vector3 = (w.missiles.position_at(m, minf(f + 0.02, 1.0)) - at)
	var big: bool = m.arc or str(m.get("path", "")) == "glide"
	_burst(at, 3.0 if big else 2.0)
	w.effects.shots.air.streak(at, Vector3.UP * 0.1, Color(1.0, 0.86, 0.62), {"ball": true, "life": 0.22, "width": 4.2 if big else 3.0, "glow": 3.0})
	for i in range(14 if big else 8):      # the cloud it leaves, drawn out along its way
		w.effects.shots.air.puff(at + way.normalized() * randf_range(-2, 5), way.normalized() * randf_range(0, 16) + Vector3(randf_range(-7, 7), randf_range(-4, 6), randf_range(-7, 7)), Color(0.42, 0.41, 0.4),
			{"life": randf_range(3.0, 5.0), "s0": 1.2, "s1": 6.0, "density": 0.5, "drag": 1.8, "heat": 0.9})
	_wreck(at, way, 9 if big else 6, 1.0)

func _wreck(at: Vector3, way: Vector3, n: int, k: float) -> void:
	var on := way.normalized() * 13.0
	var fall: float = sqrt(2.0 * maxf(at.y - w.height_at(at.x, at.z), 1.0) / 9.0)
	for i in range(n):
		var v := on * randf_range(0.2, 1.1) + Vector3(randf_range(-7, 7), randf_range(-1, 6), randf_range(-7, 7))
		var life := minf(fall * randf_range(0.7, 1.1), 3.6)
		var size := randf_range(0.5, 1.2) * k
		# (a burning piece: a bright core, and a longer flame behind it)
		w.effects.shots.air.streak(at, v, Color(1.0, 0.72, 0.38), {"ball": true, "life": life, "width": size * 0.8, "gravity": 9.0, "drag": 0.35, "glow": 1.8})
		w.effects.shots.air.streak(at, v, Color(1.0, 0.36, 0.1), {"life": life, "len": 2.4 * k, "width": size * 0.3, "gravity": 9.0, "drag": 0.35, "glow": 1.7})
		for j in range(12):
			var t := life * (j + 1) / 13.0
			var there := at + v * (1.0 - exp(-0.35 * t)) / 0.35 + Vector3.DOWN * 4.3 * t * t
			w.effects.shots.air.puff(there, Vector3(0.3, 0.2, 0.1), Color(0.34, 0.33, 0.32), {"life": 3.4, "s0": size * 0.9, "s1": size * 3.2, "density": 0.5, "delay": t})

# ---------------------------------------------------------------- artillery rockets

const ROCKETS := ["mlrs", "gmlrs", "tos"]
func _watch_rockets() -> void:
	var guards := []
	for p in w.effects._projectiles:
		if not p.has("by") or p.get("seen", false) or p.t < p.time * 0.25: continue
		if guards.is_empty():
			for d in preload("res://scripts/modern_warfare.gd").defenders(w):
				if d.kind == "laserAD" or Data.iron_dome(w, int(d.owner), str(d.kind)) or d.kind == "ironDome": guards.append(d)
			if guards.is_empty(): return
		p.seen = true
		for d in guards:
			if not w.hostile(int(d.owner), int(p.by)) or not _threatens(p.to, int(d.owner)) or rounds(w, d) <= 0: continue
			if _engage_rocket(d, p): break

## Iron Dome's computer leaves alone a rocket that will fall where there is nothing.
func _threatens(at: Vector3, owner: int) -> bool:
	for b in w.buildings:
		if not b.dead and int(b.owner) == owner and Vector2(b.root.position.x - at.x, b.root.position.z - at.z).length() < float(b.get("footprint", 6.0)) * 0.5 + 9.0: return true
	for u in w.units:
		if not u.dead and int(u.owner) == owner and Vector2(u.node.position.x - at.x, u.node.position.z - at.z).length() < 9.0: return true
	return false

func _engage_rocket(d: Dictionary, p: Dictionary) -> bool:
	var laser: bool = d.kind == "laserAD"
	var reach := Data.defence_reach(w, int(d.owner), d.kind, "rocket")
	var from: Vector3 = d.node.position + Vector3.UP * (5.0 if d.kind == "samSite" else 3.0)
	var speed := Data.interceptor_speed(w, int(d.owner), "ironDome")
	var s := 0.0 if laser else 0.35
	while p.t + s < p.time - 0.05:
		var at: Vector3 = Ordnance.place(p.f, p, Ordnance.progress(p.f, (p.t + s) / p.time))
		if Vector2(at.x - from.x, at.z - from.z).length() <= reach and (laser or 0.2 + from.distance_to(at) / speed <= s):
			if laser and float(d.ent.get("intercept_ready", 0.0)) > w.game_time: return false
			if not preload("res://scripts/war_costs.gd").pay(w, int(d.owner), Prices.LASER_SHOT if laser else Prices.rocket_round(), 0.0, "intercepts"): return false
			if laser:
				d.ent.intercept_ready = w.game_time + 0.5
				w.effects.beam(from, at)
				w.effects.shoot_down(p)
				_burst(at, 0.6)
				return true
			spend(w, d, 1)
			_fire(d, {}, from, at, s, randf() < 0.9, 1)
			var shot: Dictionary = shots[-1]
			shot.erase("m")
			shot.rocket = p
			return true
		s += 0.1
	return false

## What becomes of heavy things once nobody steers them: a turret thrown off its hull, an aeroplane that has come down, a ship going
## under, a wreck that a tank shoves out of its way, and how all of them answer the next shell. All of it is seen only: harm is firepower.gd's.
extends RefCounted

const GRAVITY := 16.0          # as the debris falls (debris.gd)
const SCRAPE := 7.5            # m/s²: a turret or an airframe sliding over soil
const SKID_KEPT := 0.62        # the share of its speed over the ground an aeroplane keeps as it strikes
const HULK := 4.7              # m between the middles of two hulls that touch

static var _dice := RandomNumberGenerator.new()   # its own: what is only seen must not change the dice of the battle

static func ground(w: Node, at: Vector3) -> float: return w.height_at(at.x, at.z)
static func sea(w: Node) -> float: return float(w.map.seaLevel)

## `basis` laid over on to ground whose normal is `up`, by `part` of the way.
static func laid(basis: Basis, up: Vector3, part := 1.0) -> Basis:
	var own := basis.y.normalized()
	if own.dot(up) < 0.0: own = -own   # (it lies on its roof)
	var axis := own.cross(up)
	if axis.length() < 0.0005: return basis
	return Basis(axis.normalized(), own.angle_to(up) * part) * basis

# ---------------------------------------------------------------- turrets

## One step of a turret in the air or sliding: it bounces off the slope it meets, slides, and lies still along the ground. In water it sinks.
static func toss(w: Node, unit: Dictionary, delta: float) -> void:
	var t: Dictionary = unit.toss
	var piece: Node3D = t.node
	if not is_instance_valid(piece):
		t.rest = true
		return
	t.vel.y -= GRAVITY * delta
	var p: Vector3 = piece.global_position + t.vel * delta
	var land := ground(w, p)
	if land < sea(w) and p.y < sea(w):
		if not t.get("wet", false):
			t.wet = true
			splash(w, p, 1.3)
		t.vel = Vector3(t.vel.x * (1.0 - 2.5 * delta), maxf(t.vel.y, -2.2), t.vel.z * (1.0 - 2.5 * delta))
		t.spin *= 1.0 - 2.0 * delta
	if t.spin.length() > 0.01:
		piece.global_transform.basis = Basis(t.spin.normalized(), t.spin.length() * delta) * piece.global_transform.basis
	var floor_y := land + 0.3
	if p.y < floor_y:
		p.y = floor_y
		var up: Vector3 = w.normal_at(p.x, p.z)
		var into: float = t.vel.dot(up)
		if into < 0.0:
			var along: Vector3 = t.vel - up * into
			if into < -3.0:
				t.vel = along * 0.62 - up * into * 0.3
				t.spin *= 0.5
				w.effects.impact(p)
				w.effects.debris.scatter(p, 3, 4.0, 0.25, Color(0.27, 0.22, 0.16))
			else:   # it slides on its side, and stops
				t.vel = along.move_toward(Vector3.ZERO, SCRAPE * delta)
				t.spin *= maxf(0.0, 1.0 - 9.0 * delta)
				piece.global_transform.basis = laid(piece.global_transform.basis, up, minf(1.0, 8.0 * delta))
				if t.vel.length() < 0.35:
					t.rest = true
					piece.global_transform.basis = laid(piece.global_transform.basis, up)
	piece.global_position = p

# ---------------------------------------------------------------- aircraft

## The moment it comes apart in the air: pieces keep the speed it had.
static func break_up(w: Node, unit: Dictionary) -> void:
	var fixed: bool = unit.key in w.FIXED_WING
	var v: Vector3 = Basis(Vector3.UP, unit.heading) * Vector3.BACK * float(unit.get("air_speed", unit.speed)) if fixed else Vector3(unit.get("air_vel", Vector3.ZERO))
	shed(w, unit.node.position, v, 7, 4.5)

static func shed(w: Node, at: Vector3, v: Vector3, count: int, burst: float) -> void:
	for i in range(count):
		var out := Vector3(_dice.randf_range(-1, 1), _dice.randf_range(-0.3, 1), _dice.randf_range(-1, 1)).normalized()
		w.effects.debris.launch(5 if i % 3 else 4, at + out * 0.8, v * _dice.randf_range(0.6, 1.0) + out * burst * _dice.randf_range(0.4, 1.0), _dice.randf_range(0.35, 1.1), Color(0.2, 0.2, 0.2), {"response": Vector2(0.73, 0.3)})

## A shot-down aircraft's smoke: a rope of it, laid along the way it fell.
static func smoke(w: Node, unit: Dictionary, was: Vector3, delta: float) -> void:
	unit.smoke_owed = minf(float(unit.get("smoke_owed", 0.0)) + maxf(was.distance_to(unit.node.position) * 1.6, delta * 14.0), 8.0)
	while unit.smoke_owed >= 1.0:
		unit.smoke_owed -= 1.0
		w.effects.shots.air.puff(was.lerp(unit.node.position, _dice.randf()), Vector3(_dice.randf_range(-0.7, 0.7), _dice.randf_range(0.0, 0.8), _dice.randf_range(-0.7, 0.7)), Color(0.09, 0.085, 0.08),
			{"life": 2.8, "s0": 1.3, "s1": 4.6, "drag": 1.5, "rise": 0.7, "density": 0.38, "heat": 0.5 if _dice.randf() < 0.2 else 0.0})

## It strikes the ground or the sea.
static func crash(w: Node, unit: Dictionary, floor_y: float) -> void:
	unit.crashed = true
	var node: Node3D = unit.node
	var v: Vector3 = unit.get("fall_vel", Vector3.ZERO)
	var on_land := floor_y > sea(w)
	w.effects.explosion(node.position, 2.6, on_land)
	if not on_land:
		splash(w, node.position, 2.4)
		shed(w, node.position + Vector3.UP, Vector3(v.x, 0, v.z) * 0.5 + Vector3.UP * 3.0, 5, 5.0)
		unit.skid = Vector3(v.x, 0, v.z) * 0.25
		return
	if unit.get("wreck") != null and unit.get("model") != null:
		for lod_name in ["LOD0", "LOD1"]:
			var lod: Node3D = unit.model.get_node_or_null(lod_name) as Node3D
			if lod != null: lod.visible = false
		unit.wreck.visible = true
	var on := Vector3(v.x, 0, v.z) * SKID_KEPT
	unit.skid = on.limit_length(26.0)
	unit.skid_turn = _dice.randf_range(-0.9, 0.9)
	unit.roll_over = 0.0 if unit.key in w.FIXED_WING else (1.0 if _dice.randf() < 0.5 else -1.0) * _dice.randf_range(0.35, 1.15)   # a helicopter falls on its side
	node.position.y = floor_y
	node.basis = laid(Basis(Vector3.UP, unit.heading), w.normal_at(node.position.x, node.position.z))
	shed(w, node.position + Vector3.UP * 1.5, on + Vector3.UP * 4.0, 8, 6.0)

## After the strike: the airframe ploughs on, slewing and throwing up earth, until the ground or a wall stops it, and burns there. In the sea it
## floats for a moment and goes down by the nose.
static func wreckage(w: Node, unit: Dictionary, delta: float) -> void:
	var node: Node3D = unit.node
	var v: Vector3 = unit.get("skid", Vector3.ZERO)
	if ground(w, node.position) <= sea(w):
		unit.afloat = float(unit.get("afloat", 0.0)) + delta
		unit.skid = v * maxf(0.0, 1.0 - 1.6 * delta)
		node.position += v * delta
		if unit.afloat > 1.6:
			node.position.y -= delta * minf((unit.afloat - 1.6) * 0.8, 2.2)
			node.rotate_object_local(Vector3.RIGHT, delta * 0.16)
		return
	if not unit.has("skid"): return
	var speed := v.length()
	var next := node.position + v * delta
	if speed < 0.6 or _wall(w, next) != null or ground(w, next) - ground(w, node.position) > speed * delta * 1.1 + 0.05:
		if speed > 5.0:
			w.effects.impact(node.position + v.normalized())
			shed(w, node.position + Vector3.UP, v * -0.15 + Vector3.UP * 3.0, 4, 4.0)
		unit.erase("skid")
		w.effects.burn(node.position, 16.0)
		return
	unit.skid = v.move_toward(Vector3.ZERO, SCRAPE * delta)
	unit.skid_turn = float(unit.get("skid_turn", 0.0)) * (1.0 - 0.5 * delta)
	unit.heading = wrapf(float(unit.heading) + float(unit.skid_turn) * minf(speed * 0.12, 1.0) * delta, -PI, PI)
	node.position = Vector3(next.x, ground(w, next), next.z)
	unit.over = move_toward(float(unit.get("over", 0.0)), float(unit.get("roll_over", 0.0)), 1.6 * delta)
	node.basis = laid(Basis(Vector3.UP, unit.heading), w.normal_at(next.x, next.z)) * Basis(Vector3.BACK, float(unit.over))
	unit.plough = float(unit.get("plough", 0.0)) + speed * delta
	if unit.plough > 1.4:
		unit.plough = 0.0
		w.effects.debris.scatter(node.position, 2, minf(speed * 0.5, 7.0), 0.3, Color(0.27, 0.22, 0.16))
		for i in range(2):
			w.effects.shots.air.puff(node.position + Vector3.UP * 0.4, v * 0.25 + Vector3(_dice.randf_range(-2, 2), _dice.randf_range(1, 2.5), _dice.randf_range(-2, 2)), Color(0.42, 0.35, 0.26), {"life": 1.8, "s0": 0.9, "s1": 3.2, "drag": 2.2, "density": 0.4})

static func _wall(w: Node, at: Vector3):
	for b in w.buildings:
		if not b.dead and Vector2(b.root.position.x - at.x, b.root.position.z - at.z).length() < float(b.footprint) * 0.5 + 1.5: return b
	return null

static func splash(w: Node, at: Vector3, k: float) -> void:
	var top := Vector3(at.x, sea(w) + 0.2, at.z)
	for i in range(int(9 * k)):
		var a := _dice.randf() * TAU
		w.effects.shots.air.puff(top, Vector3(cos(a) * 1.6, _dice.randf_range(3.0, 7.5), sin(a) * 1.6) * sqrt(k), Color(0.82, 0.88, 0.9), {"life": 1.3, "s0": 0.4 * k, "s1": 1.9 * k, "drag": 1.9, "rise": -1.6, "density": 0.4})

# ---------------------------------------------------------------- ships

## A ship goes down one of four ways, by her own luck and by where she was hit: by the stern, by the bow, rolled over, or level. The water
## comes in slowly at first; she rocks on the swell as long as she floats, and carries on the last of her way.
static func sink(w: Node, unit: Dictionary, delta: float) -> void:
	var node: Node3D = unit.node
	if not unit.has("sinking"):
		var way := int(fposmod(float(unit.phase) * 7.0, 4.0))
		var side := 1.0 if fposmod(float(unit.phase), 2.0) < 1.0 else -1.0
		var from = unit.get("hit_from")
		if from != null:   # she lists, and settles, toward the hole
			var rel: Vector3 = Basis(Vector3.UP, unit.heading).inverse() * (from - node.position)
			if absf(rel.x) > 0.5: side = signf(rel.x)
			if way < 2 and absf(rel.z) > absf(rel.x): way = 1 if rel.z > 0.0 else 0
		unit.sinking = {"pitch": [-0.62, 0.55, -0.12, 0.06][way], "roll": -side * [0.35, 0.3, 1.9, 0.5][way], "y": node.position.y - sea(w), "heel": float(unit.get("heel", 0.0))}
	var s: Dictionary = unit.sinking
	var t: float = unit.dead_time
	var hull: float = maxf(float(unit.get("length", 12.0)), 4.0)
	unit.sailing_speed = move_toward(float(unit.get("sailing_speed", 0.0)), 0.0, delta * float(unit.speed) * 0.14)
	var at: Vector3 = node.position + Vector3(sin(unit.heading), 0, cos(unit.heading)) * float(unit.sailing_speed) * delta
	if not w.is_water(at): at = node.position
	var afloat := clampf(1.0 - t / 7.0, 0.0, 1.0)
	var swell: Vector3 = w.SeaSwell.ride(w, at, unit.heading, hull) * afloat
	var down := t * t * 0.045 + t * 0.25 + hull * 0.18 * smoothstep(6.0, 12.0, t)
	var rock := sin(t * 1.5) * 0.05 * afloat
	node.position = Vector3(at.x, sea(w) + lerpf(float(s.y), 0.0, minf(t, 1.0)) + swell.x - down, at.z)
	node.basis = Basis(Vector3.UP, unit.heading) * Basis(Vector3.RIGHT, swell.y + float(s.pitch) * smoothstep(1.0, 10.5, t)) * Basis(Vector3.BACK, swell.z + float(s.heel) * afloat + rock + float(s.roll) * smoothstep(0.5, 9.5, t))
	# Air forced out of her boils up around her.
	unit.boil = float(unit.get("boil", 0.0)) + delta * (3.0 + t)
	while unit.boil >= 1.0:
		unit.boil -= 1.0
		var spot: Vector3 = at + Basis(Vector3.UP, unit.heading) * Vector3(_dice.randf_range(-0.14, 0.14), 0, _dice.randf_range(-0.45, 0.45)) * hull
		w.effects.shots.air.puff(Vector3(spot.x, sea(w) + 0.15, spot.z), Vector3(_dice.randf_range(-0.5, 0.5), _dice.randf_range(0.4, 1.4), _dice.randf_range(-0.5, 0.5)), Color(0.86, 0.92, 0.94), {"life": 1.5, "s0": 0.5, "s1": 2.0, "drag": 2.0, "rise": -0.3, "density": 0.35})

## The heel of a living ship is a slow pendulum: her guns, a near miss and her own turns set her rocking. Returns the heel.
static func rock(unit: Dictionary, want: float, hull: float, delta: float) -> float:
	delta = minf(delta, 0.05)
	var beat := TAU / clampf(1.6 + hull * 0.09, 2.0, 7.0)
	var v: float = unit.get("heel_v", 0.0)
	var heel: float = unit.get("heel", 0.0)
	v += ((want - heel) * beat * beat - v * beat * 0.7) * delta
	heel = clampf(heel + v * delta, -0.3, 0.3)
	unit.heel_v = v
	unit.heel = heel
	return heel

## A push on a ship's side (`push`: in her own axes, in tank-gun recoils).
static func heave_to(unit: Dictionary, push: Vector3) -> void:
	unit.heel_v = clampf(float(unit.get("heel_v", 0.0)) - push.x * 0.1 * clampf(14.0 / maxf(float(unit.get("length", 12.0)), 4.0), 0.12, 1.6), -0.5, 0.5)

# ---------------------------------------------------------------- hulks

## A hull under way meets a wreck: it does not drive through it, it shoves it aside, slewing it round, and loses speed by how heavy it is.
static func shoulder(w: Node, unit: Dictionary, delta: float) -> void:
	var speed: float = unit.get("cur_speed", 0.0)
	if speed < 0.5 or w.hulks.is_empty(): return
	var at: Vector3 = unit.node.position
	var way := Vector3(sin(unit.heading), 0, cos(unit.heading)) * float(unit.get("gear", 1.0))
	for hulk in w.hulks:
		if not is_instance_valid(hulk.node) or hulk.get("coasting", false) or hulk.get("wreck_retiring", false): continue
		var rel: Vector3 = hulk.node.position - at
		rel.y = 0.0
		var d := rel.length()
		if d >= HULK or rel.dot(way) < 0.0: continue
		var side := Vector3(way.z, 0, -way.x)
		var off := rel.dot(side)
		var out := (side * (1.0 if off >= 0.0 else -1.0) * 1.3 + way * 0.7).normalized()
		var to: Vector3 = hulk.node.position + out * minf(HULK - d, speed * 1.1 * delta)
		var ratio: float = mass(w, unit) / (mass(w, unit) + mass(w, hulk))
		unit.cur_speed = maxf(speed * (1.0 - (1.0 - ratio) * 1.6 * delta), minf(speed, 1.4))
		unit.sus_pitch_v = float(unit.get("sus_pitch_v", 0.0)) + 0.5 * delta * float(unit.get("gear", 1.0))
		if not w.open_ground(to) or ground(w, to) < sea(w) + 0.25: continue
		hulk.heading = wrapf(float(hulk.heading) + (1.0 if off >= 0.0 else -1.0) * speed * 0.09 * delta, -PI, PI)
		w.place_on_ground(hulk, to)

static func mass(w: Node, unit: Dictionary) -> float:
	return 55.0 if unit.key in w.Motion.HEAVY_KEYS else (12.0 if w.Motion.profile(unit).wheeled else 28.0)

## A burst at `at` reaches what already lies about: wrecks rock on their springs, turrets and debris are thrown again.
static func blast(w: Node, at: Vector3, reach: float, g: float) -> void:
	w.effects.debris.kick(at, reach * 0.55, 6.5 * minf(g, 2.5))
	for hulk in w.hulks if w.get("hulks") != null else []:
		if not is_instance_valid(hulk.node): continue
		var d: float = hulk.node.position.distance_to(at)
		if d < reach:
			w.Motion.shove(hulk, at, 0.5 * minf(g, 2.0) * (1.0 - d / reach))
			hulk.rocked = true
		if not hulk.has("toss") or not is_instance_valid(hulk.toss.node) or not hulk.toss.rest: continue
		var away: Vector3 = hulk.toss.node.global_position - at
		if away.length() > reach * 0.5: continue
		var k: float = minf(g, 2.0) * (1.0 - away.length() / (reach * 0.5))
		if k < 0.25: continue
		away.y = 0.0
		hulk.toss.vel = away.normalized() * 4.0 * k + Vector3.UP * 5.5 * k
		hulk.toss.spin = Vector3(_dice.randf_range(-3, 3), _dice.randf_range(-2, 2), _dice.randf_range(-3, 3)) * k
		hulk.toss.rest = false

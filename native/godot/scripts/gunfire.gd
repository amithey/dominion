extends RefCounted
## How a shot looks (native/GUNFIRE.md): the flash, smoke and dust at the muzzle, the burst of tracers on its way, what a
## bullet does to earth, water, armour or a wall, the backblast of a launcher, a missile's trail, an aircraft's flares.
## Built from the two fields of shot_fields.gd and, for the big guns, the filmed flash (effects.jet).

const Ordnance := preload("res://scripts/ordnance.gd")
const EARTH := Color(0.5, 0.42, 0.31)
const SMOKE := Color(0.82, 0.81, 0.79)
const SPRAY := Color(0.95, 0.97, 1.0)
const SPARK := Color(1.0, 0.72, 0.3)

var fx: Node        # effects.gd
var air: Node3D     # shot_fields.gd

func _init(effects: Node, fields: Node3D) -> void:
	fx = effects
	air = fields

static func scatter(by: float) -> Vector3:
	return Vector3(randf_range(-by, by), randf_range(-by, by), randf_range(-by, by))

func _ground(at: Vector3) -> float:
	return fx.world_ref.height_at(at.x, at.z) if fx.world_ref != null else 0.0

func _sea() -> float:
	return float(fx.world_ref.map.seaLevel) if fx.world_ref != null else -1000.0

## The dust a blast lifts off the ground under `at`, rolling out all round (nothing over water or high above).
func kick_dust(at: Vector3, n: int, reach: float, delay := 0.0) -> void:
	var floor_y := _ground(at)
	if at.y - floor_y > 4.5:
		return
	var wet := floor_y < _sea()
	if wet:
		floor_y = _sea()
	for i in range(n):
		var a := TAU * (float(i) + randf()) / n
		var out := Vector3(cos(a), 0.0, sin(a))
		air.puff(Vector3(at.x, floor_y + 0.25, at.z) + out * reach * 0.15, out * reach * randf_range(1.5, 3.2) + Vector3.UP * 0.4, SPRAY if wet else EARTH,
			{"life": randf_range(1.0, 2.0), "s0": 0.5, "s1": reach * randf_range(0.5, 0.9), "drag": 3.4, "density": 0.4, "rise": 0.25, "delay": delay})

## One round leaves gun `g` (a row of Ordnance.GUNS) at `at` along `dir`: the first of a burst has the full flash.
func muzzle(g: Dictionary, at: Vector3, dir: Vector3, delay := 0.0, first := true) -> void:
	var size: float = g.flash
	dir = dir.normalized()
	air.streak(at + dir * size * 0.2, dir * 0.01, Color(1.0, 0.72, 0.36), {"ball": true, "life": 0.06 if size < 4.0 else 0.11, "width": size * (0.42 if size < 4.0 else 0.26), "glow": 2.2, "delay": delay})
	air.streak(at, dir * size * 14.0, Color(1.0, 0.62, 0.24), {"life": 0.05, "flight": 0.05, "len": size * 0.8, "width": size * 0.08, "glow": 2.4, "delay": delay})
	if size >= 4.0:
		_big_muzzle(g, at, dir, size)
	else:
		if first and size >= 0.7:
			fx.jet(at, dir, size * 1.25, 0.09)
		if randf() < 0.5 or size > 2.0:
			air.puff(at + dir * size * 0.5, dir * 3.0 + scatter(0.4), SMOKE, {"life": 0.7 + size * 0.2, "s0": 0.12 * size, "s1": 0.65 * size, "density": 0.22, "drag": 5.0, "delay": delay})

func _big_muzzle(g: Dictionary, at: Vector3, dir: Vector3, size: float) -> void:
	var k := size / 6.4
	fx.jet(at, dir, size, 0.24)
	var side := dir.cross(Vector3.UP).normalized() if absf(dir.y) < 0.98 else Vector3.RIGHT
	if g.get("brake", false):
		# The brake at the end of the barrel throws part of the gas out sideways and back.
		for s in [-1.0, 1.0]:
			fx.jet(at - dir * 0.3, (side * s - dir * 0.25).normalized(), size * 0.42, 0.18)
			for i in range(3):
				air.puff(at - dir * 0.3, (side * s - dir * 0.3) * randf_range(6.0, 14.0) * k + scatter(0.8), SMOKE,
					{"life": 1.1, "s0": 0.4 * k, "s1": 1.9 * k, "density": 0.34, "drag": 5.0, "heat": 0.5})
	# The smoke of the charge: driven out ahead, stopped by the air, left hanging.
	for i in range(11):
		var go := randf()
		air.puff(at + dir * 0.4, (dir * lerpf(3.0, 30.0, go) + scatter(1.6)) * k, SMOKE.darkened(0.1 * randf()),
			{"life": lerpf(2.4, 1.3, go), "s0": 0.5 * k, "s1": lerpf(3.2, 1.8, go) * k, "density": 0.42, "drag": 5.2, "heat": 0.9, "rise": 0.45})
	for i in range(4):   # what still seeps from the barrel
		air.puff(at, dir * 0.6 + scatter(0.2), SMOKE, {"life": 1.6, "s0": 0.15, "s1": 0.9, "density": 0.22, "rise": 0.8, "drag": 2.0, "delay": 0.25 + i * 0.16})
	for i in range(6):
		air.streak(at, (dir * randf_range(14.0, 30.0) + scatter(4.0)) * k, SPARK, {"life": randf_range(0.15, 0.4), "len": 0.7, "width": 0.04, "gravity": 9.8, "drag": 2.0, "glow": 2.0})
	kick_dust(at + dir * 1.2, 12, 3.4 * k)

## A burst of gun `g` from `from`: one round for each of `marks`, `gap` seconds apart. Returns when each one lands (seconds
## from now). `surface` is what the rounds strike ("" when the shells' own bursts are to show it).
func volley(g: Dictionary, from: Vector3, marks: Array, colour: Color, surface: String) -> Array:
	var lands := []
	for i in range(marks.size()):
		var mark: Vector3 = marks[i]
		var delay: float = float(g.gap) * i
		var way := mark - from
		var seconds := maxf(way.length() / float(g.speed), 0.02)
		muzzle(g, from, way, delay, i == 0)
		if i % int(g.every) == 0:
			air.round_to(from, mark, seconds, colour, {"len": g.len, "width": g.width, "glow": 3.0, "delay": delay, "gravity": lift_for(from, mark, seconds)})
		if g.get("wake", false):
			air.round_to(from, mark, seconds, Color(0.8, 0.85, 0.9, 0.22), {"len": way.length() * 0.7, "width": float(g.width) * 0.7, "glow": 0.7, "delay": delay, "gravity": lift_for(from, mark, seconds)})
		if surface != "":
			strike(mark, way, surface, delay + seconds, clampf(float(g.width) / 0.045, 0.8, 1.6), colour)
		lands.append(delay + seconds)
	return lands

## The gravity a flat shot is drawn under: its own fall, and more when ground stands in the way, so that it is seen to go
## over the rise and not through it.
func lift_for(from: Vector3, to: Vector3, seconds: float) -> float:
	return maxf(9.8, 8.0 * clearance(from, to) / (seconds * seconds))

## How high the middle of a path must stand above the straight line to pass over the ground between.
func clearance(from: Vector3, to: Vector3) -> float:
	if fx.world_ref == null or from.distance_squared_to(to) < 144.0:
		return 0.0
	var most := 0.0
	for k in [0.2, 0.35, 0.5, 0.65, 0.8]:
		var p: Vector3 = from.lerp(to, k)
		most = maxf(most, (_ground(p) + 0.6 - p.y) / (4.0 * k * (1.0 - k)))
	return minf(most, 30.0)

## A bullet arrives: what it does to what it meets. "earth", "water", "armour", "wall", "flesh".
func strike(at: Vector3, way: Vector3, surface: String, delay := 0.0, k := 1.0, colour := SPARK) -> void:
	var dir := way.normalized()
	if surface == "earth" and _ground(at) < _sea():
		surface = "water"
	match surface:
		"armour":
			air.streak(at, dir * 0.01, Color(1.0, 0.85, 0.6), {"ball": true, "life": 0.07, "width": 0.45 * k, "glow": 3.0, "delay": delay})
			for i in range(4):
				air.streak(at, (-dir * 5.0 + Vector3.UP * 3.0 + scatter(6.0)) * k, SPARK, {"life": randf_range(0.15, 0.35), "len": 0.5, "width": 0.03, "gravity": 14.0, "drag": 1.5, "glow": 2.4, "delay": delay})
			if randf() < 0.22:
				ricochet(at, dir, colour, delay)
		"wall":
			for i in range(2):
				air.puff(at - dir * 0.15, (-dir * randf_range(1.5, 4.0) + scatter(1.0)) * k, Color(0.72, 0.68, 0.62), {"life": 1.1, "s0": 0.2, "s1": 1.1 * k, "density": 0.45, "drag": 4.0, "delay": delay})
			air.streak(at, -dir * 6.0 + Vector3.UP * 3.0 + scatter(3.0), SPARK, {"life": 0.2, "len": 0.4, "width": 0.03, "gravity": 14.0, "glow": 1.6, "delay": delay})
		"flesh":
			air.puff(at, dir * 1.2 + scatter(0.4), EARTH, {"life": 0.5, "s0": 0.15, "s1": 0.6 * k, "density": 0.3, "delay": delay})
		"water":
			for i in range(2):
				air.puff(Vector3(at.x, _sea() + 0.1, at.z), Vector3.UP * randf_range(3.0, 5.5) * k + scatter(0.3), SPRAY, {"life": 0.7, "s0": 0.15, "s1": 0.8 * k, "density": 0.6, "drag": 3.0, "rise": -1.2, "delay": delay})
		_:
			air.puff(at + Vector3.UP * 0.1, Vector3.UP * randf_range(2.5, 4.5) * k + dir * 1.5 + scatter(0.6), EARTH, {"life": 0.9, "s0": 0.18, "s1": 1.1 * k, "density": 0.55, "drag": 4.0, "delay": delay})
			air.puff(at + Vector3.UP * 0.1, -dir * 1.0 + scatter(0.6), EARTH, {"life": 0.7, "s0": 0.15, "s1": 0.8 * k, "density": 0.4, "drag": 4.0, "delay": delay})

## A round that glances off: it goes on, slower, up and aside.
func ricochet(at: Vector3, dir: Vector3, colour: Color, delay := 0.0) -> void:
	var off := (dir + Vector3.UP * randf_range(0.4, 1.1) + scatter(0.5)).normalized()
	air.streak(at, off * randf_range(45.0, 80.0), colour, {"life": 0.55, "len": 3.0, "width": 0.05, "gravity": 9.8, "drag": 1.4, "glow": 2.4, "delay": delay})

## A shell on armour: the core goes in with a white flash and a cone of burning metal is thrown back. `k`: its size.
func spall(at: Vector3, dir: Vector3, k: float) -> void:
	for i in range(int(12 * k)):
		air.streak(at, (-dir * randf_range(6.0, 22.0) + Vector3.UP * randf_range(1.0, 9.0) + scatter(7.0)) * k, SPARK, {"life": randf_range(0.25, 0.7), "len": 0.9, "width": 0.045, "gravity": 14.0, "drag": 1.2, "glow": 2.6})

## A rocket or missile leaves its tube along `dir`: gas and dust thrown out behind it. `k`: its size.
func backblast(at: Vector3, dir: Vector3, k: float) -> void:
	dir = dir.normalized()
	for i in range(int(7 + 4 * k)):
		var go := randf()
		air.puff(at - dir * 0.3, -dir * lerpf(2.0, 17.0, go) * sqrt(k) + scatter(1.8) * sqrt(k), SMOKE.darkened(0.12 * randf()),
			{"life": lerpf(2.2, 1.2, go) * (0.8 + 0.2 * k), "s0": 0.35 * k, "s1": lerpf(2.4, 1.5, go) * k, "density": 0.45, "drag": 4.4, "heat": 1.0, "rise": 0.4})
	air.streak(at, dir * 0.01, Color(1.0, 0.7, 0.34), {"ball": true, "life": 0.12, "width": 1.1 * k, "glow": 2.4})
	kick_dust(at - dir * 1.5 * k, int(5 + 4 * k), 1.9 * k)

## The trail of a motor between two places of its flight: a puff every so many metres, wherever the steps of the game
## fall. `t` is the row's `trail`; `state.owed` remembers the way left over from the last step.
func trail(t: Array, from: Vector3, to: Vector3, delta: float, state: Dictionary) -> void:
	var way := to - from
	var length := way.length()
	if length < 0.001 or t.is_empty():
		return
	var dir := way / length
	var gap: float = t[0]
	var at: float = gap - float(state.get("owed", 0.0))
	while at <= length:
		var k := at / length
		air.puff(from + dir * at, -dir * gap * 3.8 + scatter(0.3), Color(t[5], t[5], t[5]),
			{"life": t[3], "s0": float(t[1]) * 1.7, "s1": t[2], "density": -float(t[4]), "drag": 3.0, "heat": 1.1, "rise": 0.12, "delay": -delta * (1.0 - k)})
		at += gap
	state.owed = length - (at - gap)

## The foam behind a torpedo or a boat.
func foam(at: Vector3, dir: Vector3, k: float) -> void:
	var side := Vector3(-dir.z, 0, dir.x)
	for s in [-1.0, 1.0]:
		air.puff(Vector3(at.x, _sea() + 0.12, at.z), side * s * 1.1 * k + scatter(0.2), SPRAY, {"life": 2.6, "s0": 0.4 * k, "s1": 1.7 * k, "density": 0.5, "drag": 1.5, "rise": 0.0})

## Decoy flares: burning magnesium thrown out to both sides, falling, each with its thread of smoke.
func flares(at: Vector3, vel: Vector3) -> void:
	var fore := vel.normalized() if vel.length() > 0.5 else Vector3.FORWARD
	var side := Vector3(-fore.z, 0, fore.x).normalized()
	for i in range(8):
		var s := -1.0 if i % 2 == 0 else 1.0
		var v: Vector3 = vel * 0.5 + side * s * randf_range(7.0, 13.0) + Vector3.DOWN * randf_range(0.0, 3.0) + scatter(1.0)
		var delay := (i / 2) * 0.12
		air.streak(at + vel * delay, v, Color(1.0, 0.86, 0.62), {"ball": true, "life": 1.9, "width": 0.75, "gravity": 7.0, "drag": 0.9, "glow": 3.4, "delay": delay})
		for j in range(5):
			var t := 0.16 * (j + 1)
			air.puff(at + vel * delay + v * (1.0 - exp(-0.9 * t)) / 0.9 + Vector3.DOWN * 3.5 * t * t, scatter(0.3), SMOKE, {"life": 1.8, "s0": 0.15, "s1": 1.0, "density": 0.34, "delay": delay + t})

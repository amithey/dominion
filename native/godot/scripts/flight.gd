## How aircraft fly (world.move_craft, world.place_on_ground, world.update_dead).
##
## Turning. An aeroplane turns by banking: it rolls into the turn (roll rate), holds a turn rate its class can sustain, and
## rolls out as its nose comes on to the course. The old rule closed a share of the heading error every frame, so a jet
## snapped round at 200 degrees a second when its target was behind it and crawled through the last few degrees. The bank
## shown is the one that turn rate needs, so a hard turn is seen as a hard turn.
##
## Speed. An aeroplane has a speed of its own, not a setting: its engines push it toward the speed it wants with the thrust its
## class has, a hard turn and a climb take speed away, a dive gives it back. It cruises on a leg, loiters slowly over a point
## (that is what its fuel lasts longest at), and in a fight with another aircraft or with a missile behind it lights the
## afterburner, if its type has one, and drinks fuel four times as fast. How fast it can turn goes with its speed: best at its
## corner speed, less when slow (the wing stalls) and less when fast (the pilot can take only so much).
##
## Turn rates, speeds and what each type has are its real ones (airframes.gd), brought to the game's measures.
##
## Helicopters carry momentum: a velocity that is pulled toward the one wanted with a limited acceleration, so they ease
## away, swing wide when the order changes and flare to a hover instead of stopping dead. The fuselage shows it: nose down
## to gather speed, nose up to stop, rolled toward a sideways push.
##
## In a fight a helicopter does not hang in one place: with its nose on the target it slides round it, now one way, now the
## other, holding its distance, and breaks away the other way when it is hit. An aeroplane comes down on its target in a
## shallow dive and pulls up as it passes over.
##
## Height. Aircraft hold their height over the ground with a limited rate of climb and descent, looking a little ahead, so
## they rise before a hill and sink after it (nose up, nose down) instead of copying every bump of the ground below.
##
## Falling. A shot-down aircraft keeps the speed it had: it arcs on under gravity with the nose dropping, rolling; a
## helicopter spins round its mast as it comes down.
extends RefCounted

const Frames := preload("res://scripts/airframes.gd")

## class -> [turn rate (rad/s), bank in that turn (rad), roll rate (rad/s)]
const CLASSES := {
	"fighter": [1.0, 1.1, 2.8],
	"heavy": [0.5, 0.6, 1.0],
	"drone": [0.75, 0.7, 1.8],
	"rotary": [1.7, 0.38, 2.0],
}
const HEAVY := ["bomber", "raider", "aewc", "tanker", "maritimePatrol", "heavyBomberDrone", "akinci"]
const DRONES := ["drone", "loiterer", "shahed", "harop", "interceptorDrone", "carrierDrone"]
const ROTARY_ACCEL := 6.5      # m/s²
const ROTARY_BRAKE := 4.5      # the deceleration a helicopter plans its stop with (below what it can do, so it holds the plan)
const CORNER := 0.85           # the share of its cruising speed an aeroplane turns best at
const LOITER := 0.72           # and the share it holds over a point
const STALL := 0.5
const EVADE_SECONDS := 2.6
const CLIMB := {true: 9.0, false: 5.5}    # m/s, fixed wing and rotary
const SINK := {true: 7.0, false: 4.5}
const FALL_GRAVITY := 12.0
const STRAFE_PACE := 0.42      # the share of its speed a helicopter slides round its target with
const DIVE := 6.0              # metres an aeroplane comes down in its attack
const TREETOPS := 20.0         # and the height it never dives below

static func class_of(unit: Dictionary, fixed: bool) -> Array:
	var c = unit.get("_flight")
	if c == null:
		var key: String = unit.key
		c = CLASSES["rotary"] if not fixed else (CLASSES["heavy"] if key in HEAVY else (CLASSES["drone"] if key in DRONES else CLASSES["fighter"]))
		var frame = unit.get("airframe")
		if frame != null:
			# Its own turn rate; the bank is what that turn needs, the roll goes with it (a nimble aircraft rolls fast too).
			var rate: float = Frames.turn_rate(frame)
			c = [rate, clampf(0.5 + 0.62 * rate, 0.55, 1.2), clampf(0.7 + 2.3 * rate, 0.9, 3.4)] if fixed else [rate, 0.38, 2.0]
		unit["_flight"] = c
	return c

## Acceleration its engines give at low speed, m/s²: thrust for weight by class, half as much again with the afterburner.
static func thrust(unit: Dictionary, burner := false) -> float:
	var frame = unit.get("airframe")
	if frame == null:
		return 5.0
	var push := 2.2
	if "ab" in frame.traits:
		push = 5.0
	elif unit.key in HEAVY or float(frame.payload_t) > 11.0:
		push = 1.8
	elif float(frame.top_kmh) > 650.0:
		push = 3.6
	return push * (1.7 if burner and "ab" in frame.traits else 1.0)

## How much of its best turn rate an aeroplane has at the speed it is flying.
static func turn_share(unit: Dictionary) -> float:
	if not unit.has("air_speed") or not unit.has("load"):
		return 1.0
	var v := float(unit.air_speed) / maxf(float(unit.speed) * CORNER, 1.0)
	return clampf(v if v < 1.0 else 1.0 / v, 0.45, 1.0)

## One frame of an aeroplane's speed: the speed it wants, what its engines can do about it, what turning and climbing cost.
## Returns metres a second.
static func throttle(w: Node, unit: Dictionary, goal_gap: float, holding: bool, delta: float) -> float:
	var cruise := float(unit.speed)
	if not unit.has("load"):
		return cruise
	var frame: Dictionary = unit.airframe
	var v := float(unit.get("air_speed", cruise))
	var want := cruise
	var burn := false
	var top := cruise * minf(Frames.top(frame) / maxf(Frames.cruise(frame), 1.0), 1.5)
	var foe = unit.get("enemy")
	var evading := float(unit.get("evading", 0.0)) > 0.0
	if evading or (foe != null and not foe.dead and foe.get("fly", false) and w.airborne(foe) and unit.air_state == "ready"):
		want = top
		burn = "ab" in frame.traits and v < top * 0.97
	elif holding:
		want = cruise * LOITER
	elif unit.get("air_state") in ["returning", "refuel"] and goal_gap < 90.0:
		want = cruise * lerpf(0.78, 1.0, goal_gap / 90.0)
		if unit.air_state == "refuel" and unit.get("tanker") != null:
			want = clampf(float(unit.tanker.get("air_speed", cruise)) + goal_gap * 0.25, cruise * 0.6, cruise * 1.1)
	var hard := absf(float(unit.get("yaw_rate", 0.0))) / maxf(float(class_of(unit, true)[0]), 0.01)
	# Drag grows with the square of the turn; a climb costs weight against the engines, a dive pays it back.
	var lost := 5.5 * hard * hard + clampf(float(unit.get("alt_v", 0.0)), -6.0, 9.0) * 0.3
	var push := thrust(unit, burn)
	var dv := clampf((want - v) * 1.6, -4.5, push) - lost * (0.35 if want > v else 0.6)
	if unit.get("slot_goal") != null and not evading and unit.air_state == "ready":
		dv = clampf((cruise - v) * 3.0, -12.0, 12.0)   # station-keeping: small and quick on the throttle (future_weapons.follow sets the speed)
	unit.burner = move_toward(float(unit.get("burner", 0.0)), 1.0 if burn else 0.0, delta * 3.0)
	v = clampf(v + dv * delta, cruise * STALL, top)
	unit.air_speed = v
	return v

## The missile is coming: `unit` (an aircraft in the air) breaks across its path and throws flares while it has them.
static func threaten(unit: Dictionary, from: Vector3, seconds := EVADE_SECONDS) -> void:
	if not unit.get("fly", false) or not unit.has("load") or unit.get("air_state") not in ["ready", "returning"]:
		return
	unit.evading = maxf(float(unit.get("evading", 0.0)), 0.3)   # (the first missile finds it before the turn has built up)
	unit.evade_left = seconds
	var way: Vector3 = unit.node.position - from
	var across := atan2(way.x, way.z) + PI * 0.5
	if absf(angle_difference(float(unit.heading), across)) > PI * 0.5:
		across += PI
	unit.evade_heading = wrapf(across, -PI, PI)

## Counts a break turn down; returns the heading to hold in it, or `want` when there is none.
static func evade(unit: Dictionary, want: float, delta: float) -> float:
	if float(unit.get("evade_left", 0.0)) <= 0.0:
		return want
	unit.evade_left = float(unit.evade_left) - delta
	unit.evading = minf(move_toward(float(unit.get("evading", 0.0)), 1.0, delta * 0.8), clampf(float(unit.evade_left) / 0.6, 0.0, 1.0))
	return float(unit.evade_heading)

## The point an aeroplane holding over `centre` steers for: a little ahead of it on its own circle, so that it flies round at the
## speed it has, whichever way it came in.
static func holding_point(unit: Dictionary, centre: Vector3, phase := 0.0) -> Vector3:
	var v := float(unit.get("air_speed", unit.speed))
	var radius := maxf(28.0, 1.35 * v / float(class_of(unit, true)[0]))
	var out: Vector3 = unit.node.position - centre
	out.y = 0.0
	var ahead := Basis(Vector3.UP, unit.heading) * Vector3.BACK
	if out.length() < 1.0:
		out = Vector3(ahead.z, 0, -ahead.x)
	var side: float = unit.get("hold_way", 0.0)
	if side == 0.0 or out.length() > radius * 2.5:
		side = 1.0 if out.cross(ahead).y >= 0.0 else -1.0
		unit.hold_way = side
	return centre + out.normalized().rotated(Vector3.UP, side * (0.75 + phase)) * radius

## Turns `unit` toward heading `want` and returns its new heading.
static func turn(unit: Dictionary, want: float, fixed: bool, delta: float) -> float:
	var c := class_of(unit, fixed)
	var most := float(c[0]) * (turn_share(unit) if fixed else 1.0)
	var err := angle_difference(unit.heading, want)
	# The turn rate wanted: all it has when well off the course, easing as the nose comes round.
	var rate := clampf(err * 2.6, -most, most)
	# It has to roll into the turn first: the rate follows the stick in about a third of a second.
	var cur: float = move_toward(float(unit.get("yaw_rate", 0.0)), rate, float(c[0]) * 3.0 * delta)
	var step := cur * delta
	if step * err > 0.0 and absf(step) > absf(err):
		step = err
		cur = 0.0
	unit.yaw_rate = cur
	return wrapf(unit.heading + step, -PI, PI)

## The heading an aeroplane should steer to reach a goal `to` metres away (flat). A goal inside its turning circle cannot be
## reached by turning toward it (it would orbit the goal for ever): it flies on to open the distance, then comes round.
static func steer(unit: Dictionary, to: Vector3, want: float) -> float:
	var radius: float = float(unit.get("air_speed", unit.speed)) / (float(class_of(unit, true)[0]) * turn_share(unit))
	var local: Vector3 = Basis(Vector3.UP, unit.heading).inverse() * to
	if local.z > 0.0 and absf(local.x) < 3.0:
		return want   # dead ahead: nothing to work out
	var centre := Vector3(signf(local.x) * radius if local.x != 0.0 else radius, 0.0, 0.0)
	if (Vector3(local.x, 0.0, local.z) - centre).length() < radius * 0.97:
		return unit.heading
	return want

## The bank that goes with the turn being flown (and, for a helicopter, the tilt of a body that is being pushed along).
static func attitude(unit: Dictionary, fixed: bool, delta: float) -> void:
	var c := class_of(unit, fixed)
	var bank_want: float = -float(unit.get("yaw_rate", 0.0)) / float(c[0]) * float(c[1])
	if not fixed:
		var inv := Basis(Vector3.UP, unit.heading).inverse()
		var acc: Vector3 = inv * Vector3(unit.get("air_acc", Vector3.ZERO))
		var vel: Vector3 = inv * Vector3(unit.get("air_vel", Vector3.ZERO))
		# Local +z is the nose, local +x the left side. A rotor disc tilts the way it is pushing.
		var pitch_want := clampf(acc.z * 0.04 + vel.z / maxf(float(unit.speed), 1.0) * 0.08, -0.32, 0.32)
		bank_want = clampf(bank_want - acc.x * 0.05, -0.45, 0.45)
		unit.pitch = move_toward(float(unit.get("pitch", 0.0)), pitch_want, 1.4 * delta)
	unit.bank = move_toward(float(unit.get("bank", 0.0)), bank_want, float(c[2]) * delta)

## A burst close by throws an aircraft about: `unit.buffet` is its pitch and roll off the course and how fast they change. It rights itself.
static func buffet(unit: Dictionary, delta: float) -> Basis:
	var b: Vector4 = unit.buffet
	delta = minf(delta, 0.05)
	b.z += (-b.x * 26.0 - b.z * 4.0) * delta
	b.w += (-b.y * 26.0 - b.w * 4.0) * delta
	b.x = clampf(b.x + b.z * delta, -0.3, 0.3)
	b.y = clampf(b.y + b.w * delta, -0.5, 0.5)
	if b.length() < 0.01: unit.erase("buffet")
	else: unit.buffet = b
	return Basis(Vector3.RIGHT, b.x) * Basis(Vector3.BACK, b.y)

## A helicopter's step toward a goal `to` metres away (flat): its velocity is pulled toward the one wanted.
static func hover_step(unit: Dictionary, to: Vector3, delta: float, pace := 1.0) -> Vector3:
	var v: Vector3 = unit.get("air_vel", Vector3.ZERO)
	var dist := to.length()
	var want := Vector3.ZERO
	if dist > 0.01:
		# Never faster than it can stop in the distance left.
		want = to / dist * minf(float(unit.speed) * pace, sqrt(2.0 * ROTARY_BRAKE * dist) + 0.4)
	var nv := v.move_toward(want, ROTARY_ACCEL * delta)
	unit.air_acc = (nv - v) / maxf(delta, 0.0001)
	unit.air_vel = nv
	var step := nv * delta
	if dist > 0.01 and step.length() > dist and step.dot(to) > 0.0:
		step = to
	return step

## One frame of a helicopter fighting: it slides round the target at `foe` with its nose on it, inside `reach` of it.
static func strafe(w: Node, unit: Dictionary, foe: Vector3, reach: float, delta: float) -> Vector3:
	var now: float = w.game_time
	var out: Vector3 = unit.node.position - foe
	out.y = 0.0
	var dist := out.length()
	out = out / dist if dist > 0.5 else -(Basis(Vector3.UP, unit.heading) * Vector3.BACK)
	var way: float = unit.get("strafe_way", 1.0 if fposmod(float(unit.phase), 2.0) < 1.0 else -1.0)
	var hurt: bool = float(unit.hp) < float(unit.get("strafe_hp", unit.hp)) - 0.01
	if hurt and now > float(unit.get("dodge_until", 0.0)):
		way = -way
		unit.dodge_until = now + 2.2
		unit.strafe_until = now + 4.0
	elif now > float(unit.get("strafe_until", 0.0)):
		way = -way
		unit.strafe_until = now + 5.0 + 3.0 * fposmod(now * 0.37 + float(unit.phase), 1.0)
	unit.strafe_way = way
	unit.strafe_hp = unit.hp
	var side := Vector3(out.z, 0.0, -out.x) * way
	var hold := clampf(dist, reach * 0.55, reach * 0.93)
	unit.heading = turn(unit, atan2(-out.x, -out.z), false, delta)
	return hover_step(unit, side * 12.0 + out * (hold - dist) * 2.0, delta, 0.85 if now < float(unit.get("dodge_until", 0.0)) else STRAFE_PACE)

## How far into its attack dive an aeroplane is (0 to 1): on while it closes on its target, off as it passes over.
static func attack_run(unit: Dictionary, delta: float) -> void:
	var diving := 0.0
	if unit.enemy != null and unit.get("egress") == null and is_instance_valid(unit.enemy.get("node")) and not unit.enemy.get("fly", false):
		var to: Vector3 = unit.enemy.node.position - unit.node.position
		var flat := Vector2(to.x, to.z).length()
		if flat < maxf(75.0, float(unit.get("air_speed", 0.0)) * 3.2) and flat > 14.0 and absf(angle_difference(unit.heading, atan2(to.x, to.z))) < 0.5:
			diving = 1.0
	unit.dive = move_toward(float(unit.get("dive", 0.0)), diving, delta * 0.8)

## A helicopter with no goal slows to a hover (it does not stop dead); returns this frame's drift.
static func coast(unit: Dictionary, delta: float) -> Vector3:
	var v: Vector3 = unit.get("air_vel", Vector3.ZERO)
	if v == Vector3.ZERO:
		unit.air_acc = Vector3.ZERO
		return Vector3.ZERO
	var nv := v.move_toward(Vector3.ZERO, ROTARY_ACCEL * delta)
	unit.air_acc = (nv - v) / maxf(delta, 0.0001)
	unit.air_vel = nv
	unit.yaw_rate = move_toward(float(unit.get("yaw_rate", 0.0)), 0.0, 5.0 * delta)
	return nv * delta

## The height (y) of `unit` over the point `at`, whose ground (or sea) is at `floor_y`: held with a limited rate of
## climb and descent. The first placement, and a jump across the map, put it straight at its height.
static func altitude(w: Node, unit: Dictionary, at: Vector3, floor_y: float, fixed: bool) -> float:
	var node: Node3D = unit.node
	var height: float = float(unit.altitude) - minf(DIVE, maxf(float(unit.altitude) - TREETOPS, 0.0)) * float(unit.get("dive", 0.0))
	var want: float = floor_y + height
	var now: float = w.game_time
	var jumped: bool = Vector2(at.x - node.position.x, at.z - node.position.z).length() > 25.0
	if not unit.has("alt_y") or jumped:
		unit.alt_y = want
		unit.alt_v = 0.0
		unit.alt_t = now
		unit.pitch = 0.0
		return want
	var y: float = unit.alt_y
	if absf(node.position.y - float(unit.get("alt_set", node.position.y))) > 0.05:
		y = node.position.y   # something else has been flying it (a take-off, a landing): carry on from where it is
	var dt := clampf(now - float(unit.get("alt_t", now)), 0.0, 0.25)
	unit.alt_t = now
	var v: float = unit.get("alt_v", 0.0)
	if dt > 0.0:
		if unit.get("moving", false):
			# It looks ahead, as a pilot does: the height to hold is that of the higher ground it is flying toward.
			var lead := (1.2 if fixed else 0.8) * float(unit.get("air_speed", unit.speed) if fixed else unit.speed)
			var ax: float = at.x + sin(unit.heading) * lead
			var az: float = at.z + cos(unit.heading) * lead
			want = maxf(want, maxf(w.height_at(ax, az), float(w.map.seaLevel)) + height)
		var v_want := clampf((want - y) * 1.8, -float(SINK[fixed]), float(CLIMB[fixed]))
		v = move_toward(v, v_want, 14.0 * dt)
		y += v * dt
		var least: float = floor_y + minf(float(unit.altitude), 3.0)   # whatever happens, not into the hill
		if y < least:
			y = least
			v = maxf(v, 0.0)
		if fixed:
			# The nose points where it is going: up in a climb, down in a descent.
			unit.pitch = lerpf(float(unit.get("pitch", 0.0)), -clampf(atan2(v, maxf(float(unit.get("air_speed", unit.speed)), 1.0)), -0.3, 0.35), minf(1.0, dt * 5.0))
	unit.alt_y = y
	unit.alt_v = v
	return y

## One frame of a shot-down aircraft's fall. Returns true while it is still in the air.
static func fall(w: Node, unit: Dictionary, floor_y: float, delta: float) -> bool:
	var node: Node3D = unit.node
	if node.position.y <= floor_y + 0.5:
		return false
	var rotary: bool = not (unit.key in w.FIXED_WING)
	if not unit.has("fall_vel"):
		var ahead := Basis(Vector3.UP, unit.heading) * Vector3.BACK
		var flying: bool = str(unit.get("air_state", "ready")) in ["ready", "returning", "no base"]
		var v0: Vector3 = Vector3(unit.get("air_vel", Vector3.ZERO)) if rotary else ahead * float(unit.get("air_speed", unit.speed))
		unit.fall_vel = (v0 if flying else Vector3.ZERO) + Vector3.UP * float(unit.get("alt_v", 0.0))
		unit.fall_spin = (1.0 if randf() < 0.5 else -1.0) * randf_range(1.6, 3.4)
		unit.fall_pitch = 0.0
	var v: Vector3 = unit.fall_vel
	v.y -= FALL_GRAVITY * delta
	var drag := maxf(0.0, 1.0 - 0.22 * delta)   # the air takes the forward speed away, slowly
	v.x *= drag
	v.z *= drag
	unit.fall_vel = v
	node.position += v * delta
	if rotary:
		# Without its tail rotor it spins round the mast, and tips over as it goes.
		node.rotate_object_local(Vector3.UP, float(unit.fall_spin) * 1.6 * delta)
		node.rotate_object_local(Vector3.BACK, 0.35 * delta)
	else:
		node.rotate_object_local(Vector3.BACK, float(unit.fall_spin) * delta)
		if float(unit.fall_pitch) < 1.1:
			# The nose drops toward the way it is falling.
			var d := minf(0.75 * delta, 1.1 - float(unit.fall_pitch))
			unit.fall_pitch = float(unit.fall_pitch) + d
			node.global_transform.basis = Basis(Basis(Vector3.UP, unit.heading) * Vector3.RIGHT, d) * node.global_transform.basis
	return true

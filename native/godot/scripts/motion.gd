## Ground locomotion and vehicle body physics.
##
## Units no longer switch between standing and full speed in one frame. Speed
## builds up with a unit's acceleration and bleeds off with its brakes, so
## vehicles ease away, slow for corners and roll to a stop on their mark.
## Vehicles drive along their hull: when the goal is off to the side a tracked
## hull pivots on the spot and only then moves, instead of sliding sideways.
## A climb slows everyone and a descent helps a little.
##
## A hull has weight in its turns too: it gathers its turn and slows out of it, and a heavy tank comes round slower than a
## light carrier. It pulls away hard and gains less as it gets faster, with a nod at each change of gear. A short move to a
## place behind it is driven in reverse, and so is a longer one with the enemy in front (the thick armour stays toward him).
## A wheeled vehicle cannot spin: told to go back the way it came it shunts, back and forth on full lock. Told to stop, a
## vehicle rolls to a halt in its own braking distance, and a running man takes his last steps.
##
## Each vehicle rides a sprung body (a damped spring on pitch and roll):
## it squats when it pulls away, dips its nose when it brakes, leans out of
## a turn, rocks back when its gun fires, and follows the ground's slope
## smoothly rather than snapping to every terrain triangle.
extends RefCounted

const INFANTRY_ACCEL := 11.0   # m/s²: a soldier is at a run in about half a second
const INFANTRY_BRAKE := 16.0
const INFANTRY_TURN := 11.0    # rad/s
const VEHICLE_ACCEL := 2.4     # a tank needs about two seconds to reach its top speed
const VEHICLE_BRAKE := 5.0
const VEHICLE_TURN := 1.35     # rad/s: the quickest a light vehicle comes round
const HEAVY_TURN := 1.0        # and a main battle tank (tracked hulls pivot in place)
const TURN_ACCEL := 3.6        # rad/s²: how fast a hull gathers its turn
const PIVOT_ANGLE := 1.25      # past this heading error a vehicle stops and turns first
const STEER_GAIN := 3.0        # turn rate per radian of heading error (then capped)

const SPRING := 70.0           # body stiffness
const DAMPING := 8.5           # below critical, so a hard stop rocks once or twice
const SQUAT := 0.018           # radians of pitch per m/s² of acceleration
const LEAN := 0.05             # radians of roll per rad/s·(m/s) of cornering
const MAX_TILT := 0.16
const ROUGH := 0.011           # radians the body works on its springs at speed, over open ground
const SHIFTS := [0.38, 0.7]    # the shares of top speed at which it changes gear
const SHIFT_TIME := 0.2
const BACK_ANGLE := 2.0        # a mark further round than this is behind the vehicle
const BACK_REACH := 18.0       # m: how far a tracked hull backs up rather than turn round
const BACK_REACH_WHEELS := 10.0
const BACK_REACH_FIGHT := 48.0 # with the enemy before it
const BACK_PACE := 0.8         # reverse speed as a share of forward speed (tracks, wheels)
const BACK_PACE_WHEELS := 0.5
const SHUNT := 2.6             # m: one leg of a wheeled vehicle's turn in the road
const MAN_LEAN := 0.013        # radians a running man leans per m/s² and per rad/s·(m/s)
const HEAVY_KEYS := ["tank", "heavyTank", "heavyAPC", "artillery", "k9", "tos1a", "mineClearer", "recoveryVehicle"]
const WHEEL_CIRCLE := 4.0      # m: the tightest circle a wheeled vehicle turns (front wheels steer, the hull cannot pivot)

## How this vehicle drives: {accel, brake, wheeled, soft}. A tracked hull pivots on the spot; a wheeled one has to roll to
## turn, brakes harder and rides softer springs. Faster designs are the lighter ones and pull away quicker. Told from
## the model itself (track pads, or only axles); a vehicle with neither (a robot, an old kit hull) drives as it did.
static func profile(unit: Dictionary) -> Dictionary:
	var p = unit.get("_drive")
	if p != null:
		return p
	var tracked: bool = not (unit.get("tracks", []) as Array).is_empty()
	var wheeled: bool = not tracked and not (unit.get("axles", []) as Array).is_empty()
	var speed: float = float(unit.get("speed", 4.2))
	p = {"wheeled": wheeled,
		"accel": clampf(0.62 * speed, 2.0, 4.0) if wheeled else clampf(0.6 * speed, VEHICLE_ACCEL, 3.6),
		"brake": 6.0 if wheeled else VEHICLE_BRAKE,
		"soft": 1.4 if wheeled else 1.0,
		"turn": HEAVY_TURN if tracked and preload("res://scripts/additional_factions.gd").base(str(unit.get("key", ""))) in HEAVY_KEYS else VEHICLE_TURN,
		"back": BACK_PACE_WHEELS if wheeled else BACK_PACE}
	unit["_drive"] = p
	return p

## Forward (1) or reverse (-1) for the way to the mark, chosen once for each mark: a vehicle does not change its mind halfway.
static func choose_gear(w: Node, unit: Dictionary, want: float, remaining: float, chasing: bool, wheeled: bool) -> float:
	var gear: float = unit.get("gear_want", 1.0)
	var mark = unit.get("target")
	if chasing or mark == null:
		unit.gear_for = null
		return 1.0
	if unit.get("gear_for") == null or mark != unit.gear_for:
		unit.gear_for = mark
		var off := absf(angle_difference(unit.heading, want))
		var reach := BACK_REACH_WHEELS if wheeled else BACK_REACH
		if off > (1.3 if gear < 0.0 else BACK_ANGLE):
			if remaining > reach and remaining < BACK_REACH_FIGHT and (unit.has("falling_back") or _foe_ahead(w, unit)):
				reach = BACK_REACH_FIGHT
			return -1.0 if remaining < reach else 1.0
		return 1.0
	if gear < 0.0 and remaining > BACK_REACH_FIGHT + 12.0:
		return 1.0
	return gear

## An enemy the crew can see, in front of the hull.
static func _foe_ahead(w: Node, unit: Dictionary) -> bool:
	var foe = w.nearest_enemy(unit, 50.0)
	if foe == null or not is_instance_valid(foe.get("node")):
		return false
	var at: Vector3 = foe.node.position
	if int(unit.owner) == 0 and w.get("fog") != null and not w.fog.watches(at):
		return false
	return absf(angle_difference(unit.heading, atan2(at.x - unit.node.position.x, at.z - unit.node.position.z))) < 1.2

## A wheeled vehicle that has to come about: the gear of this leg of its shunt (0 when it need not shunt).
static func _shunt(unit: Dictionary, err: float, delta: float) -> float:
	var leg: float = unit.get("shunt", 0.0)
	if leg == 0.0:
		if absf(err) < 1.7 or float(unit.get("cur_speed", 0.0)) > 2.0:
			return 0.0
		leg = 1.0
		unit.shunt_from = unit.node.position
		unit.shunt_t = 0.0
	elif absf(err) < 0.8:
		unit.erase("shunt")
		return 0.0
	unit.shunt_t = float(unit.get("shunt_t", 0.0)) + delta
	var gone: float = Vector2(unit.node.position.x - unit.shunt_from.x, unit.node.position.z - unit.shunt_from.z).length()
	if gone > SHUNT or unit.shunt_t > 2.4:   # (a wall or a comrade in the way ends the leg too)
		leg = -leg
		unit.shunt_from = unit.node.position
		unit.shunt_t = 0.0
	unit.shunt = leg
	return leg

## Moves `unit` toward `to` (flat vector to its next waypoint), `remaining`
## metres from the end of its route, and returns this frame's displacement.
static func drive(w: Node, unit: Dictionary, to: Vector3, remaining: float, chasing: bool, delta: float) -> Vector3:
	var vehicle: bool = unit.vehicle
	if float(unit.get("start_at", 0.0)) > w.game_time and float(unit.get("cur_speed", 0.0)) < 0.3:
		unit.yaw_rate = 0.0
		return Vector3.ZERO   # the order is still going round the group (world.order_move)
	var want := atan2(to.x, to.z)
	var turn_rate := INFANTRY_TURN
	var prof: Dictionary = profile(unit) if vehicle else {}
	var wheeled: bool = vehicle and prof.wheeled
	var gear := 1.0
	if vehicle:
		gear = choose_gear(w, unit, want, remaining, chasing, wheeled)
		unit.gear_want = gear
		if gear < 0.0:
			want = wrapf(want + PI, -PI, PI)   # its tail goes first
			unit.erase("shunt")
		turn_rate = VEHICLE_TURN if unit.has("led") else prof.turn   # led by hand, it answers the driver at once
	var err := angle_difference(unit.heading, want)
	var leg := 0.0
	if wheeled:
		if gear > 0.0:
			leg = _shunt(unit, err, delta)
			if leg != 0.0: gear = leg
		# Front wheels steer: the turn rate comes from rolling (speed over the turning circle). Standing, it can only
		# shuffle round slowly.
		var circle := 2.4 if leg != 0.0 else WHEEL_CIRCLE   # (a shunt is on full lock)
		turn_rate = clampf(float(unit.get("cur_speed", 0.0)) / circle, 0.3, VEHICLE_TURN)
	# Coming about is work, not being stuck (world.gd's stall clock), as long as it does not go on for ever.
	if vehicle:
		if absf(err) > 0.6:
			unit.coming_about = float(unit.get("coming_about", 0.0)) + delta
		elif float(unit.get("cur_speed", 0.0)) > 1.5:
			unit.coming_about = 0.0   # under way again: only then is the next turn a new one
	var old_heading: float = unit.heading
	# Proportional steering: a full-rate turn only when well off the line,
	# easing in as the heading comes round, so a hull settles on its course
	# instead of swinging past it and back (the old bang-bang weave).
	var rate := clampf(err * STEER_GAIN, -turn_rate, turn_rate)
	if vehicle:
		var gather := TURN_ACCEL * (2.5 if unit.has("led") else 1.0)
		var ease_out := sqrt(2.0 * gather * absf(err)) * 0.85   # never faster than it can stop turning on its course
		rate = move_toward(float(unit.get("yaw_rate", 0.0)), clampf(rate, -ease_out, ease_out), gather * delta)
	var turn := rate * delta
	if turn * err > 0.0 and absf(turn) > absf(err):
		turn = err
	unit.heading = wrapf(unit.heading + turn, -PI, PI)
	unit.yaw_rate = angle_difference(old_heading, unit.heading) / maxf(delta, 0.0001)
	var nose := Vector3(sin(unit.heading), 0, cos(unit.heading))
	# A change of direction waits until it has stopped.
	var geared: float = unit.get("gear", 1.0)
	var reversing_gear: bool = vehicle and geared != gear
	if reversing_gear and float(unit.get("cur_speed", 0.0)) < 0.25:
		unit.cur_speed = 0.0
		geared = gear
		reversing_gear = false
	unit.gear = geared if vehicle else 1.0
	var fwd := nose * float(unit.gear)
	# Throttle falls with the heading error; a hull facing away turns first.
	var align := 1.0
	if vehicle:
		# A wheeled vehicle keeps rolling through a turn (it sweeps an arc); a tracked one stops and pivots.
		align = clampf(1.0 - absf(err) / (2.4 if wheeled else PIVOT_ANGLE), 0.0, 1.0)
		align = align * align * (3.0 - 2.0 * align)
		if leg != 0.0: align = 1.0
	else:
		align = clampf(cos(err) * 0.5 + 0.5, 0.35, 1.0)
	# Grade along the direction of travel (rise over run).
	var p: Vector3 = unit.node.position
	var grade: float = (w.height_at(p.x + fwd.x * 2.0, p.z + fwd.z * 2.0) - w.height_at(p.x - fwd.x * 2.0, p.z - fwd.z * 2.0)) / 4.0
	var slope := clampf(1.0 - grade * (1.6 if vehicle else 1.5), 0.6 if vehicle else 0.45, 1.12)
	# A formation marches at the pace of its slowest member until it fights.
	var pace: float = unit.get("pace", INF) if not chasing else INF
	var top: float = minf(minf(unit.speed, pace) * (2.6 if unit.has("rail") else 1.0), float(unit.get("traffic_cap", INF))) * slope * align
	if w.game_time < float(unit.get("mine_slow_until", -1.0)):
		top *= 0.32   # crippled track / shrapnel wound from a minefield blast
	if w.get("conditions") != null:
		top *= w.conditions.pace_mult(unit)   # mud and snow off the road (conditions.gd)
	if not vehicle and w.get("soldiers") != null and w.soldiers.pinned(unit):
		top *= w.soldiers.PINNED_PACE   # crawling under fire (soldiers.gd)
	if float(unit.gear) < 0.0:
		top *= float(prof.back)
	if leg != 0.0:
		top = minf(top, 1.9)
	if reversing_gear:
		top = 0.0
	var hold := grip(w, unit) if vehicle else 1.0   # mud and snow: it pulls away and brakes the slower for it, and slides in its turns
	unit.slick = 1.0 - hold
	var brake: float = float(prof.brake) * hold if vehicle else INFANTRY_BRAKE
	if wheeled and leg == 0.0 and absf(err) > 0.35:
		# Never faster than the arc that still reaches the waypoint: a circle through it has the radius d / (2 sin err),
		# and a wider one would orbit it for ever.
		top = minf(top, turn_rate * to.length() / (2.0 * maxf(sin(minf(absf(err), PI * 0.5)), 0.2)) * 0.8 + 0.3)
		if absf(err) > 0.9:
			top = minf(top, 1.3)   # a sharp turn is taken at a crawl, on full lock: a wide sweep at speed pushed the men beside it off the road
	# Never faster than a stop within the distance left: at the end of a route,
	# or at a firing position (otherwise a hull circles a moving mark forever).
	if leg == 0.0:
		top = minf(top, sqrt(2.0 * brake * maxf(remaining if not chasing else to.length(), 0.0)) + 0.35)
	var v: float = unit.get("cur_speed", 0.0)
	var old_v := v
	v = move_toward(v, top, (_pull(unit, prof, v, delta) * hold if vehicle else INFANTRY_ACCEL) * delta if top > v else brake * delta)
	unit.cur_speed = v
	unit.accel = (v - old_v) / maxf(delta, 0.0001)
	if unit.player != null and unit.get("clip", "") == unit.get("run_clip", "#"):
		unit.player.speed_scale = maxf(v, 0.8) / unit.get("clip_speed", 4.6)
	# Soldiers step toward the waypoint while they finish turning; hulls go where they point.
	var dir := fwd if vehicle else fwd.lerp(to.normalized(), 0.5).normalized()
	unit.travel_dir = dir
	unit.odo = float(unit.get("odo", 0.0)) + v * delta
	return dir * minf(v * delta, (to.length() if leg == 0.0 else INF) + (0.0 if vehicle else 0.05))

## The acceleration the engine gives at speed `v`: strong at a crawl, less near the top, none while the gear changes.
static func _pull(unit: Dictionary, prof: Dictionary, v: float, delta: float) -> float:
	var shifting: float = unit.get("shift_t", 0.0)
	if shifting > 0.0:
		unit.shift_t = shifting - delta
		return 0.0
	var share := v / maxf(float(unit.speed), 0.1)
	var next := share + float(prof.accel) * delta / maxf(float(unit.speed), 0.1)
	for s in SHIFTS:
		if share < s and next >= s and float(unit.gear) > 0.0:
			unit.shift_t = SHIFT_TIME
	return float(prof.accel) * lerpf(1.4, 0.8, clampf(share, 0.0, 1.0))

## A unit with nowhere more to go carries on in its own braking distance. Returns this frame's step, zero once it stands.
static func roll_out(unit: Dictionary, delta: float) -> Vector3:
	var v: float = unit.get("cur_speed", 0.0)
	var brake: float = float(profile(unit).brake) if unit.vehicle else INFANTRY_BRAKE
	var next := v - brake * delta
	if v < 0.25 or next <= 0.0 or not unit.has("travel_dir"):
		halt(unit, delta)
		return Vector3.ZERO
	unit.cur_speed = next
	unit.accel = -brake
	unit.yaw_rate = 0.0
	unit.odo = float(unit.get("odo", 0.0)) + next * delta
	return Vector3(unit.travel_dir) * next * delta

## The way a man on foot carries himself: forward into a run, back as he stops, into his turns.
static func man_basis(unit: Dictionary, delta: float) -> Basis:
	var v: float = unit.get("cur_speed", 0.0)
	var want := Vector2(clampf(float(unit.get("accel", 0.0)) * MAN_LEAN + v * 0.008, -0.12, 0.2), clampf(-float(unit.get("yaw_rate", 0.0)) * v * MAN_LEAN, -0.2, 0.2))
	if v < 0.05: want = Vector2.ZERO
	var lean: Vector2 = unit.get("lean", Vector2.ZERO)
	lean = lean.lerp(want, 1.0 - exp(-9.0 * delta))
	if want == Vector2.ZERO and lean.length_squared() < 0.00002: lean = Vector2.ZERO
	unit.lean = lean
	var heading := Basis(Vector3.UP, unit.heading)
	return heading if lean == Vector2.ZERO else heading * Basis(Vector3.RIGHT, lean.x) * Basis(Vector3.BACK, lean.y)

## The unit is holding still this frame (arrived, firing or blocked).
static func halt(unit: Dictionary, delta: float) -> void:
	if unit.has("shunt"): unit.erase("shunt")
	var v: float = unit.get("cur_speed", 0.0)
	if v == 0.0:
		unit.accel = 0.0
		unit.yaw_rate = 0.0
		return
	unit.cur_speed = 0.0
	unit.accel = -minf(v / maxf(delta, 0.0001) * 0.25, 9.0)  # a firm stop, felt through the springs
	unit.yaw_rate = 0.0

## A gun firing kicks the hull back on its springs.
## `aim`: where the gun points, from the nose. Fired over the side it rolls the hull; a light hull is kicked harder than a tank.
static func recoil(unit: Dictionary, strength := 1.0, aim := 0.0) -> void:
	if unit.get("naval", false):
		preload("res://scripts/dead_weight.gd").heave_to(unit, Vector3(-sin(aim), 0, -cos(aim)) * strength * 0.5)
	elif unit.get("vehicle", false) and not unit.get("fly", false):
		var light := 1.0 if unit.key in HEAVY_KEYS else 1.25
		unit.sus_pitch_v = float(unit.get("sus_pitch_v", 0.0)) - 1.6 * strength * light * cos(aim)
		unit.sus_roll_v = float(unit.get("sus_roll_v", 0.0)) + 1.6 * strength * light * sin(aim)

const LIFT := 0.1              # m the hull rises off its springs over a crest
## The hull has weight up and down too: over a crest it rises on its springs, in a dip it settles. `y`: where the ground puts it. Returns how
## far it stands from there.
static func bounce(unit: Dictionary, y: float, delta: float) -> float:
	var speed: float = unit.get("cur_speed", 0.0)
	var b: float = unit.get("bounce", 0.0)
	if speed < 1.0 and b == 0.0:
		unit.erase("rode")
		return 0.0
	delta = clampf(delta, 0.0001, 0.05)
	var rate: float = clampf((y - float(unit.get("rode", y))) / delta, -3.0, 3.0)
	var v: float = unit.get("bounce_v", 0.0)
	v += (-b * 90.0 - v * 7.0) * delta
	if unit.has("rode"): v -= clampf(rate - float(unit.get("rode_v", rate)), -0.5, 0.5) * 0.6   # the ground falls away faster than the hull
	b = clampf(b + v * delta, 0.0, LIFT)
	if b == 0.0: v = maxf(v, 0.0)
	if absf(b) < 0.002 and absf(v) < 0.05 and speed < 1.0: b = 0.0
	unit.rode = y
	unit.rode_v = rate
	unit.bounce = b
	unit.bounce_v = v
	return b

## How well this unit holds the ground (1: dry). Rain makes it slick and snow more so; a paved road less. Wheels suffer most.
static func grip(w: Node, unit: Dictionary) -> float:
	if w.weather == null: return 1.0
	var wet: float = w.weather.wet
	var snow: float = w.weather.snow_lies
	if wet < 0.05 and snow < 0.05: return 1.0
	if w.game_time >= float(unit.get("_grip_until", -1.0)) or w.game_time < float(unit.get("_grip_until", -1.0)) - 3.0:
		unit._grip_until = w.game_time + randf_range(0.8, 1.4)
		var lost := maxf(wet * 0.25, snow * 0.45)
		if w.get("drills") != null and w.drills.on_road(unit.node.position): lost *= 0.5
		unit._grip = 1.0 - lost * (1.35 if profile(unit).wheeled else 0.7)
	return unit._grip

## Advances the spring and returns the vehicle's basis on ground with
## normal `ground_up`, heading `heading`.
static func body_basis(unit: Dictionary, ground_up: Vector3, heading: float, delta: float) -> Basis:
	# The springs are stepped explicitly, which blows up (to NaN, and an invalid transform every frame) when a step
	# is long: at x8 a tick is 0.13 s. A long step is taken as a short one: the hull settles a little slower.
	delta = minf(delta, 0.05)
	# The hull follows the ground through its suspension, not triangle by triangle.
	var up: Vector3 = unit.get("hull_up", ground_up)
	# Normals on adjacent terrain cells can be almost parallel. Normalised
	# linear blending avoids an ill-conditioned slerp rotation axis there.
	up = up.lerp(ground_up, minf(1.0, delta * 9.0)).normalized()
	unit.hull_up = up
	# In a fast turn the tail swings out, on a slick ground far more.
	var out: float = clampf(float(unit.get("yaw_rate", 0.0)) * float(unit.get("cur_speed", 0.0)) * (0.006 + 0.16 * float(unit.get("slick", 0.0))), -0.22, 0.22)
	var drift: float = lerpf(float(unit.get("drift", 0.0)), out, minf(1.0, delta * 5.0))
	unit.drift = drift
	var travel := (Basis(Vector3.UP, heading + drift) * Vector3.BACK).slide(up).normalized()
	var base := Basis.looking_at(-travel, up)
	# Accelerating squats the tail (nose up), braking dives; turning leans out.
	var soft: float = float(profile(unit).soft)   # wheeled vehicles ride softer springs: they squat and lean more
	var gear: float = unit.get("gear", 1.0)   # backing up, it squats and dips the other way round
	var speed: float = unit.get("cur_speed", 0.0)
	var want_pitch := clampf(-float(unit.get("accel", 0.0)) * gear * SQUAT * soft, -MAX_TILT, MAX_TILT)
	var want_roll := clampf(float(unit.get("yaw_rate", 0.0)) * speed * gear * LEAN * soft, -MAX_TILT, MAX_TILT)
	if speed > 0.5:
		# Open ground is never smooth: the hull works on its springs, more the faster it goes.
		var odo: float = float(unit.get("odo", 0.0)) + float(unit.get("phase", 0.0)) * 3.0
		var work := ROUGH * soft * minf(speed / 5.0, 1.3)
		want_pitch += (sin(odo * 0.83) + 0.6 * sin(odo * 1.9 + 1.0)) * work
		want_roll += (sin(odo * 0.61 + 2.0) + 0.5 * sin(odo * 1.47)) * work * 0.8
	var pitch: float = unit.get("sus_pitch", 0.0)
	var pitch_v: float = unit.get("sus_pitch_v", 0.0)
	var roll: float = unit.get("sus_roll", 0.0)
	var roll_v: float = unit.get("sus_roll_v", 0.0)
	pitch_v += (-(pitch - want_pitch) * SPRING - pitch_v * DAMPING) * delta
	roll_v += (-(roll - want_roll) * SPRING - roll_v * DAMPING) * delta
	pitch = clampf(pitch + pitch_v * delta, -MAX_TILT, MAX_TILT)
	roll = clampf(roll + roll_v * delta, -MAX_TILT, MAX_TILT)
	if not (is_finite(pitch) and is_finite(roll) and is_finite(pitch_v) and is_finite(roll_v)):
		pitch = 0.0; roll = 0.0; pitch_v = 0.0; roll_v = 0.0   # a spring that has diverged restarts at rest
	unit.sus_pitch = pitch
	unit.sus_pitch_v = pitch_v
	unit.sus_roll = roll
	unit.sus_roll_v = roll_v
	return base * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, roll)

## The shock of a blast at `at` reaching `unit` with `strength` (1 = at the
## centre of a shell burst, 0 = at the edge). Soldiers are shoved off their
## feet a step or two; one killed by the blast is thrown (update_dead flies
## him); a vehicle's hull is jolted on its springs, away from the burst.
static func shove(unit: Dictionary, at: Vector3, strength: float) -> void:
	if strength <= 0.0: return
	if unit.get("fly", false):
		unit.buffet = Vector4(0, 0, randf_range(-1, 1), (1.0 if randf() < 0.5 else -1.0) * randf_range(0.6, 1.2)) * strength * 1.8 + unit.get("buffet", Vector4.ZERO)
		return
	if unit.get("naval", false):
		preload("res://scripts/dead_weight.gd").heave_to(unit, Basis(Vector3.UP, unit.heading).inverse() * (unit.node.position - at).normalized() * strength * 1.5)
		return
	var away: Vector3 = unit.node.position - at
	away.y = 0.0
	if unit.has("squad"):   # each of his men feels it where he stands (squad_figures.gd)
		unit.blast = {"at": at, "strength": strength, "far": away.length(), "time": unit.node.get_parent().get("game_time")}
	away = away.normalized() if away.length() > 0.05 else Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized()
	if unit.vehicle:
		var local := Basis(Vector3.UP, unit.heading).inverse() * away
		unit.sus_pitch_v = float(unit.get("sus_pitch_v", 0.0)) + local.z * 2.2 * strength
		unit.sus_roll_v = float(unit.get("sus_roll_v", 0.0)) - local.x * 2.2 * strength
		return
	if unit.dead:
		unit.fling = away * randf_range(4.0, 7.0) * strength + Vector3.UP * randf_range(5.5, 8.0) * strength
		unit.fling_spin = randf_range(-6.0, 6.0)
		if not unit.has("fling_base"):
			unit.fling_base = unit.model.basis
	else:
		unit.knock = Vector3(unit.get("knock", Vector3.ZERO)) + away * 4.5 * strength
		if strength > 0.3:
			unit.dazed = maxf(float(unit.get("dazed", 0.0)), 0.5 + strength * 1.6)   # he throws himself down (gait.gd)

## A man thrown by the blast that killed him: an arc through the air, limbs flying, a bounce, a slide, and there he lies.
static func fly_body(w: Node, unit: Dictionary, delta: float) -> void:
	var v: Vector3 = unit.fling
	var p: Vector3 = unit.node.position + v * delta
	var floor_y: float = w.height_at(p.x, p.z)
	if not unit.has("sliding"):
		v.y -= 16.0 * delta
		if unit.get("player") != null and unit.clip != "thrown":
			var clip: String = w.find_clip(unit.player, ["thrown"])
			unit.clip = "thrown"
			if clip != "":
				unit.player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
				unit.player.speed_scale = 1.0
				unit.player.play(clip, 0.1)
		if p.y > floor_y or v.y >= 0.0:
			var turn := Basis(Vector3.RIGHT, float(unit.get("fling_spin", 3.0)) * delta)
			unit.model.basis = unit.model.basis * turn
			unit.fling = v
			unit.node.position = p
			return
		p.y = floor_y
		w.effects.impact(p)
		if v.y < -6.5 and not unit.has("bounced"):
			unit.bounced = true
			unit.fling = Vector3(v.x * 0.55, -v.y * 0.22, v.z * 0.55)
			unit.node.position = p
			return
		unit.sliding = true
		unit.model.basis = unit.fling_base
		if unit.get("player") != null:
			var lies: String = w.find_clip(unit.player, ["death_front" if randf() < 0.5 else "death"])
			if lies != "":
				unit.player.get_animation(lies).loop_mode = Animation.LOOP_NONE
				unit.player.play(lies, 0.12)
				unit.player.seek(unit.player.get_animation(lies).length * 0.99, false)
	v = Vector3(v.x, 0, v.z).move_toward(Vector3.ZERO, 9.0 * delta)
	p.y = floor_y
	unit.node.position = p
	unit.fling = v
	if v.length() < 0.1:
		unit.erase("fling")
		unit.erase("sliding")

## The clip a man dies in: over backwards, on his side, or on his face when he was running or was hit from behind.
static func way_down(w: Node, unit: Dictionary) -> String:
	var r := randf()
	var name := "death"
	var from = unit.get("hit_from")
	var facing := 1.0 if from == null else Vector3(sin(unit.heading), 0, cos(unit.heading)).dot((from - unit.node.position).normalized())
	if unit.has("prone") or facing < -0.2: name = "death_front"
	elif float(unit.get("cur_speed", 0.0)) > 2.0: name = "death_front" if r < 0.65 else "death_side"
	elif r < 0.45: name = "death_side"
	var clip: String = w.find_clip(unit.player, [name])
	return clip if clip != "" else unit.death_clip

const WRECK_BRAKE := 3.2       # m/s²: a dead hull grinds to a halt, nobody at its brakes

## A vehicle killed on the move does not stop dead: it rolls on, slewing a little, until the ground has taken its speed. True
## while it still rolls or rocks on its springs.
static func coast(w: Node, unit: Dictionary, delta: float) -> bool:
	var v: float = unit.get("cur_speed", 0.0)
	if v <= 0.05:
		return false
	var next := maxf(0.0, v - WRECK_BRAKE * delta)
	unit.accel = (next - v) / maxf(delta, 0.0001)
	unit.heading = wrapf(float(unit.heading) + float(unit.coast_turn) * next * delta, -PI, PI)
	unit.yaw_rate = float(unit.coast_turn) * next
	unit.cur_speed = next
	unit.odo = float(unit.get("odo", 0.0)) + next * delta
	var step := Vector3(sin(unit.heading), 0, cos(unit.heading)) * float(unit.get("gear", 1.0)) * next * delta
	var to: Vector3 = unit.node.position + step
	if not w.open_ground(to) or w.height_at(to.x, to.z) < float(w.map.seaLevel) + 0.25 or w.Tactics.hard_push(w, unit, to).dot(step) < 0.0:
		unit.sus_pitch_v = float(unit.get("sus_pitch_v", 0.0)) + clampf(next * 0.25, 0.0, 1.2)   # into something: its nose goes down
		unit.cur_speed = 0.0
		unit.accel = 0.0
		to = unit.node.position
	w.place_on_ground(unit, to)
	return true

## Slides a shoved soldier along and bleeds the shove off (friction).
## Returns the displacement for this frame.
static func knock_step(unit: Dictionary, delta: float) -> Vector3:
	var k: Vector3 = unit.get("knock", Vector3.ZERO)
	if k.length_squared() < 0.01:
		if k != Vector3.ZERO:
			unit.knock = Vector3.ZERO
		return Vector3.ZERO
	unit.knock = k * exp(-delta * 5.0)
	return k * delta

## How far the hull must rise so that no corner of its running gear (tracks or wheels) is below the ground: it rides on
## its centre's height and pitches and rolls with a smoothed slope and its springs, so on a crest, in a dip or leaning in
## a turn a track end or the outer wheels used to sit in the ground (up to a metre at a hill's brow, unit-dynamics-probe).
## A rigid hull bridges a crest instead, resting on its lowest-reaching corner. 0 for a vehicle without running gear.
static func ground_clearance(w: Node, unit: Dictionary, node: Node3D) -> float:
	var foot = unit.get("_footprint")
	if foot == null:
		foot = _footprint(unit, node)
		unit["_footprint"] = foot
	if (foot as Array).is_empty():
		return 0.0
	var base: Vector3 = node.position
	var lift := 0.0
	for corner in foot:
		var p: Vector3 = base + node.basis * corner
		lift = maxf(lift, w.height_at(p.x, p.z) - p.y)
	return minf(lift, 1.5)

## The four bottom corners of a vehicle's tracks or wheels, in the vehicle's own space (measured once).
static func _footprint(unit: Dictionary, node: Node3D) -> Array:
	if not node.is_inside_tree():
		return []
	var parts: Array = []
	for tr in unit.get("tracks", []):
		if is_instance_valid(tr) and tr is MeshInstance3D: parts.append(tr)
	for a in unit.get("axles", []):
		var axle = a.get("node") if a is Dictionary else null
		if axle != null and is_instance_valid(axle):
			for mi in (axle as Node).find_children("*", "MeshInstance3D", true, false): parts.append(mi)
			if axle is MeshInstance3D: parts.append(axle)
	var to_local: Transform3D = node.global_transform.affine_inverse()
	if parts.is_empty():
		# A hull built in one piece (armor.gd): whatever of it reaches down to the ground, the turret and gun aside.
		var turret = unit.get("turret")
		var low := INF
		var hull: Array = []
		for mi in node.find_children("*", "MeshInstance3D", true, false):
			var n := String(mi.name).to_lower()
			if mi.mesh is TorusMesh or "wreck" in n or "lod1" in n or not mi.visible: continue
			if turret != null and is_instance_valid(turret) and (turret as Node).is_ancestor_of(mi): continue
			var b: AABB = (to_local * (mi as MeshInstance3D).global_transform) * (mi as MeshInstance3D).get_aabb()
			hull.append([mi, b])
			low = minf(low, b.position.y)
		for h in hull:
			if (h[1] as AABB).position.y < low + 0.5: parts.append(h[0])
	if parts.is_empty():
		return []
	var box := AABB()
	var first := true
	for mi in parts:
		var b: AABB = (to_local * (mi as MeshInstance3D).global_transform) * (mi as MeshInstance3D).get_aabb()
		box = b if first else box.merge(b)
		first = false
	var y: float = box.position.y
	# Inset a little: the ends of a track loop curl up off the ground.
	var x0: float = box.position.x + box.size.x * 0.05
	var x1: float = box.end.x - box.size.x * 0.05
	var z0: float = box.position.z + box.size.z * 0.12
	var z1: float = box.end.z - box.size.z * 0.12
	return [Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x0, y, z1), Vector3(x1, y, z1)]

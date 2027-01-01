## What a vehicle's moving parts do, frame by frame: wheels, tracks, the front axle, the turret and the dust.
##
## Each side runs at the speed the ground passes under it. In a turn the outer track runs faster than the inner one, and in a
## turn on the spot they run against each other (they used to stand still while the hull spun, as if on a turntable).
## Backing up, everything runs backwards. The leading wheels of a wheeled vehicle steer into its turn.
##
## The turret is driven, not blended: it gathers speed, slews at a limited rate and slows on to the target. It is stabilised:
## while the hull turns under it the gun stays on its target. With nothing to shoot at the crew looks one way for a few
## seconds, then another.
extends RefCounted

const SLEW := 1.6           # rad/s the turret can turn
const SLEW_ACCEL := 6.0     # rad/s²
const SEARCH_SLEW := 0.55   # looking round, nothing in sight
const WHEELBASE := 3.6      # m, between the steering axle and the one the vehicle turns about
const MAX_LOCK := 0.6       # rad: the front wheels' full lock

## The sorted-out parts, measured once: [[axle node, radius, side (m), steers, roll so far]], [[track mesh, side]].
static func _parts(unit: Dictionary) -> Dictionary:
	var g = unit.get("_gear_parts")
	if g != null:
		return g
	var wheels := []
	var tracks := []
	var tracked: bool = not (unit.get("tracks", []) as Array).is_empty()
	var front := 0.0
	for a in unit.get("axles", []):
		front = maxf(front, a.node.position.z)
	for a in unit.get("axles", []):
		var named: bool = String(a.node.name).begins_with("Wheel_")
		var steers: bool = named and not tracked and front > 0.5 and a.node.position.z > front - 0.4
		wheels.append([a.node, float(a.radius), a.node.position.x if named or tracked else 0.0, steers, 0.0])
	for t in unit.get("tracks", []):
		var holder: Node = t
		var side := 0.0
		while holder != null and holder != unit.node and side == 0.0:
			if holder is Node3D: side = (holder as Node3D).position.x
			holder = holder.get_parent()
		tracks.append([t, side])
	g = {"wheels": wheels, "tracks": tracks}
	unit["_gear_parts"] = g
	return g

## Runs the wheels and tracks for this frame. The speed is the hull's own, signed: negative backing up.
static func run(unit: Dictionary, delta: float) -> void:
	var v: float = float(unit.get("cur_speed", 0.0)) * float(unit.get("gear", 1.0))
	var yaw: float = unit.get("yaw_rate", 0.0)
	var steer_want := 0.0
	if absf(v) > 0.2:
		steer_want = clampf(atan(yaw * WHEELBASE / v), -MAX_LOCK, MAX_LOCK)
	var steer: float = move_toward(float(unit.get("steer", 0.0)), steer_want, 2.4 * delta)
	if absf(v) < 0.02 and absf(yaw) < 0.02 and is_equal_approx(steer, float(unit.get("steer", 0.0))):
		return
	unit.steer = steer
	var g := _parts(unit)
	for p in g.wheels:
		var node: Node3D = p[0]
		if not is_instance_valid(node): continue
		var turned: float = (v - yaw * p[2]) * delta / p[1]
		if p[3]:
			p[4] = fposmod(p[4] + turned, TAU)
			node.basis = Basis(Vector3.UP, steer) * Basis(Vector3.RIGHT, p[4])
		else:
			node.rotate_x(turned)
	var loop: float = unit.get("track_loop", 16.5)
	for i in range(g.tracks.size()):
		var t: Array = g.tracks[i]
		if not is_instance_valid(t[0]): continue
		# The pads run back along the loop as that side goes forward.
		var key := "track_u" if t[1] >= 0.0 else "track_u2"
		if i < 2 or not unit.has(key):   # (the far-off copy of the model shares its side's figure)
			unit[key] = fposmod(float(unit.get(key, 0.0)) - (v - yaw * t[1]) * delta / loop, 1.0)
		t[0].set_instance_shader_parameter("track_u", unit[key])

const TRAVEL := 0.13        # m a wheel moves up and down on its spring

## Each wheel of a wheeled vehicle keeps to the ground under it, up into its arch and down into a dip, while the hull rides level above.
static func ride(w: Node, unit: Dictionary, delta: float) -> void:
	var g := _parts(unit)
	if not g.tracks.is_empty() or g.wheels.is_empty(): return
	var part := 1.0 - exp(-18.0 * delta)
	for p in g.wheels:
		var node: Node3D = p[0]
		if p[2] == 0.0 or not is_instance_valid(node): continue
		if p.size() < 7: p.append_array([node.position.y, 0.0])   # where it hangs at rest; how far it has moved
		var holder := node.get_parent() as Node3D
		var size: float = maxf(holder.global_basis.y.length(), 0.01)
		var at: Vector3 = unit.node.transform * (unit.node.global_transform.affine_inverse() * (holder.global_transform * Vector3(node.position.x, p[5], node.position.z)))
		var want := clampf(w.height_at(at.x, at.z) - (at.y - float(p[1]) * size), -TRAVEL, TRAVEL)
		p[6] = lerpf(p[6], want, part)
		node.position.y = p[5] + p[6] / size

## A hull drives into trees and shrubs instead of through them: they go over ahead of it, and it feels the blow.
static func break_through(w: Node, unit: Dictionary) -> void:
	var speed: float = unit.get("cur_speed", 0.0)
	if speed < 0.6 or w.soldiers == null or w.effects.blasts == null: return
	var at: Vector3 = unit.node.position
	var way := Vector3(sin(unit.heading), 0, cos(unit.heading)) * float(unit.get("gear", 1.0))
	for t in w.soldiers.growth_near(at + way * 2.0):
		var rel: Vector3 = Vector3(t.x, 0, t.y) - Vector3(at.x, 0, at.z)
		if absf(rel.dot(Vector3(way.z, 0, -way.x))) > 1.75 or absf(rel.dot(way)) > 3.6: continue
		if not w.effects.blasts.push_over(w, t, way): continue
		var heavy: bool = float(w.Motion.profile(unit).turn) <= 1.0
		unit.cur_speed = speed * (0.82 if heavy else 0.5)
		unit.sus_pitch_v = float(unit.get("sus_pitch_v", 0.0)) + (0.45 if heavy else 0.8) * float(unit.get("gear", 1.0))

## Turns the turret toward `aim` (radians from the hull's nose).
static func lay_turret(unit: Dictionary, aim: float, now: float, delta: float) -> void:
	var hull: float = unit.heading
	var yaw: float = float(unit.turret_yaw)
	var searching: bool = unit.enemy == null
	if not searching:
		yaw -= angle_difference(float(unit.get("turret_hull", hull)), hull)   # stabilised: the hull turns under it
	elif not unit.moving and not unit.has("led"):
		var look := floorf((now + float(unit.phase)) / 5.0)
		aim = (fposmod(sin(look * 12.9898 + float(unit.phase)) * 43758.5453, 1.0) - 0.5) * 1.7
	unit.turret_hull = hull
	var err := angle_difference(yaw, aim)
	var top := SEARCH_SLEW if searching and not unit.moving and not unit.has("led") else SLEW
	var want := clampf(err * 6.0, -top, top)
	var brake := sqrt(2.0 * SLEW_ACCEL * absf(err))   # never faster than it can stop on the target
	var rate: float = move_toward(float(unit.get("turret_rate", 0.0)), clampf(want, -brake, brake), SLEW_ACCEL * delta)
	var step := rate * delta
	if step * err > 0.0 and absf(step) > absf(err):
		step = err
		rate = 0.0
	unit.turret_rate = rate
	unit.turret_yaw = wrapf(yaw + step, -PI, PI)

## A vehicle at a crawl raises a little dust, one at full speed a trail; a hull turning on the spot scuffs some up.
static func dust(unit: Dictionary) -> void:
	var trail = unit.get("dust")
	if trail == null or not unit.vehicle:
		return
	var share := clampf(0.2 + 0.8 * float(unit.get("cur_speed", 0.0)) / maxf(float(unit.speed), 1.0) + 0.3 * absf(float(unit.get("yaw_rate", 0.0))), 0.2, 1.0)
	if absf(share - float(unit.get("dust_share", -1.0))) > 0.12:
		unit.dust_share = share
		trail.amount_ratio = share

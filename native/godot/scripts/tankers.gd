extends RefCounted
## Fuel in the air.
##
## A tanker flies a wide, slow circle where it is told to and gives its fuel away. There are two ways, and an aircraft is built
## for one or the other: the boom, a rigid pipe flown into a socket behind the cockpit (the US Air Force and most of those who
## fly its fighters), one aircraft at a time and fast, about 2.9 tonnes a minute; and the hose with a basket on its end, into
## which the receiver pushes its own probe (navies, Europe, Russia, China, India), two at a time from the wings and slower.
## Tankers such as the KC-46 and the A330 MRTT carry both (airframes.gd: boom/probe and boom_out/drogue_out).
##
## An aircraft goes to the tanker by itself: when it is low and still armed and the tanker is nearer than home, or on its way out
## when its target is beyond its own combat radius. Afterwards it goes back to what it was doing.

const BACK := 9.0            # metres between a tanker's tail and the aircraft on the boom
const JOIN := 30.0           # where it leaves the flight controls and closes up
const JOIN_SECONDS := 2.6

static func is_tanker(u: Dictionary) -> bool:
	return u.get("key", "") == "tanker"

static func fill(t: Dictionary) -> void:
	t.offload = float(t.airframe.payload_t)

## The way `u` can take fuel from `t`: "boom", "hose", or "" for none.
static func way(u: Dictionary, t: Dictionary) -> String:
	var a = u.get("airframe")
	var b = t.get("airframe")
	if a == null or b == null or is_tanker(u):
		return ""
	if "boom" in a.traits and "boom_out" in b.traits:
		return "boom"
	return "hose" if "probe" in a.traits and "drogue_out" in b.traits else ""

## Tonnes in a full tank, by size (a fighter 6, an F-15 or a Su-30 about 9, a B-52 141).
static func tank_tonnes(u: Dictionary) -> float:
	match str(u.key):
		"bomber", "raider": return 60.0
		"aewc": return 45.0
		"maritimePatrol": return 34.0
		"heavyLift": return 7.0
	return 9.0 if float(u.airframe.radius_km) > 1200.0 else 6.0

static func on_station(world: Node, u: Dictionary) -> Array:
	return world.units.filter(func(t): return is_tanker(t) and not t.dead and t.get("air_state") == "ready" and (int(t.owner) == int(u.owner) or world.diplomacy.allied(int(t.owner), int(u.owner))) \
		and float(t.get("offload", 0.0)) > 1.0 and not world.disabled(t) and way(u, t) != "")

## The nearest tanker it can take fuel from ({} for none).
static func nearest(world: Node, u: Dictionary, from: Vector3) -> Dictionary:
	var best := {}
	var gap := INF
	if world.get("diplomacy") == null or not u.has("load"):
		return best
	for t in on_station(world, u):
		var d: float = world.AirOperations.distance(t.node.position, from)
		if d < gap:
			gap = d
			best = t
	return best

static func _fuel_to(world: Node, u: Dictionary, from: Vector3, t: Dictionary) -> float:
	return world.AirOperations.fuel_for(u, from, t.node.position) + 14.0 * world.AirOperations.burn_rate(u)

## The fuel at which it must break off when a tanker can take it on: what the flight to the tanker costs, if less than `home`.
static func need(world: Node, u: Dictionary, home: float) -> float:
	if float(u.get("sortie_left", 0.0)) > home:
		return home
	var t := nearest(world, u, u.node.position)
	return home if t.is_empty() else minf(home, _fuel_to(world, u, u.node.position, t))

## Whether a target out of its own reach is within it with fuel from a tanker: to the tanker now, full from there to the target,
## and back to the tanker or to a base.
static func can_support(world: Node, u: Dictionary, point: Vector3, release_range: float, action: float) -> bool:
	var air = world.AirOperations
	var t := nearest(world, u, point)
	if t.is_empty():
		return false
	var now: float = air.fuel_capacity(u) - air.departure_fuel(u) if air.on_ground(u) else float(u.sortie_left)
	if _fuel_to(world, u, u.node.position, t) > now:
		return false
	var leg: float = maxf(0.0, air.distance(t.node.position, point) - release_range)
	return leg * 2.0 * float(air.fuel_per_metre(u)) + action + 20.0 <= float(air.fuel_capacity(u))

## Breaks off for the tanker, keeping its orders. False when there is none it can use or reach, or it is nearly full.
static func divert(world: Node, u: Dictionary) -> bool:
	if u.get("air_state") in ["landing", "takeoff", "taxi_out"] or not u.has("load") or float(u.sortie_left) > float(world.AirOperations.fuel_capacity(u)) * 0.8:
		return false
	var t := nearest(world, u, u.node.position)
	if t.is_empty() or _fuel_to(world, u, u.node.position, t) - 10.0 > float(u.sortie_left):
		return false
	u.held_orders = {"enemy": u.get("enemy"), "target": u.get("target"), "attack": u.get("attack_move", false), "patrol": u.get("patrol")}
	u.air_state = "refuel"
	u.tanker = t
	u.join = 0.0
	u.taking = 0.0
	u.enemy = null
	u.target = null
	u.egress = null
	u.erase("patrol")
	return true

## The player sends chosen aircraft to a tanker (right-click on it). Returns how many are on their way.
static func order(world: Node, chosen: Array, t: Dictionary) -> int:
	var sent := 0
	for u in chosen:
		if u.dead or is_same(u, t) or not u.has("load") or u.get("air_state") != "ready" or way(u, t) == "":
			continue
		var was := float(u.sortie_left)
		if was < float(world.AirOperations.fuel_capacity(u)) * 0.8 and divert(world, u):
			u.tanker = t
			sent += 1
	return sent

## The player's tanker under the mouse, when one of the chosen aircraft can take fuel from it.
static func under(world: Node, chosen: Array, screen: Vector2) -> Variant:
	var mine: Array = world.units.filter(func(t): return is_tanker(t) and not t.dead and int(t.owner) == 0 and t.get("air_state") == "ready")
	if mine.is_empty() or not chosen.any(func(u): return way(u, mine[0]) != "" or mine.any(func(t): return way(u, t) != "")):
		return null
	return load("res://scripts/picking.gd").pick(world.camera, mine, screen)

static func _queue(t: Dictionary) -> Array:
	var line: Array = (t.get("receivers", []) as Array).filter(func(r): return not r.dead and r.get("air_state") == "refuel" and is_same(r.get("tanker"), t))
	t.receivers = line
	return line

## Its place in the world: behind the boom, behind a wing pod, or waiting off the wing.
static func place(_world: Node, u: Dictionary) -> Variant:
	var t = u.get("tanker")
	if t == null or t.dead:
		return u.node.position
	var line := _queue(t)
	if not line.any(func(r): return is_same(r, u)):
		line.append(u)
	var kind := way(u, t)
	var ahead := 0
	for r in line:
		if is_same(r, u):
			break
		if way(r, t) == kind or kind == "boom":
			ahead += 1
	var local := Vector3(13.0 + 7.0 * ahead, 0.0, -10.0 - 4.0 * ahead)
	u.on_pipe = false
	if kind == "boom" and ahead == 0:
		local = Vector3(0, -2.4, -float(t.get("length", 14.0)) * 0.5 - BACK)
		u.on_pipe = true
	elif kind == "hose" and ahead < 2:
		local = Vector3(4.6 if ahead == 0 else -4.6, -2.6, -float(t.get("length", 14.0)) * 0.5 - BACK - 2.0)
		u.on_pipe = true
	return t.node.position + Basis(Vector3.UP, float(t.heading)) * local

## Where to steer to come up on it: its place, led by as much as the tanker flies on meanwhile.
static func meet(world: Node, u: Dictionary) -> Vector3:
	var spot: Vector3 = place(world, u)
	var t = u.get("tanker")
	if t == null or t.dead:
		return spot
	var gap: float = world.AirOperations.distance(u.node.position, spot)
	var seconds := minf(gap / maxf(float(u.get("air_speed", u.speed)), 8.0), 2.5)
	return spot + Basis(Vector3.UP, float(t.heading)) * Vector3.BACK * float(t.get("air_speed", t.speed)) * seconds

static func update(world: Node, u: Dictionary, delta: float) -> bool:
	var t = u.get("tanker")
	if t == null or t.dead or t.get("air_state") != "ready" or float(t.get("offload", 0.0)) <= 0.5:
		_leave(world, u)
		return false
	var spot: Vector3 = place(world, u)
	var gap: float = world.AirOperations.distance(u.node.position, spot)
	if float(u.get("join", 0.0)) <= 0.0:
		if gap > JOIN or absf(angle_difference(float(u.heading), float(t.heading))) > 1.0 and gap > 9.0:
			return false   # still flying to it (world.move_craft steers for `place`)
		u.join_from = u.node.position - spot
	# Closing up: its place moves with the tanker, and it slides in from where it was.
	u.join = minf(1.0, float(u.join) + delta / JOIN_SECONDS)
	var in_close := smoothstep(0.0, 1.0, float(u.join))
	var sway := Vector3(sin(world.game_time * 1.1 + float(u.phase)) * 0.12, sin(world.game_time * 1.7 + float(u.phase)) * 0.1, 0.0)
	var next: Vector3 = spot + Vector3(u.join_from) * (1.0 - in_close) + sway * in_close
	u.air_speed = float(t.get("air_speed", t.speed))
	u.heading = lerp_angle(float(u.heading), float(t.heading), minf(1.0, delta * (1.2 + 3.0 * in_close)))
	u.bank = move_toward(float(u.get("bank", 0.0)), float(t.get("bank", 0.0)), delta * 1.2)
	u.pitch = move_toward(float(u.get("pitch", 0.0)), 0.0, delta)
	u.burner = 0.0
	u.node.position = next
	u.node.basis = Basis(Vector3.UP, u.heading) * Basis(Vector3.BACK, float(u.bank))
	u.moving = true
	var connected: bool = u.join >= 1.0 and u.get("on_pipe", false)
	world.AirOperations.Looks.pipe(world, t, u, way(u, t), connected, in_close)
	if connected:
		var full: float = world.AirOperations.fuel_capacity(u)
		var tonnes := tank_tonnes(u)
		var rate := (1.5 if way(u, t) == "boom" else 0.8) * (3.0 if tonnes > 20.0 else 1.0)   # tonnes a second of the game's time
		var give := minf(rate * delta, minf(float(t.offload), (full - float(u.sortie_left)) / full * tonnes))
		var price: float = world.AirOperations.Costs.sortie_fuel(u) * give / tonnes
		if not world.AirOperations.Costs.pay(world, int(u.owner), 0.0, price):
			world.AirOperations.Costs.blocked(world, u, "aviation fuel")
			_leave(world, u)
			return false
		t.offload = float(t.offload) - give
		u.sortie_left = float(u.sortie_left) + give / tonnes * full
		if float(u.sortie_left) >= full - 0.05 or float(t.offload) <= 0.5:
			u.refuelled = int(u.get("refuelled", 0)) + 1
			_leave(world, u)
			return false
	return true

## Off the pipe, and back to what it was doing.
static func _leave(world: Node, u: Dictionary) -> void:
	world.AirOperations.Looks.pipe(world, u.get("tanker"), u, "", false, 0.0)
	var held: Dictionary = u.get("held_orders", {})
	u.air_state = "ready"
	u.fuel_warned = false
	u.join = 0.0
	u.tanker = null
	u.on_pipe = false
	u.orbit = u.node.position
	u.alt_y = u.node.position.y
	u.alt_set = u.node.position.y
	var enemy = held.get("enemy")
	if enemy != null and not enemy.dead and is_instance_valid(enemy.get("node")):
		u.enemy = enemy
	u.target = held.get("target")
	u.attack_move = held.get("attack", false)
	if held.get("patrol") != null:
		u.patrol = held.patrol
	u.erase("held_orders")

## A rival's tanker: at war it holds station a third of the way from home to the nearest enemy.
static func rival(world: Node, t: Dictionary) -> void:
	if t.get("air_state") != "parked" or float(t.get("next_station", 0.0)) > world.game_time:
		return
	t.next_station = world.game_time + 20.0
	var home: Vector3 = t.node.position
	var foe = null
	var gap := INF
	for b in world.buildings:
		if b.dead or b.key != "hq" or not world.diplomacy.at_war(int(t.owner), int(b.owner)):
			continue
		var d: float = world.AirOperations.distance(home, b.node.position)
		if d < gap:
			gap = d
			foe = b
	if foe == null:
		return
	var station: Vector3 = home.lerp(foe.node.position, 0.35)
	var seconds: float = world.AirOperations.patrol_seconds(world, t, station)
	if seconds < 20.0:
		return
	t.patrol = {"point": station, "remaining": seconds, "on_station": false}
	t.target = station

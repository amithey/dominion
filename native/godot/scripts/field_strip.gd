extends RefCounted
## Helicopters on open ground. A helicopter with nothing to do does not hang in the air until its fuel is gone: after a while it
## is set down on the nearest flat piece of ground and its engine stopped. There it burns nothing, but it is a target like any
## vehicle. Told to go somewhere, or with an enemy in reach, it takes off again.
##
## Beside a supply lorry or a heavy-lift helicopter standing on the ground it is refuelled and rearmed where it stands: a forward
## arming and refuelling point (FARP), the way attack helicopters are kept near the front (four in about a quarter of an hour, a
## CH-47 carrying the fuel for a company). Without one, fuel comes up in drums, slowly.

const IDLE := 12.0          # seconds of hovering before it is set down
const REACH := 28.0         # metres to the lorry (war_tools.gd: the same as for ground units)
const SINK := 4.5
const RATE := 1.0 / 14.0    # share of a full load a second, beside a supply point
const SLOW := 1.0 / 110.0   # and with nobody near

## Whether a helicopter can stand at `at`: dry, fairly flat, nothing built there. In an emergency anything dry will do.
static func clear_ground(world: Node, u: Dictionary, at: Vector3, emergency := false) -> bool:
	var y: float = world.height_at(at.x, at.z)
	if y < float(world.map.seaLevel) + 0.4:
		return false
	if emergency:
		return true
	if (world.normal_at(at.x, at.z) as Vector3).y < 0.955:
		return false
	for b in world.buildings:
		if not b.dead and Vector2(b.node.position.x - at.x, b.node.position.z - at.z).length() < float(b.get("footprint", 6.0)) + 4.5:
			return false
	for o in world.units:
		if not o.dead and not is_same(o, u) and not (o.get("fly", false) and not o.get("air_state") in ["field", "settling"]) and Vector2(o.node.position.x - at.x, o.node.position.z - at.z).length() < 6.5:
			return false
	return true

## Hovering idle in the ready state: counts the time and starts down. True once it is coming down.
static func settle(world: Node, u: Dictionary, delta: float) -> bool:
	var busy: bool = u.get("target") != null or u.get("enemy") != null or u.has("patrol") or u.has("payload_order") or u.has("led") or u.has("escort") \
		or u.get("unload_go") != null or u.get("pickup_go") != null or not (u.get("cargo", []) as Array).is_empty() or u.get("board_wait", false)
	if busy or u.get("moving", false):
		u.idle_hover = 0.0
		return false
	u.idle_hover = float(u.get("idle_hover", 0.0)) + delta
	if float(u.idle_hover) < IDLE:
		return false
	u.idle_hover = IDLE - 3.0   # (looks again in three seconds)
	var at: Vector3 = u.node.position
	if clear_ground(world, u, at):
		come_down(u)
		return true
	for ring in [9.0, 16.0, 24.0]:
		for i in range(8):
			var spot: Vector3 = at + Vector3(cos(i * TAU / 8.0), 0, sin(i * TAU / 8.0)) * ring
			if clear_ground(world, u, spot):
				u.target = spot   # it slides over to a better piece of ground, then comes down
				u.idle_hover = IDLE - 1.0
				return false
	return false

static func come_down(u: Dictionary) -> void:
	u.air_state = "settling"
	u.idle_hover = 0.0
	u.egress = null

static func update(world: Node, u: Dictionary, delta: float) -> bool:
	var ground: float = world.height_at(u.node.position.x, u.node.position.z) + 0.08
	var dry: bool = float(u.sortie_left) < float(world.AirOperations.fuel_capacity(u)) * 0.06
	var called: bool = u.get("target") != null or u.get("enemy") != null or u.get("unload_go") != null or u.get("pickup_go") != null or u.has("patrol")
	if called and not dry:
		u.air_state = "takeoff"
		u.takeoff_roll = 0.0
		return true
	u.air_vel = Vector3.ZERO
	u.yaw_rate = 0.0
	if u.air_state == "settling":
		var y: float = u.node.position.y
		y = maxf(ground, y - minf(SINK, 0.9 + (y - ground) * 0.6) * delta)
		u.node.position.y = y
		u.pitch = move_toward(float(u.get("pitch", 0.0)), 0.0, delta)
		u.bank = move_toward(float(u.get("bank", 0.0)), 0.0, delta)
		u.node.basis = Basis(Vector3.UP, u.heading) * Basis(Vector3.RIGHT, float(u.pitch)) * Basis(Vector3.BACK, float(u.bank))
		u.moving = true
		if y <= ground + 0.02:
			u.air_state = "field"
			u.moving = false
			var normal: Vector3 = world.normal_at(u.node.position.x, u.node.position.z)
			var ahead := Basis(Vector3.UP, u.heading) * Vector3.BACK
			var side := normal.cross(ahead).normalized()
			u.node.basis = Basis(side, normal, side.cross(normal).normalized())
		return true
	u.moving = false
	u.field_check = float(u.get("field_check", 0.0)) - delta
	if float(u.field_check) <= 0.0:
		u.field_check = 1.0
		u.supplied_here = supplied(world, u)
	_serve(world, u, RATE if u.get("supplied_here", false) else SLOW, delta)
	return true

## Fuel and arms from a lorry or a heavy-lift helicopter standing beside it.
static func supplied(world: Node, u: Dictionary) -> bool:
	if load("res://scripts/war_tools.gd").near_supply_truck(world, int(u.owner), u.node.position):
		return true
	for o in world.units:
		if o.key == "heavyLift" and not o.dead and int(o.owner) == int(u.owner) and not is_same(o, u) and o.get("air_state") == "field" \
				and world.AirOperations.distance(o.node.position, u.node.position) <= REACH:
			return true
	return false

static func _serve(world: Node, u: Dictionary, rate: float, delta: float) -> void:
	var air = world.AirOperations
	var full: float = air.fuel_capacity(u)
	var short := full - float(u.sortie_left)
	if short > 0.01:
		var give := minf(short, full * rate * delta)
		var price: float = air.Costs.sortie_fuel(u) * give / full
		if air.Costs.can_pay(world, int(u.owner), 0.0, price) and air.Costs.pay(world, int(u.owner), 0.0, price):
			u.sortie_left = float(u.sortie_left) + give
			u.fuel_warned = false
		else:
			air.Costs.blocked(world, u, "aviation fuel")
	if rate > SLOW and int(u.ammo) < int(air.capacity(u)):
		u.rearm_share = float(u.get("rearm_share", 0.0)) + rate * delta * float(air.capacity(u))
		if float(u.rearm_share) >= 1.0:
			u.rearm_share = 0.0
			var s: Dictionary = air.stores(u)
			if int(s.ground) < int(u.load.ground): s.ground = int(s.ground) + 1
			elif int(s.air) < int(u.load.air): s.air = int(s.air) + 1
			s.gun = int(u.load.gun)
			u.ammo = int(s.air) + int(s.ground)

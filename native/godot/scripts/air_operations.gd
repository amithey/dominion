extends RefCounted
## Air bases, fuel, stores and the landing cycle.
##
## Every aircraft flies by its real type's figures (airframes.gd): its speed, how long it stays up and how far out it can fight
## and still come home. Fuel is counted in seconds of loitering: staying up burns one a second, going somewhere burns more by
## the metre, an afterburner more again (Flight.throttle), so that a sortie flown straight out and back ends at the type's real
## combat radius (real_scale.gd), and one flown nearer leaves time over the target.
##
## Stores are counted in firing passes, not single bombs: missiles for other aircraft, missiles and bombs for the ground, and
## a cannon for when those are gone (`stores`; `ammo` is the first two together).
##
## Bases: an airfield (four places on its apron, a runway), a helipad (two pads), a forward base (three places and a short strip
## of matting: helicopters, jump jets and aircraft made for rough strips) and the decks of ships (decks.gd). The cycle:
##   ready     flying its orders
##   returning heading for its base when its weapons or fuel are spent (or when told to land)
##   refuel    on its way to a tanker, or behind it taking fuel (tankers.gd)
##   landing   final approach down to the runway (helicopters and jump jets come down on their slot)
##   rollout   on the runway, braking (on a deck: in the wires)
##   taxi_in   rolling from the runway to its parking slot
##   rearming  parked on its slot while crews refuel and rearm it (service_time)
##   parked    on its slot, ready, waiting for orders (new aircraft start here)
##   taxi_out  rolling from its slot to the end of the runway
##   takeoff   the take-off run and the climb away
##   field     a helicopter standing on open ground, engine stopped (field_strip.gd)
## A base whose slots are all taken accepts no more aircraft, and trains none.

const CAPACITY := {"jet": 4, "bomber": 3, "drone": 6, "helicopter": 8, "gunship": 8, "loiterer": 1, "stealthFighter": 4, "raptor": 4, "raider": 2, "shahed": 1, "sixthGen": 4, "wingman": 99, "akinci": 8, "harop": 1, "superTucano": 4, "interceptorDrone": 1, "jf17": 4, "attackJet": 4, "lightFighter": 3, "scoutHelicopter": 1, "aewc": 1, "ewJet": 3, "maritimePatrol": 4, "carrierJet": 2, "carrierDrone": 2, "heavyLift": 6, "navalHelicopter": 2, "heavyBomberDrone": 99}   # (passes of a nominal aircraft; one that flies by its real type: capacity())
const Costs := preload("res://scripts/war_costs.gd")
const Flight := preload("res://scripts/flight.gd")
const Tankers := preload("res://scripts/tankers.gd")
const Field := preload("res://scripts/field_strip.gd")
const Looks := preload("res://scripts/air_looks.gd")
const RESERVE_SECONDS := 6.0
const APPROACH_SECONDS := 4.0
## Launched from a canister beside the runway, straight into the air: they hold
## no parking slot (and never come back).
const TUBE_LAUNCHED := ["loiterer", "shahed", "wingman", "harop", "interceptorDrone", "heavyBomberDrone"]
const SLOTS := {"airfield": 4, "helipad": 2, "forwardBase": 3}
const Frames := preload("res://scripts/airframes.gd")
const Decks := preload("res://scripts/decks.gd")
const FULL_SERVICE := 12.0     # seconds to refuel and rearm an ordinary fighter from empty
## Where things are on an airfield, in its hex's own space (architecture.airfield draws the same).
const RUNWAY_X := -3.2
const RUNWAY_START := -10.0
const TOUCHDOWN := -6.0
const SLOT_POSITIONS := {
	"airfield": [Vector3(5.6, 0, -7.2), Vector3(5.6, 0, -2.4), Vector3(5.6, 0, 2.4), Vector3(5.6, 0, 7.2)],
	"helipad": [Vector3(-3.5, 0, 0), Vector3(3.5, 0, 0)],
	"forwardBase": [Vector3(3.4, 0, -6.0), Vector3(3.4, 0, 0), Vector3(3.4, 0, 6.0)],
}
## The runway of each base: across (x), where the take-off run starts and where wheels touch (z), and its length.
const RUNWAYS := {"airfield": {"x": RUNWAY_X, "start": RUNWAY_START, "touch": TOUCHDOWN, "stop": 7.0}, "forwardBase": {"x": -3.6, "start": -9.0, "touch": -7.5, "stop": 6.0}}
const TAXI_SECONDS := 2.2
const PARK_HEADING := -2.3   ## aircraft park angled, so their wings clear the next slot

static func initialize(u: Dictionary, world: Node = null) -> void:
	u.ammo = CAPACITY.get(u.key, 0)
	if world != null and (not u.key in TUBE_LAUNCHED or u.key == "wingman"):
		var spec := Frames.of(world, u)
		u.speed = Frames.cruise(spec)
		if u.key != "wingman":
			u.load = Frames.load_of(u.key, spec)
			u.ammo = capacity(u)
			u.flares = flares_of(u)
	u.sortie_left = fuel_capacity(u)
	u.air_state = "ready"
	u.had_base = false
	u.service_left = 0.0
	u.air_base = null
	u.egress = null
	u.slot = -1
	if u.key == "tanker" and framed(u):
		Tankers.fill(u)

## Flies by a real type's figures (all but the drones thrown from a tube and a fighter's wingmen).
static func framed(u: Dictionary) -> bool:
	return u.has("load")

# ---------------------------------------------------------------- stores

static func capacity(u: Dictionary) -> int:
	if not framed(u):
		return int(CAPACITY.get(u.key, 0))
	return int(u.load.air) + int(u.load.ground)

## What hangs under it now: {air, ground, gun}. `ammo` rules: set from outside (a save, a test), the stores follow it.
static func stores(u: Dictionary) -> Dictionary:
	var held = u.get("stores")
	if held != null and int(held.air) + int(held.ground) == int(u.ammo):
		return held
	var full := maxi(capacity(u), 1)
	var air := roundi(float(u.load.air) * float(u.ammo) / full)
	var fresh: bool = held == null and int(u.ammo) >= full
	u.stores = {"air": air, "ground": int(u.ammo) - air, "gun": int(u.load.gun) if fresh or int(u.ammo) > 0 else 0}
	return u.stores

## The store it would use on `enemy`: "air", "ground", "gun", or "" when it has nothing left for it. Attack helicopters keep
## their missiles for armour, buildings and ships, and use the cannon on men and soft vehicles.
static func choose(world: Node, u: Dictionary, enemy: Dictionary) -> String:
	if not framed(u):
		return "ground" if int(u.ammo) > 0 else ""
	var s := stores(u)
	if world.airborne(enemy):
		return "air" if int(s.air) > 0 else ("gun" if int(s.gun) > 0 else ("ground" if int(u.load.air) == 0 and int(s.ground) > 0 else ""))
	if u.key == "gunship" and int(s.gun) > 0 and world.target_class(enemy) in ["infantry", "light"]:
		return "gun"
	if int(s.ground) > 0:
		return "ground"
	return "gun" if int(s.gun) > 0 and world.target_class(enemy) != "naval" else ""

## Anything left to fire at all.
static func armed(u: Dictionary) -> bool:
	return int(u.get("ammo", 0)) > 0 or (framed(u) and int(stores(u).gun) > 0)

static func rearm(u: Dictionary) -> void:
	u.ammo = capacity(u)
	if framed(u):
		u.stores = {"air": int(u.load.air), "ground": int(u.load.ground), "gun": int(u.load.gun)}
		u.flares = flares_of(u)

## Bursts of flares and chaff in its dispensers: unmanned aircraft carry none, big ones and helicopters the most.
static func flares_of(u: Dictionary) -> int:
	if u.key in ["drone", "carrierDrone", "akinci"]:
		return 0
	return 8 if u.key in ROTARY or u.key in Flight.HEAVY else 5

static func is_base(b: Dictionary) -> bool:
	return SLOTS.has(b.key) or is_deck(b)

## A ship aircraft can land on.
static func is_deck(b: Dictionary) -> bool:
	return b.get("naval", false) and Decks.LAYOUT.has(b.key)

static func slots_of(b: Dictionary) -> int:
	return (Decks.LAYOUT[b.key].spots as Array).size() if is_deck(b) else int(SLOTS.get(b.key, 0))

## Helicopters land on helipads, aircraft on airfields: a helicopter does not take a jet's parking slot on the apron.
const ROTARY := ["helicopter", "gunship", "scoutHelicopter", "heavyLift", "navalHelicopter"]

## Comes straight down: a helicopter, or a jump jet anywhere but on a proper runway.
static func vertical(u: Dictionary, b) -> bool:
	return u.key in ROTARY or (b != null and b.key != "airfield" and _is(u, "stovl"))

static func _is(u: Dictionary, word: String) -> bool:
	return u.get("airframe") != null and Frames.has(u.airframe, word)

## The kind of base it can use, whoever owns it and whatever state it is in.
static func fits(u: Dictionary, b: Dictionary) -> bool:
	if u.key in TUBE_LAUNCHED:
		return b.key == "airfield"
	if is_deck(b):
		return Decks.takes(b, u.key in ROTARY, u.get("airframe"))
	match str(b.key):
		"airfield": return not u.key in ROTARY
		"helipad": return u.key in ROTARY
		"forwardBase": return u.key in ROTARY or _is(u, "rough") or _is(u, "stovl")
	return false

static func available(world: Node, u: Dictionary, b: Dictionary) -> bool:
	return not b.dead and b.get("built", true) and b.owner == u.owner and b.get("supplied", true) and not world.disabled(b) and fits(u, b)

## Every place this nation has that takes aircraft: buildings first, then decks.
static func bases(world: Node, owner: int) -> Array:
	var out: Array = world.buildings.filter(func(b): return SLOTS.has(b.key) and not b.dead and int(b.owner) == owner)
	for s in world.units:
		if s.get("naval", false) and not s.dead and int(s.owner) == owner and Decks.LAYOUT.has(s.key):
			out.append(s)
	return out

## The aircraft holding each slot of base `b` (null where free); dead or
## departed holders are cleared.
static func occupants(world: Node, b: Dictionary) -> Array:
	var slots: Array = b.get("air_slots", [])
	var n := slots_of(b)
	if slots.size() != n:
		slots.resize(n)
	for i in range(n):
		var holder = slots[i]
		if holder != null and (holder.dead or not is_same(holder.get("air_base"), b) or int(holder.get("slot", -1)) != i):
			slots[i] = null
	b.air_slots = slots
	return slots

static func free_slot(world: Node, b: Dictionary) -> int:
	var slots := occupants(world, b)
	for i in range(slots.size()):
		if slots[i] == null:
			return i
	return -1

## Aircraft based here plus those queued for training here, against its slots.
static func room(world: Node, b: Dictionary) -> int:
	var slots := occupants(world, b)
	var free := slots.count(null)
	return free if is_deck(b) else free - b.queue.filter(func(k): return not k in TUBE_LAUNCHED).size()

## Takes slot `i` of base `b` for aircraft `u`.
static func assign(world: Node, u: Dictionary, b: Dictionary, i: int) -> void:
	var slots := occupants(world, b)
	slots[i] = u
	u.air_base = b
	u.had_base = true
	u.slot = i

static func release(world: Node, u: Dictionary) -> void:
	var b = u.get("air_base")
	if b != null and int(u.get("slot", -1)) >= 0:
		var slots := occupants(world, b)
		if u.slot < slots.size() and is_same(slots[u.slot], u):
			slots[u.slot] = null
	u.slot = -1

## A world position on base `b` given in its hex's own space (a ship's: in her own, turning with her).
static func on_base(world: Node, b: Dictionary, local: Vector3) -> Vector3:
	if is_deck(b):
		return Decks.point(world, b, local)
	var p: Vector3 = b.node.position + local
	p.y = maxf(world.height_at(p.x, p.z), b.root.position.y) + 1.2   # a raised platform lifts the aircraft with it
	return p

static func slot_point(world: Node, b: Dictionary, i: int) -> Vector3:
	if is_deck(b):
		var spots: Array = Decks.LAYOUT[b.key].spots
		return Decks.point(world, b, spots[i % spots.size()])
	var list: Array = SLOT_POSITIONS.get(b.key, [Vector3.ZERO])
	return on_base(world, b, list[i % list.size()])

static func distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

static func burn_rate(u: Dictionary) -> float:
	if framed(u):
		return 1.0
	return 0.08 if u.key == "wingman" else 0.16

## Fuel by the metre flown, over what staying up costs. For a real type it follows from its combat radius: whatever it takes
## for a sortie flown out to that distance and back, with a few seconds over the target and a reserve, to use the tank up.
static func travel_burn(u: Dictionary) -> float:
	if framed(u):
		if not is_same(u.get("_tb_speed"), u.speed):
			u["_tb_speed"] = u.speed
			var legs := 2.0 * Frames.radius(u.airframe) + 2.0 * _approach(u)
			var spare := fuel_capacity(u) - 26.0 - (legs + _turn(u)) / maxf(float(u.speed), 1.0)
			u["_tb"] = maxf(spare, 4.0) / (legs + _run(u) + _turn(u))
		return u["_tb"]
	return Costs.SORTIE_SECONDS / (11000.0 if u.key == "wingman" else 4200.0)

## Metres of the climb-out, and of the approach.
static func _run(u: Dictionary) -> float:
	return 0.0 if u.key in ROTARY else 45.0 + _turn(u)

## Metres flown in turning right round (a helicopter turns where it is).
static func _turn(u: Dictionary) -> float:
	return 0.0 if u.key in ROTARY else PI * 1.15 * float(u.speed) / float(Flight.class_of(u, true)[0])

static func _approach(u: Dictionary) -> float:
	return 30.0 if u.key in ROTARY else 85.0

static func fuel_per_metre(u: Dictionary) -> float:
	return travel_burn(u) + burn_rate(u) / maxf(float(u.speed), 1.0)

static func fuel_for(u: Dictionary, from: Vector3, to: Vector3) -> float:
	return distance(from, to) * fuel_per_metre(u)

static func fuel_capacity(u: Dictionary) -> float:
	return Frames.endurance(u.airframe) if framed(u) else Costs.SORTIE_SECONDS

static func attack_release_range(u: Dictionary) -> float:
	return 11.0 if u.key in ["bomber", "raider", "heavyBomberDrone"] else float(u.range) * 0.75

static func on_ground(u: Dictionary) -> bool:
	return u.get("air_state") in ["parked", "rearming", "rollout", "taxi_in", "standby"]

static func approach_point(world: Node, u: Dictionary, b: Dictionary) -> Vector3:
	if is_deck(b):
		return Decks.point(world, b, Vector3(0, 0, -30.0 if u.key in ROTARY else -80.0))
	if vertical(u, b):
		return b.node.position + Vector3(0, 0, -30 if u.key in ROTARY else -55)
	var way: Dictionary = RUNWAYS[b.key]
	return on_base(world, b, Vector3(way.x, 0, way.touch - 85.0))

static func turn_fuel(u: Dictionary, from: Vector3, to: Vector3) -> float:
	if u.key in ROTARY or u.key in TUBE_LAUNCHED:
		return 0.0
	var dx := to.x - from.x
	var dz := to.z - from.z
	var len_sq := dx * dx + dz * dz
	if len_sq < 1.0:
		return 0.0
	var inv := 1.0 / sqrt(len_sq)
	var h := float(u.get("heading", 0.0))
	var dot := clampf(sin(h) * (dx * inv) + cos(h) * (dz * inv), -1.0, 1.0)
	var turn_frac := (1.0 - dot) * 0.5
	return turn_frac * (_turn(u) * fuel_per_metre(u) if framed(u) else 2.5 * burn_rate(u) + 25.0 * travel_burn(u))

static func landing_fuel(world: Node, u: Dictionary, from: Vector3, base: Dictionary) -> float:
	var approach := approach_point(world, u, base)
	return turn_fuel(u, from, approach) + fuel_for(u, from, approach) + distance(approach, base.node.position) * travel_burn(u) + APPROACH_SECONDS * burn_rate(u)

static func bingo_fuel(world: Node, u: Dictionary, base = null) -> float:
	var target_base = base if base != null and available(world, u, base) else base_for(world, u, u.node.position, INF)
	if target_base == null:
		return RESERVE_SECONDS * burn_rate(u)
	return landing_fuel(world, u, u.node.position, target_base) + RESERVE_SECONDS * 0.5 * burn_rate(u)

## Keep the assigned slot when reachable. Search alternatives only when needed.
static func base_for(world: Node, u: Dictionary, from := Vector3.INF, fuel := INF) -> Variant:
	if not from.is_finite():
		from = u.node.position
	var held = u.get("air_base")
	if held != null and available(world, u, held) and int(u.get("slot", -1)) >= 0:
		if landing_fuel(world, u, from, held) <= fuel:
			return held
	var best = null
	var best_cost := INF
	for b in bases(world, int(u.owner)):
		if not available(world, u, b):
			continue
		if is_same(held, b) and int(u.get("slot", -1)) >= 0:
			continue
		if room(world, b) <= 0:
			continue
		var cost := landing_fuel(world, u, from, b)
		if cost <= fuel and cost < best_cost:
			best_cost = cost
			best = b
	return best

## The same prediction is used by issued orders and by pursuit in flight.
static func departure_fuel(u: Dictionary) -> float:
	return 8.0 * burn_rate(u) + _run(u) * travel_burn(u)

static func mission_blocked(world: Node, u: Dictionary, point: Vector3, action_seconds := 8.0, release_range := 0.0) -> String:
	return mission(world, u, point, action_seconds, release_range).why

## Can it go there, act, and come home? {why: "" or the reason it cannot, tanker: only by taking fuel on the way}.
static func mission(world: Node, u: Dictionary, point: Vector3, action_seconds := 8.0, release_range := 0.0) -> Dictionary:
	var why := _own_fuel(world, u, point, action_seconds, release_range)
	if why == "" or not framed(u) or not why.begins_with("Beyond"):
		return {"why": why, "tanker": false}
	return {"why": "", "tanker": true} if Tankers.can_support(world, u, point, release_range, action_seconds) else {"why": why, "tanker": false}

static func _own_fuel(world: Node, u: Dictionary, point: Vector3, action_seconds: float, release_range: float) -> String:
	if not u.get("fly", false):
		return ""
	if u.get("ferrying", false) or u.get("air_state") in ["landing", "rollout", "taxi_in"]:
		return "Aircraft is committed to landing or transfer."
	if on_ground(u) and world.get("conditions") != null and world.conditions.grounded(u) != "":
		return world.conditions.grounded(u)
	var from: Vector3 = u.node.position
	var leg := distance(from, point)
	var release := from.lerp(point, maxf(0.0, 1.0 - release_range / maxf(leg, 0.001)))
	var grounded := on_ground(u)
	var fuel := fuel_capacity(u) if grounded else float(u.get("sortie_left", 0.0))
	if grounded and not u.key in TUBE_LAUNCHED and not Costs.can_pay(world, int(u.owner), 0.0, sortie_price(u)):
		return "Not enough aviation fuel for takeoff."
	var outbound := fuel_for(u, from, release) + action_seconds * burn_rate(u) + (departure_fuel(u) if grounded else 0.0)
	if u.key in TUBE_LAUNCHED:
		return "" if outbound <= fuel else "Destination beyond flight range."
	var remaining := fuel - outbound - RESERVE_SECONDS * burn_rate(u)
	var carrier = u.get("carrier")
	if carrier != null and not carrier.dead and is_instance_valid(carrier.get("node")):
		if distance(carrier.node.position, point) > Frames.radius(u.airframe) + 20.0:
			return "Target beyond carrier strike range."
		var deck: Vector3 = load("res://scripts/war_tools.gd").recovery_point(carrier, u, release)
		return "" if fuel_for(u, release, deck) <= remaining else "Not enough fuel to recover aboard."
	# Scenario-spawned aircraft can be directed before a base is established.
	# They still consume fuel and have to land somewhere before it runs out.
	if not u.get("had_base", false) and u.get("air_base") == null and not grounded and not bases(world, int(u.owner)).any(func(b): return available(world, u, b)):
		return "" if outbound + RESERVE_SECONDS * burn_rate(u) <= fuel else "Not enough fuel to reach the destination."
	var past: bool = framed(u) and grounded and u.get("air_base") != null and distance(u.air_base.node.position, release) > Frames.radius(u.airframe) * 1.05
	if not past and base_for(world, u, release, remaining) != null:
		return ""
	if framed(u) and base_for(world, u, u.node.position, INF) != null:
		return "Beyond its combat radius of %d m (%s): move it to a nearer base, or put a tanker up." % [roundi(Frames.radius(u.airframe)), Frames.Scale.text(u.airframe.radius_km)]
	return "No reachable landing slot with enough fuel in reserve."

static func patrol_seconds(world: Node, u: Dictionary, point: Vector3) -> float:
	if u.key in TUBE_LAUNCHED or u.get("carrier") != null or u.get("ferrying", false) or u.air_state in ["landing", "rollout", "taxi_in"]:
		return 0.0
	var grounded := on_ground(u)
	var fuel := fuel_capacity(u) if grounded else float(u.sortie_left)
	fuel -= fuel_for(u, u.node.position, point) + RESERVE_SECONDS * burn_rate(u)
	if grounded:
		fuel -= departure_fuel(u)
	var base = base_for(world, u, point, fuel)
	if base == null:
		return 0.0
	return clampf((fuel - landing_fuel(world, u, point, base)) / burn_rate(u), 0.0, 400.0)

static func action_radius(u: Dictionary) -> float:
	var fuel := fuel_capacity(u) if on_ground(u) else float(u.get("sortie_left", 0.0))
	var usable := fuel - 8.0 * burn_rate(u)
	if u.key in TUBE_LAUNCHED:
		return maxf(0.0, usable / fuel_per_metre(u))
	var base = u.get("carrier")
	if base == null:
		base = u.get("air_base")
	if base == null or base.dead or not is_instance_valid(base.get("node")):
		return 0.0
	var approach_distance := _approach(u)
	usable -= (RESERVE_SECONDS + APPROACH_SECONDS) * burn_rate(u) + (departure_fuel(u) if on_ground(u) else 0.0)
	usable -= (2.0 * approach_distance + _turn(u)) * fuel_per_metre(u)
	var metres := usable / fuel_per_metre(u) - distance(u.node.position, base.node.position)
	return maxf(0.0, metres * 0.5)

static func return_to_base(u: Dictionary) -> void:
	u.air_state = "returning"
	u.stay = true
	u.erase("patrol")
	u.enemy = null
	u.target = null
	u.egress = null

## One firing pass gone, at `enemy`. With nothing left for the work in hand it turns for home.
static func consume(u: Dictionary, used := "") -> void:
	if framed(u):
		var s := stores(u)
		if used == "":
			used = "ground" if int(s.ground) > 0 else ("air" if int(s.air) > 0 else "gun")
		s[used] = maxi(0, int(s[used]) - 1)
		u.ammo = int(s.air) + int(s.ground)
		if u.ammo > 0 or int(s.gun) > 0:
			return
	else:
		u.ammo = maxi(0, int(u.ammo) - 1)
	if u.ammo == 0 and not (str(u.get("key", "")) in ["helicopter", "heavyLift"]):
		u.air_state = "returning"
		u.egress = null

## The player tells aircraft to land at base `b` and stay there.
static func order_land(world: Node, u: Dictionary, b: Dictionary) -> bool:
	if not available(world, u, b) or u.key in TUBE_LAUNCHED or u.get("carrier") != null:
		return false
	var same_base := is_same(u.get("air_base"), b) and int(u.get("slot", -1)) >= 0
	var grounded := on_ground(u)
	if same_base and u.air_state in ["taxi_out", "landing"]:
		return u.air_state == "landing"
	if same_base and grounded:
		u.erase("payload_order")
		u.erase("patrol")
		u.erase("station")
		u.stay = true
		u.target = null
		u.enemy = null
		return true
	var fuel := fuel_capacity(u) if grounded else float(u.sortie_left)
	var reserve := RESERVE_SECONDS * burn_rate(u) + (departure_fuel(u) if grounded else 0.0)
	if landing_fuel(world, u, u.node.position, b) + reserve > fuel:
		return false
	var slot := int(u.slot) if same_base else free_slot(world, b)
	if slot < 0 or (not same_base and room(world, b) <= 0):
		return false
	if grounded:
		var departure = u.get("air_base")
		if departure == null or not available(world, u, departure) or u.air_state != "parked" or not _taxi_out(world, u):
			return false
		u.departure = departure.node.position
		u.from_base = departure
	if not same_base:
		release(world, u)
		assign(world, u, b, slot)
	u.erase("payload_order")
	u.erase("patrol")
	u.erase("station")
	u.stay = true
	u.target = null
	u.enemy = null
	u.egress = null
	u.ferrying = grounded or u.air_state in ["taxi_out", "takeoff"]
	if not u.ferrying:
		return_to_base(u)
	return true

## A new aircraft from `b`'s production line, parked on a free slot.
static func park_new(world: Node, u: Dictionary, b: Dictionary) -> bool:
	if not available(world, u, b):
		return false
	var i := free_slot(world, b)
	if i < 0:
		return false
	assign(world, u, b, i)
	u.air_state = "parked"
	u.stay = true
	var at := slot_point(world, b, i)
	u.node.position = at
	_stand(world, u, b)
	return true

## Standing on its slot: at an angle on an apron (nose toward the taxiway), along the deck of a ship and moving with her.
static func _stand(world: Node, u: Dictionary, b: Dictionary) -> void:
	if is_deck(b):
		u.node.position = slot_point(world, b, u.slot)
		u.heading = wrapf(float(b.heading) + float(Decks.LAYOUT[b.key].get("park", 0.0)), -PI, PI)
		u.node.basis = (b.node.basis as Basis).orthonormalized() * Basis(Vector3.UP, float(Decks.LAYOUT[b.key].get("park", 0.0))) * Basis.from_scale(Vector3.ONE * Decks.scale_on(b))
		return
	u.heading = PARK_HEADING if b.key in RUNWAYS else 0.0
	u.node.basis = Basis(Vector3.UP, u.heading)

## A newly built tube-launched drone sits ready on the pad/canister until ordered out,
## so it does not circle in the air and burn its battery/fuel while idle.
static func standby_new(world: Node, u: Dictionary, b: Dictionary, door: Vector3) -> void:
	var n: int = world.units.filter(func(x): return not x.dead and x.get("air_state") == "standby" and x.owner == u.owner and x.node.position.distance_to(door) < 18.0).size()
	var ang := float(n) * 0.85
	var pos := door + Vector3(cos(ang), 0, sin(ang)) * (2.5 + float(n % 3) * 1.8)
	pos.y = maxf(world.height_at(pos.x, pos.z), float(world.map.seaLevel)) + 0.35
	u.air_state = "standby"
	u.stay = true
	u.air_base = b
	u.node.position = pos
	u.node.basis = Basis(Vector3.UP, u.heading)
	u.moving = false

## True means this update owns movement (landing, service, take-off, standing in a field, taking fuel).
static func update(world: Node, u: Dictionary, delta: float) -> bool:
	if not on_ground(u) and u.air_state != "field" and _burn(world, u, delta):
		return true
	if u.key in TUBE_LAUNCHED:
		return _tube(world, u)
	if u.get("carrier") != null:
		_wing_orders(world, u, delta)
	# Fuel and the way home are worked out twice a second of the aircraft's own flying (not by the world clock, so an
	# aircraft stepped on its own, in a test or a replay, checks as often as one in the game).
	var check_due := false
	if u.air_state in ["ready", "returning", "no base"]:
		u.fuel_check_in = float(u.get("fuel_check_in", 0.0)) - delta
		if float(u.fuel_check_in) <= 0.0:
			check_due = true
			u.fuel_check_in = 0.5
	if u.air_state == "ready" and u.get("carrier") == null:
		_ready_orders(world, u, delta, check_due)
	match str(u.air_state):
		"ready":
			return u.key in ROTARY and Field.settle(world, u, delta)
		"field", "settling":
			return Field.update(world, u, delta)
		"refuel":
			return Tankers.update(world, u, delta)
		"parked":
			u.moving = false
			if u.get("air_base") != null and is_deck(u.air_base) and not u.air_base.dead:
				_stand(world, u, u.air_base)
			if u.key == "tanker" and int(u.owner) > 0:
				Tankers.rival(world, u)
			if (u.target != null or u.enemy != null) and u.get("air_base") != null and available(world, u, u.air_base):
				u.stay = false
				_taxi_out(world, u)
			return true
		"taxi_out":
			return _roll_out(world, u, delta)
		"takeoff":
			return _take_off(world, u, delta)
	if u.air_state == "no base" and not check_due:
		return false
	var base = _home(world, u, check_due)
	if u.air_state in ["standby", "no base"]:
		return u.air_state == "standby"
	if base == null:
		return false
	if on_ground(u) and not available(world, u, base) and u.air_state != "rollout":
		if is_deck(base) and not base.dead:
			_stand(world, u, base)
		return true   # caught on the ground at a base that is cut off or knocked out: it waits
	match str(u.air_state):
		"returning":
			var approach: Vector3 = goal(world, u)
			if distance(u.node.position, approach) >= 18.0:
				return false
			u.air_state = "landing"
			u.landing_start = u.node.position
			u.landing_progress = 0.0
			return _land(world, u, base, delta)
		"landing":
			return _land(world, u, base, delta)
		"rollout":
			return _brake(world, u, base, delta)
		"taxi_in":
			return _taxi_in(world, u, base, delta)
		"rearming":
			u.moving = false
			if is_deck(base):
				_stand(world, u, base)
			u.service_left = maxf(0.0, u.service_left - delta)
			if u.service_left == 0.0:
				rearm(u)
				u.sortie_left = fuel_capacity(u)
				if u.has("offload"):
					Tankers.fill(u)
				if u.get("stay", false) or (u.target == null and u.enemy == null):
					u.air_state = "parked"
				else:
					_taxi_out(world, u)
			return true
	return false

## Fuel for this step. True: it ran dry and is gone.
static func _burn(world: Node, u: Dictionary, delta: float) -> bool:
	var burn := burn_rate(u)
	var position: Vector3 = u.node.position
	var travel := distance(position, u.get("fuel_position", position))
	u.fuel_position = position
	if framed(u):
		burn *= 1.0 + 3.0 * float(u.get("burner", 0.0)) * (0.3 if u.air_state == "takeoff" else 1.0)   # a lit afterburner drinks four times as much
		travel *= _going(world, u)
	u.sortie_left = maxf(0.0, float(u.sortie_left) - delta * burn - travel * travel_burn(u))
	if u.sortie_left > 0.0:
		return false
	# A rival's aircraft heading home is spared a fuel crash, but only while it has a home: one whose
	# nation has lost every airfield, helipad and capital used to circle forever (off the map, out of reach).
	var safe_phase: bool = u.air_state in ["landing", "taxi_out", "takeoff", "settling"] or (int(u.owner) > 0 and u.air_state in ["returning", "no base", "refuel"]
		and world.buildings.any(func(b): return not b.dead and b.built and int(b.owner) == int(u.owner) and (SLOTS.has(b.key) or b.key == "hq")))
	if safe_phase:
		u.sortie_left = 0.5
	elif u.key in ROTARY and Field.clear_ground(world, u, u.node.position, true):
		u.sortie_left = 0.5
		Field.come_down(u)   # out of fuel over land: it is put down where it is, and waits for some to be brought
		if int(u.owner) == 0 and world.hud != null:
			world.hud.notice("%s is down in the field, out of fuel. A supply lorry or a heavy-lift helicopter beside it can refuel it." % world.unit_defs[u.key].name, u.node.position)
	else:
		world.kill(u)
		return true
	return false

## How much of the ground it covers counts as going somewhere: all of it on a leg, a third in a fight (its circling is not
## distance), none on a holding pattern, where only the time counts.
static func _going(world: Node, u: Dictionary) -> float:
	if u.air_state == "refuel" and u.get("tanker") != null and is_instance_valid(u.tanker.get("node")):
		return clampf((distance(u.node.position, u.tanker.node.position) - 60.0) / 60.0, 0.0, 1.0)   # in the tanker's circle only the time counts
	if u.air_state != "ready":
		return 1.0
	if u.get("enemy") != null and not u.enemy.dead and is_instance_valid(u.enemy.get("node")):
		return 0.3 if distance(u.node.position, u.enemy.node.position) < world.reach_of(u, u.enemy) * 1.5 + 35.0 else 1.0
	if u.has("patrol") and bool(u.patrol.on_station):
		return 0.0
	return 1.0 if u.get("target") != null else 0.0

## A drone from a tube: no slot, no way back.
static func _tube(world: Node, u: Dictionary) -> bool:
	if u.get("air_state") == "standby":
		u.moving = false
		if u.target != null or u.enemy != null:
			u.air_state = "ready"
			u.stay = false
			u.fuel_position = u.node.position
			u.node.position.y = maxf(u.node.position.y, world.height_at(u.node.position.x, u.node.position.z) + 2.0)
			return false
		return true
	if int(u.owner) > 0 and (u.enemy == null or u.enemy.dead) and u.target == null:
		var fb = _shelter(world, u)
		if fb != null:
			if distance(u.node.position, fb.root.position) <= 22.0:
				u.sortie_left = fuel_capacity(u)
				standby_new(world, u, fb, fb.root.position + Vector3(8.0, 0.0, 0.0))
				return true
			u.target = fb.root.position
	return false

## A rival's last resort: any airfield, helipad or capital it still holds.
static func _shelter(world: Node, u: Dictionary) -> Variant:
	for b in world.buildings:
		if not b.dead and b.built and int(b.owner) == int(u.owner) and (SLOTS.has(b.key) or b.key == "hq"):
			return b
	return null

## On patrol, idle, low on fuel, its base lost, its target out of reach: what an aircraft under way decides for itself.
static func _ready_orders(world: Node, u: Dictionary, delta: float, check_due: bool) -> void:
	if u.has("patrol"):
		var patrol: Dictionary = u.patrol
		if distance(u.node.position, patrol.point) <= 18.0:
			patrol.on_station = true
		if patrol.on_station:
			patrol.remaining -= delta
			if patrol.remaining <= 0.0:
				return_to_base(u)
				return
	if int(u.owner) > 0 and u.get("enemy") == null and u.get("target") == null and not u.has("patrol") and not u.has("payload_order"):
		u.idle_air = float(u.get("idle_air", 0.0)) + delta
		if float(u.idle_air) >= 5.0:
			u.idle_air = 0.0
			return_to_base(u)
			return
	else:
		u.idle_air = 0.0
	var transport_busy: bool = u.get("unload_go") != null or u.get("pickup_go") != null or not (u.get("cargo", []) as Array).is_empty()
	if transport_busy:
		return
	var target = u.get("enemy")
	if framed(u) and target != null and not target.dead and choose(world, u, target) == "" and float(u.dmg) > 0.0:
		if u.get("had_base", false) or int(u.owner) > 0:
			return_to_base(u)   # nothing left under the wings for this target ("Winchester")
			return
	var assigned = u.get("air_base")
	var base_lost: bool = assigned != null and not available(world, u, assigned)
	var home = assigned if not base_lost else base_for(world, u, u.node.position, INF)
	var need := bingo_fuel(world, u, home)
	var fuel := float(u.get("sortie_left", 0.0))
	var bingo_hit: bool = fuel <= need and fuel <= Tankers.need(world, u, need)
	var mission_hit := false
	if check_due and not bingo_hit and not base_lost:
		var point: Vector3 = target.node.position if target != null and not target.dead else u.get("target", null) if u.get("target") != null else u.node.position
		var release := attack_release_range(u) if target != null else 0.0
		if target != null and u.has("air_range") and is_same(u.get("enemy"), target) and world.airborne(target):
			release = world.reach_of(u, target) * 0.75   # (its air-to-air missiles go farther than what it drops on the ground)
		if u.has("payload_order"):
			release = world.missiles.release_range(u.payload_order.key, u)
		var plan := mission(world, u, point, 4.0, release)
		mission_hit = plan.why != ""
		if plan.tanker and Tankers.divert(world, u):
			return   # it fills up on the way out
	if (bingo_hit or base_lost or mission_hit) and (u.get("had_base", false) or home != null or int(u.owner) > 0):
		if not base_lost and armed(u) and Tankers.divert(world, u):
			return
		return_to_base(u)
		if not u.get("fuel_warned", false) and u.owner == 0 and world.hud != null:
			u.fuel_warned = true
			world.hud.notice("Aircraft returning: bingo fuel reserve reached.", u.node.position)

## The base it is making for, chosen again when it is lost, taken or too far for its fuel.
static func _home(world: Node, u: Dictionary, check_due: bool) -> Variant:
	if u.get("carrier") != null:
		return u.carrier
	var base = u.get("air_base")
	var too_far: bool = check_due and u.air_state == "returning" and base != null and landing_fuel(world, u, u.node.position, base) > float(u.sortie_left)
	if base != null and available(world, u, base) and int(u.get("slot", -1)) >= 0 and not too_far:
		return base
	if on_ground(u) and base != null and not base.dead and base.owner == u.owner:
		return base
	var kept = base if too_far and int(u.get("slot", -1)) >= 0 else null
	release(world, u)
	base = base_for(world, u, u.node.position, float(u.sortie_left))
	if base == null and float(u.sortie_left) > 0.0:
		base = base_for(world, u, u.node.position, float(u.sortie_left) + maxf(2.0, RESERVE_SECONDS * burn_rate(u)))
	if base == null and armed(u) and Tankers.divert(world, u):
		return null
	if base == null and int(u.owner) > 0:
		base = base_for(world, u, u.node.position, INF)
	if base == null and kept != null and room(world, kept) > 0:
		base = kept   # nowhere nearer: it tries for home on what it has
	u.air_base = base
	if base != null:
		assign(world, u, base, free_slot(world, base))
		return_to_base(u)
	elif int(u.owner) > 0:
		# A rival's aircraft with no free slot flies to a friendly base and stands down beside it instead of crashing.
		var fb = _shelter(world, u)
		if fb != null:
			if distance(u.node.position, fb.root.position) <= 28.0:
				u.sortie_left = fuel_capacity(u)
				rearm(u)
				standby_new(world, u, fb, fb.root.position + Vector3(8.0, 0.0, 0.0))
				return null
			u.air_state = "no base"
			u.target = fb.root.position
			u.stay = false
			u.enemy = null
			return null
	elif u.air_state != "no base" and u.owner == 0 and world.hud != null:
		world.hud.notice("Aircraft emergency: no reachable landing slot.", u.node.position)
	u.air_state = "returning" if base != null else "no base"
	u.service_left = 0.0
	return base

## The approach. On a runway it is flown slowing down: it comes in a little above its cruising speed and touches down at half
## of it; the descent is steep at first and flattens near the ground (the flare), with the nose coming up. On a ship it is
## flown without a flare, on to the wires. Helicopters and jump jets come to a stop above their slot and sink on to it.
static func _land(world: Node, u: Dictionary, base: Dictionary, delta: float) -> bool:
	var deck := is_deck(base)
	var straight_down := vertical(u, base)
	var touchdown := _touch_point(world, u, base)
	var way := distance(u.landing_start, touchdown)
	var duration: float = maxf(2.0, way / maxf(u.speed, 1.0)) * 1.25 + ((2.2 if u.key in ROTARY else 4.0) if straight_down else 0.0)
	u.landing_progress = minf(1.0, float(u.landing_progress) + delta / duration)
	var p: float = u.landing_progress
	var along: float
	var y: float
	var pitch: float
	if straight_down:
		var a := clampf(p / 0.68, 0.0, 1.0)
		along = 1.0 - pow(1.0 - a, 1.7)
		var hover: float = touchdown.y + 6.5
		y = lerpf(maxf(u.landing_start.y, hover), hover, smoothstep(0.0, 1.0, a)) if p < 0.68 else lerpf(hover, touchdown.y, smoothstep(0.0, 1.0, (p - 0.68) / 0.32))
		pitch = -0.14 * sin(PI * clampf(p / 0.75, 0.0, 1.0))
		u.hover = clampf((p - 0.3) / 0.3, 0.0, 1.0) if not u.key in ROTARY else 0.0
	else:
		along = 1.4 * p - 0.4 * p * p
		y = lerpf(u.landing_start.y, touchdown.y, p if deck else 1.0 - pow(1.0 - p, 1.6))
		pitch = -0.09 if deck else -0.1 * smoothstep(0.6, 1.0, p) + 0.04 * (1.0 - smoothstep(0.6, 1.0, p))
	var dir: Vector3 = touchdown - u.landing_start
	var course := atan2(dir.x, dir.z)
	if deck:
		course = lerp_angle(course, float(base.heading), smoothstep(0.4, 0.8, p))
	u.heading = lerp_angle(u.heading, course, minf(1, delta * 2.5))
	var at: Vector3 = (u.landing_start as Vector3).lerp(touchdown, along)
	u.air_speed = distance(at, u.node.position) / maxf(delta, 0.001)
	at.y = y if deck else maxf(y, world.height_at(at.x, at.z) + 1.2)
	u.node.position = at
	var size := lerpf(1.0, Decks.scale_on(base), smoothstep(0.55, 1.0, p)) if deck else 1.0
	u.node.basis = Basis(Vector3.UP, u.heading) * Basis(Vector3.RIGHT, pitch) * Basis.from_scale(Vector3.ONE * size)
	u.air_vel = Vector3.ZERO
	u.yaw_rate = 0.0
	u.bank = 0.0
	u.pitch = 0.0
	u.moving = true
	if u.landing_progress >= 1.0:
		u.hover = 0.0
		if straight_down:
			_park(world, u, base)
		else:
			u.air_state = "rollout"
			u.touch_speed = maxf(float(u.speed) * 0.48, 6.0)
			u.taxi_progress = 0.0
			Looks.touchdown(world, u, deck)
	return true

static func _touch_point(world: Node, u: Dictionary, base: Dictionary) -> Vector3:
	if vertical(u, base):
		if int(u.get("slot", -1)) >= 0:
			return slot_point(world, base, u.slot)
		return Decks.lane_point(world, base, 0.42)   # a carrier's own jump jet: on the deck, then below
	if is_deck(base):
		return Decks.lane_point(world, base, 0.0)
	var way: Dictionary = RUNWAYS.get(base.key, RUNWAYS.airfield)
	return on_base(world, base, Vector3(way.x, 0, way.touch))

## Braking on the runway; on a deck, stopped short by the wire.
static func _brake(world: Node, u: Dictionary, base: Dictionary, delta: float) -> bool:
	var deck := is_deck(base)
	var way: Dictionary = RUNWAYS.get(base.key, RUNWAYS.airfield)
	var length: float = Decks.lane_length(base) * 0.34 if deck else float(way.stop) - float(way.touch)
	u.taxi_progress = minf(1.0, float(u.taxi_progress) + delta * float(u.get("touch_speed", 12.0)) / (2.0 * length))
	var p := 1.0 - pow(1.0 - float(u.taxi_progress), 2.0)
	u.air_speed = float(u.get("touch_speed", 12.0)) * (1.0 - float(u.taxi_progress))
	var nose := -0.07 * maxf(0.0, 1.0 - p * 2.5)
	if deck:
		u.node.position = Decks.lane_point(world, base, 0.34 * p)
		u.heading = float(base.heading)
		u.node.basis = (base.node.basis as Basis).orthonormalized() * Basis(Vector3.RIGHT, nose) * Basis.from_scale(Vector3.ONE * Decks.scale_on(base))
	else:
		u.node.position = on_base(world, base, Vector3(way.x, 0, lerpf(way.touch, way.stop, p)))
		u.heading = lerp_angle(u.heading, 0.0, minf(1.0, delta * 6.0))
		u.node.basis = Basis(Vector3.UP, u.heading) * Basis(Vector3.RIGHT, nose)
	u.moving = true
	if u.taxi_progress >= 1.0:
		if u.get("carrier") != null:
			_park(world, u, base)
			return true
		u.air_state = "taxi_in"
		u.taxi_from = u.node.position
		u.taxi_local = _local(base, u.node.position)
		u.taxi_progress = 0.0
	return true

static func _local(base: Dictionary, at: Vector3) -> Vector3:
	return (base.node.global_transform as Transform3D).orthonormalized().affine_inverse() * at if is_deck(base) else at - base.node.position

## Where a taxiing aircraft set out from; on a ship that place moves.
static func _set_out(world: Node, u: Dictionary, base) -> Vector3:
	return on_base(world, base, u.taxi_local) if base != null and is_deck(base) and u.has("taxi_local") else u.taxi_from

static func _taxi(world: Node, u: Dictionary, base, from: Vector3, to: Vector3, seconds: float, delta: float) -> bool:
	u.taxi_progress = minf(1.0, float(u.taxi_progress) + delta / seconds)
	var dir := to - from
	if dir.length() > 0.1:
		u.heading = lerp_angle(u.heading, atan2(dir.x, dir.z), minf(1, delta * 4.0))
	u.node.position = from.lerp(to, u.taxi_progress)
	u.node.basis = Basis(Vector3.UP, u.heading) * Basis.from_scale(Vector3.ONE * (Decks.scale_on(base) if base != null and is_deck(base) else 1.0))
	u.moving = true
	return u.taxi_progress >= 1.0

static func _taxi_in(world: Node, u: Dictionary, base: Dictionary, delta: float) -> bool:
	if _taxi(world, u, base, _set_out(world, u, base), slot_point(world, base, u.slot), TAXI_SECONDS, delta):
		_park(world, u, base)
	return true

## Out to the end of the runway. A helicopter goes up from where it stands.
static func _roll_out(world: Node, u: Dictionary, delta: float) -> bool:
	var base = _origin(world, u)
	if base != null and not u.key in ROTARY and (RUNWAYS.has(base.key) or is_deck(base)):
		var to := Decks.lane_point(world, base, _deck_start(u, base)) if is_deck(base) else on_base(world, base, Vector3(RUNWAYS[base.key].x, 0, RUNWAYS[base.key].start))
		if not _taxi(world, u, base, _set_out(world, u, base), to, TAXI_SECONDS, delta):
			return true
	u.air_state = "takeoff"
	u.takeoff_roll = 0.0
	u.air_speed = 0.0
	return true

## The base it is leaving: not the one it is bound for, when it is moving from one to another.
static func _origin(world: Node, u: Dictionary) -> Variant:
	if u.get("carrier") != null:
		return u.carrier
	var from = u.get("from_base") if u.get("ferrying", false) else u.get("air_base")
	if from == null and u.has("departure"):
		for b in bases(world, int(u.owner)):   # (just loaded from a save)
			if distance(b.node.position, u.departure) < 1.0:
				u.from_base = b
				return b
	return from if from != null and not from.dead and is_instance_valid(from.get("node")) else null

## Where on the flight deck its run begins (0 the stern end of the lane, 1 the bow): a catapult's stroke or a jump jet's run.
static func _deck_start(u: Dictionary, _base: Dictionary) -> float:
	return 0.42 if not _is(u, "ski") or _is(u, "stovl") else 0.3

## A rolling take-off: it turns on to the runway, gathers speed over the run its type needs, lifts its nose and climbs away. From
## a carrier the run is the catapult's stroke or the length of the deck to the ski-jump. A helicopter lifts off gently, dips its
## nose and climbs faster once clear of the ground.
static func _take_off(world: Node, u: Dictionary, delta: float) -> bool:
	var base = _origin(world, u)
	var sea := float(world.map.seaLevel)
	var next: Vector3
	var pitch := 0.0
	var deck: bool = base != null and is_deck(base)
	var size := move_toward(float((u.node.basis as Basis).get_scale().x), 1.0, delta * 0.45)
	var roll: float = float(u.get("takeoff_roll", 0.0))
	if u.key in ROTARY:
		var lifted: float = u.node.position.y - maxf(world.height_at(u.node.position.x, u.node.position.z), sea)
		next = u.node.position + Vector3.UP * delta * lerpf(2.2, 6.0, clampf(lifted / 5.0, 0.0, 1.0))
		if deck and roll < 1.0:
			next.x = slot_point(world, base, maxi(0, u.slot)).x
			next.z = slot_point(world, base, maxi(0, u.slot)).z
		u.takeoff_roll = roll + delta * 0.8
	else:
		var lift_speed := float(u.speed) * 0.62
		var run := Frames.take_off_run(u.airframe) if framed(u) else 14.0
		var lane := 0.0
		var from := 0.0
		if deck:
			from = _deck_start(u, base)
			lane = Decks.lane_length(base) * (1.0 - from)
			run = lane
		elif base != null and base.key == "forwardBase":
			run = minf(run, 15.0)
		var v: float = maxf(float(u.get("air_speed", 0.0)), 1.5)
		var ground: bool = roll < run
		var pull := lift_speed * lift_speed / (2.0 * run) if ground else Flight.thrust(u, true)
		v = minf(v + pull * delta, float(u.speed) * 1.05)
		u.air_speed = v
		roll += v * delta
		u.takeoff_roll = roll
		u.burner = 1.0 if _is(u, "ab") else 0.0
		if ground:
			if deck:
				var share := from + (1.0 - from) * minf(roll / lane, 1.0)
				next = Decks.lane_point(world, base, share)
				u.heading = float(base.heading)
				pitch = Decks.slope(world, base, share)
				size = Decks.scale_on(base)
				Looks.catapult(world, u, base)
			else:
				u.heading = lerp_angle(u.heading, 0.0, minf(1.0, delta * 5.0))
				next = u.node.position + Basis(Vector3.UP, u.heading) * Vector3.BACK * v * delta
				next.y = u.node.position.y if base != null and base.key in RUNWAYS else 0.0
				pitch = 0.12 * smoothstep(run * 0.75, run, roll)
			u.climb = 0.0
		else:
			u.climb = move_toward(float(u.get("climb", 0.0)), 6.0 + 4.0 * clampf(Flight.thrust(u, true) / 8.0, 0.0, 1.0), delta * 9.0)
			next = u.node.position + Basis(Vector3.UP, u.heading) * Vector3.BACK * v * delta + Vector3.UP * float(u.climb) * delta
			pitch = clampf(atan2(float(u.climb), v) + 0.05, 0.0, 0.42)
	var floor_y: float = maxf(world.height_at(next.x, next.z), sea)
	next.y = maxf(next.y, floor_y + (0.08 if u.key in ROTARY else (0.4 if deck else 1.2)))
	u.node.position = next
	u.node.basis = Basis(Vector3.UP, u.heading) * Basis(Vector3.RIGHT, -pitch) * Basis.from_scale(Vector3.ONE * size)
	u.pitch = -pitch
	u.moving = true
	if next.y >= floor_y + (float(u.altitude) if u.key in ROTARY else minf(9.0, float(u.altitude))):   # clear of the ground: the rest of the climb is flown on course
		u.air_state = "returning" if u.get("ferrying", false) else "ready"
		u.ferrying = false
		u.erase("departure")
		u.erase("from_base")
		u.orbit = u.node.position
		u.alt_y = next.y
		u.alt_v = float(u.get("climb", 0.0))
		u.alt_t = world.game_time
		u.alt_set = next.y
		u.fuel_position = next
	return true

## A carrier's own aircraft: strike what the ship was given, come back when it is dead, out of reach, or the bombs are gone.
static func _wing_orders(world: Node, u: Dictionary, delta: float) -> void:
	var carrier = u.carrier
	if carrier.dead or carrier.owner != u.owner or not is_instance_valid(carrier.get("node")):
		u.carrier = null
		u.had_base = true
		if u.air_state in ["rollout", "taxi_in", "rearming", "parked"]:
			world.kill(u)   # on her deck when she went
		else:
			u.air_state = "returning"
		return
	if u.air_state != "ready":
		if u.air_state != "takeoff":
			u.enemy = null
			u.target = null
		return
	var enemy = u.get("enemy")
	var alive: bool = enemy != null and not enemy.dead and is_instance_valid(enemy.get("node"))
	var point: Vector3 = enemy.node.position if alive else (u.get("target") if u.get("target") != null else u.node.position)
	if not alive and u.get("target") == null:
		u.idle_air = float(u.get("idle_air", 0.0)) + delta
	else:
		u.idle_air = 0.0
	if not armed(u) or (alive and choose(world, u, enemy) == "") or float(u.idle_air) > 4.0 or mission_blocked(world, u, point, 4.0, float(u.range) * 0.75) != "":
		u.air_state = "returning"
		u.egress = null

## Down and stopped: the ground crew starts work (a carrier's own aircraft goes below).
static func _park(world: Node, u: Dictionary, base: Dictionary) -> void:
	if u.get("carrier") != null:
		load("res://scripts/war_tools.gd")._recover(world, u.carrier, u)
		return
	var empty := 1.0 - clampf(float(u.sortie_left) / maxf(fuel_capacity(u), 1.0), 0.0, 1.0)
	u.fuel_due = clampf(empty, 0.1, 1.0)
	u.service_left = service_time(u, base, empty)
	if base.key == "forwardBase" and not base.get("by_road", true) and not Field.supplied(world, u):
		u.service_left *= 1.6   # no road to it and no supply lorry beside it: by hand, out of what was flown in
	u.air_state = "rearming"
	u.moving = false
	u.air_speed = 0.0
	u.burner = 0.0
	_stand(world, u, base)

## Seconds to refuel and rearm: the longer of the two jobs. Big aircraft take longer; those made to be turned round by a few men
## at a roadside (Gripen) and helicopters less; a forward base has fewer hands than an airfield, except for helicopters, which it
## is made for (they are refuelled with the rotors turning).
static func service_time(u: Dictionary, base: Dictionary, empty: float) -> float:
	var full := maxi(capacity(u), 1)
	var work := maxf(1.0 - float(u.ammo) / full, empty * 0.8)
	var pace := 1.0
	if framed(u):
		if float(u.airframe.payload_t) > 11.0 and not u.key in ROTARY or u.key in ["aewc", "maritimePatrol", "tanker"]:
			pace = 1.8
		elif _is(u, "rough") or u.key in ROTARY:
			pace = 0.7
	if base.key == "forwardBase":
		pace *= 0.8 if u.key in ROTARY else 1.4
	elif is_deck(base):
		pace *= 1.2
	return maxf(0.5, FULL_SERVICE * pace * work)

## Oil for the fuel it takes on (war_costs.gd prices a full tank).
static func sortie_price(u: Dictionary) -> float:
	return Costs.sortie_fuel(u) * float(u.get("fuel_due", 1.0))

static func _taxi_out(world: Node, u: Dictionary) -> bool:
	if world.get("conditions") != null and world.conditions.grounded(u) != "":
		return false   # the storm has to pass; the order stands
	if not Costs.pay(world, int(u.owner), 0.0, sortie_price(u)):
		Costs.blocked(world, u, "aviation fuel")
		return false
	u.fuel_due = 1.0
	u.sortie_left = fuel_capacity(u)
	u.fuel_position = u.node.position
	u.fuel_warned = false
	u.operating_shortage = ""
	u.air_state = "taxi_out"
	u.taxi_from = u.node.position
	if u.get("air_base") != null:
		u.taxi_local = _local(u.air_base, u.node.position)
	u.taxi_progress = 0.0
	return true

## Where an aircraft that is not flying its orders steers for: the start of its approach, or its place behind the tanker.
static func goal(world: Node, u: Dictionary) -> Variant:
	if u.air_state == "refuel":
		return Tankers.meet(world, u)
	var base = u.get("carrier") if u.get("carrier") != null else u.get("air_base")
	return approach_point(world, u, base) if base != null else null

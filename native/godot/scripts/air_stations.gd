extends RefCounted
## Standing air patrols (native/FOURTEEN-2027-01.md, 5): a place in the sky that is never left empty.
##
## Aircraft sent to patrol a place go on with it until they are told otherwise. Of those on the ground half take off, the rest stand
## by; who runs low on fuel goes home, and another is already on its way to take his place. On station they go after the enemy they
## meet (each what it is made for), and come back. Any other order takes an aircraft off the station, and End patrol all that are chosen.
##
## In the unit: station = {id, point}. `patrol` is the one sortie that is being flown now (air_operations.gd).

const Ops := preload("res://scripts/air_operations.gd")
const Tactics := preload("res://scripts/tactics.gd")
const TICK := 0.5
const GUARD := 75.0             # metres round the place in which an enemy is met
const ROLL := 14.0              # seconds from a parking place into the air

var w: Node
var _t := 0.0
var _serial := 0

func _init(world: Node) -> void:
	w = world

## `list` keeps the sky over `point` from now on. How many take part.
func order(list: Array, point: Vector3) -> Dictionary:
	_serial += 1
	var out := {"all": 0, "now": 0, "why": ""}
	var waiting := []
	for u in list:
		if not can(u): continue
		if u.air_state != "rearming" and Ops.patrol_seconds(w, u, point) < 3.0 and Ops.on_ground(u):
			continue   # out of its reach even with full tanks
		w._cancel_airlift_order(u)
		for k in ["payload_order", "ground_attack", "patrol", "escort"]: u.erase(k)
		u.station = {"id": _serial, "point": point}
		u.enemy = null
		u.target = null
		u.egress = null
		u.attack_move = false
		out.all += 1
		if Ops.on_ground(u): waiting.append(u)
		elif fly(u): out.now += 1
	for u in waiting:
		if out.now >= wanted(out.all): break
		if u.air_state == "parked" and fly(u): out.now += 1
		elif out.why == "": out.why = blocked(u)
	return out

static func can(u: Dictionary) -> bool:
	return not u.dead and u.get("fly", false) and not u.key in Ops.TUBE_LAUNCHED and u.get("carrier") == null

## How many of `n` are in the air at once.
static func wanted(n: int) -> int: return ceili(n / 2.0)

func blocked(u: Dictionary) -> String:
	return w.conditions.grounded(u) if w.get("conditions") != null else ""

## Sends `u` on a sortie to its station.
func fly(u: Dictionary) -> bool:
	var point: Vector3 = u.station.point
	var seconds := Ops.patrol_seconds(w, u, point)
	if seconds < 3.0 or blocked(u) != "" and Ops.on_ground(u) or Ops.mission_blocked(w, u, point, 3.0) != "": return false
	if u.air_state in ["returning", "no base"]: u.air_state = "ready"
	u.patrol = {"point": point, "remaining": seconds, "on_station": false}
	u.target = point
	u.order_goal = point
	u.stay = false
	return true

func update(delta: float) -> void:
	_t += delta
	if _t < TICK: return
	_t = 0.0
	var groups := {}
	for u in w.units:
		if not u.has("station"): continue
		if u.dead:
			u.erase("station")
			continue
		var id := "%d:%d" % [int(u.owner), int(u.station.id)]
		if not groups.has(id): groups[id] = []
		groups[id].append(u)
	for id in groups: _keep(groups[id])

func _keep(men: Array) -> void:
	var there := 0
	for u in men:
		if u.has("payload_order"):
			there += 1   # carrying a missile to its target first
			continue
		if u.air_state == "ready" and not u.has("patrol"):
			if u.get("enemy") != null and not u.enemy.dead:
				there += 1   # after an intruder
				continue
			if u.get("target") == null: fly(u)
		if not u.has("patrol"): continue
		if bool(u.patrol.on_station): _meet(u)
		# One that is nearly done no longer counts: its relief has to start before it leaves.
		if float(u.get("patrol", {}).get("remaining", 999.0)) > _way(men, u.station.point) or not u.has("patrol"): there += 1
	for u in men:
		if there >= wanted(men.size()): return
		if u.air_state == "parked" and not u.has("patrol") and fly(u): there += 1

## How long the next one needs to get there.
func _way(men: Array, point: Vector3) -> float:
	for u in men:
		if u.air_state == "parked": return ROLL + Ops.distance(u.node.position, point) / maxf(float(u.get("air_speed", u.speed)), 1.0)
	return 0.0

## On station: the enemy it can fight is its business.
func _meet(u: Dictionary) -> void:
	if float(u.dmg) <= 0.0 or not Ops.armed(u): return
	var foe = Tactics.pick_target(w, u, GUARD)
	if foe == null or Ops.distance(foe.node.position, u.station.point) > GUARD * 1.5: return
	if Ops.framed(u) and Ops.choose(w, u, foe) == "": return
	u.erase("patrol")
	u.target = null
	u.enemy = foe

func end(list: Array) -> int:
	var n := 0
	for u in list:
		if not u.has("station"): continue
		u.erase("station")
		n += 1
		if u.has("patrol"):
			if Ops.on_ground(u): u.erase("patrol")
			else: Ops.return_to_base(u)
	return n

## For the card of the units chosen.
func line(list: Array) -> String:
	var men := list.filter(func(u): return u.has("station") and not u.dead)
	if men.is_empty(): return ""
	var on := men.filter(func(u): return u.has("patrol") and bool(u.patrol.on_station) or u.air_state == "ready" and u.get("enemy") != null).size()
	var way := men.filter(func(u): return u.has("patrol") and not bool(u.patrol.on_station)).size()
	return "Standing patrol: %d on station, %d on the way, %d standing by" % [on, way, men.size() - on - way]

func capture() -> Dictionary: return {"serial": _serial}
func restore(data: Dictionary) -> void: _serial = int(data.get("serial", 0))

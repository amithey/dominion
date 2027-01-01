extends RefCounted
## A town falls to troops who were told to take it, never to troops who happen to stand there.
##
## Yours carry the order on them: u.taking, the key of the town (towns.key_of). "Take town" gives it, and so do the other
## orders whose whole point is a town: a division's Attack on it, an operational zone laid over its hall, the march on a
## capital from the world map. It lasts until the town is theirs, the war ends, or they are sent away or told to hold.
## Everybody else's troops take the town they were sent to: where their last order led is their aim.
##
## Only a war takes a town (`at_war`): not peace, not a ninety-second clash, not a military operation. Towns, their blocks
## (town_blocks.gd), the town's land (territory.gd) and its province (towns._hold_provinces) all ask `wants`.

const AIM := 16.0              # metres past the edge of the centre that still mean the town
const FOUND := 60.0            # how far from its hall a click on bare ground means a town
const OFFER := 300.0           # the button shows to troops this near to an enemy town
const OFFER_PEACE := 110.0     # and this near to one of a country you are not fighting
const REMIND := 90.0           # seconds between two reminders that troops before a town have no order

var w: Node
var towns: RefCounted
var _told := {}                # town key -> game time of the last reminder

func _init(world: Node, of: RefCounted) -> void:
	w = world
	towns = of

static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

static func centre_of(hall: Dictionary) -> float:
	return 28.0 + float(hall.footprint) * 0.3      # towns.CENTRE

func at_war(a: int, b: int) -> bool:
	if not w.hostile(a, b): return false
	if w.diplomacy == null or w.ai == null or w.ai.nations.is_empty() or w.diplomacy.at_war(a, b): return true
	return not (w.engagement != null and w.engagement.active(a, b))

## Whether `u` is here to take the town of `hall`.
func wants(u: Dictionary, hall: Dictionary) -> bool:
	if int(u.owner) == 0: return str(u.get("taking", "")) == towns.key_of(hall)
	var at: Vector3 = hall.root.position
	if sent_to(u, at, centre_of(hall) + AIM): return true
	var d: Dictionary = w.divisions.division_of(u) if w.divisions != null else {}
	return not d.is_empty() and str(d.order) == "attack" and d.goal is Vector3 and _flat(d.goal, at) <= FOUND

func sent_to(u: Dictionary, at: Vector3, radius: float) -> bool:
	var goal = u.get("order_goal")
	if goal is Vector3 and _flat(goal, at) <= radius: return true
	var foe = u.get("enemy")
	return foe is Dictionary and foe.get("is_building", false) and is_instance_valid(foe.get("node")) and _flat(foe.node.position, at) <= radius

## Whether `u` is here to take this block of the town of `hall` (or of none).
func wants_block(u: Dictionary, b: Dictionary, hall) -> bool:
	if hall != null and wants(u, hall): return true
	return int(u.owner) != 0 and sent_to(u, b.root.position, 17.0 + AIM)

# ---------------------------------------------------------------- giving it

func _able(list: Array) -> Array:
	return list.filter(func(u): return towns._fights(u) and not u.get("stowed", false) and not u.has("convoy") and not (w.drills != null and w.drills.deaf(u)))

## Marks troops already on their way: the order that sent them was about this town.
func mark(list: Array, hall) -> void:
	if hall == null: return
	for u in list:
		if towns._fights(u) and int(u.owner) != int(hall.owner): u.taking = towns.key_of(hall)

## The town whose hall stands within `reach` of `at`, not held by `owner`, or null.
func town_at(at: Vector3, owner := 0, reach := FOUND):
	var best = null
	for b in towns.halls():
		if int(b.owner) == owner: continue
		var d := _flat(b.root.position, at)
		if d <= reach:
			reach = d
			best = b
	return best

## The foreign town a click means: that of the building under it, else the one whose hall is near. Only what you can see.
func pointed(screen: Vector2):
	var b = w.struck_building(screen)
	var hall = null
	if b != null and int(b.owner) != 0 and (w.fog == null or w.fog.shows(b)): hall = towns.town_of(b)
	if hall == null or not hall.key in towns.HALLS or hall.dead:
		var at = w.ground_point(screen)
		hall = town_at(at) if at != null else null
	return hall if hall != null and (w.fog == null or w.fog.shows(hall)) else null

## "Take town": straight away in a war, after a word with the cabinet otherwise.
func request(list: Array, hall) -> void:
	var men := _able(list)
	if hall == null:
		w.hud.notice("There is no foreign town there.")
		return
	if men.is_empty():
		w.hud.notice("Select troops on the ground: aircraft and ships cannot hold a town.")
		return
	var go := func():
		if not hall.dead and int(hall.owner) != 0:
			var left := men.filter(func(u): return not u.dead)
			w.passage.check_order(left, hall.root.position, func(): take(left, hall))
	if at_war(0, int(hall.owner)):
		go.call()
		return
	var id := int(hall.owner)
	w.hud.choose("TAKE %s" % str(towns.name_of(hall)).to_upper(), "%s belongs to %s, and you are not at war. Only a war takes a town." % [towns.name_of(hall), w.diplomacy.name_of(id)], [
		["Declare war and take it", "bad", func():
			w.engagement.begin(id, "war")
			if at_war(0, id): go.call()],
		["Cancel", "", func(): pass]])

## They march on the town in one body, spread round its hall and hold it until it falls. How many were sent.
func take(list: Array, hall: Dictionary) -> int:
	var men := _able(list)
	if men.is_empty(): return 0
	var at: Vector3 = hall.root.position
	w.order_move(men, at, true)
	var from: Vector3 = men[0].node.position - at
	var ring := (28.0 * 0.6 + float(hall.footprint) * 0.3) * 0.8
	var n := 0
	for u in men:
		if u.target == null: continue
		var a := atan2(from.z, from.x) + TAU * n / men.size()
		u.target = w.divisions._ground(at + Vector3(cos(a), 0, sin(a)) * ring * (1.0 if n % 2 == 0 else 0.72))
		u.taking = towns.key_of(hall)
		n += 1
	if n > 0 and int(men[0].owner) == 0:
		w.hud.notice("%d sent to take %s. They hold its centre until it falls." % [n, towns.name_of(hall)], at)
	return n

# ---------------------------------------------------------------- losing it

func hall_of(u: Dictionary):
	for b in towns.halls():
		if towns.key_of(b) == str(u.get("taking", "")): return b
	return null

## A new march (world.order_move): one within the centre, or a stage of a drill, belongs to the taking; any other ends it.
func moved(u: Dictionary, to: Vector3) -> void:
	if not u.has("taking"): return
	var hall = hall_of(u)
	var drilled: bool = w.drills != null and w.drills._issuing
	if hall == null or _flat(to, hall.root.position) > (90.0 if drilled else centre_of(hall)): u.erase("taking")

## Firing at somebody (world.order_attack): at the town's defenders it belongs to the taking.
func aimed(u: Dictionary, at: Vector3) -> void:
	if not u.has("taking"): return
	var hall = hall_of(u)
	if hall == null or _flat(at, hall.root.position) > 90.0: u.erase("taking")

## Every two seconds: an order whose town is gone, taken or at peace with you is over.
func tidy() -> void:
	var live := {}
	for b in towns.halls(): live[towns.key_of(b)] = b
	for u in w.units:
		if not u.has("taking"): continue
		var b = live.get(u.taking)
		if b == null or not at_war(int(u.owner), int(b.owner)): u.erase("taking")

## Your troops stand alone in an enemy's centre without the order: said once in a while, or they would wait for ever.
func remind(hall: Dictionary) -> void:
	var k: String = towns.key_of(hall)
	if float(_told.get(k, -999.0)) + REMIND > w.game_time: return
	_told[k] = w.game_time
	w.hud.notice("Your troops stand in %s and take nothing without an order. To capture it, select them and press Take town." % towns.name_of(hall), hall.root.position)

func offered(list: Array) -> bool:
	if list.is_empty() or not towns.enabled(): return false
	var at: Vector3 = list[0].node.position
	return towns.halls().any(func(b): return int(b.owner) != 0 and _flat(b.root.position, at) < (OFFER if at_war(0, int(b.owner)) else OFFER_PEACE) and (w.fog == null or w.fog.shows(b)) and not w.diplomacy.allied(0, int(b.owner)))

# ---------------------------------------------------------------- the land round a town

## The enemy town whose land `cell` is, or null: {cell: hall} is made once a tick by `lands`.
func lands() -> Dictionary:
	var out := {}
	var t: Node = w.territory
	for b in towns.halls():
		var c: Vector2i = t.hex_at(b.root.position)
		var reach := int(b.get("rings_now", 2))
		for dq in range(-reach, reach + 1):
			for dr in range(maxi(-reach, -dq - reach), mini(reach, -dq + reach) + 1):
				var i: int = t.index_of(c + Vector2i(dq, dr))
				if i >= 0 and t.owner_of[i] == int(b.owner): out[i] = b
	return out

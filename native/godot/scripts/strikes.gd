extends RefCounted
## A strike in one step: you choose the weapon and the target, and the staff see to the rest (RANGES-2026-12-29.md).
## Whatever launcher has the weapon ready and reaches the target fires it. A warhead that lies in a store is taken to a
## launcher that reaches the target and leaves as soon as it is there; an aircraft that is rearming goes when it is ready.
## Until then the strike stands in `orders`, on the strip at the top of the screen, and can be called off.
## missiles.gd owns the one there is (missiles.strikes); only the player gives orders here.

const Firepower := preload("res://scripts/firepower.gd")
const Data := preload("res://scripts/missile_data.gd")
const Air := preload("res://scripts/air_operations.gd")
const PATIENCE := 240.0       # seconds a strike waits for its launcher before it is given up
const LOOK := 8               # launchers of one kind that are asked whether they reach (the nearest ones)
const EVERY := 0.5

var ms: Node
var w: Node
var orders: Array = []        # {id, key, target, left, until, foes, place}
var _next := 1
var _tick := 0.0

func _init(missiles: Node) -> void:
	ms = missiles
	w = missiles.world

# ---------------------------------------------------------------- what can be done

## How many of `key` you have, wherever they are.
func stored(key: String) -> int:
	return maxi(0, ms.total_for(key) - int(ms.unassigned.get(key, 0))) if ms.local_weapon(key) else ms.pooled_available(key) + ms.total_for(key) - int(ms.stock.get(key, 0))

## Why `launcher` cannot send `key` to `target` ("": it can). No target: whether it could fire at all.
func _short(key: String, launcher: Dictionary, target) -> String:
	if target == null: return ""
	if launcher.get("fly", false): return Air.mission_blocked(w, launcher, target, 4.0, ms.release_range(key, launcher))
	return "" if ms.in_reach(key, launcher, target) else "out of range"

func _nearest(list: Array, target) -> Array:
	if target != null:
		list.sort_custom(func(a, b): return a.node.position.distance_squared_to(target) < b.node.position.distance_squared_to(target))
	return list

## What a strike with `key` on `target` would take (null: on anything).
##   now     rounds that leave at once         from    the launcher that would fire first
##   later   rounds that first go to a launcher   wait   seconds until the first of those is there
##   why     what stands in the way, when nothing can be fired;  far: only the distance does
func plan(key: String, target = null, source = null) -> Dictionary:
	var out := {"now": 0, "later": 0, "wait": 0.0, "from": null, "why": "", "far": false}
	out.why = ms.locked(key)
	if out.why != "": return out
	var have := stored(key)
	if have <= 0:
		out.why = "None in store."
		return out
	if target != null:
		out.why = ms._target_blocked(key, target)
		if out.why != "": return out
	var local: bool = ms.local_weapon(key)
	var pool: int = 0 if local else ms.pooled_available(key)   # (the shared reserve: any launcher draws on it)
	var drawn := false
	var ready: Array = _nearest(ms.ready_platforms(key).filter(func(p): return source == null or is_same(p, source)), target)
	var short := ""
	var asked := 0
	for p in ready:
		asked += 1
		if asked > LOOK: break
		var no := _short(key, p, target)
		if no != "":
			if short == "": short = no
			continue
		if out.from == null: out.from = p
		out.now += ms.local_count(p, key)
		if pool > 0 and not drawn:
			out.now += 1 if p.get("fly", false) else pool
			drawn = not p.get("fly", false)
	out.now = mini(out.now, have)
	if source == null and out.now < have:
		if local or have > pool:
			for job in ms.transfers:
				if job.owner == 0 and job.key == key and ms._alive(job.destination) and _fires(key, job.destination) and _short(key, job.destination, target) == "":
					out.later += int(job.count)
					out.wait = float(job.remaining) if out.wait <= 0.0 else minf(out.wait, float(job.remaining))
					if out.from == null: out.from = job.destination
			var moves := _moves(key, target)
			for m in moves:
				out.later += int(m.room)
				out.wait = float(m.wait) if out.wait <= 0.0 else minf(out.wait, float(m.wait))
				if out.from == null: out.from = m.to
		if pool > 0:
			for p in _busy(key, target):
				out.later += 1
				out.wait = maxf(out.wait, 15.0)
				if out.from == null: out.from = p
		out.later = mini(out.later, have - out.now)
	if out.now + out.later <= 0:
		if short == "out of range" or short == "" and target != null and _all(key).any(func(p): return not p.get("fly", false) and not ms.in_reach(key, p, target)):
			out.far = true
			var near = _nearest(_all(key).filter(func(p): return not p.get("fly", false)), target)[0]
			out.why = "Too far: the target is %s from your nearest launcher and it reaches %s." % [Data.Scale.text(Data.Scale.km(Air.distance(near.node.position, target))), Data.Scale.text(Data.missile_km(w, 0, key))]
		elif short != "":
			out.why = short
		else:
			out.why = _no_launcher(key)
	return out

## Every launcher of the kind, ready or not.
func _all(key: String) -> Array:
	return ms._other_platforms_for(key, 0, true) if key != "antiShip" else ms.platforms_for(key, 0)

func _fires(key: String, launcher: Dictionary) -> bool:
	return _all(key).any(func(p): return is_same(p, launcher))

## Aircraft that carry the weapon but are rearming, landing or on another errand.
func _busy(key: String, target) -> Array:
	var ready: Array = ms.ready_platforms(key)
	return _all(key).filter(func(p): return p.get("fly", false) and not p.has("payload_order") and not ready.any(func(r): return is_same(r, p)) \
		and (target == null or Air.distance(p.node.position, target) <= Air.Frames.radius(p.airframe) + Data.reach(w, 0, key)))

func _no_launcher(key: String) -> String:
	var all := _all(key)
	if all.is_empty(): return "It is fired from %s. You have none." % ms.launchers_text(key)
	if ms.pooled_available(key) <= 0:
		if all.any(func(p): return p.get("naval", false)) and not all.any(func(p): return p.get("is_building", false)): return "Your ships load it at a shipyard: bring one there and stop it."
		if all.any(func(p): return p.get("fly", false)) and not all.any(func(p): return p.get("is_building", false)): return "Your aircraft load it at an airfield: land one there."
	return "No launcher is free. It is fired from %s." % ms.launchers_text(key)

## Ways to take a stored warhead to a launcher that reaches the target: [{from, to, room, wait}], the quickest first.
func _moves(key: String, target) -> Array:
	var out := []
	var stores: Array = w.buildings.filter(func(b): return not b.dead and b.owner == 0 and b.built and ms.local_count(b, key) > 0)
	if stores.is_empty(): return out
	for to in _nearest(_all(key), target):
		var room: int = ms.free_storage(to)
		if room <= 0 or to.has("payload_order") or _short(key, to, target) != "": continue
		var best := {}
		for s in stores:
			if ms.transfer_blocked(s, to, key) != "": continue
			if _fires(key, s) and _short(key, s, target) == "": continue   # (it can leave from where it is)
			var wait: float = ms.transfer_duration(s, to, 1)
			if best.is_empty() or wait < best.wait: best = {"from": s, "to": to, "room": mini(room, ms.local_count(s, key)), "wait": wait}
		if not best.is_empty(): out.append(best)
	out.sort_custom(func(a, b): return a.wait < b.wait)
	return out

## Every weapon you have, for a strike on `building` (null: on anything): {key, count, plan, hit, stop, need}, the best first.
## hit: what one that arrives takes off the building; stop: the chance that the defences you see stop it; need: how many to be sure.
func options(building = null) -> Array:
	var out := []
	for key in ms.types():
		var n := stored(key)
		if n <= 0: continue
		var row := {"key": key, "count": n, "plan": plan(key, building.node.position if building != null else null), "hit": 0.0, "stop": 0.0, "need": 0, "worth": 0.0}
		if building != null:
			row.hit = damage(key, building)
			row.stop = w.hud.strategic.stopped(key, building.node.position)
			if row.hit > 1.0: row.need = ceili(float(building.hp) / row.hit / maxf(1.0 - row.stop, 0.1))
			row.worth = _worth(row)
		out.append(row)
	if building != null: out.sort_custom(func(a, b): return a.worth > b.worth)
	return out

## What one round takes off `building` when it comes down on it.
func damage(key: String, building: Dictionary) -> float:
	var def: Dictionary = ms.def_of(key)
	var p: Dictionary = Firepower.warhead(str(def.get("special", "")), ms.category(key) == "nuclear")
	if p.has("on_impact") or not bool(p.blast): return 0.0
	return float(def.get("dmg", 0.0)) * 1.75 * Firepower.versus(p, building)

## The staff's order of preference: what can be fired, conventional before the rest, then whatever wrecks most for the fewest
## rounds, then what is there soonest.
func _worth(row: Dictionary) -> float:
	var fires: int = int(row.plan.now) + int(row.plan.later)
	var out: float = 0.0 if fires <= 0 else 1000.0
	if ms.category(row.key) in ["nuclear", "special"]: out -= 500.0
	if row.need <= 0: return out - 300.0
	return out + 200.0 / float(row.need) - (0.0 if int(row.plan.now) > 0 else 10.0) - 0.1 * float(row.plan.wait)

# ---------------------------------------------------------------- the order

## Sends `count` of `key` at `target`: {fired, waiting, say}. The question of war or peace has been put already (engagement.gd).
func order(key: String, target: Vector3, count := 1, source = null, place := "") -> Dictionary:
	var out := {"fired": 0, "waiting": 0, "say": ""}
	var ahead: Dictionary = plan(key, target, source)
	var last := {}
	for i in range(count):
		last = ms.launch_from(key, target, 0, source)
		if last.has("error"): break
		out.fired += 1
	var left := count - int(out.fired)
	if left > 0 and source == null and int(ahead.later) > 0:
		out.waiting = mini(left, _prepare(key, target, left))
		if out.waiting > 0:
			orders.append({"id": _next, "key": key, "target": target, "left": out.waiting, "until": w.game_time + PATIENCE, "place": place, "foes": w.engagement.affected(target, float(ms.def_of(key).get("radius", 10.0)))})
			_next += 1
	var name: String = ms.def_of(key).name
	if out.fired > 0:
		if last.get("held", false): out.say = "%s: the crew are turning their keys. It leaves in %d s." % [name, ceili(-float(last.t))]
		else: out.say = "%s%s launched." % [name, " ×%d" % out.fired if out.fired > 1 else ""] if not last.get("pending", false) or last.has("error") else "%s: the aircraft is on its way." % name
	if out.waiting > 0:
		out.say += ("%s " % name if out.fired == 0 else " ") + ("%d more " % out.waiting if out.fired > 0 else "") + "being loaded: it fires by itself in about %d s." % ceili(maxf(ahead.wait, 1.0))
	if out.fired + out.waiting == 0:
		out.say = ahead.why if ahead.why != "" else str(last.get("error", "It cannot be fired."))
	elif int(out.fired) + int(out.waiting) < count:
		out.say += " Only %d of %d could be sent." % [int(out.fired) + int(out.waiting), count]
	return out

## Brings up to `n` rounds to launchers that reach the target; how many are on their way.
func _prepare(key: String, target: Vector3, n: int) -> int:
	var flying := mini(n, _busy(key, target).size()) if ms.pooled_available(key) > 0 else 0   # (they rearm by themselves)
	n -= flying
	var coming := 0
	for job in ms.transfers:
		if job.owner == 0 and job.key == key and ms._alive(job.destination) and _fires(key, job.destination) and _short(key, job.destination, target) == "": coming += int(job.count)
	for o in orders:
		if o.key == key: coming -= int(o.left)   # (spoken for)
	coming = clampi(coming, 0, n)
	while coming < n:
		var moves := _moves(key, target)
		if moves.is_empty(): break
		var take := mini(int(moves[0].room), n - coming)
		if ms.start_transfer(moves[0].from, moves[0].to, key, take) != "": break
		coming += take
	return flying + coming

func call_off(o: Dictionary) -> String:
	orders.erase(o)
	return "Strike called off. The %s stays in store." % ms.def_of(o.key).name

func step(delta: float) -> void:
	_tick += delta
	if orders.is_empty() or _tick < EVERY: return
	_tick = 0.0
	for o in orders.duplicate():
		var name: String = ms.def_of(o.key).name
		if not o.foes.is_empty() and not o.foes.any(func(id): return w.diplomacy.at_war(0, id) or w.engagement.active(0, id)):
			orders.erase(o)
			w.hud.notice("The %s strike was called off: you are no longer fighting there." % name)
			continue
		var gone: Dictionary = ms.launch_from(o.key, o.target, 0)
		if not gone.has("error"):
			o.left -= 1
			w.hud.notice("%s launched%s." % [name, " at " + o.place if o.place != "" else ""])
			if int(o.left) <= 0: orders.erase(o)
		elif stored(o.key) <= 0 or w.game_time > float(o.until):
			orders.erase(o)
			w.hud.notice("The %s strike was called off: %s" % [name, gone.error])

## Seconds until the first round of a waiting strike should leave.
func eta(o: Dictionary) -> int:
	var best := INF
	for job in ms.transfers:
		if job.owner == 0 and job.key == o.key: best = minf(best, float(job.remaining))
	return ceili(best) if is_finite(best) else 0

# ---------------------------------------------------------------- saving

func capture() -> Array:
	return orders.map(func(o): return {"key": o.key, "target": [o.target.x, o.target.y, o.target.z], "left": o.left, "wait": float(o.until) - w.game_time, "place": o.place, "foes": o.foes.duplicate()})

func restore(data: Array) -> void:
	orders.clear()
	for o in data:
		if ms.def_of(str(o.key)).is_empty(): continue
		orders.append({"id": _next, "key": str(o.key), "target": Vector3(o.target[0], o.target[1], o.target[2]), "left": int(o.left), "until": w.game_time + float(o.wait), "place": str(o.get("place", "")), "foes": o.get("foes", []).map(func(f): return int(f))})
		_next += 1

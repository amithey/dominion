extends RefCounted
## A military operation: force with one aim, a place, a clock and a way home, without a declaration of war
## (native/OPERATIONS-2026-12-26.md). A war is the other thing: declared, against the whole of a country, with allies, towns
## that change hands and a peace treaty at the end (diplomacy.gd, standoffs.gd).
##
##   Aim        one of `AIMS`, against one target. The aim met, the operation is over, and the soldiers go home.
##   Limits     one place and three minutes, which may be stretched twice. What is hit beyond the aim is overreach: the
##              capital and the towns weigh most. No town changes hands in an operation. Nothing is drawn on the map:
##              the limits are orders (`barred`). Those who opened it fire round the aim, and elsewhere only at armed men who
##              came into their land or who shoot at them. You may order more; the cabinet asks first, and it is overreach.
##              Those who were struck are bound to no place.
##   Cause      with one (disputes.gd) it is reported to the United Nations as self-defence; without one it costs the word of
##              the state, and the Security Council takes it up.
##   Answer     is the other government's own: it contains it, strikes back for show, answers in kind, or calls it a war. In
##              kind means at a time and place of its choosing (`REPLIES`): where it was struck, the base the blow came from,
##              a weak spot far away, the ships at sea, or an armed group that nobody admits to.
##              Overreach, dead soldiers and blows already swallowed push it up that ladder; two nuclear powers,
##              a just cause and a weak army hold it down.
##   Afterwards the aim is often met and the quarrel seldom settled by it.
##
## Which governments reach for operations, how soon and to what end is their foreign policy (national_doctrine.gd).
## Every record is numbers and words, so it can be saved as it is.

const Doctrine := preload("res://scripts/national_doctrine.gd")
const Command := preload("res://scripts/ai_command.gd")
const LENGTH := 180.0
const LONGER := 90.0
const EXTENSIONS := 2
const COOLED := 52.0           # the heat of a quarrel after a first operation that did its work within its limits, at most (disputes.gd)
const EMBITTERED := 12.0       # and so much more for each blow already struck in this quarrel, or when it failed: one operation buys time, three do not
const CASUS := 82.0            # the pressure at which a government calls a blow a war
const REST := 90.0             # between two operations of one state against another
const ANSWER_EVERY := 25.0
const REACH := 75.0            # how far round the aim the fighting goes of itself
const WIDER := 45.0            # and round a place that was ordered besides
const REPLY_AFTER := [15.0, 75.0]   # seconds before a government answers in kind
const STEPS := 2               # answers to answers, before both have had enough of it
const SELF_DEFENCE := 20.0     # whoever has just fired may be fired at, for so long
const HALLS := ["hq", "cityCenter", "villageCenter"]
const AIMS := {
	"strike": {"name": "Punitive strike", "words": "Put one military site out of action, and stop.", "hold": 0.0},
	"disarm": {"name": "Disarming strike", "words": "Destroy one launch site, laboratory or air base before it is used on you.", "hold": 0.0},
	"raid": {"name": "Commando raid", "words": "Four soldiers or more reach one building, search it for twenty seconds, and leave with its papers.", "hold": 20.0},
	"zone": {"name": "Buffer zone", "words": "Hold a strip across the border for forty-five seconds, clear of their troops, and hand it back.", "hold": 45.0},
	"groups": {"name": "Strike on an armed group", "words": "Find the camp of a group that hides there, and hold it for fifteen seconds.", "hold": 15.0},
	"sea": {"name": "Open the sea", "words": "Sink two of their warships, or break their blockade.", "hold": 0.0},
}
const WEAPONS := ["missileSilo", "strategicComplex", "specialLab", "airfield", "samSite", "ammoDepot"]
## What a quarrel over this calls for, the best first.
const ANSWERS := {"shelter": ["groups", "strike"], "test": ["disarm"], "wmd": ["disarm", "strike"], "blockade": ["sea", "strike"], "shipping": ["sea", "strike"], "spy": ["raid", "strike"],
	"border": ["zone", "strike"], "claim": ["zone", "strike"], "minority": ["zone"], "troops": ["zone", "strike"], "ore": ["zone", "raid"]}
## Where a state answers a blow. How much each is worth to it is its foreign policy (national_doctrine.gd `replies`).
const REPLIES := {
	"there": "Where it struck",
	"base": "The base it came from",
	"soft": "A weak spot elsewhere",
	"sea": "Its ships at sea",
	"group": "Through an armed group",
}
const RANK := ["contain", "token", "kind", "war"]

var w: Node
var list: Array = []           # operations under way, oldest first
var past: Array = []           # [time, by, on, aim, how it ended]
var rest := {}                 # "by:on" -> until
var blows := {}                # "by:on" -> operations `on` has suffered from `by`
var due: Array = []            # answers still to come: {at, by, on, way, place, depth}
var next_id := 1
var _t := 0.0
var _seen := {}                # id -> the target, found again after a load

func _init(world: Node) -> void:
	w = world

func enabled() -> bool:
	return w.diplomacy != null and w.ai != null and not w.ai.nations.is_empty() and not (w.modes != null and w.modes.active())

func _pace() -> float:
	return maxf(float(w.diplomacy.speed), 0.1)

func _name(id: int) -> String:
	return "you" if id == 0 else str(w.diplomacy.name_of(id))

static func key(by: int, on: int) -> String:
	return "%d:%d" % [by, on]

## The operation `by` runs against `on`, or {}.
func of(by: int, on: int) -> Dictionary:
	for o in list: if int(o.by) == by and int(o.on) == on: return o
	return {}

func active(a: int, b: int) -> bool:
	return list.any(func(o): return (int(o.by) == a and int(o.on) == b) or (int(o.by) == b and int(o.on) == a))

func busy(id: int) -> bool:
	return list.any(func(o): return int(o.by) == id)

static func at_of(o: Dictionary) -> Vector3:
	return Vector3(float(o.at[0]), float(o.at[1]), float(o.at[2]))

func left(o: Dictionary) -> float:
	return maxf(0.0, float(o.until) - w.game_time)

## In a line, for the nation's card and the desk.
func line(o: Dictionary) -> String:
	var s := ceili(left(o))
	var over: String = "" if float(o.over) < 1.0 else (", far beyond its limits" if float(o.over) >= 3.0 else ", beyond its limits")
	return "%s %s, %s: %d%%, %d:%02d%s" % ["Your" if int(o.by) == 0 else str(w.diplomacy.name_of(int(o.by))) + "'s", str(AIMS[o.aim].name).to_lower(), o.target, roundi(float(o.done) * 100.0), s / 60, s % 60, over]

# ---------------------------------------------------------------- choosing an aim

static func military(b: Dictionary) -> bool:
	return str(b.def.get("cat", "")) in ["military", "defence", "defense"] or b.key in WEAPONS

func _knows(by: int, b: Dictionary) -> bool:
	if by > 0: return w.fog == null or w.fog.rival_knows(by, b)
	return w.fog == null or not w.fog.enabled or w.fog.charted(b.root.position)

func _home(id: int) -> Vector3:
	for b in w.buildings: if int(b.owner) == id and b.key == "hq" and not b.dead: return b.root.position
	return w.start

func _nearest(rows: Array, from: Vector3):
	var best = null
	for b in rows:
		if best == null or b.root.position.distance_squared_to(from) < best.root.position.distance_squared_to(from): best = b
	return best

## The aim a click on `target` stands for.
func aim_at(target: Dictionary) -> String:
	if target.get("is_building", false):
		return "disarm" if target.key in WEAPONS else "strike"
	return "sea" if target.get("naval", false) else "zone"

## What `by` could aim at in the land of `on`: {at, target} or {} with a reason in `why`.
func target_for(aim: String, by: int, on: int) -> Dictionary:
	var home := _home(by)
	var theirs: Array = w.buildings.filter(func(b): return int(b.owner) == on and not b.dead and b.built and not b.key in HALLS and _knows(by, b))
	match aim:
		"strike", "disarm", "raid":
			var rows: Array = theirs.filter(func(b): return b.key in WEAPONS if aim == "disarm" else (military(b) if aim == "strike" else true))
			var b = _nearest(rows, home)
			return {} if b == null else {"at": b.root.position, "building": b, "target": str(b.def.name)}
		"groups":
			if w.cells == null: return {}
			for g in w.cells.groups:
				if int(g.host) != on: continue
				var b = _nearest(theirs if not theirs.is_empty() else w.buildings.filter(func(x): return int(x.owner) == on and not x.dead), home)
				if b == null: return {}
				var out: Vector3 = (home - b.root.position).normalized() * (float(b.footprint) * 0.5 + 24.0)
				var at: Vector3 = w.divisions._ground(b.root.position + out)
				return {"at": at, "target": str(g.name)}
			return {}
		"sea":
			var ships: Array = w.units.filter(func(u): return int(u.owner) == on and not u.dead and u.get("naval", false) and u.dmg > 0.0)
			if ships.is_empty(): return {}
			ships.sort_custom(func(a, b): return a.node.position.distance_squared_to(home) < b.node.position.distance_squared_to(home))
			return {"at": ships[0].node.position, "target": "its warships"}
		"zone":
			var t: Node = w.territory
			var towns: Array = w.buildings.filter(func(b): return not b.dead and b.key in HALLS and int(b.owner) == on).map(func(b): return b.root.position)
			var best := Vector3.INF
			var worth := INF
			for i in range(t.owner_of.size()):
				if int(t.owner_of[i]) != on: continue
				var p: Vector3 = t.center(i)
				var town := INF
				for at in towns: town = minf(town, p.distance_to(at))
				var far: float = p.distance_to(home) + maxf(0.0, 50.0 - town) * 12.0   # near to you, and not in the middle of a town
				if far < worth:
					worth = far
					best = p
			if best == Vector3.INF: return {}
			var place: String = str(w.towns.province_at(best).get("name", "")) if w.towns != null else ""
			return {"at": w.divisions._ground(best), "target": "the border" + (" at " + place if place != "" else "")}
	return {}

func blocked(by: int, on: int) -> String:
	if by == on or w.diplomacy.defeated(on): return "No government to act against"
	if w.diplomacy.at_war(by, on): return "You are at war: everything of theirs is a target"
	if not of(by, on).is_empty(): return "An operation is under way"
	var wait: float = float(rest.get(key(by, on), -1.0)) - w.game_time
	return "" if wait <= 0.0 else "Your forces regroup: %d seconds" % ceili(wait)

## What the world accepts as a cause for one: the same as for a war, but tension is enough, where a war takes the brink.
func just(by: int, on: int) -> String:
	return w.disputes.cause(by, on, w.disputes.TENSE) if w.disputes != null and w.disputes.enabled() else ""

## What the cabinet is told before it decides.
func case_text(by: int, on: int) -> String:
	var told: String = w.staff.verdict(on, by) if w.get("staff") != null else ""   # and what its generals say (high_command.gd)
	return "\n\n".join(PackedStringArray([_case(by, on), told].filter(func(t): return t != "")))

func _case(by: int, on: int) -> String:
	if w.disputes == null or not w.disputes.enabled(): return ""
	var why := just(by, on)
	if w.disputes.cause(by, on) != "": return "You have a cause the world will accept, for an operation or a war: %s." % why
	if why != "": return "You have a cause the world will accept for an operation: %s. For a war it is not enough: that costs credibility 14." % why
	return "You have no cause the world would accept. An operation costs you credibility 7; a war costs 14, and every capital holds it against you."

# ---------------------------------------------------------------- beginning

## Opens an operation. `mark` may hold what was clicked ({at, building, target}); else the nearest fitting target is taken.
func open(by: int, on: int, aim: String, mark := {}) -> Dictionary:
	if not AIMS.has(aim) or blocked(by, on) != "": return {}
	if mark.is_empty(): mark = target_for(aim, by, on)
	if mark.is_empty(): return {}
	var why := just(by, on)
	if aim == "groups" and w.disputes != null:   # (whoever was bombed from there needs no further reason to go after those who did it)
		why = str(w.disputes.DEEDS.shelter[2]) if w.disputes.causes(by, on).any(func(c): return c[0] == "shelter") else ""
	var fair: bool = why != "" or w.disputes == null or not w.disputes.enabled() or not of(on, by).is_empty() or mark.has("reply")   # (an answer to a blow is self-defence)
	var at: Vector3 = mark.at
	var o := {"id": next_id, "by": by, "on": on, "aim": aim, "target": str(mark.target), "at": [at.x, at.y, at.z], "radius": REACH, "since": w.game_time, "until": w.game_time + LENGTH, "extended": 0,
		"wider": [], "depth": int(mark.get("depth", 0)), "just": fair, "why": why, "done": 0.0, "sunk": 0, "over": 0.0, "lost": {str(by): 0.0, str(on): 0.0}, "answer": "", "next": w.game_time + 6.0, "sent": false, "warned": false, "hp": 1.0}
	next_id += 1
	if mark.get("building") != null: o.hp = clampf(float(mark.building.hp) / float(mark.building.max_hp), 0.05, 1.0)
	if mark.get("building") != null: _seen[o.id] = mark.building
	list.append(o)
	var k := key(by, on)
	blows[k] = int(blows.get(k, 0)) + 1
	var d: Node = w.diplomacy
	d.change(by, on, -18.0 if by == 0 else -14.0)
	for grid in [d.alliance, d.pact, d.nap]: d.set_flag(grid, by, on, false)
	if why == "" and w.disputes != null and w.disputes.enabled(): o.why = w.disputes.matter(by, on)
	if w.disputes != null:
		var theirs: bool = int(w.disputes.of(by, on).get("causes", {}).get("strike", {}).get("by", -2)) in [on, -1]
		w.disputes.note(by, on, "strike", "", -1 if theirs else -2)   # (blow for blow: each has it against the other)
		var c: Dictionary = w.disputes.of(by, on).get("causes", {}).get("strike", {})
		if fair and not c.is_empty(): c.weight = float(c.weight) * 0.7
	if not fair:
		if w.standoffs != null: w.standoffs.trust(by, -7.0, "an operation against %s without a cause" % _name(on) if by == 0 else "")
		for i in range(d.n): if not i in [by, on] and not d.defeated(i) and not d.allied(i, by): d.change(i, by, -4.0)
		_council(o, "its strike on %s" % (d.name_of(on)))
	var what: String = AIMS[aim].name
	if by == 0: w.hud.notice("%s against %s: %s. Three minutes, no declaration of war%s." % [what, d.name_of(on), o.target, "; reported to the Security Council as self-defence" if fair and why != "" else ""], at)
	elif mark.has("reply"): w.hud.notice("%s%s answers %s, at a place of its own choosing: %s." % ["" if on == 0 else "World news: ", d.name_of(by), "you" if on == 0 else d.name_of(on), o.target], at if on == 0 else Vector3.INF)
	elif on == 0: w.hud.notice("%s opens a military operation against you: %s, at %s. It is not a declaration of war." % [d.name_of(by), what.to_lower(), o.target], at)
	else: w.hud.notice("World news: %s opens an operation against %s%s: %s, at %s." % [d.name_of(by), d.name_of(on), ", over " + str(o.why) if str(o.why) != "" else "", what.to_lower(), o.target])
	if by > 0: send(o)
	d.changed.emit()
	return o

func _council(o: Dictionary, what: String) -> void:
	if w.un == null or o.get("tabled", false): return
	o.tabled = true
	w.un.table("operation", int(o.by), -1, int(o.on), what)

# ---------------------------------------------------------------- where the fighting is

func inside(o: Dictionary, at: Vector3) -> bool:
	if Vector2(at.x - float(o.at[0]), at.z - float(o.at[2])).length() <= float(o.radius): return true
	return o.get("wider", []).any(func(p): return Vector2(at.x - float(p[0]), at.z - float(p[1])).length() <= WIDER)

func between(a: int, b: int) -> Array:
	return list.filter(func(o): return (int(o.by) == a and int(o.on) == b) or (int(o.by) == b and int(o.on) == a))

## The nations `id` may shoot at in an operation, theirs or its own (tactics.pick_target asks `barred` for each of them).
func foes_of(id: int) -> Array:
	var out := []
	for o in list:
		var other: int = int(o.on) if int(o.by) == id else (int(o.by) if int(o.on) == id else -1)
		if other >= 0 and not other in out and not w.diplomacy.at_war(id, other): out.append(other)
	return out

## Whether the limits of an operation keep the soldiers of `owner` from firing at `foe`. `ordered`: they were told to.
func barred(owner: int, foe: Dictionary, ordered := false) -> bool:
	if list.is_empty(): return false
	var other := int(foe.owner)
	if other == owner or w.diplomacy.at_war(owner, other) or w.engagement.window(owner, other): return false
	var ops := between(owner, other)
	if ops.is_empty(): return false
	var at: Vector3 = foe.node.position
	if foe.get("is_building", false):
		for o in ops:
			if is_same(foe, target_of(o)) and (ordered or str(o.aim) != "raid"): return false
			if inside(o, at) and (ordered or (military(foe) and str(o.aim) != "raid")): return false   # (nobody shells a farm unasked)
		return true
	for o in ops:
		if inside(o, at) or (str(o.aim) == "sea" and foe.get("naval", false) and foe.dmg > 0.0): return false
	if foe.dmg <= 0.0: return true
	var land: int = w.territory.owner_at(at)
	if land == owner: return false            # an armed man in their land
	if land != other and ops.any(func(o): return int(o.on) == owner): return false   # whoever was struck may strike back wherever they meet, short of the other's own land
	var aim = foe.get("enemy")
	return not (aim is Dictionary and int(aim.get("owner", -1)) == owner and w.game_time - float(foe.get("last_fire", -INF)) < SELF_DEFENCE)

## Whether what you point at ({at, building, unit}) lies beyond every operation between you and `id`.
func beyond(id: int, mark: Dictionary) -> bool:
	if mark.is_empty() or not active(0, id) or w.diplomacy.at_war(0, id) or w.engagement.window(0, id): return false
	var foe = mark.get("building") if mark.get("building") != null else mark.get("unit")
	if foe != null: return barred(0, foe, true)
	return not between(0, id).any(func(o): return inside(o, mark.at))

## Your order: the operation takes in another place. The other side counts it.
func widen(o: Dictionary, at: Vector3, what: String) -> void:
	if not o in list: return
	if not o.has("wider"): o.wider = []
	o.wider.append([at.x, at.z])
	overreach(o, 1.0, what)

# ---------------------------------------------------------------- a rival's soldiers

func target_of(o: Dictionary):
	var b = _seen.get(o.id)
	if b != null: return b
	if not str(o.aim) in ["strike", "disarm", "raid"]: return null
	for x in w.buildings:
		if int(x.owner) == int(o.on) and x.root.position.distance_to(at_of(o)) < 2.0:
			_seen[o.id] = x
			return x
	return null

func _men(o: Dictionary) -> Array:
	return w.units.filter(func(u): return not u.dead and int(u.get("op", 0)) == int(o.id))

## The force a rival has free for this aim, [] when it has none that can get there.
func force_for(by: int, aim: String, at: Vector3, target = null) -> Array:
	var free: Array = w.units.filter(func(u): return int(u.owner) == by and not u.has("op") and w.ai.available(u) and u.dmg > 0.0)
	if aim == "sea": return free.filter(func(u): return u.get("naval", false)).slice(0, 5)
	if target != null and aim in ["strike", "disarm"]:
		var air: Array = free.filter(func(u): return u.get("fly", false) and w.effectiveness(u, target) > 0.05 and not u.key in w.AirOperations.TUBE_LAUNCHED)
		if air.size() >= 2: return air.slice(0, 4)
	var men: Array = Command.soldiers(w, w.ai, by).filter(func(u): return not u.has("op") and not Command.busy(w, u) and (aim != "raid" or not u.get("vehicle", false)))
	if men.size() < 4: return []
	men.sort_custom(func(a, b): return a.node.position.distance_squared_to(at) < b.node.position.distance_squared_to(at))
	men = men.slice(0, clampi(men.size() / 2, 4, 5 if aim == "raid" else 9))
	return men if Command.walkable(w, men[0].node.position, at) else []

func send(o: Dictionary) -> void:
	var by := int(o.by)
	var at := at_of(o)
	var target = target_of(o)
	var men := _men(o)
	if men.is_empty():
		if o.sent: return
		men = force_for(by, o.aim, at, target)
		o.sent = true
		if men.is_empty():   # out of reach of its soldiers: rockets from its own soil
			if target != null and not target.dead and not rockets(by, target, float(target.max_hp) * randf_range(0.35, 0.8), 4): finish(o, "failed")
			return
		for u in men:
			if int(u.get("division", 0)) > 0: w.divisions._loose(u)
			u.op = int(o.id)
		w.divisions._sweep()
	var idle: Array = men.filter(func(u): return u.get("enemy") == null and u.target == null)
	if idle.is_empty(): return
	if o.aim == "sea":
		var foe = null
		for u in w.units:
			if int(u.owner) == int(o.on) and not u.dead and u.get("naval", false) and (foe == null or u.node.position.distance_to(idle[0].node.position) < foe.node.position.distance_to(idle[0].node.position)): foe = u
		if foe != null: w.order_attack(idle, foe)
	elif target != null and o.aim != "raid":
		if not target.dead: w.order_attack(idle, target)
	else:
		var out: Array = idle.filter(func(u): return u.node.position.distance_to(at) > 24.0)
		if not out.is_empty(): w.order_move(out, w.divisions._ground(at + (out[0].node.position - at).normalized() * (4.0 if target == null else float(target.footprint) * 0.5 + 4.0)), true)

## Rockets from the soil of `by` at a building: seen in the air, and open to interception, where the missiles can do that
## (missiles.gd `salvo`). False when nothing it has reaches that far.
func rockets(by: int, target: Dictionary, hurt: float, count := 3) -> bool:
	if w.missiles != null and w.missiles.has_method("salvo"): return bool(w.missiles.call("salvo", by, target, hurt, count))
	w.espionage.covert_damage(target, hurt)
	return true

func in_reach(by: int, target: Dictionary) -> bool:
	return w.missiles == null or not w.missiles.has_method("salvo_reaches") or bool(w.missiles.call("salvo_reaches", by, target))

## Home again, all of them.
func recall(o: Dictionary) -> void:
	var men := _men(o)
	for u in men: u.erase("op")
	if men.is_empty() or int(o.by) == 0: return
	for u in men: preload("res://scripts/tactics.gd").drop(u)
	var walkers: Array = men.filter(func(u): return not u.get("fly", false))
	if not walkers.is_empty(): w.order_move(walkers, _home(int(o.by)) + Vector3(22, 0, 14), false)

# ---------------------------------------------------------------- time

func update(delta: float) -> void:
	if (list.is_empty() and due.is_empty()) or w.match_stopped(): return
	_t += delta
	if _t < 1.0: return
	var dt := _t
	_t = 0.0
	step(dt)

func step(dt: float) -> void:
	_due()
	for o in list.duplicate():
		if not o in list: continue
		var by := int(o.by)
		var on := int(o.on)
		if w.diplomacy.at_war(by, on) or w.diplomacy.defeated(by) or w.diplomacy.defeated(on):
			_close(o, "war")
			continue
		_measure(o, dt)
		if float(o.done) >= 1.0:
			finish(o, "met")
			continue
		if w.support != null and w.game_time - float(o.since) > LENGTH: w.support.change(by, -0.012 * w.support.sensitivity(by) * dt)   # (it was to be over by now)
		if by > 0 and int(w.game_time) % 8 < dt: send(o)
		if not o in list: continue
		if by > 0 and o.sent and w.game_time - float(o.since) > 60.0 and _men(o).is_empty() and float(o.done) < 0.4:
			finish(o, "failed")
			continue
		if w.game_time >= float(o.next) and (str(o.answer) == "" or float(o.over) >= float(o.get("felt", 0.0)) + 2.0):
			o.next = w.game_time + ANSWER_EVERY / _pace()
			o.felt = float(o.over)
			answer(o)
			if not o in list: continue
		if by == 0 and not o.warned and left(o) < 30.0:
			o.warned = true
			_ask_time(o)
		if left(o) <= 0.0:
			if by > 0 and int(o.extended) < EXTENSIONS and float(o.done) > 0.3 and randf() < 0.7: extend(o)
			else: finish(o, "failed")

## How far the aim is met, 0 to 1.
func _measure(o: Dictionary, dt: float) -> void:
	var by := int(o.by)
	var on := int(o.on)
	var at := at_of(o)
	match str(o.aim):
		"strike", "disarm":
			var b = target_of(o)
			o.done = 1.0 if b == null or b.dead or int(b.owner) != on else clampf((float(o.hp) - float(b.hp) / float(b.max_hp)) / (float(o.hp) * 0.7), 0.0, 1.0)   # out of action, if not in ruins
		"sea":
			var shut: bool = w.reach != null and w.reach.blockades.any(func(b): return int(b.by) == on and int(b.on) == by)
			if shut: o.shut = true
			o.done = 1.0 if o.get("shut", false) and not shut else minf(1.0, float(o.sunk) / 2.0)
		_:
			var reach := 38.0
			var mine := 0
			var theirs := 0
			for u in w.units:
				if u.dead or u.dmg <= 0.0 or u.get("naval", false): continue
				if u.node.position.distance_squared_to(at) > reach * reach: continue
				if int(u.owner) == by and (o.aim != "raid" or not u.get("vehicle", false)) and (o.aim == "groups" or not u.get("fly", false)): mine += 1
				elif int(u.owner) == on and not u.get("fly", false): theirs += 1
			var needed := 4 if o.aim == "raid" else 3
			if mine >= needed and (theirs == 0 or (o.aim != "zone" and mine > theirs * 2)): o.done = minf(1.0, float(o.done) + dt / float(AIMS[o.aim].hold))
			elif mine == 0: o.done = maxf(0.0, float(o.done) - dt / 60.0)

# ---------------------------------------------------------------- limits (world.kill, world.destroy_building)

func lost(u: Dictionary) -> void:
	var owner := int(u.owner)
	for o in list:
		if not owner in [int(o.by), int(o.on)]: continue
		var weight := 1.0 if u.get("vehicle", false) or u.get("fly", false) or u.get("naval", false) else 0.4
		o.lost[str(owner)] = float(o.lost[str(owner)]) + weight
		if owner == int(o.on) and u.get("naval", false) and u.dmg > 0.0 and int(u.get("last_by", o.by)) == int(o.by): o.sunk = int(o.sunk) + 1
		if owner == int(o.on) and float(o.lost[str(owner)]) >= 6.0 and not o.get("heavy", false):
			o.heavy = true
			o.over = float(o.over) + 2.0

func destroyed(b: Dictionary) -> void:
	for o in list:
		if int(b.owner) != int(o.on) or int(b.get("last_by", o.by)) != int(o.by) or is_same(b, target_of(o)): continue
		var weight := 0.0
		if b.key in HALLS: weight = 4.0
		elif not military(b): weight = 1.0
		elif not inside(o, b.root.position): weight = 1.0
		if weight > 0.0: overreach(o, weight, str(b.def.name).to_lower())

func overreach(o: Dictionary, weight: float, what: String) -> void:
	if w.get("staff") != null: weight *= maxf(0.3, 1.0 + w.staff.value(int(o.by), "opOver"))   # a chief who keeps to the aim (high_command.gd)
	o.over = float(o.over) + weight
	if int(o.by) == 0: w.hud.notice("Beyond the operation's limits: a %s. The more you hit outside your aim, the closer this comes to war." % what)
	if float(o.over) >= 3.0:
		if not o.get("tabled", false) and w.standoffs != null: w.standoffs.trust(int(o.by), -5.0, "an operation that went beyond its aim" if int(o.by) == 0 else "")
		_council(o, "an operation far beyond its aim")

# ---------------------------------------------------------------- the other government's answer

## 0 to about 200: how much this looks like a war to the government that suffers it.
func pressure(o: Dictionary) -> float:
	var by := int(o.by)
	var on := int(o.on)
	var d: Node = w.diplomacy
	var policy := Doctrine.of(w, on)
	var p: float = 22.0 + d.aggression_of(on) * 30.0 - float(policy.patience) * 1.2 - d.rel(by, on) * 0.12
	p += float(o.over) * 12.0 + float(o.lost[str(on)]) * 4.0
	p += maxi(0, int(blows.get(key(by, on), 1)) - 1) * 12.0
	if o.just: p -= 12.0
	var mine: float = 1.0 + d.army_strength(on)
	var theirs: float = 1.0 + d.army_strength(by)
	p += clampf((mine - theirs) / maxf(mine, theirs), -1.0, 1.0) * 25.0
	if w.defcon != null and w.defcon.nuclear(by): p -= 18.0 if w.defcon.nuclear(on) else 14.0
	if d.enemies_of(on).size() > 0: p -= 15.0
	if w.get("staff") != null: p += w.staff.value(by, "opPress")
	return p

func choose(o: Dictionary, luck: float) -> String:
	var on := int(o.on)
	var by := int(o.by)
	var p := pressure(o) + luck * 25.0
	var strong: bool = 1.0 + w.diplomacy.army_strength(on) >= (1.0 + w.diplomacy.army_strength(by)) * 0.5
	if p >= CASUS and (strong or float(o.over) >= 4.0) and (float(o.over) >= 2.0 or int(blows.get(key(by, on), 1)) > 1): return "war"   # (nobody calls the first clean blow a war)
	if p >= 55.0: return "kind"
	return "token" if p >= 32.0 else "contain"

func answer(o: Dictionary) -> void:
	var by := int(o.by)
	var on := int(o.on)
	if on == 0:
		if str(o.answer) == "": _ask(o)
		if str(o.answer) == "": o.answer = "asked"
		return
	var how := choose(o, randf())
	if how == "kind" and int(o.get("depth", 0)) >= STEPS: how = "token"   # (each has had its answer: enough)
	if RANK.find(how) <= RANK.find(str(o.answer)): return   # it answers once, and again only to go further
	if how == "kind" and of(on, by).is_empty() and plan_reply(o).is_empty(): how = "token"   # (nothing to do it with)
	if RANK.find(how) <= RANK.find(str(o.answer)): return
	o.answer = how
	var d: Node = w.diplomacy
	var name: String = d.name_of(on)
	var news := by > 0
	match how:
		"war":
			if w.standoffs != null: w.standoffs.just[key(on, by)] = w.game_time + 30.0
			d.declare_war(on, by, "%s calls your operation an act of war!" % name if by == 0 else "")
		"kind":
			d.change(by, on, -6.0)
			if not waiting(on, by): return
			w.hud.notice("%s%s says it will answer%s, at a time and place of its own choosing. It does not call it a war." % ["World news: " if news else "", name, "" if by == 0 else " " + d.name_of(by)])
		"token":
			var b = _nearest(w.buildings.filter(func(x): return int(x.owner) == by and not x.dead and x.built and military(x)), _home(on))
			if b != null and not rockets(on, b, minf(float(b.max_hp) * 0.25, float(b.hp) - 1.0)):
				how = "contain"
				o.answer = how
				w.hud.notice("%s%s protests: it has nothing that reaches so far." % ["World news: " if news else "", name])
				return
			w.hud.notice("%s%s fires a few rockets at %s, and says beforehand when they will come. Honour is satisfied." % ["World news: " if news else "", name, "your " + str(b.def.name).to_lower() if by == 0 and b != null else ("you" if by == 0 else d.name_of(by))], b.root.position if b != null and by == 0 else Vector3.INF)
		_:
			d.change(by, on, -4.0)
			w.hud.notice("%s%s protests, and contains the incident." % ["World news: " if news else "", name])

## You are the one who was struck.
func _ask(o: Dictionary) -> void:
	var by := int(o.by)
	var d: Node = w.diplomacy
	var name: String = d.name_of(by)
	w.hud.choose("THE CABINET", "%s has opened an operation against you, %s: %s. It says it wants no war. Your forces may defend themselves either way. How does the state answer?" % [name, ("over " + str(o.why)) if o.just and str(o.why) != "" else "without a cause the world accepts", str(o.target)], [
		["Contain", "", func():
			o.answer = "contain"
			if w.standoffs != null and not o.just: w.standoffs.trust(0, 3.0, "restraint")
			w.hud.notice("The incident is contained. Your forces defend themselves, and no more."), "They still defend themselves"],
		["Answer in kind", "", func():
			o.answer = "kind"
			_ask_where(o), "At a place you choose: there, or somewhere else"],
		["Declare war", "bad", func():
			if d.at_war(0, by): return
			if w.standoffs != null: w.standoffs.just[key(0, by)] = w.game_time + 30.0
			d.declare_war(0, by, "You answered %s with a declaration of war." % name), "Total war: allies, towns, and a treaty at the end"]])

# ---------------------------------------------------------------- an answer elsewhere

func waiting(a: int, b: int) -> bool:
	return due.any(func(r): return (int(r.by) == a and int(r.on) == b) or (int(r.by) == b and int(r.on) == a))

## What `by` could hit to answer `on`, which struck it at `place`: {way: mark}. Only ways that lead somewhere.
func reply_marks(by: int, on: int, place: Vector3) -> Dictionary:
	var out := {}
	var near: Array = w.units.filter(func(u): return int(u.owner) == on and not u.dead and u.dmg > 0.0 and not u.get("fly", false) and not u.get("naval", false) and u.node.position.distance_to(place) < REACH and w.territory.owner_at(u.node.position) != on)
	if near.size() >= 3: out.there = {"aim": "zone", "at": w.divisions._ground(near[0].node.position), "target": "its troops on your soil" if by == 0 else "the troops that came over the border"}
	var posts: Array = w.buildings.filter(func(b): return int(b.owner) == on and not b.dead and b.built and military(b) and not b.key in HALLS and _knows(by, b))
	var base = _nearest(posts, place)
	if base != null: out.base = _mark_of(base)
	var guard := {}
	for b in posts:
		if is_same(b, base): continue
		var men := 0.0
		for u in w.units: if int(u.owner) == on and not u.dead and u.dmg > 0.0 and u.node.position.distance_to(b.root.position) < REACH: men += 1.0
		for x in posts: if x.key == "samSite" and x.root.position.distance_to(b.root.position) < 120.0: men += 3.0
		guard[b.root.get_instance_id()] = men - minf(b.root.position.distance_to(place), 400.0) / 100.0   # (the further off, the less it is expected)
	var weak: Array = posts.filter(func(b): return guard.has(b.root.get_instance_id()))
	weak.sort_custom(func(a, b): return guard[a.root.get_instance_id()] < guard[b.root.get_instance_id()])
	if not weak.is_empty(): out.soft = _mark_of(weak[0])
	if w.units.any(func(u): return int(u.owner) == by and not u.dead and u.get("naval", false) and u.dmg > 0.0):
		var ships := target_for("sea", by, on)
		if not ships.is_empty():
			ships.aim = "sea"
			out.sea = ships
	if by > 0 and w.cells != null and (Doctrine.movement(w, by) or w.cells.groups.any(func(g): return int(g.host) == by)): out.group = {"aim": "", "at": place, "target": ""}
	return out

func _mark_of(b: Dictionary) -> Dictionary:
	return {"aim": "disarm" if b.key in WEAPONS else "strike", "at": b.root.position, "building": b, "target": str(b.def.name)}

## Whether a rival has the means for it.
func _able(by: int, mark: Dictionary) -> bool:
	return str(mark.aim) == "" or not force_for(by, mark.aim, mark.at, mark.get("building")).is_empty() or (mark.get("building") != null and in_reach(by, mark.building))

## A rival decides where and when it answers the operation `o`. {} when it has nothing to answer with.
func plan_reply(o: Dictionary) -> Dictionary:
	var by := int(o.on)
	var on := int(o.by)
	if due.any(func(r): return int(r.by) == by and int(r.on) == on): return {}
	var marks := reply_marks(by, on, at_of(o))
	var worth: Dictionary = Doctrine.of(w, by).replies
	var sum := 0.0
	var ways: Array = marks.keys().filter(func(k): return float(worth.get(k, 0.0)) > 0.0 and _able(by, marks[k]))
	for k in ways: sum += float(worth[k])
	if ways.is_empty(): return {}
	var roll := randf() * sum
	var way: String = ways[-1]
	for k in ways:
		roll -= float(worth[k])
		if roll <= 0.0:
			way = k
			break
	var wait: float = 6.0 if way == "there" else randf_range(REPLY_AFTER[0], REPLY_AFTER[1])
	var r := {"at": w.game_time + wait / _pace(), "by": by, "on": on, "way": way, "place": o.at.duplicate(), "depth": int(o.get("depth", 0)) + 1}
	due.append(r)
	return r

func _due() -> void:
	for r in due.duplicate():
		if w.game_time < float(r.at): continue
		due.erase(r)
		reply(r)

## The answer comes. If its first choice is gone by now, the next best is taken.
func reply(r: Dictionary) -> Dictionary:
	var by := int(r.by)
	var on := int(r.on)
	var d: Node = w.diplomacy
	if d.at_war(by, on) or d.defeated(by) or d.defeated(on) or not of(by, on).is_empty(): return {}
	var marks := reply_marks(by, on, Vector3(float(r.place[0]), float(r.place[1]), float(r.place[2])))
	for way in [str(r.way), "base", "soft"]:
		if not marks.has(way): continue
		var mark: Dictionary = marks[way]
		if way == "group":
			_by_group(by, on)
			return r
		if by > 0 and not _able(by, mark): continue
		rest.erase(key(by, on))
		mark.reply = way
		mark.depth = int(r.depth)
		return open(by, on, mark.aim, mark)
	return {}

## Nobody admits to it; the state it was meant for draws its own conclusions (armed_groups.gd).
func _by_group(by: int, on: int) -> void:
	var here: Array = w.cells.groups.filter(func(g): return int(g.host) == by)
	var g: Dictionary = here[0] if not here.is_empty() else w.cells.form(by)
	if not g.is_empty(): w.cells.attack(g, on)

## You were struck, and mean to answer: where?
func _ask_where(o: Dictionary) -> void:
	var by := int(o.by)
	var marks := reply_marks(0, by, at_of(o))
	var answers := []
	for way in REPLIES:
		if not marks.has(way): continue
		answers.append([REPLIES[way], "", func(): _answer_at(by, way, o), str(marks[way].target)])
	if answers.is_empty():
		w.engagement.open(by)
		return
	answers.append(["Not now", "", func(): w.hud.notice("You keep the right to answer. Point at a target of theirs when you are ready."), "The strike stays a cause against them"])
	w.hud.choose("WHERE DO YOU ANSWER?", "%s struck at %s. A state may answer at a time and place of its own choosing. Point at an answer to see its target." % [w.diplomacy.name_of(by), str(o.target)], answers)

func _answer_at(by: int, way: String, o: Dictionary) -> void:
	if w.diplomacy.at_war(0, by): return
	var back := reply({"by": 0, "on": by, "way": way, "place": o.at, "depth": int(o.get("depth", 0)) + 1})
	if back.is_empty(): w.hud.notice("That target is gone.")

# ---------------------------------------------------------------- the end

func _ask_time(o: Dictionary) -> void:
	if int(o.extended) >= EXTENSIONS: return
	w.hud.choose("THIRTY SECONDS LEFT", "%s against %s: %d%% done. Bring the soldiers home on time, or go on? Operations that grow longer grow into wars." % [AIMS[o.aim].name, w.diplomacy.name_of(int(o.on)), roundi(float(o.done) * 100.0)], [
		["Go on (90 s)", "", func(): w.hud.notice(extend(o)), "The other side takes it worse"],
		["End on time", "good", func(): pass, "It ends when its time is up"]])

func extend(o: Dictionary) -> String:
	if not o in list: return "The operation is over."
	if int(o.extended) >= EXTENSIONS: return "It has been extended twice. More than that is a war."
	o.extended = int(o.extended) + 1
	o.until = float(o.until) + LONGER
	o.over = float(o.over) + 2.0
	o.warned = false
	return "The operation goes on for another ninety seconds."

func stop(o: Dictionary) -> String:
	if not o in list: return "The operation is over."
	finish(o, "stopped")
	return "Your forces are called back."

func finish(o: Dictionary, how: String) -> void:
	var by := int(o.by)
	var on := int(o.on)
	var d: Node = w.diplomacy
	var what: String = AIMS[o.aim].name
	var quarrel: String = w.disputes.matter(by, on) if w.disputes != null else ""
	_close(o, how)
	var settled := false
	if how == "met":
		if w.standoffs != null:
			w.standoffs.trust(by, 5.0, "an operation that did what it set out to do" if by == 0 else "")
			w.standoffs.influence[by] = float(w.standoffs.influence[by]) + 6.0
		if w.support != null: w.support.change(by, 4.0)
		if w.get("staff") != null: w.staff.renown(by, 6.0, ["chief"])
		_reward(o)
		settled = w.disputes != null and of(on, by).is_empty() and not waiting(by, on) and randf() < settle_chance(o)
	elif how == "failed":
		if w.standoffs != null: w.standoffs.trust(by, -5.0, "an operation that failed" if by == 0 else "")
		if w.support != null: w.support.change(by, -4.0)
	# A way back: one has struck, the other has answered or borne it, and both can call it enough. War is further off for now.
	if w.disputes != null and float(o.over) < 3.0:
		var q: Dictionary = w.disputes.of(by, on)
		if not q.is_empty():
			q.heat = minf(float(q.heat), cooled(o, how))
			q.hot = 0.0
	if by == 0 or on == 0:
		var side: String = "Your" if by == 0 else d.name_of(by) + "'s"
		w.hud.notice("%s operation is over (%s): %s. Nobody declared war." % [side, what.to_lower(), {"met": "its aim is met", "failed": "it did not reach its aim", "stopped": "called off"}[how]])
	else: w.hud.notice("World news: %s ends its operation against %s, which %s." % [d.name_of(by), d.name_of(on), "met its aim" if how == "met" else "failed"])
	if settled:
		w.disputes.settle(by, on, "%s gives way after the strike: %s." % [d.name_of(on), quarrel] if by == 0 else ("World news: %s gives way to %s." % [d.name_of(on), d.name_of(by)] if on > 0 else ""))
	elif how == "met" and by == 0 and quarrel != "": w.hud.notice("The strike did not end the quarrel with %s. That takes talks, or a war." % d.name_of(on))
	d.changed.emit()

## What is left of the quarrel's heat.
func cooled(o: Dictionary, how: String) -> float:
	var before: int = int(blows.get(key(int(o.by), int(o.on)), 1)) + int(blows.get(key(int(o.on), int(o.by)), 0)) - 1
	return COOLED + EMBITTERED * (maxi(0, before) + (1 if how == "failed" else 0))

## A blow rarely changes a government's mind: seldom more than one time in five.
func settle_chance(o: Dictionary) -> float:
	var word: float = (w.standoffs.credibility_of(int(o.by)) - 50.0) / 400.0 if w.standoffs != null else 0.0
	var quiet: float = w.staff.value(int(o.by), "opSettle") if w.get("staff") != null else 0.0
	return clampf(0.1 + float(Doctrine.of(w, int(o.on)).talk) * 0.1 + word - float(o.over) * 0.04 + quiet, 0.02, 0.3 + quiet)

func _reward(o: Dictionary) -> void:
	var by := int(o.by)
	var on := int(o.on)
	match str(o.aim):
		"groups":
			for g in w.cells.groups.duplicate():
				if g.name != o.target: continue
				g.strength = float(g.strength) - 70.0
				if float(g.strength) <= 5.0: w.cells._end(g, "is broken up")
		"raid":
			if w.standoffs != null: w.standoffs.influence[by] = float(w.standoffs.influence[by]) + 8.0
			if w.support != null: w.support.change(on, -3.0)
			if by == 0: w.espionage.network[on] = minf(100.0, float(w.espionage.network.get(on, 0.0)) + 25.0)
		"zone":
			var q: Dictionary = w.disputes.of(by, on) if w.disputes != null else {}
			for kind in ["incident", "troops"]: if q.get("causes", {}).has(kind): q.causes.erase(kind)

func _close(o: Dictionary, how: String) -> void:
	list.erase(o)
	rest[key(int(o.by), int(o.on))] = w.game_time + REST / _pace()
	past.append([w.game_time, int(o.by), int(o.on), str(o.aim), how])
	if past.size() > 40: past.pop_front()
	recall(o)
	_seen.erase(o.id)
	if how != "war" and 0 in [int(o.by), int(o.on)] and not active(int(o.by), int(o.on)): w.engagement._stand_down(maxi(int(o.by), int(o.on)))

## It has become a war (diplomacy.declare_war).
func war_declared(a: int, b: int) -> void:
	for o in list.duplicate(): if (int(o.by) == a and int(o.on) == b) or (int(o.by) == b and int(o.on) == a): _close(o, "war")

## Peace between the two, or an end to everything.
func end_between(a: int, b: int) -> void:
	for o in list.duplicate(): if (int(o.by) == a and int(o.on) == b) or (int(o.by) == b and int(o.on) == a): _close(o, "stopped")

## The matter between the two is closed (disputes.gd): the blows are not counted any more.
func forget(a: int, b: int) -> void:
	blows.erase(key(a, b))
	blows.erase(key(b, a))
	due = due.filter(func(r): return not (int(r.by) in [a, b] and int(r.on) in [a, b]))

# ---------------------------------------------------------------- governments that choose for themselves

## Whether `id` would sooner strike and go home than go to war, by its policy: 0 to 1.
func leaning(id: int) -> float:
	return clampf(float(Doctrine.of(w, id).limited) + (w.staff.leaning(id) if w.get("staff") != null else 0.0), 0.0, 1.0)

func rival_aim(by: int, on: int) -> Array:
	var wants: Array = []
	if w.disputes != null:
		for c in w.disputes.causes(by, on): for a in ANSWERS.get(c[0], ["strike"]): if not a in wants: wants.append(a)
	if not "strike" in wants: wants.append("strike")
	var liked: Array = Doctrine.of(w, by).aims
	return wants.filter(func(a): return a in liked)

## A rival opens an operation if it has an aim, a target and the means. {} when it does not.
func rival_open(by: int, on: int, only := "") -> Dictionary:
	if not enabled() or blocked(by, on) != "" or busy(by): return {}
	for aim in ([only] if only != "" else rival_aim(by, on)):
		var mark := target_for(aim, by, on)
		if mark.is_empty(): continue
		if force_for(by, aim, mark.at, mark.get("building")).is_empty() and (on == 0 or mark.get("building") == null or aim == "raid" or not in_reach(by, mark.building)): continue
		return open(by, on, aim, mark)
	return {}

func capture() -> Dictionary:
	return {"list": list, "past": past, "rest": rest, "blows": blows, "due": due, "next": next_id}.duplicate(true)

func restore(data: Dictionary) -> void:
	_seen.clear()
	list = data.get("list", []).duplicate(true)
	past = data.get("past", []).duplicate(true)
	rest = data.get("rest", {}).duplicate(true)
	blows = data.get("blows", {}).duplicate(true)
	due = data.get("due", []).duplicate(true)
	for r in due: for k in ["by", "on", "depth"]: r[k] = int(r[k])
	next_id = int(data.get("next", 1))
	for o in list:
		for k in ["id", "by", "on", "extended", "sunk"]: o[k] = int(o[k])
		o.sent = false   # (who was sent is not kept: they are chosen again)

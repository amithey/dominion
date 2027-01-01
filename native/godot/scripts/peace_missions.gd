extends RefCounted
## What an army does in peacetime (native/GEOPOLITICS-2027-01-01.md): calls that appear on the map and are answered with the
## units you have. Nothing here is a fight.
##
##   relief      a town is struck by an earthquake, a flood, a storm or fire; troops or helicopters dig it out
##   buffer      two rivals stand against each other at a border; your soldiers stand between them until they calm down
##   evacuation  your citizens are caught in somebody else's war
##   patrol      pirates on a sea lane
##   exercise    not a call but your own idea: a drill with a friend, on your land or on theirs
##
## A call waits a while. Once you take it on, every nation at peace with you lets the troops through, a camp goes up at the
## place, and it is done when enough of the right units have stood there for long enough. A promise not kept costs credibility.

const Doctrine := preload("res://scripts/national_doctrine.gd")
const Factions := preload("res://scripts/factions.gd")
const Fires := preload("res://scripts/building_fires.gd")
const Reach := preload("res://scripts/site_reach.gd")
const STEP := 1.0
const MOST := 2                  # calls that wait for you at once
const FIRST_DISASTER := 300.0
const SPARED := 600.0            # no disaster strikes you before
const SEASON := 720.0
const MONEY := 500.0             # instead of troops
const DRILLED := 720.0           # how long an exercise deters
const KEEPERS := 400.0            # and between two calls for peacekeepers
const PIRATES := 600.0            # seconds between two calls against pirates
const WAIT := 150.0              # how long a call waits for an answer
## kind -> [title, units needed, seconds on the spot, how near, icon, what you gain]
const KINDS := {
	"relief": ["Disaster relief", 2, 45.0, 20.0, "supply", "Their friendship for a long time, a quarrel cooled, influence"],
	"buffer": ["Peacekeeping", 3, 120.0, 20.0, "crisis", "Their quarrel ends, influence and credibility, $300 from the UN"],
	"evacuation": ["Evacuation", 1, 20.0, 18.0, "citizens", "Your citizens come home and the people stand behind you"],
	"patrol": ["Pirate patrol", 1, 75.0, 45.0, "blockade", "$400 from the shipping companies, better relations along the lane"],
	"exercise": ["Joint exercise", 3, 60.0, 20.0, "battle", "Experience for your troops, relations +10, and others think twice for a season"],
}
const WHAT := {
	"relief": "Two ground units or one helicopter", "buffer": "Three ground units", "evacuation": "One ground unit or a helicopter",
	"patrol": "One warship", "exercise": "Three ground units with weapons"}
const DISASTERS := {
	"quake": ["an earthquake", "Earthquake", 0.42], "flood": ["a flood", "Flood", 0.30],
	"storm": ["a great storm", "Storm", 0.30], "fire": ["a wildfire", "Wildfire", 0.34]}
## What strikes each country most in life; the others get floods and storms.
const HAZARD := {
	"japan": ["quake", "storm"], "turkiye": ["quake", "fire"], "iran": ["quake", "flood"], "italy": ["quake", "flood"], "indonesia": ["quake", "flood"],
	"afghanistan": ["quake", "flood"], "pakistan": ["flood", "quake"], "syria": ["quake"], "china": ["quake", "flood"], "india": ["flood", "storm"],
	"usa": ["storm", "fire"], "australia": ["fire", "flood"], "france": ["storm", "fire"], "israel": ["fire", "quake"], "russia": ["fire", "flood"],
	"uk": ["storm", "flood"], "germany": ["flood", "storm"], "netherlands": ["storm", "flood"], "ukraine": ["flood", "storm"], "brazil": ["flood", "fire"],
	"south_korea": ["storm", "fire"], "north_korea": ["flood", "storm"], "ethiopia": ["flood"], "nigeria": ["flood"], "sudan": ["flood"],
	"south_sudan": ["flood"], "yemen": ["flood"], "houthis": ["flood"], "saudi": ["flood"], "egypt": ["storm", "flood"], "iraq": ["flood"]}

var w: Node
var list: Array = []       # {id, kind, state: open|going, at: [x, y, z], who, other, until, held, place, what, here}
var drilled := {}          # "a:b" -> game time until which the exercise of a and b deters others
var last_struck := {}      # nation -> game time of its last disaster
var done := {}             # kind -> how many of yours succeeded
var history: Array = []    # [game time, words]
var _next_disaster := FIRST_DISASTER
var _next_call := 200.0
var _next_rival := 260.0
var _pirates := 420.0
var _keepers := 0.0
var _id := 1
var _t := 0.0
var _camps := {}           # mission id -> Node3D

static var _stuff := {}    # meshes and materials of the camp, made once

func _init(world: Node) -> void:
	w = world

func enabled() -> bool:
	return w.disputes != null and w.disputes.enabled() and w.standoffs != null and w.towns != null and w.towns.enabled()

func _alive(id: int) -> bool:
	return id == 0 or not w.diplomacy.defeated(id)

func _name(id: int) -> String:
	return "you" if id == 0 else str(w.diplomacy.name_of(id))

func _log(text: String) -> void:
	history.append([int(w.game_time), text])
	if history.size() > 40: history.pop_front()

static func spot(m: Dictionary) -> Vector3:
	return Vector3(float(m.at[0]), float(m.at[1]), float(m.at[2]))

func by_id(id: int) -> Dictionary:
	for m in list:
		if int(m.id) == id: return m
	return {}

func open_calls() -> Array:
	return list.filter(func(m): return m.state == "open")

func running() -> Array:
	return list.filter(func(m): return m.state == "going")

func need(m: Dictionary) -> int:
	return int(KINDS[m.kind][1])

func seconds_left(m: Dictionary) -> int:
	return maxi(0, ceili(float(m.until) - w.game_time))

func title(m: Dictionary) -> String:
	return "%s at %s" % [DISASTERS[m.what][1] if m.kind == "relief" else KINDS[m.kind][0], m.place] if m.place != "" else str(KINDS[m.kind][0])

func words(m: Dictionary) -> String:
	match m.kind:
		"relief":
			if int(m.who) == 0: return "%s has struck %s. People are under the ruins: your own troops can dig them out." % [_cap(DISASTERS[m.what][0]), m.place]
			return "%s has struck %s in %s. People are under the ruins, and their own teams are not enough." % [_cap(DISASTERS[m.what][0]), m.place, _name(int(m.who))]
		"buffer": return "%s and %s quarrel over %s. Soldiers of a third nation between them would keep the guns quiet." % [_name(int(m.who)), _name(int(m.other)), m.what]
		"evacuation": return "%s is at war, and citizens of yours are caught in %s." % [_name(int(m.who)), m.place]
		"patrol": return "Pirates board ships on the lane off %s. The shipping companies ask for a warship." % (_name(int(m.who)) if int(m.who) > 0 else "your coast")
	return "Your army and the army of %s train together." % _name(int(m.who))

static func _cap(text: String) -> String:
	return text.left(1).to_upper() + text.substr(1)

# ---------------------------------------------------------------- units

func fits(kind: String, u: Dictionary) -> bool:
	if u.dead or not is_instance_valid(u.get("node")): return false
	if kind == "patrol": return w.reach.warship(u)
	if u.get("naval", false): return false
	if u.get("fly", false): return kind in ["relief", "evacuation"] and helicopter(u)
	if kind in ["buffer", "exercise"]: return u.dmg > 0.0
	return true

func helicopter(u: Dictionary) -> bool:
	return preload("res://scripts/additional_factions.gd").base(u.key) in Reach.HELICOPTERS or preload("res://scripts/airlift.gd").is_transport(u) and not preload("res://scripts/airlift.gd").is_ship(u)

## Your units on the spot, a helicopter counting for two.
func present(m: Dictionary) -> int:
	var at := spot(m)
	var near := float(KINDS[m.kind][3])
	var sum := 0
	for u in w.units:
		if int(u.owner) != 0 or not fits(m.kind, u): continue
		var p: Vector3 = u.node.position
		if Vector2(p.x - at.x, p.z - at.z).length() <= near: sum += 2 if u.get("fly", false) else 1
	return sum

## Whether units of yours could ever get there.
func reachable(kind: String, at: Vector3) -> bool:
	var mine: Array = w.units.filter(func(u): return int(u.owner) == 0 and fits(kind, u))
	if kind == "patrol": return not mine.is_empty()
	if mine.any(func(u): return u.get("fly", false)): return true
	var hall = w.ai.hq(0)
	if hall == null: return false
	var from: Vector3 = mine[0].node.position if not mine.is_empty() else w.land_point(hall.root.position + Vector3(12, 0, 0), 30.0)
	return not w.path_between(from, at).is_empty()

## The units you could spare: at rest first, then the nearest.
func spare(m: Dictionary) -> Array:
	var at := spot(m)
	var out: Array = w.units.filter(func(u): return int(u.owner) == 0 and fits(m.kind, u) and not u.has("peace_home") and u.get("target") == null)
	var far := func(u): return u.node.position.distance_to(at) + (0.0 if (u.get("path", []) as PackedVector3Array).is_empty() else 200.0)
	out.sort_custom(func(a, b): return far.call(a) < far.call(b))
	return out

## Sends the nearest units that can be spared, and takes the call on.
func send(m: Dictionary) -> String:
	if not m in list: return "It is over."
	var going := []
	var sum := present(m)
	for u in spare(m):
		if sum >= need(m): break
		if spot(m).distance_to(u.node.position) <= float(KINDS[m.kind][3]): continue
		going.append(u)
		sum += 2 if u.get("fly", false) else 1
	if sum < need(m): return "You need more units that are free: %s." % str(WHAT[m.kind]).to_lower()
	if m.state == "open": accept(m)
	for u in going: u.peace_home = u.node.position
	w.order_move(going, spot(m))
	return "%d %s on the way. They come home when it is done." % [going.size(), "unit is" if going.size() == 1 else "units are"] if not going.is_empty() else "They are there already."

## You take it on. Those at peace with you let the troops through.
func accept(m: Dictionary) -> String:
	if not m in list or m.state != "open": return ""
	m.state = "going"
	var far: float = 0.0
	var hall = w.ai.hq(0)
	if hall != null: far = hall.root.position.distance_to(spot(m))
	var window: float = far / 6.0 + float(KINDS[m.kind][2]) + 180.0
	m.until = w.game_time + window
	for i in range(1, w.diplomacy.n):
		if _alive(i) and not w.diplomacy.at_war(0, i): w.passage.grant(0, i, window + 90.0)
	_camp(m)
	w.diplomacy.changed.emit()
	return "%s. They let your troops through." % str(WHAT[m.kind])

func decline(m: Dictionary) -> String:
	if m.state == "open": _remove(m)
	return ""

## Money instead of troops, for a disaster abroad.
func pay(m: Dictionary) -> String:
	if m.kind != "relief" or int(m.who) == 0 or not m in list: return ""
	if not w.economy.pay({"money": MONEY}): return "It takes $%d." % int(MONEY)
	w.market.ai_nation(int(m.who)).money += MONEY
	w.aid.thanked(0, int(m.who), 9.0, 3.0)
	_cool(0, int(m.who), 10.0)
	_log("you send money to %s after %s" % [_name(int(m.who)), DISASTERS[m.what][0]])
	_remove(m)
	return "Your money reaches %s. Relations %+d." % [m.place, int(w.diplomacy.rel(0, int(m.who)))]

# ---------------------------------------------------------------- calls

func _add(kind: String, at: Vector3, who: int, place: String, what := "", other := -1, wait := WAIT) -> Dictionary:
	var m := {"id": _id, "kind": kind, "state": "open", "at": [at.x, at.y, at.z], "who": who, "other": other, "until": w.game_time + wait, "held": 0.0, "place": place, "what": what, "here": 0}
	_id += 1
	list.append(m)
	return m

func _remove(m: Dictionary) -> void:
	list.erase(m)
	var camp = _camps.get(int(m.id))
	if is_instance_valid(camp): camp.queue_free()
	_camps.erase(int(m.id))
	w.diplomacy.changed.emit()

## Open ground beside a place, or INF.
func _beside(at: Vector3, near := 14.0) -> Vector3:
	for r in [near, near + 8.0, near + 16.0, near + 26.0]:
		for k in range(12):
			var p: Vector3 = at + Vector3.FORWARD.rotated(Vector3.UP, k * TAU / 12.0) * r
			if w.open_ground(p) and not w.is_water(p) and not w.buildings.any(func(b): return not b.dead and b.root.position.distance_to(p) < float(b.footprint) * 0.6 + 3.0): return Vector3(p.x, w.height_at(p.x, p.z), p.z)
	return Vector3.INF

func _peace() -> bool:
	return w.diplomacy.enemies_of(0).is_empty()

## A call of one kind if the world gives cause for it now.
func offer(kind: String) -> Dictionary:
	match kind:
		"buffer":
			if w.game_time < _keepers: return {}
			w.disputes._touch()
			for t in w.accords.troubles(0):
				if t.war or buffered(t.a, t.b) or float(t.heat) < 30.0: continue
				var where = w.disputes._touching.get(w.disputes.key(t.a, t.b))
				if where == null: where = w.standoffs._border(t.a, t.b)   # (no common border: the edge of one that faces the other)
				if where == null or w.diplomacy.at_war(0, t.a) or w.diplomacy.at_war(0, t.b) or minf(w.diplomacy.rel(0, t.a), w.diplomacy.rel(0, t.b)) < -55.0: continue
				var at := _beside(where, 2.0)
				if at == Vector3.INF or not reachable(kind, at): continue
				_keepers = w.game_time + KEEPERS
				return _add(kind, at, t.a, w.disputes._place(at), t.over if t.over != "" else "their border", t.b)
		"evacuation":
			for a in range(1, w.diplomacy.n):
				if not _alive(a) or w.diplomacy.at_war(0, a) or not w.diplomacy.enemies_of(a).any(func(e): return e > 0): continue
				var halls: Array = w.towns.halls(a)
				if halls.is_empty(): continue
				var hall: Dictionary = halls.pick_random()
				var at := _beside(hall.root.position, 18.0)
				if at != Vector3.INF and reachable(kind, at): return _add(kind, at, a, w.towns.name_of(hall))
		"patrol":
			if w.reach.ships(0).is_empty() or w.game_time < _pirates: return {}
			var coasts: Array = range(w.diplomacy.n).filter(func(i): return _alive(i) and not w.diplomacy.at_war(0, i))
			coasts.shuffle()
			for i in coasts.slice(0, 3):
				var at: Vector3 = w.reach.station(i)
				if at == Vector3.INF: continue
				_pirates = w.game_time + PIRATES
				return _add(kind, at, i, "")
	return {}

## A friend agrees to train with you when relations are good or you share a bloc.
func exercise_blocked(with: int) -> String:
	if not enabled(): return "Not in this kind of match"
	if not _alive(with): return "There is no army"
	if w.diplomacy.rel(0, with) < 25.0 and not w.diplomacy.allied(0, with): return "It takes relations of +25, or an alliance"
	if not _peace(): return "Your army is at war"
	if not w.diplomacy.enemies_of(with).is_empty(): return "Their army is at war"
	if float(drilled.get(w.disputes.key(0, with), -1.0)) > w.game_time: return "You trained together this season"
	return "You have a task under way" if list.any(func(m): return m.kind == "exercise") else ""

func exercise(with: int, abroad: bool) -> String:
	var why := exercise_blocked(with)
	if why != "": return why + "."
	var hall = w.ai.hq(with if abroad else 0)
	if hall == null: return "There is no place for it."
	var at := _beside(hall.root.position, 46.0)
	if at == Vector3.INF or not reachable("exercise", at): return "Your troops cannot get there by land." if abroad else "There is no open ground for it."
	var m := _add("exercise", at, with, "%s" % w.towns.name_of(hall), "abroad" if abroad else "home")
	accept(m)
	_guests(m)
	if Doctrine.movement(w, with): w.standoffs.trust(0, -4.0, "you train with an armed movement")
	var said := send(m)
	return "%s agrees. %s" % [_name(with), said]

## Their troops come too, when they stand idle at home.
func _guests(m: Dictionary) -> void:
	var at := spot(m)
	var theirs: Array = w.units.filter(func(u): return int(u.owner) == int(m.who) and fits("exercise", u) and u.get("target") == null and (u.get("path", []) as PackedVector3Array).is_empty())
	theirs.sort_custom(func(a, b): return a.node.position.distance_to(at) < b.node.position.distance_to(at))
	theirs = theirs.slice(0, 3)
	if theirs.is_empty() or w.path_between(theirs[0].node.position, at).is_empty(): return
	w.passage.grant(int(m.who), 0, 420.0)
	for u in theirs: u.peace_home = u.node.position
	w.order_move(theirs, at + Vector3(6, 0, 0))

# ---------------------------------------------------------------- disasters

func strike(id: int, what := "") -> Dictionary:
	var halls: Array = w.towns.halls(id)
	if halls.is_empty(): return {}
	var town: Dictionary = halls.pick_random()
	var kinds: Array = HAZARD.get(Factions.identity(w, id), ["flood", "storm"])
	if what == "": what = kinds.pick_random()
	last_struck[id] = w.game_time
	var hit: Array = w.towns.buildings_of(town).filter(func(b): return b.built and not b.key in ["hq", "cityCenter", "villageCenter"])
	hit.shuffle()
	var count := 0
	for b in hit.slice(0, maxi(2, ceili(hit.size() / 3.0))):
		b.hp = maxf(float(b.max_hp) * 0.3, float(b.hp) - float(b.max_hp) * float(DISASTERS[what][2]) * randf_range(0.7, 1.15))
		Fires.sync_damage_state(w, b)
		if count < 5: w.effects.collapse_dust(b.root.position, maxf(2.0, float(b.footprint) * 0.4), Color("8f8678") if what != "flood" else Color("7d8a8c"), 0.5)
		count += 1
	if what == "quake": w.effects.shake.emit(1.2, town.root.position)
	var place: String = w.towns.name_of(town)
	_log("%s strikes %s" % [DISASTERS[what][0], place])
	var at := _beside(town.root.position, 16.0)
	if id == 0:
		w.hud.notice("DISASTER: %s strikes %s. %d buildings are damaged. Send troops to dig people out." % [DISASTERS[what][0], place, count], town.root.position)
		_others_help(place, what)
		if at == Vector3.INF: return {}
		var own := _add("relief", at, 0, place, what, -1, 240.0)
		own.state = "going"
		_camp(own)
		return own
	w.hud.notice("World news: %s strikes %s in %s." % [DISASTERS[what][0], place, _name(id)], town.root.position)
	_friends_help(id)
	if at == Vector3.INF or w.diplomacy.at_war(0, id) or w.diplomacy.rel(0, id) < -70.0: return {}
	return _add("relief", at, id, place, what, -1, 180.0)

## Who sends help to whom when it is not about you.
func _friends_help(id: int) -> void:
	for by in range(1, w.diplomacy.n):
		if by == id or not _alive(by) or w.diplomacy.at_war(by, id): continue
		var quarrel: float = w.disputes.heat(by, id)
		if w.diplomacy.rel(by, id) < 20.0 and not (quarrel >= w.disputes.DISPUTE and randf() < 0.35): continue
		if float(w.market.ai_nation(by).money) < 1200.0: continue
		w.market.ai_nation(by).money -= 400.0
		w.market.ai_nation(id).money += 400.0
		w.aid.thanked(by, id, 7.0, 2.0)
		if quarrel >= w.disputes.DISPUTE:
			_cool(by, id, 22.0)
			w.hud.notice("World news: %s sends rescue teams to %s, whatever stood between them." % [_name(by), _name(id)])

func _others_help(place: String, what: String) -> void:
	var friends := []
	var offered := false
	for by in range(1, w.diplomacy.n):
		if not _alive(by) or w.diplomacy.at_war(by, 0): continue
		if w.diplomacy.rel(by, 0) >= 20.0 and friends.size() < 2 and float(w.market.ai_nation(by).money) > 900.0:
			w.market.ai_nation(by).money -= 300.0
			w.economy.refund({"money": 300.0})
			w.aid.thanked(by, 0, 4.0, 1.0)
			friends.append(_name(by))
		elif not offered and w.disputes.heat(0, by) >= w.disputes.DISPUTE and not w.standoffs.involves(by) and float(Doctrine.of(w, by).talk) >= 0.3:
			offered = true
			w.hud.choose("%s OFFERS RESCUE TEAMS" % _name(by).to_upper(), "After %s at %s, %s offers to send rescue teams, although you are in a quarrel." % [DISASTERS[what][0], place, _name(by)], [
				["Let them in", "good", func():
					_cool(0, by, 25.0)
					w.diplomacy.change(0, by, 10.0)
					for m in list: if m.kind == "relief" and int(m.who) == 0: m.held = float(m.held) + 20.0
					w.hud.notice("Teams from %s work in %s. The quarrel has cooled." % [_name(by), place]), "The quarrel cools, and the rescue goes faster"],
				["Refuse", "", func(): w.diplomacy.change(0, by, -4.0), "They take it badly"]])
	if not friends.is_empty(): w.hud.notice("Help arrives from %s: $%d." % [" and ".join(PackedStringArray(friends)), 300 * friends.size()])

func _cool(a: int, b: int, amount: float) -> void:
	var q: Dictionary = w.disputes.of(a, b)
	if q.is_empty(): return
	q.heat = maxf(0.0, float(q.heat) - amount)
	q.hot = 0.0

# ---------------------------------------------------------------- what the other systems ask

## Soldiers stand between a and b: no shots at that border (disputes.incident).
func buffered(a: int, b: int) -> bool:
	return list.any(func(m): return m.kind == "buffer" and m.state == "going" and int(m.here) >= need(m) and [int(m.who), int(m.other)] in [[a, b], [b, a]])

## An army that has just trained with a friend is not attacked lightly (diplomacy.ai_wants_war).
func deters(id: int, other: int) -> bool:
	for k in drilled:
		if float(drilled[k]) <= w.game_time: continue
		var a := int(k.get_slice(":", 0))
		var b := int(k.get_slice(":", 1))
		if not other in [a, b] or id in [a, b]: continue
		if (w.diplomacy.army_strength(other) + w.diplomacy.army_strength(b if other == a else a) * 0.5) * 1.2 > w.diplomacy.army_strength(id): return true
	return false

# ---------------------------------------------------------------- time

func update(delta: float) -> void:
	if not enabled() or w.match_stopped(): return
	_t += delta
	if _t < STEP: return
	var dt := _t
	_t = 0.0
	step(dt)

func step(dt: float) -> void:
	for m in list.duplicate(): _live(m, dt)
	var pace: float = maxf(float(w.diplomacy.speed), 0.1)
	_next_disaster -= dt * pace
	if _next_disaster <= 0.0:
		_next_disaster = randf_range(280.0, 460.0)
		_disaster()
	_next_call -= dt * pace
	if _next_call <= 0.0:
		_next_call = 40.0             # (nothing to call for now: look again soon)
		if _peace() and list.size() < MOST:
			for k in ["evacuation", "buffer", "patrol"]:
				var m := offer(k)
				if not m.is_empty():
					_next_call = randf_range(150.0, 260.0)
					w.hud.notice("A call for help: %s. %s" % [title(m).to_lower() if m.place == "" else title(m), words(m)], spot(m))
					break
	_next_rival -= dt * pace
	if _next_rival <= 0.0:
		_next_rival = randf_range(260.0, 420.0)
		_rivals_train()

func _disaster() -> void:
	var who: Array = range(w.diplomacy.n).filter(func(i): return _alive(i) and w.game_time - float(last_struck.get(i, -INF)) > SEASON and (i != 0 or (w.game_time > SPARED and _peace())))
	if who.is_empty() or list.filter(func(m): return m.kind == "relief").size() >= MOST: return
	strike(who.pick_random())

func _live(m: Dictionary, dt: float) -> void:
	var who := int(m.who)
	if not _alive(who) or who > 0 and w.diplomacy.at_war(0, who) or m.kind == "buffer" and (w.diplomacy.at_war(0, int(m.other)) or w.diplomacy.at_war(who, int(m.other))):
		if m.state == "going": w.hud.notice("%s is called off: there is war." % KINDS[m.kind][0])
		_home(m)
		_remove(m)
		return
	if m.state == "going":
		m.here = present(m)
		if int(m.here) >= need(m):
			m.held = float(m.held) + dt
			if m.kind == "buffer": _cool(who, int(m.other), 0.2 * dt)
			if float(m.held) >= float(KINDS[m.kind][2]):
				_done(m)
				return
		_sign(m)
	if w.game_time < float(m.until) or int(m.here) >= need(m): return
	if m.state == "going" and not (m.kind == "relief" and who == 0):
		w.standoffs.trust(0, -4.0, "you promised help and it did not come")
		if who > 0: w.diplomacy.change(0, who, -4.0)
		w.hud.notice("%s: your troops did not come in time." % title(m))
		_log("your help does not come in time: %s" % title(m).to_lower())
	_home(m)
	_remove(m)

func _done(m: Dictionary) -> void:
	var who := int(m.who)
	var S: RefCounted = w.standoffs
	done[m.kind] = int(done.get(m.kind, 0)) + 1
	var said := ""
	match m.kind:
		"relief":
			for hall in w.towns.halls(who):
				if w.towns.name_of(hall) != m.place: continue
				for b in w.towns.buildings_of(hall):
					if not b.built: continue
					b.hp = minf(float(b.max_hp), float(b.hp) + float(b.max_hp) * 0.45)
					Fires.sync_damage_state(w, b)
			if who == 0:
				if w.support != null: w.support.change(0, 5.0)
				if w.politics != null: w.politics.please("citizens", 4.0, 0)
				said = "The rescue at %s is done. People saw who came for them." % m.place
			else:
				w.aid.thanked(0, who, 16.0, 6.0)
				_cool(0, who, 25.0)
				S.trust(0, 3.0, "")
				if w.support != null: w.support.change(0, 2.0)
				said = "The rescue at %s is done. %s will not forget who came (relations %+d)." % [m.place, _name(who), int(w.diplomacy.rel(0, who))]
		"buffer":
			w.disputes.settle(who, int(m.other))
			for side in [who, int(m.other)]: w.diplomacy.change(0, side, 8.0)
			S.influence[0] = minf(100.0, float(S.influence[0]) + 14.0)
			S.trust(0, 5.0, "your soldiers kept the peace")
			w.economy.refund({"money": 300.0})
			w.accords.peaces[0] = int(w.accords.peaces.get(0, 0)) + 1
			said = "%s and %s pull back from the border. Your soldiers kept the peace, and the UN pays $300." % [_name(who), _name(int(m.other))]
		"evacuation":
			w.economy.civilians = minf(float(w.economy.civ_cap), float(w.economy.civilians) + 10.0)
			if w.support != null: w.support.change(0, 6.0)
			said = "Your citizens are out of %s and on the way home." % m.place
		"patrol":
			w.economy.refund({"money": 400.0})
			if who > 0: w.diplomacy.change(0, who, 5.0)
			S.influence[0] = minf(100.0, float(S.influence[0]) + 5.0)
			said = "The sea lane is safe again. The shipping companies pay $400."
		"exercise":
			for u in w.units:
				if int(u.owner) in [0, who] and fits("exercise", u) and spot(m).distance_to(u.node.position) <= float(KINDS.exercise[3]) + 8.0: w.Vet.add(w, u, float(u.max_hp) * 0.8)
			w.diplomacy.change(0, who, 10.0)
			_bond(0, who)
			said = "The exercise with %s is over. Your troops learned from it, and others saw it." % _name(who)
	_log(said.get_slice(".", 0).left(1).to_lower() + said.get_slice(".", 0).substr(1))
	w.hud.notice(said, spot(m))
	_home(m)
	_remove(m)

func _bond(a: int, b: int) -> void:
	drilled[w.disputes.key(a, b)] = w.game_time + DRILLED
	var bloc: Dictionary = w.blocs.of(a, "defence")
	if not bloc.is_empty() and b in bloc.members: bloc.cohesion = minf(100.0, float(bloc.cohesion) + 10.0)

## Those who were sent go back where they came from.
func _home(m: Dictionary) -> void:
	for u in w.units:
		if not u.has("peace_home") or u.dead or not int(u.owner) in [0, int(m.who)] or spot(m).distance_to(u.node.position) > 400.0: continue
		if int(u.owner) != 0 and m.kind != "exercise": continue
		if list.any(func(o): return not is_same(o, m) and o.state == "going" and spot(o).distance_to(u.node.position) < spot(m).distance_to(u.node.position)): continue
		var back: Vector3 = u.peace_home
		u.erase("peace_home")
		w.order_move([u], back)

## Friends among the rivals train together too; their rivals see it.
func _rivals_train() -> void:
	var pairs := []
	for a in range(1, w.diplomacy.n):
		for b in range(a + 1, w.diplomacy.n):
			if not _alive(a) or not _alive(b) or not w.diplomacy.enemies_of(a).is_empty() or not w.diplomacy.enemies_of(b).is_empty(): continue
			if float(drilled.get(w.disputes.key(a, b), -1.0)) > w.game_time: continue
			if w.diplomacy.allied(a, b) or w.diplomacy.rel(a, b) >= 45.0: pairs.append([a, b])
	if pairs.is_empty(): return
	var p: Array = pairs.pick_random()
	_bond(p[0], p[1])
	w.diplomacy.change(p[0], p[1], 6.0)
	_log("%s and %s train together" % [_name(p[0]), _name(p[1])])
	w.hud.notice("World news: %s and %s hold a joint exercise." % [_name(p[0]), _name(p[1])])

# ---------------------------------------------------------------- the camp on the map

static func _make() -> void:
	if not _stuff.is_empty(): return
	var tent := PrismMesh.new()
	tent.size = Vector3(3.4, 2.0, 4.4)
	var crate := BoxMesh.new()
	crate.size = Vector3(1.1, 0.9, 1.1)
	var pole := CylinderMesh.new()
	pole.top_radius = 0.07
	pole.bottom_radius = 0.09
	pole.height = 7.0
	pole.radial_segments = 6
	var flag := BoxMesh.new()
	flag.size = Vector3(2.2, 1.3, 0.05)
	var ring := BoxMesh.new()      # one dash of the circle on the ground
	ring.size = Vector3(1.9, 0.12, 0.28)
	_stuff = {"tent": tent, "crate": crate, "pole": pole, "flag": flag, "ring": ring}
	for c in [["white", "e6e2d6"], ["khaki", "8d8563"], ["steel", "8c9296"], ["blue", "4b93d6"], ["red", "c8483c"]]:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(c[1])
		mat.roughness = 0.9
		_stuff[c[0]] = mat
	var line := StandardMaterial3D.new()
	line.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	line.albedo_color = Color("8fc7ee")
	_stuff.line = line

func _camp(m: Dictionary) -> void:
	if is_instance_valid(_camps.get(int(m.id))): return
	_make()
	var at := spot(m)
	var root := Node3D.new()
	root.name = "PeaceCamp%d" % int(m.id)
	w.add_child(root)
	root.position = at
	_camps[int(m.id)] = root
	var put := func(mesh: String, mat: String, p: Vector3, turn := 0.0) -> MeshInstance3D:
		var mi := MeshInstance3D.new()
		mi.mesh = _stuff[mesh]
		mi.material_override = _stuff[mat]
		var ground := 0.0 if m.kind == "patrol" else float(w.height_at(at.x + p.x, at.z + p.z)) - at.y
		mi.position = p + Vector3.UP * ground
		mi.rotation.y = turn
		root.add_child(mi)
		return mi
	var near := float(KINDS[m.kind][3])
	var dashes := int(TAU * near / 3.4)
	for i in range(dashes):        # (each lies on the ground where it is)
		var a := i * TAU / dashes
		put.call("ring", "line", Vector3(sin(a) * near, 0.3, cos(a) * near), a).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if m.kind != "patrol":
		var cloth := "white" if m.kind in ["relief", "evacuation"] else "khaki"
		for i in range(4): put.call("tent", cloth, Vector3(-4.5 + i * 3.9 if i < 2 else -4.5 + (i - 2) * 3.9, 1.0, -3.0 if i < 2 else 3.4), 0.05 * i)
		for p in [Vector3(4.6, 0.45, -2.0), Vector3(5.8, 0.45, -1.6), Vector3(5.1, 1.35, -1.8), Vector3(5.0, 0.45, 2.4)]: put.call("crate", "steel" if p.y < 1.0 else "khaki", p, p.x)
		put.call("pole", "steel", Vector3(3.4, 3.5, 0.4))
		put.call("flag", "red" if m.kind == "relief" else "blue", Vector3(4.55, 6.2, 0.4))
	var sign := Label3D.new()
	sign.name = "Sign"
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign.font_size = 40
	sign.outline_size = 12
	sign.pixel_size = 0.0007
	sign.fixed_size = true
	sign.no_depth_test = true
	sign.modulate = Color("e9f2f7")
	sign.position = Vector3(0, 9.0, 0)
	root.add_child(sign)
	_sign(m)

func _sign(m: Dictionary) -> void:
	var camp = _camps.get(int(m.id))
	if not is_instance_valid(camp):
		_camp(m)
		return
	var on := int(m.here) >= need(m)
	camp.get_node("Sign").text = "%s\n%s" % [KINDS[m.kind][0], "%d%%" % roundi(float(m.held) / float(KINDS[m.kind][2]) * 100.0) if on else "%d of %d units" % [int(m.here), need(m)]]

func clear() -> void:
	for id in _camps:
		if is_instance_valid(_camps[id]): _camps[id].queue_free()
	_camps.clear()

# ---------------------------------------------------------------- saves

func capture() -> Dictionary:
	return {"list": list, "drilled": drilled, "struck": last_struck, "done": done, "history": history, "next": [_next_disaster, _next_call, _next_rival, _pirates, _keepers], "id": _id}.duplicate(true)

func restore(data: Dictionary) -> void:
	clear()
	list = data.get("list", []).duplicate(true)
	for m in list:
		for k in ["id", "who", "other", "here"]: m[k] = int(m[k])
	drilled = data.get("drilled", {}).duplicate(true)
	done = data.get("done", {}).duplicate(true)
	history = data.get("history", []).duplicate(true)
	last_struck.clear()
	for k in data.get("struck", {}): last_struck[int(k)] = float(data.struck[k])
	var next: Array = data.get("next", [FIRST_DISASTER, 200.0, 260.0, 420.0, 0.0])
	_next_disaster = float(next[0])
	_next_call = float(next[1])
	_next_rival = float(next[2])
	_pirates = float(next[3])
	_keepers = float(next[4])
	_id = int(data.get("id", 1))
	for m in list: if m.state == "going": _camp(m)

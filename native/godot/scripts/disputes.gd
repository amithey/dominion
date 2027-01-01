extends RefCounted
## Why nations fall out, and what has to happen before they fight (native/WORLD-2026-12-26.md).
##
## A quarrel between two nations has causes, each with a name, a weight and a side that is to blame (or none). They come from
## deeds (a spy caught, a strike across the border, a war without cause), from how things stand (sanctions, a blockade, troops
## on foreign soil, towns taken, an old enmity, one nation grown far stronger than all) and, now and then, from the ordinary
## friction of neighbours: a border, a seam of ore, fishing grounds, tariffs.
##
## Causes push a quarrel's heat up toward their sum, slowly; without them it cools. On the way there are incidents and there are
## talks, and most quarrels end in talks. Only one that has reached `WAR`, and stayed there, with a cause against the other side,
## can end in war, and then a government still asks whether it is strong enough, free of other wars and backed by its people.
## It makes a demand first (standoffs.gd, ai_statecraft.gd). After a war there is a truce of a season.
##
## In between, governments spend on peace: science, trade, their own people, friendships (`_programme`).

const Doctrine := preload("res://scripts/national_doctrine.gd")
const Policies := preload("res://scripts/national_policies.gd")
const RegimeChange := preload("res://scripts/regime_change.gd")
const Daylight := preload("res://scripts/daylight.gd")
const SEASON := Daylight.SEASON_LENGTH
const STEP := 5.0
const DISPUTE := 22.0          # a quarrel the world has heard of
const TENSE := 48.0            # ambassadors are recalled, sanctions come, armies grow
const WAR := 75.0              # war can come of it
const HOLD := 45.0             # and only after it has stood there so long
const RISE := 12.0             # heat a minute, at most
const FALL := 7.0
const NEW_EVERY := 230.0       # seconds between new quarrels in the world, five nations; more nations, more often
const TURN := 75.0             # between two turns of one quarrel: talks, an incident, or nothing
const FIRST_WAR := {"easy": 1200.0, "normal": 900.0, "hard": 660.0}   # no rival starts a war before
const DEEDS := {               # [weight, seconds it is remembered, words, what is demanded for it]
	"border": [30.0, 900.0, "the border at %s", "province"],
	"ore": [28.0, 900.0, "the ore and oil at %s", "province"],
	"fishing": [22.0, 720.0, "fishing grounds", "reparations"],
	"tariffs": [22.0, 720.0, "tariffs", "reparations"],
	"minority": [26.0, 900.0, "the rights of its people at %s", "province"],
	"claim": [28.0, 900.0, "rival claims to %s", "province"],
	"shipping": [28.0, 900.0, "attacks on shipping", "reparations"],
	"incident": [13.0, 540.0, "shots at the border", "reparations"],
	"spy": [22.0, 720.0, "spies", "reparations"],
	"strike": [45.0, 1080.0, "a strike across the border", "demilitarise"],
	"betrayal": [40.0, 1080.0, "a broken pact", "reparations"],
	"aggressor": [18.0, 720.0, "a war of aggression", "demilitarise"],
	"test": [14.0, 540.0, "nuclear tests", "demilitarise"],
	"shelter": [20.0, 660.0, "the shelter it gives to armed groups", "reparations"],
	"wmd": [45.0, 1440.0, "the use of forbidden weapons", "demilitarise"],
	"arming": [22.0, 720.0, "weapons for its enemies", "reparations"],
	"insult": [12.0, 480.0, "a demand refused", "reparations"],
	"treaty": [26.0, 720.0, "a broken treaty", "reparations"],
}
## What sours a quarrel, but is not worth a war by itself: there has to be something it is about.
const THIN := ["tariffs", "fishing", "sanctions", "incident", "insult", "enmity", "power", "treaty"]
const FRICTION := ["border", "ore", "minority", "claim", "shipping", "fishing", "tariffs"]
const STANDING := {            # words, what is demanded for it
	"sanctions": ["sanctions", "sanctions"], "blockade": ["a blockade", "sanctions"], "troops": ["troops on its soil", "demilitarise"],
	"towns": ["the towns it lost", "province"], "ally": ["an attack on its friend", "demilitarise"], "power": ["the other's growing power", "demilitarise"],
	"enmity": ["an old enmity", "reparations"],
}
## The same causes as whole sentences to the player: [when you are to blame, when they are, when nobody is].
const SAYS := {
	"border": ["", "", "You both want the border at %s."], "ore": ["", "", "You both want the ore and oil at %s."], "fishing": ["", "", "You argue over fishing grounds."],
	"tariffs": ["", "", "You argue over taxes on trade."], "minority": ["", "", "You argue over the rights of its people at %s."], "claim": ["", "", "You both claim %s."],
	"shipping": ["Ships of theirs were attacked at sea.", "Ships of yours were attacked at sea.", "Ships were attacked at sea."], "incident": ["", "", "Shots were fired at the border."],
	"spy": ["They caught your spies.", "You caught their spies.", "Spies were caught."], "strike": ["You struck across their border.", "They struck across your border.", "There was a strike across the border."],
	"betrayal": ["You broke a pact.", "They broke a pact.", "A pact was broken."], "aggressor": ["You started a war.", "They started a war.", "There is a war of aggression."],
	"test": ["You tested nuclear weapons.", "They tested nuclear weapons.", "Nuclear weapons were tested."], "shelter": ["Armed groups hide in your country.", "Armed groups hide in their country.", "Armed groups find shelter."],
	"wmd": ["You used forbidden weapons.", "They used forbidden weapons.", "Forbidden weapons were used."], "arming": ["You sent weapons to their enemies.", "They sent weapons to your enemies.", "Weapons go to enemies."],
	"insult": ["You refused what they demanded.", "They refused what you demanded.", "A demand was refused."], "sanctions": ["You hold sanctions against them.", "They hold sanctions against you.", "There are sanctions."],
	"blockade": ["You closed their sea.", "They closed your sea.", "There is a blockade."], "troops": ["Your troops stand on their land.", "Their troops stand on your land.", "Troops stand on foreign land."],
	"towns": ["You hold towns that were theirs.", "They hold towns that were yours.", "Towns changed hands."], "ally": ["You attacked a friend of theirs.", "They attacked a friend of yours.", "A friend was attacked."],
	"power": ["They fear how strong you have grown.", "You fear how strong they have grown.", "One of you has grown very strong."], "treaty": ["You broke a treaty.", "They broke a treaty.", "A treaty was broken."], "enmity": ["", "", "You are old enemies."],
}
const PROGRAMME_COST := 900.0
const SCIENCE := 0.06            # of a technology level, for the smallest science programme; the last levels cost more (research.gd)
const PROGRAMME_EVERY := 170.0
const TALK_COST := 8.0
const CONCESSION := 300.0

var w: Node
var quarrels := {}             # "a:b" -> {heat, stage, since, hot, next, told, causes: {kind: {by, weight, until, at}}}
var base := {}                 # "a:b" -> where relations rest when nothing is the matter
var truce := {}                # "a:b" -> until
var growth := {}               # nation -> what its programmes added to its income
var next_new := 210.0
var history: Array = []        # [game time, a, b, what]: why each war began, how each quarrel ended
var _t := 0.0
var _touching := {}            # "a:b" -> a place on their border
var _touch_at := -1.0
var _next := {}                # nation -> its next programme

func _init(world: Node) -> void:
	w = world

func enabled() -> bool:
	return w.diplomacy != null and w.ai != null and not w.MatchSetup.passive(w.match_config) and not (w.modes != null and w.modes.active())

static func key(a: int, b: int) -> String:
	return "%d:%d" % [mini(a, b), maxi(a, b)]

func _alive(id: int) -> bool:
	return id == 0 or not w.diplomacy.defeated(id)

func _pace() -> float:
	return maxf(float(w.diplomacy.speed), 0.1)

func of(a: int, b: int) -> Dictionary:
	return quarrels.get(key(a, b), {})

func heat(a: int, b: int) -> float:
	return float(of(a, b).get("heat", 0.0))

## The hottest quarrel nation `id` has.
func tension(id: int) -> float:
	var most := 0.0
	for i in range(w.diplomacy.n):
		if i != id and _alive(i): most = maxf(most, heat(id, i))
	return most

func _open(a: int, b: int) -> Dictionary:
	var k := key(a, b)
	if not quarrels.has(k): quarrels[k] = {"heat": 0.0, "hot": 0.0, "next": w.game_time + TURN * randf_range(0.6, 1.2) / _pace(), "told": 0, "causes": {}}
	return quarrels[k]

# ---------------------------------------------------------------- causes

## `by` did something to `on` that will be remembered. by -1: nobody's fault.
func note(by: int, on: int, kind: String, place := "", owner := -2) -> void:
	if by == on or by < 0 or on < 0 or not DEEDS.has(kind) or not enabled(): return
	var q := _open(by, on)
	var was: Dictionary = q.causes.get(kind, {})
	# The same again weighs more, up to twice as much.
	var weight := minf(float(DEEDS[kind][0]) * 2.0, float(was.get("weight", 0.0)) * 0.6 + float(DEEDS[kind][0]))
	q.causes[kind] = {"by": by if owner == -2 else owner, "weight": weight, "until": w.game_time + float(DEEDS[kind][1]) / _pace(), "at": place, "since": w.game_time}
	if kind == "strike": truce.erase(key(by, on))   # (whoever strikes ends the truce)

func _stand(q: Dictionary, kind: String, by: int, weight: float) -> void:
	q.causes[kind] = {"by": by, "weight": weight, "until": w.game_time + STEP * 2.5, "at": "", "since": float(q.causes.get(kind, {}).get("since", w.game_time))}

func words_of(kind: String, c: Dictionary) -> String:
	if STANDING.has(kind): return STANDING[kind][0]
	var text: String = DEEDS[kind][2]
	if not text.contains("%s"): return text
	return text % str(c.at) if str(c.at) != "" else text.replace(" at %s", "")

## How much a cause counts as what a quarrel is about: shots at the border are about something else.
func _rank(kind: String, c: Dictionary) -> float:
	return float(c.weight) * (0.35 if kind in ["incident", "insult"] else (0.7 if kind in ["enmity", "sanctions"] else 1.0))

## The causes `a` holds against `b`, the heaviest first: [[kind, cause]].
func causes(a: int, b: int) -> Array:
	var q := of(a, b)
	if q.is_empty(): return []
	var out: Array = q.causes.keys().filter(func(k): return int(q.causes[k].by) != a and float(q.causes[k].until) > w.game_time).map(func(k): return [k, q.causes[k]])
	out.sort_custom(func(x, y): return _rank(x[0], x[1]) > _rank(y[0], y[1]))
	return out

## In a few words, what `a` could go to war with `b` for now; "" when it has no cause that would be believed.
func cause(a: int, b: int, from := WAR) -> String:
	if float(truce.get(key(a, b), -1.0)) > w.game_time: return ""
	var list := causes(a, b).filter(func(c): return not c[0] in THIN)
	if list.is_empty(): return ""
	var strong: bool = list.any(func(c): return c[0] in ["strike", "blockade", "ally", "betrayal", "wmd"])
	return words_of(list[0][0], list[0][1]) if strong or heat(a, b) >= from else ""

func demand_for(a: int, b: int) -> String:
	var list := causes(a, b)
	if list.is_empty(): return "reparations"
	var kind: String = list[0][0]
	return STANDING[kind][1] if STANDING.has(kind) else DEEDS[kind][3]

## How things stand between nations now, apart from what was done.
func _standing() -> void:
	var d: Node = w.diplomacy
	for p in Policies.list(w):
		if int(p.at) < 0 or not Policies.against(p) or d.at_war(p.by, p.at) or not _alive(p.by) or not _alive(p.at): continue
		_stand(_open(p.by, p.at), "sanctions", int(p.by), 14.0)
	if w.reach != null:
		for b in w.reach.blockades: _stand(_open(int(b.by), int(b.on)), "blockade", int(b.by), 34.0)
	if w.towns != null and w.towns.enabled():
		for hall in w.towns.halls():
			var r: Dictionary = w.towns.of(hall)
			if int(r.founder) != int(hall.owner) and w.towns.occupied(hall) and _alive(int(r.founder)): _stand(_open(int(r.founder), int(hall.owner)), "towns", int(hall.owner), 24.0)
	var foreign := {}
	for u in w.units:
		if u.dead or u.dmg <= 0.0 or u.get("fly", false) or u.get("naval", false): continue
		var at: int = w.territory.owner_of[w.territory.cell_of(u.node.position)]
		if at < 0 or at == int(u.owner) or d.at_war(at, int(u.owner)) or w.passage.free_to_cross(int(u.owner), at): continue
		var k := "%d:%d" % [int(u.owner), at]
		foreign[k] = int(foreign.get(k, 0)) + 1
	for k in foreign:
		if int(foreign[k]) < 3: continue
		var by := int(k.get_slice(":", 0))
		_stand(_open(by, int(k.get_slice(":", 1))), "troops", by, minf(32.0, 5.0 * int(foreign[k])))
	# Strength out of all proportion makes the others uneasy.
	var strength := {}
	var total := 0.0
	var alive: Array = range(d.n).filter(_alive)
	for id in alive:
		strength[id] = 4.0 + d.army_strength(id)
		total += strength[id]
	for a in alive:
		for b in alive:
			if a == b or d.at_war(a, b): continue
			if a < b and float(base.get(key(a, b), 0.0)) < -28.0: _stand(_open(a, b), "enmity", -1, minf(24.0, -float(base[key(a, b)]) * 0.42))
			var others: float = (total - strength[a]) / maxf(alive.size() - 1.0, 1.0)
			if w.game_time > SEASON and alive.size() > 2 and d.rel(a, b) < 15.0 and strength[a] > others * 1.9 and strength[a] > 20.0 and not (w.accords != null and w.accords.both(a, b, "arms")): _stand(_open(a, b), "power", a, clampf((strength[a] / others - 1.9) * 12.0 + 8.0, 8.0, 20.0))
			for friend in alive:
				if friend in [a, b] or not d.at_war(a, friend) or not (d.allied(b, friend) or d.rel(b, friend) >= 45.0): continue
				if w.support != null and w.support.defending.has("%d:%d" % [friend, a]): _stand(_open(a, b), "ally", a, 32.0 if d.allied(b, friend) else 18.0)

# ---------------------------------------------------------------- time

func update(delta: float) -> void:
	if not enabled() or w.match_stopped(): return
	_t += delta
	if _t < STEP: return
	var dt := _t
	_t = 0.0
	step(dt)

func step(dt: float) -> void:
	if base.is_empty(): _found()
	_standing()
	next_new -= dt * _pace()
	if next_new <= 0.0:
		next_new = NEW_EVERY * randf_range(0.6, 1.4) * 5.0 / maxf(3.0, w.diplomacy.n)
		_friction()
	for k in quarrels.keys():
		var a := int(k.get_slice(":", 0))
		var b := int(k.get_slice(":", 1))
		if not _alive(a) or not _alive(b):
			quarrels.erase(k)
			continue
		_live(a, b, quarrels[k], dt)
	_programmes(dt)

## Where relations rest: what they were at the start, enmities and friendships included.
func _found() -> void:
	for a in range(w.diplomacy.n):
		for b in range(a + 1, w.diplomacy.n): base[key(a, b)] = clampf(w.diplomacy.rel(a, b), -60.0, 60.0)

## The level relations go back to by themselves (diplomacy.tick).
func natural(a: int, b: int) -> float:
	var d: Node = w.diplomacy
	return clampf(float(base.get(key(a, b), clampf(d.rel(a, b), -60.0, 60.0))) + (15.0 if d.pact[a][b] else 0.0) + (8.0 if d.nap[a][b] else 0.0) + (25.0 if d.alliance[a][b] else 0.0) - heat(a, b) * 0.6, -95.0, 95.0)

func _live(a: int, b: int, q: Dictionary, dt: float) -> void:
	var now: float = w.game_time
	for kind in q.causes.keys():
		if float(q.causes[kind].until) <= now: q.causes.erase(kind)
	if w.diplomacy.at_war(a, b): return
	var sum := 0.0
	for kind in q.causes: sum += float(q.causes[kind].weight)
	var goal := clampf(sum - w.diplomacy.rel(a, b) * 0.22, 0.0, 100.0) if sum > 0.0 else 0.0
	if w.diplomacy.allied(a, b): goal *= 0.4
	if w.diplomacy.nap[a][b]: goal *= 0.8
	q.heat = move_toward(float(q.heat), goal, (RISE if goal > float(q.heat) else FALL) * dt / 60.0 * _pace())
	if q.causes.is_empty() and float(q.heat) <= 0.0:
		quarrels.erase(key(a, b))
		return
	_tell(a, b, q)
	if float(q.heat) < WAR: q.hot = 0.0
	else:
		q.hot = float(q.hot) + dt * _pace()
		if float(q.hot) >= HOLD and _decide(a, b, q): return
	if now >= float(q.next) and float(q.heat) >= DISPUTE:
		q.next = now + TURN * randf_range(0.7, 1.4) / _pace()
		_turn(a, b, q)

func _name(id: int) -> String:
	return "you" if id == 0 else str(w.diplomacy.name_of(id))

func _pair(a: int, b: int) -> String:
	return "%s and %s" % [w.diplomacy.name_of(a), w.diplomacy.name_of(b)]

## The words of a quarrel's main matter, whoever is to blame.
func matter(a: int, b: int) -> String:
	var q := of(a, b)
	var best := ""
	for kind in q.get("causes", {}):
		if best == "" or _rank(kind, q.causes[kind]) > _rank(best, q.causes[best]): best = kind
	return words_of(best, q.causes[best]) if best != "" else ""

## What the player's quarrel with `b` is about, as a sentence. (`a` is the player.)
func why(a: int, b: int) -> String:
	var q := of(a, b)
	var best := ""
	for kind in q.get("causes", {}):
		if best == "" or _rank(kind, q.causes[kind]) > _rank(best, q.causes[best]): best = kind
	if best == "" or not SAYS.has(best): return ""
	var c: Dictionary = q.causes[best]
	var said: String = SAYS[best][0 if int(c.by) == a else (1 if int(c.by) == b else 2)]
	if said == "": said = SAYS[best][2]
	if not said.contains("%s"): return said
	return said % str(c.at) if str(c.at) != "" else said.replace(" at %s", "").replace("claim %s", "claim the same land")

## The world hears of a quarrel when it starts, and when it turns dangerous.
func _tell(a: int, b: int, q: Dictionary) -> void:
	var level := 0 if float(q.heat) < DISPUTE * 0.6 else (1 if float(q.heat) < TENSE else (2 if float(q.heat) < WAR else 3))
	if level <= int(q.told):
		if level == 0: q.told = 0
		return
	if level == 1 and float(q.heat) < DISPUTE: return
	q.told = level
	var over := matter(a, b)
	if a == 0:
		w.hud.notice(["", "%s is unhappy with you. %s Talks now cost little (Diplomacy, G).", "%s is angry with you. %s Talk to them, or give something up, before it grows (Diplomacy, G).", "%s is close to war with you. %s Talk to them now (Diplomacy, G), or make your army ready."][level] % [w.diplomacy.name_of(b), why(0, b)])
	elif level >= 2 or over.contains(" at ") or over.contains(" to "): w.hud.notice(["", "World news: %s quarrel over %s.", "World news: tension between %s over %s. Ambassadors are called home.", "World news: %s are on the brink of war over %s."][level] % [_pair(a, b), over])

# ---------------------------------------------------------------- friction

func _touch() -> void:
	if _touch_at >= 0.0 and w.game_time < _touch_at + 60.0: return
	_touch_at = w.game_time
	_touching.clear()
	var t: Node = w.territory
	for i in range(t.owner_of.size()):
		var a: int = t.owner_of[i]
		if a < 0: continue
		for j in t.neighbours(i):
			var b: int = t.owner_of[j]
			if b > a and not _touching.has(key(a, b)): _touching[key(a, b)] = t.center(i)

func _place(at: Vector3) -> String:
	if w.towns == null: return ""
	var p: Dictionary = w.towns.province_at(at)
	return str(p.get("name", ""))

## A new quarrel, of the kind neighbours have.
func _friction() -> void:
	_touch()
	var d: Node = w.diplomacy
	var pairs := []
	var sum := 0.0
	for a in range(d.n):
		for b in range(a + 1, d.n):
			if not _alive(a) or not _alive(b) or d.at_war(a, b) or float(truce.get(key(a, b), -1.0)) > w.game_time: continue
			if of(a, b).get("causes", {}).keys().any(func(k): return k in FRICTION): continue
			if a == 0 and range(1, d.n).filter(func(i): return heat(0, i) >= DISPUTE).size() >= 2: continue   # (you have enough on your plate)
			var chance: float = _claims(a) + _claims(b)
			chance *= 1.8 if _touching.has(key(a, b)) else 0.7
			chance *= clampf(1.0 - d.rel(a, b) / 70.0, 0.1, 2.2) * (0.15 if d.allied(a, b) else 1.0)
			pairs.append([a, b, chance])
			sum += chance
	var roll := randf() * sum
	for p in pairs:
		roll -= float(p[2])
		if roll > 0.0: continue
		quarrel(p[0], p[1])
		return

func _claims(id: int) -> float:
	return 0.5 if id == 0 else float(Doctrine.of(w, id).claims) * (0.6 + w.diplomacy.aggression_of(id) * 0.6)

func quarrel(a: int, b: int, kind := "") -> void:
	var at = _touching.get(key(a, b))
	if kind == "":
		var near: bool = at != null and w.deposits.any(func(x): return x.pos.distance_to(at) < 90.0)
		kind = (["border", "border", "minority"] + (["ore", "ore"] if near else [])).pick_random() if at != null else (["shipping", "shipping", "claim"] if Doctrine.movement(w, a) or Doctrine.movement(w, b) else ["claim", "claim", "tariffs", "fishing"]).pick_random()
	if kind in ["shipping", "fishing"] and w.accords != null and w.accords.both(a, b, "seas"): kind = "tariffs"   # (they signed for free seas)
	var place := _place(at) if at != null else ""
	if kind == "claim":
		place = _no_mans_land(a, b)
		if place == "": kind = "tariffs"
	# One of them raises it, and holds the other to blame.
	var raiser := a if randf() * (_claims(a) + _claims(b)) < _claims(a) else b
	if a == 0: raiser = b
	var other := b if raiser == a else a
	if kind == "shipping" and Doctrine.movement(w, raiser):   # (it is the movement that does the attacking)
		other = raiser
		raiser = a if other == b else b
	note(other, raiser, kind, place)

## A province between the two that nobody holds, for both to claim.
func _no_mans_land(a: int, b: int) -> String:
	if w.towns == null: return ""
	var homes := {}
	for x in w.buildings:
		if x.key == "hq" and not x.dead: homes[int(x.owner)] = x.root.position
	if not homes.has(a) or not homes.has(b): return ""
	var best := ""
	var least := INF
	for p in w.towns.provinces:
		if w.towns.holder(p) >= 0: continue
		var far: float = p.at.distance_to(homes[a]) + p.at.distance_to(homes[b])
		if far < least:
			least = far
			best = str(p.name)
	return best

## A turn in a quarrel: talks, shots at the border, or nothing at all.
func _turn(a: int, b: int, q: Dictionary) -> void:
	var talk := (_talk(a) + _talk(b)) * 0.5 * (0.45 if float(q.heat) < TENSE else (0.28 if float(q.heat) < WAR else 0.18))
	var r := randf()
	if r < talk:
		if a == 0: _offer_talks(b, q)
		else: settle(a, b, "" if int(q.told) < 1 else ("World news: %s agree to keep the peace." % _pair(a, b) if matter(a, b) == words_of("enmity", {}) else "World news: %s settle their quarrel over %s." % [_pair(a, b), matter(a, b)]))
	elif r > 1.0 - _spark(a, b): incident(a, b)
	else:
		for pair in [[a, b], [b, a]]:   # some do not wait for a war
			if pair[0] > 0 and not causes(pair[0], pair[1]).is_empty() and randf() < _strikes(pair[0]) and _may_strike(pair[0], pair[1]) and (w.operations == null or w.operations.just(pair[0], pair[1]) != "" or Doctrine.movement(w, pair[0])):   # (a state needs a cause for this too; a movement does not)
				strike(pair[0], pair[1])
				return

func _talk(id: int) -> float:
	return 0.6 if id == 0 else float(Doctrine.of(w, id).talk) * lerpf(1.25, 0.7, w.diplomacy.aggression_of(id))

func _spark(a: int, b: int) -> float:
	return clampf((_claims(a) + _claims(b)) * 0.22 * (1.0 if _touching.has(key(a, b)) else 0.5), 0.04, 0.45)

func _strikes(id: int) -> float:
	return float(Doctrine.of(w, id).strikes) * (0.4 + w.diplomacy.aggression_of(id) * 0.6)

func _may_strike(id: int, on: int) -> bool:
	var d: Node = w.diplomacy
	return w.game_time * _pace() > _first(id) * 0.8 and d.enemies_of(id).is_empty() and not d.allied(id, on) and not d.nap[id][on] and float(truce.get(key(id, on), -1.0)) < w.game_time and d.army_strength(id) >= 4 and not RegimeChange.restrains(w, id, on)

## A blow across the border, and no declaration of war. The other side has its cause from now on.
func strike(id: int, on: int) -> void:
	if on == 0:
		w.engagement.raid(id)   # (it notes the deed itself)
		return
	if w.operations != null and not w.operations.rival_open(id, on).is_empty(): return   # with soldiers, an aim and an end
	note(id, on, "strike")
	w.diplomacy.change(id, on, -15.0)
	var target = w.espionage._random_building(on)
	if target != null: w.espionage.covert_damage(target, float(target.max_hp) * 0.4)
	w.hud.notice("World news: %s strikes across the border of %s, over %s." % [w.diplomacy.name_of(id), w.diplomacy.name_of(on), matter(id, on)])

func _first(id: int) -> float:
	return float(FIRST_WAR.get(str(w.ai.level_name(id)), 900.0)) * (0.6 if Doctrine.movement(w, id) else 1.0)

func incident(a: int, b: int) -> void:
	if w.missions != null and w.missions.buffered(a, b): return   # peacekeepers stand between them (peace_missions.gd)
	note(a, b, "incident", "", -1)
	w.diplomacy.change(a, b, -6.0)
	var where: String = _place(_touching[key(a, b)]) if _touching.has(key(a, b)) else ""
	var text := "Shots between border guards%s" % (" at " + where if where != "" else "") if where != "" else "Ships collide on the high seas"
	w.hud.notice("%s: %s, %s." % ["Incident with %s" % w.diplomacy.name_of(b) if a == 0 else "World news", text.to_lower() if a == 0 else text, "nobody will say who began it" if a == 0 else _pair(a, b)])

## The matter is closed: what one held against the other is forgotten, apart from what still stands.
func settle(a: int, b: int, news := "") -> void:
	var q := of(a, b)
	if q.is_empty(): return
	if news != "": w.hud.notice(news)
	_log(a, b, "settled: " + matter(a, b))
	for kind in q.causes.keys():
		if DEEDS.has(kind): q.causes.erase(kind)
	q.heat = minf(float(q.heat), 20.0)
	q.hot = 0.0
	q.told = 0
	q.erase("struck")
	if w.operations != null: w.operations.forget(a, b)
	w.diplomacy.change(a, b, 10.0)
	for pair in [[a, b], [b, a]]:   # rivals lift what they imposed
		if pair[0] == 0: continue
		for tool in ["sanction", "embargo"]:
			if Policies.on(w, tool, pair[0], pair[1]): Policies.lift(w, tool, pair[0], pair[1])

func _log(a: int, b: int, what: String) -> void:
	history.append([w.game_time, a, b, what])
	if history.size() > 60: history.pop_front()

# ---------------------------------------------------------------- you

func _offer_talks(id: int, q: Dictionary) -> void:
	if float(q.get("asked", -999.0)) + 150.0 > w.game_time: return
	q.asked = w.game_time
	var name: String = w.diplomacy.name_of(id)
	var over := matter(0, id)
	w.hud.choose("TALKS WITH %s" % name, "%s would rather talk than quarrel about %s. It asks $%d of you to close the matter." % [name, over, int(CONCESSION * 0.5)], [
		["Agree", "good", func():
			if w.diplomacy.at_war(0, id): return
			if w.economy.pay({"money": CONCESSION * 0.5}): settle(0, id, "You and %s close the matter: %s." % [name, over])
			else: w.hud.notice("You cannot pay: the talks end."), "The quarrel ends"],
		["Refuse", "bad", func(): note(0, id, "insult"), "It will remember"]])

func talks_blocked(id: int) -> String:
	if heat(0, id) < 1.0: return "There is no quarrel to talk about"
	if w.diplomacy.at_war(0, id): return "You are at war"
	var left: float = float(of(0, id).get("tried", -999.0)) + 60.0 - w.game_time
	if left > 0.0: return "They are still thinking about the last talks: %d seconds" % ceili(left)
	return "" if float(w.standoffs.influence[0]) >= TALK_COST else "Talks cost %d influence" % int(TALK_COST)

func talks_chance(id: int) -> float:
	return clampf(0.25 + _talk(id) * 0.5 + w.diplomacy.rel(0, id) / 250.0 + (w.standoffs.credibility_of(0) - 50.0) / 200.0 - (0.15 if heat(0, id) >= WAR else 0.0), 0.08, 0.9)

func talks(id: int) -> String:
	var why := talks_blocked(id)
	if why != "": return why + "."
	w.standoffs._spend(0, TALK_COST)
	of(0, id).tried = w.game_time
	if randf() < talks_chance(id):
		settle(0, id)
		return "%s and you settle the matter." % w.diplomacy.name_of(id)
	return "The talks with %s end without an agreement." % w.diplomacy.name_of(id)

func concede(id: int) -> String:
	if heat(0, id) < 1.0 or w.diplomacy.at_war(0, id): return "There is no quarrel to close."
	if not w.economy.pay({"money": CONCESSION}): return "It would cost $%d." % int(CONCESSION)
	settle(0, id)
	return "You pay $%d, and %s calls the matter closed." % [int(CONCESSION), w.diplomacy.name_of(id)]

## For the interface: how the two of you stand, in a line, and whether you would have a cause.
func state_text(id: int) -> String:
	if float(truce.get(key(0, id), -1.0)) > w.game_time and not w.diplomacy.at_war(0, id): return "Truce after the war: %d minutes left" % ceili((float(truce[key(0, id)]) - w.game_time) / 60.0)
	var h := heat(0, id)
	if h < 1.0: return "No quarrel between you"
	return "%s, %d of 100: %s" % ["Close to war with you" if h >= WAR else ("Angry with you" if h >= TENSE else ("Unhappy with you" if h >= DISPUTE else "Slightly unhappy with you")), roundi(h), matter(0, id)]

# ---------------------------------------------------------------- war, or not

## Whether `a` would now go to war with `b`: a cause, enough strength, no other war, and its people behind it.
func would_fight(a: int, b: int) -> bool:
	var d: Node = w.diplomacy
	if a == 0 or cause(a, b) == "" or not d.ai_wants_war(a, b): return false
	if w.game_time * _pace() < _first(a): return false
	if not d.enemies_of(a).is_empty(): return false
	var policy := Doctrine.of(w, a)
	if heat(a, b) < WAR + float(policy.patience) * lerpf(1.3, 0.4, d.aggression_of(a)): return false
	if w.support != null and w.support.regime(a) == "democracy" and w.support.value(a) < 45.0: return false
	var theirs: float = d.army_strength(b)
	if not d.enemies_of(b).is_empty(): theirs *= 0.75   # (busy elsewhere)
	if w.get("staff") != null: theirs *= w.staff.nerve(a)   # what its generals tell it (high_command.gd)
	return 1.0 + d.army_strength(a) >= theirs * float(policy.odds) * lerpf(1.15, 0.8, d.aggression_of(a))

## At the brink. True when the quarrel came to a head, one way or the other.
func _decide(a: int, b: int, q: Dictionary) -> bool:
	if w.operations != null and (w.operations.active(a, b) or w.operations.waiting(a, b)): return false   # (first see how the operation ends: military_operations.gd)
	var ready: Array = [[a, b], [b, a]].filter(func(p): return would_fight(p[0], p[1]))
	if ready.is_empty():
		# Neither will. It hangs over them for a while, and then somebody gives a little.
		if float(q.hot) < HOLD * 5.0: return false
		for kind in q.causes: q.causes[kind].weight = float(q.causes[kind].weight) * 0.6
		q.heat = 55.0
		q.hot = 0.0
		if a > 0: w.hud.notice("World news: %s step back from the brink." % _pair(a, b))
		return true
	var pair: Array = ready.pick_random()
	var from: int = pair[0]
	var to: int = pair[1]
	var why := cause(from, to)
	if to == 0 and not w.standoffs.enabled():
		_log(from, to, "war: " + why)
		w.standoffs.just["%d:%d" % [from, to]] = w.game_time + 30.0
		w.diplomacy.declare_war(from, to, "%s goes to war with you over %s." % [w.diplomacy.name_of(from), why])
		return true
	# By its policy it may strike at one thing and go home, instead of going to war. Once in a quarrel: the next step is war.
	if w.operations != null and int(q.get("struck", -1)) != from and randf() < w.operations.leaning(from) and not w.operations.rival_open(from, to).is_empty():
		q.struck = from
		q.hot = 0.0
		return true
	if to == 0:
		if not w.standoffs.crisis.is_empty(): return false
		q.hot = 0.0
		w.standoffs._open(from, 0, [demand_for(from, 0)])
		if randf() < 0.6: w.standoffs.crisis.edge.from = 12.0
		return true
	q.hot = 0.0
	_log(from, to, "ultimatum: " + why)
	if load("res://scripts/ai_statecraft.gd").ultimatum(w, from, to): settle(from, to)
	return true

## A war has begun (diplomacy.declare_war): the world asks whether there was a cause.
func war_declared(a: int, b: int, joined: bool) -> void:
	if not enabled(): return
	var why := cause(a, b)
	if not joined and w.standoffs != null: joined = float(w.standoffs.just.get("%d:%d" % [a, b], -1.0)) > w.game_time   # (a guarantee kept, a red line crossed, a demand refused)
	_log(a, b, "war: " + (why if why != "" else ("as an ally" if joined else "no cause")))
	if why != "" and 0 not in [a, b]: w.hud.notice("World news: %s goes to war over %s." % [w.diplomacy.name_of(a), why])
	if why != "" or joined: return
	for i in range(w.diplomacy.n):
		if i in [a, b] or not _alive(i) or w.diplomacy.allied(i, a) or w.diplomacy.at_war(i, b): continue
		w.diplomacy.change(i, a, -8.0)
		note(a, i, "aggressor")

## Peace: a season in which neither takes up arms again.
func peace_made(a: int, b: int) -> void:
	truce[key(a, b)] = w.game_time + SEASON / _pace()
	base[key(a, b)] = clampf(float(base.get(key(a, b), 0.0)) - 8.0, -60.0, 60.0)
	if w.operations != null: w.operations.forget(a, b)
	var q := of(a, b)
	if q.is_empty(): return
	q.causes = {}
	q.heat = 30.0
	q.hot = 0.0
	q.told = 1
	q.erase("struck")

# ---------------------------------------------------------------- what governments do in peace

func income_bonus(id: int) -> float:
	return float(growth.get(id, 0.0))

func _programmes(dt: float) -> void:
	for n in w.ai.nations:
		if n.defeated: continue
		var id: int = n.id
		_next[id] = float(_next.get(id, PROGRAMME_EVERY * randf_range(0.8, 1.6))) - dt * _pace()
		if float(_next[id]) > 0.0: continue
		if float(n.money) < PROGRAMME_COST * 1.3 or not w.diplomacy.enemies_of(id).is_empty():
			_next[id] = 30.0
			continue
		_next[id] = PROGRAMME_EVERY * randf_range(0.7, 1.3) * (0.6 if float(n.money) > PROGRAMME_COST * 5.0 else 1.0)
		programme(n)

## One programme of a government at peace, by its policy. Returns its name.
func programme(n: Dictionary) -> String:
	var id: int = n.id
	var weights: Dictionary = Doctrine.home(w, id).peace.duplicate()
	weights.diplomacy = Doctrine.of(w, id).summits
	var sum := 0.0
	for k in weights: sum += float(weights[k])
	var roll := randf() * sum
	var what := "economy"
	for k in weights:
		roll -= float(weights[k])
		if roll <= 0.0:
			what = k
			break
	var paid := maxf(PROGRAMME_COST, float(n.money) * 0.3)   # a full treasury is spent, not hoarded
	var size := minf(2.0, sqrt(paid / PROGRAMME_COST))
	n.money -= paid
	var name: String = w.diplomacy.name_of(id)
	var news := ""
	match what:
		"science":
			n.tech = minf(10.0, float(n.get("tech", 0.0)) + SCIENCE * size / w.research.rival_climb(n))
			news = "%s opens a national science programme." % name
		"economy":
			growth[id] = minf(0.3, income_bonus(id) + 0.04 * size)
			news = "%s invests in its industry and roads." % name
		"society":
			if w.support != null: w.support.change(id, 6.0 * size)
			if w.politics != null and w.politics.enabled: w.politics.please("citizens", 8.0, id)
			growth[id] = minf(0.3, income_bonus(id) + 0.015 * size)
			news = "%s builds schools and hospitals." % name
		"diplomacy": news = _summit(id, name)
	n.programmes = int(n.get("programmes", 0)) + 1
	if news != "" and (what == "diplomacy" or randf() < 0.35): w.hud.notice("World news: " + news)
	return what

## A visit abroad: a quarrel cooled, a trade pact, or simply a better understanding.
func _summit(id: int, name: String) -> String:
	var d: Node = w.diplomacy
	var others: Array = range(d.n).filter(func(i): return i != id and _alive(i) and not d.at_war(id, i))
	if others.is_empty(): return ""
	others.sort_custom(func(x, y): return heat(id, x) > heat(id, y))
	var worst: int = others[0]
	if worst > 0 and heat(id, worst) >= DISPUTE and randf() < (_talk(id) + _talk(worst)) * 0.6:
		var over := matter(id, worst)
		settle(id, worst)
		return "%s and %s meet, and settle their quarrel over %s." % [name, d.name_of(worst), over]
	others.sort_custom(func(x, y): return d.rel(id, x) > d.rel(id, y))
	var friend: int = others.slice(0, 2).pick_random()
	base[key(id, friend)] = minf(60.0, float(base.get(key(id, friend), 0.0)) + 5.0)
	d.change(id, friend, 12.0)
	if friend > 0 and not d.pact[id][friend] and d.rel(id, friend) >= 20.0:
		d.set_flag(d.pact, id, friend, true)
		return "%s and %s sign a trade agreement." % [name, d.name_of(friend)]
	return "The leader of %s visits %s." % [name, "your capital" if friend == 0 else d.name_of(friend)]

# ---------------------------------------------------------------- saves

func capture() -> Dictionary:
	return {"quarrels": quarrels, "base": base, "truce": truce, "growth": growth, "next_new": next_new, "history": history}.duplicate(true)

func restore(data: Dictionary) -> void:
	quarrels = data.get("quarrels", {}).duplicate(true)
	base = data.get("base", {}).duplicate(true)
	truce = data.get("truce", {}).duplicate(true)
	history = data.get("history", []).duplicate(true)
	next_new = float(data.get("next_new", 210.0))
	growth.clear()
	for k in data.get("growth", {}): growth[int(k)] = float(data.growth[k])
	_next.clear()
	_touching.clear()
	_touch_at = -1.0

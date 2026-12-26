extends RefCounted
## Policies that stay in force until the nation that adopted them lifts them: sanctions, export controls,
## a cartel's cut, a guarantee, a contract that renews. A policy is one or more entries of world.power_effects
## that carry `policy` (which one), `name`, `at` (the other nation, or -1), `by` and `since`, so the save
## service keeps them without knowing about them.
##
## A full stop does not last for ever: a policy that halts something halts it for the power's own duration,
## then settles at the value in `then` while the target finds other suppliers and routes.
##
## A policy ends when its owner lifts it, by the terms of a peace or a crisis (standoffs.gd), or when its
## ground is gone (a war that was its condition is over, a side has fallen, the building it needs is lost).
## Rivals lift theirs once relations mend.

const FOREVER := 1.0e9
## National powers that are policies; every other power is a single act (a strike, a shipment, a treaty).
##   against  aimed at the target    then  what each effect settles at    renews  paid again each term
const STANDING := {
	"blue": {"against": true},
	"green": {"against": true},
	"red": {"against": true, "then": {"production": 0.6}},
	"gold": {"then": {"hormuz": 0.95}},
	"uk": {"against": true},
	"netherlands": {"against": true, "then": {"production": 0.7}},
	"indonesia": {"against": true, "then": {"production": 0.7}},
	"saudi": {"then": {"income": 1.07, "oil_shock": 0.15}},
	"egypt": {},
	"france": {},
	"houthis": {"against": true},
	"ethiopia": {"renews": true},
	"nigeria": {"renews": true},
	# The world level's own tools (standoffs.gd), open to every nation.
	"sanction": {"against": true},
	"embargo": {"against": true, "then": {"production": 0.75}},
}
const FLOOR := 0.6          # however many nations sanction one, its income keeps this share
const HARDENED := 900.0     # seconds in which no new export control stops the same nation's factories outright
const AI_HOLDS := 120.0     # a rival keeps a policy at least this long
const AI_FORGIVES := -20.0  # and lifts a hostile one, in peace, above these relations

static func standing(id: String) -> bool:
	return STANDING.has(id)

## Turns the effects appended since `from` into the policy `id` of `by`.
static func adopt(w: Node, id: String, title: String, by: int, at: int, from: int) -> void:
	var row: Dictionary = STANDING[id]
	var hardened := []
	for i in range(from, w.power_effects.size()):
		var e: Dictionary = w.power_effects[i]
		e.merge({"policy": id, "name": title, "at": at, "since": w.game_time}, true)
		if row.get("renews", false): continue   # (its term ends and is paid for again: regional_powers.gd)
		if row.get("then", {}).has(e.kind):
			var ready: bool = e.kind == "production" and prepared(w, at)
			e.shock = w.game_time if ready else e.until
			if e.kind == "production" and not ready: hardened.append({"kind": "hardened", "nation": at, "by": by, "value": 1.0, "until": w.game_time + HARDENED})
			e.then = row.then[e.kind]
		e.until = FOREVER
	w.power_effects.append_array(hardened)

## A nation whose factories were stopped lately has found other suppliers: no second full stop for a while.
static func prepared(w: Node, nation: int) -> bool:
	return w.power_effects.any(func(o): return o.kind == "hardened" and int(o.nation) == nation and float(o.until) > w.game_time)

static func _live(w: Node, e: Dictionary) -> bool:
	return e.has("policy") and float(e.until) > w.game_time and not e.get("settled", false)

static func on(w: Node, id: String, by: int, at := -1) -> bool:
	return w.power_effects.any(func(e): return _live(w, e) and e.policy == id and int(e.by) == by and int(e.at) == at)

## The policies in force, one entry each: {policy, name, by, at, since, effects}.
static func list(w: Node) -> Array:
	var out := []
	for e in w.power_effects:
		if not _live(w, e): continue
		var same: Array = out.filter(func(p): return p.policy == e.policy and p.by == int(e.by) and p.at == int(e.at))
		if same.is_empty():
			out.append({"policy": str(e.policy), "name": str(e.name), "by": int(e.by), "at": int(e.at), "since": float(e.since), "effects": [e]})
		else:
			same[0].effects.append(e)
	return out

## Whether ships of `nation` go round a closed strait: they do after the first shock, unless they are at war
## with the nation that closed it.
static func _goes_round(w: Node, e: Dictionary, nation: int) -> bool:
	return e.has("shock") and w.game_time >= float(e.shock) and not w.diplomacy.at_war(int(e.by), nation)

## What effect `e` is worth now (to `nation`, for a closed strait).
static func value(w: Node, e: Dictionary, nation := -1) -> float:
	if not e.has("then") or w.game_time < float(e.shock): return float(e.value)
	if e.kind == "hormuz" and not _goes_round(w, e, nation): return float(e.value)
	return float(e.then)

## Whether effect `e` closes the sea to `nation`.
static func closes_sea(w: Node, e: Dictionary, nation: int) -> bool:
	if float(e.until) <= w.game_time: return false
	if e.kind == "sea_ban": return int(e.nation) == nation
	return e.kind == "hormuz" and int(e.by) != nation and not _goes_round(w, e, nation)

static func against(p: Dictionary) -> bool:
	return STANDING[p.policy].get("against", false) or p.effects.any(func(e): return e.kind == "sea_ban")

## `who` may lift its own policies, and either side may leave a contract.
static func may_lift(p: Dictionary, who: int) -> bool:
	return p.by == who or (p.at == who and STANDING[p.policy].get("renews", false))

## Lifts a policy of `by`. Returns what happened, for the player.
static func lift(w: Node, id: String, by: int, at := -1) -> String:
	for p in list(w):
		if p.policy == id and p.by == by and p.at == at:
			_end(w, p)
			if at >= 0 and not w.diplomacy.defeated(at):
				w.diplomacy.change(by, at, 5.0 if against(p) else -5.0)
			var text := "%s: %s%s" % [w.diplomacy.name_of(by), p.name, " on %s lifted." % w.diplomacy.name_of(at) if at >= 0 and against(p) else (" with %s ended." % w.diplomacy.name_of(at) if at >= 0 else " ended.")]
			_tell(w, p, text)
			w.diplomacy.changed.emit()
			return text
	return "Not in force"

static func _end(w: Node, p: Dictionary) -> void:
	for e in p.effects:
		if str(e.kind).begins_with("regional_"): preload("res://scripts/regional_powers.gd").close(w, e)
	w.power_effects = w.power_effects.filter(func(e): return not p.effects.any(func(mine): return is_same(mine, e)))

static func _tell(w: Node, p: Dictionary, text: String) -> void:
	if w.hud != null and (0 in [p.by, p.at] or p.policy == "gold"): w.hud.notice(text)

## Why a policy can no longer stand, or "". (Regional contracts judge themselves: regional_powers.valid.)
static func _over(w: Node, p: Dictionary) -> String:
	var d: Node = w.diplomacy
	if d.defeated(p.by) or (p.at >= 0 and d.defeated(p.at)): return "its government has fallen"
	if p.effects.any(func(e): return str(e.kind).begins_with("regional_")): return ""
	if p.policy == "gold" and d.enemies_of(p.by).is_empty(): return "the war is over"
	if p.at < 0: return ""
	if p.policy == "egypt" and against(p) and not d.at_war(p.by, p.at): return "the war is over"
	if against(p) and d.allied(p.by, p.at): return "the two are allies"
	if not against(p) and d.at_war(p.by, p.at): return "the two are at war"
	return ""

## Every frame: ends the policies whose ground is gone.
static func review(w: Node) -> void:
	for p in list(w):
		var why := _over(w, p)
		if why == "": continue
		_end(w, p)
		_tell(w, p, "%s: %s ends, %s." % [w.diplomacy.name_of(p.by), p.name, why])

## Every few seconds: buildings lost, and rivals who have reason to lift theirs.
static func reconsider(w: Node) -> void:
	var d: Node = w.diplomacy
	for p in list(w):
		if p.effects.any(func(e): return str(e.kind).begins_with("regional_")): continue
		var lost := ""
		for key in preload("res://scripts/additional_powers.gd").def(p.policy).get("needs", []):
			if not w.buildings.any(func(b): return b.owner == p.by and b.key == key and b.built and not b.dead):
				lost = str(w.building_defs.get(key, {}).get("name", key))
		if lost != "":
			_end(w, p)
			_tell(w, p, "%s: %s ends, no %s is left." % [d.name_of(p.by), p.name, lost])
			continue
		if p.by == 0 or p.at < 0 or w.game_time - p.since < AI_HOLDS: continue
		if against(p):
			if not d.at_war(p.by, p.at) and d.rel(p.by, p.at) > AI_FORGIVES: lift(w, p.policy, p.by, p.at)
		elif d.rel(p.by, p.at) < 0.0:
			lift(w, p.policy, p.by, p.at)

# ---------------------------------------------------------------- in words

static func _percent(v: float) -> String:
	return "%+d%%" % roundi((v - 1.0) * 100.0)

## "income -30%", or "military production stopped, -40% in 1:05". `nation` matters for a closed strait.
static func effect_words(w: Node, e: Dictionary, nation := -1) -> String:
	var now := value(w, e, nation)
	var text := ""
	match str(e.kind):
		"income": text = "income " + _percent(now)
		"production": text = "military production " + ("stopped" if now <= 0.0 else _percent(now))
		"oil_shock": text = "oil price +%d%%" % roundi(now * 100.0)
		"sea_ban": text = "sea trade banned"
		"hormuz":
			if nation >= 0 and nation != int(e.by): text = ("strait closed" if closes_sea(w, e, nation) else "ships go round") + ", income " + _percent(now)
			else: text = "all sea trade but yours stopped" if w.game_time < float(e.get("shock", e.until)) else "closed to your enemies, a detour for the rest"
		"extra_deterred": text = "no rival will start a war with it"
		"extra_voyage": text = "sea voyages %d%% shorter" % roundi(now * 100.0)
		"regional_houthis": text = "shipping under pressure"
		"regional_ethiopia": text = "production +15% for the buyer, $5 a second for the seller"
		"regional_nigeria": text = "production +25%"
	if e.has("then") and w.game_time < float(e.shock) and e.kind != "hormuz":
		var left := int(ceilf(float(e.shock) - w.game_time))
		text += ", %s in %d:%02d" % ["+%d%%" % roundi(float(e.then) * 100.0) if e.kind == "oil_shock" else _percent(float(e.then)), left / 60, left % 60]
	return text

static func words(w: Node, p: Dictionary, nation := -1) -> String:
	return "; ".join(PackedStringArray(p.effects.map(func(e): return effect_words(w, e, nation)).filter(func(t): return t != "")))

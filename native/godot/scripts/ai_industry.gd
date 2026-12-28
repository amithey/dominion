extends RefCounted
## The AI industry of each nation, from the chip to the finished product. Read native/AI-INDUSTRY-2026-12-28.md.
##
##   chips         who makes them, and who may buy them (SUPPLY)
##   computing     data centres turn chips and power into compute (ai_directorate.gd)
##   model         training runs turn compute into a better model: the AI level
##   AI systems    THE END PRODUCT: the "AI systems" share of compute, and training compute with nothing left to
##                 train, turn the model into systems ready to install, UNIT_COST compute each
##   use           systems go into weapons (ai_weapons_data.gd), into services (ai_applications.gd: commissioning
##                 one takes systems) and abroad (AI exports take systems)
##
## Rivals follow the same rules.

const AIData := preload("res://scripts/ai_data.gd")
const Weapons := preload("res://scripts/ai_weapons_data.gd")
const Factions := preload("res://scripts/factions.gd")
const Catalog := preload("res://scripts/arsenal_catalog.gd")

const UNIT_COST := 12.0
const STORE := 40.0          # systems a nation keeps in store
const EXPORT_SYSTEMS := 5
const CUT_OFF := 0.4         # what a data centre gives once the supplier of its chips stops selling

## How a nation gets its AI chips: [kind, what its data centres give, supplier, the reason in a sentence].
##   maker    designs or makes them        open     may buy them freely
##   licence  the seller's government approves each large sale
##   barred   may not buy them: older chips, substitutes and smuggling
const SUPPLY := {
	"usa": ["maker", 1.0, "", "It designs the world's leading AI chips."],
	"china": ["maker", 0.75, "", "It is kept from the best chips and builds on its own, which are slower."],
	"south_korea": ["open", 1.0, "usa", "It makes the memory inside AI chips, and buys the processors freely."],
	"japan": ["open", 1.0, "usa", "It makes the tools and materials of chip-making, and buys the processors freely."],
	"netherlands": ["open", 1.0, "usa", "It makes the machines that print advanced chips, and buys the processors freely."],
	"uk": ["open", 1.0, "usa", "A close ally of the seller: it buys freely."],
	"france": ["open", 1.0, "usa", "A close ally of the seller: it buys freely."],
	"germany": ["open", 1.0, "usa", "A close ally of the seller: it buys freely."],
	"italy": ["open", 1.0, "usa", "A close ally of the seller: it buys freely."],
	"australia": ["open", 1.0, "usa", "A close ally of the seller: it buys freely."],
	"israel": ["open", 1.0, "usa", "It buys freely, and designs parts of these chips itself."],
	"india": ["open", 1.0, "usa", "It buys without a licence."],
	"turkiye": ["open", 1.0, "usa", "It buys without a licence, in small numbers."],
	"ukraine": ["open", 1.0, "usa", "It buys without a licence, but has little power to run them."],
	"ethiopia": ["open", 1.0, "usa", "No rule stops it; money and electricity do."],
	"nigeria": ["open", 1.0, "usa", "No rule stops it; money and electricity do."],
	"saudi": ["licence", 0.85, "usa", "Each large purchase needs the American government's approval."],
	"brazil": ["licence", 0.85, "usa", "Large purchases need the American government's approval."],
	"indonesia": ["licence", 0.85, "usa", "Large purchases need the American government's approval."],
	"egypt": ["licence", 0.85, "usa", "Each large purchase needs the American government's approval."],
	"pakistan": ["licence", 0.85, "usa", "Each large purchase needs the American government's approval."],
	"iraq": ["licence", 0.85, "usa", "Each large purchase needs the American government's approval."],
	"syria": ["licence", 0.85, "usa", "Each large purchase needs the American government's approval."],
	"yemen": ["licence", 0.85, "usa", "Each large purchase needs the American government's approval."],
	"sudan": ["licence", 0.85, "usa", "Each large purchase needs the American government's approval."],
	"south_sudan": ["licence", 0.85, "usa", "Each large purchase needs the American government's approval."],
	"afghanistan": ["licence", 0.85, "usa", "Each large purchase needs the American government's approval."],
	"russia": ["barred", 0.5, "china", "Barred from Western chips: it smuggles some and asks China for the rest."],
	"iran": ["barred", 0.4, "china", "Under embargo: a few smuggled chips reach its drones, not its data centres."],
	"north_korea": ["barred", 0.3, "china", "Under embargo: it has almost no modern chips."],
	"houthis": ["barred", 0.3, "", "Under embargo: only commercial electronics get through."],
}
const KIND_NAMES := {"maker": "makes its own", "open": "buys freely", "licence": "buys under licence", "barred": "is barred from buying"}

## The model each nation builds its systems on, as in life. A nation not listed runs imported software.
const MODELS := {
	"usa": "GPT, Claude and Gemini", "china": "DeepSeek and Qwen", "uk": "models of its own laboratories and its ally's", "france": "Mistral", "germany": "Helsing's models and open ones",
	"italy": "Minerva", "netherlands": "GPT-NL", "japan": "PLaMo", "south_korea": "the A.X national model", "india": "Sarvam", "israel": "its army's and its start-ups' models",
	"russia": "GigaChat", "ukraine": "vision models trained on battlefield video", "saudi": "ALLaM", "indonesia": "Sahabat-AI", "brazil": "open models adapted at home", "iran": "open models adapted at home",
	"turkiye": "open models adapted at home", "pakistan": "open models adapted at home", "egypt": "open models adapted at home", "australia": "its allies' models", "north_korea": "a closed model of its own",
	"ethiopia": "open models adapted at home", "nigeria": "open models adapted at home",
}

var _directorate: WeakRef
var a: RefCounted:
	get: return _directorate.get_ref()
var w: Node
var stock := {}      # owner -> AI systems in store
var made := {}       # owner -> systems made so far
var fitted := {}     # owner -> {unit: true}
var _work := {}      # owner -> compute toward the next system
var _q := {}         # owner -> {unit: [function, strength]} (cached each second)
var _rival_at := 0.0

func _init(directorate: RefCounted, world: Node) -> void:
	_directorate = weakref(directorate)
	w = world

static func supply_row(id: String) -> Array:
	return SUPPLY.get(id, ["licence", 0.85, "usa", "It buys what the seller allows."])

static func model_name(id: String) -> String:
	return str(MODELS.get(id, "imported software"))

# ---------------------------------------------------------------- chips

func _seat(id: String) -> int:
	for i in range(w.map.nations.size()):
		if Factions.identity(w, i) == id and (i == 0 or not w.diplomacy.defeated(i)): return i
	return -1

## Whether nation `id`, if it is in this match, would sell nothing to `owner` now.
func _refuses(id: String, owner: int, below: float) -> bool:
	var seat := _seat(id)
	return seat >= 0 and seat != owner and (w.diplomacy.at_war(seat, owner) or w.diplomacy.rel(seat, owner) < below)

## Whether the nation that sells `owner` its chips has stopped.
func cut_off(owner: int) -> bool:
	var row := supply_row(Factions.identity(w, owner))
	return row[2] != "" and _refuses(row[2], owner, -30.0 if row[0] == "licence" else -60.0)

## What a data centre of `owner` gives with the chips it can get, 0..1.
func chips(owner: int) -> float:
	var full := float(supply_row(Factions.identity(w, owner))[1])
	return minf(full, CUT_OFF) * (0.6 if full <= CUT_OFF else 1.0) if cut_off(owner) else full

## A nation already barred by law has nothing more to lose to export controls.
func barred(owner: int) -> bool:
	return supply_row(Factions.identity(w, owner))[0] == "barred"

# ---------------------------------------------------------------- the product

func systems(owner: int) -> int:
	return int(stock.get(owner, 0.0))

## Compute a second that makes AI systems: its own share, and the training share once there is nothing to train.
func making(owner: int) -> float:
	if a.level(owner) <= 0 or systems(owner) >= int(STORE): return 0.0
	var f: float = a.flow(owner, "products")
	if not a.agi_active(owner) and a.level(owner) >= a.cap(owner): f += a.applications.training_flow(owner)
	return f

func take(owner: int, n: int) -> bool:
	if systems(owner) < n: return false
	stock[owner] = float(stock.get(owner, 0.0)) - n
	return true

## Systems a service of AI level `level` needs before it can start (ai_applications.commission).
static func service_systems(level: int) -> int:
	return level + 1

func second(owner: int) -> void:
	_work[owner] = float(_work.get(owner, 0.0)) + making(owner)
	while float(_work[owner]) >= UNIT_COST:
		_work[owner] -= UNIT_COST
		stock[owner] = minf(STORE, float(stock.get(owner, 0.0)) + 1.0)
		made[owner] = int(made.get(owner, 0)) + 1
	_refresh(owner)

# ---------------------------------------------------------------- weapons

func rows(owner: int) -> Dictionary:
	return Weapons.of(Factions.identity(w, owner))

func is_fitted(owner: int, key: String) -> bool:
	return fitted.get(owner, {}).has(key)

## [money, AI systems] to fit weapon `key`.
func price(owner: int, key: String) -> Array:
	var row: Array = rows(owner)[key]
	var f: Dictionary = Weapons.FUNCTIONS[row[0]]
	match row[1]:
		"bought": return [roundi(float(f.money) * Weapons.BOUGHT_PRICE), 0]
		"trial": return [roundi(float(f.money) * Weapons.TRIAL_PRICE), int(f.systems)]
	return [int(f.money), int(f.systems)]

## Why `owner` cannot fit weapon `key` now ("" when it can).
func blocked(owner: int, key: String) -> String:
	if not rows(owner).has(key): return "No AI for this weapon in your country."
	if is_fitted(owner, key): return "Already fitted."
	var row: Array = rows(owner)[key]
	if key == "wingman":
		if not a.has_cca(owner): return "Needs the discovery Collaborative Combat Aircraft."
	elif not w.unit_allowed(owner, key): return "Your country does not have this weapon yet."
	if row[1] == "trial" and not Catalog.programme_done(w, owner): return "Not in service yet: needs the Future Arsenal programme."
	if row[1] == "bought":
		var seller := _seat(row[3])
		if seller != owner and _refuses(row[3], owner, -30.0): return "%s will not sell to you now." % w.diplomacy.name_of(seller)
	else:
		var need := mini(int(Weapons.FUNCTIONS[row[0]].level), AIData.ceiling(w, owner))
		if a.level(owner) < need: return "Needs AI level %d." % need
	var cost := price(owner, key)
	if systems(owner) < cost[1]: return "Needs %d AI systems (you have %d)." % [cost[1], systems(owner)]
	if not a.applications.affordable(owner, float(cost[0])): return "Needs $%d." % cost[0]
	return ""

func fit(owner: int, key: String) -> String:
	var why := blocked(owner, key)
	if why != "": return why
	var cost := price(owner, key)
	if not a.applications.pay(owner, float(cost[0])): return "Insufficient funds."
	take(owner, cost[1])
	if not fitted.has(owner): fitted[owner] = {}
	fitted[owner][key] = true
	_refresh(owner)
	var text := "AI fitted to every %s, those you have and those you will train." % unit_name(owner, key)
	if owner == 0: a._note(text)
	return text

func unit_name(owner: int, key: String) -> String:
	return str(preload("res://scripts/national_variants.gd").name_for(w, owner, key))

## The strength of a fitted weapon: a better model makes a better weapon; a bought one is as good as it was sold,
## and half as good while its seller is an enemy that no longer supports it.
func _strength(owner: int, row: Array) -> float:
	if row[1] == "bought":
		var seller := _seat(row[3])
		return 0.4 if seller >= 0 and seller != owner and w.diplomacy.at_war(seller, owner) else 0.8
	return 0.6 + 0.1 * a.level(owner)

func _refresh(owner: int) -> void:
	var out := {}
	for key in fitted.get(owner, {}):
		if rows(owner).has(key): out[key] = [rows(owner)[key][0], _strength(owner, rows(owner)[key])]
	_q[owner] = out

## The strength of function `what` in `owner`'s weapon `key`, 0 when it has none (hot path: cached).
func strength(owner: int, key: String, what: String) -> float:
	var mine = _q.get(owner)
	if mine == null or mine.is_empty(): return 0.0
	var row = mine.get(key)
	return float(row[1]) if row != null and row[0] == what else 0.0

## What its AI adds to a weapon's damage against `target`.
func damage_bonus(owner: int, key: String, target: Dictionary, submarine: bool) -> float:
	var mine = _q.get(owner)
	if mine == null or mine.is_empty(): return 0.0
	var row = mine.get(key)
	if row == null: return 0.0
	match row[0]:
		"seek", "team": return 0.15 * float(row[1])
		"aim": return 0.06 * float(row[1])
		"defend": return 0.08 * float(row[1]) if target.get("fly", false) else 0.0
		"hunt": return (0.2 if submarine else (0.05 if target.get("naval", false) else 0.0)) * float(row[1])
	return 0.0

## What it adds to the odds of `owner`'s battery `kind` (modern_warfare.intercept_chance).
func intercept_bonus(owner: int, kind: String) -> float:
	var key: String = {"ironDome": "aaVehicle", "samSite": "samLauncher"}.get(kind, kind)
	return 0.05 * strength(owner, key, "defend")

# ---------------------------------------------------------------- rivals

func rivals() -> void:
	if w.game_time < _rival_at or w.ai == null: return
	_rival_at = w.game_time + 30.0
	for n in w.ai.nations:
		var owner := int(n.id)
		if n.defeated: continue
		for key in rows(owner):
			if is_fitted(owner, key) or float(n.money) < 2.0 * float(price(owner, key)[0]) or blocked(owner, key) != "": continue
			fit(owner, key)
			break   # one at a time

# ---------------------------------------------------------------- saving

func capture() -> Dictionary:
	var lines := {}
	for owner in fitted: lines[str(owner)] = fitted[owner].keys()
	return {"stock": a._keyed(stock), "made": a._keyed(made), "work": a._keyed(_work), "fitted": lines}

func restore(data: Dictionary) -> void:
	stock.clear(); made.clear(); _work.clear(); fitted.clear(); _q.clear()
	_rival_at = 0.0
	for k in data.get("stock", {}): stock[int(k)] = clampf(float(data.stock[k]), 0.0, STORE)
	for k in data.get("made", {}): made[int(k)] = int(data.made[k])
	for k in data.get("work", {}): _work[int(k)] = float(data.work[k])
	for k in data.get("fitted", {}):
		var owner := int(k)
		if owner < 0 or owner >= w.map.nations.size(): continue
		fitted[owner] = {}
		for key in data.fitted[k]:
			if rows(owner).has(str(key)): fitted[owner][str(key)] = true
		_refresh(owner)

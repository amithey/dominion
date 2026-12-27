extends RefCounted
## All state uses world.power_effects / power_ready and is included by the existing save service.
const Policies := preload("res://scripts/national_policies.gd")
const Regional := preload("res://scripts/regional_powers.gd")
const F := preload("res://scripts/additional_factions.gd")
## Each nation's lever on another state, researched nation by nation:
## native/NATIONAL-POWERS-RESEARCH-2026-10-10.md (sources there, never in the
## game's text). "hostile" levers are aimed at rivals; the others at partners.
const POWERS := {
	"yemen": Regional.POWERS.yemen, "houthis": Regional.POWERS.houthis, "ethiopia": Regional.POWERS.ethiopia,
	"nigeria": Regional.POWERS.nigeria, "sudan": Regional.POWERS.sudan, "south_sudan": Regional.POWERS.south_sudan,
	"uk": {"name": "Maritime Insurance Ban", "target": true, "hostile": true, "cooldown": 360.0, "duration": 150.0, "costs": {"money": 400}, "needs": [],
		"desc": "$400: the London market stops insuring a rival's cargo. Its sea trade halts and its income falls 15% until you lift the ban. Relations -12. Not on an ally."},
	"south_korea": {"name": "Arms Export Deal", "target": true, "hostile": false, "cooldown": 360.0, "duration": 0.0, "costs": {"iron": 80}, "needs": ["tankFactory"],
		"desc": "80 iron: a friendly partner (relations +10 or better) buys tanks and howitzers on credit. Two tanks and a gun join its army; you earn $900 and relations +15. Needs a supplied tank factory."},
	"saudi": {"name": "OPEC+ Output Cut", "target": false, "hostile": false, "cooldown": 420.0, "duration": 180.0, "costs": {"money": 400}, "needs": [],
		"desc": "$400 in withheld sales: the cartel cuts output. For 3 minutes the oil price is 35% higher and your income +15%; then other producers fill part of the gap (oil +15%, income +7%) until you end the cut. Washington is displeased (-8)."},
	"brazil": {"name": "Food Diplomacy", "target": true, "hostile": false, "cooldown": 300.0, "duration": 0.0, "costs": {"food": 150}, "needs": ["port"],
		"desc": "Send 150 food to a trade partner with a supplied port. After 30 s at sea: relations +18, food delivered. War, lost ports or sabotage can sink it; a closed strait delays it."},
	"indonesia": {"name": "Export Ban", "target": true, "hostile": true, "cooldown": 360.0, "duration": 120.0, "costs": {"money": 200}, "needs": ["extractor"],
		"desc": "$200: stop nickel and palm oil exports to a rival that needs them. Its factories, shipyards and airfields stop for 45 s, then work 30% slower, and its income falls 10% until you lift the ban. Relations -10. Not on an ally. Needs a supplied extractor."},
	"ukraine": {"name": "Long-Range Drone Strikes", "target": true, "hostile": true, "cooldown": 300.0, "duration": 120.0, "costs": {"money": 400, "silicon": 30}, "needs": [],
		"desc": "$400 + 30 silicon: long-range drones hit an enemy you are at war with. Two refineries, power plants or factories lose 35% health; its income -12% for 2 minutes."},
	"north_korea": {"name": "Crypto Heist", "target": true, "hostile": true, "cooldown": 360.0, "duration": 0.0, "costs": {"money": 150}, "needs": [],
		"desc": "$150: state hackers rob a rival's banks: a quarter of its treasury, up to $900, is yours. Half the time it is traced (relations -15). Not on an ally."},
	"egypt": {"name": "Suez Canal", "target": true, "hostile": false, "cooldown": 360.0, "duration": 120.0, "costs": {"money": 200}, "needs": ["port"],
		"desc": "$200: priority canal passage for a nation at peace with you: its trade voyages are 30% shorter for as long as you grant it, relations +12. At war, the canal closes to the enemy instead: its sea trade stops until the war ends or you open the canal. Needs a supplied port."},
	"australia": {"name": "Critical Minerals Pact", "target": true, "hostile": false, "cooldown": 360.0, "duration": 0.0, "costs": {"iron": 80, "uranium": 20}, "needs": ["extractor"],
		"desc": "80 iron + 20 uranium: a minerals pact with a friendly partner (relations +10 or better). Ore delivered, you earn $700, relations +15. Needs a supplied extractor."},
	"pakistan": {"name": "Mutual Defence Pact", "target": true, "hostile": false, "cooldown": 420.0, "duration": 0.0, "costs": {"money": 400}, "needs": [],
		"desc": "$400: a mutual defence pact with a friendly nation (relations +20 or better, not at war with you). You become allies; relations +10."},
	"iraq": {"name": "Popular Mobilization", "target": false, "hostile": false, "cooldown": 360.0, "duration": 0.0, "costs": {"money": 500, "food": 60}, "needs": ["barracks"], "desc": "$500 + 60 food: six militia fighters (four riflemen, two rocket teams) muster at your capital. They answer to Tehran as much as Baghdad: US relations -6, Iran +4. Needs a supplied barracks."},
	"syria": {"name": "Reconstruction Aid", "target": false, "hostile": false, "cooldown": 420.0, "duration": 60.0, "costs": {"money": 100}, "needs": [], "desc": "$100 to host a donors' conference: up to four partners (relations +20 or better) pledge $250 each 30 s later, and up to five damaged buildings near your capital regain 20% health over 60 s."},
	"afghanistan": {"name": "Insurgent Attacks", "target": true, "hostile": true, "cooldown": 300.0, "duration": 90.0, "costs": {"money": 300}, "needs": [], "desc": "$300: strikes deep inside an enemy at war with you or at -40 relations. Three of its buildings (not the capital) lose 30% health and its income -15% for 90 s. Everyone likes you 5 less, the target 15."}
}
## The national power of `id`: the table above (the regional powers included), else the "power" of
## its own file in scripts/nations/. {} when it has none.
static func def(id: String) -> Dictionary:
	if POWERS.has(id): return POWERS[id]
	return preload("res://scripts/nation_registry.gd").data(id).get("power", {})

static func has_power(id: String) -> bool:
	return not def(id).is_empty()

static func nation(w: Node, owner: int):
	if w.ai != null:
		for n in w.ai.nations:
			if int(n.id) == owner: return n
	return null
static func stock(w: Node, owner: int) -> Dictionary:
	if owner == 0: return w.economy.res
	var key := str(owner)
	if not w.market.ai_stock.has(key): w.market.ai_stock[key] = {}
	return w.market.ai_stock[key]
static func funds(w: Node, owner: int, resource: String) -> float:
	if owner != 0 and resource == "money":
		var n = nation(w, owner)
		return float(n.money) if n != null else 0.0
	return float(stock(w, owner).get(resource, 0.0))
static func pay(w: Node, owner: int, costs: Dictionary) -> bool:
	for r in costs:
		if funds(w, owner, r) < float(costs[r]): return false
	for r in costs:
		if owner != 0 and r == "money": nation(w, owner).money -= float(costs[r])
		else: stock(w, owner)[r] = funds(w, owner, r) - float(costs[r])
	return true
static func owned(w: Node, owner: int, key: String) -> bool:
	return w.buildings.any(func(b): return b.owner == owner and b.key == key and b.built and not b.dead and b.get("supplied", true) and not w.disabled(b))
static func escorts(w: Node, owner: int) -> int:
	return w.units.filter(func(u): return u.owner == owner and not u.dead and u.get("naval", false) and u.dmg > 0 and not w.disabled(u)).size()
static func repairs(w: Node, owner: int) -> Array:
	var centre = capital(w, owner)
	if centre == null: return []
	var list: Array = w.buildings.filter(func(b): return b.owner == owner and b.built and not b.dead and b.hp < b.max_hp and b.root.position.distance_to(centre.root.position) <= 100.0)
	list.sort_custom(func(a, b): return a.hp / a.max_hp < b.hp / b.max_hp)
	return list.slice(0, 5)
static func blocked(w: Node, owner: int, target: int) -> String:
	var id := F.id_of(w, owner)
	if Regional.POWERS.has(id): return Regional.blocked(w, owner, target)
	var p: Dictionary = def(id)
	for key in p.needs:
		if not owned(w, owner, key): return "Needs supplied " + str(w.building_defs.get(key, {}).get("name", key))
	for r in p.costs:
		if funds(w, owner, r) < float(p.costs[r]): return "Needs %d %s" % [int(p.costs[r]), r]
	if p.target and (target < 0 or target == owner or target >= w.diplomacy.n or w.diplomacy.defeated(target)): return "Choose a nation"
	match id:
		"uk", "indonesia", "netherlands":
			if w.diplomacy.allied(owner, target): return "Not on an ally"
		"france":
			if w.diplomacy.at_war(owner, target) or w.diplomacy.rel(owner, target) < 20.0: return "Needs a partner at peace (+20 relations or better)"
			if bonus(w, target, "deterred") > 0.0: return "Already under a nuclear guarantee"
		"south_korea", "australia", "italy":
			if w.diplomacy.at_war(owner, target) or w.diplomacy.rel(owner, target) < 10.0: return "Needs a partner at peace (+10 relations or better)"
		"brazil":
			if w.diplomacy.at_war(owner, target) or not w.diplomacy.pact[owner][target]: return "Needs a trade partner at peace"
			if not owned(w, target, "port"): return "Partner needs a supplied port"
		"ukraine":
			if not w.diplomacy.at_war(owner, target): return "Only on an enemy you are at war with"
			if strike_targets(w, target).is_empty(): return "No buildings to strike there"
		"north_korea":
			if w.diplomacy.allied(owner, target): return "Not on an ally"
			if funds(w, target, "money") < 100.0: return "Its treasury is nearly empty"
		"pakistan":
			if w.diplomacy.at_war(owner, target) or w.diplomacy.rel(owner, target) < 20.0: return "Needs a friendly nation (+20 relations or better)"
			if w.diplomacy.allied(owner, target): return "Already allied"
		"syria":
			if partners(w, owner).is_empty(): return "Needs a partner at +20 relations or better"
		"afghanistan":
			if target < 0 or target == owner or w.diplomacy.defeated(target): return "Choose a nation"
			if not w.diplomacy.at_war(owner, target) and w.diplomacy.rel(owner, target) > -40.0: return "Only against an enemy (at war, or -40 relations or worse)"
			if insurgency_targets(w, target).is_empty(): return "No buildings to strike there"
	return ""
static func effect(w: Node, kind: String, owner: int, value: float, duration: float, by := -1) -> Dictionary:
	var e := {"kind": kind, "nation": owner, "by": owner if by < 0 else by, "value": value, "until": w.game_time + duration}
	w.power_effects.append(e)
	return e
static func bonus(w: Node, owner: int, kind: String) -> float:
	var works: float = w.works.bonus(owner, kind) if w.get("works") != null else 0.0   # what its great works add (great_works.gd)
	if w.power_effects.is_empty():
		return works
	var value: float = Regional.bonus(w, owner, kind)
	for e in w.power_effects:
		if e.kind == "extra_" + kind and int(e.nation) == owner and float(e.until) > w.game_time:
			var source := int(e.get("by", owner))
			if w.diplomacy.defeated(source) or (e.kind in ["extra_deterred", "extra_voyage"] and w.diplomacy.at_war(source, owner)): continue
			if e.has("ally") and (w.diplomacy.defeated(int(e.ally)) or not w.diplomacy.allied(source, int(e.ally))): continue
			value = maxf(value, float(e.value))
	return value + works
static func use_food_diplomacy(w: Node, owner: int, target: int) -> void:
	var e := effect(w, "extra_food_aid", target, 150, 86400, owner)
	e.eta = 30.0 * (1.0 - bonus(w, owner, "voyage"))

## The capital of `owner` (its HQ), or null.
static func capital(w: Node, owner: int):
	for b in w.buildings:
		if b.owner == owner and b.key == "hq" and not b.dead: return b
	return null

## United Kingdom: the London market stops insuring the rival's cargo.
static func use_insurance_ban(w: Node, owner: int, target: int) -> void:
	effect(w, "sea_ban", target, 1.0, 150, owner)
	effect(w, "income", target, 0.85, 150, owner)
	w.diplomacy.change(owner, target, -12.0)

## France: nuclear-capable aircraft are stationed on a partner's soil for a while and the partner joins the
## exercises; Paris keeps command and the partner gets no warhead. Rivals will not start a war with it
## (diplomacy.ai_wants_war), and those hostile to it think the less of France. A war already begun goes on.
static func use_forward_deterrence(w: Node, owner: int, target: int) -> void:
	effect(w, "extra_deterred", target, 1.0, float(def("france").duration), owner)
	w.diplomacy.change(owner, target, 10.0)
	for rival in range(w.diplomacy.n):
		if rival != owner and rival != target and not w.diplomacy.defeated(rival) and w.diplomacy.rel(rival, target) < -35.0:
			w.diplomacy.change(rival, owner, -6.0)

## Netherlands: the lithography and chip tools its firms make are withheld. The target's military factories stand
## still for a minute, then work slower, and its income falls a tenth, until the embargo is lifted.
static func use_chip_embargo(w: Node, owner: int, target: int) -> void:
	effect(w, "production", target, 0.0, 60.0, owner)
	effect(w, "income", target, 0.9, float(def("netherlands").duration), owner)
	w.diplomacy.change(owner, target, -12.0)

## Italy: investment in a partner's energy sector, in the way of the Mattei Plan. The partner receives the
## money Italy paid and relations rise; the new contracts bring Italy oil and gas.
static func use_energy_partnership(w: Node, owner: int, target: int) -> void:
	for r in ["oil", "gas"]:
		var cap: float = float(w.economy.caps.get(r, INF)) if owner == 0 else 500.0
		stock(w, owner)[r] = minf(cap, funds(w, owner, r) + 150.0)
	if target == 0: w.economy.res.money += 500.0
	else: nation(w, target).money += 500.0
	w.diplomacy.change(owner, target, 15.0)

## South Korea: tanks and howitzers for a partner, on export credit.
static func use_arms_export(w: Node, owner: int, target: int) -> void:
	var hq = capital(w, target)
	if hq != null:
		var Airlift := preload("res://scripts/airlift.gd")
		var occupied: Array = []
		for i in range(3):
			var prefer: Vector3 = hq.root.position + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 3.0 + 0.4) * 20.0
			var at: Vector3 = Airlift.landing_spot(w, hq.root.position, occupied, prefer, 36.0)
			if at == Vector3.INF:
				at = w.land_point(prefer, 12.0)
			occupied.append(at)
			var u: Dictionary = w.spawn_unit("artillery" if i == 2 else "tank", at, target)
			u.exported_by = owner
		if target == 0 and w.economy != null:
			w.economy.recalculate()
	if owner == 0: w.economy.res.money += 900.0
	else: nation(w, owner).money += 900.0
	w.diplomacy.change(owner, target, 15.0)

## Saudi Arabia: the cartel cuts output; oil is dear and Riyadh earns more.
static func use_output_cut(w: Node, owner: int) -> void:
	effect(w, "oil_shock", owner, 0.35, 180)
	effect(w, "income", owner, 1.15, 180)
	for other in range(w.diplomacy.n):
		if other != owner and not w.diplomacy.defeated(other) and preload("res://scripts/national_arsenal.gd").identity(w, other) == "blue":
			w.diplomacy.change(owner, other, -8.0)

## How far an output cut lifts the price of `res` now (market.gd).
static func price_shock(w: Node, res: String) -> float:
	var up := 0.0
	if res == "oil":
		for e in w.power_effects:
			if e.kind == "oil_shock" and float(e.until) > w.game_time: up = maxf(up, Policies.value(w, e))
	return up

## Indonesia: no nickel and no palm oil for a rival.
static func use_export_ban(w: Node, owner: int, target: int) -> void:
	effect(w, "production", target, 0.0, 45, owner)
	effect(w, "income", target, 0.9, 120, owner)
	w.diplomacy.change(owner, target, -10.0)

## Ukraine: what long-range drones go for first: refineries, power, factories.
static func strike_targets(w: Node, target: int) -> Array:
	var order := ["oilRefinery", "powerPlant", "nuclearReactor", "extractor", "tankFactory", "airfield", "ammoDepot"]
	var list: Array = w.buildings.filter(func(b): return b.owner == target and b.built and not b.dead and b.key in order)
	list.sort_custom(func(a, b): return order.find(a.key) < order.find(b.key))
	return list.slice(0, 2)

static func use_drone_strikes(w: Node, owner: int, target: int) -> void:
	for b in strike_targets(w, target):
		w.damage(b, b.max_hp * 0.35, {"owner": owner, "key": "drone", "dead": true})
	effect(w, "income", target, 0.88, 120, owner)

## North Korea: state hackers empty a quarter of the rival's treasury.
static func use_crypto_heist(w: Node, owner: int, target: int) -> int:
	var take := minf(funds(w, target, "money") * 0.25, 900.0)
	if target == 0: w.economy.res.money -= take
	else: nation(w, target).money -= take
	if owner == 0: w.economy.res.money += take
	else: nation(w, owner).money += take
	if randf() < 0.5:
		w.diplomacy.change(owner, target, -15.0)   # traced
	return int(take)

## Egypt: priority through the canal for a friend; closed to an enemy.
static func use_suez(w: Node, owner: int, target: int) -> bool:
	if w.diplomacy.at_war(owner, target):
		effect(w, "sea_ban", target, 1.0, 120, owner)
		return false
	effect(w, "extra_voyage", target, 0.3, 120, owner)
	w.diplomacy.change(owner, target, 12.0)
	return true

## Australia: ore for a partner; money for Australia.
static func use_minerals_pact(w: Node, owner: int, target: int) -> void:
	for r in ["iron", "uranium"]:
		var cap: float = float(w.economy.caps.get(r, INF)) if target == 0 else 500.0
		stock(w, target)[r] = minf(cap, funds(w, target, r) + float(POWERS.australia.costs[r]))
	if owner == 0: w.economy.res.money += 700.0
	else: nation(w, owner).money += 700.0
	w.diplomacy.change(owner, target, 15.0)

## Pakistan: an attack on one is an attack on both.
static func use_defence_pact(w: Node, owner: int, target: int) -> void:
	w.diplomacy.set_flag(w.diplomacy.alliance, owner, target, true)
	w.diplomacy.change(owner, target, 10.0)
## Iraq: four riflemen and two rocket teams at the capital; Washington frowns, Tehran smiles.
static func use_popular_mobilization(w: Node, owner: int) -> void:
	var capital = null
	for b in w.buildings:
		if b.owner == owner and b.key == "hq" and not b.dead: capital = b
	if capital == null: return
	var Airlift := preload("res://scripts/airlift.gd")
	var occupied: Array = []
	for i in range(6):
		var prefer: Vector3 = capital.root.position + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 6.0) * 16.0
		var at: Vector3 = Airlift.landing_spot(w, capital.root.position, occupied, prefer, 32.0)
		if at == Vector3.INF:
			at = w.land_point(prefer, 10.0)
		occupied.append(at)
		var u: Dictionary = w.spawn_unit("rocketSoldier" if i % 3 == 2 else "soldier", at, owner)
		u.militia = true
	if owner == 0 and w.economy != null:
		w.economy.recalculate()
	for other in range(w.diplomacy.n):
		if other == owner or w.diplomacy.defeated(other): continue
		match preload("res://scripts/national_arsenal.gd").identity(w, other):
			"blue": w.diplomacy.change(owner, other, -6.0)
			"gold": w.diplomacy.change(owner, other, 4.0)

## Syria: the nations at +20 relations or better (four at most).
static func partners(w: Node, owner: int) -> Array:
	var out := []
	for other in range(w.diplomacy.n):
		if other != owner and not w.diplomacy.defeated(other) and not w.diplomacy.at_war(owner, other) and w.diplomacy.rel(owner, other) >= 20.0:
			out.append(other)
	return out.slice(0, 4)

static func use_reconstruction_aid(w: Node, owner: int) -> int:
	var paid := 250.0 * partners(w, owner).size()
	# Pledges take time to arrive (step() pays them).
	var pledge := effect(w, "extra_aid", owner, paid, 86400)
	pledge.eta = 30.0
	for b in repairs(w, owner):
		var e := effect(w, "extra_repair", owner, minf(b.max_hp * 0.2, b.max_hp - b.hp), 60)
		if not b.has("reconstruction_tag"): b.reconstruction_tag = str(Time.get_ticks_usec()) + ":" + str(b.root.get_instance_id())
		e.tag = b.reconstruction_tag
		e.x = b.root.position.x
		e.z = b.root.position.z
		e.key = b.key
		e.last = w.game_time
		e.rate = float(e.value) / 60.0
	return int(paid)

## Afghanistan: the target's standing buildings, its capital spared.
static func insurgency_targets(w: Node, target: int) -> Array:
	return w.buildings.filter(func(b): return b.owner == target and b.built and not b.dead and b.key != "hq")

static func use_insurgent_attacks(w: Node, owner: int, target: int) -> void:
	var list := insurgency_targets(w, target)
	list.shuffle()
	for b in list.slice(0, 3):
		w.damage(b, b.max_hp * 0.3, {"owner": owner, "key": "insurgents", "covert": true})
	var e := effect(w, "income", target, 0.85, 90, owner)
	e.erase("ally")
	for other in range(w.diplomacy.n):
		if other != owner and not w.diplomacy.defeated(other):
			w.diplomacy.change(owner, other, -15.0 if other == target else -5.0)

static func use(w: Node, owner: int, target: int) -> String:
	var id := F.id_of(w, owner)
	if Regional.POWERS.has(id): return Regional.use(w, owner, target)
	if not pay(w, owner, def(id).costs): return "Insufficient resources"
	var me: String = w.diplomacy.name_of(owner)
	var who: String = w.diplomacy.name_of(target) if target >= 0 else ""
	match id:
		"uk":
			use_insurance_ban(w, owner, target)
			return "%s: the London market stops insuring %s's cargo. Its sea trade stops and its income falls until the ban is lifted." % [me, who]
		"france":
			use_forward_deterrence(w, owner, target)
			return "%s extends its nuclear deterrent over %s: rivals will not start a war with it." % [me, who]
		"netherlands":
			var stops: String = "only work slower" if Policies.prepared(w, target) else "stand still for a minute, then work slower"
			use_chip_embargo(w, owner, target)
			return "%s withholds its chip tools from %s: its factories %s, and its income falls until the embargo is lifted." % [me, who, stops]
		"italy":
			use_energy_partnership(w, owner, target)
			return "%s invests in %s's energy sector: contracts bring oil and gas home." % [me, who]
		"south_korea":
			use_arms_export(w, owner, target)
			return "%s sells tanks and howitzers to %s on export credit: $900 earned." % [me, who]
		"saudi":
			use_output_cut(w, owner)
			return "%s leads an OPEC+ output cut: the price of oil climbs." % me
		"brazil": use_food_diplomacy(w, owner, target)
		"indonesia":
			use_export_ban(w, owner, target)
			return "%s bans nickel and palm oil exports to %s: its factories stand still." % [me, who]
		"ukraine":
			use_drone_strikes(w, owner, target)
			return "%s's long-range drones strike refineries and plants deep in %s." % [me, who]
		"north_korea":
			return "Hackers emptied $%d from %s's treasury." % [use_crypto_heist(w, owner, target), who]
		"egypt":
			return ("%s grants %s priority through the Suez Canal." if use_suez(w, owner, target) else "%s closes the Suez Canal to %s.") % [me, who]
		"australia":
			use_minerals_pact(w, owner, target)
			return "%s signs a critical minerals pact with %s: ore delivered, $700 earned." % [me, who]
		"pakistan":
			use_defence_pact(w, owner, target)
			return "%s and %s sign a mutual defence pact: an attack on one is an attack on both." % [me, who]
		"iraq": use_popular_mobilization(w, owner)
		"syria": return "%s secured $%d in reconstruction pledges, arriving in 30 seconds." % [w.diplomacy.name_of(owner), use_reconstruction_aid(w, owner)]
		"afghanistan": use_insurgent_attacks(w, owner, target)
	return "%s activated %s." % [w.diplomacy.name_of(owner), def(id).name]
## A closed strait, an insurance ban or a closed canal (on this nation).
static func sea_closed(w: Node, owner: int) -> bool:
	return w.power_effects.any(func(e): return Policies.closes_sea(w, e, owner))
## A targeted ban closes either end. A strait closure exempts its own operator's voyages.
static func route_closed(w: Node, operator: int, partner: int) -> bool:
	return sea_closed(w, operator) or w.power_effects.any(func(e): return e.kind == "sea_ban" and int(e.nation) == partner and float(e.until) > w.game_time)

static func step(w: Node, delta: float) -> void:
	Regional.step(w)
	for e in w.power_effects:
		if not str(e.kind).begins_with("extra_"): continue
		var source := int(e.get("by", e.nation))
		if w.diplomacy.defeated(int(e.nation)) or w.diplomacy.defeated(source):
			e.until = 0.0
			continue
		if e.kind in ["extra_deterred", "extra_voyage"] and w.diplomacy.at_war(source, int(e.nation)):
			e.until = 0.0
			continue
		if e.has("ally") and not w.diplomacy.allied(source, int(e.ally)):
			e.until = 0.0
			continue
		if e.kind == "extra_repair":
			var elapsed := maxf(0.0, minf(w.game_time, float(e.until)) - float(e.last))
			e.last = w.game_time
			var found := false
			for b in w.buildings:
				if b.owner == int(e.nation) and b.key == e.key and b.get("reconstruction_tag", "") == e.get("tag", "") and not b.dead and absf(b.root.position.x - float(e.x)) < 0.1 and absf(b.root.position.z - float(e.z)) < 0.1:
					found = true
					var amount := minf(float(e.value), float(e.rate) * elapsed)
					b.hp = minf(b.max_hp, b.hp + amount)
					e.value = maxf(0.0, float(e.value) - amount)
					break
			if not found: e.until = 0.0
		if e.kind == "extra_aid" and float(e.until) > w.game_time:
			e.eta = float(e.eta) - delta
			if e.eta <= 0.0:
				e.until = 0.0
				if int(e.nation) == 0: w.economy.res.money += float(e.value)
				else: nation(w, int(e.nation)).money += float(e.value)
				_notice(w, int(e.nation), -1, "Reconstruction aid arrived: $%d." % int(e.value))
			continue
		if e.kind != "extra_food_aid" or float(e.until) <= w.game_time: continue
		var target := int(e.nation)
		if w.diplomacy.at_war(source, target) or not w.diplomacy.pact[source][target] or not owned(w, source, "port") or not owned(w, target, "port"):
			e.until = 0.0
			_notice(w, source, target, "Food aid lost: the trade route collapsed.")
			continue
		if route_closed(w, source, target): continue
		e.eta = float(e.eta) - delta
		if e.eta > 0.0: continue
		e.until = 0.0
		var sabotage: bool = source == 0 and w.market.sabotaged > 0
		if sabotage: w.market.sabotaged -= 1
		var risk := clampf(0.08 - escorts(w, source) * 0.015, 0.015, 0.08) * (1.0 - bonus(w, source, "shipping"))
		if sabotage or randf() < risk:
			_notice(w, source, target, "Food aid lost at sea.")
			continue
		var cap: float = w.economy.caps.food if target == 0 else 500.0
		stock(w, target).food = minf(cap, funds(w, target, "food") + float(e.value))
		w.diplomacy.change(source, target, 18.0)
		_notice(w, source, target, "Food aid arrived: 150 food delivered, relations +18.")
static func _notice(w: Node, source: int, target: int, message: String) -> void:
	if w.hud != null and (source == 0 or target == 0): w.hud.notice(message)
## Whom a rival aims its lever at: a hostile one only at an enemy (at war, or
## at -30 or worse; one at war first), a friendly one at its closest partner.
static func ai_target(w: Node, owner: int) -> int:
	var id := F.id_of(w, owner)
	var power: Dictionary = def(id)
	if not power.target: return -1
	var d: Node = w.diplomacy
	var best := -1
	var score := -INF
	for target in range(w.map.nations.size()):
		if target == owner or d.defeated(target) or blocked(w, owner, target) != "": continue
		var s: float
		if power.get("hostile", false):
			if not d.at_war(owner, target) and d.rel(owner, target) > -30.0: continue
			s = (1000.0 if d.at_war(owner, target) else 0.0) - d.rel(owner, target)
		else:
			s = d.rel(owner, target)
		if s > score:
			score = s
			best = target
	return best
## Rival factions have a small saved civilian model, driven by their real stocks.
static func civic_income(w: Node, n: Dictionary, delta: float) -> float:
	var p := F.profile(w, int(n.id))
	var stats: Dictionary = p.get("bonus", {})
	var tax: Dictionary = w.economy.TAX_POLICIES.get(n.get("tax_policy", "Standard"), w.economy.TAX_POLICIES.Standard)
	var happy := clampf(60.0 + float(tax.approval) + float(stats.get("happiness", 0.0)) + bonus(w, n.id, "happiness"), 0, 100)
	var health := clampf(55.0 + (12.0 if n.get("civil_programme") == "Public clinics" and w.game_time < float(n.get("programme_until", 0)) else 0.0) + float(stats.get("health", 0.0)) + bonus(w, n.id, "health"), 0, 100)
	var citizens := float(n.get("civilians", 120.0))
	var cap := float(n.get("civil_capacity", 200.0))
	cap *= 1.0 + float(stats.get("civCapPct", 0.0))
	var growth := citizens * (happy - 45.0) / 50.0 * health / 100.0 * 0.0025 * float(p.get("growth", 1.0))
	if funds(w, n.id, "food") < 0.5: growth -= citizens * 0.005
	n.civilians = clampf(citizens + growth * delta, 20.0, cap)
	n.happiness = happy
	n.health = health
	return float(tax.factor) * clampf(float(n.civilians) / 120.0, 0.5, 1.5)

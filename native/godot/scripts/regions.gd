extends RefCounted
## Governing the country: two to five regions, a share of the nation's income for them, and a budget day once a season.
##
## A region is a city with the villages nearest to it; the capital leads one too. The government decides how much of its
## income goes to the regions (`share`), how much of that each gets (`weight`) and what for (`aim`); the mayors do the
## rest: they save up, choose the town, the building and the plot, and hire the contractors. You may still build
## anything anywhere yourself.
##
## Budget day closes each season: one letter with what the regions did and what they ask for. No answer leaves the
## budget as it is. A region that got what it asked for is happier for it, one that did not less. With regions to speak for
## them, the towns send no requests in between (town_hall.gd).
##
## The seat of government. A nation whose capital falls and that still holds a city governs from the largest one
## (`capital_fell`); it falls with its last city. The capital it lost becomes a city like any other.

const CityPlanner := preload("res://scripts/city_planner.gd")
const Daylight := preload("res://scripts/daylight.gd")
const TERM := Daylight.SEASON_LENGTH   # from one budget day to the next
const MOST := 5
const SHARES := [0.0, 0.1, 0.2, 0.3]
const WEIGHTS := {"None": 0.0, "Less": 0.5, "Normal": 1.0, "More": 2.0}
const CONTRACT := 1.1        # contractors cost a tenth more than your own workers
const FUND_LIMIT := 2500.0
const EVERY := 5.0
const MOVING := 0.25         # of the treasury lost when a government flees
## aim: [name, what the mayors do with it]
const AIMS := {
	"any": ["Mayors decide", "Whatever the region lacks most"],
	"homes": ["Homes", "Cottages in the villages, blocks and towers in the city. People follow them"],
	"food": ["Farming", "Farms round the villages, and stores for the harvest"],
	"services": ["Services", "Schools, parks, clinics and places of worship: people stay where life is good"],
	"trade": ["Trade", "Markets, banks and offices, which raise income"],
}
const ASKS := {"homes": "more homes", "food": "farms", "services": "schools and clinics", "trade": "markets and work"}
const SERVICES := ["school", "park", "worship", "hospital", "library", "policeStation", "fireStation", "university"]
const TRADE := ["market", "bank", "techPark", "railwayStation"]

var w: Node
var share := -1.0            # not chosen yet: a fifth in a country with regions
var plans := {}              # key of the leading city -> {weight, aim, fund, built: [keys], spent, ask, people_was}
var year := 0                # budgets closed so far
var income := 0.0            # paid to the regions a second, for the panel
var last := {}               # the report of the last budget day
var seats: Array = []        # halls that became capitals (their key is restored with the buildings, their homes here)
var _day := 0.0
var _t := 0.0
var _turn := 0
var _map: Array = []
var _map_at := -99.0

func _init(world: Node) -> void:
	w = world

func enabled() -> bool:
	return w.get("towns") != null and w.towns.enabled() and w.get("townsfolk") != null

## Regions begin with the second town: a lone capital is governed directly.
func active() -> bool:
	return enabled() and w.towns.halls(0).size() >= 2

func rate() -> float:
	return share if share >= 0.0 else (0.2 if not w.homeland.began.is_empty() else 0.0)

# ---------------------------------------------------------------- the map of regions

## [{key, name, centre, towns: [halls], people, room}], the capital's first.
func list(owner := 0) -> Array:
	if owner == 0 and _map_at == w.game_time and _map.all(func(r): return is_instance_valid(r.centre.root)): return _map
	var halls: Array = w.towns.halls(owner)
	var centres: Array = halls.filter(func(b): return b.key != "villageCenter")
	if centres.is_empty(): centres = halls.slice(0, 1)
	centres.sort_custom(func(a, b): return (a.key == "hq" and b.key != "hq") or ((a.key == "hq") == (b.key == "hq") and w.townsfolk.people_in(a) > w.townsfolk.people_in(b)))
	centres = centres.slice(0, MOST)
	var out := centres.map(func(c): return {"key": w.towns.key_of(c), "name": w.towns.name_of(c) + " region", "centre": c, "towns": [], "people": 0.0, "room": 0.0})
	for h in halls:
		var best: Dictionary = out[0]
		for r in out:
			if h.root.position.distance_squared_to(r.centre.root.position) < h.root.position.distance_squared_to(best.centre.root.position): best = r
		best.towns.append(h)
		best.people += w.townsfolk.people_in(h)
		best.room += float(w.towns.of(h).get("room", 0.0))
	if owner == 0:
		_map = out
		_map_at = w.game_time
	return out

func region_of(hall: Dictionary) -> Dictionary:
	for r in list(int(hall.owner)):
		if r.towns.any(func(h): return is_same(h, hall)): return r
	return {}

func plan(key: String) -> Dictionary:
	if not plans.has(key): plans[key] = {"weight": 1.0, "aim": "any", "fund": 0.0, "built": [], "spent": 0.0, "ask": "", "people_was": -1.0}
	return plans[key]

# ---------------------------------------------------------------- time

func update(delta: float) -> void:
	if not enabled() or w.match_stopped(): return
	_t += delta
	if _t < 1.0: return
	var dt := _t
	_t = 0.0
	income = 0.0
	if not active(): return
	var all := list()
	_pay(all, dt)
	_turn += 1
	if _turn % int(EVERY) == 0: _build(all[(_turn / int(EVERY)) % all.size()])
	_day += dt
	if _day >= TERM:
		_day = 0.0
		budget_day()
	elif year == 0 and plan(all[0].key).ask == "" and w.game_time > 10.0:
		for r in all: _open_term(r)

func _pay(all: Array, dt: float) -> void:
	# What a lost city had saved goes back to the capital's region.
	for k in plans.keys():
		if not all.any(func(r): return r.key == k):
			plan(all[0].key).fund = float(plan(all[0].key).fund) + float(plans[k].fund)
			plans.erase(k)
	var part := rate()
	var weights := 0.0
	for r in all: weights += float(plan(r.key).weight)
	if part <= 0.0 or weights <= 0.0: return
	var put: float = minf(maxf(0.0, float(w.economy.rates.get("money", 0.0))) * part, maxf(0.0, float(w.economy.res.money)) / dt)
	for r in all:
		var p := plan(r.key)
		var mine: float = minf(put * dt * float(p.weight) / weights, maxf(0.0, FUND_LIMIT - float(p.fund)))
		p.fund = float(p.fund) + mine
		w.economy.res.money -= mine
		income += mine / dt

# ---------------------------------------------------------------- what the mayors build

## What a region lacks most: a key of AIMS.
func lacks(r: Dictionary) -> String:
	if float(r.people) > float(r.room) * 0.93: return "homes"
	if float(w.economy.rates.get("food", 0.0)) < 0.0 and r.towns.any(func(h): return h.key == "villageCenter"): return "food"
	var have := _have(r)
	if SERVICES.slice(0, 4).any(func(k): return not have.has(k) and _may(k)): return "services"
	if not have.has("market") and _may("market"): return "trade"
	return "homes" if float(r.people) > float(r.room) * 0.8 else ("services" if have.has("bank") else "trade")

func _have(r: Dictionary) -> Dictionary:
	var out := {}
	var halls: Dictionary = w.logistics.towns_by_owner()
	for b in w.buildings:
		if b.owner != 0 or b.dead: continue
		var town = w.logistics.settlement_of(b, halls)
		if r.towns.any(func(h): return is_same(h, town)): out[b.key] = int(out.get(b.key, 0)) + 1
	return out

func _may(key: String) -> bool:
	return w.building_defs.has(key) and preload("res://scripts/progression.gd").building_blocked(w, 0, key) == "" and preload("res://scripts/national_variants.gd").builds(w, 0, key)

func price(key: String) -> float:
	return roundf(w.ai.weighted_cost(w.building_defs[key].cost) * CONTRACT)

## The building the region's mayor is saving for: [key, hall], or [].
func choice(r: Dictionary) -> Array:
	var aim: String = plan(r.key).aim
	if aim == "any": aim = lacks(r)
	var city: Dictionary = r.centre
	var villages: Array = r.towns.filter(func(h): return h.key == "villageCenter")
	# The fullest town gets the homes, the one with the most people the rest.
	villages.sort_custom(func(a, b): return _full(a) > _full(b))
	var have := _have(r)
	match aim:
		"homes":
			if not villages.is_empty() and _full(villages[0]) > _full(city): return ["cottage", villages[0]]
			var kinds: Array = ["residential", "apartments"].filter(_may)
			if kinds.is_empty(): return ["cottage", villages[0] if not villages.is_empty() else city]
			kinds.sort_custom(func(a, b): return int(have.get(a, 0)) < int(have.get(b, 0)))
			return [kinds[0], city]
		"food":
			if int(have.get("farm", 0)) >= 3 * r.towns.size() and not have.has("foodDepot"): return ["foodDepot", city]
			return ["farm", villages[(int(have.get("farm", 0))) % villages.size()] if not villages.is_empty() else city]
	var keys: Array = SERVICES if aim == "services" else TRADE
	var best := ""
	for k in keys:
		if _may(k) and (best == "" or int(have.get(k, 0)) < int(have.get(best, 0))): best = k
	return [best, city] if best != "" else []

func _full(h: Dictionary) -> float:
	var r: Dictionary = w.towns.of(h)
	return float(r.get("people", 0.0)) / maxf(float(r.get("room", 1.0)), 1.0)

func _build(r: Dictionary) -> void:
	var p := plan(r.key)
	if float(p.fund) < 120.0 or w.towns.occupied(r.centre): return
	if w.buildings.filter(func(b): return b.owner == 0 and b.get("mayor", false) and not b.built and not b.dead).size() >= 3: return
	var t0: int = w.clock()
	var want := choice(r)
	w.spent("    region choice", t0)
	if want.is_empty() or not _may(want[0]) or float(p.fund) < price(want[0]): return
	for hall in [want[1]] + r.towns.filter(func(h): return not is_same(h, want[1])):
		t0 = w.clock()
		var at = _plot(want[0], hall)
		w.spent("    region plot", t0)
		if at == null: continue
		var b: Dictionary = w.place_building(want[0], at, 0, false)
		b.contract = true   # (contractors: world.update_construction)
		b.mayor = true
		w.close_navigation(b.root.position, w.DISTRICT_NAV_SIZE if w.is_district(b.key) else b.footprint)
		w.refresh_streets()
		p.fund = float(p.fund) - price(want[0])
		p.spent = float(p.spent) + price(want[0])
		p.built.append(want[0])
		return
	p.aim_full = w.game_time   # no plot is left for it in the whole region

func _plot(key: String, hall: Dictionary):
	if w.towns.occupied(hall) or not hall.get("supplied", true): return null
	var centre: Vector2i = w.logistics.world_hex(hall.root.position)
	var options := []
	for q in range(-3, 4):
		for s in range(maxi(-3, -q - 3), mini(3, -q + 3) + 1):
			var h := centre + Vector2i(q, s)
			if not w.logistics.DIRECTIONS.any(func(d): return w.district_hex.has(h + d) and not w.district_hex[h + d].dead and w.district_hex[h + d].owner == 0): continue
			if w.site_problem(key, w.logistics.hex_center(h), 0) == "": options.append(h)
	if options.is_empty(): return null
	return CityPlanner.best(w, 0, key, options)

# ---------------------------------------------------------------- budget day

func _open_term(r: Dictionary) -> void:
	var p := plan(r.key)
	p.ask = lacks(r)
	p.people_was = float(r.people)
	p.built = []
	p.spent = 0.0

func left() -> float:
	return TERM - _day

func budget_day() -> void:
	year += 1
	var all := list()
	var rows := []
	var people := 0.0
	var was := 0.0
	var spent := 0.0
	var built := 0
	for r in all:
		var p := plan(r.key)
		var got: bool = p.built.any(func(k): return serves(k) == p.ask)
		if p.ask != "":
			for h in r.towns:
				var t: Dictionary = w.towns.of(h)
				for g in ["residents", "merchants" if p.ask == "trade" else "workers"]: t.groups[g] = clampf(float(t.groups[g]) + (12.0 if got else -6.0), 0.0, 100.0)
		people += float(r.people)
		was += float(p.people_was) if float(p.people_was) >= 0.0 else float(r.people)
		spent += float(p.spent)
		built += p.built.size()
		rows.append({"name": r.name, "people": int(r.people), "was": int(p.people_was), "built": p.built.duplicate(), "asked": p.ask, "got": got})
	last = {"year": year, "people": int(people), "was": int(was), "spent": int(spent), "built": built, "rows": rows}
	for r in all: _open_term(r)
	for b in w.towns.halls():
		var t: Dictionary = w.towns.of(b)
		t.people_was = float(t.get("people", 0.0))
	if w.get("politics") != null and w.politics.delegated("interior"):
		w.hud.notice("Budget day: the minister of the interior keeps the regions' budget as it is.")
		return
	w.hud.choose("BUDGET DAY · %s, YEAR %d" % [Daylight.season_name(w.game_time).to_upper(), Daylight.year(w.game_time)], letter(all), [
		["As last season", "good", func(): pass, "%d%% of the income goes to the regions" % roundi(rate() * 100.0)],
		["Open the budget", "", func(): w.hud.open_works("regions"), "Shares and aims, region by region"]])

func letter(all: Array) -> String:
	var change: int = int(last.people) - int(last.was)
	var words := "%d people live in your towns, %s than a season ago. " % [last.people, "%d more" % change if change >= 0 else "%d fewer" % -change]
	words += "The mayors put up %d building%s for $%d." % [last.built, "" if last.built == 1 else "s", last.spent] if int(last.built) > 0 else "The regions built nothing."
	var asks := PackedStringArray()
	for r in all: asks.append("%s asks for %s" % [w.towns.name_of(r.centre), ASKS[plan(r.key).ask]])
	return words + "\n" + ". ".join(asks) + "."

static func serves(key: String) -> String:
	if key in ["residential", "cottage", "apartments"]: return "homes"
	if key in ["farm", "foodDepot"]: return "food"
	return "services" if key in SERVICES else "trade"

# ---------------------------------------------------------------- the seat of government

## A capital has been taken or destroyed. Returns whether its nation governs on, from another city.
func capital_fell(town: Dictionary, from: int) -> bool:
	if not town.dead: _set_hall(town, "cityCenter")
	if not enabled() or w.buildings.any(func(b): return b.owner == from and b.key == "hq" and not b.dead): return false
	var cities: Array = w.towns.halls(from).filter(func(b): return b.key == "cityCenter" and not w.towns.occupied(b) and not is_same(b, town))
	if cities.is_empty(): return false
	cities.sort_custom(func(a, b): return w.townsfolk.people_in(a) > w.townsfolk.people_in(b))
	var seat: Dictionary = cities[0]
	_set_hall(seat, "hq")
	if from == 0: w.economy.res.money *= 1.0 - MOVING
	elif w.market.ai_nation(from) != null: w.market.ai_nation(from).money *= 1.0 - MOVING
	w.economy.recalculate()
	w.logistics.dirty = true
	if from == 0: w.hud.notice("The capital has fallen. The government goes on from %s, without a quarter of the treasury. If it loses its last city, the war is lost." % w.towns.name_of(seat), seat.root.position)
	else: w.hud.notice("World news: %s's capital has fallen. Its government goes on from %s." % [w.diplomacy.name_of(from), w.towns.name_of(seat)], seat.root.position)
	return true

## The hall keeps its walls and its people; what it is changes. A seat of government keeps the city's own homes.
func _set_hall(b: Dictionary, key: String) -> void:
	b.key = key
	b.def = w.building_defs[key].duplicate(true)
	if key == "hq":
		b.def.provides.merge(w.building_defs.cityCenter.provides)
		var k: String = w.towns.key_of(b)
		if not k in seats: seats.append(k)
	else: seats.erase(w.towns.key_of(b))
	b.queue.clear()
	b.queue_costs = []
	b.queue_prog = 0.0
	if w.ai != null: w.ai._hq_cache.clear()

func capture() -> Dictionary:
	return {"share": share, "plans": plans, "year": year, "day": _day, "last": last, "seats": seats,
		"sites": w.buildings.filter(func(b): return b.get("mayor", false) and not b.built and not b.dead).map(func(b): return w.towns.key_of(b))}.duplicate(true)

func restore(data: Dictionary) -> void:
	share = float(data.get("share", -1.0))
	plans = data.get("plans", {}).duplicate(true)
	year = int(data.get("year", 0))
	_day = float(data.get("day", 0.0))
	last = data.get("last", {}).duplicate(true)
	seats = data.get("seats", []).duplicate()
	_map_at = -99.0
	var sites: Array = data.get("sites", [])
	for b in w.buildings:
		var k: String = w.towns.key_of(b)
		if b.key == "hq" and k in seats:
			b.def = b.def.duplicate(true)
			b.def.provides.merge(w.building_defs.cityCenter.provides)
		if not b.built and k in sites:
			b.contract = true
			b.mayor = true

extends RefCounted
## The country a nation starts with (match_config "country"): its capital, cities and villages under their real names
## (gazetteer.gd), joined by roads, instead of one town hall on empty land.
## New Game offers three starts (match_config): "One city" (start "city", the default) founds only the capital, a small city
## with everything in one place (`found_city`); "Whole country" (country) is the rest of this file; "From scratch" neither.
##
## Where. Each hex of dry land belongs to the capital from which it is reached soonest by land. A city or village
## lies from the capital in the direction it lies in life, near or far in proportion, on the best ground there is.
## How much. A wider country has more towns, but no nation more than BALANCE times the narrowest one's land would
## give, and all nations together no more than ROOF buildings (every quarter costs drawing time).
## What it counts for. Inherited homes are full of people already (HOMES of the usual room), who take
## them for granted. Running the old country
## takes RUNNING of what its people pay, and it does not count toward the next era, the economic victory or a
## rival's building pace: those measure what a government adds.

const Gazetteer := preload("res://scripts/gazetteer.gd")
const Factions := preload("res://scripts/factions.gd")
const SETTLEMENTS := ["hq", "cityCenter", "villageCenter"]
const BALANCE := 1.7
const ROOF := 190.0
const APART := 74.0          # metres between two halls (world.site_problem asks for 70)
const COUNTRYSIDE := 125.0
const BORDER := 24.0         # and beyond a rival town's own radius
const EDGE := 26.0
const FARTHEST := 300.0
const ROAD_THERE := 0.3      # what a stretch costs once a road runs there, beside level ground at 1
const HOMES := 0.4
const RUNNING := 0.92
const SETTLED := 0.9
const LAND_SPENT := 0.8      # of what the first land pays
const FULL := 0.7            # how full the homes are on the first day
## Quarters in the order they are laid, from the centre outward.
const CAPITAL := ["ministry", "park", "ministry", "market", "apartments", "worship", "apartments", "residential", "school", "residential", "workerHouse", "warehouse", "cottage", "cottage"]
const FIRST_CITY := ["cottage", "market", "residential", "warehouse", "workerHouse", "farm"]   # the one city of a match that begins with one
const CITY := ["apartments", "residential", "workerHouse", "cottage"]
const VILLAGE := ["cottage", "farm"]

var w: Node
var used := {}               # nation id -> [names taken]
var _roughness := {}
var imports := -1.0          # food a second (larder); not yet known below zero
var lands_paid := {}         # owner -> what of its land's income the old country takes
var people0 := 0.0           # citizens the player's country began with, beyond a new colony's
var began := {}              # owner -> {"villageCenter": n, "cityCenter": n, "buildings": n}

func _init(world: Node) -> void:
	w = world

## The ministries of a capital's government quarter: they come with the country and are never built.
static func define(defs: Dictionary) -> void:
	if defs.has("ministry") or not defs.has("cityHall"): return
	var def: Dictionary = defs.cityHall.duplicate(true)
	def.merge({"name": "Ministry", "provides": {}, "hp": 900, "cost": {"money": 450}, "unique": false,
		"desc": "The offices from which the country is run. They came with it, and earn nothing of their own."}, true)
	defs.ministry = def

# ---------------------------------------------------------------- names

## The real name of a hall `owner` founded, or "" once its list is spent.
func name_for(key: String, owner: int) -> String:
	var id: String = Factions.identity(w, owner)
	if not Gazetteer.PLACES.has(id): return ""
	var taken: Array = used.get_or_add(id, [])
	var places: Dictionary = Gazetteer.PLACES[id]
	var pool: Array = places.villages if key == "villageCenter" else (places.cities.slice(0, 1) if key == "hq" else places.cities.slice(1))
	for p in pool:
		if not str(p[0]) in taken:
			taken.append(str(p[0]))
			return str(p[0])
	return ""

func _name(b: Dictionary, place: Array) -> void:
	used.get_or_add(Factions.identity(w, int(b.owner)), []).append(str(place[0]))
	b.place = str(place[0])

# ---------------------------------------------------------------- laying the country out

func raise() -> void:
	var capitals := {}
	for b in w.buildings:
		if b.key == "hq": capitals[int(b.owner)] = b
	var lands := _lands(capitals)
	var least := INF
	for owner in capitals: least = minf(least, lands[owner].size())
	var share := ROOF / maxf(capitals.size(), 1.0)
	var halls: Array = capitals.values()
	var plans := {}
	for owner in capitals:
		var size := _size(minf(lands[owner].size(), least * BALANCE), share)
		plans[owner] = {"size": size, "cities": [], "villages": []}
	# Every nation's cities before anybody's villages: the better ground goes to the greater place.
	for kind in ["cities", "villages"]:
		for owner in capitals:
			plans[owner][kind] = _found(owner, capitals[owner], kind, int(plans[owner].size[kind]), lands[owner], halls)
	for owner in capitals:
		_roads(owner, capitals[owner], plans[owner].cities + plans[owner].villages, lands[owner])
		w.power_grid.along_roads(owner)   # and a power line beside every road
	var roads := {}
	for e in w.logistics.edges.values():
		roads[e.a] = true
		roads[e.b] = true
	for owner in capitals:
		var mine: Dictionary = lands[owner]
		var standing: int = w.buildings.filter(func(b): return b.owner == owner and (b.key == "hq" or not b.key in SETTLEMENTS) and w.is_district(b.key)).size()
		_quarters(capitals[owner], CAPITAL.slice(0, maxi(0, int(plans[owner].size.capital) - standing)), mine, roads, 3)
		for hall in plans[owner].cities: _quarters(hall, CITY.slice(0, 3), mine, roads, 2)
		for hall in plans[owner].villages: _quarters(hall, VILLAGE.slice(1) if plans[owner].size.capital < 9 else VILLAGE, mine, roads, 1)
	_count()

## The start with one city: every nation the same small capital, its quarters wall to wall round the hall. What a nation has
## already (the map gives the player a few quarters) is not laid twice.
func found_city() -> void:
	var capitals := {}
	for b in w.buildings:
		if b.key == "hq": capitals[int(b.owner)] = b
	var lands := _lands(capitals)
	for owner in capitals:
		var id: String = Factions.identity(w, owner)
		if Gazetteer.PLACES.has(id) and not capitals[owner].has("place"): _name(capitals[owner], Gazetteer.PLACES[id].cities[0])
		var have: Array = w.buildings.filter(func(b): return b.owner == owner).map(func(b): return b.key)
		_quarters(capitals[owner], FIRST_CITY.filter(func(key): return not key in have), lands[owner], {}, 2, true)
	_count()

func _size(land: float, roof: float) -> Dictionary:
	var out := {}
	while true:
		out = {"capital": clampi(roundi(6.0 + land / 50.0), 7, 13), "cities": clampi(roundi(land / 110.0), 1, 5), "villages": clampi(roundi(land / 55.0), 2, 9)}
		if out.capital + out.cities * 4 + out.villages * 3 <= roof or land < 60.0: return out
		land *= 0.92
	return out

## The dry hexes each nation reaches by land before any other does: {owner: {hex: steps}}
func _lands(capitals: Dictionary) -> Dictionary:
	var cells := {}
	var seen := {}
	var queue := []
	for owner in capitals:
		cells[owner] = {}
		var h: Vector2i = w.logistics.world_hex(capitals[owner].root.position)
		seen[h] = owner
		queue.append([h, owner, 0])
	var solid := {}   # quarters a road cannot cross
	for h in w.district_hex:
		if not w.logistics.has_district_streets(w.district_hex[h].key): solid[h] = true
	var at := 0
	while at < queue.size():
		var here: Vector2i = queue[at][0]
		var owner: int = queue[at][1]
		var steps: int = queue[at][2]
		at += 1
		for d in w.logistics.DIRECTIONS:
			var next: Vector2i = here + d
			if seen.has(next) or solid.has(next) or not w.logistics.terrain_ok(here, next, "road") or _deposit_on(next): continue
			seen[next] = owner
			cells[owner][next] = steps + 1
			queue.append([next, owner, steps + 1])
	return cells

func _deposit_on(h: Vector2i) -> bool:
	return w.deposit_near(w.logistics.hex_center(h), w.logistics.radius) != null

func _ground(h: Vector2i) -> bool:
	return not w.district_hex.has(h) and not _deposit_on(h) and w.hex_ground_problem(w.logistics.hex_center(h)) == ""

## Founds `count` places of `kind` for `owner`, each in its real direction from the capital.
func _found(owner: int, capital: Dictionary, kind: String, count: int, land: Dictionary, halls: Array) -> Array:
	var id: String = Factions.identity(w, owner)
	if not Gazetteer.PLACES.has(id): return []
	var places: Dictionary = Gazetteer.PLACES[id]
	var home: Vector3 = capital.root.position
	if not capital.has("place"): _name(capital, places.cities[0])
	var wanted: Array = (places.cities.slice(1) if kind == "cities" else places.villages).slice(0, count)
	var key: String = "cityCenter" if kind == "cities" else "villageCenter"
	if not preload("res://scripts/national_variants.gd").builds(w, owner, key): return []
	var here := Vector2(float(places.cities[0][1]), float(places.cities[0][2]))
	var ways := wanted.map(func(p): return Vector2((float(p[1]) - here.x) * cos(deg_to_rad(here.y)), here.y - float(p[2])))
	var longest: float = maxf(0.1, ways.map(func(v): return v.length()).max() if not ways.is_empty() else 0.1)
	# The sites this nation has: dry, clear of deposits, away from the map's edge and with room for its quarters.
	var sites := []
	var reach := 0.0
	var half: float = float(w.map.mapSize) * 0.5 - EDGE
	for h in land:
		var p: Vector3 = w.logistics.hex_center(h)
		if absf(p.x) > half or absf(p.z) > half or not _ground(h): continue
		var room: int = w.logistics.DIRECTIONS.filter(func(d): return land.has(h + d) and _ground(h + d)).size()
		if room < (4 if kind == "cities" else 2): continue
		sites.append([p, room * 4.0 - _rough(h) * 7.0])
		reach = maxf(reach, minf(p.distance_to(home), FARTHEST))
	var out := []
	for i in range(wanted.size()):
		var way: Vector2 = ways[i]
		var far: float = lerpf(COUNTRYSIDE if kind == "cities" else APART + 8.0, reach, sqrt(way.length() / longest) * 0.9)
		var ideal := home + Vector3(way.x, 0, way.y).normalized() * far
		var best = null
		var least := INF
		for s in sites:
			if not _apart(s[0], owner, halls): continue
			var cost: float = Vector2(s[0].x - ideal.x, s[0].z - ideal.z).length() - s[1]
			if kind == "cities": cost += maxf(0.0, COUNTRYSIDE - s[0].distance_to(home)) * 4.0   # open land between a city and the capital
			if cost < least:
				least = cost
				best = s[0]
		if best == null: break
		var hall: Dictionary = w.place_building(key, best, owner, true)
		_name(hall, wanted[i])
		halls.append(hall)
		out.append(hall)
	return out

func _apart(at: Vector3, owner: int, halls: Array) -> bool:
	for b in halls:
		var gap := Vector2(b.root.position.x - at.x, b.root.position.z - at.z).length()
		if gap < APART or (int(b.owner) != owner and gap < float(b.def.get("buildRadius", 0)) + BORDER + 20.0): return false
	return true

## How rough the ground of a hex is: metres between its lowest and highest corner.
func _rough(h: Vector2i) -> float:
	if _roughness.has(h): return _roughness[h]
	var c: Vector3 = w.logistics.hex_center(h)
	var low := INF
	var high := -INF
	for k in range(6):
		var y: float = w.height_at(c.x + cos(k * TAU / 6.0) * w.logistics.radius, c.z + sin(k * TAU / 6.0) * w.logistics.radius)
		low = minf(low, y)
		high = maxf(high, y)
	_roughness[h] = high - low
	return high - low

## Joins a nation's towns to its capital, the nearest first: along the valleys, and on to a road that is already there
## rather than beside it.
func _roads(owner: int, capital: Dictionary, towns: Array, land: Dictionary) -> void:
	var lines: Node = w.logistics
	var hp := float(lines.transport.road.hp)
	var home: Vector2i = lines.world_hex(capital.root.position)
	var ids := {}
	var hexes := [home] + land.keys()
	var net := AStar3D.new()
	for i in range(hexes.size()):
		ids[hexes[i]] = i
		net.add_point(i, lines.hex_center(hexes[i]) * Vector3(1, 0, 1), 1.0 + pow(_rough(hexes[i]) / 2.0, 2.0))
	for h in hexes:
		for d in lines.DIRECTIONS:
			if ids.has(h + d) and lines.terrain_ok(h, h + d, "road") and lines.terrain_ok(h + d, h, "road"): net.connect_points(ids[h], ids[h + d])
	towns.sort_custom(func(a, b): return a.root.position.distance_squared_to(capital.root.position) < b.root.position.distance_squared_to(capital.root.position))
	for town in towns:
		var way := net.get_id_path(ids[home], ids[lines.world_hex(town.root.position)])
		for i in range(1, way.size()):
			var a: Vector2i = hexes[way[i - 1]]
			var b: Vector2i = hexes[way[i]]
			net.set_point_weight_scale(way[i], ROAD_THERE)
			var key: String = lines.edge_key(a, b, owner, "road")
			if not lines.edges.has(key):
				lines.edges[key] = {"a": a, "b": b, "owner": owner, "kind": "road", "hp": hp, "max_hp": hp, "half": [hp, hp], "lane": true}
			if town.key == "cityCenter": lines.edges[key].lane = false   # a highway between cities; to a village only a lane
	lines.dirty = true

## Lays `keys` round a hall, ring by ring, off the roads and clear of the first soldiers. `close`: farms and stores too.
func _quarters(hall: Dictionary, keys: Array, land: Dictionary, roads: Dictionary, rings: int, close := false) -> void:
	var centre: Vector2i = w.logistics.world_hex(hall.root.position)
	var free := []
	for h in land:
		var ring: int = w.logistics.hex_distance(centre, h)
		if ring > rings or roads.has(h) or not _ground(h): continue
		var p: Vector3 = w.logistics.hex_center(h)
		if w.map.units.any(func(u): return Vector2(float(u.x) - p.x, float(u.z) - p.z).length() < w.logistics.radius): continue
		free.append([ring + fposmod(p.x * 0.37 + p.z * 0.61, 1.0) * 0.9, p])
	free.sort_custom(func(a, b): return a[0] < b[0])
	for key in keys:
		if free.is_empty(): return
		if not preload("res://scripts/national_variants.gd").builds(w, int(hall.owner), key): continue
		var spot: Array
		if close:   # where most of the city already stands beside it
			free.sort_custom(func(a, b): return a[0] - _beside(a[1], int(hall.owner)) < b[0] - _beside(b[1], int(hall.owner)))
			spot = free.pop_front()
		else: spot = free.pop_back() if key in ["farm", "warehouse"] else free.pop_front()   # farms and stores at the edge
		w.place_building(key, spot[1], int(hall.owner), true)

## How many buildings of `owner` stand on the hexes round `at`; a place beside none is a last resort.
func _beside(at: Vector3, owner: int) -> float:
	var h: Vector2i = w.logistics.world_hex(at)
	var n: int = w.logistics.DIRECTIONS.filter(func(d): return w.district_hex.has(h + d) and int(w.district_hex[h + d].owner) == owner).size()
	return float(n) if n > 0 else -9.0

func _count() -> void:
	for b in w.buildings:
		inherit(b)

## Marks a building as part of the country a nation began with (save.gd restores the mark).
func inherit(b: Dictionary) -> void:
	b.inherited = true
	var row: Dictionary = began.get_or_add(int(b.owner), {"villageCenter": 0, "cityCenter": 0, "buildings": 0})
	row.buildings += 1
	if row.has(b.key): row[b.key] += 1
	if float(b.def.provides.get("civCap", 0.0)) > 0.0:
		b.def = b.def.duplicate(true)
		b.def.provides.civCap = roundf(float(b.def.provides.civCap) * HOMES)
		b.def.provides.erase("happiness")

# ---------------------------------------------------------------- what it counts for

func began_with(owner: int, key: String) -> int:
	return int(began.get(owner, {}).get(key, 0))

## Whether a nation began with towns beside its capital.
func had_towns(owner: int) -> bool:
	return began_with(owner, "villageCenter") + began_with(owner, "cityCenter") > 0

## The buildings of `list` that a nation has added itself.
static func added(list: Array) -> int:
	return list.filter(func(b): return not b.get("inherited", false)).size()

## The citizens of the first day (economy.setup calls it once the homes are counted).
func settle(economy: Node) -> void:
	if began.is_empty(): return
	var colony := float(economy.civilians)
	economy.civilians = maxf(colony, economy.civ_cap * FULL)
	people0 = economy.civilians - colony

## What running the old country costs a second: its schools, pensions and roads take nearly all that its own people pay in
## `taxes`, also when banks and markets make them pay more. It falls with what is lost of the country.
func running_cost(taxes: float, civilians: float) -> float:
	return taxes * RUNNING * minf(1.0, people0 * _left() / maxf(civilians, 1.0)) if people0 > 0.0 else 0.0

func land_due(owner: int, pay: float) -> float:
	if not had_towns(owner): return pay   # (one city has no old country to keep up with its land)
	if not lands_paid.has(owner):
		if pay <= 0.0: return pay
		lands_paid[owner] = pay * LAND_SPENT
	return maxf(pay - float(lands_paid[owner]), pay * (1.0 - LAND_SPENT))

## The food the old country's own farms and merchants bring beside the farms on the map: what it lacks on the first day.
func larder(balance: float) -> float:
	if people0 <= 0.0: return 0.0
	if imports < 0.0: imports = maxf(0.0, 0.6 - balance)
	return imports * _left()

## How much of the country a nation began with still stands, 0..1.
func _left() -> float:
	var had := began_with(0, "buildings")
	if had == 0: return 0.0
	return clampf(float(w.buildings.filter(func(b): return b.owner == 0 and not b.dead and b.get("inherited", false)).size()) / had, 0.0, 1.0)

## The citizens from whose number the nation grows: an old country's people replace themselves, new land and work bring more.
func growing(civilians: float) -> float:
	return maxf(civilians - people0 * SETTLED, civilians * (1.0 - SETTLED))

func capture() -> Dictionary:
	return {"used": used.duplicate(true), "people": people0, "imports": imports, "began": began.duplicate(true), "land": lands_paid.duplicate()}

func restore(data: Dictionary) -> void:
	used = data.get("used", {}).duplicate(true)
	people0 = float(data.get("people", 0.0))
	imports = float(data.get("imports", -1.0))
	began.clear()
	lands_paid.clear()
	for owner in data.get("land", {}): lands_paid[int(owner)] = float(data.land[owner])
	for owner in data.get("began", {}):
		var row: Dictionary = data.began[owner]
		began[int(owner)] = {"villageCenter": int(row.villageCenter), "cityCenter": int(row.cityCenter), "buildings": int(row.buildings)}

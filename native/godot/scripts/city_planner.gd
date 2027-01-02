extends RefCounted
## How a rival nation lays out its towns: by zones and in its own style, not a
## building dropped on whichever free hex came up first (ai.find_spot).
##
## Zones, in rings of hexes round the nearest town centre: the civic heart
## (town hall, market, bank, schools, hospital) on rings 1-2, homes on 1-3,
## industry and depots on 2-4 and the heavy plant (power, refinery, reactor)
## further out, farms on the outskirts (3-6), and the army on 2-6 on the side
## that faces its nearest rival. Every town grows outward, touching what it has.
##
## Styles, after how each nation builds its cities:
##   grid      long rows with a street of open hexes between them (the American
##             and Australian grid; the planned Gulf capitals)
##   compact   dense, filled-in rings round an old centre (European, British,
##             Japanese, Korean, Israeli, Turkish towns)
##   axial     a monumental avenue through the centre, the town drawn out along
##             it (Soviet, Chinese and North Korean planning; Cairo, Tehran)
##   linear    a ribbon along one line (Saudi Arabia's linear cities)
##   organic   grown, not drawn: zones loosely kept (South Asian, Southeast
##             Asian, Brazilian, Iraqi, Syrian, Afghan towns)

const STYLE := {"usa": "grid", "australia": "grid", "germany": "compact", "france": "compact", "italy": "compact", "netherlands": "compact", "uk": "compact", "japan": "compact", "south_korea": "compact",
	"israel": "compact", "turkiye": "compact", "china": "axial", "russia": "axial", "north_korea": "axial", "ukraine": "axial",
	"iran": "axial", "egypt": "axial", "saudi": "linear", "india": "organic", "pakistan": "organic", "indonesia": "organic",
	"brazil": "organic", "iraq": "organic", "syria": "organic", "afghanistan": "organic",
	"yemen": "organic", "houthis": "organic", "ethiopia": "organic", "nigeria": "organic", "south_sudan": "organic",
	"sudan": "grid"}   # (Khartoum was laid out on a planned grid)
## zone -> [nearest ring, farthest ring]
const RINGS := {"civic": [1, 2], "home": [1, 3], "industry": [2, 4], "heavy": [3, 5], "farm": [3, 6], "army": [2, 6], "airbase": [4, 7]}
const ZONE := {"ministry": "civic", "market": "civic", "railwayStation": "civic", "lighthouse": "civic", "worship": "civic", "prison": "civic", "embassy": "civic", "stockExchange": "civic", "bank": "civic", "cityHall": "civic", "school": "civic", "library": "civic", "university": "civic",
	"hospital": "civic", "policeStation": "civic", "fireStation": "civic", "museum": "civic", "courthouse": "civic", "tvStation": "civic", "intelAgency": "civic",
	"park": "home", "stadium": "home", "cottage": "home", "residential": "home", "apartments": "home", "luxuryVillas": "home", "workerHouse": "home",
	"warehouse": "industry", "foodDepot": "industry", "techPark": "industry", "chipFab": "industry", "waterTreatment": "industry", "mountainMine": "industry",
	"powerPlant": "heavy", "nuclearReactor": "heavy", "oilRefinery": "heavy", "solarFarm": "farm", "farm": "farm", "fishingWharf": "farm",
	"barracks": "army", "housing": "army", "tankFactory": "army", "ammoDepot": "army", "commandCenter": "civic", "samSite": "army", "bunker": "army",
	"helipad": "army", "forwardBase": "army", "airfield": "airbase", "missileSilo": "airbase", "strategicComplex": "airbase", "specialLab": "heavy", "aiDataCenter": "industry", "fusionCell": "army", "shipyard": "army", "port": "industry",
	"workRail": "home", "workWater": "industry", "workCapital": "home", "workFusion": "heavy", "workSpaceport": "airbase", "workShield": "army",
	"workRoad": "industry", "workPort": "industry", "workAirport": "airbase", "workFarm": "farm", "workHomes": "home", "workDam": "heavy", "workNuclear": "heavy", "workEnergy": "heavy", "workSolar": "farm", "workMine": "heavy", "workIndustry": "industry"}
const TOWNS := ["hq", "cityCenter", "villageCenter"]

static func style_of(w: Node, owner: int) -> String:
	return STYLE.get(preload("res://scripts/factions.gd").identity(w, owner), "organic")

static func ring(a: Vector2i, b: Vector2i) -> int:
	var dq := a.x - b.x
	var dr := a.y - b.y
	return (absi(dq) + absi(dr) + absi(dq + dr)) / 2

## The best hex for district `key` among `options` (hexes next to the nation's
## own districts), or null.
static func best(w: Node, owner: int, key: String, options: Array) -> Variant:
	var towns: Array = w.buildings.filter(func(b): return b.owner == owner and not b.dead and b.key in TOWNS)
	if towns.is_empty() or options.is_empty():
		return null
	var centres: Array = towns.map(func(b): return w.logistics.world_hex(b.root.position))
	var neighbours_per_town := {}
	for centre in centres:
		var count := 0
		for step in w.logistics.DIRECTIONS:
			var existing = w.district_hex.get(centre + step)
			if existing != null and not existing.dead and existing.owner == owner:
				count += 1
		neighbours_per_town[centre] = count
	var style := style_of(w, owner)
	var zone: String = ZONE.get(key, "home")
	var span: Array = RINGS[zone]
	var toward := _enemy_direction(w, owner, towns[0].root.position)
	var fwd := toward if toward != Vector3.ZERO else Vector3(cos(float(owner) * 1.9 + 0.4), 0.0, sin(float(owner) * 1.9 + 0.4))
	var side := Vector3(-fwd.z, 0.0, fwd.x)
	var sector_dir := Vector3.ZERO
	match zone:
		"army", "airbase": sector_dir = fwd
		"farm": sector_dir = (-fwd * 0.82 + side * 0.57).normalized()
		"heavy", "industry": sector_dir = (-fwd * 0.55 - side * 0.83).normalized()
		"home": sector_dir = (fwd * 0.18 + side * 0.98).normalized()
		"civic": sector_dir = (fwd * 0.25 + side * 0.35).normalized()
	var seen := {}
	var own_land: bool = w.territory != null and key != "forwardBase" and not w.building_defs[key].get("water", false) and w.building_defs[key].get("settlement") == null
	var scored := []
	for hex in options:
		if seen.has(hex):
			continue
		seen[hex] = true
		var occupant = w.district_hex.get(hex)
		if occupant != null and not occupant.dead: continue
		if own_land and w.territory.owner_at(w.logistics.hex_center(hex)) != owner: continue   # (site_problem would say no: a nation with full land asked it about every hex round it, 150 ms)
		# The nearest town centre, and where the hex lies from it.
		var c: Vector2i = centres[0]
		var d := ring(hex, c)
		for other in centres:
			var e := ring(hex, other)
			if e < d:
				d = e
				c = other
		var score := 0.0
		if zone in ["home", "civic", "farm"]:
			score += 0.6 * (6 - int(neighbours_per_town[c]))
		if d < span[0]: score -= (span[0] - d) * 3.8
		elif d > span[1]: score -= (d - span[1]) * 2.5
		else: score += 2.2
		var dq: int = hex.x - c.x
		var dr: int = hex.y - c.y
		match style:
			"grid":
				score += 1.4 if posmod(dr, 2) == 0 else (-1.2 if d > 1 else 0.0)   # rows, a street between
			"compact":
				score -= d * 0.6
			"axial":
				score -= absi(dr) * 1.65   # drawn out along the avenue (the q axis), without becoming a line
				if dr == 0: score += 1.65
			"linear":
				score -= absi(dr) * 0.6
			_:
				score += randf_range(-1.2, 1.2)
		# Towns grow touching what they have: districts cluster cleanly into readable neighbourhoods.
		var neighbours := 0
		for step in w.logistics.DIRECTIONS:
			var near = w.district_hex.get(hex + step)
			if near != null and not near.dead and near.owner == owner:
				neighbours += 1
				var nz: String = ZONE.get(near.key, "")
				if near.key == key: score += 0.65
				if nz == zone: score += 0.80
				elif (zone == "heavy" and nz in ["home", "civic", "farm"]) or (nz == "heavy" and zone in ["home", "civic", "farm"]):
					score -= 0.70
		# A town is a body, not a string: dense, filling its own gaps first, never a tentacle.
		score += neighbours * 0.85
		if neighbours >= 5: score += 8.0     # fill enclosed plots before spreading along the avenue
		elif neighbours == 4: score += 2.2     # a gap in the middle of the town
		elif neighbours <= 1 and d > 1: score -= 2.3   # a lone arm reaching out
		score -= d * 0.48
		# Sector orientation: group farms, industry, homes, civic and military into distinct town quarters.
		if sector_dir != Vector3.ZERO:
			var at: Vector3 = w.logistics.hex_center(hex)
			var from: Vector3 = w.logistics.hex_center(c)
			var out := Vector3(at.x - from.x, 0, at.z - from.z)
			if out.length() > 0.1:
				var weight := 1.25 if zone in ["army", "airbase", "farm", "heavy"] else (0.95 if zone in ["industry", "home"] else 0.45)
				score += out.normalized().dot(sector_dir) * weight
		score += randf() * 0.25   # (no two towns alike)
		scored.append([score, hex])
	scored.sort_custom(func(x, y): return x[0] > y[0])
	for pair in scored:
		if not _keeps_town_exit(w, owner, pair[1]):
			continue
		var spot: Vector3 = w.logistics.hex_center(pair[1])
		if w.site_problem(key, spot, owner) == "":
			return spot
	return null

## Leaves at least one passable road corridor next to each friendly town hall so
## compact towns never wall themselves off from the supply network.
static func _keeps_town_exit(w: Node, owner: int, candidate: Vector2i) -> bool:
	for step in w.logistics.DIRECTIONS:
		var t_hex: Vector2i = candidate + step
		var tb = w.district_hex.get(t_hex)
		if tb == null or tb.dead or tb.owner != owner or tb.def.get("settlement") == null:
			continue
		if w.logistics.road_through(t_hex):
			continue
		var exits := 0
		for d in w.logistics.DIRECTIONS:
			var n: Vector2i = t_hex + d
			if n == candidate or not w.logistics.terrain_ok(t_hex, n, "road"):
				continue
			var nb = w.district_hex.get(n)
			if nb == null or nb.dead or nb.def.get("settlement") != null or (nb.owner == owner and w.logistics.has_district_streets(nb.key)):
				exits += 1
		if exits < 1:
			return false
	return true

## The flat direction from `from` toward the nearest rival capital.
static func _enemy_direction(w: Node, owner: int, from: Vector3) -> Vector3:
	var best := Vector3.ZERO
	var nearest := INF
	for b in w.buildings:
		if b.dead or b.owner == owner or b.key != "hq":
			continue
		var d: float = b.root.position.distance_to(from)
		if d < nearest:
			nearest = d
			best = Vector3(b.root.position.x - from.x, 0, b.root.position.z - from.z).normalized()
	return best

## How orderly a nation's towns are (tests and the inspector): the share of its
## districts inside their zone's rings, and its style's signature.
static func order_of(w: Node, owner: int) -> Dictionary:
	var towns: Array = w.buildings.filter(func(b): return b.owner == owner and not b.dead and b.key in TOWNS)
	var centres: Array = towns.map(func(b): return w.logistics.world_hex(b.root.position))
	var inside := 0
	var total := 0
	var off_axis := 0.0
	var even_rows := 0
	for hex in w.district_hex:
		var b = w.district_hex[hex]
		if b.dead or b.owner != owner or b.key in TOWNS or centres.is_empty():
			continue
		var c: Vector2i = centres[0]
		var d := ring(hex, c)
		for other in centres:
			if ring(hex, other) < d:
				d = ring(hex, other)
				c = other
		var span: Array = RINGS[ZONE.get(b.key, "home")]
		total += 1
		if d >= span[0] and d <= span[1]: inside += 1
		off_axis += absi(hex.y - c.y)
		if posmod(hex.y - c.y, 2) == 0: even_rows += 1
	return {"districts": total, "zoned": float(inside) / maxf(total, 1), "off_axis": off_axis / maxf(total, 1), "rows": float(even_rows) / maxf(total, 1)}

## How compact a nation's towns are (the test and the inspector): the average ring distance of its
## districts from the nearest town centre, the gaps (free plots with five or six of its districts around
## them) and the share that are lone arms (touching one district or none, away from a town centre).
static func compactness(w: Node, owner: int) -> Dictionary:
	var towns: Array = w.buildings.filter(func(b): return b.owner == owner and not b.dead and b.key in TOWNS)
	var centres: Array = towns.map(func(b): return w.logistics.world_hex(b.root.position))
	var total := 0
	var ring_sum := 0
	var arms := 0
	var free := {}
	for hex in w.district_hex:
		var b = w.district_hex[hex]
		if b.dead or b.owner != owner:
			continue
		var n := 0
		for step in w.logistics.DIRECTIONS:
			var near = w.district_hex.get(hex + step)
			if near != null and not near.dead and near.owner == owner:
				n += 1
			elif near == null or near.dead:
				free[hex + step] = true
		if b.key in TOWNS:
			continue
		total += 1
		var d := 99
		for c in centres: d = mini(d, ring(hex, c))
		ring_sum += d
		if n <= 1 and d > 1: arms += 1   # (the first plots beside a new town centre are its start, not an arm)
	var holes := 0
	for hex in free:
		var around := 0
		for step in w.logistics.DIRECTIONS:
			var near = w.district_hex.get(hex + step)
			if near != null and not near.dead and near.owner == owner: around += 1
		# (a street or a slope too steep to build on is no gap: nothing could stand there)
		if around >= 5 and w.site_problem("cottage", w.logistics.hex_center(hex), owner) == "": holes += 1
	return {"districts": total, "mean_ring": float(ring_sum) / maxf(total, 1), "holes": holes, "arms": float(arms) / maxf(total, 1)}

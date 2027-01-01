extends Node3D
## Supply network, ported from js/logistics.js.
## Roads and railways join neighbouring hexes. A settlement (capital, village,
## city) is supplied when an intact route of its owner's links it to the
## capital; every building in a settlement's district shares that status.
## Cut-off settlements stop training and stop counting for the economy, and
## tax coverage drops; railways add 25% production speed. Explosions damage
## each half of a link separately (a half belongs to the hex it lies in), and
## rebuilding a damaged link is a cheaper repair. AI nations connect isolated
## settlements to their capital by road.

const Convoys := preload("res://scripts/convoys.gd")
const DIRECTIONS := [Vector2i(1, 0), Vector2i(1, -1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(-1, 1), Vector2i(0, 1)]

var world: Node
var radius := 12.0
var transport := {}
var rail_bonus := 0.25
var edges := {}            # key -> {a, b, owner, kind, hp, max_hp, half: [hp, hp]}
var reachable := {}        # owner -> {hex: true}
var rail_reachable := {}
var dirty := true
var _mesh: MeshInstance3D
var _grid: MeshInstance3D
var _preview: MeshInstance3D
var _timer := 0.0
var _ai_timer := {}

func setup(world_node: Node, cfg: Dictionary) -> void:
	world = world_node
	radius = float(cfg.hexRadius)
	transport = cfg.transport
	rail_bonus = float(cfg.get("railProductionBonus", 0.25))
	_mesh = MeshInstance3D.new()
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/routes.gdshader")
	material.set_shader_parameter("grains",world.noise_texture)
	_mesh.material_override = material
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh)
	update_supply()

# ---------------------------------------------------------------- hex maths

func hex_center(h: Vector2i) -> Vector3:
	var x := radius * sqrt(3.0) * (h.x + h.y / 2.0)
	var z := radius * 1.5 * h.y
	return Vector3(x, world.height_at(x, z), z)

func world_hex(p: Vector3) -> Vector2i:
	var q := (sqrt(3.0) * p.x / 3.0 - p.z / 3.0) / radius
	var r := p.z * 2.0 / (3.0 * radius)
	var a := roundf(q)
	var b := roundf(r)
	var c := roundf(-q - r)
	var da := absf(a - q)
	var db := absf(b - r)
	var dc := absf(c + q + r)
	if da > db and da > dc:
		a = -b - c
	elif db > dc:
		b = -a - c
	return Vector2i(int(a), int(b))

func hex_distance(a: Vector2i, b: Vector2i) -> int:
	return (absi(a.x - b.x) + absi(a.y - b.y) + absi(a.x + a.y - b.x - b.y)) / 2

## A road and a railway between the same two hexes are separate links, side by side.
func edge_key(a: Vector2i, b: Vector2i, owner: int, kind := "road") -> String:
	var ka := "%d,%d" % [a.x, a.y]
	var kb := "%d,%d" % [b.x, b.y]
	var key := "%d:%s|%s" % [owner, ka, kb] if ka < kb else "%d:%s|%s" % [owner, kb, ka]
	return key if kind == "road" else key + "|" + kind

## Where a railway runs beside a road on the same link, it is laid this far
## to one side (always the same side of the link, whichever way it is walked).
const RAIL_BESIDE := 3.6
func rail_offset(a: Vector2i, b: Vector2i) -> Vector3:
	var beside := false
	for e in edges.values():
		if e.kind == "road" and e.hp > 0.0 and ((e.a == a and e.b == b) or (e.a == b and e.b == a)):
			beside = true
			break
	if not beside:
		return Vector3.ZERO
	var a_first: bool = a.x < b.x or (a.x == b.x and a.y < b.y)
	var lo: Vector2i = a if a_first else b
	var hi: Vector2i = b if a_first else a
	var d := hex_center(hi) - hex_center(lo)
	d.y = 0.0
	return Vector3(-d.z, 0, d.x).normalized() * RAIL_BESIDE

## A town hall's hex (capital, city or village centre), or null.
func town_hall_at(h: Vector2i):
	for b in world.buildings:
		if not b.dead and b.def.get("settlement") != null and world_hex(b.root.position) == h:
			return b
	return null

# ---------------------------------------------------------------- planning

## Land only, no steep climbs (railways need gentler grades), and no link
## through a rival nation's settlement district.
## Whether an intact road or railway (of any nation) runs through hex `h`.
func road_through(h: Vector2i) -> bool:
	# The hexes with a road, listed once a frame (a planner asks about fifty places one after the other).
	var stamp := [Engine.get_process_frames(), Engine.get_physics_frames(), edges.size(), dirty]
	if stamp != _roads_stamp:
		_roads_stamp = stamp
		_roads_at.clear()
		for e in edges.values():
			if e.hp > 0.0:
				_roads_at[e.a] = true
				_roads_at[e.b] = true
	return _roads_at.has(h)

var _roads_at := {}
var _roads_stamp := []

const LANE_VERGE := Color("75683f")
const LANE_EARTH := Color("8a7050")
const LANE_RUT := Color("6b5439")
const TRAFFIC_LANE := 1.05
const BUILDING_CLEARANCE := 2.5

static func link_hits(a: Vector3, b: Vector3, centre: Vector3, clearance: float) -> bool:
	var point := Vector2(centre.x, centre.z)
	var nearest := Geometry2D.get_closest_point_to_segment(point, Vector2(a.x, a.z), Vector2(b.x, b.z))
	return nearest.distance_squared_to(point) < clearance * clearance

func overlaps_intact_link(at: Vector3, footprint: float) -> bool:
	for e in edges.values():
		if e.hp > 0 and link_hits(hex_center(e.a), hex_center(e.b), at, footprint * 0.5 + BUILDING_CLEARANCE + TRAFFIC_LANE):
			return true
	return false

func _hits_circles(a: Vector3, b: Vector3, circles: Array) -> bool:
	for r in circles:
		if link_hits(a, b, r, r.y):
			return true
	return false

static func has_district_streets(key: String) -> bool:
	return key not in ["airfield", "helipad", "forwardBase", "stadium", "bunker", "missileSilo", "samSite", "port", "shipyard", "fishingWharf", "mountainMine", "extractor", "solarFarm", "farm", "park", "workSpaceport", "workShield", "workFusion", "workWater", "workRail", "workRoad", "workPort", "workAirport", "workFarm", "workDam", "workNuclear", "workEnergy", "workSolar", "workMine", "workIndustry"]

func passable(a: Vector2i, b: Vector2i, kind: String, rivals: Array, blocked := {}, solids := []) -> bool:
	if blocked.has(b):
		return false
	if not terrain_ok(a, b, kind):
		return false
	var p := hex_center(a)
	var t := hex_center(b)
	return not _hits_circles(p, t, rivals) and not _hits_circles(p, t, solids)

# Terrain never changes, so each link's slope and water check is cached.
var _terrain_cache := {}
func terrain_ok(a: Vector2i, b: Vector2i, kind: String) -> bool:
	var key := Vector4i(a.x, a.y, b.x * 2 + int(kind == "rail"), b.y)
	if _terrain_cache.has(key):
		return _terrain_cache[key]
	var p := hex_center(a)
	var t := hex_center(b)
	var half := float(world.map.mapSize) * 0.5 - radius
	var previous := p.y
	var ok := true
	for i in range(7):
		var x := lerpf(p.x, t.x, i / 6.0)
		var z := lerpf(p.z, t.z, i / 6.0)
		var y: float = world.height_at(x, z)
		if absf(x) > half or absf(z) > half or y < float(world.map.get("seaLevel", 0.0)) + 0.3 or absf(y - previous) > (1.4 if kind == "rail" else 2.5):
			ok = false
			break
		previous = y
	_terrain_cache[key] = ok
	return ok

# Rival settlement districts (x, radius, z) a route may not cross.
func rival_districts(owner: int) -> Array:
	var out := []
	for s in world.buildings:
		if not s.dead and s.owner != owner and float(s.def.get("buildRadius", 0)) > 0.0:
			out.append(Vector3(s.root.position.x, float(s.def.buildRadius), s.root.position.z))
	return out

const BIN := 40.0
## Circles (x, reach, z) by the squares in which a link that they could touch has its middle.
func _binned(circles: Array) -> Dictionary:
	var out := {}
	for c: Vector3 in circles:
		var reach := c.y + radius * 0.9
		for x in range(floori((c.x - reach) / BIN), floori((c.x + reach) / BIN) + 1):
			for z in range(floori((c.z - reach) / BIN), floori((c.z + reach) / BIN) + 1):
				var at := Vector2i(x, z)
				if out.has(at): out[at].append(c)
				else: out[at] = [c]
	return out

## Bounded A* over hexes (planning runs on clicks and hex changes only).
func plan(start: Vector2i, goal: Vector2i, owner: int, kind: String) -> Array:
	var span := hex_distance(start, goal)
	if span > 70:
		return []
	# A link may run into another nation's town hall (overland trade) but not
	# through its other towns.
	var goal_at := hex_center(goal)
	var circles := rival_districts(owner).filter(func(r): return Vector2(r.x - goal_at.x, r.z - goal_at.z).length() > radius)
	var blocked := {}
	for h in world.district_hex:
		var db = world.district_hex[h]
		if db == null or db.dead or db.def.get("settlement") != null or h == start:
			continue
		if db.owner == owner and has_district_streets(db.key):
			continue
		if h == goal:
			return []
		blocked[h] = true
	for b in world.buildings:
		if b.dead or world.is_district(b.key):
			continue
		circles.append(Vector3(b.root.position.x, float(b.footprint) * 0.5 + BUILDING_CLEARANCE + TRAFFIC_LANE, b.root.position.z))
	var solid := _binned(circles)
	# What is still to look at, by its estimated length: whole numbers, so the shortest is found without sorting. (Sorting the
	# list at every step cost half a second for a town that no road can reach, every 20 seconds.)
	var open := {span: [start]}
	var f := span
	var longest := span
	var best := {start: 0}
	var parent := {}
	var seen := {}
	var count := 0
	while f <= longest and count < 4500:
		if not open.has(f) or open[f].is_empty():
			f += 1
			continue
		var cur: Vector2i = open[f].pop_back()
		if seen.has(cur): continue
		seen[cur] = true
		count += 1
		if cur == goal:
			var route := [goal]
			while parent.has(route[0]):
				route.push_front(parent[route[0]])
			return route
		var g: int = best[cur] + 1
		var from := hex_center(cur)
		for d: Vector2i in DIRECTIONS:
			var next: Vector2i = cur + d
			if blocked.has(next) or g >= best.get(next, 1 << 30) or not terrain_ok(cur, next, kind):
				continue
			var to := hex_center(next)
			var near = solid.get(Vector2i(floori((from.x + to.x) * 0.5 / BIN), floori((from.z + to.z) * 0.5 / BIN)))
			if near != null and _hits_circles(from, to, near):
				continue
			best[next] = g
			parent[next] = cur
			var length := g + hex_distance(next, goal)
			longest = maxi(longest, length)
			if open.has(length): open[length].append(next)
			else: open[length] = [next]
	return []

## New links at full price; damaged ones of the same kind at a repair rate.
func quote(route: Array, kind: String, owner: int) -> Dictionary:
	var cost := {"money": 0.0, "iron": 0.0}
	for i in range(1, route.size()):
		var e = edges.get(edge_key(route[i - 1], route[i], owner, kind))
		if e != null and e.hp >= e.max_hp:
			continue
		var repair: bool = e != null
		var rate := 1.0
		var price: Dictionary = transport[kind]
		if repair:
			rate = 0.5 * (1.0 - (e.half[0] + e.half[1]) * 0.5 / e.max_hp)
			price = transport[e.kind]
		rate *= preload("res://scripts/additional_factions.gd").road_mult(world, owner, repair)
		cost.money += ceilf(float(price.money) * rate)
		cost.iron += ceilf(float(price.iron) * rate)
	return cost

func build(route: Array, kind: String, owner: int) -> bool:
	if route.size() < 2:
		return false
	var cost := quote(route, kind, owner)
	if owner == 0:
		if not world.economy.pay(cost):
			return false
	else:
		var nation = null
		for n in world.ai.nations:
			if n.id == owner:
				nation = n
		if nation == null or nation.money < cost.money + cost.iron * 2.0:
			return false
		nation.money -= cost.money + cost.iron * 2.0
	for i in range(1, route.size()):
		var key := edge_key(route[i - 1], route[i], owner, kind)
		var hp := float(transport[kind].hp)
		edges[key] = {"a": route[i - 1], "b": route[i], "owner": owner, "kind": kind, "hp": hp, "max_hp": hp, "half": [hp, hp]}
	dirty = true
	world._notify_traffic()
	world.streets_changed()
	update_supply()
	return true

# ---------------------------------------------------------------- supply

var _home_of := {}        # building's root id -> its settlement, as long as nothing it hangs on has changed
var _homes_stamp := []
var _homes_frame := Vector2i(-1, -1)    # when that was last looked at

## The settlements that stand, by owner. Also forgets which building belongs to which town when a town came, went, changed
## hands or land, or a road was joined or cut: seven systems ask it for every building, several times a second.
func towns_by_owner() -> Dictionary:
	var towns := {}
	var stamp := [world.territory.purchased.size() if world.territory != null else 0]
	for s in world.buildings:
		if not s.dead and s.built and s.def.get("settlement") != null:
			towns.get_or_add(s.owner, []).append(s)
			stamp.append_array([s.root.get_instance_id(), s.owner, int(s.get("rings_now", 2)), reachable.get(s.owner, {}).has(world_hex(s.root.position))])
	_homes_frame = Vector2i(Engine.get_process_frames(), Engine.get_physics_frames())
	if stamp != _homes_stamp:
		_homes_stamp = stamp
		_home_of.clear()
	return towns

## `towns`: what towns_by_owner() has just given. Without it the answer is at most a frame old.
func settlement_of(b: Dictionary, towns: Variant = null):
	if b.def.get("settlement") != null:
		return b
	if towns == null and _homes_frame != Vector2i(Engine.get_process_frames(), Engine.get_physics_frames()): towns = towns_by_owner()
	var id: int = b.root.get_instance_id()
	var known = _home_of.get(id)
	if known != null and known[0] == b.owner and known[1] != null and known[1].owner == b.owner and not known[1].dead: return known[1]
	var s = _settlement(b, towns)
	_home_of[id] = [b.owner, s]
	return s

func _settlement(b: Dictionary, towns: Variant):
	var best = null
	var best_d := INF
	var bh := world_hex(b.root.position)
	for s in (world.buildings if towns == null else towns.get(b.owner, [])):
		if towns == null and (s.dead or not s.built or s.owner != b.owner or s.def.get("settlement") == null):
			continue
		# The nearest of the owner's settlements. Buildings may stand anywhere in
		# the nation's land (not only inside a settlement's radius); one beyond
		# every radius used to belong to none, count as cut off, and stall its
		# production at 0%.
		# A town whose land (its rings) covers the building comes first: a
		# harbour inside a linked town's land is supplied even if another,
		# unlinked town happens to stand nearer.
		var d: float = s.root.position.distance_to(b.root.position)
		if hex_distance(world_hex(s.root.position), bh) <= int(s.get("rings_now", 2)):  # set by territory.tick
			d -= 10000.0
		elif world.territory != null:
			# Land bought at this town hall is this town's too.
			var bought = world.territory.purchased.get(str(world.territory.index_of(world.territory.hex_at(b.root.position))))
			if bought != null and str(bought.settlement) == world.territory.settlement_key(s):
				d -= 10000.0
		# Among the towns that cover it, a linked one comes first: a building in
		# land held by both the capital and a new, still unlinked town stays
		# supplied (it used to fall to whichever town hall stood nearer).
		if d < -5000.0 and reachable.get(s.owner, {}).has(world_hex(s.root.position)):
			d -= 10000.0
		if d < best_d:
			best_d = d
			best = s
	return best

func reach_from(owner: int, rail_only: bool) -> Dictionary:
	return _reach(owner, _graphs().get(owner, [{}, {}])[1 if rail_only else 0])

## The links that carry, by owner: {owner: [every link, railways only]}, each {hex: [its neighbours]}.
func _graphs() -> Dictionary:
	var out := {}
	for e in edges.values():
		if e.hp <= 0.0: continue
		var two: Array = out.get_or_add(e.owner, [{}, {}])
		two[0].get_or_add(e.a, []).append(e.b)
		two[0].get_or_add(e.b, []).append(e.a)
		if e.kind == "rail":
			two[1].get_or_add(e.a, []).append(e.b)
			two[1].get_or_add(e.b, []).append(e.a)
	return out

func _reach(owner: int, graph: Dictionary) -> Dictionary:
	var reached := {}
	var queue := []
	for b in world.buildings:
		if b.owner == owner and b.key == "hq" and not b.dead:
			var h := world_hex(b.root.position)
			reached[h] = true
			queue.append(h)
	while not queue.is_empty():
		var h: Vector2i = queue.pop_back()
		for n in graph.get(h, []):
			if not reached.has(n):
				reached[n] = true
				queue.append(n)
	return reached

func update_supply() -> void:
	var owners := {}
	for b in world.buildings:
		owners[b.owner] = true
	var t0: int = world.clock()
	var graphs := _graphs()
	for owner in owners:
		var two: Array = graphs.get(owner, [{}, {}])
		reachable[owner] = _reach(owner, two[0])
		rail_reachable[owner] = _reach(owner, two[1])
	world.spent("    supply reach", t0)
	dirty = false
	var towns := towns_by_owner()
	for b in world.buildings:
		if b.dead:
			continue
		var s = settlement_of(b, towns)
		if s != null and world.towns != null: b.town_key = world.towns.key_of(s)   # whose wires it hangs on (power_grid.gd)
		else: b.erase("town_key")
		var hex := world_hex(s.root.position) if s != null else Vector2i(99999, 99999)
		var linked: bool = s != null and reachable.get(b.owner, {}).has(hex)
		var by_rail: bool = s != null and world.works != null and world.works.bonus(b.owner, "rail") > 0.0   # the national railway runs, whatever became of the roads (great_works.gd)
		var supplied: bool = by_rail or linked and (s.key == "hq" or Convoys.fed(s))   # at war its store must not run out (convoys.gd)
		# A platform at sea ships what it draws by tanker, not by a town's road:
		# it is supplied while the nation has its capital.
		if b.def.get("water", false):
			supplied = not reachable.get(b.owner, {}).is_empty()
		# A forward air base lives on what helicopters and lorries bring: it works without a road, only slower (air_operations.gd).
		if b.key == "forwardBase":
			b.by_road = supplied
			supplied = true
		if b.owner == 0 and b.built and b.def.get("settlement") != null and b.has("supplied") and b.supplied != supplied:
			world.hud.notice("%s: %s" % [b.def.name, "supply restored" if supplied else ("supply cut — its lorries do not get through" if linked else "supply cut — reconnect roads or rails")])
		b.supplied = supplied
		b.rail_supplied = by_rail or s != null and s.key != "hq" and rail_reachable.get(b.owner, {}).has(hex)

func _physics_process(delta: float) -> void:
	if world == null:
		return
	_timer -= delta
	if _timer <= 0.0 or dirty:
		_timer = 1.0
		update_supply()
	if world.ai != null:
		for n in world.ai.nations:
			if n.defeated:
				continue
			_ai_timer[n.id] = _ai_timer.get(n.id, 20.0 + 1.3 * (n.id % 12)) - delta * n.speed
			if _ai_timer[n.id] <= 0.0:
				_ai_timer[n.id] = 20.0
				connect_isolated(n.id)
				if world.power_grid != null and world.power_grid.connect_isolated(n.id): _ai_timer[n.id] = 5.0

# AI: route the first cut-off settlement back to the capital by road.
func connect_isolated(owner: int) -> void:
	var capital = null
	for b in world.buildings:
		if b.owner == owner and b.key == "hq" and not b.dead:
			capital = b
	if capital == null:
		return
	for b in world.buildings:
		if b.owner == owner and not b.dead and b.built and b.def.get("settlement") != null and b != capital and not b.get("supplied", true) and world.game_time >= float(b.get("road_search", -1.0)):
			b.road_search = world.game_time + 60.0   # (one search at a time, and not the same town again at once: most often the sea lies between)
			_ai_timer[owner] = 5.0
			var t0: int = world.clock()
			var route := plan(world_hex(capital.root.position), world_hex(b.root.position), owner, "road")
			world.spent("    road search", t0)
			if not route.is_empty() and not build(route, "road", owner): b.road_search = world.game_time + 20.0   # (it could not pay)
			return

## Explosions wear down every half-link within `reach` of the blast.
func damage_at(at: Vector3, reach: float, amount: float, area := false) -> int:
	if world.power_grid != null: world.power_grid.damage_at(at, reach, amount, area)
	var hit := 0
	var impacted := world_hex(at)
	for e in edges.values():
		if not area and e.a != impacted and e.b != impacted: continue
		var a := hex_center(e.a)
		if area and (absf(a.x - at.x) > reach + radius * 2.0 or absf(a.z - at.z) > reach + radius * 2.0): continue   # (a link is 21 m long: no point of it is within reach)
		var b := hex_center(e.b)
		var d := b - a
		d.y = 0
		for side in range(2):
			if not area and (e.a if side == 0 else e.b) != impacted:
				continue
			var t := clampf(((at.x - a.x) * d.x + (at.z - a.z) * d.z) / maxf(d.length_squared(), 0.01), side * 0.5, side * 0.5 + 0.5)
			var gap := Vector2(at.x - a.x - t * d.x, at.z - a.z - t * d.z).length()
			if (area and gap > reach) or e.half[side] <= 0.0:
				continue
			e.half[side] = maxf(0.0, e.half[side] - amount * (1.0 - 0.5 * gap / maxf(reach,0.01) if area else 1.0))
			hit += 1
		e.hp = minf(e.half[0], e.half[1])
	if hit > 0:
		dirty = true
		world._notify_traffic()
		world.streets_changed()
	return hit

# ---------------------------------------------------------------- drawing

# Roads: asphalt with a painted centre line. Railways: a gravel bed with
# sleepers and two steel rails. Broken halves show as scorched fragments.
const PIECE := 160.0     # the roads are drawn in squares of this size: a new one draws only its own square again
var _pieces := {}        # square -> {"node", "stamp": what it was last made from}

## `spread`: the squares that changed are drawn one a frame (draw_waiting), not all now.
func rebuild_mesh(spread := false) -> void:
	_waiting.clear()
	# (world.refresh_streets asks after every new building; only one on a road, or a road, changes the picture)
	var lanes := {}       # hex -> whether only lanes meet there
	var junctions := {}   # hex -> kind of the links meeting there (outside districts)
	var squares := {}     # square -> {"links", "patches", "made_of"}
	var roads := {}       # the links that have a road: a railway beside one is laid to its side
	for e in edges.values():
		if e.kind == "road" and e.hp > 0.0: roads[[e.a, e.b]] = true
	for k in edges:
		var e: Dictionary = edges[k]
		var now := [k, e.get("lane", false), e.kind == "rail" and (roads.has([e.a, e.b]) or roads.has([e.b, e.a]))]
		for side in range(2):
			var hex: Vector2i = e.a if side == 0 else e.b
			var there = world.district_hex.get(hex)
			var whole: bool = e.half[side] > 0.0
			var in_district: bool = there != null and not there.dead
			now.append([whole, in_district])
			if not whole or in_district: continue
			if junctions.get(hex, "") != "road": junctions[hex] = e.kind
			if e.kind != "rail":
				if not e.get("lane", false): lanes[hex] = false
				elif not lanes.has(hex): lanes[hex] = true
		var square := _square(squares, hex_center(e.a))
		square.links.append(e)
		square.made_of.append(now)
	# Where links meet outside a town, a round patch of the same surface joins them.
	for hex in junctions:
		var patch := [hex, junctions[hex], lanes.get(hex, false)]
		var square := _square(squares, hex_center(hex))
		square.patches.append(patch)
		square.made_of.append(patch)
	for at in _pieces.keys():
		if not squares.has(at):
			_pieces[at].node.queue_free()
			_pieces.erase(at)
	for at in squares:
		var stamp := hash(squares[at].made_of)
		if _pieces.has(at) and _pieces[at].stamp == stamp: continue
		if not _pieces.has(at):
			var node := MeshInstance3D.new()
			node.material_override = _mesh.material_override
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_mesh.add_child(node)
			_pieces[at] = {"node": node}
		_pieces[at].stamp = stamp
		if spread: _waiting.append([at, squares[at].links, squares[at].patches])
		else: _pieces[at].node.mesh = _draw(squares[at].links, squares[at].patches)

var _waiting: Array = []

func draw_waiting() -> void:
	if _waiting.is_empty(): return
	var next: Array = _waiting.pop_back()
	if _pieces.has(next[0]): _pieces[next[0]].node.mesh = _draw(next[1], next[2])

func _square(squares: Dictionary, at: Vector3) -> Dictionary:
	return squares.get_or_add(Vector2i(floori(at.x / PIECE), floori(at.z / PIECE)), {"links": [], "patches": [], "made_of": []})

func _draw(links: Array, patches: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var asphalt := Color("3b3b38")
	var verge := Color("6b6452")
	var gravel := Color("6f6a61")
	var ballast := Color("8a847a")
	var steel := Color("a9a8a2")
	var edge_line := Color("d8d6cc")
	var paint := Color("d9c27a")
	var sleeper := Color("3f3127")
	var broken := Color("5a3a2c")
	for e in links:
		var shift: Vector3 = rail_offset(e.a, e.b) if e.kind == "rail" else Vector3.ZERO
		var from := hex_center(e.a) + shift
		var to := hex_center(e.b) + shift
		var mid := (from + to) * 0.5
		for side in range(2):
			var a := from if side == 0 else mid
			var b := mid if side == 0 else to
			# Inside a district hex the district's own street takes over.
			var hex: Vector2i = e.a if side == 0 else e.b
			var owner_there = world.district_hex.get(hex)
			if owner_there != null and not owner_there.dead and e.half[side] > 0.0:
				continue
			if e.half[side] <= 0.0:
				_strip(st, a.lerp(b, 0.0), a.lerp(b, 0.3), 2.4, 0.0, broken, 0.07)
				_strip(st, a.lerp(b, 0.72), a.lerp(b, 1.0), 2.4, 0.0, broken, 0.07)
				continue
			if e.kind == "rail":
				# Ballast bed, sleepers every 0.8 m, two rails on a 1.1 m gauge.
				_strip(st, a, b, 3.4, 0.0, gravel, 0.06)
				_strip(st, a, b, 2.6, 0.0, ballast, 0.09)
				var dir := (b - a)
				dir.y = 0
				var across := Vector3(-dir.z, 0, dir.x).normalized()
				var count := maxi(1, int(dir.length() / 0.8))
				for k in range(count):
					var p := a.lerp(b, (k + 0.5) / count)
					_strip(st, p - across * 1.05, p + across * 1.05, 0.24, 0.0, sleeper, 0.12)
				for offset in [-0.55, 0.55]:
					_strip(st, a, b, 0.12, offset, steel, 0.19)
			elif e.get("lane", false):
				# A village's lane: trodden earth with two ruts and grass down the middle.
				_strip(st, a, b, 3.5, 0.0, LANE_VERGE, 0.06)
				_strip(st, a, b, 2.7, 0.0, LANE_EARTH, 0.085)
				for rut in [-0.62, 0.62]:
					_strip(st, a, b, 0.42, rut, LANE_RUT, 0.1)
				_strip(st, a, b, 0.4, 0.0, LANE_VERGE, 0.1)
			else:
				# Two lanes: a verge, asphalt, white edge lines and a dashed centre line.
				_strip(st, a, b, 5.4, 0.0, verge, 0.06)
				_strip(st, a, b, 4.4, 0.0, asphalt, 0.09)
				for lane in [-1.54,-.66,.66,1.54]:
					_strip(st,a,b,.28,lane,Color("343532"),.103)
				for offset in [-1.95, 1.95]:
					_strip(st, a, b, 0.12, offset, edge_line, 0.11)
				var run := Vector2(b.x - a.x, b.z - a.z).length()
				var dashes := maxi(1, int(run / 4.0))
				for k in range(dashes):
					_strip(st, a.lerp(b, (k + 0.2) / dashes), a.lerp(b, (k + 0.7) / dashes), 0.12, 0.0, paint, 0.11)
	for patch in patches:
		var c := hex_center(patch[0])
		if patch[2]:
			_disc(st, c, 1.75, LANE_EARTH, 0.092)
			continue
		_disc(st, c, 2.9 if patch[1] == "road" else 1.9, asphalt if patch[1] == "road" else ballast, 0.095)
	st.generate_normals()
	return st.commit()

func _disc(st: SurfaceTool, c: Vector3, r: float, color: Color, lift: float) -> void:
	st.set_color(color)
	var centre := Vector3(c.x, world.height_at(c.x, c.z) + lift, c.z)
	for k in range(12):
		var a0 := TAU * k / 12.0
		var a1 := TAU * (k + 1) / 12.0
		var p0 := c + Vector3(cos(a0), 0, sin(a0)) * r
		var p1 := c + Vector3(cos(a1), 0, sin(a1)) * r
		p0.y = world.height_at(p0.x, p0.z) + lift
		p1.y = world.height_at(p1.x, p1.z) + lift
		for v in [centre, p1, p0]:
			st.add_vertex(v)

# A ribbon from a to b, `width` wide, draped on the terrain in short steps.
func _strip(st: SurfaceTool, a: Vector3, b: Vector3, width: float, offset: float, color: Color, lift: float) -> void:
	var dir := b - a
	dir.y = 0
	var length := dir.length()
	if length < 0.01:
		return
	var across := Vector3(-dir.z, 0, dir.x) / length
	var steps := maxi(1, int(length / 1.5))
	st.set_color(color)
	for i in range(steps):
		var p0 := a + dir * (float(i) / steps) + across * offset
		var p1 := a + dir * (float(i + 1) / steps) + across * offset
		# A wide ribbon bends across as well, or the crown of a slope shows through its middle.
		var lanes := 3 if width > 2.0 else 1
		for lane in range(lanes):
			var left := across * width * (float(lane) / lanes - 0.5)
			var right := across * width * (float(lane + 1) / lanes - 0.5)
			var v := [p0 + left, p0 + right, p1 + left, p1 + right]
			for j in range(4):
				v[j].y = world.height_at(v[j].x, v[j].z) + lift
			for index in [0, 2, 1, 1, 2, 3]:
				st.add_vertex(v[index])

## Faint hex outlines on land, shown while laying roads.
func show_grid(visible: bool) -> void:
	if _grid == null and visible:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_LINES)
		var limit := int(float(world.map.mapSize) * 0.5 / (radius * 1.5)) + 2
		for q in range(-limit * 2, limit * 2 + 1):
			for r in range(-limit, limit + 1):
				var c := hex_center(Vector2i(q, r))
				if absf(c.x) > float(world.map.mapSize) * 0.5 - radius or absf(c.z) > float(world.map.mapSize) * 0.5 - radius or c.y < float(world.map.get("seaLevel", 0.0)) + 0.3:
					continue
				for i in range(6):
					for corner in [i, i + 1]:
						var angle := deg_to_rad(corner * 60.0 + 30.0)
						var x := c.x + cos(angle) * radius
						var z := c.z + sin(angle) * radius
						st.add_vertex(Vector3(x, world.height_at(x, z) + 0.15, z))
		_grid = MeshInstance3D.new()
		_grid.mesh = st.commit()
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(0.83, 0.77, 0.57, 0.35)
		_grid.material_override = m
		_grid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_grid)
	if _grid:
		_grid.visible = visible

## The planned route as a bright ribbon through hex centres.
func show_preview(route: Array) -> void:
	if _preview == null:
		_preview = MeshInstance3D.new()
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color("ffd57d")
		m.no_depth_test = true
		_preview.material_override = m
		add_child(_preview)
	if route.size() < 2:
		_preview.visible = false
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(1, route.size()):
		_strip(st, hex_center(route[i - 1]), hex_center(route[i]), 0.7, 0.0, Color.WHITE, 0.4)
	_preview.mesh = st.commit()
	_preview.visible = true

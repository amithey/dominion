extends Node3D
## Electricity (ELECTRICITY-2027-01-01.md): what makes it, the lines that carry it, and the towns that live on it.
##
## Every town (capital, city, village) has wires of its own: what stands in it shares one network. High-voltage lines join the
## towns. Towns that are joined make one grid, and the power stations of all of them feed it. A town that no line joins to a
## power station is dark. A grid that is asked for more than its stations make switches districts off.
##
## The capital's old municipal station gives the first megawatts (homefront.BASE_MUNICIPAL_MW); they too need a line to get
## out of the capital. homefront.gd counts the buildings and keeps each one's `power`: 1 works, 0 does not.
##
## Lines are links between neighbouring hexes, like roads (logistics.gd), with a pylon in each hex. Inside a town the cable
## runs under the street; between two hexes of water it lies on the sea bed. Shells and bombs bring pylons down.

const PRICE := {"money": 8.0, "iron": 1.0}   # a link
const AT_SEA := 3.0                           # a cable under water costs so many times more
const MEND := 0.5                             # putting a fallen link up again, of its price
const HP := 45.0                              # pylons are thinner than roads
const GRACE := 120.0                          # seconds a new town runs on the builders' generators
const TOP := 9.4                              # where the wires hang
const STAND := Vector3(6.06, 0.0, 3.5)        # a pylon stands between two of the six ways out of its hex: never on a road

## What runs on generators and batteries of its own when the grid is dark: at half its pace. The rest of a city stands still.
const GENERATORS := ["hq", "hospital", "fireStation", "policeStation", "commandCenter", "samSite", "bunker", "barracks", "airfield", "helipad", "forwardBase", "missileSilo", "strategicComplex", "warehouse", "foodDepot", "ammoDepot", "intelAgency", "embassy"]
const ON_GENERATORS := 0.5
const BY_LAMPLIGHT := 0.5                     # a village lived before there was electricity, and still can

## What the thermal or water stations of each country run on: whichever of coal, gas, oil and water made most of its electricity
## (Our World in Data, energy data set, 2024 or 2025; Saudi Arabia, whose last row there is old: gas).
const FUEL := {
	"usa": "gas", "china": "coal", "germany": "coal", "france": "hydro", "italy": "gas", "netherlands": "gas", "iran": "gas",
	"russia": "gas", "india": "coal", "japan": "gas", "turkiye": "coal", "israel": "gas", "uk": "gas", "south_korea": "coal",
	"saudi": "gas", "brazil": "hydro", "indonesia": "coal", "ukraine": "coal", "north_korea": "hydro", "egypt": "gas",
	"australia": "coal", "pakistan": "gas", "iraq": "gas", "syria": "gas", "afghanistan": "hydro", "yemen": "oil", "houthis": "oil",
	"ethiopia": "hydro", "nigeria": "gas", "south_sudan": "oil", "sudan": "hydro",
}
## kind -> MW of one station, what it burns a second, and in words.
const KINDS := {
	"gas": {"mw": 140.0, "burns": {"gas": 0.05}, "words": "burns natural gas"},
	"oil": {"mw": 140.0, "burns": {"oil": 0.03}, "words": "burns oil"},
	"coal": {"mw": 140.0, "burns": {"money": 0.25}, "words": "burns coal, which the state buys"},
	"hydro": {"mw": 120.0, "burns": {}, "words": "runs on falling water: no fuel, but a quarter less in the dry summer"},
}
const DRY := 0.75
const IMPORT := 1.6            # fuel bought in a hurry when the store is empty, against the market's price
const KEPT := 20.0             # gas left in the store for the homes
const SOLAR_DAY := 65.0
const SOLAR_NIGHT := 25.0      # from its batteries

var w: Node
var lines := {}                # key -> {a, b, owner, hp}
var nets := {}                 # owner -> [{halls: [town key], capital, supply, demand, share, dark}]
var net_of := {}               # town key -> its net
var asleep := false            # (checks of other systems)
var dry_tanks := false         # no fuel and no money for it: the player's stations stand still
var _drawn := -1
var _version := 0              # goes up with every change to a line
var _pylons: MultiMeshInstance3D
var _fallen: MultiMeshInstance3D
var _wires: MultiMeshInstance3D
var _told := {}                # town key -> the last state the player was told of

func setup(world: Node) -> void:
	w = world
	name = "PowerGrid"
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.roughness = 0.6
	_pylons = _many(_pylon_mesh(), paint, true)
	_fallen = _many(_pylons.multimesh.mesh, paint, true)
	_wires = _many(_wire_mesh(), paint, false)

func enabled() -> bool:
	return not asleep and w.get("towns") != null and w.towns.enabled()

static func fuel(world: Node, owner: int) -> String:
	return str(FUEL.get(preload("res://scripts/factions.gd").identity(world, owner), "gas"))

## Megawatts a station makes now, when whole.
func output(key: String, owner: int) -> float:
	match key:
		"powerPlant":
			if owner == 0 and dry_tanks: return 0.0
			var kind := fuel(w, owner)
			return float(KINDS[kind].mw) * (DRY if kind == "hydro" and w.economy.Daylight.season_index(w.game_time) == 1 else 1.0)
		"solarFarm": return SOLAR_DAY if daytime() else SOLAR_NIGHT
		"nuclearReactor": return 0.0 if owner == 0 and w.economy != null and w.economy.reactor_starved else 280.0
	return 0.0

func daytime() -> bool:
	if not w.night_enabled: return true
	var D := preload("res://scripts/daylight.gd")
	return D.sun(D.dial(w.game_time), w.climate if w.get("climate") != null else Vector3.ZERO).x > 2.0

# ---------------------------------------------------------------- the grids

func _hex(b: Dictionary) -> Vector2i:
	return w.logistics.world_hex(b.root.position)

func _links(owner: int) -> Dictionary:
	var graph := {}
	for e in lines.values():
		if e.owner != owner or e.hp <= 0.0: continue
		graph.get_or_add(e.a, []).append(e.b)
		graph.get_or_add(e.b, []).append(e.a)
	return graph

## Which towns hang together. (A few hundred links: cheap enough to do again at every count, twice a second.)
func join() -> void:
	nets.clear()
	net_of.clear()
	var halls: Dictionary = w.logistics.towns_by_owner()
	var whole := not enabled()
	for owner in halls:
		var at := {}
		for h in halls[owner]:
			at.get_or_add(_hex(h), []).append(h)
			if not h.has("power_since"): h.power_since = w.game_time
		nets[owner] = []
		if whole:
			_net(owner, halls[owner])
			continue
		var graph := _links(owner)
		var seen := {}
		for start in at:
			if seen.has(start): continue
			seen[start] = true
			var queue := [start]
			var found := []
			while not queue.is_empty():
				var h: Vector2i = queue.pop_back()
				found.append_array(at.get(h, []))
				for n in graph.get(h, []):
					if seen.has(n): continue
					seen[n] = true
					queue.append(n)
			_net(owner, found)

func _net(owner: int, halls: Array) -> void:
	var net := {"halls": halls, "capital": halls.any(func(h): return h.key == "hq"), "supply": 0.0, "demand": 0.0, "share": 1.0, "dark": false}
	nets[owner].append(net)
	for h in halls: net_of[w.towns.key_of(h)] = net

## The grid that a building hangs on, or null.
func of(b: Dictionary):
	if not b.has("town_key"):
		var hall = w.logistics.settlement_of(b)
		if hall == null: return null
		b.town_key = w.towns.key_of(hall)
	return net_of.get(b.town_key)

## After the buildings are counted (homefront.gd): how much of what each grid is asked for it has.
func settle() -> void:
	for owner in nets:
		for net in nets[owner]:
			net.dark = float(net.supply) <= 0.01
			net.share = 0.0 if net.dark else minf(1.0, float(net.supply) / maxf(float(net.demand), 1.0))
			for h in net.halls:
				var state: String = "on" if net.share >= 1.0 else ("short" if not net.dark else ("site" if w.game_time - float(h.power_since) < GRACE else "dark"))
				h.power_state = state
				if owner == 0: _tell(h, state)

func _tell(h: Dictionary, state: String) -> void:
	var k: String = w.towns.key_of(h)
	var was: String = _told.get(k, state if w.game_time < 5.0 else "on")
	_told[k] = state
	if state == was or w.hud == null: return
	if state == "dark": w.hud.notice("Power cut: %s is dark. No working line joins it to a power station." % w.towns.name_of(h), h.root.position)
	elif was == "dark": w.hud.notice("The lights are on again in %s." % w.towns.name_of(h), h.root.position)

static func state(h: Dictionary) -> String:
	return str(h.get("power_state", "on"))

## The share of a nation's people without electricity: [in dark towns, in towns with districts switched off].
func without(owner: int) -> Array:
	var all := 0.0
	var out := [0.0, 0.0]
	for h in w.towns.halls(owner):
		var n: float = maxf(1.0, w.townsfolk.people_in(h)) if w.get("townsfolk") != null else 1.0
		all += n
		if state(h) == "dark": out[0] += n
		elif state(h) == "short": out[1] += n * (1.0 - float(net_of.get(w.towns.key_of(h), {"share": 1.0}).share))
	return [out[0] / maxf(all, 1.0), out[1] / maxf(all, 1.0)]

const DARK_UNREST := 16.0      # happiness lost if the whole nation sat in the dark

func unrest() -> float:
	if not enabled(): return 0.0
	var s := without(0)
	return roundf((float(s[0]) + float(s[1])) * DARK_UNREST)

## What a rival earns without light (the player's own loss is counted building by building: economy.gd).
func income_mult(owner: int) -> float:
	if not enabled(): return 1.0
	var s := without(owner)
	return 1.0 - 0.6 * (float(s[0]) + float(s[1]))

# ---------------------------------------------------------------- planning and building

var _ground := {}              # hex -> 0 sea, 1 land, 2 steep
func ground(h: Vector2i) -> int:
	if not _ground.has(h):
		var c: Vector3 = w.logistics.hex_center(h)
		var half := float(w.map.mapSize) * 0.5 - 8.0
		if absf(c.x) > half or absf(c.z) > half: _ground[h] = -1
		elif c.y < float(w.map.get("seaLevel", 0.0)) + 0.3: _ground[h] = 0
		else:
			var side: float = maxf(absf(w.height_at(c.x + 9.0, c.z) - w.height_at(c.x - 9.0, c.z)), absf(w.height_at(c.x, c.z + 9.0) - w.height_at(c.x, c.z - 9.0)))
			_ground[h] = 2 if side > 9.0 else 1
	return _ground[h]

## The cheapest way from `start` to the nearest hex of `goals`, along the lines there are where that helps. Not through the
## towns of others.
func way(start: Vector2i, goals: Dictionary, owner: int) -> Array:
	var foreign: Dictionary = w.logistics._binned(w.logistics.rival_districts(owner))
	var open := {0: [start]}
	var f := 0
	var longest := 0
	var best := {start: 0}
	var parent := {}
	var seen := {}
	while f <= longest and seen.size() < 6000:
		if not open.has(f) or open[f].is_empty():
			f += 1
			continue
		var cur: Vector2i = open[f].pop_back()
		if seen.has(cur): continue
		seen[cur] = true
		if goals.has(cur) and cur != start:
			var route := [cur]
			while parent.has(route[0]): route.push_front(parent[route[0]])
			return route
		for d in w.logistics.DIRECTIONS:
			var next: Vector2i = cur + d
			if seen.has(next): continue
			var kind := ground(next)
			if kind < 0: continue
			var e = lines.get(w.logistics.edge_key(cur, next, owner, "power"))
			var cost: int = 1 if e != null and e.hp > 0.0 else (4 if e != null else [22, 8, 11][kind])
			if best[cur] + cost >= best.get(next, 1 << 30): continue
			var at: Vector3 = w.logistics.hex_center(next)
			var near = foreign.get(Vector2i(floori(at.x / w.logistics.BIN), floori(at.z / w.logistics.BIN)))
			if near != null and near.any(func(c): return Vector2(c.x - at.x, c.z - at.z).length() < c.y): continue
			best[next] = best[cur] + cost
			parent[next] = cur
			longest = maxi(longest, best[next])
			open.get_or_add(best[next], []).append(next)
	return []

func plan(start: Vector2i, goal: Vector2i, owner: int) -> Array:
	return way(start, {goal: true}, owner) if start != goal else []

## The way from a town to the nearest place with power: a town or a line of the strongest grid it does not hang on.
func route_to_power(hall: Dictionary) -> Array:
	var mine = net_of.get(w.towns.key_of(hall))
	var goals := {}
	var graph := _links(int(hall.owner))
	for net in nets.get(int(hall.owner), []):
		if is_same(net, mine) or float(net.supply) <= 0.01: continue
		var queue: Array = net.halls.map(func(h): return _hex(h))
		for h in queue: goals[h] = true
		while not queue.is_empty():
			for n in graph.get(queue.pop_back(), []):
				if goals.has(n): continue
				goals[n] = true
				queue.append(n)
	return [] if goals.is_empty() else way(_hex(hall), goals, int(hall.owner))

func quote(route: Array, owner: int) -> Dictionary:
	var cost := {"money": 0.0, "iron": 0.0}
	for i in range(1, route.size()):
		var e = lines.get(w.logistics.edge_key(route[i - 1], route[i], owner, "power"))
		if e != null and e.hp >= HP: continue
		var rate: float = AT_SEA if ground(route[i - 1]) == 0 or ground(route[i]) == 0 else 1.0
		if e != null: rate *= MEND * (1.0 - float(e.hp) / HP)
		for k in PRICE: cost[k] += float(PRICE[k]) * rate
	for k in cost: cost[k] = ceilf(cost[k])
	return cost

func build(route: Array, owner: int) -> bool:
	if route.size() < 2: return false
	var cost := quote(route, owner)
	if owner == 0:
		if not w.economy.pay(cost): return false
	else:
		var n = w.ai.nations.filter(func(x): return x.id == owner)
		if n.is_empty() or float(n[0].money) < cost.money + cost.iron * 2.0: return false
		n[0].money -= cost.money + cost.iron * 2.0
	for i in range(1, route.size()): lay(route[i - 1], route[i], owner)
	return true

func lay(a: Vector2i, b: Vector2i, owner: int, hp := HP) -> void:
	lines[w.logistics.edge_key(a, b, owner, "power")] = {"a": a, "b": b, "owner": owner, "hp": hp}
	_version += 1

## What it takes to bring power to a town: {"route", "cost"}; an empty route when there is no way or no need.
## Kept for a moment: a card and the list of needs ask for it again and again.
var _offers := {}
func offer(hall: Dictionary) -> Dictionary:
	var k: String = w.towns.key_of(hall)
	var o: Dictionary = _offers.get(k, {})
	if o.is_empty() or o.version != _version or w.game_time - o.at > 10.0:
		var route := route_to_power(hall)
		o = {"route": route, "cost": quote(route, int(hall.owner)), "version": _version, "at": w.game_time}
		_offers[k] = o
	return o

## One press: the line to the nearest place with power. Returns what to say.
func connect_town(hall: Dictionary) -> String:
	var o := offer(hall)
	if o.route.is_empty():
		return "%s can be joined to nothing: no other town of yours makes power. Build a power station in it." % w.towns.name_of(hall)
	if not build(o.route, int(hall.owner)):
		return "Not enough %s for the power line." % w.economy.missing(o.cost)
	return "Power line built to %s." % w.towns.name_of(hall)

## Lines beside every road a nation has: the country it began with, and games saved before there were any.
func along_roads(owner := -1) -> void:
	for e in w.logistics.edges.values():
		if (owner < 0 or e.owner == owner) and e.hp > 0.0: lay(e.a, e.b, int(e.owner))

## The lines of a town go with it (towns.capture_town).
func changed_hands(at: Vector2i, reach: int, from: int, by: int) -> void:
	for k in lines.keys():
		var e: Dictionary = lines[k]
		if e.owner != from or mini(w.logistics.hex_distance(e.a, at), w.logistics.hex_distance(e.b, at)) > reach: continue
		lines.erase(k)
		lay(e.a, e.b, by, e.hp)

# ---------------------------------------------------------------- damage

func foot(h: Vector2i) -> Vector3:
	var c: Vector3 = w.logistics.hex_center(h) + STAND
	c.y = w.height_at(c.x, c.z)
	return c

func damage_at(at: Vector3, reach: float, amount: float, area := false) -> void:
	for e in lines.values():
		if e.hp <= 0.0: continue
		for h in [e.a, e.b]:
			var c: Vector3 = w.logistics.hex_center(h)
			if absf(c.x - at.x) > reach + 12.0 or absf(c.z - at.z) > reach + 12.0 or not _pylon_in(h): continue
			var gap := Vector2(c.x + STAND.x - at.x, c.z + STAND.z - at.z).length()
			if gap > (reach if area else maxf(3.0, reach * 0.5)): continue
			e.hp = maxf(0.0, e.hp - amount * (1.0 - 0.5 * gap / maxf(reach, 3.0)))
			if e.hp <= 0.0: _version += 1

# ---------------------------------------------------------------- rivals

## A rival joins its dark towns and mends its lines, one at a time. Whether it had something to do.
func connect_isolated(owner: int) -> bool:
	if not enabled(): return false
	for h in w.towns.halls(owner):
		if not h.built or state(h) not in ["dark", "site"] or w.game_time < float(h.get("line_search", -1.0)): continue
		h.line_search = w.game_time + 30.0
		if build(route_to_power(h), owner): return true
	return false

## The power station a rival needs next, or "" (ai.pick_building).
func wanted(owner: int) -> String:
	if not enabled(): return ""
	var short := false
	for net in nets.get(owner, []):
		if net.capital and float(net.demand) * 1.08 > float(net.supply): short = true
	if not short or w.buildings.any(func(b): return b.owner == owner and not b.dead and not b.built and b.key in ["powerPlant", "nuclearReactor", "solarFarm"]): return ""
	var NV := preload("res://scripts/national_variants.gd")
	var age := 0.0
	var no_room := {}
	for n in w.ai.nations:
		if n.id == owner:
			age = float(n.get("age", 0.0))
			no_room = n.get("no_room", {})
	for key in ["nuclearReactor", "powerPlant", "solarFarm"]:
		if key == "nuclearReactor" and w.buildings.any(func(b): return b.owner == owner and not b.dead and b.key == key): continue
		if float(no_room.get(key, 0.0)) <= age and NV.builds(w, owner, key) and preload("res://scripts/progression.gd").building_blocked(w, owner, key) == "": return key
	return ""

# ---------------------------------------------------------------- drawing

func _process(_delta: float) -> void:
	if w != null and _drawn != _stamp(): redraw()

## New buildings change the picture too: in a town's hex the cable goes under the street.
## How much of its electricity a town has, 0 to 1, as its hall feels it.
func light_of(hall: Dictionary) -> float:
	return float(hall.get("power", 1.0))

func _stamp() -> int:
	return _version * 4096 + w.district_hex.size()

func _pylon_in(h: Vector2i) -> bool:
	var b = w.district_hex.get(h)
	return (b == null or b.dead) and ground(h) > 0

func redraw() -> void:
	_drawn = _stamp()
	var up := {}        # hex -> directions of the wires that leave it
	var down := {}
	for e in lines.values():
		for h in [e.a, e.b]:
			if not _pylon_in(h): continue
			if e.hp <= 0.0:
				down[h] = true
				continue
			var d: Vector3 = w.logistics.hex_center(e.b) - w.logistics.hex_center(e.a)
			var dir := Vector2(d.x, d.z).normalized()
			var sum: Vector2 = up.get(h, Vector2.ZERO)
			up[h] = sum + (dir if sum.dot(dir) >= 0.0 else -dir)
	var stands: Array[Transform3D] = []
	var lies: Array[Transform3D] = []
	var wires: Array[Transform3D] = []
	for h in up:
		stands.append(Transform3D(Basis(Vector3.UP, atan2(up[h].x, up[h].y)), foot(h)))
	for h in down:
		if up.has(h): continue
		lies.append(Transform3D(Basis(Vector3.UP, float(h.x * 7 + h.y * 13)) * Basis(Vector3.RIGHT, 1.45), foot(h) + Vector3.UP * 0.5))
	for e in lines.values():
		if e.hp <= 0.0: continue
		var ends: Array = [e.a, e.b].map(func(h): return foot(h) + Vector3.UP * TOP if up.has(h) else null)
		if ends[0] == null and ends[1] == null: continue
		for i in range(2):
			if ends[i] != null: continue
			# The cable comes down to the edge of the town, or of the sea, and goes into the ground.
			var tip: Vector3 = (w.logistics.hex_center(e.a) + w.logistics.hex_center(e.b)) * 0.5 + STAND * 0.5
			tip.y = maxf(w.height_at(tip.x, tip.z), float(w.map.get("seaLevel", 0.0))) + 0.3
			ends[i] = tip
		var along: Vector3 = ends[1] - ends[0]
		wires.append(Transform3D(Basis(Vector3(along.z, 0, -along.x).normalized(), Vector3.UP, along), ends[0]))
	_fill(_pylons, stands)
	_fill(_fallen, lies)
	_fill(_wires, wires)

func _fill(node: MultiMeshInstance3D, at: Array[Transform3D]) -> void:
	node.visible = not at.is_empty()
	if node.multimesh.instance_count < at.size(): node.multimesh.instance_count = at.size() + 32
	for i in range(at.size()): node.multimesh.set_instance_transform(i, at[i])
	node.multimesh.visible_instance_count = at.size()

func _many(mesh: Mesh, paint: Material, shadow: bool) -> MultiMeshInstance3D:
	var node := MultiMeshInstance3D.new()
	node.multimesh = MultiMesh.new()
	node.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	node.multimesh.mesh = mesh
	node.material_override = paint
	node.layers = 1 << 19   # (world_view.gd HIDE_LAYER: no room for it on the world map)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	node.visible = false
	add_child(node)
	return node

const STEEL := Color("697174")
const GLASS := Color("5b4a3c")
const WIRE := Color("2b2d2f")

func _beam(st: SurfaceTool, a: Vector3, b: Vector3, thick: float, colour: Color) -> void:
	var d := (b - a).normalized()
	var x := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized() * thick * 0.5
	var y := d.cross(x).normalized() * thick * 0.5
	var ring := [x + y, y - x, -x - y, x - y]
	st.set_color(colour)
	for k in range(4):
		var p: Vector3 = ring[k]
		var q: Vector3 = ring[(k + 1) % 4]
		st.set_normal((p + q).normalized())
		for v in [a + p, b + p, a + q, a + q, b + p, b + q]: st.add_vertex(v)

## A lattice tower with three arms; the wires run along z.
func _pylon_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var high := [0.0, 2.6, 4.9, 6.9, 10.6]
	var wide := [1.05, 0.74, 0.50, 0.32, 0.10]
	var corners := [Vector3(1, 0, 1), Vector3(-1, 0, 1), Vector3(-1, 0, -1), Vector3(1, 0, -1)]
	for i in range(4):
		for k in range(4):
			var a: Vector3 = corners[k] * wide[i] + Vector3.UP * high[i]
			var b: Vector3 = corners[k] * wide[i + 1] + Vector3.UP * high[i + 1]
			var c: Vector3 = corners[(k + 1) % 4] * wide[i + 1] + Vector3.UP * high[i + 1]
			_beam(st, a, b, 0.15, STEEL)
			if i < 3: _beam(st, a, c, 0.08, STEEL.darkened(0.1))
	for arm in ARMS:
		_beam(st, Vector3(-arm.x, arm.y + 0.5, 0), Vector3(arm.x, arm.y + 0.5, 0), 0.16, STEEL)
		for s in [-1.0, 1.0]:
			_beam(st, Vector3(s * arm.x, arm.y + 0.5, 0), Vector3(s * 0.2, arm.y + 1.15, 0), 0.08, STEEL)
			_beam(st, Vector3(s * arm.x, arm.y + 0.5, 0), Vector3(s * arm.x, arm.y, 0), 0.17, GLASS)
	return st.commit()

const ARMS := [Vector2(2.5, 6.6), Vector2(1.9, 8.4)]   # half width, height of its wires

## Four wires from one pylon to the next, one unit long: drawn stretched to the length of the span.
func _wire_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(WIRE)
	st.set_normal(Vector3.UP)
	const BITS := 7
	for arm in ARMS:
		for s in [-1.0, 1.0]:
			for i in range(BITS):
				var p := []
				for z in [float(i) / BITS, float(i + 1) / BITS]: p.append(Vector3(s * arm.x, arm.y - TOP - 1.5 * 4.0 * z * (1.0 - z), z))
				for side in [Vector3(0.05, 0, 0), Vector3(0, 0.05, 0)]:
					for v in [p[0] - side, p[0] + side, p[1] - side, p[1] - side, p[0] + side, p[1] + side]: st.add_vertex(v)
	return st.commit()

# ---------------------------------------------------------------- saving

func capture() -> Array:
	return lines.values().map(func(e): return [e.a.x, e.a.y, e.b.x, e.b.y, e.owner, e.hp])

## `data` null: a game from before there were lines. Its towns are joined already, along their roads.
func restore(data) -> void:
	clear()
	if data is Array:
		for e in data: lay(Vector2i(int(e[0]), int(e[1])), Vector2i(int(e[2]), int(e[3])), int(e[4]), float(e[5]))
	else: along_roads()

func clear() -> void:
	lines.clear()
	nets.clear()
	net_of.clear()
	_told.clear()
	_offers.clear()
	_version += 1

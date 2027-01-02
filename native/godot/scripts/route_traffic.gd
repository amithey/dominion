extends Node3D
## Traffic on the supply network, and cargo ships at sea.
##
## Cars, lorries, buses and trains make whole trips on the intact roads and
## railways, from one town to the next, hex by hex. A town is always the end
## of a trip: the vehicle stops on the street at the edge of the district (its
## buildings stand in the middle) and, after a pause, turns round and sets
## off again; a train reverses out of the station. Road vehicles keep to the
## right-hand lane and take bends on a curve.
## They drive like vehicles: they speed up and brake at a limited rate, slow
## for bends and climbs, keep their distance from whatever is in front (brake
## lights come on), brake to a halt at the end of a trip and wait there a few
## seconds before setting off again. A train is a locomotive and its wagons,
## each on the track behind the one before; at a terminus it reverses, pushed
## by its locomotive. Bodies sit on the ground they are on (pitch and roll)
## and wheels turn with the distance covered.
##
## Each kind of vehicle (car, lorry, bus, locomotive, each wagon) is baked
## into one mesh and drawn with one MultiMesh, so a vehicle costs one
## transform a frame and the whole network a few draw calls however busy.
##
## Cargo ships exist only while an actual market shipment is at sea, and use
## the sea navigation grid.

const Logistics := preload("res://scripts/logistics.gd")
const LANE := Logistics.TRAFFIC_LANE          # a road vehicle keeps this far right of the centre line
const STOP := 9.0           # a trip ends on the street this far from a town's centre (its edge)
const PER_EDGE := 0.7       # road vehicles per stretch of road
const MAX_ROAD := 40
const MAX_TRAINS := 6
const STRIDE := 16          # floats per MultiMesh instance: 3x4 transform + custom data
const STUCK_DESPAWN := 10.5 # seconds stalled on a road before clearing the vehicle

var world: Node
var vehicles := {}          # cargo ships: id -> {node, path, kind, route}
var elapsed := 0.0
var refresh := 0.0

var _graph := {"road": {}, "rail": {}}   # kind -> hex -> Array of neighbour hexes
var _road_obstacles := {} # road-body clearance circles indexed by every overlapping grid cell
var _solid := {}            # hex -> Array of [centre, clearance radius] of the buildings that stand in it and are not a town district (a mine, a rig, a bunker...)
var _edge_count := {"road": 0, "rail": 0}
var _fleet: Array = []      # road vehicles and trains
var _spawn_timer := 0.0
var _buf := {}              # model name -> PackedFloat32Array of its instances
var _layout_dirty := true
var _rng := RandomNumberGenerator.new()

const CAR_PAINT := ["e8e6df", "b9bcc0", "2b2d31", "8c1c1c", "1f3f73", "35523a", "c9b27c", "5d6770"]
const LORRY_BOX := ["d9d4c5", "a33a2a", "2f5d8a", "c98f2a", "6b7d4f", "e0e0dc"]

func _ready() -> void:
	_rng.randomize()
	_paint_shader = Shader.new()
	_paint_shader.code = PAINT_SHADER
	_lamp_shader = Shader.new()
	_lamp_shader.code = LAMP_SHADER
	_beam_shader = Shader.new()
	_beam_shader.code = BEAM_SHADER

# Vertex colours are sRGB; alpha 1 marks the parts painted in the vehicle's own
# colour (INSTANCE_CUSTOM.rgb), alpha 0 a fixed colour.
const PAINT_SHADER := "shader_type spatial;
render_mode diffuse_burley;
uniform float rough = 0.5;
uniform float metal = 0.25;
varying vec3 paint;
vec3 to_linear(vec3 c) { return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c)); }
void vertex() {
	paint = to_linear(COLOR.a > 0.99 ? COLOR.rgb * INSTANCE_CUSTOM.rgb : COLOR.rgb);
}
void fragment() {
	ALBEDO = paint;
	ROUGHNESS = rough;
	METALLIC = metal;
}
"
# Tail lamps (alpha a little under 1) burn brighter while braking (INSTANCE_CUSTOM.a).
const LAMP_SHADER := "shader_type spatial;
render_mode unshaded;
global uniform vec4 growing_season;
varying vec3 glow;
vec3 to_linear(vec3 c) { return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c)); }
void vertex() {
	glow = to_linear(COLOR.rgb) * (COLOR.a > 0.5 ? mix(0.35, 1.8, INSTANCE_CUSTOM.a) : 1.0) * (1.0 + 2.2 * growing_season.w);   // the lamps burn at night
}
void fragment() {
	ALBEDO = glow;
}
"

# What the headlamps throw on the road: a pool of light lying ahead of the vehicle, there only after dark.
const BEAM_SHADER := "shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled;
global uniform vec4 growing_season;
varying vec2 at;
void vertex() {
	at = COLOR.rg;
	if (growing_season.w < 0.02) VERTEX = vec3(0.0);
}
void fragment() {
	float ahead = at.y;
	float wide = abs(at.x * 2.0 - 1.0) / (0.35 + 0.65 * ahead);
	ALBEDO = vec3(1.0, 0.86, 0.62);
	ALPHA = growing_season.w * 0.34 * (1.0 - smoothstep(0.25, 1.0, wide)) * smoothstep(0.0, 0.10, ahead) * pow(1.0 - ahead, 1.4);
}
"

## Force a network refresh on the next frame (called when buildings or roads change).
func invalidate() -> void:
	refresh = 0.0

func _process(delta: float) -> void:
	if world == null or world.logistics == null:
		return
	elapsed += delta
	refresh -= delta
	if refresh <= 0 or world.logistics.dirty:
		refresh = 2.0
		_sync_network()
		_sync_ships()
	# Settings, Game: road and rail traffic can be switched off; the fleet is cleared and none is added.
	if not world.road_traffic:
		if not _fleet.is_empty():
			_fleet = []
			_layout_dirty = true
		if _layout_dirty:
			_layout()
		_move_ships(delta)
		return
	_populate(delta)
	var pruned := false
	for c in _fleet:
		_drive(c, delta)
		if c.kind == "road" and not c.get("stranded", false):
			for body in c.bodies:
				if _point_inside_building(_point_at(c, c.s - float(body.offset)), "road"):
					c.stranded = true
					break
		if c.get("stranded", false):
			pruned = true
	if pruned:
		_fleet = _fleet.filter(func(c): return not c.get("stranded", false))
		_layout_dirty = true
	if _layout_dirty:
		_layout()
	_pose(delta)
	_move_ships(delta)

# ---------------------------------------------------------------- the network

## Re-reads the roads, railways and shipments now (normally every 2 s).
func _sync() -> void:
	_sync_network()
	_sync_ships()

func _sync_network() -> void:
	var graph := {"road": {}, "rail": {}}
	var count := {"road": 0, "rail": 0}
	# Buildings that are not part of a town but stand in a hex a road crosses (a mine on a deposit, a bunker): a vehicle
	# would drive through them, so a link that passes one carries no traffic.
	_solid = {}
	_road_obstacles.clear()
	for b in world.buildings:
		if b.dead: continue
		var p: Vector3 = b.root.position
		var clearance := maxf(float(b.footprint) * 0.5 + 1.5, 5.5) if world.is_district(b.key) else float(b.footprint) * 0.5 + Logistics.BUILDING_CLEARANCE
		for x in range(floori((p.x - clearance) / 16.0), floori((p.x + clearance) / 16.0) + 1):
			for z in range(floori((p.z - clearance) / 16.0), floori((p.z + clearance) / 16.0) + 1):
				_road_obstacles.get_or_add(Vector2i(x, z), []).append(Vector3(p.x, clearance * clearance, p.z))
		if b.dead or world.is_district(b.key):
			continue
		var hx: Vector2i = world.logistics.world_hex(b.root.position)
		if not _solid.has(hx): _solid[hx] = []
		_solid[hx].append([b.root.position, float(b.footprint) * 0.5 + Logistics.BUILDING_CLEARANCE])
	for key in world.logistics.edges:
		var e: Dictionary = world.logistics.edges[key]
		var halves: Array = e.get("half", [e.hp, e.hp])
		if e.hp <= 0.0 or halves[0] <= 0.0 or halves[1] <= 0.0:
			continue
		if _is_town(e.a) and _is_town(e.b):
			continue  # inside a city the link runs through its buildings: no through traffic
		if _blocked(e.a, e.b):
			continue  # a building stands on the road
		var g: Dictionary = graph[e.kind]
		if not g.has(e.a): g[e.a] = []
		if not g.has(e.b): g[e.b] = []
		if not e.b in g[e.a]: g[e.a].append(e.b)
		if not e.a in g[e.b]: g[e.b].append(e.a)
		count[e.kind] += 1
	_graph = graph
	_edge_count = count
	# A vehicle whose road was cut, or whose body overlaps a building, or that is stuck, stops being drawn.
	var kept: Array = []
	for c in _fleet:
		if _route_intact(c) and not _body_inside_building(c) and float(c.get("total_stuck", 0.0)) < STUCK_DESPAWN and not c.get("stranded", false):
			kept.append(c)
		else:
			_layout_dirty = true
	_fleet = kept

func _point_inside_building(p: Vector3, kind: String) -> bool:
	if kind == "road":
		var bucket = _road_obstacles.get(Vector2i(floori(p.x / 16.0), floori(p.z / 16.0)))
		if bucket != null:
			for circle: Vector3 in bucket:
				if Vector2(p.x - circle.x, p.z - circle.z).length_squared() < circle.y: return true
		return false
	var hx: Vector2i = world.logistics.world_hex(p)
	for d in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, 1)]:
		var cell: Vector2i = hx + d
		for item in _solid.get(cell, []):
			var at: Vector3 = item[0]
			if Vector2(p.x - at.x, p.z - at.z).length() < float(item[1]):
				return true

	return false

func _body_inside_building(c: Dictionary) -> bool:
	var kind: String = str(c.get("kind", "road"))
	for body in c.get("bodies", []):
		var p: Vector3 = body.get("at", Vector3.INF)
		if p == Vector3.INF:
			continue
		if _point_inside_building(p, kind):
			return true
	return false

func _route_intact(c: Dictionary) -> bool:
	var g: Dictionary = _graph[c.kind]
	var hexes: Array = c.hexes
	for i in range(1, hexes.size()):
		if not g.has(hexes[i - 1]) or not hexes[i] in g[hexes[i - 1]]:
			return false
	# A building put up on the way since the trip began: the vehicle would drive
	# into it (and the ones behind would queue there for ever).
	for i in range(1, hexes.size() - 1):
		if _is_town(hexes[i]):
			return false
	# If a district was placed on either endpoint after the trip started, retire
	# old tracks that ran straight to the hex centre instead of stopping at _stop_at.
	if c.kind == "road" and c.path.size() >= 2:
		var start_h: Vector2i = hexes[0]
		if _is_town(start_h):
			var sc := _centre(start_h)
			if Vector2(c.path[0].x - sc.x, c.path[0].z - sc.z).length() < _stop_at(start_h) - 0.5:
				return false
		var end_h: Vector2i = hexes[hexes.size() - 1]
		if _is_town(end_h):
			var ec := _centre(end_h)
			var last_pt: Vector3 = c.path[c.path.size() - 1]
			if Vector2(last_pt.x - ec.x, last_pt.z - ec.z).length() < _stop_at(end_h) - 0.5:
				return false
	return true

func _populate(delta: float) -> void:
	_spawn_timer -= delta
	if _spawn_timer > 0.0:
		return
	_spawn_timer = 0.6
	var roads: int = mini(MAX_ROAD, ceili(_edge_count.road * PER_EDGE))
	var trains: int = mini(MAX_TRAINS, ceili(_edge_count.rail / 5.0))
	var have := {"road": 0, "rail": 0}
	for c in _fleet:
		have[c.kind] += 1
	for kind in ["rail", "road"]:
		var want: int = trains if kind == "rail" else roads
		if have[kind] < want:
			var c := _new_vehicle(kind)
			if not c.is_empty():
				_fleet.append(c)
				_layout_dirty = true
			return
		if have[kind] > want:
			for i in range(_fleet.size() - 1, -1, -1):
				if _fleet[i].kind == kind and _fleet[i].wait > 0.0:
					_fleet.remove_at(i)  # leaves while parked, never mid-road
					_layout_dirty = true
					return

func _is_town(h: Vector2i) -> bool:
	var d = world.district_hex.get(h)
	return d != null and not d.dead

## Whether a building that is not a town district stands on (or overlaps) the straight link between two hex centres.
func _blocked(a: Vector2i, b: Vector2i) -> bool:
	var pa: Vector3 = world.logistics.hex_center(a)
	var pb: Vector3 = world.logistics.hex_center(b)
	var seen := {}
	for base in [a, b]:
		for d in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, 1)]:
			var h: Vector2i = base + d
			if seen.has(h):
				continue
			seen[h] = true
			for item in _solid.get(h, []):
				var at: Vector3 = item[0]
				if Logistics.link_hits(pa, pb, at, float(item[1]) + LANE):
					return true
	return false

## How far from a town's centre a trip ends: the street at the edge of its buildings, which for a big
## building (a city centre is 19 m across) lies further out than STOP.
func _stop_at(h: Vector2i) -> float:
	var d = world.district_hex.get(h)
	if d == null or d.dead:
		return STOP
	return maxf(STOP, float(d.footprint) * 0.5 + 2.5)

## Hexes of a trip from `from`: to a town (or the end of a line) 2-14 links away.
func _trip(kind: String, from: Vector2i, avoid: Variant) -> Array:
	var g: Dictionary = _graph[kind]
	if not g.has(from):
		return []
	var prev := {from: from}
	var dist := {from: 0}
	var queue: Array = [from]
	# Out of a town the only way is back along the street it came in by.
	var exits: Array = [avoid] if avoid != null and _is_town(from) and avoid in g[from] else g[from]
	var ends: Array = []
	var any: Array = []
	while not queue.is_empty():
		var h: Vector2i = queue.pop_front()
		if dist[h] >= 14:
			continue
		for n in (exits if h == from else g[h]):
			if dist.has(n):
				continue
			dist[n] = dist[h] + 1
			prev[n] = h
			if _is_town(n):
				ends.append(n)  # a trip never drives through a town
				continue
			queue.append(n)
			if dist[n] >= 2:
				any.append(n)
				if g[n].size() == 1:
					ends.append(n)
	var pool: Array = ends if not ends.is_empty() else any
	if pool.is_empty():
		# A single link: shuttle across it.
		return [from, exits[_rng.randi() % exits.size()]] if not exits.is_empty() else []
	# Out in the country, prefer not to turn straight back the way it came.
	if not _is_town(from):
		var ahead: Array = pool.filter(func(h): return avoid == null or _first_step(prev, from, h) != avoid)
		if not ahead.is_empty() and _rng.randf() < 0.8:
			pool = ahead
	var goal: Vector2i = pool[_rng.randi() % pool.size()]
	var hexes: Array = [goal]
	while hexes[0] != from:
		hexes.push_front(prev[hexes[0]])
	return hexes

func _first_step(prev: Dictionary, from: Vector2i, goal: Vector2i) -> Vector2i:
	var h := goal
	while prev[h] != from:
		h = prev[h]
	return h

func _centre(h: Vector2i) -> Vector3:
	var c: Vector3 = world.logistics.hex_center(h)
	c.y = 0.0
	return c

# The track of a trip: from the edge of one town (or a junction) to the edge
# of the next, rounded at every bend, then offset to the right-hand lane.
# `came` is the hex before the first one, so a trip that sets off from a
# junction in the country continues the bend it was on.
func _track(kind: String, hexes: Array, came: Variant) -> PackedVector3Array:
	var rail := kind == "rail"
	var pts := PackedVector3Array()
	var n := hexes.size()
	for i in range(n):
		var c := _centre(hexes[i])
		var before: Variant = hexes[i - 1] if i > 0 else came
		var d_in: Vector3 = (c - _centre(before)).normalized() if before != null else Vector3.ZERO
		var d_out: Vector3 = (_centre(hexes[i + 1]) - c).normalized() if i < n - 1 else Vector3.ZERO
		var town := _is_town(hexes[i])
		if i == 0 and (town or d_in == Vector3.ZERO):
			pts.append(c + d_out * (_stop_at(hexes[i]) if town else 0.0))
		elif i == 0 and d_in.dot(d_out) < -0.9:
			# Turning back where it stopped (the end of a line): the U-turn does
			# that; the track starts out along the other lane, with no loop
			# forward into the lane it arrived by.
			pts.append(c)
		elif d_out == Vector3.ZERO:
			pts.append(c - d_in * (_stop_at(hexes[i]) if town else 0.0))
		elif d_in.dot(d_out) > 0.98:
			pts.append(c)
		else:
			var r := 6.0 if rail else 4.5
			_bezier(pts, c - d_in * r, c, c + d_out * r, 5)
	if rail:
		# Beside a road the railway is laid to one side (logistics.rail_offset).
		for i in range(pts.size()):
			var k: int = clampi(int(round(float(i) / maxf(pts.size() - 1, 1) * (n - 1))), 0, n - 1)
			var shift := Vector3.ZERO
			var count := 0
			for j in [k - 1, k]:
				if j >= 0 and j + 1 < n:
					shift += world.logistics.rail_offset(hexes[j], hexes[j + 1])
					count += 1
			if count > 0:
				pts[i] += shift / count
		return pts
	var lane := PackedVector3Array()
	lane.resize(pts.size())
	for i in range(pts.size()):
		var a: Vector3 = pts[maxi(i - 1, 0)]
		var b: Vector3 = pts[mini(i + 1, pts.size() - 1)]
		var t := Vector3(b.x - a.x, 0, b.z - a.z)
		lane[i] = pts[i] + (_right(t.normalized()) * LANE if t.length() > 0.001 else Vector3.ZERO)
	return lane

func _right(d: Vector3) -> Vector3:
	return Vector3(-d.z, 0, d.x)

func _bezier(pts: PackedVector3Array, a: Vector3, ctrl: Vector3, b: Vector3, steps: int) -> void:
	for k in range(steps + 1):
		var t := float(k) / steps
		pts.append(a * (1 - t) * (1 - t) + ctrl * 2.0 * (1 - t) * t + b * t * t)

func _lengths(path: PackedVector3Array) -> PackedFloat32Array:
	var cum := PackedFloat32Array()
	cum.resize(path.size())
	var total := 0.0
	for i in range(path.size()):
		if i > 0:
			total += Vector2(path[i].x - path[i - 1].x, path[i].z - path[i - 1].z).length()
		cum[i] = total
	return cum

# ---------------------------------------------------------------- vehicles

func _new_vehicle(kind: String) -> Dictionary:
	var g: Dictionary = _graph[kind]
	if g.is_empty():
		return {}
	var nodes: Array = g.keys()
	var towns: Array = nodes.filter(func(h): return _is_town(h))
	for attempt in range(4):
		var pool: Array = towns if (attempt == 0 and not towns.is_empty()) else nodes
		var from: Vector2i = pool[_rng.randi() % pool.size()]
		var hexes := _trip(kind, from, null)
		if hexes.size() < 2:
			continue
		var c := {"kind": kind, "s": 0.0, "v": 0.0, "wait": _rng.randf_range(0.0, 1.5), "yaw": 0.0, "brake": false, "tick": _rng.randi() % 6}
		if kind == "rail":
			var line: float = _lengths(_track("rail", hexes, null))[-1]
			_make_train(c, line - 3.0)  # no longer than the line it runs on
		else:
			_make_road_vehicle(c)
		_set_trip(c, hexes, null, 0.0)
		c.yaw = _yaw_at(c, c.s)
		var at := _point_at(c, 0.0)
		if _point_inside_building(at, kind):
			continue
		var crowded := false
		for o in _fleet:
			if o.kind == kind and o.bodies[0].has("at") and Vector2(o.bodies[0].at.x - at.x, o.bodies[0].at.z - at.z).length() < 6.0:
				crowded = true
				break
		if not crowded:
			return c
	return {}

func _set_trip(c: Dictionary, hexes: Array, came: Variant, lead_in: float) -> void:
	c.hexes = hexes
	c.path = _track(c.kind, hexes, came)
	c.cum = _lengths(c.path)
	c.s = lead_in
	c.total = c.cum[c.cum.size() - 1]

## At the end of a trip: the next one from here. A road vehicle drives on from
## where it stands; a train keeps its wagons on the track behind it, and at a
## terminus reverses, the last wagon now leading.
func _next_trip(c: Dictionary) -> void:
	var here: Vector2i = c.hexes[c.hexes.size() - 1]
	var came: Vector2i = c.hexes[c.hexes.size() - 2]
	var hexes := _trip(c.kind, here, came)
	if hexes.size() < 2:
		c.stranded = true
		return
	var stand: Vector3 = _point_at(c, c.s)
	var heading := Vector3(sin(c.yaw), 0, cos(c.yaw))
	if c.kind == "road":
		var track := _track("road", hexes, came)
		if hexes[1] == came:
			# Turning round: a tight U-turn across to the other lane.
			var left := -_right(heading)
			track.insert(0, stand + heading * 1.6 + left * LANE * 1.1)
			track.insert(0, stand + heading * 0.8 + left * LANE * 0.2)
		else:
			track = _ahead_of(track, stand, heading)
		track.insert(0, stand)
		c.hexes = hexes
		c.path = track
		c.cum = _lengths(track)
		c.s = 0.0
		c.total = c.cum[c.cum.size() - 1]
		return
	var consist: float = c.bodies[c.bodies.size() - 1].offset + c.bodies[c.bodies.size() - 1].length * 0.5 + 1.0
	var tail := _slice(c, c.s - consist, c.s)          # track under the train, rear to front
	var track := _track("rail", hexes, came)
	if hexes[1] == came:
		# Reversing out of a terminus: the rear of the train leads away.
		tail.reverse()
		var cum := _lengths(track)
		var rest := PackedVector3Array()
		for i in range(track.size()):
			if cum[i] > consist + 2.0:
				rest.append(track[i])
		tail.append_array(rest)
		c.bodies.reverse()
		var at := 0.0
		for b in c.bodies:
			b.offset = at + b.length * 0.5
			at += b.length + 0.6
		c.hexes = hexes
		c.path = tail
		c.cum = _lengths(tail)
		c.s = consist
		c.total = c.cum[c.cum.size() - 1]
		return
	var behind: float = _lengths(tail)[tail.size() - 1]
	tail.append_array(_ahead_of(track, stand, heading))
	c.hexes = hexes
	c.path = tail
	c.cum = _lengths(tail)
	c.s = behind
	c.total = c.cum[c.cum.size() - 1]

# A new trip's track can begin a few metres behind where the vehicle stopped
# (the start of a bend): drop those points so it never backs up.
func _ahead_of(track: PackedVector3Array, stand: Vector3, heading: Vector3) -> PackedVector3Array:
	while track.size() > 2:
		var rel := track[0] - stand
		if Vector2(rel.x, rel.z).length() < 9.0 and rel.x * heading.x + rel.z * heading.z < 0.3:
			track.remove_at(0)
		else:
			break
	return track

# Points of the current track between distances a and b (clamped).
func _slice(c: Dictionary, a: float, b: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.append(_point_at(c, maxf(a, 0.0)))
	for i in range(c.path.size()):
		if c.cum[i] > a and c.cum[i] < b:
			out.append(c.path[i])
	out.append(_point_at(c, b))
	return out

func _point_at(c: Dictionary, s: float) -> Vector3:
	var cum: PackedFloat32Array = c.cum
	var path: PackedVector3Array = c.path
	if s <= 0.0:
		var d0 := (path[1] - path[0]) if path.size() > 1 else Vector3.ZERO
		return path[0] + d0.normalized() * s if d0.length() > 0.001 else path[0]
	var i := cum.bsearch(s)
	if i >= path.size():
		return path[path.size() - 1]
	var span: float = cum[i] - cum[i - 1]
	return path[i - 1].lerp(path[i], (s - cum[i - 1]) / span if span > 0.0001 else 1.0)

func _yaw_at(c: Dictionary, s: float) -> float:
	var a := _point_at(c, s - 1.2)
	var b := _point_at(c, s + 1.2)
	return atan2(b.x - a.x, b.z - a.z) if Vector2(b.x - a.x, b.z - a.z).length() > 0.01 else c.yaw

func _drive(c: Dictionary, delta: float) -> void:
	if c.wait > 0.0:
		c.tick += 1
		c.wait -= delta
		c.v = 0.0
		c.brake = true
		if c.wait <= 0.0 and c.total - c.s < 1.0:
			# Only at the end of a trip: a new vehicle's first pause is at the
			# start of its trip, and it must drive that trip, not set off from
			# the far end of it (it used to cut across the fields to get there).
			_next_trip(c)
		return
	var remain: float = c.total - c.s
	c.tick += 1
	if c.tick % 6 == 0 or not c.has("limit"):
		# Looking ahead (a few times a second is plenty): bends and climbs.
		var here := _yaw_at(c, c.s)
		var bend := absf(wrapf(_yaw_at(c, c.s + 9.0) - here, -PI, PI)) + absf(wrapf(_yaw_at(c, c.s + 18.0) - here, -PI, PI)) * 0.5
		var limit: float = lerpf(c.vmax, c.vmax * 0.32, clampf(bend / 1.3, 0.0, 1.0))
		var ahead := _point_at(c, c.s + 6.0)
		var now := _point_at(c, c.s)
		var climb: float = (world.height_at(ahead.x, ahead.z) - world.height_at(now.x, now.z)) / 6.0
		c.limit = limit * clampf(1.0 - maxf(climb, 0.0) * c.heavy * 3.0, 0.45, 1.0)
	if c.tick % 2 == 0 or not c.has("gap") or remain < 24.0 or float(c.get("gap", INF)) < 14.0:
		c.gap = _gap_ahead(c, c.bodies[0].get("at", _point_at(c, c.s)))
	# A vehicle that stalls mid-road longer than STUCK_DESPAWN seconds despawns cleanly instead of piling up or driving through others.
	if float(c.v) < 0.35 and remain > 0.35:
		c.total_stuck = float(c.get("total_stuck", 0.0)) + delta
		if float(c.total_stuck) >= STUCK_DESPAWN:
			c.stranded = true
			return
	elif float(c.v) >= 1.5:
		c.total_stuck = 0.0
	var target: float = c.limit
	# Brake to a stop at the end of the trip.
	target = minf(target, sqrt(2.0 * c.decel * 0.6 * maxf(remain - 0.2, 0.0)))
	# Keep a distance behind whatever is in front in the same lane or merging ahead.
	if c.gap < INF:
		target = minf(target, sqrt(2.0 * c.decel * 0.5 * maxf(c.gap - c.keep, 0.0)))
	var rate: float = c.accel if target > c.v else (c.decel * 2.2 if c.gap < c.keep * 0.6 else c.decel)
	var before: float = c.v
	c.v = move_toward(c.v, target, rate * delta)
	c.brake = c.v < before - 0.01 * delta or c.v < 0.2
	c.s += c.v * delta
	if remain < 0.35 and c.v < 0.25:
		c.v = 0.0
		c.wait = _rng.randf_range(3.0, 8.0) if c.kind == "road" else _rng.randf_range(6.0, 12.0)

func _gap_ahead(c: Dictionary, at: Vector3) -> float:
	var fwd := Vector3(sin(c.yaw), 0, cos(c.yaw))
	var right := _right(fwd)
	var best := INF
	for o in _fleet:
		if is_same(o, c) or o.kind != c.kind:
			continue
		var lead_p: Vector3 = o.bodies[0].get("at", Vector3.INF)
		if lead_p != Vector3.INF and (absf(lead_p.x - at.x) > 35.0 or absf(lead_p.z - at.z) > 35.0):
			continue
		var ofwd := Vector3(sin(o.yaw), 0, cos(o.yaw))
		if ofwd.dot(fwd) < 0.2:
			continue  # oncoming or crossing: the other lane
		for b in o.bodies:
			var p: Vector3 = b.get("at", Vector3.INF)
			if p == Vector3.INF:
				continue
			var rel := p - at
			var along := rel.x * fwd.x + rel.z * fwd.z
			if along <= 0.0 and along > -0.5 and _fleet.find(o) < _fleet.find(c):
				along = 0.01   # dead level with another: the older one goes first
			if along <= 0.0 or along > 28.0:
				continue
			var lateral_reach := 2.4 if along < 12.0 and ofwd.dot(fwd) > 0.35 else 1.3
			if absf(rel.x * right.x + rel.z * right.z) > lateral_reach:
				continue
			best = minf(best, along - b.length * 0.5 - c.bodies[0].length * 0.5)
	return best

# ---------------------------------------------------------------- models
# A model is a list of parts, [shape, transform in the body's frame (+Z
# forward, ground at y 0), colour, surface], baked once into one mesh per
# model with three surfaces: paint, glass and lamps. Paint marked LIVERY takes
# each vehicle's own colour, and tail lamps glow brighter while it brakes
# (both per instance, in INSTANCE_CUSTOM).

const LIVERY := Color(1, 1, 1, 1)

var _models := {}           # model name -> {mm: MultiMesh, count}
var _paint_shader: Shader
var _lamp_shader: Shader
var _beam_shader: Shader

func _part(parts: Array, shape: String, size: Vector3, at: Vector3, colour: Color, surface := "paint", yaw := 0.0, taper := Vector3.ONE) -> void:
	var basis := Basis(Vector3.UP, yaw) * Basis.from_scale(size)
	if shape == "wheel":
		basis = Basis(Vector3(0, 0, 1), PI * 0.5) * Basis.from_scale(size)  # axle across the vehicle
	elif shape == "barrel":
		basis = Basis(Vector3(1, 0, 0), PI * 0.5) * Basis.from_scale(size)  # lying along the vehicle
	if colour != LIVERY and colour.a >= 0.999:
		colour.a = 0.0  # a fixed colour, not the vehicle's paint
	parts.append([shape, Transform3D(basis, at), colour, surface, taper])

func _wheels(parts: Array, zs: Array, track: float, r: float, width := 0.28) -> void:
	for z in zs:
		for x in [-track, track]:
			_part(parts, "wheel", Vector3(r * 2.0, width, r * 2.0), Vector3(x, r, z), Color("1b1d20"))

func _lamps(parts: Array, front: float, back: float, half: float, y: float) -> void:
	for x in [-half, half]:
		_part(parts, "box", Vector3(0.28, 0.14, 0.05), Vector3(x, y, front), Color("fff3d6"), "lamp")
		_part(parts, "box", Vector3(0.26, 0.12, 0.05), Vector3(x, y, back), Color(0.9, 0.08, 0.06, 0.995), "lamp")

# The model called `name`, made by `build` the first time it is needed.
func _model(name: String, build: Callable) -> String:
	if _models.has(name):
		return name
	var parts: Array = []
	build.call(parts)
	var mesh := ArrayMesh.new()
	var shapes := {"box": BoxMesh.new(), "wheel": _cylinder(10), "barrel": _cylinder(14), "round": _cylinder(14)}
	for surface in ["paint", "glass", "lamp"]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var any := false
		for part in parts:
			if part[3] != surface:
				continue
			any = true
			if part[0] == "taper":
				_taper(st, part[1], part[2], part[4])
				continue
			var arrays: Array = shapes[part[0]].get_mesh_arrays()
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var xf: Transform3D = part[1]
			var nb := xf.basis.inverse().transposed()
			st.set_color(part[2])
			for i in arrays[Mesh.ARRAY_INDEX]:
				st.set_normal((nb * normals[i]).normalized())
				st.add_vertex(xf * verts[i])
		if not any:
			continue
		var mat := ShaderMaterial.new()
		mat.shader = _lamp_shader if surface == "lamp" else _paint_shader
		if surface == "glass":
			mat.set_shader_parameter("rough", 0.08)
			mat.set_shader_parameter("metal", 0.6)
		st.set_material(mat)
		mesh = st.commit(mesh)
	_beam(mesh, parts)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	var inst := MultiMeshInstance3D.new()
	inst.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	inst.multimesh = mm
	add_child(inst)
	_models[name] = {"mm": mm, "count": 0, "mesh": mesh}
	return name

# The pool of light before the foremost pair of lamps (none on a wagon or a ship without lamps).
func _beam(mesh: ArrayMesh, parts: Array) -> void:
	var front := -INF
	for part in parts:
		if part[3] == "lamp":
			front = maxf(front, part[1].origin.z)
	if front <= 0.0:
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for corner in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
		st.set_color(Color(corner.x, corner.y, 0))
		st.add_vertex(Vector3((corner.x - 0.5) * 5.4, 0.16, front + corner.y * 9.0))
	var mat := ShaderMaterial.new()
	mat.shader = _beam_shader
	st.set_material(mat)
	st.commit(mesh)

# A block whose top face is narrower and shorter than its base (shape
# [top width, top length, top shift along z], as fractions): sloped
# windscreens, bonnets and roofs instead of boxes. Flat-shaded.
func _taper(st: SurfaceTool, xf: Transform3D, colour: Color, shape: Vector3) -> void:
	var b := [Vector3(-0.5, -0.5, -0.5), Vector3(0.5, -0.5, -0.5), Vector3(0.5, -0.5, 0.5), Vector3(-0.5, -0.5, 0.5)]
	var t := []
	for c in b:
		t.append(Vector3(c.x * shape.x, 0.5, c.z * shape.y + shape.z))
	var q := [[b[0], b[1], b[2], b[3]], [t[3], t[2], t[1], t[0]], [b[3], b[2], t[2], t[3]], [b[1], b[0], t[0], t[1]], [b[2], b[1], t[1], t[2]], [b[0], b[3], t[3], t[0]]]
	st.set_color(colour)
	for face in q:
		var v := [xf * face[0], xf * face[1], xf * face[2], xf * face[3]]
		var n: Vector3 = (v[1] - v[0]).cross(v[2] - v[0]).normalized()
		if n.length() < 0.5:
			n = (v[2] - v[0]).cross(v[3] - v[0]).normalized()
		for i in [0, 2, 1, 0, 3, 2]:
			st.set_normal(n)   # (it was turned inward: every car and lorry was lit inside out, black from above by moonlight)
			st.add_vertex(v[i])

func _cylinder(sides: int) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = 0.5
	m.bottom_radius = 0.5
	m.height = 1.0
	m.radial_segments = sides
	m.rings = 1
	return m

func _car_parts(parts: Array) -> void:
	# A saloon: rounded-off body, bonnet sloping to the nose, a glasshouse
	# with raked windscreen and rear window, the roof in body colour.
	_part(parts, "taper", Vector3(1.6, 0.42, 3.8), Vector3(0, 0.5, 0), LIVERY, "paint", 0.0, Vector3(0.97, 0.95, 0.0))
	_part(parts, "taper", Vector3(1.56, 0.18, 1.2), Vector3(0, 0.8, 1.2), LIVERY, "paint", 0.0, Vector3(0.94, 0.8, -0.1))
	_part(parts, "taper", Vector3(1.5, 0.46, 2.1), Vector3(0, 0.94, -0.35), Color("1c262e"), "glass", 0.0, Vector3(0.84, 0.56, -0.06))
	_part(parts, "taper", Vector3(1.28, 0.06, 1.2), Vector3(0, 1.2, -0.42), LIVERY, "paint", 0.0, Vector3(0.95, 0.92, 0.0))
	_part(parts, "box", Vector3(1.62, 0.2, 0.14), Vector3(0, 0.36, 1.86), Color("2a2c2f"))
	_part(parts, "box", Vector3(1.62, 0.2, 0.14), Vector3(0, 0.36, -1.86), Color("2a2c2f"))
	for side in [-1.0, 1.0]:
		_part(parts, "box", Vector3(0.14, 0.08, 0.22), Vector3(side * 0.82, 0.98, 0.52), Color("1c1e20"))  # mirrors
	_wheels(parts, [1.15, -1.15], 0.66, 0.3, 0.22)
	_lamps(parts, 1.83, -1.83, 0.5, 0.62)

## The saloon on its own, for the streets of the towns (town.gd).
func car_mesh() -> Mesh:
	return _models[_model("car", _car_parts)].mesh

func _make_road_vehicle(c: Dictionary) -> void:
	var roll := _rng.randf()
	var body := {"lift": 0.1, "offset": 0.0}
	if roll < 0.58:
		body.model = _model("car", _car_parts)
		body.tint = Color(CAR_PAINT[_rng.randi() % CAR_PAINT.size()])
		body.length = 3.6
		c.merge({"vmax": _rng.randf_range(8.5, 11.0), "accel": 2.6, "decel": 5.0, "keep": 2.2, "heavy": 0.2})
	elif roll < 0.9:
		var tank := _rng.randf() < 0.3
		var box := Color(LORRY_BOX[_rng.randi() % LORRY_BOX.size()])
		body.model = _model("tanker" if tank else "lorry-" + box.to_html(false), func(parts):
			_part(parts, "box", Vector3(1.66, 0.3, 6.2), Vector3(0, 0.62, 0), Color("25282b"))
			_part(parts, "taper", Vector3(1.76, 1.4, 1.6), Vector3(0, 1.32, 2.3), LIVERY, "paint", 0.0, Vector3(0.96, 0.8, -0.1))
			_part(parts, "taper", Vector3(1.64, 0.55, 0.12), Vector3(0, 1.72, 3.0), Color("1c262e"), "glass", 0.0, Vector3(0.96, 1.0, -0.9))
			_part(parts, "box", Vector3(1.6, 0.22, 0.12), Vector3(0, 0.62, 3.14), Color("3a3d42"))  # grille and bumper
			if tank:
				_part(parts, "barrel", Vector3(1.6, 4.1, 1.6), Vector3(0, 1.62, -0.9), Color("c9ccd0"))
			else:
				_part(parts, "box", Vector3(1.76, 1.75, 4.3), Vector3(0, 1.72, -0.85), box)
			_wheels(parts, [2.2, -1.2, -2.3], 0.72, 0.4, 0.3)
			_lamps(parts, 3.08, -3.02, 0.62, 0.75))
		body.tint = Color(["d8d8d2", "2d4f7c", "8f2b22", "39513b", "c4a24a"][_rng.randi() % 5])
		body.length = 6.4
		c.merge({"vmax": _rng.randf_range(6.5, 8.0), "accel": 1.4, "decel": 3.5, "keep": 3.0, "heavy": 1.0})
	else:
		body.model = _model("bus", func(parts):
			_part(parts, "box", Vector3(1.8, 1.9, 8.0), Vector3(0, 1.4, 0), LIVERY)
			_part(parts, "box", Vector3(1.84, 0.7, 7.2), Vector3(0, 1.75, -0.2), Color("1c262e"), "glass")
			_part(parts, "box", Vector3(1.6, 0.9, 0.08), Vector3(0, 1.65, 4.0), Color("1c262e"), "glass")
			_part(parts, "box", Vector3(1.7, 0.08, 7.6), Vector3(0, 2.38, 0), Color("e9e7e0"))
			_wheels(parts, [2.6, -2.5], 0.76, 0.45, 0.32)
			_lamps(parts, 4.02, -4.02, 0.66, 0.8))
		body.tint = Color(["d9a520", "b8342b", "2f6e8e"][_rng.randi() % 3])
		body.length = 8.0
		c.merge({"vmax": _rng.randf_range(6.5, 7.5), "accel": 1.2, "decel": 3.2, "keep": 3.2, "heavy": 0.8})
	c.bodies = [body]

func _make_train(c: Dictionary, room: float) -> void:
	var bodies: Array = []
	# The locomotive: long bonnet, cab, roof, a painted band, bogies.
	bodies.append({"length": 7.6, "tint": Color(["9c2a22", "1f4f7a", "2d5a3a", "d59b28"][_rng.randi() % 4]), "model": _model("locomotive", func(parts):
		_part(parts, "box", Vector3(2.0, 0.35, 7.6), Vector3(0, 0.95, 0), Color("22252a"))
		_part(parts, "box", Vector3(1.8, 1.55, 5.2), Vector3(0, 1.9, -1.0), LIVERY)
		_part(parts, "taper", Vector3(2.0, 2.05, 2.0), Vector3(0, 2.15, 2.6), LIVERY, "paint", 0.0, Vector3(0.94, 0.75, -0.12))
		_part(parts, "box", Vector3(1.8, 0.62, 0.08), Vector3(0, 2.62, 3.61), Color("1c262e"), "glass")
		_part(parts, "box", Vector3(2.04, 0.5, 1.3), Vector3(0, 2.62, 2.6), Color("1c262e"), "glass")
		_part(parts, "box", Vector3(1.7, 0.12, 6.8), Vector3(0, 2.72, -0.3), Color("3a3d42"))
		_part(parts, "box", Vector3(1.84, 0.12, 5.3), Vector3(0, 1.45, -1.0), Color("e8d9a8"))
		_bogies(parts, 2.5)
		_lamps(parts, 3.82, -3.82, 0.6, 1.25))})
	var first := _rng.randi() % 3
	var fit := clampi(int((room - 7.6) / 6.6), 0, 3)
	for w in range(_rng.randi_range(mini(2, fit), fit)):
		var kind := (first + w) % 3
		var pick := _rng.randi() % 3
		var name: String = ["containers", "tank-wagon", "van"][kind] + str(pick)
		bodies.append({"length": 6.0, "tint": LIVERY, "model": _model(name, func(parts):
			_part(parts, "box", Vector3(2.0, 0.3, 6.0), Vector3(0, 0.95, 0), Color("2b2e33"))
			match kind:
				0:
					_part(parts, "box", Vector3(1.9, 1.9, 2.8), Vector3(0, 2.05, 1.5), Color(LORRY_BOX[pick]))
					_part(parts, "box", Vector3(1.9, 1.9, 2.8), Vector3(0, 2.05, -1.5), Color(LORRY_BOX[pick + 3]))
				1:
					_part(parts, "barrel", Vector3(1.9, 5.4, 1.9), Vector3(0, 2.05, 0), Color(["2a2a2a", "c9ccd0", "7a3b2a"][pick]))
				_:
					_part(parts, "box", Vector3(2.0, 2.1, 5.8), Vector3(0, 2.15, 0), Color(["6e3b2a", "5b6168", "4a5a3a"][pick]))
					_part(parts, "box", Vector3(1.7, 0.1, 5.8), Vector3(0, 3.25, 0), Color("4a4d52"))
			_bogies(parts, 2.0))})
	var at := 0.0
	for b in bodies:
		b.offset = at + b.length * 0.5
		b.lift = 0.2
		at += b.length + 0.6
	c.bodies = bodies
	c.merge({"vmax": _rng.randf_range(9.0, 11.5), "accel": 0.7, "decel": 1.6, "keep": 6.0, "heavy": 0.5})

func _bogies(parts: Array, z: float) -> void:
	for side in [z, -z]:
		_part(parts, "box", Vector3(1.6, 0.4, 2.0), Vector3(0, 0.5, side), Color("1a1c1f"))
		for dz in [-0.6, 0.6]:
			for x in [-0.55, 0.55]:
				_part(parts, "wheel", Vector3(0.7, 0.12, 0.7), Vector3(x, 0.35, side + dz), Color("3b3d40"))

# ---------------------------------------------------------------- drawing

# Gives every vehicle body a slot in its model's MultiMesh (after vehicles
# come or go).
func _layout() -> void:
	_layout_dirty = false
	for name in _models:
		_models[name].count = 0
	for c in _fleet:
		for b in c.bodies:
			b.slot = _models[b.model].count
			_models[b.model].count += 1
	for name in _models:
		var m: Dictionary = _models[name]
		m.mm.instance_count = m.count
		var buf := PackedFloat32Array()
		buf.resize(m.count * STRIDE)
		_buf[name] = buf

func _pose(delta: float) -> void:
	var eye: Vector3 = world.cam_focus
	var sight: float = world.cam_dist * 2.2 + 80.0
	for c in _fleet:
		c.yaw = lerp_angle(c.yaw, _yaw_at(c, c.s), 1.0 - exp(-26.0 * delta))   # as fast at any frame rate or game speed
		var lead_at: Vector3 = c.bodies[0].get("at", Vector3.ZERO)
		var far: bool = c.bodies[0].has("at") and Vector2(lead_at.x - eye.x, lead_at.z - eye.z).length() > sight
		for b in c.bodies:
			var s: float = c.s - float(b.offset)
			var at := _point_at(c, s)
			var yaw: float = c.yaw if c.kind == "road" else _yaw_at(c, s)
			var fwd := Vector3(sin(yaw), 0, cos(yaw))
			var half: float = b.length * 0.42
			var right := _right(fwd) * 0.7
			if c.tick % (10 if far else 3) == 0 or not b.has("g"):
				# The ground under the wheels (every third frame; rarely out of sight).
				if far:
					var g0 := _ground(at)
					b.g = [g0, g0, g0, g0]
				elif c.wait > 0.0 and b.has("g"):
					pass
				else:
					b.g = [_ground(at + fwd * half), _ground(at - fwd * half), _ground(at - right), _ground(at + right)]
			var g: Array = b.g
			at.y = (g[0] + g[1] + g[2] + g[3]) * 0.25 + float(b.lift)
			b.at = at
			var z := Vector3(fwd.x, (g[0] - g[1]) / (half * 2.0), fwd.z).normalized()
			var x_axis := Vector3(fwd.z, (g[2] - g[3]) / 1.4, -fwd.x).normalized()  # the body's +X side
			var y := z.cross(x_axis).normalized()
			x_axis = y.cross(z).normalized()
			var buf: PackedFloat32Array = _buf[b.model]
			var o: int = b.slot * STRIDE
			buf[o] = x_axis.x; buf[o + 1] = y.x; buf[o + 2] = z.x; buf[o + 3] = at.x
			buf[o + 4] = x_axis.y; buf[o + 5] = y.y; buf[o + 6] = z.y; buf[o + 7] = at.y
			buf[o + 8] = x_axis.z; buf[o + 9] = y.z; buf[o + 10] = z.z; buf[o + 11] = at.z
			var tint: Color = b.tint
			buf[o + 12] = tint.r; buf[o + 13] = tint.g; buf[o + 14] = tint.b
			buf[o + 15] = 1.0 if c.brake else 0.0
			_buf[b.model] = buf
	for name in _models:
		if _models[name].count > 0:
			_models[name].mm.buffer = _buf[name]

# The ground a wheel stands on: the terrain, or a district's paved floor.
func _ground(p: Vector3) -> float:
	var ground: float = world.height_at(p.x, p.z)
	var d = world.district_hex.get(world.logistics.world_hex(p))
	if d != null and not d.dead:
		var centre: Vector3 = d.root.position
		var f := clampf(Vector2(p.x - centre.x, p.z - centre.z).length() / world.logistics.radius, 0.0, 1.0)
		ground = maxf(lerpf(centre.y, ground, pow(f, 3.0)), ground + 0.03) + 0.05
	return ground

# ---------------------------------------------------------------- cargo ships
# Every open trade route has its freighter. While a cargo is on the way it
# sails out from your Commercial Port to the partner's coast and back, timed
# by the voyage; while the route waits for stock or money it lies moored off
# the port. She is a real unit (merchants.gd) and can be sunk; this file only
# steers her. Another sails a minute later. Rivals have theirs too.

## Freighters sail at a merchant ship's pace (SHIP_SPEED), easing out of port
## and slowing to berth, and lie alongside for a while at each end to load
## and unload. They sail while their route carries cargo and finish the
## voyage they are on; an idle route's ship lies moored off the port. The
## goods themselves arrive on the market's schedule (market.gd): the ships
## show the trade, they do not time it.
const SHIP_SPEED := 5.5      # m/s, cruising
const SHIP_ACCEL := 0.35     # m/s per second
const DWELL := 8.0           # seconds alongside at each end

func _move_ships(delta: float) -> void:
	for key in vehicles.keys():
		var v: Dictionary = vehicles[key]
		if v.unit.dead or not is_instance_valid(v.node):   # sunk: world.update_dead takes her down
			vehicles.erase(key)
			continue
		var route = world.merchants.lane(key)
		if route == null or world.disabled(v.unit):
			continue
		var path: PackedVector3Array = v.path
		var length: float = v.length
		var s: float = float(v.get("s", 0.0))
		var dir: float = float(v.get("dir", 1.0))
		var speed: float = float(v.get("speed", 0.0))
		var dwell: float = float(v.get("dwell", 0.0))
		var at_home: bool = s <= 0.5 and dir > 0.0
		if dwell > 0.0:
			v.dwell = dwell - delta
			speed = 0.0
		elif at_home and not route.busy:
			speed = 0.0  # nothing to carry: moored off the port
		else:
			var left: float = (length - s) if dir > 0.0 else s
			var target: float = minf(SHIP_SPEED, sqrt(2.0 * SHIP_ACCEL * maxf(left - 1.0, 0.0)) + 0.4)
			speed = move_toward(speed, target, SHIP_ACCEL * delta)
			s += dir * speed * delta
			if dir > 0.0 and s >= length:
				s = length
				dir = -1.0
				v.dwell = DWELL
			elif dir < 0.0 and s <= 0.0:
				s = 0.0
				dir = 1.0
				v.dwell = DWELL
		v.s = s
		v.dir = dir
		v.speed = speed
		var p: Vector3
		var ahead: Vector3
		if s <= 0.5 and speed == 0.0:
			# Moored off the port, each route at its own berth.
			var berth := int(v.berth)
			var out := (path[mini(3, path.size() - 1)] - path[0]).normalized()
			var side := Vector3(-out.z, 0, out.x)
			p = path[0] + out * 6.0 + side * (berth - 0.5) * 9.0
			ahead = p + out
		else:
			p = _along(path, v.cum, s)
			ahead = _along(path, v.cum, s + 4.0 * dir)
		p.y = v.node.position.y   # world.place_on_ground rides the swell
		var want := atan2(ahead.x - p.x, ahead.z - p.z)
		v.node.position = v.node.position.lerp(p, minf(1.0, delta * 6.0)) if v.node.position.distance_to(p) < 30.0 else p
		v.unit.heading = lerp_angle(float(v.unit.heading), want, minf(1.0, delta * 1.5))
		v.unit.moving = speed > 0.1
		if v.unit.dust: v.unit.dust.emitting = v.unit.moving

func _along(path: PackedVector3Array, cum: PackedFloat32Array, s: float) -> Vector3:
	s = clampf(s, 0.0, cum[cum.size() - 1])
	var i := cum.bsearch(s)
	if i <= 0:
		return path[0]
	if i >= path.size():
		return path[path.size() - 1]
	var span: float = cum[i] - cum[i - 1]
	return path[i - 1].lerp(path[i], (s - cum[i - 1]) / span if span > 0.0001 else 1.0)

func _sync_ships() -> void:
	if world.market == null or world.get("merchants") == null:
		return
	for key in vehicles.keys():
		if vehicles[key].unit.dead: vehicles.erase(key)
	var live := {}
	var berth := 0
	for l in world.merchants.lanes():   # (overland goods go by road or rail: the lorries and trains carry them)
		live[l.id] = true
		if l.owner == 0: berth += 1
		if vehicles.has(l.id) or l.until > world.game_time: continue
		var port = world.merchants.harbour(l.owner)
		if port == null: continue
		var target: Array = world.map.startPositions[l.nation]
		var path: PackedVector3Array = world.sea_lanes().route(port.root.position, Vector3(target[0], 0, target[1]))
		if path.size() >= 2: _add_ship(l, path, maxi(0, berth - 1))
	for key in vehicles.keys():
		if not live.has(key):
			world.merchants.retire(vehicles[key].unit)
			vehicles.erase(key)

func _add_ship(l: Dictionary, path: PackedVector3Array, berth: int) -> void:
	var unit: Dictionary = world.merchants.launch(l, path[0])
	var cum := _lengths(path)
	var v := {"node": unit.node, "unit": unit, "path": path, "cum": cum, "length": cum[cum.size() - 1], "kind": "ship", "berth": berth}
	var kept: Dictionary = world.merchants.kept(l.id)   # from a save
	if not kept.is_empty():
		v.s = clampf(float(kept.s), 0.0, v.length)
		v.dir = float(kept.dir)
		unit.hp = clampf(float(kept.hp), 1.0, unit.max_hp)
		unit.node.position = _along(path, cum, v.s)
	elif l.owner > 0:
		v.s = v.length * 0.3   # a rival's trade did not begin this minute
		unit.node.position = _along(path, cum, v.s)
	unit.node.reset_physics_interpolation()
	vehicles[l.id] = v

## A loaded game: every ship is made again, where the save says she was.
func fleet_anew() -> void:
	for v in vehicles.values():
		if is_instance_valid(v.node): world.merchants.retire(v.unit)
	vehicles.clear()
	refresh = 0.0

## The freighter's model (craft.gd builds her as it does every other ship).
func freighter_mesh(look: int) -> Mesh:
	var name := _model("freighter%d" % look, func(parts): _freighter(parts, look))
	if not _models[name].has("hull"):
		_hull_surface(_models[name].mesh, look)
		_models[name].hull = true
	return _models[name].mesh

# A real hull under the freighter: craft.gd lofts the warships' hulls (flared
# bow rising to a raked stem, transom stern, antifouling red below the
# waterline); here in merchant colours.
func _hull_surface(mesh: ArrayMesh, look: int) -> void:
	if world.craft == null:
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	world.craft.hull(st, 17.0, 4.3, 2.2, 1.3, 0.9)
	var mat: ShaderMaterial = world.craft.material_for(0, "ship").duplicate()
	var paint := Color(["1d2226", "20344a", "3a2a24"][look])
	mat.set_shader_parameter("paint", paint)
	mat.set_shader_parameter("dust_color", paint * 0.85)
	mat.set_shader_parameter("team", Color("d8d4c8"))
	st.set_material(mat)
	st.commit(mesh)

# A small coastal freighter, 17 m: a black hull with red boot-topping, a
# raked bow, containers on deck, the white bridge aft with its funnel.
func _freighter(parts: Array, look: int) -> void:
	# The hull itself is lofted by craft.gd (_hull_surface); these are the top-sides.
	var boxes := [Color("b8452e"), Color("2f5d8a"), Color("c98f2a"), Color("4f7a45"), Color("8c8f93"), Color("d9d4c5")]
	for row in range(3):
		for col in range(2):
			for tier in range(1 + (row + look) % 2):
				_part(parts, "box", Vector3(1.8, 1.25, 2.6), Vector3((col - 0.5) * 1.95, 2.9 + tier * 1.28, 3.2 - row * 2.75), boxes[(row * 2 + col + tier + look) % boxes.size()])
	_part(parts, "box", Vector3(3.8, 2.4, 3.2), Vector3(0, 3.4, -5.4), Color("e9e7e0"))     # accommodation
	_part(parts, "box", Vector3(4.2, 1.0, 2.2), Vector3(0, 5.1, -5.0), Color("e9e7e0"))     # bridge deck
	_part(parts, "box", Vector3(4.24, 0.42, 0.1), Vector3(0, 5.2, -3.9), Color("1c262e"), "glass")
	_part(parts, "round", Vector3(1.1, 2.2, 1.1), Vector3(0, 5.6, -6.6), Color("d4a52a"))  # funnel
	_part(parts, "round", Vector3(1.14, 0.45, 1.14), Vector3(0, 6.5, -6.6), Color("1d1f22"))
	_part(parts, "box", Vector3(0.12, 3.0, 0.12), Vector3(0, 7.0, -4.7), Color("c8c8c8"))  # radar mast
	_part(parts, "box", Vector3(1.4, 0.1, 0.25), Vector3(0, 8.3, -4.7), Color("c8c8c8"))
	_part(parts, "box", Vector3(0.14, 3.2, 0.14), Vector3(0, 3.8, 6.2), Color("c8c8c8"))  # foremast
	_part(parts, "box", Vector3(0.2, 0.2, 0.2), Vector3(0, 5.5, 6.2), Color("fff3d6"), "lamp")

## --capture-traffic: two towns joined to the capital by road and one by
## railway; after the traffic has run a while, views of the roads, a town
## roundabout and the railway (build/traffic-*.png). Prints what is moving.
static func capture(w: Node) -> void:
	for i in range(30):
		await w.get_tree().process_frame
	for key in w.economy.res:
		w.economy.res[key] = maxf(float(w.economy.res[key]), 1e5)
	var home: Vector2i = w.logistics.world_hex(w.start)
	var towns: Array = []
	for d in [Vector2i(4, -1), Vector2i(-2, 4), Vector2i(-4, 0), Vector2i(1, -4)]:
		for step in range(3):
			var h: Vector2i = home + d + Vector2i(step, 0)
			var at: Vector3 = w.logistics.hex_center(h)
			if w.site_problem("villageCenter", at, 0) == "" or w.site_problem("housing", at, 0) == "":
				w.place_building("housing", at, 0, true)
				towns.append(h)
				break
		if towns.size() >= 3:
			break
	for i in range(towns.size()):
		var kind := "rail" if i == 0 else "road"
		var route: Array = w.logistics.plan(home, towns[i], 0, kind)
		w.logistics.build(route, kind, 0)
		if i > 0:
			w.logistics.build(w.logistics.plan(towns[i], towns[(i + 1) % towns.size()], 0, "road"), "road", 0)
	w.logistics.rebuild_mesh()
	var traffic = w.get_children().filter(func(n): return n.get_script() == load("res://scripts/route_traffic.gd"))[0]
	for i in range(60 * 30):
		await w.get_tree().process_frame
	var moving := {"road": 0, "rail": 0}
	for c in traffic._fleet:
		if c.v > 0.5:
			moving[c.kind] += 1
	print("TRAFFIC %d road vehicles (%d moving), %d trains (%d moving), links road %d rail %d" % [traffic._fleet.filter(func(c): return c.kind == "road").size(), moving.road, traffic._fleet.filter(func(c): return c.kind == "rail").size(), moving.rail, traffic._edge_count.road, traffic._edge_count.rail])
	var t0 := Time.get_ticks_usec()
	for i in range(60):
		traffic._process(1.0 / 60.0)
	print("TRAFFIC update %.2f ms a frame" % ((Time.get_ticks_usec() - t0) / 60000.0))
	var shots := [["overview", w.logistics.hex_center(home), 120.0, 0.9, 0.4]]
	var train = null
	for c in traffic._fleet:
		if c.kind == "rail":
			train = c
	var car = null
	for c in traffic._fleet:
		if c.kind == "road" and c.v > 1.0:
			car = c
	if car != null:
		shots.append(["road", car.bodies[0].at, 26.0, 0.55, car.yaw + 2.3])
	if towns.size() > 1:
		shots.append(["town", w.logistics.hex_center(towns[1]), 45.0, 0.75, 0.8])
	for shot in shots:
		w.cam_focus = shot[1]
		w.cam_dist = shot[2]
		w.cam_dist_target = shot[2]
		w.cam_pitch = shot[3]
		w.cam_yaw = shot[4]
		for f in range(20):
			await w.get_tree().process_frame
		await RenderingServer.frame_post_draw
		w.get_viewport().get_texture().get_image().save_png("res://build/traffic-%s.png" % shot[0])
	if train != null:
		# Follow the train for a few frames so it is in the picture.
		for f in range(40):
			w.cam_focus = train.bodies[0].at
			w.cam_dist = 30.0
			w.cam_dist_target = 30.0
			w.cam_pitch = 0.5
			w.cam_yaw = train.yaw + 2.2
			await w.get_tree().process_frame
		await RenderingServer.frame_post_draw
		w.get_viewport().get_texture().get_image().save_png("res://build/traffic-train.png")
	w.get_tree().quit()

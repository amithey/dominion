extends Node3D
## What makes neighbouring districts one town: the streets between them. Every town hex carries half of the street that runs round it
## (drawn by district.gdshader), so the streets of a town join into one network, each block of houses standing between them.
## This file knows where those streets are and puts life on them:
##   refresh()        which hexes have a street, and which share it with a neighbour (world.refresh_streets)
##   furnish()        trees and lamps along the pavements, parked cars, the trees of the courtyards (nodes under the building's own
##                    root, so the fog, the world view and a demolition treat them as part of it)
##   along_streets()  a unit's route through a town, moved from the house fronts to the middle of the street
##   _process()       cars driving round the blocks near the camera
## Nothing here changes the war: it rolls no global dice and closes no ground.

const EnvTrees := preload("res://scripts/env_trees.gd")
const BModels := preload("res://scripts/building_models.gd")
## Neighbour hexes by side: side k faces 60 k degrees (0 = +x, 90 = +z), the order of the bits in the street mask.
const SIDES := [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, -1)]
const RING := 1 << 6         # the hex has a street round it
const SHARED := 8            # bit 8 + k: the street on side k is shared with a town hex over there
const ROAD := 1.9            # half the width of a street, metres
const PAVEMENT := 3.0        # house fronts stand this far from the middle of the street
const LANE := 0.95
## Quays, runways, fields and bases behind wire have no street round them.
const NO_RING := ["airfield", "helipad", "forwardBase", "port", "shipyard", "fishingWharf", "lighthouse", "farm", "mountainMine", "missileSilo", "bunker", "samSite", "strategicComplex", "extractor", "workRail", "workWater", "workRoad", "workPort", "workFarm", "workDam", "workNuclear", "workEnergy", "workSolar", "workMine", "workIndustry", "workFusion", "workSpaceport", "workShield"]
const PLANTED := [0, 1]      # district styles with trees along the pavement (districts.STYLE)
const PAINT := ["e8e6df", "b9bcc0", "2b2d31", "8c1c1c", "1f3f73", "35523a", "c9b27c", "5d6770", "d8d4c8", "46505a"]
const SEEN := 210.0          # cars drive within this distance of the point the camera looks at
const TRAFFIC := {"ultra": 34, "high": 34, "balanced": 20, "low": 8, "minimum": 4}

var world: Node
var _clock := 0.0
var _cars: Array = []        # {b, side, pos, to, next, speed, heading, tint}
var _drawn: MultiMeshInstance3D
var _lamp_mesh: ArrayMesh
var _lamp_material: ShaderMaterial
var _turn := 0
var _rng := RandomNumberGenerator.new()

func _init(world_node: Node) -> void:
	world = world_node
	name = "Town"
	_rng.seed = 20261225

# ---------------------------------------------------------------- where the streets are

static func side_normal(k: int) -> Vector2:
	return Vector2.from_angle(TAU / 6.0 * k)

## The street bits of the district on `hex` (added to the mask of its driveways).
func street_bits(hex: Vector2i, b: Dictionary) -> int:
	if b.key in NO_RING or b.get("country", false):
		return 0
	var bits := 0
	var town := false
	for k in range(6):
		var near = world.district_hex.get(hex + SIDES[k])
		if near == null or near.dead or near.owner != b.owner:
			continue
		town = true
		if not near.key in NO_RING and not near.get("country", false):
			bits |= 1 << (SHARED + k)
	return bits | RING if town else 0

static func has_ring(b: Dictionary) -> bool:
	return (int(b.get("streets", 0)) & RING) != 0

## The level of a district's ground at `p` (metres from its centre), as districts.make_pad lays it.
func ground_at(b: Dictionary, p: Vector2) -> float:
	var centre: Vector3 = b.root.position
	var edge := 0.0
	for k in range(6):
		edge = maxf(edge, p.dot(side_normal(k)))
	var f: float = edge / (float(world.logistics.radius) * 0.8660254)
	var h: float = world.height_at(centre.x + p.x, centre.z + p.y)
	return maxf(lerpf(centre.y, h, smoothstep(0.74, 1.0, f)), h + 0.03) + 0.105

# ---------------------------------------------------------------- trees, lamps and parked cars

## After any change to the districts.
## `budget`: microseconds after which the rest waits for the next frame. Returns whether more is waiting.
func refresh(budget := 0) -> bool:
	var t0 := Time.get_ticks_usec()
	for hex in world.district_hex:
		var b: Dictionary = world.district_hex[hex]
		if is_instance_valid(b.root):
			furnish(b)
			if budget > 0 and Time.get_ticks_usec() - t0 > budget: return true
	return false

func furnish(b: Dictionary) -> void:
	var stamp := "%d %s %s" % [int(b.get("streets", 0)) & ~63, b.built, b.dead]
	if b.get("_street_stamp", "") == stamp:
		return
	b._street_stamp = stamp
	var old: Node = b.root.get_node_or_null("Street")
	if old != null:
		b.root.remove_child(old)
		old.queue_free()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(b.hex) + 77
	var trees: Array = []    # [place from the root, size]
	var lamps: Array = []
	var cars: Array = []     # [place, yaw]
	var style: int = world.districts.style_of(b.key)
	if has_ring(b):
		_line_pavements(b, style, rng, trees, lamps, cars)
	if b.built:
		_courtyard(b, trees, cars)
	if b.dead:
		lamps.clear()
		cars.clear()
	if trees.is_empty() and lamps.is_empty() and cars.is_empty():
		return
	var street := Node3D.new()
	street.name = "Street"
	b.root.add_child(street)
	_plant(street, b, trees, rng)
	if not lamps.is_empty():
		var at: Array = lamps.map(func(l): return Transform3D(Basis(Vector3.UP, l[1]), l[0]))
		_scatter(street, _lamp(), at, [], 150.0).name = "Lamps"
		light(b)
	if not cars.is_empty():
		var at: Array = cars.map(func(c): return Transform3D(Basis(Vector3.UP, c[1]).scaled(Vector3.ONE * 0.8), c[0]))
		_scatter(street, _car(), at, cars.map(func(_c): return Color(PAINT[rng.randi() % PAINT.size()])), 170.0)

func _line_pavements(b: Dictionary, style: int, rng: RandomNumberGenerator, trees: Array, lamps: Array, cars: Array) -> void:
	var apothem: float = world.logistics.radius * 0.8660254
	var spot := func(k: int, along: float, in_from_edge: float) -> Vector3:
		var n := side_normal(k)
		var p := n * (apothem - in_from_edge) + Vector2(-n.y, n.x) * along
		return Vector3(p.x, ground_at(b, p) - b.root.position.y, p.y)
	for k in range(6):
		var out := -TAU / 6.0 * k            # turns +x to the street
		var shared: bool = (int(b.get("streets", 0)) >> (SHARED + k)) & 1 == 1
		if not shared or k < 3:            # (a shared street is lit from one side)
			lamps.append([spot.call(k, 4.3, 2.12), out])
		if not style in PLANTED:
			continue
		for along: float in [-2.9, 2.9] if style == 1 else [-3.0, 0.4, 2.9]:
			if rng.randf() < 0.72:
				trees.append([spot.call(k, along + rng.randf_range(-0.25, 0.25), 2.38), rng.randf_range(0.52, 0.72)])
		if style == 1 and shared and rng.randf() < 0.62:
			cars.append([spot.call(k, rng.randf_range(-1.0, 0.6), 2.3), out + (PI if rng.randf() < 0.3 else 0.0)])

## The trees and cars a model asks for: its empties Tree_<n>_<size in %> and Car_<n>_<yaw> (build_homes.py).
func _courtyard(b: Dictionary, trees: Array, cars: Array) -> void:
	if not is_instance_valid(b.model):
		return
	for node in b.model.find_children("Tree_*", "Node3D", true, false):
		var xf: Transform3D = BModels._local_transform(node, b.root)
		trees.append([xf.origin, 0.8 * float(str(node.name).get_slice("_", 2).to_int()) / 100.0])
	for node in b.model.find_children("Car_*", "Node3D", true, false):
		var xf: Transform3D = BModels._local_transform(node, b.root)
		var ahead: Vector3 = xf.basis * (Basis(Vector3.UP, deg_to_rad(float(str(node.name).get_slice("_", 2).to_int()))) * Vector3.BACK)
		cars.append([xf.origin + Vector3.UP * 0.02, atan2(ahead.x, ahead.z)])

## Street trees: the island's own species, kept small. One species to a block.
func _plant(street: Node3D, b: Dictionary, trees: Array, rng: RandomNumberGenerator) -> void:
	if trees.is_empty():
		return
	var warm: bool = world.climate.z > 0.5 or world.climate.x > 0.8
	var species: String = ["palm", "palm", "oak"][rng.randi() % 3] if warm else ["oak", "birch", "oak", "poplar"][rng.randi() % 4]
	var variant := 1 + rng.randi() % int(EnvTrees.SPECIES[species])
	var tall: float = {"palm": 7.4, "poplar": 7.6}.get(species, 6.4)
	var evergreen := species == "palm"
	for level in [1, 2]:
		var parts: Array = preload("res://scripts/palm.gd").parts(variant, level) if species == "palm" else EnvTrees.parts("tree_%s_%d%s" % [species, variant, ["", "_mid", "_far"][level]], world)
		for part in parts:
			var at: Array = []
			var tints: Array = []
			var dice := RandomNumberGenerator.new()
			dice.seed = rng.seed + 5
			for t in trees:
				var size: float = tall * float(t[1]) / float(part.height)
				at.append(Transform3D(Basis(Vector3.UP, dice.randf() * TAU).scaled(Vector3(size, size * dice.randf_range(0.92, 1.1), size)), t[0] - Vector3.UP * 0.05) * part.local)
				var shade := dice.randf()
				tints.append(Color(0.47 + shade * 0.12 + float(world.climate.x) * 0.08, 0.47 + shade * 0.08, 0.45, 0.0 if evergreen else minf(0.45 + 0.4 * shade, 0.83)))
			var node := _scatter(street, part.mesh, at, tints, 0.0)
			if level == 1:
				node.visibility_range_end = 120.0
				node.visibility_range_end_margin = 6.0
			else:
				node.visibility_range_begin = 120.0
				node.visibility_range_begin_margin = 6.0
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _scatter(parent: Node3D, mesh: Mesh, at: Array, custom: Array, until: float) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true         # (left out, the OpenGL renderer reads the instance colour as black)
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = at.size()
	for i in range(at.size()):
		mm.set_instance_transform(i, at[i])
		mm.set_instance_color(i, Color.WHITE)
		mm.set_instance_custom_data(i, custom[i] if i < custom.size() else Color.WHITE)
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	if until > 0.0:
		node.visibility_range_end = until
		node.visibility_range_end_margin = 10.0
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node

func _lamp() -> ArrayMesh:
	if _lamp_mesh == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		world.districts.cylinder(st, 0.05, 3.3, Vector3.ZERO, Color("2d3032"), 6)
		world.districts.cylinder(st, 0.11, 0.5, Vector3.ZERO, Color("2d3032"), 6)
		world.districts.box(st, Vector3(0.9, 0.06, 0.06), Vector3(0.4, 3.28, 0), 0.0, Color("2d3032"))
		world.districts.box(st, Vector3(0.34, 0.07, 0.15), Vector3(0.72, 3.24, 0), 0.0, Color("e9dfbf"))
		_lamp_mesh = st.commit()
	return _lamp_mesh

## The lamps burn at night (their light on the street is painted by district.gdshader).
var _unlit: ShaderMaterial
func light(b: Dictionary) -> void:
	var lamps: GeometryInstance3D = b.root.get_node_or_null("Street/Lamps")
	if lamps == null: return
	if _unlit == null:
		_unlit = ShaderMaterial.new()
		_unlit.shader = preload("res://shaders/street_lamp.gdshader")
		_unlit.set_shader_parameter("lit", 0.0)
	lamps.material_override = _unlit if b.get("blackout", false) else _lamp_paint()

func _lamp_paint() -> ShaderMaterial:
	if _lamp_material == null:
		_lamp_material = ShaderMaterial.new()
		_lamp_material.shader = preload("res://shaders/street_lamp.gdshader")
	return _lamp_material

func _car() -> Mesh:
	return world.traffic_ctrl.car_mesh()

# ---------------------------------------------------------------- units keep to the streets

## How far `p` lies from the middle of the hex's edge streets, measured inward: 0 on the street's axis. INF where no block stands.
func _depth(p: Vector3) -> Array:
	var b = world.district_hex.get(world.logistics.world_hex(p))
	if b == null or b.dead or b.key in NO_RING or b.get("country", false):
		return []
	var v := Vector2(p.x - b.root.position.x, p.z - b.root.position.z)
	var edge := 0.0
	for k in range(6):
		edge = maxf(edge, v.dot(side_normal(k)))
	return [world.logistics.radius * 0.8660254 - edge, edge, v, b.root.position]

## The walk grid closes only the middle of a block, so a route cuts across its corners, through the houses there. Moves such stretches
## of a route out onto the street. `from` is where the unit stands; the end of the route stays where it was ordered.
const HUG := 2.4        # nearer the houses than this and the route is moved
const DRIVE := 1.6      # to here (nearer the axis, columns that meet run into each other: --city-test)
func along_streets(from: Vector3, route: PackedVector3Array) -> PackedVector3Array:
	if world.district_hex.is_empty() or route.is_empty():
		return route
	var full := PackedVector3Array([from])
	var moved := false
	var a := from
	var round_block := Vector3.INF     # the block being walked round, and where on its street the last point lies
	var bearing := 0.0
	for i in range(route.size()):
		var b: Vector3 = route[i]
		var n := maxi(1, ceili(Vector2(b.x - a.x, b.z - a.z).length() / 3.5))
		for j in range(1, n + 1):
			var p := a.lerp(b, float(j) / n)
			var last := i == route.size() - 1 and j == n
			var d := [] if last else _depth(p)
			if not d.is_empty() and d[0] > HUG and d[1] > 0.3:
				var to: float = (d[2] as Vector2).angle()
				# Past the middle of the block the street on the other side is nearer: round the corners to it.
				var turn := angle_difference(bearing, to) if round_block == d[3] else 0.0
				var steps := maxi(1, ceili(absf(turn) / 0.6))
				var open := true
				var bend := PackedVector3Array()
				for s in range(1, steps + 1):
					var q := _on_street(d[3], to - turn * (1.0 - float(s) / steps))
					open = open and world.open_ground(q)
					bend.append(q)
				if open:
					full.append_array(bend)
					moved = true
					round_block = d[3]
					bearing = to
					continue
			if j == n:
				full.append(p)
		a = b
	if not moved:
		return route
	# As few turns as the streets allow.
	var out := PackedVector3Array()
	var anchor := 0
	while anchor < full.size() - 1:
		var next := anchor + 1
		while next + 1 < full.size() and next - anchor < 40 and _street_clear(full[anchor], full[next + 1]):
			next += 1
		if next == anchor + 1 and not world.clear_line(full[anchor], full[next]):
			return route          # (a slope or the shore closes that street: the route as it was)
		out.append(full[next])
		anchor = next
	return out

## The point on the street round the block at `centre`, on the bearing `angle`.
func _on_street(centre: Vector3, angle: float) -> Vector3:
	var way := Vector2.from_angle(angle)
	var edge := 0.0
	for k in range(6):
		edge = maxf(edge, way.dot(side_normal(k)))
	way *= (float(world.logistics.radius) * 0.8660254 - DRIVE) / edge
	return Vector3(centre.x + way.x, world.height_at(centre.x + way.x, centre.z + way.y), centre.z + way.y)

func _street_clear(a: Vector3, b: Vector3) -> bool:
	var n := maxi(1, ceili(Vector2(b.x - a.x, b.z - a.z).length() / 2.0))
	for k in range(1, n):
		var p := a.lerp(b, float(k) / n)
		if not world.open_ground(p):
			return false
		var d := _depth(p)
		if not d.is_empty() and d[0] > HUG + 0.4:
			return false
	return true

# ---------------------------------------------------------------- cars round the blocks

func _process(delta: float) -> void:
	_clock -= delta
	if _clock <= 0.0:
		_clock = 0.7
		for hex in world.district_hex:         # (finished, or in ruins, since the last look)
			var b: Dictionary = world.district_hex[hex]
			if b.has("_street_stamp") and is_instance_valid(b.root):
				furnish(b)
		_populate()
	_drive(delta)

func _wanted() -> int:
	return int(TRAFFIC.get(world.quality, 20)) if world.road_traffic else 0

func _populate() -> void:
	var focus: Vector3 = world.cam_focus
	_cars = _cars.filter(func(c): return is_instance_valid(c.b.root) and not c.b.dead and has_ring(c.b) and c.b.root.visible and c.b.root.position.distance_to(focus) < SEEN * 1.2)
	var blocks: Array = []
	for hex in world.district_hex:
		var b: Dictionary = world.district_hex[hex]
		if not b.dead and has_ring(b) and b.root.visible and b.root.position.distance_to(focus) < SEEN:
			blocks.append(b)
	var want := mini(_wanted(), int(blocks.size() * 1.3))
	while _cars.size() > want:
		_cars.pop_back()
	for tries in range(6):
		if _cars.size() >= want or blocks.is_empty():
			break
		var b: Dictionary = blocks[_rng.randi() % blocks.size()]
		if _cars.any(func(c): return is_same(c.b, b)):
			continue
		var side := _rng.randi() % 6
		var car := {"b": b, "side": side, "speed": 0.0, "top": _rng.randf_range(3.6, 5.4), "tint": Color(PAINT[_rng.randi() % PAINT.size()]), "wait": 0.0, "stuck": 0.0}
		var p := _lane(b, side, _rng.randf_range(-3.0, 3.0))
		car.pos = p
		car.points = [_lane(b, side, 4.6)]
		var ahead: Vector2 = car.points[0] - p
		car.heading = atan2(ahead.x, ahead.y)
		_cars.append(car)

## A point on the lane of side `side` of a block, `along` metres from its middle, on the map (x, z). Traffic keeps right: the block is
## always on its right-hand side.
func _lane(b: Dictionary, side: int, along: float) -> Vector2:
	var n := side_normal(side)
	return Vector2(b.root.position.x, b.root.position.z) + n * (world.logistics.radius * 0.8660254 - LANE) + Vector2(-n.y, n.x) * along

## At the corner: round the same block, or straight on along the next one.
func _choose_way(c: Dictionary) -> void:
	var side: int = c.side
	var ahead = world.district_hex.get(c.b.hex + SIDES[(side + 1) % 6])
	var over = (int(c.b.get("streets", 0)) >> (SHARED + (side + 1) % 6)) & 1 == 1
	if over and ahead != null and not ahead.dead and has_ring(ahead) and _rng.randf() < 0.65:
		c.b = ahead
		c.side = (side + 5) % 6
	else:
		c.side = (side + 1) % 6
	c.points = [_lane(c.b, c.side, -4.4), _lane(c.b, c.side, 4.6)]

func _drive(delta: float) -> void:
	if _cars.is_empty():
		if _drawn != null:
			_drawn.multimesh.visible_instance_count = 0
		return
	if _drawn == null:
		var none: Array = []
		for i in range(int(TRAFFIC.high)):
			none.append(Transform3D())
		_drawn = _scatter(self, _car(), none, [], 0.0)
		_drawn.custom_aabb = AABB(Vector3(-4000, -200, -4000), Vector3(8000, 600, 8000))
		_drawn.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		_drawn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_turn += 1
	var gone: Array = []
	for i in range(_cars.size()):
		var c: Dictionary = _cars[i]
		if not is_instance_valid(c.b.root):
			gone.append(c)
			continue
		if (_turn + i) % 12 == 0:
			c.wait = _hindrance(c)
			if c.wait > 1.0:
				gone.append(c)       # under a tank
				continue
		var want: float = 0.0 if c.wait > 0.0 else float(c.top)
		c.stuck = float(c.stuck) + delta if c.wait > 0.0 else 0.0
		if c.stuck > 9.0:
			gone.append(c)
			continue
		var to: Vector2 = c.points[0] - c.pos
		var heading := atan2(to.x, to.y)
		var bend := absf(angle_difference(c.heading, heading))
		c.speed = move_toward(float(c.speed), want * clampf(1.15 - bend, 0.4, 1.0), delta * (7.0 if want < c.speed else 2.4))
		c.heading = rotate_toward(float(c.heading), heading, delta * float(c.speed) * 0.75)
		c.pos += Vector2(sin(c.heading), cos(c.heading)) * float(c.speed) * delta
		if to.length() < 1.3 or (to.length() < 4.0 and to.dot(Vector2(sin(c.heading), cos(c.heading))) < 0.0):
			c.points.remove_at(0)
			if c.points.is_empty():
				_choose_way(c)
		var fwd := Vector2(sin(c.heading), cos(c.heading))
		var front := _on_ground(c, fwd * 1.1)
		var back := _on_ground(c, -fwd * 1.1)
		var z := (front - back).normalized()
		var x := Vector3.UP.cross(z).normalized()
		_drawn.multimesh.set_instance_transform(i, Transform3D(Basis(x, z.cross(x), z).scaled_local(Vector3.ONE * 0.8), (front + back) * 0.5))
		_drawn.multimesh.set_instance_custom_data(i, Color(c.tint, 1.0 if want < 0.1 else 0.0))
	_drawn.multimesh.visible_instance_count = _cars.size()
	for c in gone:
		_cars.erase(c)

func _on_ground(c: Dictionary, off: Vector2) -> Vector3:
	var p: Vector2 = c.pos + off
	var local := p - Vector2(c.b.root.position.x, c.b.root.position.z)
	return Vector3(p.x, ground_at(c.b, local) + 0.02, p.y)

## Something in the way: 1 when it must wait, 2 when a hull has driven over it, 0 when the lane is free.
func _hindrance(c: Dictionary) -> float:
	var fwd := Vector2(sin(c.heading), cos(c.heading))
	for other in _cars:
		if is_same(other, c):
			continue
		var d: Vector2 = other.pos - c.pos
		if d.length() < 4.4 and d.normalized().dot(fwd) > 0.75 and Vector2(sin(other.heading), cos(other.heading)).dot(fwd) > -0.2:
			return 1.0
	for u in world.units:
		if u.dead or u.get("fly", false) or not is_instance_valid(u.node):
			continue
		var d := Vector2(u.node.position.x - c.pos.x, u.node.position.z - c.pos.y)
		var far := d.length()
		if far < (2.2 if u.vehicle else 0.6):
			return 2.0
		if far < 6.5 and d.normalized().dot(fwd) > 0.6:
			return 1.0
	return 0.0

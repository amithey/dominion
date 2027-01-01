## Flying debris with real ballistics: clods of earth, splinters of armour, and what breaks off a building (lumps of
## concrete, slabs with their reinforcing bars, bricks, beams, sheet metal) fall under gravity, bounce off the ground
## with restitution and friction, tumble, and come to rest before they fade. Pieces that land in the sea sink.
## Every piece is an instance of one of a few shapes (assets/art/fx/fx_debris_pieces.glb, made by
## tools/models/blender/build_debris.py), one MultiMesh a shape, so a big battle's debris costs a handful of draw calls.
## The pool is fixed in size: when a shape's share is full its oldest piece is reused.
extends Node3D

const SHAPES := ["chunk_a", "chunk_b", "slab_rebar", "bricks", "beam", "sheet"]
const PER_SHAPE := 90
const POOL := 540            # SHAPES.size() * PER_SHAPE
const GRAVITY := 16.0        # a little above 9.8: at RTS scale real gravity looks floaty
# Speed kept along the surface and away from it when a piece strikes the ground.
const SOIL := Vector2(0.39, 0.18)
const MASONRY := Vector2(0.52, 0.30)
const ARMOUR := Vector2(0.73, 0.43)
const REST_TIME := 6.0       # seconds on the ground before a piece fades away
const PIECES := "res://assets/art/fx/fx_debris_pieces.glb"

var world: Node
var _fields: Array[MultiMesh] = []
var _pos := PackedVector3Array()
var _vel := PackedVector3Array()
var _axis := PackedVector3Array()
var _angle := PackedFloat32Array()
var _spin := PackedFloat32Array()
var _size := PackedFloat32Array()
var _response := PackedVector2Array()
var _rng := RandomNumberGenerator.new()
var _age := PackedFloat32Array()     # < 0 means the slot is free
var _rest := PackedFloat32Array()
var _stay := PackedFloat32Array()    # how long it lies before it fades
var _yard := PackedVector3Array()    # the paved ground a piece may land on, above the terrain: x, its height, z
var _yard_reach := PackedFloat32Array()
var _next := PackedInt32Array()      # the next slot of each shape
var _alive := 0

static var _meshes := {}
## The mesh of a debris piece by name (also the lips of holes and the heaps: building_wounds.gd).
static func piece(shape: String) -> Mesh:
	if _meshes.is_empty():
		var scene: Node = (load(PIECES) as PackedScene).instantiate()
		for mi in scene.find_children("*", "MeshInstance3D", true, false):
			_meshes[str(mi.name)] = mi.mesh
		scene.free()
	return _meshes[shape]

static var _mat: StandardMaterial3D
static func material() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.roughness = 0.95
		_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _mat

func _ready() -> void:
	for shape in SHAPES:
		var field := MultiMesh.new()
		field.transform_format = MultiMesh.TRANSFORM_3D
		field.use_colors = true
		field.mesh = piece(shape)
		field.instance_count = PER_SHAPE
		for i in range(PER_SHAPE):
			field.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
		field.visible_instance_count = 0
		_fields.append(field)
		var node := MultiMeshInstance3D.new()
		node.multimesh = field
		node.material_override = material()
		# Pieces fly anywhere on the map: never cull them by the pool's origin.
		node.custom_aabb = AABB(Vector3(-5000, -500, -5000), Vector3(10000, 2000, 10000))
		add_child(node)
	_next.resize(SHAPES.size())
	# Packed arrays are values: resize each one itself, not a copy in a loop.
	_pos.resize(POOL)
	_vel.resize(POOL)
	_axis.resize(POOL)
	_angle.resize(POOL)
	_spin.resize(POOL)
	_size.resize(POOL)
	_response.resize(POOL)
	_age.resize(POOL)
	_rest.resize(POOL)
	_stay.resize(POOL)
	_yard.resize(POOL)
	_yard_reach.resize(POOL)
	_age.fill(-1.0)

## Throws `count` pieces from `at`; `speed` is the launch speed in m/s, `size` the piece length in metres, `material`
## what they are: soil (clods), masonry (lumps, slabs, bricks, beams) or armour (torn plate).
func scatter(at: Vector3, count: int, speed: float, size: float, color: Color, upward := 0.7, material := &"soil") -> void:
	for i in range(count):
		var azimuth := _rng.randf() * TAU
		var lift := clampf(upward + _rng.randf_range(-0.21, 0.16), 0.08, 0.97)
		var dir := Vector3(cos(azimuth) * (1.0 - lift), lift, sin(azimuth) * (1.0 - lift)).normalized()
		var shape := i % 2
		var opts := {"response": SOIL}
		match material:
			&"armour":
				shape = 5
				opts.response = ARMOUR
			&"masonry":
				shape = i % 5
				opts.response = MASONRY
		launch(shape, at + Vector3(_rng.randf_range(-0.4, 0.4), _rng.randf_range(0.0, 0.5), _rng.randf_range(-0.4, 0.4)), dir * speed * _rng.randf_range(0.45, 1.0),
			size * _rng.randf_range(0.5, 1.2), color, opts)

## A burst at `at` throws what lies within `reach` of it up again.
func kick(at: Vector3, reach: float, force: float) -> void:
	for i in range(POOL):
		if _age[i] < 0.0 or _rest[i] <= 0.0 or _rest[i] >= _stay[i]: continue
		var away := _pos[i] - at
		var d := away.length()
		if d > reach: continue
		var k := force * (1.0 - d / reach) / maxf(sqrt(_size[i]), 0.5)
		if k < 1.5: continue
		_vel[i] = Vector3(away.x, 0, away.z).normalized() * k * _rng.randf_range(0.5, 1.0) + Vector3.UP * k * _rng.randf_range(0.7, 1.2)
		_spin[i] = _rng.randf_range(3.0, 9.0)
		_rest[i] = 0.0
		_pos[i].y += 0.05

const CELL := 12.0
var _walls := {}             # cell -> [[middle, half its width, its top]] of the buildings that stand there
var _walls_at := -10.0
## The building whose wall a piece going from `was` to `now` runs into, or an empty array.
func _wall(was: Vector3, now: Vector3) -> Array:
	for b in _walls.get(Vector2i(floori(now.x / CELL), floori(now.z / CELL)), []):
		if now.y < b[2] and Vector2(now.x - b[0].x, now.z - b[0].z).length() < b[1] and Vector2(was.x - b[0].x, was.z - b[0].z).length() >= b[1]: return b
	return []

func _learn_walls() -> void:
	_walls.clear()
	for b in world.buildings:
		if b.dead or not b.get("built", true) or not is_instance_valid(b.root): continue
		var half: float = float(b.footprint) * 0.38
		var at: Vector3 = b.root.position
		var entry := [at, half, at.y + half * 1.1]
		for x in range(floori((at.x - half) / CELL), floori((at.x + half) / CELL) + 1):
			for z in range(floori((at.z - half) / CELL), floori((at.z + half) / CELL) + 1):
				var cell := Vector2i(x, z)
				if not _walls.has(cell): _walls[cell] = []
				_walls[cell].append(entry)

## One piece of shape number `shape` leaves `at` with velocity `vel`. opts: stay (seconds it lies), yard and yard_reach
## (a paved ground above the terrain, at yard.y, round yard), response (SOIL, MASONRY or ARMOUR; by its shape when left
## out). Returns its slot.
func launch(shape: int, at: Vector3, vel: Vector3, size: float, color: Color, opts := {}) -> int:
	var k := _next[shape]
	_next[shape] = (k + 1) % PER_SHAPE
	var slot := shape * PER_SHAPE + k
	if _age[slot] < 0.0:
		_alive += 1
	_pos[slot] = at
	_vel[slot] = vel
	_axis[slot] = Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)).normalized()
	_angle[slot] = _rng.randf() * TAU
	_spin[slot] = _rng.randf_range(3.0, 11.0) / maxf(sqrt(size), 0.5)   # a big slab turns slowly
	_size[slot] = size
	_response[slot] = opts.get("response", ARMOUR if shape == 5 else MASONRY)
	_age[slot] = 0.0
	_rest[slot] = 0.0
	_stay[slot] = float(opts.get("stay", REST_TIME))
	_yard[slot] = opts.get("yard", Vector3.ZERO)
	_yard_reach[slot] = float(opts.get("yard_reach", 0.0))
	var shade := _rng.randf_range(0.78, 1.12)
	var field := _fields[shape]
	field.set_instance_color(k, Color(color.r * shade, color.g * shade, color.b * shade))
	field.set_instance_transform(k, Transform3D(Basis(_axis[slot], _angle[slot]).scaled(Vector3.ONE * size), at))
	field.visible_instance_count = PER_SHAPE
	return slot

func _physics_process(delta: float) -> void:
	if _alive == 0 or world == null:
		return
	var sea: float = float(world.map.seaLevel)
	if world.get("game_time") != null and world.get("buildings") != null and absf(world.game_time - _walls_at) > 2.0:
		_walls_at = world.game_time
		_learn_walls()
	for i in range(POOL):
		if _age[i] < 0.0:
			continue
		_age[i] += delta
		if _rest[i] > 0.0 and _rest[i] < _stay[i] and _spin[i] == 0.0:
			_rest[i] += delta   # it lies still: nothing to move or redraw until it fades
			continue
		var p := _pos[i]
		var v := _vel[i]
		var fade := 1.0
		var wet: bool = p.y < sea and world.height_at(p.x, p.z) < sea
		if wet:
			# In the water: drag and a slow sink, then gone.
			v = v * maxf(0.0, 1.0 - delta * 4.0) + Vector3.DOWN * delta * 2.0
			p += v * delta
			_rest[i] += delta * 2.0
			_stay[i] = minf(_stay[i], REST_TIME)
		else:
			v.y -= GRAVITY * delta
			p += v * delta
			if v.x * v.x + v.z * v.z > 4.0:
				var wall := _wall(_pos[i], p)
				if not wall.is_empty():   # it strikes a wall, and falls at its foot
					var out := Vector3(_pos[i].x - wall[0].x, 0, _pos[i].z - wall[0].z).normalized()
					var hard := minf(v.dot(out), 0.0)
					v = (v - out * hard) * _response[i].x - out * hard * _response[i].y
					_spin[i] *= 0.7
					p = _pos[i]
			if p.y < sea and _pos[i].y >= sea and world.height_at(p.x, p.z) < sea and _size[i] > 0.3 and world.get("effects") != null:
				world.effects.shots.air.puff(Vector3(p.x, sea + 0.1, p.z), Vector3.UP * minf(-v.y * 0.4, 5.0), Color(0.82, 0.88, 0.9), {"life": 0.8, "s0": 0.2, "s1": 0.7 + _size[i], "drag": 2.0, "rise": -1.5, "density": 0.4})
			# The ground where it arrives, not where it was: a fast piece does not bury itself in a rising slope.
			var floor_y: float = world.height_at(p.x, p.z)
			var paved := false
			if _yard_reach[i] > 0.0 and Vector2(p.x - _yard[i].x, p.z - _yard[i].z).length() < _yard_reach[i] and _yard[i].y > floor_y:
				floor_y = _yard[i].y
				paved = true
			var half := _size[i] * 0.2
			if p.y < floor_y + half and (paved or floor_y >= sea):
				var normal: Vector3 = Vector3.UP if paved else world.normal_at(p.x, p.z)
				p.y = floor_y + half
				var into := v.dot(normal)
				if into < 0.0:
					# A heavy piece comes down with a thump of dust.
					if into < -5.0 and _size[i] > 0.65 and world.get("effects") != null:
						world.effects.thump(p, _size[i])
					v = (v - normal * into) * _response[i].x - normal * into * _response[i].y
					_spin[i] *= 0.6
				if v.length_squared() < 0.6:
					v = Vector3.ZERO
					_spin[i] = 0.0
					_rest[i] += delta
					# It comes to rest on the slope, not on the level.
					var lying := Basis(_axis[i], _angle[i])
					var up := lying.y if lying.y.dot(normal) > 0.0 else -lying.y
					var settled := (Basis(Quaternion(up.normalized(), up.slerp(normal, 0.8).normalized())) * lying).orthonormalized().get_rotation_quaternion()
					_axis[i] = settled.get_axis().normalized() if settled.get_angle() > 0.001 else Vector3.UP
					_angle[i] = settled.get_angle()
		_angle[i] += _spin[i] * delta
		_pos[i] = p
		_vel[i] = v
		var field := _fields[i / PER_SHAPE]
		var k := i % PER_SHAPE
		if _rest[i] > _stay[i]:
			fade = maxf(0.0, 1.0 - (_rest[i] - _stay[i]) / 1.5)
			if fade <= 0.0 or _age[i] > _stay[i] + 34.0:
				_age[i] = -1.0
				_alive -= 1
				field.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3.ZERO), p))
				continue
			_rest[i] += delta
		var s := _size[i] * fade
		field.set_instance_transform(k, Transform3D(Basis(_axis[i], _angle[i]).scaled(Vector3(s, s, s)), p))
	if _alive == 0:
		for field in _fields:
			field.visible_instance_count = 0

func alive() -> int:
	return _alive

## Nothing in the air or on the ground (a new match, a loaded save).
func clear() -> void:
	_age.fill(-1.0)
	_alive = 0
	for field in _fields:
		field.visible_instance_count = 0

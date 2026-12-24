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
const RESTITUTION := 0.34
const FRICTION := 0.55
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
	_age.resize(POOL)
	_rest.resize(POOL)
	_stay.resize(POOL)
	_yard.resize(POOL)
	_yard_reach.resize(POOL)
	_age.fill(-1.0)

## Throws `count` lumps from `at`; `speed` is the launch speed in m/s,
## `size` the piece length in metres.
func scatter(at: Vector3, count: int, speed: float, size: float, color: Color, upward := 0.7) -> void:
	for i in range(count):
		var dir := Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized()
		dir = (dir * (1.0 - upward) + Vector3.UP * upward).normalized()
		launch(i % 2, at + Vector3(randf_range(-0.4, 0.4), randf_range(0.0, 0.5), randf_range(-0.4, 0.4)), dir * speed * randf_range(0.45, 1.0),
			size * randf_range(0.5, 1.2), color)

## One piece of shape number `shape` leaves `at` with velocity `vel`. opts: stay (seconds it lies), yard and yard_reach
## (a paved ground above the terrain, at yard.y, round yard).
func launch(shape: int, at: Vector3, vel: Vector3, size: float, color: Color, opts := {}) -> void:
	var k := _next[shape]
	_next[shape] = (k + 1) % PER_SHAPE
	var slot := shape * PER_SHAPE + k
	if _age[slot] < 0.0:
		_alive += 1
	_pos[slot] = at
	_vel[slot] = vel
	_axis[slot] = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized()
	_angle[slot] = randf() * TAU
	_spin[slot] = randf_range(3.0, 11.0) / maxf(sqrt(size), 0.5)   # a big slab turns slowly
	_size[slot] = size
	_age[slot] = 0.0
	_rest[slot] = 0.0
	_stay[slot] = float(opts.get("stay", REST_TIME))
	_yard[slot] = opts.get("yard", Vector3.ZERO)
	_yard_reach[slot] = float(opts.get("yard_reach", 0.0))
	var shade := randf_range(0.78, 1.12)
	var field := _fields[shape]
	field.set_instance_color(k, Color(color.r * shade, color.g * shade, color.b * shade))
	field.set_instance_transform(k, Transform3D(Basis(_axis[slot], _angle[slot]).scaled(Vector3.ONE * size), at))
	field.visible_instance_count = PER_SHAPE

func _physics_process(delta: float) -> void:
	if _alive == 0 or world == null:
		return
	var sea: float = float(world.map.seaLevel)
	for i in range(POOL):
		if _age[i] < 0.0:
			continue
		_age[i] += delta
		if _rest[i] > 0.0 and _rest[i] < _stay[i] and _spin[i] == 0.0:
			_rest[i] += delta   # it lies still: nothing to move or redraw until it fades
			continue
		var p := _pos[i]
		var v := _vel[i]
		var floor_y: float = world.height_at(p.x, p.z)
		var paved := false
		if _yard_reach[i] > 0.0 and Vector2(p.x - _yard[i].x, p.z - _yard[i].z).length() < _yard_reach[i] and _yard[i].y > floor_y:
			floor_y = _yard[i].y
			paved = true
		var fade := 1.0
		if floor_y < sea and p.y < sea:
			# In the water: drag and a slow sink, then gone.
			v = v * maxf(0.0, 1.0 - delta * 4.0) + Vector3.DOWN * delta * 2.0
			p += v * delta
			_rest[i] += delta * 2.0
			_stay[i] = minf(_stay[i], REST_TIME)
		else:
			v.y -= GRAVITY * delta
			p += v * delta
			var half := _size[i] * 0.2
			if p.y < floor_y + half:
				p.y = floor_y + half
				if v.y < 0.0:
					# A heavy piece comes down with a thump of dust.
					if v.y < -5.0 and _size[i] > 0.65 and world.get("effects") != null:
						world.effects.thump(p, _size[i])
					# Bounce off the slope: most of the vertical speed and some of the slide are lost.
					v = v.bounce(Vector3.UP if paved else world.normal_at(p.x, p.z))
					v = Vector3(v.x * FRICTION, v.y * RESTITUTION, v.z * FRICTION)
					_spin[i] *= 0.6
				if v.length_squared() < 0.6:
					v = Vector3.ZERO
					_spin[i] = 0.0
					_rest[i] += delta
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

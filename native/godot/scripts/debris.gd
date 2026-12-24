## Flying debris with real ballistics: clods of earth, splinters of armour and
## masonry thrown by explosions fall under gravity, bounce off the terrain
## with restitution and friction, tumble, and come to rest before they fade.
## Pieces that land in the sea sink. Every piece is one instance of a single
## MultiMesh, so a big battle's debris costs one draw call, and the pool is
## fixed in size: when it is full the oldest piece is reused.
extends MultiMeshInstance3D

const POOL := 360
const GRAVITY := 16.0        # a little above 9.8: at RTS scale real gravity looks floaty
const MAX_AGE := 40.0
const REST_TIME := 6.0       # seconds on the ground before a piece fades away
const FADE_TIME := 1.5
# Retained speed along the surface and along its normal, respectively.
const SOIL := Vector2(0.39, 0.18)
const MASONRY := Vector2(0.52, 0.30)
const ARMOUR := Vector2(0.73, 0.43)

var world: Node
var _pos := PackedVector3Array()
var _vel := PackedVector3Array()
var _axis := PackedVector3Array()
var _angle := PackedFloat32Array()
var _spin := PackedFloat32Array()
var _extent := PackedVector3Array()
var _response := PackedVector2Array()
var _settled: Array[Transform3D] = []
var _rng := RandomNumberGenerator.new()
var _age := PackedFloat32Array()     # < 0 means the slot is free
var _rest := PackedFloat32Array()
var _next := 0
var _alive := 0

# Chipped corners and slanted faces give even the smallest fragments a broken
# silhouette. The same mesh stretches into plates, long splinters and stones.
func _fragment_mesh() -> ArrayMesh:
	var points := [
		Vector3(-0.5,-0.5,-0.3), Vector3(0.31,-0.5,-0.5), Vector3(0.5,-0.5,0.24),
		Vector3(0.18,-0.5,0.5), Vector3(-0.48,-0.5,0.38),
		Vector3(-0.37,0.48,-0.25), Vector3(0.23,0.33,-0.43), Vector3(0.45,0.22,0.21),
		Vector3(0.08,0.45,0.39), Vector3(-0.45,0.24,0.24), Vector3(0,0.5,0)
	]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for i in range(5):
		var j := (i + 1) % 5
		for k in [i, j, i+5, j, j+5, i+5, i+5, j+5, 10]:
			st.add_vertex(points[k])
	for k in [0,2,1, 0,3,2, 0,4,3]:
		st.add_vertex(points[k])
	st.generate_normals()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.95
	st.set_material(mat)
	return st.commit()

func _ready() -> void:
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = _fragment_mesh()
	multimesh.instance_count = POOL
	for i in range(POOL):
		multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
	multimesh.visible_instance_count = 0
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	# Packed arrays are values: resize each one itself, not a copy in a loop.
	_pos.resize(POOL)
	_vel.resize(POOL)
	_axis.resize(POOL)
	_angle.resize(POOL)
	_spin.resize(POOL)
	_extent.resize(POOL)
	_response.resize(POOL)
	_settled.resize(POOL)
	_age.resize(POOL)
	_rest.resize(POOL)
	_age.fill(-1.0)
	# Pieces fly anywhere on the map: never cull them by the pool's origin.
	custom_aabb = AABB(Vector3(-5000, -500, -5000), Vector3(10000, 2000, 10000))

## The default remains soil for ground strikes and earthworks.
func scatter(at: Vector3, count: int, speed: float, size: float, color: Color, upward := 0.7, material := &"soil") -> void:
	for i in range(count):
		var slot := _next
		_next = (_next + 1) % POOL
		if _age[slot] < 0.0:
			_alive += 1
		var azimuth := _rng.randf() * TAU
		var lift := clampf(upward + _rng.randf_range(-0.21, 0.16), 0.08, 0.97)
		var dir := Vector3(cos(azimuth) * (1.0 - lift), lift, sin(azimuth) * (1.0 - lift)).normalized()
		var length := size * _rng.randf_range(0.45, 1.2)
		var width := _rng.randf_range(0.48, 0.94)
		match material:
			&"armour":
				_extent[slot] = Vector3(1.45, 0.13, width) * length
				_response[slot] = ARMOUR
			&"masonry":
				var beam := _rng.randf() < 0.23
				_extent[slot] = (Vector3(2.3, 0.24, 0.28) if beam else Vector3(1, 0.6, width)) * length
				_response[slot] = MASONRY
			_:
				_extent[slot] = Vector3(1, _rng.randf_range(0.4, 0.82), width) * length
				_response[slot] = SOIL
		_pos[slot] = at + Vector3(_rng.randf_range(-0.4, 0.4), _rng.randf_range(0.0, 0.5), _rng.randf_range(-0.4, 0.4))
		_vel[slot] = dir * speed * _rng.randf_range(0.45, 1.0)
		_axis[slot] = Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)).normalized()
		_angle[slot] = _rng.randf() * TAU
		_spin[slot] = _rng.randf_range(4.0, 14.0) * (1.4 if material == &"armour" else 1.0)
		_age[slot] = 0.0
		_rest[slot] = 0.0
		var shade := _rng.randf_range(0.66, 1.22)
		multimesh.set_instance_color(slot, Color(color.r * shade, color.g * shade, color.b * shade))
		multimesh.set_instance_transform(slot, Transform3D(_basis(slot), _pos[slot]))
		multimesh.reset_instance_physics_interpolation(slot)
	multimesh.visible_instance_count = POOL if _alive > 0 else 0

func _basis(i: int) -> Basis:
	return Basis(_axis[i], _angle[i]).scaled_local(_extent[i])

func _physics_process(delta: float) -> void:
	if _alive == 0 or world == null:
		return
	var sea: float = float(world.map.seaLevel)
	for i in range(POOL):
		if _age[i] < 0.0:
			continue
		_age[i] += delta
		if _age[i] >= MAX_AGE or _rest[i] >= REST_TIME + FADE_TIME:
			_age[i] = -1.0
			_alive -= 1
			multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), _pos[i]))
			continue
		if _rest[i] > 0.0 and _vel[i] == Vector3.ZERO:
			# Sleeping rubble needs neither terrain queries nor render updates until it fades.
			_rest[i] += delta
			if _rest[i] > REST_TIME:
				var scale_left := 1.0 - smoothstep(REST_TIME, REST_TIME + FADE_TIME, _rest[i])
				var pose := _settled[i]
				pose.origin.y -= _extent[i].y * 0.5 * (1.0 - scale_left)
				pose.basis = pose.basis.scaled(Vector3.ONE * scale_left)
				multimesh.set_instance_transform(i, pose)
			continue

		var v := _vel[i]
		var p := _pos[i]
		if _rest[i] > 0.0:
			# Submerged: water absorbs the impact and slows the fall.
			v = v.lerp(Vector3.DOWN * 0.65, 1.0 - exp(-5.0 * delta))
			p += v * delta
			_rest[i] += delta * 3.0
		else:
			p += v * delta + Vector3.DOWN * (0.5 * GRAVITY * delta * delta)
			v.y -= GRAVITY * delta
			# Test the destination. Using the previous height buried fast uphill fragments.
			var floor_y: float = world.height_at(p.x, p.z)
			var half := _extent[i].y * 0.5
			if floor_y < sea:
				if p.y <= sea:
					v = Vector3(v.x * 0.1, minf(-0.3, v.y * 0.15), v.z * 0.1)
					_spin[i] *= 0.2
					_rest[i] = delta
			elif p.y <= floor_y + half:
				var normal: Vector3 = world.normal_at(p.x, p.z)
				p.y = floor_y + half / maxf(0.25, normal.y)
				var into := v.dot(normal)
				if into < 0.0:
					var tangent := v - normal * into
					v = tangent * _response[i].x - normal * into * _response[i].y
					_spin[i] *= 0.55
				if v.length_squared() < 0.6:
					v = Vector3.ZERO
					_spin[i] = 0.0
					_rest[i] = delta
					var flat := Basis(Quaternion(Vector3.UP, normal)) * Basis(Vector3.UP, _angle[i])
					_settled[i] = Transform3D(flat.scaled_local(_extent[i]), p)
		_angle[i] += _spin[i] * delta
		_pos[i] = p
		_vel[i] = v
		var transform_i := _settled[i] if _rest[i] > 0.0 and v == Vector3.ZERO else Transform3D(_basis(i), p)
		multimesh.set_instance_transform(i, transform_i)
	if _alive == 0:
		multimesh.visible_instance_count = 0

func alive() -> int:
	return _alive

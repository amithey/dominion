extends RefCounted
## The farmland of a village: a patchwork of ploughed land, corn, green crops and orchards round its houses, laid on the
## ground as it lies. Only to be seen: anyone may walk and build there, and a parcel goes when something is built on it.
## Each village's fields are one mesh under its hall (one draw call), so the fog, the world view and a demolition treat
## them as part of the village. Colours by season: shaders/fields.gdshader.

const REACH := 56.0         # metres from the hall
const PARCEL := Vector2(12.5, 18.5)
const LANE := 1.1           # the balk between two parcels
const STEP := 2.6           # the mesh follows the ground this closely
const STEEP := 5.0          # metres of fall across a parcel that still gets ploughed
const KINDS := [0, 1, 1, 2, 2, 3, 4]   # fallow, corn, corn, green, green, stubble, rows of vines or tea

var w: Node
var _material: ShaderMaterial

func _init(world: Node) -> void:
	w = world

## After any change to the districts or the roads (world.refresh_streets).
## With `most`, at most that many villages are sown at a time; true when more are waiting.
func refresh(most := 1000000) -> bool:
	if most >= 1000:
		if not _job.is_empty(): _job.b.erase("_fields")
		_job = {}
	elif not _job.is_empty():
		_job_step()
		return true
	var t0 := Time.get_ticks_usec()
	if most >= 1000: from = 0
	for i in range(from, w.buildings.size()):
		var b: Dictionary = w.buildings[i]
		if b.key != "villageCenter" or b.dead or not b.built or not is_instance_valid(b.root): continue
		if most < 1000 and Time.get_ticks_usec() - t0 > 3000:
			from = i
			return true      # (the villages after this one in the next frame)
		var near := _taken(b.root.position)
		if b.get("_fields", null) == near: continue
		b._fields = near
		_job = _begin(b, near)
		if most < 1000:
			from = i + 1
			return true      # (in play: a strip of land a frame, the old fields stay until the new ones are ready)
		while not _job.is_empty(): _job_step()
	from = 0
	return false

var from := 0        # where the look over the villages goes on (world.gd sets it back when the streets change again)

## The hexes about a village that hold a building or a road: {hex: true}
func _taken(at: Vector3) -> Dictionary:
	var out := {}
	var centre: Vector2i = w.logistics.world_hex(at)
	for q in range(-4, 5):
		for r in range(-4, 5):
			var h := centre + Vector2i(q, r)
			var b = w.district_hex.get(h)
			if b != null and not b.dead: out[h] = true
	for e in w.logistics.edges.values():
		if w.logistics.hex_distance(e.a, centre) <= 4 or w.logistics.hex_distance(e.b, centre) <= 4:
			out[e.a] = true
			out[e.b] = true
	return out

var _job := {}       # the village whose fields are being laid out

func _begin(b: Dictionary, taken: Dictionary) -> Dictionary:
	var centre: Vector3 = b.root.position
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(roundi(centre.x), roundi(centre.z)))
	var along := Vector2.from_angle(rng.randf() * PI)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return {"b": b, "taken": taken, "rng": rng, "along": along, "st": st, "strip": -5, "laid": 0}

## One strip of land; after the last, the fields are shown.
func _job_step() -> void:
	var j := _job
	var b: Dictionary = j.b
	if b.dead or not is_instance_valid(b.root):
		_job = {}
		return
	var centre: Vector3 = b.root.position
	var rng: RandomNumberGenerator = j.rng
	var along: Vector2 = j.along
	var across := Vector2(-along.y, along.x)
	var st: SurfaceTool = j.st
	var i: int = j.strip
	if i <= 5:
		var shift := rng.randf_range(-0.5, 0.5) * PARCEL.y      # (each strip of land starts where it likes)
		for k in range(-3, 4):
			var kind: int = KINDS[rng.randi() % KINDS.size()]
			var tone := rng.randf()
			var fallow := rng.randf() < 0.14
			var size := Vector2(PARCEL.x - LANE, PARCEL.y * rng.randf_range(0.7, 1.0) - LANE)
			var middle := along * (i * PARCEL.x) + across * (k * PARCEL.y + shift)
			if fallow or middle.length() > REACH + rng.randf_range(-9.0, 3.0): continue
			if not _free(centre, middle, along, across, size, j.taken): continue
			_parcel(st, centre, middle, along, across, size, kind, tone)
			j.laid += 1
		j.strip = i + 1
		return
	_job = {}
	var old: Node = b.root.get_node_or_null("Fields")
	if old != null:
		b.root.remove_child(old)
		old.queue_free()
	if j.laid == 0: return
	var node := MeshInstance3D.new()
	node.name = "Fields"
	node.mesh = st.commit()
	node.material_override = _paint()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.rotation = -b.root.rotation
	b.root.add_child(node)

func _free(centre: Vector3, middle: Vector2, along: Vector2, across: Vector2, size: Vector2, taken: Dictionary) -> bool:
	var low := INF
	var high := -INF
	var sea := float(w.map.seaLevel) + 1.6
	var half: float = float(w.map.mapSize) * 0.5 - 6.0
	for u in [-0.5, 0.0, 0.5]:
		for v in [-0.5, -0.25, 0.0, 0.25, 0.5]:
			var p: Vector2 = middle + along * (u * size.x) + across * (v * size.y)
			var x: float = centre.x + p.x
			var z: float = centre.z + p.y
			if absf(x) > half or absf(z) > half or taken.has(w.logistics.world_hex(Vector3(x, 0, z))): return false
			var h: float = w.height_at(x, z)
			low = minf(low, h)
			high = maxf(high, h)
	if low < sea or high - low > STEEP: return false
	var at := Vector3(centre.x + middle.x, 0, centre.z + middle.y)
	if w.deposit_near(at, 14.0) != null: return false
	var grid: Dictionary = preload("res://scripts/site_clearing.gd")._tree_grid(w)
	var cell: float = preload("res://scripts/site_clearing.gd").TREE_CELL
	var trees := 0
	for cx in range(floori((at.x - 11.0) / cell), floori((at.x + 11.0) / cell) + 1):
		for cz in range(floori((at.z - 11.0) / cell), floori((at.z + 11.0) / cell) + 1):
			for k: Vector2 in grid.get(Vector2i(cx, cz), []):
				var d := k - Vector2(at.x, at.z)
				if not w.tree_parts[k].is_empty() and absf(d.dot(along)) < size.x * 0.5 and absf(d.dot(across)) < size.y * 0.5: trees += 1
	return trees <= 2      # (an old oak or two in a field is let be)

## UV: metres across the rows and along them; UV2: how far from the parcel's edge; colour: kind and tone.
func _parcel(st: SurfaceTool, centre: Vector3, middle: Vector2, along: Vector2, across: Vector2, size: Vector2, kind: int, tone: float) -> void:
	var nu := ceili(size.x / STEP)
	var nv := ceili(size.y / STEP)
	var points := []
	for a in range(nu + 1):
		var row := []
		for c in range(nv + 1):
			var u := (float(a) / nu - 0.5) * size.x
			var v := (float(c) / nv - 0.5) * size.y
			var p := middle + along * u + across * v
			row.append([Vector3(p.x, w.height_at(centre.x + p.x, centre.z + p.y) + 0.07 - centre.y, p.y), Vector2(u, v), Vector2(size.x * 0.5 - absf(u), size.y * 0.5 - absf(v))])
		points.append(row)
	st.set_color(Color(kind / 8.0, tone, 0.0))
	for a in range(nu):
		for c in range(nv):
			for v in [points[a][c], points[a + 1][c], points[a][c + 1], points[a][c + 1], points[a + 1][c], points[a + 1][c + 1]]:
				var p: Vector3 = v[0]
				st.set_normal(w.normal_at(centre.x + p.x, centre.z + p.z))
				st.set_uv(v[1])
				st.set_uv2(v[2])
				st.add_vertex(p)

func _paint() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = preload("res://shaders/fields.gdshader")
		_material.set_shader_parameter("dirt_tex", load("res://assets/terrain/dirt_color.jpg"))
		_material.set_shader_parameter("noise_tex", w.noise_texture)
		_material.set_shader_parameter("aridity", smoothstep(0.6, 0.95, float(w.climate.x)))
	return _material

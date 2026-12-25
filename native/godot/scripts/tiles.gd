extends RefCounted
## A large grid surface (the land, the sea) cut into square tiles, so that the camera and each shadow cascade draw only the tiles they
## see: in one piece, a view of a single street drew the whole island, and drew it again for every cascade. Tiles share the
## vertices along their edges, so nothing shows where they meet.
const QUADS := 40                      # quads along a tile's side

## Tiles of a `wide` x `deep` grid of vertices, as children of `parent` with its material. `grid`: the mesh arrays of the whole grid,
## row by row, without indices. `wanted` (optional): asked for each tile's rectangle of vertices whether it is needed at all.
static func lay(parent: MeshInstance3D, grid: Array, wide: int, deep: int, wanted := Callable()) -> Array:
	var tiles := []
	var r0 := 0
	while r0 < deep - 1:
		var r1 := mini(r0 + QUADS, deep - 1)
		var c0 := 0
		while c0 < wide - 1:
			var c1 := mini(c0 + QUADS, wide - 1)
			if not wanted.is_valid() or wanted.call(Rect2i(c0, r0, c1 - c0, r1 - r0)):
				tiles.append(_tile(parent, grid, wide, c0, c1, r0, r1))
			c0 = c1
		r0 = r1
	return tiles

static func _tile(parent: MeshInstance3D, grid: Array, wide: int, c0: int, c1: int, r0: int, r1: int) -> MeshInstance3D:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	for kind in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV]:
		if grid[kind] == null: continue
		var part = grid[kind].slice(r0 * wide + c0, r0 * wide + c1 + 1)
		for r in range(r0 + 1, r1 + 1): part.append_array(grid[kind].slice(r * wide + c0, r * wide + c1 + 1))
		arrays[kind] = part
	arrays[Mesh.ARRAY_INDEX] = _quads(c1 - c0, r1 - r0)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var tile := MeshInstance3D.new()
	tile.mesh = mesh
	tile.material_override = parent.material_override
	tile.cast_shadow = parent.cast_shadow
	tile.layers = parent.layers
	tile.name = "%d_%d" % [c0, r0]
	parent.add_child(tile)
	return tile

static var _index := {}
static func _quads(across: int, down: int) -> PackedInt32Array:
	var key := Vector2i(across, down)
	if not _index.has(key):
		var out := PackedInt32Array()
		out.resize(across * down * 6)
		var k := 0
		var n := across + 1
		for r in down:
			for c in across:
				var a := r * n + c
				out[k] = a; out[k + 1] = a + 1; out[k + 2] = a + n
				out[k + 3] = a + 1; out[k + 4] = a + n + 1; out[k + 5] = a + n
				k += 6
		_index[key] = out
	return _index[key]

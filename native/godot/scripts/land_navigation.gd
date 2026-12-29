extends RefCounted
## Routes over land on the 4 m walk grid (world.nav_open), by the engine's own grid search.
## The walk grid used to be a navigation mesh of the engine: every new building, anyone's, made it join its hundred thousand cells
## again, and the game stood still for 0.6 to 1.2 seconds on the big maps. Here a building only marks its own cells, and a route
## across the biggest map takes a millisecond or two.
const STEP := 4.0
const REMEMBERED := 20.0      # seconds for which a place that cannot be reached is not searched for afresh

var world: Node
var grid := AStarGrid2D.new()
var n := 0                    # cells along a side
var half := 0.0
var _nearest := {}            # goal cell -> [the cell nearest to it that can be reached, until when that holds]

func setup(w: Node, cells: int) -> void:
	world = w
	n = cells
	half = float(w.map.mapSize) * 0.5
	grid.region = Rect2i(0, 0, n, n)
	grid.cell_size = Vector2(STEP, STEP)
	grid.offset = Vector2(STEP * 0.5 - half, STEP * 0.5 - half)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.update()
	take(Rect2i(0, 0, n, n))

## Takes in the walk cells of `part` as they are now.
func take(part: Rect2i) -> void:
	part = part.intersection(Rect2i(0, 0, n, n))
	var open: PackedByteArray = world.nav_open
	for r in range(part.position.y, part.end.y):
		for c in range(part.position.x, part.end.x):
			var id := Vector2i(c, r)
			var solid := open[r * n + c] == 0
			if grid.is_point_solid(id) != solid: grid.set_point_solid(id, solid)

## Another match on the same map: its clock starts afresh.
func forget() -> void:
	_nearest.clear()

func cell(p: Vector3) -> Vector2i:
	return Vector2i(clampi(floori((p.x + half) / STEP), 0, n - 1), clampi(floori((p.z + half) / STEP), 0, n - 1))

## The open cell nearest to `p`, looked for outwards from it; (-1, -1) when there is none within `reach` cells.
func open_cell(p: Vector3, reach := 60) -> Vector2i:
	var at := cell(p)
	if not grid.is_point_solid(at): return at
	var best := Vector2i(-1, -1)
	var best_d := INF
	for ring in range(1, reach + 1):
		if float(ring - 1) * STEP > best_d: break
		for k in range(-ring, ring + 1):
			for id: Vector2i in [at + Vector2i(k, -ring), at + Vector2i(k, ring), at + Vector2i(-ring, k), at + Vector2i(ring, k)]:
				if id.x < 0 or id.y < 0 or id.x >= n or id.y >= n or grid.is_point_solid(id): continue
				var d := Vector2(p.x, p.z).distance_to(inside(id, p))
				if d < best_d:
					best_d = d
					best = id
	return best

## The point of a cell nearest to `p`.
func inside(id: Vector2i, p: Vector3) -> Vector2:
	var middle := grid.get_point_position(id)
	return Vector2(clampf(p.x, middle.x - 1.9, middle.x + 1.9), clampf(p.z, middle.y - 1.9, middle.y + 1.9))

func ground(p: Vector2) -> Vector3:
	return Vector3(p.x, world.height_at(p.x, p.y), p.y)

## The corners of the way from `from` to `to`, both ends with it. When `to` cannot be reached it leads to the nearest place that
## can; empty when there is no open ground about.
func route(from: Vector3, to: Vector3) -> PackedVector3Array:
	var a := open_cell(from)
	var b := open_cell(to)
	if a.x < 0 or b.x < 0: return PackedVector3Array()
	var goal := b
	var known = _nearest.get(b)
	if known != null and world.game_time < known[1] and not grid.is_point_solid(known[0]): goal = known[0]
	var ids := grid.get_id_path(a, goal, true)
	if ids.is_empty(): return PackedVector3Array()
	var last: Vector2i = ids[ids.size() - 1]
	if last != goal:
		# A search that fails has looked over the whole of this land: remember what it found.
		if _nearest.size() > 200: _nearest.clear()
		_nearest[b] = [last, world.game_time + REMEMBERED]
	var out := PackedVector3Array([from if a == cell(from) else ground(inside(a, from))])
	# Only the cells where the way turns; the straight runs between them are open by nature.
	for i in range(1, ids.size() - 1):
		if ids[i] - ids[i - 1] != ids[i + 1] - ids[i]: out.append(ground(grid.get_point_position(ids[i])))
	out.append(ground(inside(last, to)))
	return out

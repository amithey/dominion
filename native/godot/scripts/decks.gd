extends RefCounted
## Ships as air bases: where aircraft stand on each, which can land there, and the lane they take off along and land on.
##
## In life a frigate or a destroyer takes one helicopter on the pad at her stern, a landing ship two or more; a carrier takes
## helicopters and jump jets anywhere, and other aircraft only if they are built for her: a hook and a stressed nose wheel for a
## catapult and wires (USA, France, China's Fujian), a light load for a ski-jump (STOBAR: India, Russia, China's older ships).
## Aircraft on deck move with the ship, and are lost with her.
##
## Positions are in the ship's own space (+z the bow, +x to port), in metres; the height comes from the model itself, measured
## once for each (`_height`), so that wheels stand on the plate of every class of ship.

## spots: where aircraft stand. lane: [x, z of its stern end, z of the bow]. scale: aircraft are drawn larger than ships in the
## game, so they shrink as they come aboard (a helicopter would hide a frigate's stern).
const LAYOUT := {
	"carrier": {"spots": [Vector3(-1.5, 0, -11.2), Vector3(-1.5, 0, 1.0)], "lane": [-0.4, -11.0, 14.0], "scale": 0.36},
	"landingShip": {"spots": [Vector3(0, 0, -6.4)], "scale": 0.5},
	"asFrigate": {"spots": [Vector3(0, 0, -5.6)], "scale": 0.42},
	"destroyer": {"spots": [Vector3(0, 0, -6.6)], "scale": 0.42},
	"type45": {"spots": [Vector3(0, 0, -6.6)], "scale": 0.42},
	"aegisCruiser": {"spots": [Vector3(0, 0, -7.4)], "scale": 0.42},
}
const GEAR := 0.12   # an aircraft's model stands this high above the plate, at full size

static var _heights := {}

static func takes(ship: Dictionary, rotary: bool, frame) -> bool:
	if rotary:
		return true
	if ship.key != "carrier" or frame == null:
		return false
	return "stovl" in frame.traits or "cat" in frame.traits or "ski" in frame.traits

static func scale_on(ship: Dictionary) -> float:
	return float(LAYOUT[ship.key].scale)

static func lane_length(ship: Dictionary) -> float:
	var lane: Array = LAYOUT[ship.key].get("lane", [0.0, -5.0, 5.0])
	return float(lane[2]) - float(lane[1])

## A point of the ship's plate, in the world: `local` across and along, its height from the model.
static func point(_world: Node, ship: Dictionary, local: Vector3) -> Vector3:
	var up := height(ship, local.x, local.z) + GEAR * scale_on(ship)
	return (ship.node.global_transform as Transform3D) * Vector3(local.x, up, local.z)

## Along the lane: 0 its stern end, 1 the bow.
static func lane_point(world: Node, ship: Dictionary, share: float) -> Vector3:
	var lane: Array = LAYOUT[ship.key].get("lane", [0.0, -5.0, 5.0])
	return point(world, ship, Vector3(float(lane[0]), 0, lerpf(float(lane[1]), float(lane[2]), share)))

## How steeply the deck rises there (a ski-jump at the bow).
static func slope(world: Node, ship: Dictionary, share: float) -> float:
	var lane: Array = LAYOUT[ship.key].get("lane", [0.0, -5.0, 5.0])
	var z := lerpf(float(lane[1]), float(lane[2]), share)
	return clampf(atan2(height(ship, lane[0], z) - height(ship, lane[0], z - 1.5), 1.5), 0.0, 0.35)

## The top of the deck at (x, z) of the ship's own space, smoothed over a metre each way.
static func height(ship: Dictionary, x: float, z: float) -> float:
	var row := _row(ship, x)
	if row.is_empty():
		return 1.2
	var from: int = row.from
	var tops: PackedFloat32Array = row.tops
	var at := clampf(z - from, 0.0, tops.size() - 1.001)
	var i := floori(at)
	return lerpf(tops[i], tops[i + 1], at - i)

## The deck's height metre by metre along the line at `x`, from the triangles of the ship's model. Masts, cranes and the island
## beside the line are left out by looking only at what lies flat.
static func _row(ship: Dictionary, x: float) -> Dictionary:
	var id := "%s|%.1f" % [str(ship.get("model_file", ship.key + str(ship.owner))) if ship.get("model_file") != null else "%s%d" % [ship.key, int(ship.owner)], x]
	if _heights.has(id):
		return _heights[id]
	var half := float(ship.get("length", 14.0)) * 0.5
	var from := floori(-half)
	var tops := PackedFloat32Array()
	tops.resize(ceili(half) - from + 1)
	tops.fill(-1.0)
	var root: Transform3D = (ship.node.global_transform as Transform3D).affine_inverse()
	for mesh_node in ship.get("shadow_meshes", []):
		if not is_instance_valid(mesh_node) or mesh_node.mesh == null or not mesh_node.is_inside_tree():
			continue
		if str(mesh_node.get_parent().name).begins_with("DeckPlane") or str(mesh_node.name).begins_with("DeckPlane"):
			continue
		var place: Transform3D = root * mesh_node.global_transform
		var faces: PackedVector3Array = mesh_node.mesh.get_faces()
		for t in range(0, faces.size(), 3):
			var a := place * faces[t]
			var b := place * faces[t + 1]
			var c := place * faces[t + 2]
			if maxf(a.x, maxf(b.x, c.x)) < x or minf(a.x, minf(b.x, c.x)) > x:
				continue
			var normal := (b - a).cross(c - a)
			if absf(normal.y) < normal.length() * 0.86:
				continue
			var z0 := minf(a.z, minf(b.z, c.z))
			var z1 := maxf(a.z, maxf(b.z, c.z))
			for k in range(ceili(z0), floori(z1) + 1):
				if k - from < 0 or k - from >= tops.size():
					continue
				var y = Geometry3D.ray_intersects_triangle(Vector3(x, 60.0, k), Vector3.DOWN, a, b, c)
				if y != null and y.y > tops[k - from]:
					tops[k - from] = y.y
	# Where the line meets a mast or nothing at all, the plate is what its neighbours say.
	var known: Array = []
	for y in tops:
		if y > 0.2:
			known.append(y)
	var out := {}
	if known.size() >= 3:
		known.sort()
		var plate: float = known[known.size() / 2]
		var last := plate
		for i in range(tops.size()):
			var steep: bool = tops[i] > last + 0.75
			if tops[i] <= 0.2 or steep or tops[i] < plate - 1.2:
				tops[i] = last
			last = tops[i]
		out = {"from": from, "tops": tops}
	_heights[id] = out
	return out

extends Node3D
## Where a building was hit, it is broken there. A round is aimed at the wall it would really meet (aim), and what it
## does to that wall is shown on the spot (strike): a ragged hole opens at the point of impact, its lip shows the core of
## the wall and its bent bars, dust bursts out of it, and pieces of that wall (concrete, brick, timber or sheet metal, in
## the wall's own colour) are thrown out, fall, bounce and lie at its foot. More hits widen the hole or open new ones;
## small arms only chip the face until enough of them have gone home. A building at the end of its strength loses a corner
## of its roof line; a destroyed one comes down from the top (collapse), leaving broken walls over a heap of rubble.
## Repairs close the wounds.
##
## A wound is {at, normal: in the root's space (metres), r: radius, core: colour, stuff: what the wall is made of}, kept
## in b.wounds and saved with the game (state, restore). They are drawn by shaders/building_wound.gdshader, which takes
## the place of the building's own materials on the parts of the model a wound touches, and only on those.
## This is all for show: nothing here changes a building's strength. It has its own random numbers, so the battle's
## are not disturbed.

const Debris := preload("res://scripts/debris.gd")
const SHADER := preload("res://shaders/building_wound.gdshader")
const BModels := preload("res://scripts/building_models.gd")
const Houses := preload("res://scripts/houses.gd")
const MAX_WOUNDS := 8          # as many as the shader takes
const MAX_RADIUS := 3.4
const CHIP_SHARE := 0.03       # small-arms fire breaks through once it has taken this share of the building's strength
const LIE := 55.0              # seconds the thrown pieces lie before they fade
const COLLAPSE_TIME := 2.1

## What a wall is made of, by the role of its material (building_models.gd): [the pieces it breaks into (debris.gd
## SHAPES), the colour of its core].
const STUFF := {
	"masonry": [[0, 1, 1, 0, 2, 2], Color(0.46, 0.43, 0.39)],
	"brick": [[3, 3, 3, 1, 0], Color(0.42, 0.20, 0.14)],
	"timber": [[4, 4, 4, 1], Color(0.33, 0.24, 0.16)],
	"metal": [[5, 5, 5, 4], Color(0.20, 0.20, 0.21)],
	"earth": [[0, 1], Color(0.27, 0.22, 0.16)],
}
const ROLE_STUFF := {
	"brick": "brick", "roof_tile": "brick",
	"wood": "timber", "roof_slate": "timber", "leaf": "timber",
	"metal": "metal", "steel_dark": "metal", "copper": "metal", "gold": "metal", "paint": "metal", "solar": "metal", "glass": "metal", "hazard": "metal", "cladding": "metal",
	"earth": "earth", "turf": "earth", "sandbag": "earth", "gravel": "earth", "camo": "earth", "net": "earth",
}

## Parts of a model that are not the building: its trees and lawns do not fall with it.
const GROUNDS := ["leaf", "turf"]

var w: Node
var rng := RandomNumberGenerator.new()
var _skins := {}                       # the instance id of a material -> its wounded copy
var _falling: Array[Dictionary] = []   # buildings coming down
var _crumbs: Array[Dictionary] = []    # pieces that let go of a wound a moment after the hit
var _hot: Array[Dictionary] = []       # lips that still glow
var _flames: Array[Dictionary] = []    # filmed flames of burning buildings: {node, frames, phase}

func _init(world: Node = null) -> void:
	w = world
	name = "BuildingWounds"
	rng.seed = 20261224

# ---------------------------------------------------------------- the walls

## The parts of a building's model that can be broken: its own meshes, not the small props of its district (they have a
## material of their own over everything).
func walls(b: Dictionary) -> Array:
	if b.has("_walls"):
		return b._walls
	var out := []
	if is_instance_valid(b.get("model")):
		var meshes: Array = b.model.find_children("*", "MeshInstance3D", true, false)
		if b.model is MeshInstance3D:
			meshes.append(b.model)
		for mi: MeshInstance3D in meshes:
			if mi.mesh != null and mi.material_override == null and mi.mesh.get_surface_count() > 0:
				out.append(mi)
	b._walls = out
	return out

## The building's walls in the world: a box round them.
func bounds(b: Dictionary) -> AABB:
	var box := AABB()
	var first := true
	for mi: MeshInstance3D in walls(b):
		var part := mi.global_transform * mi.get_aabb()
		box = part if first else box.merge(part)
		first = false
	return box if not first else AABB(b.root.global_position - Vector3(1, 0, 1), Vector3(2, 2, 2))

## The first wall a line from `from` along `dir` meets within `reach` metres: {at, normal, mesh, face}, or {}.
func meet(b: Dictionary, from: Vector3, dir: Vector3, reach := 200.0) -> Dictionary:
	var best := {}
	var nearest := reach
	dir = dir.normalized()
	for mi: MeshInstance3D in walls(b):
		var inv := mi.global_transform.affine_inverse()
		var o := inv * from
		var d := (inv.basis * dir).normalized()
		if mi.get_aabb().grow(0.05).intersects_ray(o, d) == null:
			continue
		var soup := mi.mesh.generate_triangle_mesh()
		if soup == null:
			continue
		# A lamp post, a tree or a shutter in the way is not a wall: where the line leaves it again at once, go on.
		var hit := soup.intersect_ray(o, d)
		var scale := maxf(mi.global_transform.basis.get_scale().x, 0.001)
		# (Nor is a house of the block that has fallen.)
		for skip in range(16 if Houses.broken(b) else 6):
			if hit.is_empty() or not (Houses.gone(b, b.root.to_local(mi.global_transform * Vector3(hit.position))) or _flimsy(mi, int(hit.get("face_index", 0)), soup, hit.position, d, scale)):
				break
			hit = soup.intersect_ray(Vector3(hit.position) + d * 0.02 / scale, d)
		if hit.is_empty():
			continue
		var at: Vector3 = mi.global_transform * Vector3(hit.position)
		var far := from.distance_to(at)
		if far < nearest and (at - from).dot(dir) > 0.0:
			nearest = far
			var n: Vector3 = (inv.basis.transposed() * Vector3(hit.normal)).normalized()
			best = {"at": at, "normal": n if n.dot(dir) < 0.0 else -n, "mesh": mi, "face": int(hit.get("face_index", 0))}
	return best

func _flimsy(mi: MeshInstance3D, face: int, soup: TriangleMesh, at: Vector3, d: Vector3, scale: float) -> bool:
	if _role(mi, face) in ["leaf", "banner", "paint"]:
		return true
	var next := soup.intersect_ray(at + d * 0.02 / scale, d)
	if next.is_empty() or (Vector3(next.position) - at).length() * scale > 0.42:
		return false
	# Thin: a wall all the same if it goes on to the sides; a post or a rail if it does not.
	var side := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized() * 0.5 / scale
	var up := side.cross(d)
	var on := 0
	for off in [side, -side, up, -up]:
		var beside := soup.intersect_ray(at + off - d * 0.5 / scale, d)
		if not beside.is_empty() and (Vector3(beside.position) - at - off).length() * scale < 0.9:
			on += 1
	return on < 3

## Points scattered over the building's walls and roofs, each {at, normal} in the root's space: marks to aim at (a farm or
## a street of houses is mostly gaps: a line through its middle meets nothing).
func _marks(b: Dictionary) -> Array:
	if b.has("_marks"):
		return b._marks
	var out := []
	var back: Transform3D = b.root.global_transform.affine_inverse()
	var tall := maxf(bounds(b).end.y - b.root.global_position.y, 1.0)
	for mi: MeshInstance3D in walls(b):
		var faces := mi.mesh.get_faces()
		var count := faces.size() / 3
		if count == 0:
			continue
		var to_root := back * mi.global_transform
		for k in range(60):
			var f := rng.randi() % count
			var p: Vector3 = to_root * faces[f * 3]
			var q: Vector3 = to_root * faces[f * 3 + 1]
			var r: Vector3 = to_root * faces[f * 3 + 2]
			var n := (r - p).cross(q - p)
			if n.length() < 1.2 or _role(mi, f) in GROUNDS:   # (twice the area: a shutter or a railing is no mark)
				continue
			var u := rng.randf()
			var v := rng.randf() * (1.0 - u)
			var at := p + (q - p) * u + (r - p) * v
			if at.y > 0.8 and at.y < maxf(tall * 0.75, 3.0) and Vector2(at.x, at.z).length() < float(b.footprint) * 0.6:
				out.append({"at": at, "normal": n.normalized()})
	b._marks = out
	return out

func _mark(b: Dictionary, from: Vector3, steep: float) -> Vector3:
	var marks := _marks(b)
	var toward: Vector3 = b.root.to_local(from).normalized()
	if steep > 0.0:
		toward = (toward * (1.0 - steep) + Vector3.UP * steep).normalized()
	for turn in range(12):
		if marks.is_empty():
			break
		var m: Dictionary = marks[rng.randi() % marks.size()]
		if (m.normal as Vector3).dot(toward) > 0.25:
			return b.root.to_global(m.at)
	return b.root.global_position + Vector3.UP * clampf((bounds(b).end.y - b.root.global_position.y) * 0.4, 1.0, 5.0)

## Where a round fired from `from` at building `b` lands: on the wall that faces it, not in the middle of the house.
## steep: how far it comes down from above (0: flat, 1: straight down, onto the roof).
func aim(b: Dictionary, from: Vector3, steep := 0.0) -> Vector3:
	var mark: Vector3
	var flat: Vector3
	var hit := {}
	for turn in range(3):            # (a mark between columns or under a gable can have no wall behind it: another one, then)
		mark = _mark(b, from, steep)
		flat = Vector3(mark.x - from.x, 0.0, mark.z - from.z).normalized()
		var dir := (mark - from).normalized().lerp((flat * (1.0 - steep) + Vector3.DOWN * (0.25 + steep)).normalized(), clampf(steep * 2.0, 0.0, 1.0)).normalized()
		hit = meet(b, mark - dir * (float(b.footprint) + 12.0), dir)
		if not hit.is_empty():
			break
	var at: Vector3 = hit.at if not hit.is_empty() else mark - flat * float(b.footprint) * 0.35
	return at

# ---------------------------------------------------------------- a hit

## A living building was struck (world.damage): `source` is who or what struck it, with hit_at (where the round burst)
## and hit_dir (the way it flew) when it is known, and the munition.
func strike(b: Dictionary, amount: float, source: Dictionary) -> void:
	if not b.get("built", false) or b.get("dead", false) or walls(b).is_empty():
		return
	var munition: String = str(source.get("munition", "")) if source.has("hit_at") else ""
	var strategic: bool = str(source.get("key", "")) == "missile" and source.has("missile_key")
	var share := amount / maxf(float(b.max_hp), 1.0)
	var size := clampf(0.5 + share * 5.0, 0.5, 1.6)
	if strategic:
		size = clampf(1.2 + share * 3.0, 1.2, 3.0)
	elif munition != "" and munition != "bullet":
		size = clampf(float(preload("res://scripts/firepower.gd").profile(munition).fx), 0.4, 2.2)
	var hit := _find(b, source)
	if hit.is_empty():
		return
	var small: bool = munition == "bullet" or munition == "laser"
	if small:
		# Bullets chip the face; when enough have gone home they are through.
		b._chips = float(b.get("_chips", 0.0)) + share
		if float(b._chips) < CHIP_SHARE:
			_spall(b, hit, 0.3, 2)
			return
		b._chips = 0.0
		size = 0.3
	var tall := bounds(b).size.y
	var r := 0.42 if small else clampf(0.35 + 1.0 * pow(size, 1.1), 0.4, minf(MAX_RADIUS, maxf(tall * 0.38, 0.8)))
	if hit.has("off"):
		r *= 0.7   # a burst beside it, not on it
	if w != null and w.get("quarters") != null:
		w.quarters.struck(b, hit, amount)   # that section of the building is weaker (close_quarters.gd)
	if w != null and w.get("houses") != null:
		w.houses.struck(b, b.root.to_local(hit.at), amount)   # and that house of the block (houses.gd)
	_open(b, hit, r)
	_later(b)
	_burst(b, hit, r)
	if not small:
		_warm(b, hit)
	if strategic:
		# A great blast breaks the whole side that faces it.
		for i in range(2):
			var more := _find(b, source, 0.9)
			if not more.is_empty():
				_open(b, more, r * rng.randf_range(0.6, 0.9))
				_burst(b, more, r * 0.7)

## Did a burst at `at` go off in or on building `b`?
func holds(b: Dictionary, at: Vector3) -> bool:
	var off := flat_gap(b, at)
	return off < float(b.footprint) * 0.5 or (off < 26.0 and bounds(b).grow(0.4).has_point(at))

func flat_gap(b: Dictionary, at: Vector3) -> float:
	return Vector2(b.root.global_position.x - at.x, b.root.global_position.z - at.z).length()

## The wall a round flying along `dir` meets when it bursts at `at` in or on building `b` ({} when none): firepower.gd shows
## the burst there.
func struck(b: Dictionary, at: Vector3, dir: Vector3) -> Dictionary:
	return _find(b, {"hit_at": at, "hit_dir": dir})

## The holes are drawn at the next step, three buildings at a time: a barrage does not redraw a building for every shell.
var _stale: Array[Dictionary] = []
func _later(b: Dictionary) -> void:
	if not b.get("_stale", false):
		b._stale = true
		_stale.append(b)

## Which wall was struck, and where: {at, normal, mesh, face} ({} when the round met nothing). `stray` spreads it.
func _find(b: Dictionary, source: Dictionary, stray := 0.0) -> Dictionary:
	var centre: Vector3 = b.root.global_position
	var box := bounds(b)
	var tall := maxf(box.end.y - centre.y, 1.0)
	var at: Vector3
	var dir: Vector3
	var beside := false
	if source.has("hit_at"):
		at = source.hit_at
		dir = source.get("hit_dir", Vector3.ZERO)
		if not holds(b, at):
			# It burst beside the building: the blast strikes the side that faces it.
			beside = true
			dir = centre + Vector3.UP * tall * rng.randf_range(0.15, 0.5) - at
	elif is_instance_valid(source.get("node")) and source.node is Node3D and source.node.is_inside_tree():
		at = aim(b, source.node.global_position)
		dir = at - (source.node as Node3D).global_position
	else:
		var a := rng.randf() * TAU
		dir = Vector3(cos(a), -0.15, sin(a))
		at = centre + Vector3.UP * tall * rng.randf_range(0.2, 0.6)
	if dir.length() < 0.1:
		dir = centre + Vector3.UP * 2.0 - at if (centre - at).length() > 0.5 else Vector3.DOWN
	dir = dir.normalized()
	if stray > 0.0:
		dir = (dir + Vector3(rng.randf_range(-stray, stray), rng.randf_range(-0.2, 0.2), rng.randf_range(-stray, stray)) * 0.5).normalized()
	var hit := {}
	for turn in range(4):
		var way := dir
		var through := at
		if turn > 0:
			# It slipped past a gable or between two wings: look for the wall near by.
			way = Vector3(dir.x, minf(dir.y, -0.05), dir.z).normalized()
			through = _mark(b, centre - way * 60.0, 0.0)
		hit = meet(b, through - way * (float(b.footprint) * 1.2 + 14.0), way)
		if not hit.is_empty() and hit.at.y > centre.y + 0.45:
			break
		hit = {}
	if beside and not hit.is_empty():
		hit.off = true
	return hit

## Opens a wound at `hit`, or widens the one that is already there.
func _open(b: Dictionary, hit: Dictionary, r: float) -> void:
	if not b.has("wounds"):
		b.wounds = []
	var here: Vector3 = b.root.to_local(hit.at)
	var cap := minf(MAX_RADIUS, maxf(bounds(b).size.y * 0.45, 0.9))
	var near = null
	var gap := INF
	for wound in b.wounds:
		var d: float = (wound.at as Vector3).distance_to(here)
		if d < gap:
			gap = d
			near = wound
	b.wound_deficit = maxf(float(b.max_hp) - float(b.hp), 1.0)
	if near != null and (gap < float(near.r) * 0.75 or b.wounds.size() >= MAX_WOUNDS):
		if gap < float(near.r) * 1.6:
			near.at = (near.at as Vector3).lerp(here, 0.25)
		# (a weapon widens a hole to about twice what it makes by itself: rifles never open a barn door)
		near.r = maxf(near.r, minf(sqrt(near.r * near.r + r * r * 0.45), minf(cap, r * 2.2)))
		return
	var stuff := stuff_of(hit)
	b.wounds.append({"at": here, "normal": (b.root.global_transform.basis.inverse() * Vector3(hit.normal)).normalized(), "r": r, "stuff": stuff})

## What the wall at `hit` is made of: a row of STUFF.
func stuff_of(hit: Dictionary) -> String:
	return ROLE_STUFF.get(_role(hit.mesh, hit.face), "masonry")

## The role (building_models.gd) of a triangle of a wall.
func _role(mi: MeshInstance3D, face: int) -> String:
	var left := face
	for s in range(mi.mesh.get_surface_count()):
		var arrays_len: int = mi.mesh.surface_get_array_index_len(s) if mi.mesh is ArrayMesh else 0
		if arrays_len == 0 and mi.mesh is ArrayMesh:
			arrays_len = mi.mesh.surface_get_array_len(s)
		if left < arrays_len / 3 or s == mi.mesh.get_surface_count() - 1:
			var m: Material = mi.mesh.surface_get_material(s)
			return m.resource_name if m != null else ""
		left -= arrays_len / 3
	return ""

func _colour(b: Dictionary, stuff: String) -> Color:
	var c: Color = STUFF[stuff][1]
	return c.darkened(0.08) if stuff == "masonry" else c

## Pieces of the wall fly out of a fresh wound, dust jets from it, and for a moment more keeps letting go.
func _burst(b: Dictionary, hit: Dictionary, r: float) -> void:
	var low: bool = preload("res://scripts/graphics_levels.gd").sparse(w)
	_spall(b, hit, r, int((5.0 + 9.0 * r) * (0.5 if low else 1.0)))
	if w.get("effects") != null:
		w.effects.wall_burst(hit.at, hit.normal, r, _dust(stuff_of(hit)))
	for i in range(int((2.0 + 2.5 * r) * (0.5 if low else 1.0))):
		_crumbs.append({"t": rng.randf_range(0.35, 2.4), "b": b, "hit": hit, "r": r})

func _dust(stuff: String) -> Color:
	return Color(STUFF[stuff][1]).lerp(Color(0.56, 0.52, 0.46), 0.6)

## Throws `count` pieces of the wall at `hit`, out along its face, from anywhere in a hole of radius `r`.
func _spall(b: Dictionary, hit: Dictionary, r: float, count: int, force := 1.0) -> void:
	if w.get("effects") == null or w.effects.get("debris") == null:
		return
	var stuff := stuff_of(hit)
	var shapes: Array = STUFF[stuff][0]
	var colour := _colour(b, stuff)
	var n: Vector3 = hit.normal
	var side := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
	var up := side.cross(n)
	var opts := {"stay": LIE, "yard": b.root.global_position + Vector3.UP * 0.1, "yard_reach": 9.5 if b.has("pad") else float(b.footprint) * 0.55}
	for i in range(count):
		var a := rng.randf() * TAU
		var spread := sqrt(rng.randf())
		var out := side * cos(a) + up * sin(a)
		# A few big pieces that drop close, many small ones that fly far.
		var k := rng.randf()
		var size := clampf(r * lerpf(0.16, 0.62, k * k * k), 0.12, 1.7)
		var speed := lerpf(10.0, 3.0, k * k) * (0.7 + 0.3 * minf(r, 2.0)) * force
		var vel := (n * rng.randf_range(0.5, 1.0) + out * spread * 0.55 + Vector3.UP * rng.randf_range(0.0, 0.5)) * speed
		w.effects.debris.launch(int(shapes[rng.randi() % shapes.size()]), Vector3(hit.at) + out * spread * r * 0.7 + n * 0.25, vel, size, colour, opts)

func _warm(b: Dictionary, hit: Dictionary) -> void:
	_hot = _hot.filter(func(h): return not is_same(h.b, b))
	_hot.append({"b": b, "at": b.root.to_local(hit.at), "heat": 1.0})
	_heat(b, b.root.to_local(hit.at), 1.0)

func _heat(b: Dictionary, at: Vector3, heat: float) -> void:
	for mi: MeshInstance3D in b.get("_wounded", []):
		if is_instance_valid(mi):
			var p: Vector3 = mi.global_transform.affine_inverse() * (b.root.global_transform * at)
			_tell(mi, "hot", Vector4(p.x, p.y, p.z, heat))

## The building is near its end: the corner of the roof line over its worst wound breaks away.
func shed_corner(b: Dictionary) -> void:
	if not b.get("built", false) or walls(b).is_empty() or b.get("wounds", []).is_empty():
		return
	var worst: Dictionary = b.wounds[0]
	for wound in b.wounds:
		if wound.r > worst.r:
			worst = wound
	var box := bounds(b)
	var from: Vector3 = b.root.to_global(worst.at)
	var centre: Vector3 = b.root.global_position
	var out := Vector3(from.x - centre.x, 0, from.z - centre.z)
	out = out.normalized() if out.length() > 0.3 else Vector3.RIGHT.rotated(Vector3.UP, rng.randf() * TAU)
	out = out.rotated(Vector3.UP, rng.randf_range(-0.6, 0.6))
	var way := (-out * 0.55 + Vector3.DOWN).normalized()
	var hit := meet(b, centre + out * float(b.footprint) * 0.26 + Vector3.UP * (box.end.y - centre.y) - way * 6.0, way)
	if hit.is_empty() or hit.at.y < centre.y + 1.2:
		return
	var r := clampf(box.size.y * 0.22, 0.9, 2.6)
	_open(b, hit, r)
	refresh(b)
	hit.normal = (Vector3(hit.normal) + out).normalized()
	_burst(b, hit, r)

# ---------------------------------------------------------------- how it is drawn

## How far the wounds have been closed by repairs: 1 as they were struck, 0 made good.
func _open_share(b: Dictionary) -> float:
	return clampf((float(b.max_hp) - float(b.hp)) / maxf(float(b.get("wound_deficit", 1.0)), 1.0), 0.0, 1.0)

## Puts the wounded skin on the parts of the model that a wound touches, and their own materials on the rest.
## (building_fires.gd calls it whenever it has changed the building's materials.)
func refresh(b: Dictionary) -> void:
	if not is_instance_valid(b.get("root")) or not b.root.is_inside_tree():
		return
	var wounds: Array = b.get("wounds", [])
	var open := _open_share(b)
	if not wounds.is_empty() and open <= 0.001 and not b.get("dead", false):
		wounds.clear()
	b._open = open
	var coming_down: bool = b.has("_ruin")
	var houses := Houses.broken(b)
	var touched := []
	var before: Array = b.get("_wounded", [])
	for mi: MeshInstance3D in walls(b):
		if not is_instance_valid(mi):
			continue
		var inv := mi.global_transform.affine_inverse()
		var scale := maxf(mi.global_transform.basis.get_scale().x, 0.001)
		var box := mi.get_aabb()
		var mine: Array[Vector4] = []
		for wound in wounds:
			var p: Vector3 = inv * (b.root.global_transform * Vector3(wound.at))
			if box.grow(float(wound.r) * 2.2 / scale).has_point(p):
				mine.append(Vector4(p.x, p.y, p.z, float(wound.r) * open))
		if mine.is_empty() and not coming_down and not houses:
			if mi in before:
				_undress(b, mi)
			continue
		touched.append(mi)
		if not mi in before:
			_dress(b, mi)
		for i in range(MAX_WOUNDS):
			_tell(mi, "wound_%d" % i, mine[i] if i < mine.size() else Vector4.ZERO)
		if coming_down:
			_tell(mi, "ruin", b._ruin)
		else:
			_tell(mi, "ruin", Vector4(1.0e6, 0.0, 0.0, b.root.global_position.y))
	b._wounded = touched
	tell_houses(b)
	_lips(b, open)

## How high each house of the block still stands (houses.gd).
func tell_houses(b: Dictionary) -> void:
	if not b.has("_cuts"):
		return
	for mi: MeshInstance3D in b.get("_wounded", []):
		if not is_instance_valid(mi):
			continue
		for s in range(mi.mesh.get_surface_count()):
			var m := mi.get_surface_override_material(s) as ShaderMaterial
			if m != null and m.has_meta("over"):
				m.set_shader_parameter("house_cut", b._cuts)

## building_fires.gd has just set the building's materials (its stage of damage): the wounded parts take them on.
func redress(b: Dictionary) -> void:
	b._wounded = []
	refresh(b)

func _dress(b: Dictionary, mi: MeshInstance3D) -> void:
	for s in range(mi.mesh.get_surface_count()):
		var m: Material = mi.get_surface_override_material(s)
		var plain: Material = mi.mesh.surface_get_material(s)
		var grows: bool = plain != null and plain.resource_name in GROUNDS
		var flies: bool = plain != null and plain.resource_name == "banner"      # its flag flies until the building falls
		if (grows or flies) and not b.has("_ruin") and not Houses.broken(b):
			continue
		if m == null:
			m = plain
		if BModels.plain(m) is BaseMaterial3D:
			# A copy for this wall alone: the engine's per-instance uniforms run out in a big match (4,096 meshes).
			mi.set_surface_override_material(s, skin(m, plain.resource_name if plain != null else "").duplicate())

## Tells every wounded surface of a wall where its wounds are.
func _tell(mi: MeshInstance3D, what: String, value: Vector4) -> void:
	for s in range(mi.mesh.get_surface_count()):
		var m := mi.get_surface_override_material(s) as ShaderMaterial
		if m == null or not m.has_meta("over"):
			continue
		var plain: Material = mi.mesh.surface_get_material(s)
		if plain != null and plain.resource_name in GROUNDS:
			# The trees round it stand; what grew on its roof comes down with it.
			if what == "ruin":
				m.set_shader_parameter(what, Vector4(maxf(value.x, value.w + 5.0), value.y, 0.0, value.w))
		else:
			m.set_shader_parameter(what, value)

func _undress(_b: Dictionary, mi: MeshInstance3D) -> void:
	for s in range(mi.mesh.get_surface_count()):
		var m: Material = mi.get_surface_override_material(s)
		if m is ShaderMaterial and m.has_meta("over"):
			mi.set_surface_override_material(s, m.get_meta("over"))

## The wounded copy of a material: the same colour, textures and glow, in the shader that can break.
func skin(worn: Material, role := "") -> ShaderMaterial:
	var key := "%d:%s" % [worn.get_instance_id(), role]
	if _skins.has(key):
		return _skins[key]
	var s := ShaderMaterial.new()
	s.shader = SHADER
	s.set_meta("over", worn)
	var m := BModels.plain(worn) as BaseMaterial3D
	BModels.copy_look(m, s)
	if worn != m:
		BModels.age(role, s)               # its stains and rust go on round the hole
	s.set_shader_parameter("uv1_offset", m.uv1_offset)
	s.set_shader_parameter("vertex_colour", 1.0 if m.vertex_color_use_as_albedo else 0.0)
	if m.emission_enabled and not m.has_meta("window"):
		s.set_shader_parameter("emission", m.emission)
		s.set_shader_parameter("emission_energy", m.emission_energy_multiplier)
	s.set_shader_parameter("core", STUFF[ROLE_STUFF.get(role, "masonry")][1])
	_skins[key] = s
	return s

static var _lip_mats := {}
static func _lip_material(stuff: String) -> StandardMaterial3D:
	if not _lip_mats.has(stuff):
		var m: StandardMaterial3D = Debris.material().duplicate()
		m.albedo_color = Color(STUFF[stuff][1]) * 1.25
		m.albedo_texture = load("res://assets/art/materials/gravel_albedo.png")   # grit on every face
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.uv1_scale = Vector3.ONE * 0.4
		_lip_mats[stuff] = m
	return _lip_mats[stuff]

## The broken masonry and bent bars round each hole, and the pieces that lie under it.
func _lips(b: Dictionary, open: float) -> void:
	var old: Node = b.root.get_node_or_null("WoundLips")
	if old != null:
		b.root.remove_child(old)
		old.queue_free()
	if b.get("wounds", []).is_empty() or b.has("_ruin"):
		return
	var holder := Node3D.new()
	holder.name = "WoundLips"
	for i in range(b.wounds.size()):
		var wound: Dictionary = b.wounds[i]
		var r: float = float(wound.r) * open
		if r < 0.45 or not wound.stuff in ["masonry", "brick"]:
			continue
		if not wound.has("lip") or absf(float(wound.get("lip_r", 0.0)) - float(wound.r)) > 0.05:
			wound.lip = _sound(b, wound)
			wound.lip_r = wound.r
		if not wound.lip:
			continue
		var lip := MeshInstance3D.new()
		lip.mesh = Debris.piece("rim_a" if i % 2 == 0 else "rim_b")
		lip.material_override = _lip_material(wound.stuff)
		lip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lip.visibility_range_end = 170.0
		var n: Vector3 = wound.normal
		var side := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
		lip.transform = Transform3D(Basis(side, n, side.cross(n)).rotated(n, float(i) * 1.9).scaled(Vector3.ONE * r * 0.9), wound.at)
		holder.add_child(lip)
	b.root.add_child(holder)

## Is there wall all round the hole (and not a corner or an eave, where a lip would hang in the air)?
func _sound(b: Dictionary, wound: Dictionary) -> bool:
	var n: Vector3 = (b.root.global_transform.basis * Vector3(wound.normal)).normalized()
	var at: Vector3 = b.root.to_global(wound.at)
	var side := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
	var up := side.cross(n)
	for i in range(6):
		var a := TAU * i / 6.0
		var p := at + (side * cos(a) + up * sin(a)) * float(wound.r) * 0.9
		var hit := meet(b, p + n * 0.8, -n, 1.7)
		if hit.is_empty():
			return false
	return true

## The places a burning building burns from: its wounds, worst first, then points on its roof. World space.
func hearths(b: Dictionary, most := 4) -> Array:
	var out := []
	var wounds: Array = b.get("wounds", []).duplicate()
	wounds.sort_custom(func(x, y): return x.r > y.r)
	for wound in wounds:
		if out.size() < most and wound.r > 0.5:
			out.append(b.root.to_global(Vector3(wound.at) + Vector3(wound.normal) * 0.25 - Vector3.UP * float(wound.r) * 0.35))
	if out.size() < most:
		var box := bounds(b)
		var r := RandomNumberGenerator.new()
		r.seed = int(absf(b.root.position.x * 31.0 + b.root.position.z * 17.0))
		for i in range(most * 2):
			if out.size() >= maxi(2, most - 1):
				break
			var a := r.randf() * TAU
			var p: Vector3 = b.root.global_position + Vector3(cos(a), 0, sin(a)) * float(b.footprint) * r.randf_range(0.05, 0.27)
			var hit := meet(b, Vector3(p.x, box.end.y + 1.0, p.z), Vector3.DOWN)
			if not hit.is_empty() and hit.at.y > b.root.global_position.y + 1.5:
				out.append(Vector3(hit.at) - Vector3.UP * 0.2)
	return out

## A filmed flame that runs until its node is freed.
func flame(node: MeshInstance3D, frames: int) -> void:
	_flames.append({"node": node, "frames": frames, "t": rng.randf() * 2.0})

# ---------------------------------------------------------------- coming down

## A destroyed building comes down: broken off lower and lower, throwing pieces and dust, until its broken walls stand
## over a heap of rubble. world.destroy_building calls it once, when the building is already dead.
func collapse(b: Dictionary) -> void:
	if w.get("houses") != null:
		w.houses.razed(b)
	var box := bounds(b)
	var foot: float = b.root.global_position.y
	var tall := maxf(box.end.y - foot, 1.0)
	# It goes over toward the side that was shot away.
	var weak := Vector3.ZERO
	for wound in b.get("wounds", []):
		weak += b.root.global_basis * Vector3(wound.normal.x, 0, wound.normal.z) * float(wound.r)
	var lean := weak.limit_length(3.0) / 3.0 if weak.length() > 0.4 else Vector3.ZERO
	b._ruin = Vector4(box.end.y + 1.5, clampf(tall * 0.12, 0.3, 1.1), 0.25, foot)
	redress(b)
	var stuffs := {}
	for wound in b.get("wounds", []):
		stuffs[wound.stuff] = true
	var probe := meet(b, b.root.global_position + Vector3(float(b.footprint), tall * 0.4, 0.0), Vector3.LEFT)
	var stuff: String = stuff_of(probe) if not probe.is_empty() else "masonry"
	var on_land: bool = not b.def.get("water", false)
	var standing := []
	for mi: MeshInstance3D in b.get("_wounded", []):
		if is_instance_valid(mi): standing.append([mi, mi.global_transform])
	var reach := clampf(maxf(box.size.x, box.size.z) * 0.36, 1.5, 8.0)
	if on_land:
		var heap := MeshInstance3D.new()
		heap.name = "Heap"
		heap.mesh = Debris.piece("heap_a" if rng.randf() < 0.5 else "heap_b")
		heap.material_override = _lip_material(stuff if stuff != "metal" else "masonry")
		heap.rotation.y = rng.randf() * TAU
		heap.scale = Vector3(reach, 0.02, reach)
		heap.position.y = 0.05
		b.root.add_child(heap)
		b._heap = heap
	_falling.append({"b": b, "t": 0.0, "time": COLLAPSE_TIME * clampf(0.7 + tall * 0.035, 0.75, 1.5), "top": box.end.y + 1.0, "end": foot + clampf(tall * 0.2, 0.5, 2.6), "reach": reach,
		"heap": clampf(tall * 0.42, 1.0, reach * 1.1), "stuff": stuff, "owed": 0.0, "dust": 0.0, "land": on_land, "lean": lean, "standing": standing, "tip": 0.11 * clampf(tall / 9.0, 0.3, 1.0), "foot": b.root.global_position})

func _come_down(f: Dictionary, delta: float) -> bool:
	var b: Dictionary = f.b
	if not is_instance_valid(b.root):
		return true
	f.t += delta
	var k: float = minf(f.t / f.time, 1.0)
	# It holds for a breath, then falls faster and faster.
	var fell := smoothstep(0.0, 1.0, k) * k
	var top: float = lerpf(f.top, f.end, fell)
	b._ruin = Vector4(top, b._ruin.y, lerpf(0.25, 0.85, k), b._ruin.w)
	for mi: MeshInstance3D in b.get("_wounded", []):
		if is_instance_valid(mi):
			_tell(mi, "ruin", b._ruin)
	if f.lean != Vector3.ZERO:
		var axis := Vector3.UP.cross(f.lean).normalized()
		var tip := Basis(axis, float(f.tip) * f.lean.length() * k * k)
		for part in f.standing:
			if is_instance_valid(part[0]): part[0].global_transform = Transform3D(tip * part[1].basis, f.foot + tip * (part[1].origin - f.foot))
	if b.has("_heap") and is_instance_valid(b._heap):
		if f.lean != Vector3.ZERO: b._heap.global_position = f.foot + f.lean * f.reach * 0.3 * k + Vector3.UP * 0.05
		b._heap.scale.y = lerpf(0.02, f.heap, smoothstep(0.35, 1.0, k))
	if w.get("effects") == null:
		return k >= 1.0
	var low: bool = preload("res://scripts/graphics_levels.gd").sparse(w)
	f.owed += delta * (22.0 if low else 48.0) / f.time * clampf(f.reach / 3.0, 0.7, 2.0)
	var shapes: Array = STUFF[f.stuff][0]
	var opts := {"stay": LIE, "yard": b.root.global_position + Vector3.UP * 0.1, "yard_reach": 9.5 if b.has("pad") else float(b.footprint) * 0.55}
	while f.owed >= 1.0:
		f.owed -= 1.0
		var a := rng.randf() * TAU
		var out: Vector3 = (Vector3(cos(a), 0, sin(a)) + f.lean * 0.9).normalized()
		var at: Vector3 = b.root.global_position + out * f.reach * rng.randf_range(0.4, 0.95)
		at.y = top + rng.randf_range(-0.3, 0.4)
		w.effects.debris.launch(int(shapes[rng.randi() % shapes.size()]), at, out * rng.randf_range(0.4, 3.6) * (1.0 + f.lean.length() * k) + Vector3.UP * rng.randf_range(-3.0, 3.0),
			lerpf(0.25, 1.15, pow(rng.randf(), 2.5)) * clampf(f.reach / 3.5, 0.8, 1.6), _colour(b, f.stuff), opts)
	f.dust -= delta
	if f.dust <= 0.0:
		f.dust = 0.34
		w.effects.collapse_dust(b.root.global_position, f.reach, _dust(f.stuff), k)
	return k >= 1.0

# ---------------------------------------------------------------- time

func _physics_process(delta: float) -> void:
	step(delta)

func step(delta: float) -> void:
	for i in range(mini(3, _stale.size())):
		var b: Dictionary = _stale.pop_front()
		b._stale = false
		if not b.get("dead", false):
			refresh(b)
	for i in range(_crumbs.size() - 1, -1, -1):
		var c: Dictionary = _crumbs[i]
		c.t -= delta
		if c.t <= 0.0:
			_crumbs.remove_at(i)
			if is_instance_valid(c.b.root) and is_instance_valid(c.hit.mesh) and not c.b.dead:
				_spall(c.b, c.hit, float(c.r) * 0.7, 1, 0.22)
	for i in range(_falling.size() - 1, -1, -1):
		if _come_down(_falling[i], delta):
			_falling.remove_at(i)
	for i in range(_hot.size() - 1, -1, -1):
		var h: Dictionary = _hot[i]
		h.heat = maxf(0.0, h.heat - delta / 7.0)
		if is_instance_valid(h.b.root):
			_heat(h.b, h.at, h.heat)
		if h.heat <= 0.0 or not is_instance_valid(h.b.root):
			_hot.remove_at(i)
	for i in range(_flames.size() - 1, -1, -1):
		var f: Dictionary = _flames[i]
		if not is_instance_valid(f.node):
			_flames.remove_at(i)
			continue
		f.t += delta
		f.node.set_instance_shader_parameter("frame", fposmod(f.t * 24.0, float(f.frames - 1)))

## Repairs have changed the building's strength: its wounds close with them (in steps, not at every tick).
func mended(b: Dictionary) -> void:
	if b.get("wounds", []).is_empty():
		return
	var open := _open_share(b)
	if open <= 0.001 or absf(open - float(b.get("_open", 1.0))) > 0.04:
		refresh(b)

func clear() -> void:
	_falling.clear()
	_crumbs.clear()
	_hot.clear()
	_flames.clear()
	_stale.clear()

# ---------------------------------------------------------------- saves

func state(b: Dictionary) -> Array:
	var out := []
	for wound in b.get("wounds", []):
		var at: Vector3 = wound.at
		var n: Vector3 = wound.normal
		out.append([at.x, at.y, at.z, n.x, n.y, n.z, wound.r, wound.stuff])
	return out

func restore(b: Dictionary, saved: Array, deficit := 0.0) -> void:
	b.wounds = []
	for row in saved:
		if row is Array and row.size() == 8 and STUFF.has(str(row[7])) and b.wounds.size() < MAX_WOUNDS:
			b.wounds.append({"at": Vector3(float(row[0]), float(row[1]), float(row[2])), "normal": Vector3(float(row[3]), float(row[4]), float(row[5])).normalized(),
				"r": clampf(float(row[6]), 0.1, MAX_RADIUS), "stuff": str(row[7])})
	b.wound_deficit = deficit if deficit > 0.0 else maxf(float(b.max_hp) - float(b.hp), 1.0)
	redress(b)

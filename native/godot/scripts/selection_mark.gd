extends RefCounted
## What says "chosen" on the ground: a dart before a soldier's feet, the four corners of a vehicle's, a ship's or an
## aircraft's place, with a dart before its nose. The dart shows which way it faces. Forty chosen men read as forty small
## marks and not as a carpet of overlapping circles. Turns with its unit: units face +Z.

const BRIGHT := Color("eaffa0")
const EDGE := Color("10170f")
const LINE := 0.13      # half the width of a stroke
const RIM := 0.07       # the dark edge around it, so it reads on snow and on straw alike

static var _made := {}
static var _paint: StandardMaterial3D

static func soldier() -> ArrayMesh:
	return _mesh("soldier", [_dart(1.15, 0.5)])

static func box(half_width: float, half_length: float) -> ArrayMesh:
	var strokes := []
	var leg := clampf(minf(half_width, half_length) * 0.45, 0.5, 2.2)
	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			var corner := Vector2(x * half_width, z * half_length)
			strokes.append([corner - Vector2(x * leg, 0), corner, corner - Vector2(0, z * leg)])
	strokes.append(_dart(half_length + 0.9, clampf(half_width * 0.35, 0.6, 1.6)))
	return _mesh("%.1f %.1f" % [half_width, half_length], strokes)

static func material() -> StandardMaterial3D:
	if _paint == null:
		_paint = StandardMaterial3D.new()
		_paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_paint.vertex_color_use_as_albedo = true
		_paint.vertex_color_is_srgb = true
		_paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _paint

static func _dart(tip: float, half: float) -> Array:
	return [Vector2(-half, tip - half * 0.8), Vector2(0, tip), Vector2(half, tip - half * 0.8)]

static func _mesh(key: String, strokes: Array) -> ArrayMesh:
	if _made.has(key): return _made[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for layer in [[LINE + RIM, 0.0, EDGE], [LINE, 0.03, BRIGHT]]:
		st.set_color(layer[2])
		st.set_normal(Vector3.UP)
		for line in strokes:
			for i in range(1, line.size()): _stroke(st, line[i - 1], line[i], layer[0], layer[1])
	_made[key] = st.commit()
	return _made[key]

## One stroke, longer than its two ends by half its width, so that two of them close a corner.
static func _stroke(st: SurfaceTool, a: Vector2, b: Vector2, half: float, y: float) -> void:
	var along := (b - a).normalized() * half
	var side := along.orthogonal()
	var p := [a - along + side, b + along + side, b + along - side, a - along - side]
	for i in [0, 1, 2, 0, 2, 3]: st.add_vertex(Vector3(p[i].x, y, p[i].y))

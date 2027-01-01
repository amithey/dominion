extends RefCounted
## The land as it is drawn along the water. The height grid steps from dry land to water within one cell, whichever way the
## shore runs, so every beach and lake bank was cut in teeth of 2.5 m. Here the heights round the waterline are taken from a
## softened copy, which turns the steps into one flowing line and a beach that slopes into the water.
## Only what is drawn changes: where a soldier walks, a ship sails and a town may stand still goes by world.heights, and nothing
## moves by more than MOST (only the first step of a cliff by the water; on a beach it is a hand's breadth). Trees, rocks and reeds
## are planted on the drawn land (world.drawn_height_at).

const BAND := 1.25      ## metres above and below the water within which the drawn land may differ
const FULL := 0.7       ## within this it is the softened shape alone
const MOST := 2.2

static func soften(heights: PackedFloat32Array, n: int, sea: float) -> PackedFloat32Array:
	var near := PackedFloat32Array()
	near.resize(n * n)
	for i in range(n * n):
		near[i] = clampf(heights[i] - sea, -BAND, BAND)
	var soft := _blur(near, n, 4)
	var out := heights.duplicate()
	for i in range(n * n):
		var h := heights[i] - sea
		if absf(soft[i]) >= BAND * 0.98 and absf(h) >= BAND: continue      # (well away from any shore)
		# The softened shape holds on flat shores, and wherever the softened line itself passes, however steep the bank.
		var k := maxf(1.0 - smoothstep(FULL, BAND * 1.6, absf(h)), 1.0 - smoothstep(0.35, 1.0, absf(soft[i])))
		out[i] = sea + clampf(lerpf(h, soft[i], k), h - MOST, h + MOST)
	return out

## The depth of the water (0 on land to 1 at `deepest`), softened over some 20 m: the shelf shades into the deep without an edge.
static func shelf(heights: PackedFloat32Array, n: int, sea: float, deepest: float) -> PackedFloat32Array:
	var depth := PackedFloat32Array()
	depth.resize(n * n)
	for i in range(n * n):
		depth[i] = clampf((sea - heights[i]) / deepest, 0.0, 1.0)
	return _blur(depth, n, 8)

## A wide, smooth blur, done by the engine: the picture is halved down to 1/`by` of its size and drawn out again with a cubic curve.
static func _blur(values: PackedFloat32Array, n: int, by: int) -> PackedFloat32Array:
	var picture := Image.create_from_data(n, n, false, Image.FORMAT_RF, values.to_byte_array())
	var size := n
	while by > 1:
		by /= 2
		size = ceili(size * 0.5)
		picture.resize(size, size, Image.INTERPOLATE_BILINEAR)
	picture.resize(n, n, Image.INTERPOLATE_CUBIC)
	return picture.get_data().to_float32_array()

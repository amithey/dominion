extends RefCounted
## Mountains as they are drawn. The map's hills are smooth domes: here the ground too steep for anyone to stand on is broken into
## ledges and ribs, so a range has cliffs, gullies and a jagged skyline. Only what is drawn changes (world.drawn), and only where
## nobody walks, drives or builds: world.heights, which everything that plays goes by, stays as it was.

const FROM := 0.76       ## rise over run at which the rock begins to break (world.walkable allows up to 0.75)
const FULL := 1.10       ## and from which it is broken in full
const LEDGE := 5.2       ## metres from one ledge to the next
const MOST := 2.6        ## metres the drawn rock may leave the true ground

static func carve(drawn: PackedFloat32Array, heights: PackedFloat32Array, n: int, step: float, sea: float) -> PackedFloat32Array:
	var ribs := FastNoiseLite.new()
	ribs.seed = 71
	ribs.noise_type = FastNoiseLite.TYPE_SIMPLEX
	ribs.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	ribs.fractal_octaves = 3
	ribs.frequency = 0.034
	var wander := FastNoiseLite.new()
	wander.seed = 72
	wander.frequency = 0.021
	var out := drawn.duplicate()
	for r in range(1, n - 1):
		for c in range(1, n - 1):
			var i := r * n + c
			var h := heights[i]
			if h < sea + 3.0: continue
			var gx := (heights[i + 1] - heights[i - 1]) / (2.0 * step)
			var gz := (heights[i + n] - heights[i - n]) / (2.0 * step)
			var steep := sqrt(gx * gx + gz * gz)
			if steep < FROM: continue
			var k := smoothstep(FROM, FULL, steep)
			var x := c * step
			var z := r * step
			# A ledge, then a wall, then a ledge: the levels wander, so that no two slopes carry the same rings.
			var level := (h + wander.get_noise_2d(x, z) * 7.0) / LEDGE
			var part := level - floorf(level)
			var ledge := (smoothstep(0.30, 0.86, part) - part) * LEDGE
			var rib := ribs.get_noise_2d(x, z) * 2.1
			out[i] += clampf((ledge * 1.15 + rib) * k, -MOST, MOST)
	return out

extends RefCounted
## The height of the sea's long waves, worked out as shaders/water.gdshader draws them, so a hull rides the water the player sees
## (a frigate's flight deck used to go under in every trough). Keep WAVES the same as the three gerstner() calls there.
const WAVES := [[1.0, 0.35, 38.0, 0.16], [-0.4, 1.0, 23.0, 0.12], [0.7, -0.8, 13.0, 0.08]]   # direction x, z; length; steepness

static func height(w: Node, x: float, z: float) -> float:
	if w.weather == null or w.match_config.get("map") == "rivers":   # (a river's surface is nearly flat)
		return 0.0
	var depth: float = float(w.map.seaLevel) - w.height_at(x, z)
	var open := smoothstep(0.0, 1.0, clampf((depth - 0.3) / 1.2, 0.0, 1.0))
	if open <= 0.0:
		return 0.0
	var up := 0.0
	for wave in WAVES:
		var k: float = TAU / float(wave[2])
		var way := Vector2(wave[0], wave[1]).normalized()
		up += float(wave[3]) / k * sin(k * (way.x * x + way.y * z - sqrt(9.8 / k) * float(w.weather.clock_s) * 0.35))
	return up * float(w.weather.swell) / 0.32 * open

## How a hull `length` long, bow toward `heading`, lies on the waves: x = lift, y = pitch, z = roll. It floats nearer the highest
## water under it than the mean, so no crest washes over a flight deck.
static func ride(w: Node, at: Vector3, heading: float, length: float) -> Vector3:
	var reach := length * 0.38
	var beam := length * 0.1
	var ahead := Vector3(sin(heading), 0, cos(heading))
	var side := Vector3(ahead.z, 0, -ahead.x)
	var bow := height(w, at.x + ahead.x * reach, at.z + ahead.z * reach)
	var stern := height(w, at.x - ahead.x * reach, at.z - ahead.z * reach)
	var left := height(w, at.x + side.x * beam, at.z + side.z * beam)
	var right := height(w, at.x - side.x * beam, at.z - side.z * beam)
	var mean := (bow + stern + left + right) * 0.25
	return Vector3(lerpf(mean, maxf(maxf(bow, stern), maxf(left, right)), 0.3), -atan2(bow - stern, reach * 2.0) * 0.8, atan2(left - right, beam * 2.0) * 0.4)

extends RefCounted
## Local masking in real seconds. The loudest audible attack wins, so ten
## distant guns cannot silence a nearby engine by adding their scores.
const MAX_VOICES := 24
const LOW_VOICES := 10
# [reach, relative level, seconds of strong onset, simultaneous voices]
const SOURCES := {
	"nuke_blast": [2000.0, 6.0, 1.6, 2],
	"explosion": [620.0, 3.0, 0.62, 7],
	"artillery_fire": [560.0, 3.0, 0.45, 4],
	"naval_gun": [560.0, 2.0, 0.45, 4],
	"cannon": [480.0, 0.0, 0.32, 5],
	"naval_fast": [380.0, -1.0, 0.5, 2],
	"missile_launch": [420.0, 0.0, 0.36, 3],
	"railgun": [440.0, 1.0, 0.36, 2],
	"autocannon": [320.0, -1.0, 0.42, 3],
	"flak": [330.0, -1.0, 0.42, 3],
	"heavy_mg": [280.0, -2.0, 0.32, 3],
	"rocket_launch": [320.0, -1.0, 0.3, 4],
	"mortar_fire": [240.0, -2.0, 0.2, 3],
	"torpedo_launch": [150.0, -3.0, 0.3, 1],
	"fpv_launch": [110.0, -7.0, 0.3, 2],
	"sniper": [300.0, -2.0, 0.2, 2],
	"incoming": [150.0, -4.0, 0.45, 2],
	"ricochet": [95.0, -8.0, 0.16, 2],
	"mg_burst": [250.0, -3.0, 0.25, 4],
	"rifle": [220.0, -5.0, 0.14, 4],
	"carbine": [220.0, -5.0, 0.14, 4],
	"impact": [76.0, -7.0, 0.08, 3],
	"impact_metal": [90.0, -7.0, 0.08, 2],
	"debris": [130.0, -5.0, 0.2, 3],
	"ui_click": [60.0, -8.0, 0.05, 1],
	"siren_short": [300.0, 1.0, 0.38, 1],
	"crow": [135.0, -7.0, 0.25, 1],
	"gull": [155.0, -7.0, 0.25, 1]
}
var voices: Array[Dictionary] = []
var combat := 0.0
var activity := 0.0
var storm := 0.0
var thunder_left := 0.0
var _floor_db := -INF
var _leader: AudioStreamPlayer3D   # the voice that set `combat` last: it covers the others, never itself

static func perceived(db: float, distance: float, unit: float, reach: float) -> float:
	# The 3D player already attenuates the recording. This estimate is only
	# used to decide what to keep, never applied again to its playback level.
	if distance >= reach:
		return -100.0
	return db + linear_to_db(maxf(0.0001, (1.0 - distance / reach) * unit / maxf(unit, distance)))

func reset() -> void:
	voices.clear()
	combat = 0.0
	activity = 0.0
	storm = 0.0
	thunder_left = 0.0
	_leader = null
	_floor_db = -INF

func reduction(bus: String) -> float:
	match bus:
		"Wildlife": return maxf(38.0 * combat, maxf(21.0 * activity, 28.0 * storm))
		"Environment": return maxf(25.0 * combat, maxf(12.0 * activity, 14.0 * storm))
		"Footsteps": return maxf(32.0 * combat, maxf(16.0 * activity, 14.0 * storm))
		"Cities": return maxf(18.0 * combat, 7.0 * storm)
		"Vehicles": return maxf(12.0 * combat, 5.0 * storm)
		"Weather": return 14.0 * combat
		"Battle": return 12.0 * combat
	return 0.0

func choose(key: String, at: Vector3, level: float, limit: int) -> int:
	# A new onset may displace a tail or a quieter source, never the reverse.
	if level < -46.0 or (combat > 0.76 and level < -17.0) or level <= _floor_db:
		return -1
	var weakest := -1
	var same := -1
	var count := 0
	for i in voices.size():
		var v := voices[i]
		if weakest < 0 or v.score < voices[weakest].score:
			weakest = i
		if v.key != key:
			continue
		if v.age < 0.075 and at.distance_squared_to(v.at) < 18.0 * 18.0:
			return i if level > v.score + 3.0 else -1
		count += 1
		if same < 0 or v.score < voices[same].score:
			same = i
	# While full, replacements can only raise the minimum score until the next
	# step. Skip the entire scan for weaker events in the same barrage.
	if voices.size() >= limit:
		_floor_db = voices[weakest].score + 1.0
	if count >= int(SOURCES[key][3]):
		weakest = same
	elif voices.size() < limit:
		return voices.size()
	return weakest if level > voices[weakest].score + 1.0 else -1

func step(dt: float, focus: Vector3, limit: int, local_activity: float, weather: float) -> void:
	_floor_db = -INF
	var peak := 0.0
	var loudest: AudioStreamPlayer3D = null
	for i in range(voices.size() - 1, -1, -1):
		var v := voices[i]
		var player: AudioStreamPlayer3D = v.player
		if not player.playing:
			voices.remove_at(i)
			continue
		v.age += dt
		var spec: Array = SOURCES[v.key]
		var power := perceived(v.db + spec[1], focus.distance_to(v.at), player.unit_size, player.max_distance)
		v.power = power
		v.score = power - minf(36.0, 19.0 * float(v.age) / float(spec[2]))
		if not v.wild:
			var onset: float = smoothstep(-24.0, 1.0, power) * (1.0 - smoothstep(spec[2] * 0.32, spec[2], v.age))
			if onset > peak:
				peak = onset
				loudest = player
	if voices.size() > limit:
		voices.sort_custom(func(a, b): return a.score > b.score)
		while voices.size() > limit:
			voices.pop_back().player.stop()
	thunder_left = maxf(0.0, thunder_left - dt)
	var thunder := smoothstep(0.0, 1.6, thunder_left)
	peak = maxf(peak, thunder * 0.55)
	if loudest != null and peak >= combat * 0.6:
		_leader = loudest
	combat = move_toward(combat, peak, dt * (32.0 if peak > combat else 0.95))
	activity = move_toward(activity, local_activity, dt * 2.5)
	storm = move_toward(storm, maxf(weather, thunder), dt * 3.0)
	var crowd_trim := 2.0 * log(maxi(1, voices.size()))
	for v in voices:
		var player: AudioStreamPlayer3D = v.player
		# A tail gives way to a new shot, but not so far that every blast is cut to its first half second: the roll of it is
		# most of what makes it sound big.
		var mask := reduction("Wildlife") if v.wild else 0.0 if player == _leader else 15.0 * combat * (1.0 - smoothstep(-22.0, -2.0, lerpf(v.score, v.get("power", v.score), 0.65)))
		player.volume_db = move_toward(player.volume_db, v.db - mask - crowd_trim, dt * 260.0)
		player.max_db = minf(1.0, player.volume_db + 2.0)

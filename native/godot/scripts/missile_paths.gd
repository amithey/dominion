extends RefCounted
## How each kind of missile flies and what it leaves in the sky (native/MISSILES-2026-12-26.md has the real figures).
##
##   cruise     thrown up by a booster that falls away, then low over the lie of the land on a small jet, bending round the
##              air defence its owner knows of; a dive at the end
##   skim       out of its box, down to a few metres over the waves
##   fast       a ramjet, high up, then down to the sea and weaving in (BrahMos, YJ-12, P-800)
##   loft       a rocket that climbs, coasts and falls on a radar (HARM, Kh-31P)
##   lob        a short artillery rocket
##   quasi      a flat arc inside the atmosphere, jinking in the dive, with decoys (Iskander, ATACMS, Kinzhal)
##   ballistic  straight up, tips over, the booster falls away, the warhead alone comes down glowing
##   glide      boosted, then skips and weaves at the edge of the air in a sheath of plasma, and dives (DF-17)
##
## A missile `m` (missiles.gd) carries: path, from, to, dist, peak, bend (metres its way swings aside), side (+1 or -1), air
## (dropped by an aircraft: no lift-off from the ground).
const Ordnance := preload("res://scripts/ordnance.gd")
const FALLING := ["ballistic", "quasi", "lob"]     # they fly an arc
const LOW := 10.0          # m over the ground a cruise missile keeps
const SKIM := 3.0          # and over the sea
const HIGH := 38.0         # where a supersonic missile cruises
const GLIDE := 46.0        # and a hypersonic glider

## body: rows of Ordnance.BODIES as it leaves, and `after` the booster is gone. boost: the share of the way the booster burns;
## burn: the share the motor burns at all. flame: metres, on the booster and after it. trail / haze: as in Ordnance.FLIGHTS.
## stage: what falls away when the booster is spent. heat: from which share of the way the air glows on it.
const LOOK := {
	"cruise": {"body": "cruise", "boost": 0.1, "burn": 1.0, "flame": [3.6, 0.7], "trail": [1.2, 0.9, 4.8, 6.0, 0.66, 0.92], "haze": [2.6, 0.18, 0.9, 1.3, 0.1, 0.75], "stage": "booster"},
	"skim": {"body": "asm", "boost": 0.12, "burn": 1.0, "flame": [3.2, 0.8], "trail": [1.1, 0.7, 3.8, 5.0, 0.62, 0.92], "haze": [2.4, 0.16, 0.9, 1.4, 0.12, 0.8], "stage": "booster"},
	"fast": {"body": "brahmos", "boost": 0.12, "burn": 1.0, "flame": [6.5, 3.6], "trail": [1.3, 1.1, 5.4, 6.5, 0.66, 0.9], "haze": [2.0, 0.4, 2.2, 4.5, 0.26, 0.97], "stage": "booster", "heat": 0.16, "glow": 0.35},
	"loft": {"body": "harm", "boost": 0.3, "burn": 0.3, "flame": [3.4, 0.0], "trail": [1.1, 0.4, 2.4, 5.0, 0.55, 0.95], "haze": []},
	"lob": {"body": "mlrs", "boost": 0.3, "burn": 0.3, "flame": [4.2, 0.0], "trail": [1.2, 0.6, 3.4, 5.0, 0.6, 0.88], "haze": []},
	"quasi": {"body": "iskander", "boost": 0.36, "burn": 0.36, "flame": [8.0, 0.0], "trail": [1.4, 1.2, 6.2, 9.0, 0.7, 0.93], "haze": [], "heat": 0.72, "glow": 0.8, "decoys": true},
	"ballistic": {"body": "ballistic", "after": "warhead", "boost": 0.34, "burn": 0.34, "flame": [10.0, 0.0], "trail": [1.5, 1.4, 7.6, 11.0, 0.72, 0.93], "haze": [], "stage": "stage", "heat": 0.66, "glow": 1.6},
	"glide": {"body": "hgvStack", "after": "hgv", "boost": 0.2, "burn": 0.2, "flame": [9.0, 0.0], "trail": [1.5, 1.3, 7.0, 10.0, 0.7, 0.93], "haze": [], "stage": "stage", "heat": 0.22, "glow": 1.1, "sheath": true},
}

## What a new missile needs to know of its way, once.
static func plan(w: Node, m: Dictionary, air: bool) -> void:
	var dist: float = Vector2(m.to.x - m.from.x, m.to.z - m.from.z).length()
	m.dist = dist
	m.air = air
	m.side = 1.0 if randf() < 0.5 else -1.0
	m.bend = 0.0
	match m.path:
		"ballistic": m.peak = clampf(dist * 0.42, 55.0, 170.0)
		"quasi": m.peak = clampf(dist * 0.24, 34.0, 78.0)
		"lob": m.peak = clampf(dist * 0.26, 12.0, 40.0)
		"loft": m.peak = clampf(dist * 0.26, 18.0, 44.0)
		"glide": m.bend = dist * 0.07
		"cruise": m.bend = way_round(w, m)

## A cruise missile's route is planned round the batteries its owner knows of: how far aside (m) its way swings, and to which side.
static func way_round(w: Node, m: Dictionary) -> float:
	var from := Vector2(m.from.x, m.from.z)
	var to := Vector2(m.to.x, m.to.z)
	if from.distance_to(to) < 60.0:
		return 0.0
	var best := 0.0
	var least := INF
	var sites := []
	for b in w.buildings:
		if b.key == "samSite" and not b.dead and b.built and w.hostile(int(m.owner), int(b.owner)) and known(w, int(m.owner), b):
			sites.append(Vector2(b.root.position.x, b.root.position.z))
	if sites.is_empty():
		return 0.0
	var aside := (to - from).normalized().orthogonal()
	for share: float in [0.0, 0.18, -0.18, 0.32, -0.32]:
		var danger := absf(share) * 0.6      # a longer way costs something too
		for k in range(1, 9):
			var t := k / 9.0
			var p := from.lerp(to, t) + aside * from.distance_to(to) * share * sin(PI * t)
			for s in sites:
				danger += clampf(1.0 - p.distance_to(s) / 71.0, 0.0, 1.0)      # (the radar horizon: real_scale.metres(40))
		if danger < least - 0.001:
			least = danger
			best = share
	m.side = 1.0
	return best * from.distance_to(to)

static func known(w: Node, owner: int, b: Dictionary) -> bool:
	if w.fog == null or not w.fog.enabled:
		return true
	return w.fog.shows_now(b) if owner == 0 else w.fog.rival_knows(owner, b)

## The share of the way flown after the share `u` of the time.
static func progress(path: String, u: float) -> float:
	if u >= 1.0:
		return 1.0
	match path:
		"ballistic", "quasi", "lob":
			return 0.45 * u + 0.55 * u * u      # slow off the pad, fast coming down
		"glide":
			return u * (0.55 + 0.45 * u) if u < 0.2 else lerpf(0.2 * 0.64, 1.0, (u - 0.2) / 0.8)
		"loft":
			return u * (1.15 - 0.15 * u)
	return u * (0.8 + 0.2 * u)

static func ground(w: Node, x: float, z: float) -> float:
	return maxf(w.height_at(x, z), float(w.map.seaLevel))

## The lie of the land a low flier follows: it climbs before a rise and comes down behind it.
static func floor_at(w: Node, m: Dictionary, h: float, dir: Vector3, p: Vector3) -> float:
	var y := ground(w, p.x, p.z)
	for ahead: float in [-8.0, 8.0, 18.0, 30.0]:
		if ahead > 0.0 and h * float(m.dist) + ahead > float(m.dist):
			break
		y = maxf(y, ground(w, p.x + dir.x * ahead, p.z + dir.z * ahead) - absf(ahead) * 0.32)
	return y

static func at(w: Node, m: Dictionary, f: float) -> Vector3:
	var from: Vector3 = m.from
	var to: Vector3 = m.to
	var dir := Vector3(to.x - from.x, 0.0, to.z - from.z).normalized()
	var aside := Vector3(-dir.z, 0.0, dir.x) * float(m.side)
	# From the ground it stands up out of its launcher before it tips over; from an aircraft it falls clear and goes.
	var h := f if m.air else f * smoothstep(-0.03, 0.12, f)
	var p := from.lerp(to, h)
	var up := smoothstep(0.0, 0.09, f)
	match str(m.path):
		"ballistic":
			p.y = lerpf(from.y, to.y, f) + 4.0 * float(m.peak) * f * (1.0 - f)
		"quasi", "lob", "loft":
			# Flat on top and steep at the end. A quasi-ballistic one is flown all the way down: it jinks.
			var g := pow(f, 1.12)
			p.y = lerpf(from.y, to.y, f) + float(m.peak) * pow(4.0 * g * (1.0 - g), 0.72)
			if m.path == "quasi":
				p += aside * sin((f - 0.6) * 42.0) * 3.4 * smoothstep(0.6, 0.74, f) * (1.0 - smoothstep(0.88, 0.99, f))
		"glide":
			var boost := smoothstep(0.0, 0.2, f)
			var skip := absf(cos((f - 0.2) * 11.0)) * 13.0 * (1.0 - smoothstep(0.55, 0.85, f))
			var high := GLIDE + skip if f > 0.2 else GLIDE + 13.0
			p.y = lerpf(lerpf(from.y, to.y + high, boost), to.y, pow(smoothstep(0.8, 1.0, f), 1.4))
			p += aside * float(m.bend) * sin((h - 0.2) / 0.8 * TAU) * smoothstep(0.18, 0.3, f) * (1.0 - smoothstep(0.86, 1.0, f)) if f > 0.18 else Vector3.ZERO
		"fast":
			var y := ground(w, p.x, p.z)
			var sea: bool = w.height_at(to.x, to.z) < float(w.map.seaLevel) + 0.5
			var down := smoothstep(0.55, 0.76, f) if sea else pow(smoothstep(0.78, 1.0, f), 1.3)
			p.y = lerpf(lerpf(from.y, to.y + HIGH, smoothstep(0.0, 0.16, f)), maxf(y, floor_at(w, m, h, dir, p)) + SKIM + 1.0 if sea else to.y, down)
			if sea:
				p += aside * sin((f - 0.72) * 34.0) * 4.0 * smoothstep(0.72, 0.8, f) * (1.0 - smoothstep(0.9, 0.99, f))
				p.y = lerpf(p.y, to.y, smoothstep(0.97, 1.0, f))
		"skim":
			var y := floor_at(w, m, h, dir, p)
			var keep := SKIM if y < float(w.map.seaLevel) + 0.6 else LOW
			var hop := 0.0 if m.air else sin(PI * clampf(f / 0.16, 0.0, 1.0)) * 7.0
			p.y = lerpf(lerpf(from.y, y + keep, smoothstep(0.02, 0.2, f)) + hop, to.y, smoothstep(0.93, 1.0, f))
		_:
			p += aside * float(m.bend) * sin(PI * h)
			var hop := 0.0 if m.air else sin(PI * clampf(f / 0.15, 0.0, 1.0)) * 9.0
			# At the end it climbs a little and dives on its target.
			var pop := 7.0 * sin(PI * smoothstep(0.84, 1.0, f))
			p.y = lerpf(lerpf(from.y, floor_at(w, m, h, dir, p) + LOW, up) + hop, to.y, smoothstep(0.92, 1.0, f)) + pop
	return p

static func look(path: String) -> Dictionary:
	return LOOK.get(path, LOOK.cruise)

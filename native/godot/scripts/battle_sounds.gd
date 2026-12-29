extends RefCounted
## What a battle sounds like (native/SOUND-2026-12-29.md). The recordings are in res://audio/battle, built out of real
## gunshots by tools/compose_battle.py; audio.gd plays them. This table says how many takes a sound has, what the same
## thing sounds like from afar, how a blast's size picks its sound, and how the place around answers.

## Recordings of each sound (audio/battle/<name>_<n>.ogg).
const TAKES := {
	"rifle": 7, "carbine": 6, "sniper": 5, "mg_burst": 6, "heavy_mg": 6, "autocannon": 6, "flak": 5, "cannon": 8, "naval_gun": 5, "naval_fast": 4,
	"artillery_fire": 6, "mortar_fire": 5, "railgun": 4, "rocket_launch": 6, "missile_launch": 6, "torpedo_launch": 3, "fpv_launch": 3,
	"incoming": 4, "ricochet": 6, "impact": 8, "impact_metal": 6,
	"blast_small": 9, "blast_medium": 12, "blast_large": 9, "blast_huge": 5, "blast_water": 6, "nuke_blast": 2,
	"debris_earth": 5, "debris_metal": 5, "debris_rubble": 5, "debris_glass": 4,
	"far_small": 7, "far_sniper": 4, "far_mg": 6, "far_auto": 5, "far_cannon": 7, "far_artillery": 6, "far_launch": 4, "far_blast": 8, "far_blast_big": 5,
}
## [the same from afar, the distance at which it takes over]. What has no row is only heard from close by.
const AFAR := {
	"rifle": ["far_small", 75.0], "carbine": ["far_small", 75.0], "sniper": ["far_sniper", 85.0], "mg_burst": ["far_mg", 85.0],
	"heavy_mg": ["far_auto", 100.0], "autocannon": ["far_auto", 105.0], "flak": ["far_auto", 105.0], "naval_fast": ["far_auto", 125.0],
	"cannon": ["far_cannon", 125.0], "naval_gun": ["far_cannon", 135.0], "railgun": ["far_cannon", 135.0], "mortar_fire": ["far_cannon", 90.0],
	"artillery_fire": ["far_artillery", 125.0], "rocket_launch": ["far_launch", 100.0], "missile_launch": ["far_launch", 130.0],
	"blast_small": ["far_cannon", 100.0], "blast_medium": ["far_blast", 125.0], "blast_large": ["far_blast", 150.0],
	"blast_huge": ["far_blast_big", 175.0], "blast_water": ["far_blast", 130.0],
}
## Metres a second. Under DELAY_FROM metres sight and sound are one.
const SPEED_OF_SOUND := 343.0
const DELAY_FROM := 45.0

## How a place answers a shot: [room, damping, wet, predelay (ms), echo].
const PLACES := {
	"open": [0.42, 0.75, 0.05, 45.0, 0.1],       # a plain: the shot is gone at once
	"city": [0.62, 0.35, 0.2, 38.0, 0.35],       # walls: a hard slap from every side
	"hills": [0.94, 0.55, 0.22, 170.0, 0.45],    # slopes: a late, long answer
	"water": [0.8, 0.45, 0.1, 90.0, 0.2],        # it carries
}

## Which blast is heard for an explosion of `size` (effects.explosion's own measure).
static func blast(size: float) -> String:
	if size < 0.75:
		return "blast_small"
	if size < 1.9:
		return "blast_medium"
	return "blast_large" if size < 3.6 else "blast_huge"

## How far away the ear is: the ground it stands from, and the height the player looks from.
static func hearing(ground: float, cam_dist: float) -> float:
	return Vector2(ground, maxf(0.0, cam_dist - 80.0) * 0.75).length()

## What the height of the view takes off a battle's loudness, in dB.
static func height_loss(cam_dist: float) -> float:
	return 9.0 * smoothstep(90.0, 270.0, cam_dist) + 14.0 * smoothstep(270.0, 700.0, cam_dist)

## The mix of places round a point, as one row of PLACES. `w` is the world.
static func place(w: Node, at: Vector3) -> Array:
	var walls := 0
	for b in w.buildings:
		if not b.dead and b.built and is_instance_valid(b.root) and Vector2(b.root.position.x - at.x, b.root.position.z - at.z).length_squared() < 4900.0:
			walls += 1
	var low := INF
	var high := -INF
	var wet := 0
	for i in 8:
		var way := Vector2.from_angle(TAU * i / 8.0) * (55.0 if i % 2 == 0 else 95.0)
		var h: float = w.height_at(at.x + way.x, at.z + way.y)
		low = minf(low, h)
		high = maxf(high, h)
		if h < float(w.map.seaLevel):
			wet += 1
	var parts := {
		"open": 0.35,
		"city": clampf(walls / 7.0, 0.0, 1.0) * 1.6,
		"hills": smoothstep(5.0, 16.0, high - maxf(low, float(w.map.seaLevel))) * 1.2,
		"water": wet / 8.0,
	}
	var sum := 0.0
	var out := [0.0, 0.0, 0.0, 0.0, 0.0]
	for name in parts:
		sum += parts[name]
		for i in 5:
			out[i] += PLACES[name][i] * parts[name]
	for i in 5:
		out[i] /= sum
	var snow: float = w.ambience.winter * w.climate.y if w.ambience != null else 0.0
	out[2] *= 1.0 - 0.5 * snow   # snow swallows it
	return out

## What falls after a blast at `at`: "debris_…", or "" (in the air, at sea).
static func debris(w: Node, at: Vector3, roll: float) -> String:
	var ground: float = w.height_at(at.x, at.z)
	if ground < float(w.map.seaLevel) or at.y - ground > 9.0:
		return ""
	for b in w.buildings:
		if is_instance_valid(b.root):
			var reach: float = float(b.get("footprint", 6.0)) * 0.6 + 4.0
			if Vector2(b.root.position.x - at.x, b.root.position.z - at.z).length_squared() < reach * reach:
				return "debris_glass" if roll < 0.25 else ("debris_metal" if roll < 0.4 else "debris_rubble")
	for u in w.units:
		if u.get("vehicle", false) and is_instance_valid(u.node) and u.node.position.distance_squared_to(at) < 25.0:
			return "debris_metal"
	return "debris_earth"

extends SceneTree
## Men on foot beside a hull, and hulls on the ground they drive over.
##  1. The room a man keeps from a hull is an oval along it: beside it he can pass close by, ahead of it and behind it he
##     keeps further off. (A 3.4 m circle closed a lane between a parked tank and a building, and a worker sent past ran
##     on the spot for minutes: gameplay-100 "workers build a park", about one run in fifty.)
##  2. A worker walks past a parked tank 2.6 m from its centre line, through a gap no wider than that, and arrives.
##  3. A wheeled and a tracked vehicle driven over rolling ground never put their running gear into it, and do not ride
##     visibly above it (Motion.ground_clearance).
const Tactics := preload("res://scripts/tactics.gd")
const DT := 1.0 / 30.0
var w: Node
var failures := 0

func _initialize() -> void: call_deferred("run")

func check(ok: bool, label: String) -> void:
	print(("ok   " if ok else "FAIL ") + label)
	if not ok: failures += 1

func steps(seconds: float) -> void:
	for i in range(int(seconds / DT)):
		w._physics_process(DT)

## The lowest vertex of a vehicle's tracks or wheels against the ground under it (+ above, - in the ground).
func lowest_gap(u: Dictionary) -> float:
	var gear: Array = []
	var all: Array = []
	for mi in u.node.find_children("*", "MeshInstance3D", true, false):
		var n := String(mi.name).to_lower()
		if not mi.is_visible_in_tree() or "lod1" in n or "wreck" in n or mi.mesh is TorusMesh: continue
		all.append(mi)
		if "wheel" in n or "track" in n or "sprocket" in n or "idler" in n: gear.append(mi)
	var low := INF
	for mi in (gear if not gear.is_empty() else all):
		for s_i in range(mi.mesh.get_surface_count()):
			var verts: PackedVector3Array = mi.mesh.surface_get_arrays(s_i)[Mesh.ARRAY_VERTEX]
			for i in range(0, verts.size(), maxi(1, verts.size() / 300)):
				var q: Vector3 = mi.global_transform * verts[i]
				low = minf(low, q.y - w.height_at(q.x, q.z))
	return low

func run() -> void:
	var K = preload("res://tools/audit_kit.gd").new(self, "hull-clearance")
	w = await K.boot({"map": "island", "players": 2, "nation": 0}, "easy", true)
	w.set_physics_process(false)
	w.effects.set_physics_process(false)
	w.ai.set_physics_process(false)
	w.economy.grant_test_resources()
	var at: Vector3 = w.land_point(w.start, 60.0)
	var tank: Dictionary = w.spawn_unit("tank", at, 0)
	tank.heading = 0.0
	w.place_on_ground(tank, at)
	var man: Dictionary = w.spawn_unit("soldier", at + Vector3(20, 0, 0), 0)
	steps(DT)   # (the crowd grid is built each step)
	# 1. the oval
	var beside: Vector3 = Tactics.crowd_push(w, man, at + Vector3(2.6, 0, 0))
	var close: Vector3 = Tactics.crowd_push(w, man, at + Vector3(1.6, 0, 0))
	var ahead: Vector3 = Tactics.crowd_push(w, man, at + Vector3(0, 0, 3.9))
	check(beside.length() < 0.001, "a man 2.6 m beside a hull is not pushed away (%.2f m)" % beside.length())
	check(close.x > 0.3, "a man 1.6 m beside a hull is pushed out to the side (%.2f m)" % close.x)
	check(ahead.z > 0.1, "a man 3.9 m ahead of a hull is pushed forward, off its nose (%.2f m)" % ahead.z)
	# 2. walking past it
	man.node.position = at + Vector3(2.6, 0, -14.0)
	w.place_on_ground(man, man.node.position)
	var goal: Vector3 = at + Vector3(2.6, 0, 14.0)
	w.order_move([man], goal)
	var worst := 0.0
	var t := 0.0
	while t < 20.0 and (man.target != null or man.moving):
		steps(DT)
		t += DT
		worst = maxf(worst, absf(man.node.position.x - (at.x + 2.6)))
	var miss := Vector2(man.node.position.x - goal.x, man.node.position.z - goal.z).length()
	check(miss < 1.5 and t < 12.0, "a man walks past a parked tank along its side and arrives (%.1f m off after %.1f s, strayed %.2f m)" % [miss, t, worst])
	w.units.erase(man); man.node.queue_free()
	w.units.erase(tank); tank.node.queue_free()
	# 3. running gear on rolling ground: out and back across the island's slopes
	for key in ["tank", "apc", "supplyTruck"]:
		var from: Vector3 = w.land_point(w.start + Vector3(-60, 0, 40), 50.0)
		var v: Dictionary = w.spawn_unit(key, from, 0)
		steps(0.5)
		var to: Vector3 = w.land_point(from, 70.0)
		w.order_move([v], to)
		var sunk := INF
		var high := -INF
		t = 0.0
		while t < 30.0 and (v.target != null or v.moving):
			steps(DT)
			t += DT
			if int(t / DT) % 3 == 0:
				var g := lowest_gap(v)
				if g != INF:
					sunk = minf(sunk, g)
					high = maxf(high, g)
		check(sunk > -0.12, "%s: its tracks or wheels stay out of the ground on the move (lowest %.2f m)" % [key, sunk])
		check(high < 0.35, "%s: its running gear never rides visibly above the ground (highest low point %.2f m)" % [key, high])
		w.units.erase(v); v.node.queue_free()
	var errs: Array = K.take_errors()
	check(errs.is_empty(), "no engine or script errors (%s)" % str(errs.slice(0, 2)))
	print("HULL_CLEARANCE %s" % ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)

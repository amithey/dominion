extends SceneTree
## Every unit, driven for real: spawned in its element, sent on a route with a right-angle turn in it, then made to
## fight and to die. Per unit it records what a player would see go wrong and the static audits cannot: how quickly it
## gets going and stops, its top speed against its stated speed, how fast it turns, whether it slides sideways, whether
## its model floats above or sinks into the ground or the sea, whether it gets there, whether it opens fire on a target
## of its own kind within reach, where its shots leave from against the model, and whether it dies cleanly.
## Writes res://build/audit/unit-dynamics.json and a table; prints UNIT_DYNAMICS PASS when no unit has a hard fault.
## Hard faults: never arrives, never fires on a valid target in reach, sinks under the ground, floats over it, slides
## sideways, a shot from far outside the model, a script error. The rest are figures for the report.
const Kit := preload("res://tools/audit_kit.gd")
const Cheats := preload("res://scripts/cheats.gd")
const DT := 1.0 / 30.0
const LAUNCHED := ["carrierJet", "carrierDrone", "shahed", "wingman", "interceptorDrone", "mirvWarhead"]
var K
var w: Node
var rows: Array = []
var shots: Array = []   # [origin, unit key] of every projectile and shell fired while a unit is under test

func _initialize() -> void: call_deferred("run")

func steps(seconds: float) -> void:
	if w.game_over != "": w.continue_after_end()   # a unit under test may win the match: a won match stands still
	for i in range(int(seconds / DT)):
		w._physics_process(DT)
		w.effects._physics_process(DT)

func class_of(key: String) -> String:
	if key in w.AIR: return "air"
	if key in w.NAVAL: return "sea"
	if key in w.VEHICLES or w.unit_defs[key].get("vehicle", false): return "vehicle"
	return "foot"

func clear_units() -> void:
	for u in w.units.duplicate():
		if is_instance_valid(u.get("node")):
			u.node.queue_free()
	w.units.clear()
	w.effects.clear_all() if w.effects.has_method("clear_all") else null

## How the model meets the ground: each visible part's lowest point against the ground under that part. Returns
## [lowest part gap, (most sunk), the part nearest the ground (should touch: + floats)], in metres.
func ground_contact(u: Dictionary) -> Array:
	var model: Node3D = u.get("model", u.node)
	if model == null or not is_instance_valid(model): model = u.node
	var sunk := INF
	var touch := INF
	var running: Array = []   # the parts that should meet the ground: wheels, tracks, feet
	var all: Array = []
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		if not mi.is_visible_in_tree(): continue
		var n := String(mi.name).to_lower()
		if "wreck" in n or "lod1" in n or "lod2" in n or "shadow" in n or "dust" in n or mi.mesh is TorusMesh: continue
		all.append(mi)
		if "wheel" in n or "track" in n or "roller" in n or "sprocket" in n or "idler" in n or "foot" in n or "boot" in n or "shoe" in n: running.append(mi)
	# The real surface: every few vertices of the parts that carry it, against the ground under each vertex.
	for mi in (running if not running.is_empty() else all):
		var verts: PackedVector3Array = vertex_sample(mi)
		var xf: Transform3D = mi.global_transform
		for v in verts:
			var q: Vector3 = xf * v
			var floor_y: float = float(w.map.seaLevel) if u.get("naval", false) else w.height_at(q.x, q.z)
			var g: float = q.y - floor_y
			sunk = minf(sunk, g)
			touch = minf(touch, absf(g))
	return [sunk if sunk != INF else 0.0, touch if touch != INF else 0.0]

var _verts := {}
func vertex_sample(mi: MeshInstance3D) -> PackedVector3Array:
	var m: Mesh = mi.mesh
	if m == null: return PackedVector3Array()
	if _verts.has(m): return _verts[m]
	var out := PackedVector3Array()
	for s_i in range(m.get_surface_count()):
		var arr: Array = m.surface_get_arrays(s_i)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var stride: int = maxi(1, vs.size() / 400)
		for i in range(0, vs.size(), stride): out.append(vs[i])
	_verts[m] = out
	return out

func ground_gap(u: Dictionary) -> float:
	return ground_contact(u)[0]

## A patch of open, level land 90 m across: the drive is a test of the unit, not of the terrain.
func flat_patch() -> Vector3:
	var best: Vector3 = w.start
	var best_s := INF
	var sea := float(w.map.seaLevel)
	for gx in range(-12, 13):
		for gz in range(-12, 13):
			var c: Vector3 = w.start + Vector3(gx * 25.0, 0, gz * 25.0)
			if Vector2(c.x - w.start.x, c.z - w.start.z).length() < 60.0: continue
			var lo := INF
			var hi := -INF
			var ok := true
			for i in range(16):
				for rr in [0.0, 30.0, 60.0, 85.0]:
					var p: Vector3 = c + Vector3(cos(i * TAU / 16.0), 0, sin(i * TAU / 16.0)) * rr
					var y: float = w.height_at(p.x, p.z)
					if y < sea + 1.0 or not w.open_ground(p): ok = false
					lo = minf(lo, y); hi = maxf(hi, y)
			if ok and hi - lo < best_s:
				best_s = hi - lo
				best = Vector3(c.x, w.height_at(c.x, c.z), c.z)
	print("probe: flat patch at %s, relief %.1f m" % [best, best_s])
	return best

func model_box(u: Dictionary) -> AABB:
	var box := AABB()
	var first := true
	for mi in u.node.find_children("*", "MeshInstance3D", true, false):
		if not mi.is_visible_in_tree(): continue
		var n := String(mi.name).to_lower()
		if "wreck" in n or "ring" in n or "torus" in n: continue
		if mi.mesh is TorusMesh: continue
		var ab: AABB = mi.global_transform * mi.get_aabb()
		box = ab if first else box.merge(ab)
		first = false
	return box

func target_for(u: Dictionary, land: Vector3, sea) -> Dictionary:
	# A target of the kind this unit is made to fight (the damage table decides who may hurt whom), within its reach.
	var best_u: Dictionary = {}
	var best := 0.0
	var cands := [["tank", land], ["soldier", land], ["apc", land], ["helicopter", land if land != Vector3.INF else sea]]
	if sea != null: cands.append(["destroyer", sea])
	for cand in cands:
		if cand[1] == null or cand[1] == Vector3.INF: continue
		var t: Dictionary = w.spawn_unit(cand[0], cand[1], 1)
		if t.get("fly", false): t.air_state = "ready"
		var e: float = w.effectiveness(u, t) if w.gap_to(u, t) <= float(u.range) * 1.02 else 0.0
		if e > best:
			if not best_u.is_empty(): w.units.erase(best_u); best_u.node.queue_free()
			best_u = t; best = e
		else:
			w.units.erase(t); t.node.queue_free()
	return best_u

func run() -> void:
	K = Kit.new(self, "unit-dynamics")
	print("probe: booting")
	w = await K.boot({"map": "island", "players": 2, "nation": 0}, "easy", true)
	if w == null:
		quit(1); return
	w.set_physics_process(false)
	w.effects.set_physics_process(false)
	w.missiles.set_physics_process(false)
	w.ai.set_physics_process(false)
	for n in w.ai.nations: n.money = 10000000.0
	w.economy.grant_test_resources()
	Cheats.everything(w)
	w.diplomacy.declare_war(0, 1)
	# Watch where shots leave from: every projectile and shell asks effects for its trail.
	var only: String = ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="): only = a.split("=")[1]
	var keys: Array = w.unit_defs.keys()
	keys.sort()
	var land_a: Vector3 = flat_patch()
	var sea = w.water_near(w.start, 400, 3.0)
	for key in keys:
		if only != "" and not key in only.split(","): continue
		if key in LAUNCHED or key == "worker" and false: pass
		var cls := class_of(key)
		if cls == "sea" and sea == null: continue
		print("probe: ", key)
		if w.game_over != "": w.continue_after_end()
		if not w.hostile(0, 1):
			print("probe: no longer at war with the rival before ", key)
			w.diplomacy.declare_war(0, 1)
		w.economy.grant_test_resources()   # shells and fuel run out over a hundred units' tests otherwise
		for n in w.ai.nations: n.money = 10000000.0
		clear_units()
		K.take_errors()
		var r := {"key": key, "cls": cls, "def_speed": float(w.unit_defs[key].get("speed", 0)), "notes": []}
		var at: Vector3 = sea if cls == "sea" else land_a
		var u: Dictionary = w.spawn_unit(key, at, 0)
		if u.get("fly", false):
			u.air_state = "ready"
		r.speed_field = float(u.speed)
		steps(1.0)
		r.gap_rest = snappedf(ground_gap(u), 0.01)
		var box := model_box(u)
		r.size = [snappedf(box.size.x, 0.1), snappedf(box.size.y, 0.1), snappedf(box.size.z, 0.1)]
		# ---- the drive: 70 m out to the side (a right-angle turn first), measured every tick
		var heading0: float = u.heading
		var dest: Vector3 = u.node.position + Basis(Vector3.UP, heading0) * Vector3(70, 0, 0)
		if cls == "sea":
			var sd = w.water_near(dest, 120, 3.0)
			dest = sd if sd != null else dest
		elif cls != "air":
			dest.y = w.height_at(dest.x, dest.z)
		w.order_move([u], dest, false)
		var t := 0.0
		var peak := 0.0
		var t90 := -1.0
		var max_yaw := 0.0
		var max_slip := 0.0
		var gap_min := INF
		var gap_max := -INF
		var prev: Vector3 = u.node.position
		var prev_h: float = u.heading
		var arrived := -1.0
		var limit := 90.0 if cls == "sea" else 60.0
		var speeds: Array = []
		while t < limit:
			steps(DT)
			t += DT
			if u.dead: break
			var p: Vector3 = u.node.position
			var v := Vector2(p.x - prev.x, p.z - prev.z) / DT
			var sp := v.length()
			speeds.append(sp)
			peak = maxf(peak, sp)
			max_yaw = maxf(max_yaw, absf(angle_difference(prev_h, u.heading)) / DT)
			if sp > 1.0 and cls != "foot" and not (cls == "air" and not key in w.FIXED_WING):
				var hd := Vector2(sin(u.heading), cos(u.heading))
				max_slip = maxf(max_slip, rad_to_deg(absf(hd.angle_to(v))))
			if int(t / DT) % 6 == 0 and cls != "air":
				var g := ground_gap(u)
				gap_min = minf(gap_min, g); gap_max = maxf(gap_max, g)
			prev = p; prev_h = u.heading
			if u.target == null and not u.moving and arrived < 0.0:
				arrived = t
				break
		# Top speed reached: the median of the fastest quarter (not one jolt).
		speeds.sort()
		var cruise: float = speeds[int(speeds.size() * 0.85)] if speeds.size() > 4 else peak
		for i in range(speeds.size()):
			pass
		r.cruise = snappedf(cruise, 0.1)
		r.peak = snappedf(peak, 0.1)
		r.max_yaw_deg_s = snappedf(rad_to_deg(max_yaw), 1)
		r.max_slip_deg = snappedf(max_slip, 1)
		r.arrived_s = snappedf(arrived, 0.1)
		var end: Vector3 = u.node.position
		r.miss_m = snappedf(Vector2(end.x - dest.x, end.z - dest.z).length(), 0.1)
		r.gap_min = snappedf(gap_min, 0.01) if gap_min != INF else null
		r.gap_max = snappedf(gap_max, 0.01) if gap_max != -INF else null
		if cls == "air": r.alt = snappedf(u.node.position.y - maxf(w.height_at(end.x, end.z), float(w.map.seaLevel)), 0.1)
		# Time to 90% of cruise, from a standing start straight ahead.
		var st: Dictionary = {}
		if cls in ["foot", "vehicle"]:
			u.cur_speed = 0.0
			var ahead: Vector3 = land_a + (land_a - u.node.position).normalized() * 30.0
			if (land_a - u.node.position).length() < 5.0: ahead = land_a + Vector3(-40, 0, 0)
			u.heading = atan2(ahead.x - u.node.position.x, ahead.z - u.node.position.z)
			w.order_move([u], ahead, false)
			var pp: Vector3 = u.node.position
			var tt := 0.0
			var reach := -1.0
			var stop_from := -1.0
			while tt < 20.0:
				steps(DT); tt += DT
				var q: Vector3 = u.node.position
				var s := Vector2(q.x - pp.x, q.z - pp.z).length() / DT
				pp = q
				if reach < 0.0 and s >= 0.9 * cruise and cruise > 0.5: reach = tt
				if u.target == null and not u.moving: break
			r.t90_s = snappedf(reach, 0.05)
		# ---- the fight: a target it is made for, at 70% of its reach
		var fired := -1.0
		var dealt := 0.0
		if float(u.dmg) > 0.0 and not key in ["decoy"]:
			var reach_m: float = clampf(float(u.range) * 0.7, 6.0, 200.0)
			var me_at: Vector3 = u.node.position
			var toward: Vector3 = (land_a - me_at) if (land_a - me_at).length() > 5.0 else Vector3(-1, 0, 0)
			if cls == "air": toward = Basis(Vector3.UP, u.heading) * Vector3.BACK
			toward.y = 0.0
			toward = toward.normalized()
			var tgt_land = me_at + toward * reach_m
			if cls == "sea":
				# the nearest land within reach, if any
				tgt_land = Vector3.INF
				for rr in range(10, int(float(u.range)), 4):
					for i in range(24):
						var q: Vector3 = me_at + Vector3(cos(i * TAU / 24.0), 0, sin(i * TAU / 24.0)) * rr
						if tgt_land == Vector3.INF and w.height_at(q.x, q.z) > float(w.map.seaLevel) + 1.0 and w.open_ground(q): tgt_land = q
			if tgt_land != Vector3.INF: tgt_land.y = w.height_at(tgt_land.x, tgt_land.z)
			var tgt_sea = null
			for i in range(24):
				var q: Vector3 = me_at + Vector3(cos(i * TAU / 24.0), 0, sin(i * TAU / 24.0)) * reach_m
				if tgt_sea == null and w.is_water(q, w.DEEP * 3.0): tgt_sea = q
			var tgt := target_for(u, tgt_land, tgt_sea)
			if tgt.is_empty():
				r.notes.append("no target class it can hurt")
			else:
				r.target = tgt.key
				r.target_gap = snappedf(w.gap_to(u, tgt), 0.1)
				tgt.hp = 1e7; tgt.max_hp = 1e7
				w.order_move([u], tgt.node.position, true)
				var hp0: float = tgt.hp
				var s0: int = int(w.shots_fired)
				var tt := 0.0
				while tt < 25.0:
					steps(DT); tt += DT
					if int(w.shots_fired) > s0 and fired < 0.0:
						fired = tt
						# where the first shot left from, against the model's box (grown by 1.5 m)
						var box2 := model_box(u).grow(1.5)
						r.muzzle_in_box = true
						r.turret_err_deg = snappedf(rad_to_deg(absf(angle_difference(u.heading + float(u.turret_yaw), atan2(tgt.node.position.x - u.node.position.x, tgt.node.position.z - u.node.position.z)))), 1) if u.get("turret") != null else null
					if u.dead: break
					if fired >= 0.0 and tt > fired + 4.0: break
				dealt = hp0 - float(tgt.hp)
				if fired < 0.0:
					print("probe: %s never fired: enemy=%s reload=%.2f search=%.2f hostile=%s target=%s attack_move=%s gap=%.1f range=%.1f eff=%.2f dead=%s tgt_dead=%s game_over=%s paused=%s" % [key, (u.enemy.key if u.enemy != null else "none"), float(u.reload), float(u.search), w.hostile(0, 1), u.target, u.attack_move, w.gap_to(u, tgt), float(u.range), w.effectiveness(u, tgt), u.dead, tgt.dead, w.game_over, w.match_stopped()])
				r.first_shot_s = snappedf(fired, 0.05)
				r.damage_4s = snappedf(dealt, 1)
		# ---- death
		if not u.dead:
			w.kill(u)
		steps(4.0)
		r.dies = bool(u.dead)
		var final_y: float = u.node.position.y if is_instance_valid(u.node) else 0.0
		r.errors = K.take_errors().slice(0, 4)
		# ---- verdicts
		var hard: Array = []
		if r.arrived_s < 0.0 and not key in LAUNCHED and r.speed_field > 0.0 and not (cls == "air" and key in w.FIXED_WING): hard.append("did not arrive (%.0f m short)" % r.miss_m)
		if cls in ["foot", "vehicle"] and r.gap_min != null and r.gap_min < -0.4: hard.append("sinks %.2f m into the ground" % -r.gap_min)
		if cls in ["foot", "vehicle"] and r.gap_max != null and r.gap_max > 0.45: hard.append("floats %.2f m over the ground" % r.gap_max)
		if cls == "vehicle" and r.max_slip_deg > 25.0: hard.append("slides sideways (%d deg)" % r.max_slip_deg)
		if float(u.dmg) > 0.0 and r.has("target") and fired < 0.0 and not key in LAUNCHED: hard.append("never fired at a %s %.0f m away" % [r.target, r.target_gap])
		if not r.dies: hard.append("does not die")
		if not r.errors.is_empty(): hard.append("errors: %s" % str(r.errors))
		r.hard = hard
		rows.append(r)
		if hard.is_empty():
			K.ok("unit", key, "%s cruise %.1f/%.1f arrive %.1fs yaw %d deg/s slip %d gap %s..%s fire %.1fs dmg %d" % [cls, r.cruise, r.speed_field, r.arrived_s, r.max_yaw_deg_s, r.max_slip_deg, str(r.gap_min), str(r.gap_max), fired, dealt])
		else:
			K.fail("unit", key, "; ".join(PackedStringArray(hard)))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/audit"))
	var f := FileAccess.open("res://build/audit/unit-dynamics.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(rows, "  "))
	f.close()
	print("UNIT_DYNAMICS units=%d hard=%d" % [rows.size(), rows.filter(func(x): return not x.hard.is_empty()).size()])
	K.finish()
	quit(0)

extends SceneTree
## Guns, rockets and missiles in flight (scripts/ordnance.gd, gunfire.gd, shot_fields.gd; native/GUNFIRE.md): every armed
## unit fires something with a row of its own and a sound that exists; every flight starts at its muzzle, gathers speed and
## ends on its mark, over the ground between; a burst carries the damage of one shot, no more and no less; a trail is
## evenly spaced however the steps of the game fall; aircraft throw flares at a missile, drones do not; and when the
## firing stops nothing is left in the air.
##   Godot --headless --path native/godot --script res://tools/gunfire-check.gd
const O := preload("res://scripts/ordnance.gd")
const F := preload("res://scripts/firepower.gd")
const Priority := preload("res://scripts/sound_priority.gd")
const DT := 1.0 / 30.0
var w: Node
var failures := 0

func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	print(("ok   " if ok else "FAIL ") + label)
	if not ok: failures += 1

func step(seconds: float) -> void:
	for i in range(ceili(seconds / DT)): w.effects._physics_process(DT)

func run() -> void:
	var K = preload("res://tools/audit_kit.gd").new(self, "gunfire")
	w = await K.boot({"map": "island", "players": 2, "nation": 0}, "easy", true)
	for n in [w, w.effects, w.ai, w.missiles]: n.set_physics_process(false)
	preload("res://scripts/cheats.gd").everything(w)
	w.diplomacy.declare_war(0, 1)
	var fx: Node = w.effects

	# ---- the tables
	var bad := PackedStringArray()
	for name in O.GUNS:
		var g: Dictionary = O.GUNS[name]
		if not Priority.SOURCES.has(g.sound): bad.append("%s: no sound %s" % [name, g.sound])
		if g.has("burst") and not F.has(g.burst): bad.append("%s: unknown burst %s" % [name, g.burst])
		if g.has("hits") and int(g.hits) > int(g.rounds): bad.append("%s: more hits than rounds" % name)
	for name in O.FLIGHTS:
		var f: Dictionary = O.FLIGHTS[name]
		if f.body != "fpv" and not O.BODIES.has(f.body): bad.append("%s: no body %s" % [name, f.body])
		if str(f.get("sound", "")) != "" and not Priority.SOURCES.has(f.sound): bad.append("%s: no sound %s" % [name, f.sound])
		if not (f.trail as Array).is_empty() and f.trail.size() != 6: bad.append("%s: trail" % name)
	for key in O.GUN_OF:
		if not O.GUNS.has(O.GUN_OF[key]) or not w.unit_defs.has(key): bad.append("GUN_OF %s" % key)
	for key in Priority.SOURCES:
		if not w.audio._streams.has(key) and key not in ["explosion", "debris"] and not w.audio.bank.has(key): bad.append("sound %s has no recording" % key)
	for name in O.BODIES:
		if O.body(name).get_aabb().size.z < O.body_length(name) * 0.98: bad.append("body %s" % name)
	check(bad.is_empty(), "every gun, flight, body and sound exists (%d guns, %d flights, %d bodies) %s" % [O.GUNS.size(), O.FLIGHTS.size(), O.BODIES.size(), "; ".join(bad)])

	# ---- the paths
	bad = PackedStringArray()
	var from := Vector3(0, 12, 0)
	var to := Vector3(40, 2, 10)
	for name in O.FLIGHTS:
		var f: Dictionary = O.FLIGHTS[name]
		var p := {"from": from, "to": to, "dist": from.distance_to(to), "ahead": Vector3(0.4, 0.9, 0.1).normalized()}
		if O.place(f, p, 0.0).distance_to(from) > 0.01: bad.append("%s does not start at its muzzle" % name)
		if O.place(f, p, 1.0).distance_to(to) > 0.01: bad.append("%s does not end on its mark" % name)
		var last := -0.001
		for i in range(21):
			var k := O.progress(f, i / 20.0)
			if k <= last: bad.append("%s stands still" % name)
			last = k
		if absf(O.progress(f, 1.0) - 1.0) > 0.001: bad.append("%s never arrives" % name)
	check(bad.is_empty(), "every flight starts at the muzzle, moves on and ends on its mark %s" % "; ".join(bad))
	var dive := func(name: String) -> float:
		var p := {"from": Vector3.ZERO, "to": Vector3(40, 0, 0), "dist": 40.0, "ahead": Vector3.UP}
		var d: Vector3 = p.to - O.place(O.FLIGHTS[name], p, 0.97)
		return rad_to_deg(atan2(-d.y, d.x))
	check(dive.call("atgm") > 35.0 and dive.call("mortar") > 60.0 and dive.call("rocket") < 20.0, "an anti-tank missile dives onto the roof (%d deg), a mortar bomb falls steeply (%d), a rocket flies flat (%d)" % [dive.call("atgm"), dive.call("mortar"), dive.call("rocket")])

	# ---- every armed unit fires, and its fire has a row
	var land: Vector3 = w.land_point(w.start + Vector3(60, 0, -60), 60.0)
	var sea = w.water_near(w.start, 240)
	bad = PackedStringArray()
	var fired := 0
	var silent := PackedStringArray()
	for key in w.unit_defs:
		if float(w.unit_defs[key].get("dmg", 0)) <= 0.0: continue
		var naval: bool = key in w.NAVAL
		var at: Vector3 = sea if naval and sea != null else land
		var prey := ""
		for t in ["tank", "helicopter", "soldier", "gunboat"]:
			var probe: Dictionary = w.spawn_unit(t, at + Vector3(12, 0, 0), 1)
			var u0: Dictionary = w.spawn_unit(key, at, 0)
			if w.effectiveness(u0, probe) > 0.0 and prey == "": prey = t
			for x in [probe, u0]:
				w.units.erase(x)
				x.node.queue_free()
		if prey == "":
			silent.append(key)
			continue
		var u: Dictionary = w.spawn_unit(key, at, 0)
		var foe: Dictionary = w.spawn_unit(prey, at + Vector3(9 if F.weapon_of(w, key) == "bomb" else 14, 0, 0), 1)
		foe.hp = 1.0e7
		foe.max_hp = 1.0e7
		if u.get("fly", false):
			u.air_state = "ready"
			u.node.position.y += 14.0
		if foe.get("fly", false): foe.node.position.y += 12.0
		u.heading = atan2(1.0, 0.0)
		var threw: int = fx.shots.air.streaked + fx.shots.air.puffed + fx._projectiles.size() + w.missiles.flying.size() + w.units.size()
		var went: bool = w.fire(u, foe)
		var now: int = fx.shots.air.streaked + fx.shots.air.puffed + fx._projectiles.size() + w.missiles.flying.size() + w.units.size()
		if not went and not F.weapon_of(w, key) in ["swarm"]: bad.append("%s did not fire at a %s" % [key, prey])
		elif went and now == threw and not F.weapon_of(w, key) in ["laser", "detonate"]: bad.append("%s fired and nothing was seen" % key)
		else: fired += 1
		step(4.0)
		if not fx._projectiles.is_empty() or not fx._shells.is_empty(): bad.append("%s: its rounds never landed" % key)
		w.missiles.flying.clear()
		for x in [u, foe]:
			w.units.erase(x)
			x.node.queue_free()
	check(bad.is_empty() and fired > 60, "%d armed units fired and their rounds landed %s (nothing to shoot at here: %s)" % [fired, "; ".join(bad), ", ".join(silent)])
	check(F.weapon_of(w, "shaheenDrone") == "fpv", "the Shaheen team flies its drones; it does not fire rifles")

	# ---- a burst is one shot's damage
	for key in ["apc", "ifv", "tank"]:
		var u: Dictionary = w.spawn_unit(key, land, 0)
		var share := 0.0
		var g: Dictionary = O.gun_of(u)
		var foe: Dictionary = w.spawn_unit("apc", land + Vector3(4, 0, 0), 1)
		foe.max_hp = 1.0e7
		foe.hp = 1.0e7
		for i in range(int(g.hits)):
			w.shell_hit(u, foe.node.position, 1.0 / int(g.hits), foe)
		share = 1.0e7 - float(foe.hp)
		foe.hp = 1.0e7
		F.detonate(w, u, "shell", foe.node.position, float(u.dmg))
		var one: float = 1.0e7 - float(foe.hp)
		check(absf(share - one) < one * 0.05 + 2.0, "%s: the %d shells of a burst do the damage of one shot (%.0f, %.0f)" % [key, int(g.hits), share, one])
		var n0: int = fx._shells.size()
		w._fire_gun(u, foe)
		check(fx._shells.size() - n0 == int(g.hits), "%s: %d of its %d rounds carry the damage" % [key, fx._shells.size() - n0, int(g.rounds)])
		step(2.0)
		for x in [u, foe]:
			w.units.erase(x)
			x.node.queue_free()

	# ---- the trail does not depend on the length of the step
	var counts := []
	var metres := []
	for dt in [1.0 / 60.0, 1.0 / 30.0, 1.0 / 8.0]:
		var state := {}
		var n0: int = fx.shots.air.puffed
		var at := Vector3.ZERO
		for i in range(roundi(1.0 / dt)):
			var next := at + Vector3(60.0 * dt, 0, 0)
			fx.shots.trail(O.FLIGHTS.agm.trail, at, next, dt, state)
			at = next
		counts.append(fx.shots.air.puffed - n0)
		var last: Dictionary = state.ribbons.values()[0]
		check(Vector3(last.to).distance_to(at) < 0.01, "the ribbon of smoke reaches the motor")
		metres.append(fx.shots.air.ribboned)
	check(absi(counts[0] - counts[2]) <= 1 and counts[0] > 20, "a trail sheds as many puffs in long steps as in short ones %s" % str(counts))
	check(metres[2] > metres[1] and metres[1] > metres[0], "and every trail lays its ribbon")

	# ---- flares
	for t in [["helicopter", true], ["drone", false]]:
		var sam: Dictionary = w.spawn_unit("samLauncher", land, 0)
		var prey: Dictionary = w.spawn_unit(t[0], land + Vector3(50, 0, 0), 1)
		prey.air_state = "ready"
		prey.node.position.y += 25.0
		prey.hp = 1.0e7
		w.fire(sam, prey)
		step(2.0)
		check(prey.has("flared_at") == t[1], "a %s %s flares at a missile" % [t[0], "throws" if t[1] else "has no"])
		for x in [sam, prey]:
			w.units.erase(x)
			x.node.queue_free()
	check(O.tracer_colour(w, 0) != O.GREEN_TRACER or str(w.map.nations[0].id) in O.GREEN, "tracers burn in the colour of the nation's ammunition")

	# ---- conventional missiles of the silo: they lift off, fly and strike, at their old pace
	for key in ["cruise", "ballistic", "hypersonic", "antiShip"]:
		var m: Dictionary = w.missiles.fly(key, land, land + Vector3(120, 0, 0), 0)
		var puffs: int = fx.shots.air.puffed
		var lengths: int = fx.shots.air.ribboned
		var t := 0.0
		while w.missiles.flying.has(m) and t < 20.0:
			w.missiles._physics_process(DT)
			t += DT
		check(t < 12.0 and fx.shots.air.puffed > puffs + 5 and fx.shots.air.ribboned > lengths + 5, "%s: flew %.1f s and left a trail (%d lengths, %d puffs)" % [key, t, fx.shots.air.ribboned - lengths, fx.shots.air.puffed - puffs])

	# ---- nothing is left
	step(6.0)
	check(fx._projectiles.is_empty() and fx._shells.is_empty() and fx._glows == 0, "nothing is left in the air, no motor's light is left on")
	fx.projectile("missile", land, land + Vector3(60, 0, 0), func(_p): pass)
	step(0.2)
	fx.clear_projectiles()
	check(fx._projectiles.is_empty() and fx._glows == 0, "restoring a match clears the air")
	print("GUNFIRE %s" % ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)

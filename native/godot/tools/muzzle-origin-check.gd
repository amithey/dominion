extends SceneTree
## Howitzers and rocket launchers fire from their turret, where it is laid. Every ground vehicle with a turret whose
## weapon is a shell, a rocket salvo, guided rockets or thermobaric rockets is turned to face north with its turret laid
## east at a target, and fires once: the round must start at the turret (a howitzer's at the end of its barrel, out to
## the east) and not 1.5 m ahead of the hull's nose, where it used to start whichever way the turret pointed.
const DT := 1.0 / 30.0
const Firepower := preload("res://scripts/firepower.gd")
var w: Node
var failures := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	print(("ok   " if ok else "FAIL ") + label)
	if not ok: failures += 1
func run() -> void:
	var K = preload("res://tools/audit_kit.gd").new(self, "muzzle")
	w = await K.boot({"map": "island", "players": 2, "nation": 0}, "easy", true)
	w.set_physics_process(false); w.effects.set_physics_process(false); w.ai.set_physics_process(false); w.missiles.set_physics_process(false)
	preload("res://scripts/cheats.gd").everything(w)
	w.diplomacy.declare_war(0, 1)
	var at: Vector3 = w.land_point(w.start + Vector3(80, 0, -60), 60.0)
	var tried := 0
	var keys: Array = w.unit_defs.keys()
	keys.sort()
	for key in keys:
		if not key in w.VEHICLES: continue
		var weapon: String = Firepower.weapon_of(w, key)
		if not weapon in ["shell_arc", "rocket_salvo", "guided", "thermobaric"]: continue
		w.economy.grant_test_resources()
		var u: Dictionary = w.spawn_unit(key, at, 0)
		if u.turret == null:
			print("     %s (%s): no turret, fires from the hull" % [key, weapon])
			w.units.erase(u); u.node.queue_free(); continue
		u.heading = 0.0
		w.place_on_ground(u, at)
		var tgt_at: Vector3 = at + Vector3(40, 0, 0)
		tgt_at.y = w.height_at(tgt_at.x, tgt_at.z)
		var tgt: Dictionary = w.spawn_unit("apc", tgt_at, 1)
		u.turret_yaw = PI * 0.5   # laid east (+x), across the hull
		u.turret.basis = Basis(u.turret.get_meta("axis"), u.turret_yaw)
		w._physics_process(DT)
		u.turret_yaw = PI * 0.5
		u.turret.basis = Basis(u.turret.get_meta("axis"), u.turret_yaw)
		var n0: int = w.effects._projectiles.size()
		w.fire_weapon(u, tgt, weapon)
		if w.effects._projectiles.size() == n0:
			check(false, "%s (%s) fired nothing" % [key, weapon])
		else:
			tried += 1
			var from: Vector3 = w.effects._projectiles[n0].from
			var off: Vector3 = from - u.node.position
			var tur: Vector3 = u.turret.global_position
			var gap := Vector2(from.x - tur.x, from.z - tur.z).length()
			var ok: bool = off.z < 1.2 and gap <= float(u.get("muzzle", 4.0)) + 0.6 and (weapon != "shell_arc" or off.x > 1.0)
			check(ok, "%s (%s): the round starts at its turret (%.1f m east, %.1f m north of the hull's centre; %.1f m from the turret)" % [key, weapon, off.x, off.z, gap])
		w.units.erase(tgt); tgt.node.queue_free()
		w.units.erase(u); u.node.queue_free()
	check(tried >= 3, "turreted howitzers and launchers tried: %d" % tried)
	print("MUZZLE_ORIGIN %s" % ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)

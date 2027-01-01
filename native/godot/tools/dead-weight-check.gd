extends SceneTree
## Heavy things nobody steers, and what moves them (dead_weight.gd, and the parts of motion.gd, flight.gd, debris.gd, building_wounds.gd and
## weather.gd that go with it): recoil by the gun's bearing, grip, a hull over a crest, wrecks shoved aside, thrown turrets on a slope,
## aeroplanes that plough on, ships that rock and go down, debris against walls and under a second shell, a building that leans, the wind.
## Run: Godot --headless --path native/godot --script res://tools/dead-weight-check.gd
const DT := 1.0 / 30.0
var w: Node
var DW := preload("res://scripts/dead_weight.gd")
var errors: Array[String] = []
var passed := 0

func _initialize() -> void: call_deferred("run")

func check(ok: bool, label: String) -> void:
	print(("ok   " if ok else "FAIL ") + label)
	if ok: passed += 1
	else: errors.append(label)

func flat(a: Vector3, b: Vector3) -> float: return Vector2(a.x - b.x, a.z - b.z).length()

func step(n := 1, each := Callable()) -> void:
	for i in range(n):
		w._physics_process(DT)
		w.effects._physics_process(DT)
		w.effects.debris._physics_process(DT)
		if each.is_valid(): each.call()

func put(key: String, at: Vector3, heading := 0.0, owner := 0) -> Dictionary:
	var u: Dictionary = w.spawn_unit(key, Vector3(at.x, w.height_at(at.x, at.z), at.z), owner)
	u.heading = heading
	w.place_on_ground(u, u.node.position)
	return u

func open_field(room: float) -> Vector3:
	for ring in range(3, 30):
		for a in range(16):
			var c: Vector3 = w.start + Vector3(cos(a * TAU / 16.0), 0, sin(a * TAU / 16.0)) * ring * 12.0
			var ok := true
			for i in range(16):
				for r in [0.0, room * 0.5, room]:
					var p: Vector3 = c + Vector3(cos(i * TAU / 16.0), 0, sin(i * TAU / 16.0)) * r
					ok = ok and w.open_ground(p) and w.height_at(p.x, p.z) > float(w.map.seaLevel) + 1.0
			if ok: return Vector3(c.x, w.height_at(c.x, c.z), c.z)
	return w.start

func run() -> void:
	seed(5)
	set_meta("match_config", {"map": "island", "players": 2, "nation": 0, "opening": "light", "style": "sandbox"})
	change_scene_to_file("res://world.tscn")
	for i in range(40000):
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true and current_scene.get("menu") != null:
			w = current_scene
			break
	w.start_match("easy")
	w.menu.close()
	preload("res://tools/test_kit.gd").quiet(w)
	w.ai.set_physics_process(false)
	for n in [w, w.effects, w.effects.debris]: n.set_physics_process(false)
	w.economy.grant_test_resources()
	w.diplomacy.declare_war(0, 1)
	w.weather.set_process(false)
	w.weather.wet = 0.0
	w.weather.snow_lies = 0.0
	var field := open_field(34.0)

	# Guns and springs.
	var tank := put("tank", field)
	step(20)
	tank.sus_pitch_v = 0.0; tank.sus_roll_v = 0.0
	w.Motion.recoil(tank, 1.0, 0.0)
	check(tank.sus_pitch_v < -1.0 and absf(tank.sus_roll_v) < 0.01, "a gun fired ahead rocks the hull back")
	tank.sus_pitch_v = 0.0
	w.Motion.recoil(tank, 1.0, PI * 0.5)
	check(absf(tank.sus_pitch_v) < 0.01 and absf(tank.sus_roll_v) > 1.0, "fired over the side it rolls it")
	var up := [0.0]
	tank.cur_speed = 5.0
	tank.erase("rode")
	for i in range(60):   # a crest: the ground rises at 1.5 m/s, then falls
		up[0] = maxf(up[0], w.Motion.bounce(tank, 0.05 * i if i < 30 else 1.5 - 0.05 * (i - 30), DT))
	check(up[0] > 0.02 and up[0] <= w.Motion.LIFT, "over a crest the hull lifts on its springs (%.0f cm)" % (up[0] * 100.0))
	tank.cur_speed = 0.0
	for i in range(90): w.Motion.bounce(tank, 0.0, DT)
	check(tank.bounce == 0.0, "and settles")

	# Grip.
	var dry := [0.0, 0.0]
	for k in range(2):
		w.weather.wet = float(k)
		var lorry := put("supplyTruck", field + Vector3(-12, 0, -25))
		lorry._grip_until = -1.0
		w.order_move([lorry], field + Vector3(-12, 0, 25))
		for i in range(60):
			if float(lorry.get("cur_speed", 0.0)) > 0.0: break
			step()
		step(40)
		dry[k] = lorry.cur_speed
		w.units.erase(lorry); lorry.node.queue_free()
	w.weather.wet = 0.0
	check(dry[1] < dry[0] * 0.95 and dry[1] > dry[0] * 0.5, "in mud a lorry pulls away slower (%.1f m/s against %.1f m/s)" % [dry[1], dry[0]])

	# A wreck in the way.
	w.units.erase(tank); tank.node.queue_free()
	var hulk := put("supplyTruck", field, 0.3, 1)
	w.kill(hulk)
	step(2)
	var lay: Vector3 = hulk.node.position
	tank = put("tank", field + Vector3(0.4, 0, -18))
	w.order_move([tank], field + Vector3(0, 0, 18))
	var nearest := [INF]
	step(330, func(): nearest[0] = minf(nearest[0], flat(tank.node.position, hulk.node.position)))
	check(flat(hulk.node.position, lay) > 1.0 and nearest[0] > 2.6, "a tank shoves a wreck aside (%.1f m) and does not drive through it (%.1f m)" % [flat(hulk.node.position, lay), nearest[0]])
	check(flat(tank.node.position, field + Vector3(0, 0, 18)) < 3.0, "and gets where it was sent")

	# A turret thrown off comes to rest along the ground, and the next shell throws it again.
	w.kill(tank)
	var piece := Node3D.new()
	w.add_child(piece)
	piece.global_position = tank.node.position + Vector3.UP * 2.0
	tank.toss = {"node": piece, "vel": Vector3(2, 11, 1), "spin": Vector3(3, 1, 2), "rest": false}
	step(240)
	var p := piece.global_position
	check(tank.toss.rest and absf(p.y - w.height_at(p.x, p.z) - 0.3) < 0.1, "a turret thrown off lands and lies still")
	check(absf(piece.global_basis.y.normalized().dot(w.normal_at(p.x, p.z))) > 0.97, "along the slope")
	w.rebuild_grid()
	DW.blast(w, p + Vector3(1, 0, 0), 20.0, 2.0)
	check(not tank.toss.rest and tank.get("rocked", false), "a burst beside it throws it again and rocks the wreck")
	step(240)
	check(tank.toss.rest, "and it lies still again")

	# Aeroplane and helicopter.
	for key in ["jet", "helicopter"]:
		var craft: Dictionary = w.spawn_unit(key, field + Vector3(0, 0, -30), 0)
		craft.air_state = "ready"; craft.sortie_left = 9999.0; craft.heading = 0.0
		w.order_move([craft], field + Vector3(0, 0, 300))
		step(40)
		if key == "helicopter": w.Motion.shove(craft, craft.node.position + Vector3.LEFT, 0.8)
		if key == "helicopter": check(craft.has("buffet"), "a burst beside a helicopter throws it about")
		w.kill(craft)
		var struck := [Vector3.INF]
		var deep := [0.0]
		step(330, func():
			if craft.get("crashed", false):
				if struck[0] == Vector3.INF: struck[0] = craft.node.position
				deep[0] = maxf(deep[0], absf(craft.node.position.y - w.height_at(craft.node.position.x, craft.node.position.z))))
		var wet: bool = w.height_at(struck[0].x, struck[0].z) < float(w.map.seaLevel)
		check(craft.crashed and not craft.has("skid") or wet, "a %s comes down and comes to rest" % key)
		if not wet: check(deep[0] < 0.3, "on the ground, not in it (%.2f m)" % deep[0])
		if key == "jet" and not wet: check(flat(craft.node.position, struck[0]) > 3.0, "the jet ploughs on %.1f m" % flat(craft.node.position, struck[0]))

	# Ships.
	var sea = w.water_near(w.start, 320, 3.0)
	check(sea != null, "open water for the ships")
	if sea != null:
		var boat: Dictionary = w.spawn_unit("gunboat", sea, 0)
		step(30)
		var still: float = absf(float(boat.get("heel", 0.0)))
		w.Motion.recoil(boat, 1.4, PI * 0.5)
		var most := [0.0]
		step(60, func(): most[0] = maxf(most[0], absf(float(boat.heel))))
		check(most[0] > still + 0.01 and most[0] < 0.3, "a broadside sets a boat rocking (%.3f rad)" % most[0])
		step(300)
		check(absf(float(boat.heel)) < 0.02, "and she steadies")
		var ways := {}
		for k in range(4):
			var ship: Dictionary = w.spawn_unit("gunboat", sea, 0)
			ship.phase = (k + 0.5) / 7.0
			var y: float = ship.node.position.y
			w.kill(ship)
			step(150)
			var early: float = y - ship.node.position.y
			step(195)
			check(early < 6.0 and y - ship.node.position.y > early + 4.0, "a ship goes down slowly, then fast (%.1f m, then %.1f m)" % [early, y - ship.node.position.y])
			ways[[roundi(ship.sinking.pitch * 10), roundi(absf(ship.sinking.roll) * 10)]] = true
			step(20)
		check(ways.size() == 4, "in four different ways")

	# Debris.
	var d = w.effects.debris
	d.clear()
	var slot: int = d.launch(0, field + Vector3(0, 0.5, 0), Vector3(1, 2, 0), 0.5, Color.GRAY, {"stay": 60.0})
	step(120)
	var rest: Vector3 = d._pos[slot]
	check(d._spin[slot] == 0.0, "a piece lies still")
	d.kick(rest + Vector3(0.5, 0, 0), 8.0, 8.0)
	step(8)
	check(d._pos[slot].distance_to(rest) > 0.4, "a burst beside it throws it again (%.1f m)" % d._pos[slot].distance_to(rest))
	d._learn_walls()
	d._walls_at = w.game_time
	var house = null
	for b in w.buildings:
		if not b.dead and b.get("built", true) and not b.def.get("water", false): house = b; break
	check(house != null, "a building to throw at")
	if house != null:
		var half: float = float(house.footprint) * 0.38
		var out := Vector3(1, 0, 0)
		slot = d.launch(0, house.root.position + out * (half + 3.0) + Vector3.UP * 1.5, -out * 14.0 + Vector3.UP * 2.0, 0.4, Color.GRAY, {"stay": 60.0})
		var inside := [INF]
		for i in range(60):
			d._walls_at = w.game_time
			d._physics_process(DT)
			inside[0] = minf(inside[0], flat(d._pos[slot], house.root.position))
		check(inside[0] >= half - 0.01, "debris strikes a wall and falls at its foot (%.1f of %.1f m)" % [inside[0], half])
		# It comes down toward its wounds.
		var mi := MeshInstance3D.new()
		house.root.add_child(mi)
		house._wounded = [mi]
		house.wounds = [{"at": Vector3(2, 2, 0), "normal": Vector3.RIGHT, "r": 2.0, "stuff": "masonry"}]
		var toward: Vector3 = house.root.global_basis * Vector3.RIGHT
		house._wounded = [mi]
		w.wounds.collapse(house)
		var f: Dictionary = w.wounds._falling[-1]
		for i in range(120): w.wounds.step(DT)
		check(f.lean.normalized().dot(toward.normalized()) > 0.95, "a building comes down toward the side that was shot away (%s, %s)" % [f.lean, toward])

	# The wind.
	var calm: Vector3 = w.weather.wind(0.0)
	w.weather.state.w = 1.0
	check(w.weather.wind(0.0).length() > calm.length() + 1.0, "a storm blows harder than a breeze (%.1f against %.1f m/s)" % [w.weather.wind(0.0).length(), calm.length()])
	w.effects.set_wind(Vector3(3, 0, 0))
	check(w.effects._smoke.gravity.x > 1.0 and w.effects._smoke.gravity.y > 0.0, "and smoke goes with it")
	print("DEAD_WEIGHT %d passed, %d failed" % [passed, errors.size()])
	print("DEAD_WEIGHT_CHECK " + ("PASS" if errors.is_empty() else "FAIL"))
	quit(0 if errors.is_empty() else 1)

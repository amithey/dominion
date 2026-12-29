extends SceneTree
## Pictures of aircraft at work: build/<folder>/<scene>.png.
## xvfb-run -a -s "-screen 0 1600x900x24" godot --path . --rendering-driver vulkan --resolution 1600x900 --script res://tools/aircraft-views.gd -- <folder> [scene ...]
const DT := 1.0 / 30.0
const SCENES := ["tankers", "forward", "runway", "burner", "boom", "hose", "catapult", "arrest", "frigate", "farp", "gun", "night"]
var w: Node
var A
var folder := ""
var airfield: Dictionary
var helipad: Dictionary
var water: Vector3

func _initialize() -> void: call_deferred("run")

func step(seconds: float, until := Callable()) -> bool:
	var t := 0.0
	while t < seconds:
		w._physics_process(DT)
		w.effects._physics_process(DT)
		w.game_time += DT
		w.weather.clock_s += DT   # (the waves keep the game's time here, not the slow renderer's)
		t += DT
		if until.is_valid() and until.call(): return true
	return false

## `eye` and `aim` are in the unit's own space when `about` is a unit.
func shot(name: String, about, eye: Vector3, aim := Vector3(0, 0.6, 0), fov := 42.0, before := 1.0) -> void:
	# The last stretch is run frame by frame with the camera in place, so what is drawn only when seen has time to form.
	var frames := int(before / DT)
	for i in range(frames + 1):
		var pose: Transform3D = Transform3D(Basis(Vector3.UP, about.heading), about.node.global_position) if about is Dictionary else Transform3D(Basis.IDENTITY, about)
		w.camera.fov = fov
		w.camera.look_at_from_position(pose * eye, pose * aim)
		w.cam_focus = pose.origin
		if i < frames: step(DT * 0.5)
		if i % 3 == 0 or i == frames: await process_frame
	w.weather.apply(w.game_time)
	for i in range(3): await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [folder, name])
	print("shot ", name, " ", Time.get_ticks_msec() / 1000.0)

func made(key: String, at: Vector3, type_name := "", heading := 0.0) -> Dictionary:
	var u: Dictionary = w.spawn_unit(key, at, 0)
	if u.get("fly", false):
		u.air_state = "ready"
		if type_name != "" and u.has("load"):
			u.airframe = A.Frames.of_name(key, type_name)
			u.load = A.Frames.load_of(key, u.airframe)
			A.rearm(u)
		u.node.position = at
	u.heading = heading
	u.node.basis = Basis(Vector3.UP, heading)
	return u

func up(at: Vector3, h: float) -> Vector3:
	return Vector3(at.x, maxf(w.height_at(at.x, at.z), 0.0) + h, at.z)

func clear() -> void:
	for u in w.units.duplicate():
		if not u.dead: preload("res://scripts/future_weapons.gd").stow(w, u)

func run() -> void:
	var args := OS.get_cmdline_user_args()
	folder = "res://build/" + (args[0].validate_filename() if args.size() > 0 else "aircraft")
	DirAccess.make_dir_recursive_absolute(folder)
	seed(5)
	set_meta("match_config", {"map": "island", "players": 2, "nation": 0, "opening": "light", "style": "sandbox"})
	change_scene_to_file("res://world.tscn")
	for i in range(15000):
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true and current_scene.get("menu") != null: break
	w = current_scene
	w.start_match("easy"); w.menu.close(); w.saves.autosave_every = 0
	preload("res://tools/test_kit.gd").quiet(w)
	w.ai.set_physics_process(false); w.set_physics_process(false); w.effects.set_physics_process(false); w.set_process(false)
	w.weather.set_process(false)
	w.economy.grant_test_resources()
	w.hud.hide(); w.info_layer.hide()
	w.diplomacy.declare_war(0, 1)
	A = w.AirOperations
	clear()
	helipad = w.place_building("helipad", w.test_site("helipad", w.start), 0, true)
	airfield = w.place_building("airfield", w.test_site("airfield", w.start), 0, true)
	# The sea point farthest from any shore: no land in the picture.
	var best := 0.0
	var half: float = float(w.map.mapSize) * 0.5 - 20.0
	for x in range(int(-half), int(half), 20):
		for z in range(int(-half), int(half), 20):
			var free := 0.0
			while free < 120.0 and range(8).all(func(i): return w.height_at(x + cos(TAU * i / 8.0) * free, z + sin(TAU * i / 8.0) * free) < float(w.map.seaLevel) - 0.5): free += 10.0
			if free > best:
				best = free
				water = Vector3(x, float(w.map.seaLevel), z)
	print("open sea ", water, " clear ", best)
	print("ready ", Time.get_ticks_msec() / 1000.0)
	for name in (SCENES if args.size() < 2 else Array(args.slice(1))):
		clear()
		await call("_" + name)
	quit()

func _tankers() -> void:
	var ids := ["usa", "france", "russia", "china", "turkiye", "israel", "brazil", "indonesia", "italy"]
	var was = w.map.nations[0].id
	var base: Vector3 = water + Vector3(0, 60, 0)
	for i in range(ids.size()):
		w.map.nations[0].id = ids[i]
		made("tanker", base + Vector3((i % 3) * 17.0 - 17.0, 0, (i / 3) * 16.0 - 16.0), "", 0.5)
	w.map.nations[0].id = was
	await shot("tankers", base, Vector3(0, 34, 40), Vector3(0, 0, 0), 48.0, 0.0)

func _forward() -> void:
	var at: Vector3 = w.test_site("forwardBase", w.start + Vector3(-60, 0, 60))
	var b: Dictionary = w.place_building("forwardBase", at, 0, true)
	w.logistics.update_supply()
	for row in [["gunship", ""], ["attackJet", "A-10C Thunderbolt II"], ["helicopter", ""]]:
		var u := made(row[0], b.node.position, row[1])
		A.park_new(w, u, b)
	made("supplyTruck", w.land_point(b.node.position + Vector3(8, 0, 9), 3.0))
	await shot("forward", b.node.position, Vector3(20, 15, 14), Vector3(0, 0, 0), 42.0, 0.5)
	await shot("forward-close", b.node.position, Vector3(12, 4.5, 11), Vector3(0, 1, -1), 50.0, 0.1)

func _runway() -> void:
	var u := made("jet", airfield.node.position)
	A.park_new(w, u, airfield)
	w.order_move([u], airfield.node.position + Vector3(200, 0, 100))
	step(30.0, func(): return u.air_state == "takeoff" and float(u.air_speed) > 9.0)
	await shot("runway", u, Vector3(4, 2.2, -13), Vector3(0, 0.8, 2), 45.0, 0.2)

func _burner() -> void:
	var u := made("jet", up(water, 32))
	var foe: Dictionary = w.spawn_unit("jet", up(water, 32) + Vector3(140, 0, 60), 1)
	foe.air_state = "ready"; foe.hp = 1.0e6
	w.order_attack([u], foe)
	step(1.0)
	await shot("burner", u, Vector3(-8, 3.2, -13), Vector3(0, 0.5, 2), 42.0, 1.0)

func _drink(taker: String, type_name: String, giver: String, out: String) -> void:
	var at := up(water, 31)
	var t := made("tanker", at, giver)
	A.Tankers.fill(t)
	w.order_patrol([t], at + Vector3(20, 0, 20))
	step(3.0)
	var u := made(taker, t.node.position + Basis(Vector3.UP, t.heading) * Vector3(4, -2, -45), type_name, t.heading)
	u.sortie_left = A.fuel_capacity(u) * 0.35
	print("sent ", A.Tankers.order(w, [u], t))
	print("linked ", step(60.0, func(): return u.get("on_pipe", false) and float(u.get("join", 0.0)) >= 1.0))
	await shot(out, u, Vector3(-13, 5.0, -4), Vector3(0, 1.4, 7), 46.0, 0.4)

func _boom() -> void: await _drink("jet", "F-15EX Eagle II", "KC-46A Pegasus", "boom")
func _hose() -> void: await _drink("carrierJet", "F/A-18E Super Hornet", "KC-46A Pegasus", "hose")

func _ship() -> Dictionary:
	var ship := made("carrier", water)
	var mark: Dictionary = w.spawn_unit("gunboat", w.water_near(water + Vector3(100, 0, 0), 200), 1)
	mark.hp = 1.0e6
	w.order_attack([ship], mark)
	return ship

func _catapult() -> void:
	var ship := _ship()
	var u := {}
	step(10.0, func():
		for o in w.units:
			if o.key == "carrierJet" and o.air_state == "takeoff" and float(o.get("air_speed", 0.0)) > 5.0: u.merge({"it": o}, true)
		return u.has("it"))
	print("launch ", u.has("it"))
	await shot("catapult", ship, Vector3(-16, 8, 20), Vector3(0, 1.5, 4), 45.0, 0.12)
	await shot("deck", ship, Vector3(-20, 22, -4), Vector3(0, 0, 0), 48.0, 0.0)

func _arrest() -> void:
	var ship := _ship()
	var u := {}
	step(4.0)
	preload("res://scripts/war_tools.gd").recall(w, ship)
	step(80.0, func():
		for o in w.units:
			if o.key == "carrierJet" and o.air_state == "rollout": u.merge({"it": o}, true)
		return u.has("it"))
	print("wire ", u.has("it"))
	await shot("arrest", ship, Vector3(-14, 6, -18), Vector3(0, 2.0, -4), 45.0, 0.05)

func _frigate() -> void:
	var ship := made("asFrigate", water)
	var u := made("navalHelicopter", up(water, 20) + Vector3(14, 0, 14))
	w.order_move([u], ship.node.position)
	step(60.0, func(): return u.air_state == "landing" and u.node.position.y < ship.node.position.y + 5.0)
	await shot("frigate-down", ship, Vector3(-11, 7, -16), Vector3(0, 2.4, -5), 42.0, 0.4)
	step(20.0, func(): return u.air_state == "parked")
	await shot("frigate", ship, Vector3(-11, 7, -16), Vector3(0, 1.6, -5), 42.0, 0.1)

func _farp() -> void:
	var at: Vector3 = _meadow()
	var u := made("gunship", up(at, 18))
	step(40.0, func(): return u.air_state == "settling" and u.node.position.y < w.height_at(u.node.position.x, u.node.position.z) + 3.0)
	made("supplyTruck", w.land_point(u.node.position + Vector3(7, 0, 3), 3.0))
	await shot("farp", u, Vector3(-9, 4, 11), Vector3(0, 1, 0), 45.0, 0.6)

func _gun() -> void:
	var at: Vector3 = w.land_point(airfield.node.position + Vector3(70, 0, 40), 60.0)
	var tank: Dictionary = w.spawn_unit("tank", at, 1)
	tank.hp = 1.0e6
	var u := made("attackJet", up(at, 24) + Vector3(-90, 0, 0), "A-10C Thunderbolt II", PI * 0.5)
	u.stores = {"air": 0, "ground": 0, "gun": int(u.load.gun)}; u.ammo = 0
	var had: int = u.stores.gun
	w.order_attack([u], tank)
	print("fired ", step(40.0, func(): return int(A.stores(u).gun) < had))
	await shot("gun", u, Vector3(-7, 3.5, -10), Vector3(0, -2, 10), 55.0, 0.05)

func _night() -> void:
	w.game_time = preload("res://scripts/daylight.gd").seconds(120)   # dusk (daylight.gd); full night by the time it flies
	var u := made("jet", airfield.node.position)
	A.park_new(w, u, airfield)
	w.order_move([u], airfield.node.position + Vector3(200, 0, 100))
	step(30.0, func(): return u.air_state == "takeoff" and float(u.air_speed) > 9.0)
	await shot("night", u, Vector3(4, 3.0, -14), Vector3(0, 0.8, 2), 45.0, 1.6)

## Open ground near the start, clear of trees and houses.
func _meadow() -> Vector3:
	var best: Vector3 = w.start
	var most := -1.0
	for r in range(40, 160, 12):
		for k in range(16):
			var p: Vector3 = w.start + Vector3(cos(TAU * k / 16.0), 0, sin(TAU * k / 16.0)) * r
			if not w.open_ground(p) or w.height_at(p.x, p.z) < float(w.map.seaLevel) + 1.0 or w.normal_at(p.x, p.z).y < 0.985: continue
			var free := 60.0
			for b in w.buildings: free = minf(free, b.node.position.distance_to(p) - 8.0)
			for tree in w.tree_parts: free = minf(free, tree.distance_to(Vector2(p.x, p.z)) * 2.0)
			if free > most:
				most = free
				best = p
	return best

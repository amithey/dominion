extends SceneTree
## Aircraft and helicopters by their real types (native/AIRCRAFT-2026-12-26.md): every type in the game has real figures; range
## follows the combat radius; the right weapon for each target; gun and missile passes; turning away from a missile; the forward
## base and where it may stand; helicopters that land in the field and are filled from a lorry; a helicopter on a frigate; the
## carrier's own aircraft from the catapult to the wire; tankers and who can drink from them; saves.
## `-- table sorties combat field sea tanker save` runs only those parts (about ten seconds each).
const DT := 1.0 / 30.0
const PARTS := ["table", "sorties", "combat", "field", "sea", "tanker", "save"]
var errors: Array[String] = []
var passed := 0
var w: Node
var A
var airfield: Dictionary
var helipad: Dictionary
var finished := []

func _initialize() -> void: call_deferred("run")

func check(ok: bool, label: String) -> void:
	print(("ok   " if ok else "FAIL ") + label)
	if ok: passed += 1
	else: errors.append(label)

func step(seconds: float, until := Callable()) -> float:
	var t := 0.0
	while t < seconds:
		w._physics_process(DT)
		w.effects._physics_process(DT)
		w.game_time += DT
		t += DT
		if until.is_valid() and until.call(): break
	return t

func flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

## A plane of ours or theirs, at the airfield (or in the air at `at`).
func made(key: String, owner := 0, at = null) -> Dictionary:
	var base: Dictionary = helipad if key in A.ROTARY else airfield
	var u: Dictionary = w.spawn_unit(key, base.node.position if at == null else at, owner)
	if at == null:
		A.park_new(w, u, base)
	else:
		u.air_state = "ready"
		u.node.position = Vector3(at.x, maxf(w.height_at(at.x, at.z), 0.0) + 24.0, at.z)
	return u

func gone(u: Dictionary) -> void:
	if not u.dead: w.kill(u)

func as_type(u: Dictionary, type_name: String) -> void:
	u.airframe = A.Frames.of_name(u.key, type_name)
	u.load = A.Frames.load_of(u.key, u.airframe)
	A.rearm(u)

func run() -> void:
	seed(11)
	set_meta("match_config", {"map": "island", "players": 2, "nation": 0, "opening": "light", "style": "sandbox"})
	change_scene_to_file("res://world.tscn")
	for i in range(40000):
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true and current_scene.get("menu") != null:
			w = current_scene
			break
	w.start_match("easy"); w.menu.close(); w.saves.autosave_every = 0
	preload("res://tools/test_kit.gd").quiet(w)
	w.ai.set_physics_process(false); w.set_physics_process(false); w.effects.set_physics_process(false)
	w.economy.grant_test_resources()
	w.diplomacy.declare_war(0, 1)
	for u in w.units.duplicate():
		if u.owner == 1: w.kill(u)
	A = w.AirOperations
	helipad = w.place_building("helipad", w.test_site("helipad", w.start), 0, true)
	airfield = w.place_building("airfield", w.test_site("airfield", w.start), 0, true)
	var wanted: Array = Array(OS.get_cmdline_user_args()).filter(func(a): return a in PARTS)
	for part in (PARTS if wanted.is_empty() else wanted):
		print("-- ", part)
		call(part)
		check(part in finished, "%s: ran to its end" % part)
	print("AIRCRAFT %d passed, %d failed" % [passed, errors.size()])
	for e in errors: print("  FAILED: " + e)
	print("AIRCRAFT %s" % ("PASS" if errors.is_empty() else "FAIL"))
	quit(0 if errors.is_empty() else 1)

# ---------------------------------------------------------------- the table
func table() -> void:
	var bare := []
	var odd := []
	var Factions := preload("res://scripts/factions.gd")
	var was = w.map.nations[0].get("id")
	for id in Factions.IDS:
		w.map.nations[0]["id"] = id
		for key in w.unit_defs:
			if not w.unit_defs[key].get("fly", false) or key in A.TUBE_LAUNCHED or not w.unit_allowed(0, key): continue
			var spec: Dictionary = A.Frames.of(w, {"key": key, "owner": 0})
			if spec.is_empty(): bare.append("%s of %s" % [key, id])
			elif float(spec.radius_km) < 20.0 or float(spec.radius_km) > 9000.0 or A.Frames.cruise(spec) < 5.0: odd.append("%s of %s" % [key, id])
	w.map.nations[0]["id"] = was
	check(bare.is_empty(), "every aircraft of every nation has a real type's figures; without: %s" % [bare])
	check(odd.is_empty(), "and they are believable: %s" % [odd])
	var R := func(n: String, key: String) -> float: return A.Frames.radius(A.Frames.of_name(key, n))
	check(R.call("B-52H Stratofortress", "bomber") > R.call("F-15EX Eagle II", "jet") and R.call("F-15EX Eagle II", "jet") > R.call("F-35A Lightning II", "stealthFighter") and R.call("F-35A Lightning II", "stealthFighter") > R.call("AH-64E Apache", "gunship"), "radii in the order of life: B-52, F-15EX, F-35A, Apache")
	finished.append("table")

# ---------------------------------------------------------------- fuel and distance
func sorties() -> void:
	for key in ["jet", "gunship"]:
		var u := made(key)
		var home: Vector3 = u.node.position
		var reach: float = A.Frames.radius(u.airframe)
		var way := Vector3(1, 0, 0.3).normalized()
		check(A.mission_blocked(w, u, home + way * reach * 1.4) != "", "%s: a target 1.4 combat radii off is refused" % u.airframe.name)
		var there: Vector3 = home + way * reach * 0.88
		w.order_move([u], there)
		var near := [INF]
		var lowest := [INF]
		var back := [false]
		var t := step(240.0, func():
			if u.air_state == "field" and near[0] < 40.0 and not back[0]:   # a helicopter waits where it was sent until it is called home
				back[0] = A.order_land(w, u, helipad)
			near[0] = minf(near[0], flat(u.node.position, there))
			if u.air_state in ["ready", "returning"]: lowest[0] = minf(lowest[0], float(u.sortie_left))
			return u.dead or (near[0] < 40.0 and u.air_state == "parked"))
		check(not u.dead and near[0] < 40.0 and u.air_state == "parked", "%s: out to 0.88 of its radius (%d m) and home again by itself in %.0f s" % [u.airframe.name, roundi(reach), t])
		check(lowest[0] > 0.0 and float(u.sortie_left) >= A.fuel_capacity(u) - 0.1, "%s: it came back with fuel to spare and was filled up" % u.airframe.name)
		gone(u)
	finished.append("sorties")

# ---------------------------------------------------------------- weapons
func combat() -> void:
	var over: Vector3 = airfield.node.position + Vector3(60, 0, 40)
	var u := made("jet", 0, over)
	var foe := made("jet", 1, over + Vector3(90, 0, 0))
	var tank: Dictionary = w.spawn_unit("tank", w.land_point(over + Vector3(40, 0, 60), 60.0), 1)
	check(A.choose(w, u, foe) == "air" and A.choose(w, u, tank) == "ground", "missiles for the aircraft, bombs for the tank")
	var before: Dictionary = A.stores(u).duplicate()
	foe.hp = 1.0; foe.dmg = 0.0
	w.order_attack([u], foe)
	var fuel := float(u.sortie_left)
	var t := step(120.0, func():        # (a missile hits a turning fighter about one time in three)
		var held: Dictionary = A.stores(u)
		held.air = maxi(int(held.air), 1)
		u.ammo = int(held.air) + int(held.ground)   # (the two must agree, or the stores are dealt out again: after five misses bombs became missiles)
		u.sortie_left = fuel   # (nor does a run of misses end with an empty tank)
		return foe.dead)
	check(foe.dead and int(A.stores(u).air) < int(before.air) and int(A.stores(u).ground) == int(before.ground), "it shoots the aircraft down with air-to-air missiles only (%.0f s, %d to %d)" % [t, int(before.air), int(A.stores(u).air)])
	gone(u)
	var hog := made("attackJet", 0, over)
	var gun0: int = int(A.stores(hog).gun)
	hog.stores.ground = 0; hog.stores.air = 0; hog.ammo = 0
	check(gun0 > 0 and A.armed(hog) and A.choose(w, hog, tank) == "gun", "out of bombs, the A-10 still has its gun")
	var hurt: float = tank.hp
	w.order_attack([hog], tank)
	step(40.0, func(): return tank.dead or tank.hp < hurt)
	check(tank.hp < hurt or tank.dead, "and uses it on the tank (%.0f -> %.0f)" % [hurt, tank.hp])
	gone(hog)
	var second: Dictionary = w.spawn_unit("tank", w.land_point(helipad.node.position + Vector3(60, 0, 0), 60.0), 1)
	var apache := made("gunship")
	var hell: int = int(A.stores(apache).ground)
	w.order_attack([apache], second)
	t = step(60.0, func(): return second.dead)
	check(second.dead and int(A.stores(apache).ground) < hell, "the Apache destroys a tank with Hellfires (%.0f s, %d of %d passes left)" % [t, int(A.stores(apache).ground), hell])
	gone(apache)
	# Breaking away from a missile.
	var prey := made("jet", 0, over)
	step(1.0)
	w.Flight.threaten(prey, prey.node.position + Vector3(0, 0, 80))
	var h0: float = prey.heading
	var hardest := 0.0
	for i in range(40):
		step(DT)
		hardest = maxf(hardest, float(prey.get("evading", 0.0)))
	check(hardest > 0.3 and absf(angle_difference(h0, prey.heading)) > 0.3, "a missile coming makes it break (%.2f, turned %.0f degrees)" % [hardest, rad_to_deg(absf(angle_difference(h0, prey.heading)))])
	gone(prey); gone(tank); gone(second)
	finished.append("combat")

# ---------------------------------------------------------------- the field
func field() -> void:
	var out: Vector3 = w.land_point(helipad.node.position + Vector3(55, 0, 20), 60.0)
	var apache := made("gunship")
	w.order_move([apache], out)
	step(60.0, func(): return apache.air_state == "field")
	check(apache.air_state == "field" and absf(apache.node.position.y - w.height_at(apache.node.position.x, apache.node.position.z)) < 0.6, "a helicopter with nothing to do lands in the field")
	var cap: float = A.fuel_capacity(apache)
	apache.sortie_left = cap * 0.2
	step(4.0)
	var slow: float = float(apache.sortie_left)
	w.spawn_unit("supplyTruck", w.land_point(apache.node.position + Vector3(9, 0, 0), 20.0), 0)
	apache.ammo = 0; apache.stores = {"air": 0, "ground": 0, "gun": 0}
	step(25.0)
	check(float(apache.sortie_left) > cap * 0.9 and int(apache.ammo) > 0 and slow < cap * 0.4, "a supply lorry beside it fills and arms it (%.0f%%, %d passes)" % [apache.sortie_left / cap * 100.0, int(apache.ammo)])
	w.order_move([apache], helipad.node.position + Vector3(-40, 0, 30))
	step(4.0)
	check(w.airborne(apache), "and an order takes it up again")
	gone(apache)
	# The forward base.
	var hog := {"key": "attackJet", "owner": 0, "airframe": A.Frames.of_name("attackJet", "A-10C Thunderbolt II"), "load": {}}
	var viper := {"key": "jet", "owner": 0, "airframe": A.Frames.of_name("jet", "F-16C Fighting Falcon"), "load": {}}
	var gripen := {"key": "jet", "owner": 0, "airframe": A.Frames.of_name("jet", "JAS 39E Gripen"), "load": {}}
	check(A.fits(hog, {"key": "forwardBase"}) and A.fits(gripen, {"key": "forwardBase"}) and not A.fits(viper, {"key": "forwardBase"}), "A-10 and Gripen can use a forward base, an F-16 cannot")
	var beyond := Vector3.INF
	for r in range(6, 26):
		for k in range(12):
			var p: Vector3 = w.snap_to_hex(w.start + Vector3(cos(TAU * k / 12.0), 0, sin(TAU * k / 12.0)) * r * 12.0)
			if beyond == Vector3.INF and w.territory.owner_at(p) < 0 and w.site_problem("forwardBase", p, 0) == "Bring ground forces here first": beyond = p
	check(beyond != Vector3.INF, "beyond the border it needs ground forces first")
	if beyond != Vector3.INF:
		var men := []
		for i in range(3): men.append(w.spawn_unit("soldier", beyond + Vector3(24 + i * 2, 0, 8), 0))
		check(w.site_problem("forwardBase", beyond, 0) == "" and w.site_problem("helipad", beyond, 0) != "", "with troops there it may be built, and a helipad still may not (%s)" % w.site_problem("forwardBase", beyond, 0))
		var strip: Dictionary = w.place_building("forwardBase", beyond, 0, true)
		w.logistics.update_supply()
		check(strip.get("supplied", false), "it works without a road")
		var a10 := made("attackJet")
		as_type(a10, "A-10C Thunderbolt II")
		w.order_move([a10], strip.node.position)
		var t := step(90.0, func(): return a10.dead or a10.air_state == "parked" and is_same(a10.get("air_base"), strip))
		check(not a10.dead and is_same(a10.get("air_base"), strip) and a10.air_state == "parked", "an A-10 is sent there, lands and parks (%s, %.0f s)" % [a10.air_state, t])
		check(flat(a10.node.position, A.slot_point(w, strip, int(a10.slot))) < 1.5, "on one of its stands")
		w.order_move([a10], strip.node.position + Vector3(60, 0, 60))
		step(20.0)
		check(w.airborne(a10), "and takes off from the planking")
		gone(a10)
	finished.append("field")

# ---------------------------------------------------------------- the sea
func sea() -> void:
	var water: Vector3 = w.water_near(w.start, 240)
	var frigate: Dictionary = w.spawn_unit("asFrigate", water, 0)
	var hawk := made("navalHelicopter", 0, water + Vector3(30, 0, 30))
	w.order_move([hawk], frigate.node.position)
	var t := step(60.0, func(): return hawk.dead or hawk.air_state == "parked")
	check(not hawk.dead and hawk.air_state == "parked" and is_same(hawk.get("air_base"), frigate), "a naval helicopter lands on the frigate's deck (%s, %.0f s)" % [hawk.air_state, t])
	var deck: float = hawk.node.position.y - frigate.node.position.y
	w.order_move([frigate], frigate.node.position + Vector3(40, 0, 10))
	step(8.0)
	check(flat(hawk.node.position, A.slot_point(w, frigate, int(hawk.slot))) < 0.6 and absf(hawk.node.position.y - frigate.node.position.y - deck) < 0.4, "and rides along with it")
	w.order_move([hawk], hawk.node.position + Vector3(0, 0, 60))
	step(6.0)
	check(w.airborne(hawk), "and lifts off again")
	gone(hawk)
	var T := preload("res://scripts/war_tools.gd")
	var ship: Dictionary = w.spawn_unit("carrier", water + Vector3(20, 0, -20), 0)
	var reach: float = T.strike_reach(w, ship)
	check(reach > 150.0, "the carrier's reach is her aircraft's combat radius (%d m)" % roundi(reach))
	var mark: Dictionary = w.spawn_unit("gunboat", w.water_near(ship.node.position + Vector3(70, 0, 0), 200), 1)
	mark.hp = 60.0
	w.order_attack([ship], mark)
	var wing := []
	var seen := {}
	var over := [0.0]
	t = step(150.0, func():
		for u in w.units:
			if is_same(u.get("carrier"), ship):
				if not wing.any(func(o): return is_same(o, u)): wing.append(u)
				seen[u.air_state] = true
				if w.airborne(u): over[0] = maxf(over[0], float(u.get("air_speed", 0.0)))
		return mark.dead and not wing.is_empty() and not w.units.any(func(u): return not u.dead and is_same(u.get("carrier"), ship)))
	check(not wing.is_empty() and seen.has("takeoff"), "her aircraft go off the catapult (%d of them)" % wing.size())
	check(mark.dead, "they sink the target")
	check(seen.has("landing") and seen.has("rollout") and wing.all(func(u): return not is_instance_valid(u.get("node")) or u.dead or u.get("stowed", false) or not w.units.has(u)), "and come back to the wire and below (%s, %.0f s)" % [seen.keys(), t])
	gone(ship); gone(frigate)
	finished.append("sea")

# ---------------------------------------------------------------- fuel in the air
func tanker() -> void:
	var F = A.Tankers
	var boat := made("tanker")
	check(float(boat.offload) > 60.0 and int(boat.ammo) == 0, "a %s carries %d tonnes to give and no weapons" % [boat.airframe.name, roundi(boat.offload)])
	var kc := {"key": "tanker", "airframe": A.Frames.of_name("tanker", "KC-46A Pegasus")}
	var il := {"key": "tanker", "airframe": A.Frames.of_name("tanker", "Il-78M-90A")}
	var of := func(n: String, key := "jet") -> Dictionary: return {"key": key, "airframe": A.Frames.of_name(key, n)}
	check(F.way(of.call("F-16C Fighting Falcon"), kc) == "boom" and F.way(of.call("F/A-18E/F Super Hornet"), kc) == "hose" and F.way(of.call("Su-35S"), il) == "hose" and F.way(of.call("F-16C Fighting Falcon"), il) == "" and F.way(of.call("MiG-29"), il) == "" , "boom for the F-16, hose for the Hornet and the Su-35, nothing for an F-16 behind an Il-78")
	var over: Vector3 = airfield.node.position + Vector3(120, 0, 60)
	w.order_patrol([boat], over)
	step(60.0, func(): return boat.air_state == "ready" and flat(boat.node.position, over) < 60.0)
	check(boat.air_state == "ready", "it flies to its station")
	var u := made("jet", 0, over + Vector3(-60, 0, -60))
	var far: Vector3 = over + Vector3(1, 0, 0.3).normalized() * A.Frames.radius(u.airframe) * 1.05
	u.sortie_left = A.fuel_capacity(u) * 0.3
	var sent: int = F.order(w, [u], boat)
	var had: float = boat.offload
	var linked := [false]
	var t := step(80.0, func():
		linked[0] = linked[0] or u.get("on_pipe", false) and float(u.get("join", 0.0)) >= 1.0
		return u.dead or int(u.get("refuelled", 0)) > 0)
	check(sent == 1 and linked[0] and int(u.get("refuelled", 0)) == 1, "a fighter closes up and drinks (%.0f s)" % t)
	check(float(u.sortie_left) > A.fuel_capacity(u) * 0.95 and float(boat.offload) < had - 1.0, "its tanks are full and the tanker's lighter (%.1f t)" % (had - float(boat.offload)))
	step(5.0)
	check(u.air_state == "ready" and not u.dead, "and it goes back to its work")
	u.sortie_left = A.fuel_capacity(u) * 0.55
	var plan: Dictionary = A.mission(w, u, far)
	check(plan.why == "" and plan.tanker, "a target out of its reach is allowed with the tanker's help (%s)" % plan)
	gone(boat)
	check(A.mission_blocked(w, u, far) != "", "and refused without it")
	gone(u)
	finished.append("tanker")

# ---------------------------------------------------------------- saves
func save() -> void:
	var u := made("jet", 0, airfield.node.position + Vector3(60, 0, 40))
	A.stores(u)
	u.stores.air = maxi(0, int(u.stores.air) - 1); u.ammo = int(u.stores.air) + int(u.stores.ground)
	u.sortie_left = 111.0
	u.name_tag = "saved"
	var kept: Dictionary = u.stores.duplicate()
	var water: Vector3 = w.water_near(w.start, 240)
	var frigate: Dictionary = w.spawn_unit("asFrigate", water, 0)
	var hawk := made("navalHelicopter", 0, water + Vector3(30, 0, 30))
	w.order_move([hawk], frigate.node.position)
	step(60.0, func(): return hawk.air_state == "parked")
	u.sortie_left = 111.0
	var data: Dictionary = JSON.parse_string(JSON.stringify(w.saves.capture()))
	w.saves.restore(data)
	var jets: Array = w.units.filter(func(o): return o.key == "jet" and o.owner == 0 and not o.dead)
	check(jets.size() == 1 and absf(float(jets[0].sortie_left) - 111.0) < 1.0 and int(A.stores(jets[0]).air) == int(kept.air) and int(A.stores(jets[0]).ground) == int(kept.ground), "fuel and stores come back from a save")
	var hawks: Array = w.units.filter(func(o): return o.key == "navalHelicopter" and not o.dead)
	check(hawks.size() == 1 and hawks[0].get("air_base") != null and hawks[0].air_base.key == "asFrigate", "and the helicopter is still on its frigate")
	step(3.0)
	check(hawks[0].air_state == "parked" and not hawks[0].dead, "and stays there")
	finished.append("save")

extends SceneTree
## Every nation has what it has in reality and lacks what it lacks (native/REAL-NATIONS-2026-12-28.md), in the player's
## seat and in a rival's: units, buildings, missiles, discoveries, and what the selection screen says about it.
const Factions := preload("res://scripts/factions.gd")
const Real := preload("res://scripts/real_nations.gd")
const NV := preload("res://scripts/national_variants.gd")
const Catalog := preload("res://scripts/arsenal_catalog.gd")
var fails := 0
var checks := 0
func check(ok: bool, label: String) -> void:
	checks += 1
	if ok: return
	fails += 1
	print("FAIL ", label)
func _initialize() -> void: call_deferred("run")
func run() -> void:
	set_meta("match_config", {"map": "island", "players": 3, "nation": 0})
	change_scene_to_file("res://world.tscn")
	var w: Node = null
	for i in range(40000):
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true and current_scene.get("menu") != null:
			w = current_scene
			break
	w.start_match("easy")
	w.menu.close()
	for seat in [0, 1]:
		var who := "player" if seat == 0 else "rival"
		var sit := func(id: String) -> void:
			w.map.nations[seat]["id"] = id
			w.map.nations[seat].erase("units")
			w.map.nations[seat].erase("missiles")
			if seat == 0: Real.fit(w)
		var builds := func(id: String, key: String) -> bool:
			sit.call(id)
			return NV.builds(w, seat, key)
		var fields := func(id: String, key: String) -> bool:
			sit.call(id)
			return w.unit_allowed(seat, key)
		for id in ["ethiopia", "nigeria", "sudan", "south_sudan", "yemen", "houthis", "iraq", "syria", "afghanistan", "saudi", "germany", "italy", "australia", "indonesia"]:
			check(not builds.call(id, "nuclearReactor"), "%s: %s has no nuclear reactor" % [who, id])
		for id in ["usa", "france", "iran", "pakistan", "egypt", "turkiye", "brazil", "netherlands", "ukraine"]:
			check(builds.call(id, "nuclearReactor"), "%s: %s has a reactor, working or being built" % [who, id])
		for id in Real.LANDLOCKED:
			for key in ["port", "shipyard", "offshoreRig", "lighthouse"]: check(not builds.call(id, key), "%s: landlocked %s builds no %s" % [who, id, key])
			for key in ["gunboat", "corvette", "submarine", "seaDrone", "landingShip"]: check(not fields.call(id, key), "%s: landlocked %s has no %s" % [who, id, key])
		check(not builds.call("yemen", "railwayStation") and builds.call("ethiopia", "railwayStation"), who + ": railways where there are railways")
		check(not builds.call("north_korea", "stockExchange") and builds.call("nigeria", "stockExchange"), who + ": stock exchanges where there are exchanges")
		for row in [["ethiopia", ["jet", "gunship", "drone", "ifv", "himars"], ["submarine", "carrier", "stealthFighter", "bomber", "nuclearSub"]],
				["iran", ["submarine", "missileBoat", "seaDrone", "asFrigate"], ["carrier", "destroyer", "stealthFighter", "bomber"]],
				["afghanistan", ["towedHowitzer", "recoillessTeam", "helicopter"], ["artillery", "jet", "gunship", "samLauncher"]],
				["houthis", ["seaDrone", "loiterer", "coastalASM"], ["jet", "helicopter", "submarine", "corvette"]],
				["indonesia", ["carrier", "superTucano"], ["stealthFighter", "destroyer", "seaDrone"]],
				["germany", ["stealthFighter", "submarine", "ifv"], ["carrier", "coastalASM", "nuclearSub", "seaDrone"]]]:
			for key in row[1]: check(fields.call(row[0], key), "%s: %s fields %s" % [who, row[0], key])
			for key in row[2]: check(not fields.call(row[0], key), "%s: %s does not field %s" % [who, row[0], key])
		# On order or on trial: closed until the programme is done.
		for key in Catalog.UNIT_PROGRAMS:
			for id in Catalog.UNIT_PROGRAMS[key]:
				check(not fields.call(id, key), "%s: %s has no %s before its programme" % [who, id, key])
				check(not NV.fields(key, Real.arsenal(id)), "%s's %s is not in a starting army" % [id, key])
		# What the selection screen says is what the match allows.
		for id in Factions.IDS:
			sit.call(id)
			var facts: Dictionary = Real.facts(id)
			for row in [["Nuclear reactors", NV.builds(w, seat, "nuclearReactor")], ["Aircraft carrier", w.unit_allowed(seat, "carrier")], ["Fighter jets", w.unit_allowed(seat, "jet")], ["Stealth aircraft", w.unit_allowed(seat, "stealthFighter")],
					["Submarines", w.unit_allowed(seat, "submarine") or w.unit_allowed(seat, "nuclearSub")], ["Chip factories", NV.builds(w, seat, "chipFab")], ["Cruise missiles", Catalog.missile_blocked(w, seat, "cruise") == ""]]:
				check(facts.has.any(func(line): return str(line).begins_with(row[0])) == row[1], "%s: the screen and the match agree on %s (%s)" % [who, id, row[0]])
	var powers := []
	for id in Factions.IDS:
		w.map.nations[0]["id"] = id
		Real.fit(w)
		var future := 0
		for key in w.research.discoveries:
			if not w.research.shown(key) or preload("res://scripts/ai_data.gd").beyond(w, 0, key) != "": continue
			var stuck: String = Real.dead_end(w, key)
			check(stuck == "", "%s can finish %s (%s)" % [id, key, stuck])
			if w.research.era_of(key) >= 5: future += 1
		if future >= 4: powers.append(id)
		for key in w.unit_defs:
			if not w.unit_allowed(0, key): continue
			var need: String = str(w.unit_defs[key].get("requires", ""))
			check(need == "" or (w.research.shown(need) and Real.dead_end(w, need) == ""), "%s can reach its %s (%s)" % [id, key, need])
		for key in w.building_defs:
			var trains: Array = w.building_defs[key].get("trains", [])
			if NV.builds(w, 0, key) and not trains.is_empty():
				check(trains.any(func(u): return w.unit_allowed(0, u) or Catalog.unit_programme(w, 0, u)), "%s has something to train in its %s" % [id, key])
	powers.sort()
	var listed: Array = Real.TECH_POWERS.duplicate()
	listed.sort()
	check(powers == listed, "the technology victory is open to the nations with four future discoveries: %s" % [powers])
	# The national projects of the late game tell the same story.
	for id in Factions.IDS:
		var kinds: Array = preload("res://scripts/national_projects.gd").OF.get(id, []).map(func(p): return str(p[0]))
		check(not kinds.is_empty(), id + " has national projects")
		check(not "workNuclear" in kinds or id in preload("res://scripts/national_industry.gd").REACTOR, id + ": a nuclear project only where there are reactors")
		check(not "workSpaceport" in kinds or not id in preload("res://scripts/space.gd").NO_SPACE, id + ": a spaceport only with a space programme")
		check(not "workRail" in kinds or Real.no_building(id, "railwayStation") == "", id + ": a railway project only where there is a railway")
		check(not "workPort" in kinds or not id in Real.LANDLOCKED, id + ": a port project only with a coast")
	for key in Real.LOOKS:
		for words in Real.LOOKS[key]:
			check(["vehicles", "aircraft", "ships"].any(func(dir): return ResourceLoader.exists("res://assets/art/%s/%s.glb" % [dir, Real.LOOKS[key][words]])), "%s %s has a model: %s" % [key, words, Real.LOOKS[key][words]])
	# Saudi Arabia builds a reactor only behind an Iranian bomb.
	w.map.nations[0]["id"] = "saudi"
	w.map.nations[1]["id"] = "iran"
	w.wmd.broken_out.append(1)
	check(NV.builds(w, 0, "nuclearReactor"), "Saudi Arabia follows Iran to a reactor")
	w.wmd.broken_out.erase(1)
	print("REAL_NATIONS %s checks=%d fails=%d" % ["PASS" if fails == 0 else "FAIL", checks, fails])
	quit(0 if fails == 0 else 1)

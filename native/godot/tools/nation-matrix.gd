extends SceneTree
## Writes res://build/nation-matrix.json: everything each of the nations can have in a match. Units (with the nation's
## own name), buildings, missiles, discoveries and what it can do in space. The table behind native/REAL-NATIONS-2026-12-28.md.
const Real := preload("res://scripts/real_nations.gd")
const Factions := preload("res://scripts/factions.gd")
const NV := preload("res://scripts/national_variants.gd")
const Arsenal := preload("res://scripts/national_arsenal.gd")
const Catalog := preload("res://scripts/arsenal_catalog.gd")
func _initialize() -> void: call_deferred("run")
func run() -> void:
	var out := {}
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
	var tiers := {}
	for id in Factions.IDS:
		w.map.nations[0]["id"] = id
		w.map.nations[0].erase("units")
		Real.fit(w)
		var arsenal: String = Arsenal.identity(w, 0)
		var row := {"units": {}, "programmes": {}, "buildings_denied": [], "missiles": {}, "missile_programmes": {}, "research": [], "research_denied": [], "dead_ends": {}, "future": 0}
		for key in w.unit_defs:
			if w.unit_allowed(0, key): row.units[key] = NV.name_for(w, 0, key)
			elif Catalog.unit_programme(w, 0, key): row.programmes[key] = NV.name_for(w, 0, key)
		row.idle = []       # a building that trains, with nothing this nation may train there
		for key in w.building_defs:
			var trains: Array = w.building_defs[key].get("trains", [])
			if NV.builds(w, 0, key) and not trains.is_empty() and not trains.any(func(u): return row.units.has(u) or row.programmes.has(u)): row.idle.append(key)
			if not NV.builds(w, 0, key): row.buildings_denied.append(key)
		for key in w.map.missiles.types:
			var national: bool = NV.admits(w.missiles.def_of(key).get("nation", ""), arsenal)
			var why: String = Catalog.missile_blocked(w, 0, key)
			var cbrn: Dictionary = preload("res://scripts/cbrn_data.gd").CAPABILITY.get(key, {})
			if not national or why.begins_with("Not") or (not cbrn.is_empty() and not id in cbrn.ids): continue
			(row.missile_programmes if why != "" or id in preload("res://scripts/cbrn_data.gd").PROGRAMMES.get(key, []) else row.missiles)[key] = Catalog.missile_name(w, 0, key)
		for key in w.research.discoveries:
			if w.research.shown(key) and preload("res://scripts/ai_data.gd").beyond(w, 0, key) == "": row.research.append(key)
			else: row.research_denied.append(key)
		# A discovery this nation is offered but can never finish, and a unit that needs one.
		for key in row.research:
			var why := Real.dead_end(w, key)
			if why != "": row.dead_ends[key] = why
			elif w.research.era_of(key) >= 5: row.future += 1
		for key in row.units:
			var need: String = str(w.unit_defs[key].get("requires", ""))
			if need != "" and (not need in row.research or row.dead_ends.has(need)): row.dead_ends["unit " + key] = need
		out[id] = row
	DirAccess.make_dir_recursive_absolute("res://build")
	var f := FileAccess.open("res://build/nation-matrix.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(out, " "))
	f.close()
	print("NATION_MATRIX nations=%d" % out.size())
	quit(0)


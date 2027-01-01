extends Node
## Saving and loading a match as JSON in user://saves/ (on Windows:
## %APPDATA%/DOMINION/saves).
## A save records what the map file cannot: the economy, every building and
## unit with its health and orders, construction and training progress, the
## road and rail network, diplomacy, AI state, the camera, and the market,
## espionage, missile stockpile and territory control. The terrain,
## trees and deposits come from the map file named in the save.
## F5 quick-saves, F9 quick-loads, and the game autosaves every three minutes.

const BuildInfo := preload("res://scripts/build_info.gd")
const Airlift := preload("res://scripts/airlift.gd")
const VERSION := 1
const AUTOSAVE_EVERY := 180.0

var world: Node
var _autosave := AUTOSAVE_EVERY
var autosave_every := AUTOSAVE_EVERY   # seconds; 0 turns autosave off (Settings)

func setup(world_node: Node) -> void:
	world = world_node
	DirAccess.make_dir_recursive_absolute("user://saves")
	recover_interrupted_saves("user://saves")
	migrate_prototype_saves()

## Saves and settings from before the game had its own folder (the prototype
## kept them under Godot's app_userdata) are copied over once.
func migrate_prototype_saves() -> void:
	var old := OS.get_data_dir().path_join("Godot/app_userdata/DOMINION — Desktop Prototype")
	migrate_from(old, "user://")

static func migrate_from(old: String, destination: String) -> void:
	var marker := destination.path_join(".migrated")
	if not DirAccess.dir_exists_absolute(old) or FileAccess.file_exists(marker):
		return
	var sources := []
	var saves := old.path_join("saves")
	if DirAccess.dir_exists_absolute(saves):
		var dir := DirAccess.open(saves)
		if dir == null:
			return
		for name in dir.get_files():
			if name.ends_with(".json") and not name.ends_with(".bad.json"):
				sources.append("saves/" + name)
	if FileAccess.file_exists(old.path_join("settings.cfg")):
		sources.append("settings.cfg")
	for relative in sources:
		var target := destination.path_join(relative)
		if FileAccess.file_exists(target):
			continue
		var file := FileAccess.open(old.path_join(relative), FileAccess.READ)
		if file == null:
			return
		var size := file.get_length()
		var bytes := file.get_buffer(size)
		file.close()
		if bytes.size() != size:
			return
		if relative.ends_with(".json") and problem_with(JSON.parse_string(bytes.get_string_from_utf8())) != "":
			continue  # The original stays in the prototype folder.
		if write_slot(target, bytes) != OK:
			return  # Retry the remaining files on the next launch.
	write_slot(marker, "Migration complete".to_utf8_buffer())

func path_of(slot: String) -> String:
	return "user://saves/%s.json" % slot

func _process(delta: float) -> void:
	if _writing >= 0 and WorkerThreadPool.is_task_completed(_writing): _finish_write()
	if world == null or world.match_stopped() or world.bench_phase >= 0:
		return
	if autosave_every <= 0.0:
		return
	_autosave = minf(_autosave, autosave_every) - delta
	if _autosave <= 0.0:
		_autosave = autosave_every
		save("autosave")

func _v(p: Vector3) -> Array:
	return [snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01)]

func _p(a) -> Vector3:
	return Vector3(a[0], a[1], a[2])

# ---------------------------------------------------------------- save

## A carrier's air wing for the save: aircraft on deck, the times they will be rearmed (as seconds from now), the stance, the replacement clock.
func _wing_of(u: Dictionary) -> Variant:
	if u.key != "carrier" or not u.has("wing"):
		return null
	var rearm: Array = []
	for t in u.wing.rearming:
		rearm.append(maxf(0.0, float(t) - world.game_time))
	return {"aboard": int(u.wing.aboard), "rearming": rearm, "auto": bool(u.wing.get("auto", true)), "replace_in": float(u.wing.get("replace_in", 45.0))}

func _landing_operation(ship: Dictionary, unit_ids: Dictionary, building_ids: Dictionary) -> Dictionary:
	var op: Dictionary = ship.get("op", {})
	if not op.get("phase") in ["load", "sail"]:
		return {}
	var saved := {"phase": op.phase, "since": op.since, "target": _v(op.target), "escorts": []}
	var building = op.get("target_building")
	if building != null and not building.dead and building_ids.has(building.node):
		saved.target_building = building_ids[building.node]
	for escort in op.get("escorts", []):
		if not escort.dead and unit_ids.has(escort.node):
			saved.escorts.append(unit_ids[escort.node])
	return saved

func capture() -> Dictionary:
	var buildings := []
	var building_ids := {}
	for b in world.buildings:
		if b.dead:
			continue
		building_ids[b.node] = buildings.size()
		buildings.append({
			"key": b.key, "owner": b.owner, "pos": _v(b.root.position), "built": b.built, "turn": int(b.get("turn", 0)),
			"local_improvement": b.get("local_improvement", ""),
			"rally_point": _v(b.rally_point) if b.has("rally_point") else null,
			"houses": world.houses.state(b) if world.houses != null else [],
			"wounds": world.wounds.state(b) if world.wounds != null else [], "wound_deficit": float(b.get("wound_deficit", 0.0)), "walls": preload("res://scripts/close_quarters.gd").keep_building(b),
			"progress": b.progress, "hp": b.hp, "queue": b.queue, "queue_prog": b.queue_prog,
			"queue_costs": b.get("queue_costs", []).duplicate(true),
			"disabled_until": b.get("disabled_until", 0.0), "intercept_ready": b.get("intercept_ready", 0.0), "aa_reload": b.get("aa_reload", 0.0),
			"inherited": b.get("inherited", false), "ai_build": b.get("ai_build", false), "reconstruction_tag": b.get("reconstruction_tag", ""),
			"repairing":b.get("repairing",false), "last_hit":b.get("last_hit",-100.0),
			"fire": float(b.get("fire", 0.0)), "fire_by": int(b.get("fire_by", -1)),
		})
	var unit_ids := {}
	for u in world.units:
		if not u.dead and not u.has("convoy"):   # (supply lorries: convoys.gd saves its own)
			unit_ids[u.node] = unit_ids.size()
	var units := []
	for u in world.units:
		if u.dead or u.has("convoy"):
			continue
		var orders := {}
		if u.get("forced", false) and u.get("enemy") != null and not u.enemy.dead:
			if building_ids.has(u.enemy.node):
				orders.enemy_building = building_ids[u.enemy.node]
			elif unit_ids.has(u.enemy.node):
				orders.enemy_unit = unit_ids[u.enemy.node]
		if u.get("build_site") != null and not u.build_site.dead:
			orders.site = building_ids.get(u.build_site.node, -1)
		if u.get("repair_site") != null and not u.repair_site.dead:
			orders.mending = building_ids.get(u.repair_site.node, -1)
		for job in u.get("build_queue", []):
			if not job.dead and building_ids.has(job.node):
				orders.get_or_add("jobs", []).append(building_ids[job.node])
		var carrier = u.get("board")
		if carrier != null and not carrier.dead and unit_ids.has(carrier.node):
			orders.board = unit_ids[carrier.node]
			orders.board_since = u.get("board_since", world.game_time)
		for key in ["garrison_order", "return_base"]:
			var building = u.get(key)
			if building != null and not building.dead and building_ids.has(building.node):
				orders[key] = building_ids[building.node]
		if Airlift.is_transport(u):
			for key in ["pickup_go", "unload_go", "unload_target", "assault_target"]:
				if u.get(key) is Vector3:
					orders[key] = _v(u[key])
			if orders.has("pickup_go"):
				orders.pickup_since = u.get("pickup_since", world.game_time)
				orders.pickup_sweep = u.get("pickup_sweep", true)
			if orders.has("unload_go"):
				orders.unload_since = u.get("unload_since", world.game_time)
			if Airlift.is_ship(u):
				var operation := _landing_operation(u, unit_ids, building_ids)
				if not operation.is_empty():
					orders.landing_operation = operation
		if u.get("order_goal") is Vector3: orders.goal = _v(u.order_goal)   # where they were sent, and the town they are to take (town_orders.gd)
		if u.has("taking"): orders.taking = u.taking
		units.append({
			"orders": orders,
			"key": u.key, "owner": u.owner, "pos": _v(u.node.position), "heading": u.heading, "hp": u.hp,
			"equipment": {"max_hp": u.max_hp, "range": float(u.get("clear_range", u.get("pre_garrison_range", u.range))), "speed": u.speed, "cooldown": u.cooldown},
			"target": _v(u.target) if u.target != null else null, "attack_move": u.attack_move,
			"refits": u.get("refits", []).duplicate(), "refitting": u.get("refitting", {}).duplicate(),   # kits fitted in service (refits.gd)
			"ammo": u.get("ammo", -1), "stores": u.get("stores"), "offload": u.get("offload"), "flares": u.get("flares"), "fuel_due": u.get("fuel_due", 1.0), "air_speed": u.get("air_speed"), "deck": u.get("air_base") != null and u.air_base.get("naval", false), "air_state": u.get("air_state", "ready"),
			"service_left": u.get("service_left", 0.0),
			"sortie_left": u.get("sortie_left", 90.0),
			"patrol": {"point": _v(u.patrol.point), "remaining": u.patrol.remaining, "on_station": u.patrol.on_station} if u.has("patrol") else null,
			"station": {"id": u.station.id, "point": _v(u.station.point)} if u.has("station") else null,
			"stay": u.get("stay", false), "ferrying": u.get("ferrying", false), "had_base": u.get("had_base", false),
			"taxi_from": _v(u.get("taxi_from", u.node.position)), "taxi_progress": u.get("taxi_progress", 0.0),
			"takeoff_roll": u.get("takeoff_roll", 0.0),
			"departure": _v(u.departure) if u.has("departure") else null,
			"air_base": _v(u.air_base.node.position) if u.get("air_base") != null and not u.air_base.dead and is_instance_valid(u.air_base.get("node")) else null,
			"landing_start": _v(u.get("landing_start", u.node.position)), "landing_progress": u.get("landing_progress", 0.0),
			"ground_attack": _v(u.ground_attack) if u.has("ground_attack") else null,
			"repairing":u.get("repairing",false), "last_hit":u.get("last_hit",-100.0),
			"disabled_until": u.get("disabled_until", 0.0), "intercept_ready": u.get("intercept_ready", 0.0),
			"drills": preload("res://scripts/combat_drills.gd").keep(u),   # call sign, tally, speciality, broken parts
			"division": int(u.get("division", 0)), "battle_group": int(u.get("battle_group", 0)), "xp": u.get("xp", 0.0), "group": u.get("group", 0), "track_left": u.get("track_left", 0.0), "wave": u.get("wave", 0),
			"legs": u.get("legs", []).map(func(l): return {"at": _v(l.at), "attack": l.attack}),
			"cargo": u.get("cargo", []).duplicate(true),   # troops aboard a helicopter (airlift.gd)
			"wing": _wing_of(u),   # an aircraft carrier's air wing (war_tools.gd)
			"carrier_at": _v(u.carrier.node.position) if u.get("carrier") != null and not u.carrier.dead and is_instance_valid(u.carrier.get("node")) else null,   # the carrier an aircraft of its wing flies for
			"garrison_at": _v(u.garrison_building.root.position) if u.get("garrison_building") != null and not u.garrison_building.dead and is_instance_valid(u.garrison_building.get("root")) else null,
		})
	var edges := []
	for e in world.logistics.edges.values():
		edges.append({"a": [e.a.x, e.a.y], "b": [e.b.x, e.b.y], "owner": e.owner, "kind": e.kind, "half": e.half, "lane": e.get("lane", false)})
	var d: Node = world.diplomacy
	var nations := []
	for n in world.ai.nations:
		var copy: Dictionary = n.duplicate()
		nations.append(copy)
	return {
		"format": "dominion-save", "version": VERSION, "game_version": BuildInfo.version(), "map": world.MAP_PATH, "difficulty": world.match_difficulty,
		"match_config":world.match_config.duplicate(),
		"engagement":{"operations":world.engagement.operations.duplicate(),"incidents":world.engagement.incidents.duplicate(),"policy":world.engagement.policy},
		"date": Time.get_datetime_string_from_system(), "quality": world.quality,
		"summary": {"nation": world.diplomacy.name_of(0), "era": world.research.eras[world.research.era].name if world.research else "", "year": preload("res://scripts/daylight.gd").year(world.game_time), "difficulty": str(world.match_difficulty).capitalize()},
		"economy": {"civil_affairs": world.economy.civil.capture(), "tax_policy": world.economy.tax_policy, "civil_programme": world.economy.civil_programme, "programme_left": world.economy.programme_left,
			"res": world.economy.res, "civilians": world.economy.civilians, "garrison": world.economy.garrison,
			"military_spending": world.economy.military_spending.duplicate()},
		"buildings": buildings, "units": units, "edges": edges,
		"diplomacy": {"score": d.score, "war": d.war, "alliance": d.alliance, "pact": d.pact, "nap": d.nap},
		"diplomatic_contacts": d.contacts.capture(),
		"ai": nations,
		"camera": {"focus": _v(world.cam_focus), "yaw": world.cam_yaw, "pitch": world.cam_pitch, "dist": world.cam_dist_target},
		"game_over": world.game_over,
		"continuing_after_end": world.continuing_after_end,
		"game_time": world.game_time,
		"national_powers": preload("res://scripts/faction_powers.gd").capture(world),
		"market": world.market.capture(), "espionage": world.espionage.capture(),
		"missiles": world.missiles.capture(), "territory": world.territory.capture(),
		"passage": world.passage.capture() if world.passage else {}, "zones": world.occupation.capture() if world.occupation else [],
		"research": world.research.capture(),
		"fog": world.fog.capture() if world.fog != null else {},
		"support": world.support.capture() if world.support != null else {},
		"events": world.events.capture() if world.events != null else {},
		"stats": world.stats.capture() if world.stats != null else {},
		"crisis": world.crisis.capture() if world.crisis != null else {},
		"victory": world.victory.capture() if world.victory != null else {},
		"space": world.space.capture() if world.space != null else {},
		"generals": world.generals.capture() if world.generals != null else {},
		"defcon": world.defcon.capture() if world.defcon != null else {},
		"wmd": world.wmd.capture() if world.wmd != null else {},
		"un": world.un.capture() if world.un != null else {},
		"tests": world.tests.capture() if world.tests != null else {},
		"directorate": world.directorate.capture() if world.directorate != null else {},
		"war_tools": preload("res://scripts/war_tools.gd").capture(world),   # minefields
		"grid": world.power_grid.capture() if world.get("power_grid") != null else [],
		"homefront": world.homefront.capture() if world.get("homefront") != null else {},
		"fortifications": world.fortifications.export_state() if world.get("fortifications") != null else [],
		"field_works": world.field_works.capture() if world.get("field_works") != null else {},   # who is taking what down
		"modes": world.modes.capture() if world.get("modes") != null else {},   # waves, sectors
		"convoys": world.convoys.capture() if world.get("convoys") != null else {},   # town stores, supply lorries, their guards
		"drills": world.drills.capture() if world.get("drills") != null else {},   # abandoned hulls
		"soldiers": world.soldiers.capture() if world.get("soldiers") != null else {},   # the wounded, prisoners
		"homeland": world.homeland.capture() if world.get("homeland") != null else {},
		"deep": _deep(),   # towns, divisions, home politics, crises, spy rings
		"power_effects": world.power_effects.duplicate(true),   # sanctions, export controls, a closed strait
	}

## The theatre and world levels' systems (world.LEVEL_SYSTEMS).
func _deep() -> Dictionary:
	var out := {}
	for sys in world.LEVEL_SYSTEMS:
		if world.get(sys) != null: out[sys] = world.get(sys).capture()
	return out

func save(slot: String) -> bool:
	_finish_write()
	var snapshot := capture()
	var problem := problem_with(snapshot)
	if problem != "":
		world.hud.notice("Could not save: %s" % problem)
		return false
	if slot == "autosave":
		# Turned into text and written on another thread: that is most of the work, and on a slow or guarded disk it stopped
		# the game for a good part of a second every three minutes. The copy is the thread's own.
		var copy: Dictionary = snapshot.duplicate(true)
		_writing = WorkerThreadPool.add_task(func(): _written = write_slot(path_of("autosave"), JSON.stringify(copy).to_utf8_buffer()), false, "autosave")
		return true
	var err := write_slot(path_of(slot), JSON.stringify(snapshot).to_utf8_buffer())
	if err != OK:
		world.hud.notice("Could not save: %s" % error_string(err))
		return false
	world.hud.notice("Game saved")
	return true

var _writing := -1        # the autosave being written on another thread
var _written := OK

## Waits for an autosave that is still being written (before another save, a load, and when the match is left).
func _finish_write() -> void:
	if _writing < 0: return
	WorkerThreadPool.wait_for_task_completion(_writing)
	_writing = -1
	if _written != OK and world != null and world.hud != null:
		world.hud.notice("Could not save: %s" % error_string(_written))

func _exit_tree() -> void:
	_finish_write()

## Stage the complete save beside the slot. On Windows replacing an existing
## destination can remove it first, so retain the old file until publication.
static func write_slot(path: String, contents: PackedByteArray) -> Error:
	var staged := "%s.%d.tmp" % [path, OS.get_process_id()]
	var backup := path + ".previous"
	var file := FileAccess.open(staged, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var stored := file.store_buffer(contents)
	file.flush()
	file.close()
	if not stored or FileAccess.get_file_as_bytes(staged) != contents:
		DirAccess.remove_absolute(staged)
		return ERR_FILE_CANT_WRITE
	var err := OK
	if FileAccess.file_exists(path):
		err = DirAccess.rename_absolute(path, backup)
	if err == OK:
		err = DirAccess.rename_absolute(staged, path)
	if err != OK:
		if not FileAccess.file_exists(path) and FileAccess.file_exists(backup):
			DirAccess.rename_absolute(backup, path)
		DirAccess.remove_absolute(staged)
		return err
	if FileAccess.file_exists(backup):
		DirAccess.remove_absolute(backup)
	return OK

static func recover_interrupted_saves(folder: String) -> void:
	for name in DirAccess.get_files_at(folder):
		if name.ends_with(".json.previous"):
			var backup := folder.path_join(name)
			var slot := backup.trim_suffix(".previous")
			if not FileAccess.file_exists(slot):
				DirAccess.rename_absolute(backup, slot)

# ---------------------------------------------------------------- load

func load_slot(slot: String) -> bool:
	_finish_write()
	if not FileAccess.file_exists(path_of(slot)):
		world.hud.notice("No saved game yet")
		return false
	var data = JSON.parse_string(FileAccess.get_file_as_string(path_of(slot)))
	var why := problem_with(data)
	if why != "":
		world.hud.notice("The saved game cannot be loaded: %s. The file is kept as %s.bad.json." % [why, slot])
		_keep_bad(slot)
		return false
	for edge in data.edges:
		if not world.logistics.transport.has(edge.kind):
			world.hud.notice("This save contains an unknown transport type")
			return false
	if data.map != world.MAP_PATH:
		world.hud.notice("This save belongs to another map")
		return false
	if BuildInfo.older(BuildInfo.version(), str(data.get("game_version", "0.0.0"))):
		world.hud.notice("This save was made by a newer version (%s); loading it may not work." % str(data.get("game_version")))
	var config: Dictionary = world.MatchSetup.normalize(data.get("match_config",world.MatchSetup.DEFAULT))
	if config != world.match_config:
		world.get_tree().set_meta("match_config",config)
		world.get_tree().set_meta("pending_load",data)
		world.get_tree().paused = false
		world.get_tree().reload_current_scene()
		return true
	if world.ai.nations.is_empty():
		world.start_match(data.get("difficulty", "easy"))  # loading from the main menu
	restore(data)
	world.hud.notice("Game loaded")
	return true

static func _number(value) -> bool:
	return (value is float or value is int) and is_finite(float(value))

static func _coordinates(values, length := 3) -> bool:
	if not (values is Array) or values.size()!=length:
		return false
	for v in values:
		if not _number(v):
			return false
	return true

static func _record_ok(record, building: bool) -> bool:
	if not (record is Dictionary) or not (record.get("key") is String) or record.key.is_empty():
		return false
	if not _coordinates(record.get("pos")) or not _number(record.get("owner")) or not _number(record.get("hp")):
		return false
	if building:
		return record.get("built") is bool and _number(record.get("progress")) and _number(record.get("queue_prog")) and record.get("queue") is Array and record.get("queue_costs",[]) is Array
	if not _number(record.get("heading")) or not (record.get("orders",{}) is Dictionary):
		return false
	for key in ["target","air_base","landing_start","carrier_at","garrison_at","ground_attack"]:
		if record.get(key)!=null and not _coordinates(record[key]):
			return false
	return true

## "" when `data` has everything restore() reads without a default, otherwise what is missing.
static func problem_with(data) -> String:
	if not (data is Dictionary):
		return "the file is not a saved game"
	if data.get("format") != "dominion-save":
		return "the file is not a DOMINION save"
	for key in ["map", "ai", "economy", "buildings", "units", "edges", "diplomacy", "camera", "game_time"]:
		if not data.has(key):
			return "it has no \"%s\" (the file is cut short or damaged)" % key
	if not (data.ai is Array) or not (data.buildings is Array) or not (data.units is Array) or not (data.edges is Array):
		return "its lists are damaged"
	if not (data.economy is Dictionary) or not (data.economy.get("res") is Dictionary) or not data.economy.has("civilians"):
		return "its economy is damaged"
	# Validate before loading a different scene or clearing the running match.
	if not _number(data.game_time) or data.game_time<0 or not (data.get("match_config",{}) is Dictionary):
		return "its clock or match settings are damaged"
	if not _number(data.economy.civilians):
		return "its population is damaged"
	for amount in data.economy.res.values():
		if not _number(amount):
			return "its resources are damaged"
	for nation in data.ai:
		if not (nation is Dictionary) or not _number(nation.get("id")) or not _number(nation.get("build_idx")):
			return "its nation data is damaged"
	for b in data.buildings:
		if not _record_ok(b,true):
			return "a building is damaged"
	for u in data.units:
		if not _record_ok(u,false):
			return "a unit is damaged"
	for edge in data.edges:
		if not (edge is Dictionary) or not _number(edge.get("owner")) or not (edge.get("kind") is String):
			return "its transport data is damaged"
		for key in ["a","b","half"]:
			if not _coordinates(edge.get(key),2):
				return "its transport coordinates are damaged"
	if not (data.camera is Dictionary):
		return "its camera is damaged"
	var focus = data.camera.get("focus")
	if not (focus is Array) or focus.size() != 3:
		return "its camera position is damaged"
	for value in focus + [data.camera.get("yaw"), data.camera.get("pitch"), data.camera.get("dist")]:
		if not (value is int or value is float) or not is_finite(float(value)):
			return "its camera is damaged"
	if not (data.diplomacy is Dictionary):
		return "its diplomacy is damaged"
	for key in ["score", "war", "alliance", "pact", "nap"]:
		var table = data.diplomacy.get(key)
		if not (table is Array) or table.size()!=data.diplomacy.score.size():
			return "its diplomacy is damaged"
		for row in table:
			if not (row is Array) or row.size()!=table.size():
				return "its diplomatic relations are damaged"
			for value in row:
				if not _number(value) and not (key!="score" and value is bool):
					return "its diplomatic values are damaged"
	return ""

## A save that cannot be read is kept beside the others as <slot>.bad.json, not overwritten by an autosave.
func _keep_bad(slot: String) -> void:
	var from := path_of(slot)
	if FileAccess.file_exists(from) and not slot.ends_with(".bad"):
		DirAccess.copy_absolute(from, path_of(slot + ".bad"))

func _restore_secondary_orders(u: Dictionary, orders: Dictionary, restored_units: Array) -> void:
	if orders.get("goal") != null: u.order_goal = _p(orders.goal)
	if orders.has("taking"): u.taking = str(orders.taking)
	var passenger_target := int(orders.get("board", -1))
	if passenger_target >= 0 and passenger_target < restored_units.size():
		var transport: Dictionary = restored_units[passenger_target][1]
		if Airlift.is_transport(transport) and Airlift.places(world, transport, u) > 0:
			u.board = transport
			u.board_since = float(orders.get("board_since", world.game_time))
	var garrison := int(orders.get("garrison_order", -1))
	if garrison >= 0 and garrison < world.buildings.size():
		var b: Dictionary = world.buildings[garrison]
		if preload("res://scripts/urban_garrison.gd").can_garrison(world, u, b):
			u.garrison_order = b
	if not Airlift.is_transport(u):
		return
	if orders.has("pickup_go"):
		u.pickup_go = _p(orders.pickup_go)
		u.pickup_since = float(orders.get("pickup_since", world.game_time))
		u.pickup_sweep = bool(orders.get("pickup_sweep", true))
	if orders.has("unload_go") and Airlift.used(u) > 0:
		u.unload_go = _p(orders.unload_go)
		u.unload_target = _p(orders.get("unload_target", orders.unload_go))
		u.unload_since = float(orders.get("unload_since", world.game_time))
		if orders.has("assault_target"):
			u.assault_target = _p(orders.assault_target)
		var base := int(orders.get("return_base", -1))
		if base >= 0 and base < world.buildings.size() and int(world.buildings[base].owner) == int(u.owner):
			u.return_base = world.buildings[base]
	if Airlift.is_ship(u) and orders.has("landing_operation"):
		_restore_landing_operation(u, orders.landing_operation, restored_units)

func _restore_landing_operation(ship: Dictionary, saved: Dictionary, restored_units: Array) -> void:
	var op := {"phase": str(saved.phase), "since": float(saved.since), "target": _p(saved.target),
		"target_building": null, "escorts": []}
	var building := int(saved.get("target_building", -1))
	if building >= 0 and building < world.buildings.size():
		op.target_building = world.buildings[building]
	for index in saved.get("escorts", []):
		if int(index) < 0 or int(index) >= restored_units.size():
			continue
		var escort: Dictionary = restored_units[int(index)][1]
		if escort.owner == ship.owner and escort.get("naval", false) and not is_same(escort, ship):
			escort.escorting = true
			op.escorts.append(escort)
	ship.op = op

## Gives aircraft `u` its place back at the base that stood at `at`.
func _rebase(u: Dictionary, at: Vector3, among: Array, within: float) -> void:
	for b in among:
		if b.node.position.distance_to(at) < within and b.owner == u.owner and world.AirOperations.is_base(b):
			if u.key in world.AirOperations.TUBE_LAUNCHED:
				u.air_base = b
			else:
				var slot: int = world.AirOperations.free_slot(world, b)
				if slot >= 0:
					world.AirOperations.assign(world, u, b, slot)
			return

func restore(data: Dictionary) -> void:
	world.clear_match()
	world.game_time = float(data.get("game_time", 0.0))
	# Spawned units derive stats from research and rival technology. Restore
	# these first; otherwise a fresh load equips veterans with starting stats.
	world.research.restore(data.get("research", {}))
	for nation in world.ai.nations:
		nation.erase("national_cargo")  # absent in saves made before dispatch
		nation.erase("planned_building")
		for key in ["tax_policy", "civil_programme", "programme_until", "grain_reserve", "next_civic_decision", "civil_capacity", "civic_offer", "civilians", "happiness", "health"]:
			nation.erase(key)
	for saved in data.ai:
		for n in world.ai.nations:
			if n.id == int(saved.id):
				for key in saved:
					n[key] = saved[key] if not (saved[key] is float and key == "id") else int(saved[key])
				n.id = int(saved.id)
				n.build_idx = int(saved.build_idx)
	# Economy.
	world.economy.civil.restore(data.economy.get("civil_affairs", {}))
	if world.hud != null and world.hud.get("_cabinet") != null: world.hud._cabinet.civil_feedback = ""
	if world.hud != null: world.hud.openings.reset()
	world.economy.restore_civil_policy(data.economy)
	for key in data.economy.res:
		world.economy.res[key] = float(data.economy.res[key])
	world.economy.civilians = float(data.economy.civilians)
	world.economy.garrison = int(data.economy.get("garrison", world.economy.garrison))
	world.economy.military_spending = {"money": 0.0, "oil": 0.0, "shots": 0.0, "intercepts": 0.0}
	for key in world.economy.military_spending:
		world.economy.military_spending[key] = maxf(0.0, float(data.economy.get("military_spending", {}).get(key, 0.0)))
	world.economy.military_flow = {"money": 0.0, "oil": 0.0}
	world.economy.military_rates = {"money": 0.0, "oil": 0.0}
	world.economy.operating_notices.clear()
	# Buildings, then their districts' streets and the walk grid.
	for s in data.buildings:
		var b: Dictionary = world.place_building(s.key, _p(s.pos), int(s.owner), bool(s.built), int(s.get("turn", 0)))
		world.economy.civil.apply_improvement(b, str(s.get("local_improvement", "")))
		b.hp = float(s.hp)
		if str(s.get("reconstruction_tag", "")) != "": b.reconstruction_tag = s.reconstruction_tag
		b.repairing = s.get("repairing",false)
		b.last_hit = float(s.get("last_hit",-100.0))
		b.progress = float(s.progress)
		b.queue = s.queue.duplicate()
		b.queue_costs = s.get("queue_costs", []).duplicate(true)
		b.queue_prog = float(s.queue_prog)
		if s.get("rally_point") is Array and s.rally_point.size() == 3:
			b.rally_point = _p(s.rally_point)
		for timer in ["disabled_until", "intercept_ready", "aa_reload"]:
			b[timer] = float(s.get(timer, 0.0))
		if s.get("inherited", false): world.homeland.inherit(b)
		if s.get("ai_build", false):
			b.ai_build = true
		b.fire = float(s.get("fire", 0.0))
		b.fire_by = int(s.get("fire_by", -1))
		if not b.built and b.has("full_scale_y"):
			pass  # (construction.gd shows how far it has come)
		elif b.built:
			if world.wounds != null and s.get("wounds") is Array:
				world.wounds.restore(b, s.wounds, float(s.get("wound_deficit", 0.0)))   # its holes, where they were
			if world.houses != null and s.get("houses") is Array: world.houses.restore(b, s.houses)
			if world.get("quarters") != null: world.quarters.put_back(b, s.get("walls", {}))
			preload("res://scripts/building_fires.gd").restore_building(world, b)
	if world.get("homeland") != null: world.homeland.restore(data.get("homeland", {}))   # (after the buildings: it holds the count they began with)
	# Roads and railways.
	for e in data.edges:
		var a := Vector2i(int(e.a[0]), int(e.a[1]))
		var bb := Vector2i(int(e.b[0]), int(e.b[1]))
		var kind: String = e.kind
		var hp := float(world.logistics.transport[kind].hp)
		var half := [float(e.half[0]), float(e.half[1])]
		world.logistics.edges[world.logistics.edge_key(a, bb, int(e.owner), str(e.get("kind", "road")))] = {
			"a": a, "b": bb, "owner": int(e.owner), "kind": kind, "hp": minf(half[0], half[1]), "max_hp": hp, "half": half, "lane": bool(e.get("lane", false)),
		}
	if world.get("power_grid") != null: world.power_grid.restore(data.get("grid"))
	world.refresh_streets()
	world.rebuild_walk_grid()
	# Units.
	var restored_units: Array = []   # [saved, unit] pairs, to link a carrier's aircraft to their carrier afterwards
	for s in data.units:
		var u: Dictionary = world.spawn_unit(s.key, _p(s.pos), int(s.owner))
		restored_units.append([s, u])
		# Older units may have entered service before the latest upgrade;
		# retain their actual equipment instead of upgrading them on every load.
		for stat in ["max_hp", "range", "speed", "cooldown"]:
			if s.get("equipment", {}).has(stat):
				if stat == "cooldown" and u.key == "heavyBomberDrone" and is_equal_approx(float(s.equipment[stat]), 2.6):
					continue  # Older balance saved the obsolete base cooldown on the unit.
				if stat == "speed" and u.has("load") and not s.has("stores"):
					continue  # saved before aircraft flew at their real types' speeds
				u[stat] = float(s.equipment[stat])
		u.heading = float(s.heading)
		u.hp = float(s.hp)
		if float(s.get("xp", 0.0)) > 0.0:
			world.Vet.set_xp(u, float(s.xp))
		if not (s.get("refits", []) as Array).is_empty(): u.refits = (s.refits as Array).duplicate()
		if not (s.get("refitting", {}) as Dictionary).is_empty(): u.refitting = (s.refitting as Dictionary).duplicate()
		u.cargo = Array(s.get("cargo", [])).duplicate(true)
		if int(s.get("group", 0)) > 0:
			u.group = int(s.group)
		if int(s.get("division", 0)) > 0:
			u.division = int(s.division)   # (divisions.gd)
		if int(s.get("battle_group", 0)) > 0:
			u.battle_group = int(s.battle_group)   # (generals.gd)
		if int(s.get("wave", 0)) > 0:
			u.wave = int(s.wave)   # an attacker of a defence match (game_modes.gd)
		preload("res://scripts/combat_drills.gd").put_back(u, s.get("drills", {}))
		if float(s.get("track_left", 0.0)) > 0.0:
			u.track_left = float(s.track_left)
		if not (s.get("legs", []) as Array).is_empty():
			u.legs = (s.legs as Array).map(func(l): return {"at": _p(l.at), "attack": bool(l.attack)})
		u.repairing = s.get("repairing",false)
		u.last_hit = float(s.get("last_hit",-100.0))
		for timer in ["disabled_until", "intercept_ready"]:
			u[timer] = float(s.get(timer, 0.0))
		if u.get("fly", false) and int(s.get("ammo", -1)) >= 0:
			u.ammo = clampi(int(s.ammo),0,world.AirOperations.capacity(u))
			u.air_state = s.get("air_state", "ready")
			if s.get("stores") is Dictionary and u.has("load"):
				u.stores = {"air": int(s.stores.get("air", 0)), "ground": int(s.stores.get("ground", 0)), "gun": int(s.stores.get("gun", 0))}
			if s.get("flares") != null:
				u.flares = int(s.flares)
			if s.get("offload") != null:
				u.offload = float(s.offload)
			if s.get("air_speed") != null:
				u.air_speed = float(s.air_speed)
			u.fuel_due = float(s.get("fuel_due", 1.0))
			if u.air_state == "refuel":
				u.air_state = "ready"   # (it finds the tanker again by itself)
			u.service_left = float(s.get("service_left",0.0))
			u.sortie_left = maxf(0.0, float(s.get("sortie_left", 90.0)))
			u.stay = bool(s.get("stay", u.air_state == "parked"))
			u.had_base = bool(s.get("had_base", s.get("air_base") != null))
			u.ferrying = bool(s.get("ferrying", false))
			u.taxi_from = _p(s.get("taxi_from", s.pos))
			u.taxi_progress = float(s.get("taxi_progress", 0.0))
			u.takeoff_roll = float(s.get("takeoff_roll", 0.0))
			if s.get("departure") != null:
				u.departure = _p(s.departure)
			if s.get("station") != null:
				u.station = {"id": int(s.station.id), "point": _p(s.station.point)}
			if s.get("patrol") != null:
				u.patrol = {"point": _p(s.patrol.point), "remaining": float(s.patrol.remaining), "on_station": bool(s.patrol.on_station)}
				u.orbit = u.patrol.point
			u.landing_start = _p(s.get("landing_start",s.pos))
			u.landing_progress = float(s.get("landing_progress",0.0))
			if s.get("air_base") != null and not bool(s.get("deck", false)):
				_rebase(u, _p(s.air_base), world.buildings, 0.5)
		if s.get("target") != null:
			u.target = _p(s.target)
			u.attack_move = bool(s.get("attack_move",false))
		world.place_on_ground(u, _p(s.pos))
		if u.get("air_state", "ready") in ["ready", "returning", "no base", "parked", "standby", "landing", "taxi_in", "rearming", "taxi_out", "takeoff"] and u.get("fly", false):
			u.node.position = _p(s.pos)
		if s.get("ground_attack") != null:
			world.order_bombard([u],_p(s.ground_attack))
		if s.get("wing") is Dictionary:
			var rearm_in: Array = []
			for t in s.wing.get("rearming", []):
				rearm_in.append(float(t))   # (seconds from now: made absolute once the game clock is restored, below)
			u.wing = {"aboard": int(s.wing.get("aboard", 0)), "rearming": rearm_in, "next": 0.0, "auto": bool(s.wing.get("auto", true)), "replace_in": float(s.wing.get("replace_in", 45.0)), "rearming_relative": true}
	# Diplomacy and the AI.
	var d: Node = world.diplomacy
	for name in ["score", "war", "alliance", "pact", "nap"]:
		var grid: Array = data.diplomacy[name]
		for a in range(mini(grid.size(), d.n)):
			for b in range(mini(grid[a].size(), d.n)):
				d.get(name)[a][b] = float(grid[a][b]) if name == "score" else bool(grid[a][b])
	world.logistics.dirty = true
	world.logistics.update_supply()
	world.economy.recalculate()
	# Camera.
	world.cam_focus = _p(data.camera.focus)
	world.cam_yaw = float(data.camera.yaw)
	world.cam_pitch = float(data.camera.pitch)
	world.cam_dist_target = float(data.camera.dist)
	world.game_over = data.get("game_over", "")
	# Legacy finished saves had no end dialog on load: resume them as continued.
	world.continuing_after_end = bool(data.get("continuing_after_end", world.game_over != ""))
	world.game_time = float(data.get("game_time", 0.0))
	for pair in restored_units:
		if pair[0].get("air_base") != null and bool(pair[0].get("deck", false)):
			_rebase(pair[1], _p(pair[0].air_base), world.AirOperations.bases(world, int(pair[1].owner)), 4.0)   # aboard a ship: she is there only now
		var su: Dictionary = pair[0]
		var cu: Dictionary = pair[1]
		var orders: Dictionary = su.get("orders", {})
		var site := int(orders.get("site", -1))
		if site >= 0 and site < world.buildings.size():
			cu.build_site = world.buildings[site]
		var mending := int(orders.get("mending", -1))
		if mending >= 0 and mending < world.buildings.size():
			cu.repair_site = world.buildings[mending]
		cu.build_queue = []
		for job in orders.get("jobs", []):
			if int(job) >= 0 and int(job) < world.buildings.size():
				cu.build_queue.append(world.buildings[int(job)])
		var target_building := int(orders.get("enemy_building", -1))
		var target_unit := int(orders.get("enemy_unit", -1))
		if target_building >= 0 and target_building < world.buildings.size():
			cu.enemy = world.buildings[target_building]
		elif target_unit >= 0 and target_unit < restored_units.size():
			cu.enemy = restored_units[target_unit][1]
		if cu.get("enemy") != null:
			cu.forced = true
			cu.attack_move = true
		_restore_secondary_orders(cu, orders, restored_units)
		if cu.has("wing") and cu.wing.get("rearming_relative", false):
			cu.wing.rearming = (cu.wing.rearming as Array).map(func(t): return world.game_time + float(t))
			cu.wing.erase("rearming_relative")
		if su.get("garrison_at") != null:
			var b_pos: Vector3 = _p(su.garrison_at)
			for b in world.buildings:
				if not b.dead and b.root.position.distance_to(b_pos) < 0.5:
					preload("res://scripts/urban_garrison.gd").enter(world, cu, b)
					break
		if su.get("carrier_at") != null:   # an aircraft of a carrier's wing: back to its carrier
			var home: Vector3 = _p(su.carrier_at)
			var best: Dictionary = {}
			var best_d := 4.0
			for other in world.units:
				if other.dead or other.key != "carrier" or int(other.owner) != int(cu.owner):
					continue
				var gap: float = other.node.position.distance_to(home)
				if gap < best_d:
					best_d = gap
					best = other
			if not best.is_empty():
				cu.carrier = best
	preload("res://scripts/faction_powers.gd").restore(world, data.get("national_powers", {}))
	var engagement: Dictionary = data.get("engagement",{})
	world.engagement.operations = engagement.get("operations",{}).duplicate()
	world.engagement.incidents = engagement.get("incidents",{}).duplicate()
	world.engagement.policy = engagement.get("policy","limited")
	# Older saves have none of these; the systems then start fresh.
	world.market.restore(data.get("market", {}))
	world.espionage.restore(data.get("espionage", {}))
	world.missiles.restore(data.get("missiles", {}))
	world.territory.restore(data.get("territory", {}))
	if world.fog == null:
		world.fog = preload("res://scripts/fog_of_war.gd").new(world)
	world.fog.restore(data.get("fog", {}))
	if world.support == null:
		world.support = preload("res://scripts/war_support.gd").new(world)
	world.support.restore(data.get("support", {}))
	if world.events == null:
		world.events = preload("res://scripts/world_events.gd").new(world)
	world.events.restore(data.get("events", {}))
	if world.stats == null:
		world.stats = preload("res://scripts/world_stats.gd").new(world)
	world.stats.restore(data.get("stats", {}))
	if world.crisis == null:
		world.crisis = preload("res://scripts/crisis.gd").new(world)
	world.crisis.restore(data.get("crisis", {}))
	if world.victory == null:
		world.victory = preload("res://scripts/victory.gd").new(world)
	world.victory.restore(data.get("victory", {}))
	if world.space == null:
		world.space = preload("res://scripts/space.gd").new(world)
	world.space.restore(data.get("space", {}))
	if world.generals == null:
		world.generals = preload("res://scripts/generals.gd").new(world)
	world.generals.restore(data.get("generals", {}))
	if world.defcon == null:
		world.defcon = preload("res://scripts/defcon.gd").new(world)
	world.defcon.restore(data.get("defcon", {}))
	if world.wmd == null:
		world.wmd = preload("res://scripts/wmd.gd").new(world)
	world.wmd.restore(data.get("wmd", {}))
	if world.un == null:
		world.un = preload("res://scripts/un.gd").new(world)
	world.un.restore(data.get("un", {}))
	if world.tests == null:
		world.tests = preload("res://scripts/nuclear_tests.gd").new(world)
	world.tests.restore(data.get("tests", {}))
	if world.directorate == null:
		world.directorate = preload("res://scripts/ai_directorate.gd").new(world)
	world.directorate.restore(data.get("directorate", {}))
	if world.fortifications == null:
		world.fortifications = preload("res://scripts/fortifications.gd").new()
		world.fortifications.setup(world)
	world.fortifications.import_state(data.get("fortifications", []))
	preload("res://scripts/war_tools.gd").restore(world, data.get("war_tools", {}))
	preload("res://scripts/field_works.gd").begin_match(world)
	world.field_works.restore(data.get("field_works", {}))
	if world.get("soldiers") == null:
		world.soldiers = preload("res://scripts/soldiers.gd").new(world)
	world.soldiers.restore(data.get("soldiers", {}))
	if world.get("drills") == null:
		world.drills = preload("res://scripts/combat_drills.gd").new(world)
	world.drills.restore(data.get("drills", {}))
	for sys in world.LEVEL_SYSTEMS:
		if world.get(sys) == null: world.set(sys, load("res://scripts/%s.gd" % world.LEVEL_SYSTEMS[sys]).new(world))
	for sys in world.LEVEL_SYSTEMS:
		world.get(sys).restore(data.get("deep", {}).get(sys, {}))
	if world.get("modes") == null:
		world.modes = preload("res://scripts/game_modes.gd").new(world)
	world.modes.restore(data.get("modes", {}))
	if world.get("convoys") == null:
		world.convoys = preload("res://scripts/convoys.gd").new(world)
	world.convoys.restore(data.get("convoys", {}))
	if world.get("field_command") == null:
		world.field_command = preload("res://scripts/field_command.gd").new(world)
	if world.get("homefront") != null:
		world.homefront.restore(data.get("homefront", {}))
	if world.get("sitrep") != null and world.sitrep != null:
		world.sitrep.reset()
	if data.has("power_effects"):
		world.power_effects = Array(data.power_effects).map(func(e): return _effect(e))
	world.un.rebuild_voluntary()
	if world.passage:
		world.passage.restore(data.get("passage", {}))
	if world.occupation:
		world.occupation.restore(data.get("zones", []))
	world.diplomacy.contacts.restore(data.get("diplomatic_contacts", {}))
	if world.get("trails") != null:
		world.trails.clear()
	if world.get("weather") != null:
		world.weather.sky_tick = -1
		world.weather.apply(world.game_time)
	if world.match_stopped():
		world.hud.show_end(world.game_over.to_upper(), "Loaded a finished match. Continue playing to resume.")

## A saved power effect, with its ids whole numbers again.
func _effect(e: Dictionary) -> Dictionary:
	var c: Dictionary = e.duplicate(true)
	for k in ["nation", "by"]:
		if c.has(k): c[k] = int(c[k])
	return c

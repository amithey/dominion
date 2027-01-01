extends SceneTree
## Plays a whole match to the end: not to the victory screen, but until every
## rival unit and building is gone. The player gets a production base (barracks,
## tank factory, helipad, airfield, shipyard), test resources and keeps training;
## every few seconds idle forces are sent at the nearest enemy they can hurt.
## Along the way it watches for trouble and writes everything it saw to
## build/playtest/<name>.json.
##   godot --headless --path . --script res://tools/full-game-playtest.gd -- name=g1 map=island players=4 level=normal seed=1 cap=10800 country=1 profile=1 save=1500,1850
class QuietMenu extends "res://scripts/menu.gd":
	func load_settings() -> void: world.apply_ui_scale()
	func save_settings() -> void: pass

var w: Node
var args := {}
var log_lines: Array = []
var findings := {}          # kind -> {count, examples[]}
var assigned := {}          # unit instance id -> {target, dist, since, key}
var blacklist := {}         # "uid:tid" -> true
var notices := {}
var timeline: Array = []
var wall_start := 0
var buildup := 0.0
var hq_hp := -1.0
var hq_pos := Vector3.ZERO
var hq_hits: Array = []

func watch_hq() -> void:
	var hqs: Array = w.buildings.filter(func(b): return b.owner == 0 and b.key == "hq" and not b.dead)
	if hqs.is_empty():
		if hq_hp > 0.0:
			var near := []
			for u in w.units:
				if u.owner > 0 and not u.dead and u.node.position.distance_to(hq_pos) < 90.0: near.append(u.key)
			note("capital-lost", "last hp %d, enemies within 90 m: %s, missiles in flight: %s; recent hits: %s" % [int(hq_hp), str(near), str(w.missiles.flying.map(func(m): return str(m.get("type", "?")))), str(hq_hits.slice(-8))])
			hq_hp = 0.0
		return
	var hq: Dictionary = hqs[0]
	hq_pos = hq.node.position
	for m in w.missiles.flying:
		var to = m.get("to")
		if to is Vector3 and to.distance_to(hq_pos) < 40.0 and not m.has("_pt_seen"):
			m["_pt_seen"] = true
			hq_hits.append("t=%d incoming %s owner=%s" % [int(w.game_time), str(m.get("type", m.get("key", "?"))), str(m.get("owner", "?"))])
	if hq_hp > 0.0 and float(hq.hp) < hq_hp - 1.0:
		var near := []
		for u in w.units:
			if u.owner > 0 and not u.dead and u.node.position.distance_to(hq_pos) < 90.0: near.append(u.key)
		hq_hits.append("t=%d -%d by=%s near=%s fly=%d" % [int(w.game_time), int(hq_hp - float(hq.hp)), str(hq.get("last_by", "?")), str(near.slice(0, 6)), w.missiles.flying.size()])
	hq_hp = float(hq.hp)

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=", true, 1)
		if kv.size() == 2: args[kv[0]] = kv[1]
	call_deferred("run")

func note(kind: String, detail: String) -> void:
	if not findings.has(kind): findings[kind] = {"count": 0, "examples": []}
	findings[kind].count += 1
	if findings[kind].examples.size() < 12:
		findings[kind].examples.append("t=%d %s" % [int(w.game_time), detail])
		print("PT FIND %s t=%d %s" % [kind, int(w.game_time), detail])

func pos_s(p: Vector3) -> String:
	return "(%d,%d,%d)" % [int(p.x), int(p.y), int(p.z)]

func game_wait(seconds: float) -> void:
	var until: float = w.game_time + seconds
	var guard := 0
	while w.game_time < until and guard < 400000:
		guard += 1
		await process_frame
		if w.game_over != "" and not w.continuing_after_end:
			return
		if paused and guard % 600 == 0:
			note("tree-paused", "game paused with no end screen (game_over='%s')" % w.game_over)
			paused = false

func enemies() -> Array:
	var out := []
	for u in w.units:
		if u.owner > 0 and not u.dead and not u.get("stowed", false):
			out.append(u)
	for b in w.buildings:
		if b.owner > 0 and not b.dead:
			out.append(b)
	return out

func home() -> Vector2i:
	return w.logistics.world_hex(w.start)

func grant_land(rings: int) -> void:
	for q in range(-rings, rings + 1):
		for r in range(-rings, rings + 1):
			var h := home() + Vector2i(q, r)
			if w.logistics.hex_distance(home(), h) > rings: continue
			var i: int = w.territory.index_of(w.territory.hex_at(w.logistics.hex_center(h)))
			if i >= 0 and w.territory.owner_of[i] < 0:
				w.territory.owner_of[i] = 0
				w.territory.control[i] = 80.0

func put(key: String, max_ring := 9) -> Dictionary:
	for ring in range(1, max_ring):
		for q in range(-ring, ring + 1):
			for r in range(-ring, ring + 1):
				var h := home() + Vector2i(q, r)
				if w.logistics.hex_distance(home(), h) != ring: continue
				var at: Vector3 = w.logistics.hex_center(h)
				if w.site_problem(key, at, 0) == "":
					var b: Dictionary = w.place_building(key, at, 0, true)
					w.close_navigation(b.root.position, w.DISTRICT_NAV_SIZE if w.is_district(key) else b.footprint)
					w.economy.recalculate()
					return b
	return {}

const WANT := {
	"barracks": ["soldier", "rocketSoldier", "atgmTeam", "manpads"],
	"tankFactory": ["tank", "apc", "artillery", "mlrs", "aaVehicle"],
	"helipad": ["helicopter", "gunship"],
	"airfield": ["jet", "bomber", "drone"],
	"shipyard": ["gunboat", "destroyer", "corvette", "submarine"],
}

func produce() -> void:
	var eco = w.economy
	eco.res.money = maxf(eco.res.money, 50000.0)
	for k in eco.caps: eco.res[k] = maxf(float(eco.res.get(k, 0.0)), float(eco.caps[k]))
	eco.garrison = maxi(int(eco.garrison), 400)
	eco.recalculate()
	if w.game_time < buildup and w.units.filter(func(u): return u.owner == 0 and not u.dead).size() > 90:
		return
	for b in w.buildings:
		if b.owner != 0 or b.dead or not b.built or not WANT.has(b.key): continue
		var opts: Array = WANT[b.key].filter(func(k): return k in b.def.get("trains", []) and (w.research == null or w.research.unit_locked(k) == ""))
		if opts.is_empty():
			opts = b.def.get("trains", []).filter(func(k): return w.research == null or w.research.unit_locked(k) == "")
		var tries := 0
		while b.queue.size() < 3 and not opts.is_empty() and tries < 4:
			tries += 1
			w.queue_unit(b, opts[randi() % opts.size()])

func can_reach(u: Dictionary, e: Dictionary) -> bool:
	if u.get("fly", false): return true
	var p: Vector3 = e.node.position
	var wet: bool = w.is_water(p)
	if u.get("naval", false): return wet or w.height_at(p.x, p.z) < 6.0
	return not wet

func army_think() -> void:
	var foes := enemies()
	if w.game_time < buildup:
		foes = foes.filter(func(e): return e.node.position.distance_to(w.start) < 170.0)
	if foes.is_empty(): return
	var mine: Array = w.units.filter(func(u): return u.owner == 0 and not u.dead and not u.get("stowed", false) and u.dmg > 0 and u.key != "worker")
	for u in mine:
		var id: int = u.node.get_instance_id()
		var a = assigned.get(id)
		if a != null:
			var t: Dictionary = a.target
			if t.dead or not is_instance_valid(t.node):
				assigned.erase(id)
			else:
				var d: float = u.node.position.distance_to(t.node.position)
				var age: float = w.game_time - a.since
				if age > 90.0 and d > a.dist * 0.85 and d > float(u.get("range", 15.0)) * 1.5:
					note("stuck-on-order", "%s %s -> %s%s %s d0=%d d=%d air_state=%s" % [u.key, pos_s(u.node.position), t.key, " (bldg)" if t.has("queue") else "", pos_s(t.node.position), int(a.dist), int(d), str(u.get("air_state", "-"))])
					blacklist["%d:%d" % [id, t.node.get_instance_id()]] = true
					assigned.erase(id)
				elif age > 240.0 and d <= float(u.get("range", 15.0)) * 1.5:
					note("in-range-no-kill", "%s %s vs %s %s hp=%d/%d age=%ds" % [u.key, pos_s(u.node.position), t.key, pos_s(t.node.position), int(t.hp), int(t.max_hp), int(age)])
					blacklist["%d:%d" % [id, t.node.get_instance_id()]] = true
					assigned.erase(id)
				else:
					continue
		if u.get("enemy") != null and not u.enemy.get("dead", true) and u.get("forced", false):
			continue
		var best = null
		var bd := INF
		for e in foes:
			if blacklist.has("%d:%d" % [id, e.node.get_instance_id()]): continue
			if w.effectiveness(u, e) <= 0.01: continue
			if not can_reach(u, e): continue
			var d2: float = u.node.position.distance_squared_to(e.node.position)
			if d2 < bd:
				bd = d2; best = e
		if best != null:
			if not w.hostile(0, best.owner):
				w.ai.declare_war(best.owner, true)
				if not w.hostile(0, best.owner):
					note("cannot-declare-war", "%s (defeated=%s): its %s %s cannot be fought; forcing war" % [w.diplomacy.name_of(best.owner), str(w.diplomacy.defeated(best.owner)), best.key, pos_s(best.node.position)])
					w.diplomacy.declare_war(0, best.owner)
			w.order_attack([u], best)
			if is_same(u.get("enemy"), best):
				assigned[id] = {"target": best, "dist": sqrt(bd), "since": w.game_time}

func sanity() -> void:
	var half: float = float(w.map.mapSize) * 0.5 + 40.0
	for u in w.units:
		if u.dead or u.get("stowed", false) or not is_instance_valid(u.node): continue
		var p: Vector3 = u.node.position
		if is_nan(p.x) or is_nan(p.y) or is_nan(p.z):
			note("nan-position", "%s owner=%d" % [u.key, u.owner]); continue
		if absf(p.x) > half or absf(p.z) > half:
			note("off-map", "%s owner=%d %s" % [u.key, u.owner, pos_s(p)])
		if is_nan(float(u.hp)) or float(u.hp) <= 0.0:
			note("alive-with-no-hp", "%s owner=%d hp=%s" % [u.key, u.owner, str(u.hp)])
		var ground: float = w.height_at(p.x, p.z)
		if u.get("fly", false):
			if p.y < ground - 1.0 and u.get("air_state", "") != "landed":
				note("aircraft-underground", "%s owner=%d %s ground=%d" % [u.key, u.owner, pos_s(p), int(ground)])
		elif u.get("naval", false):
			if ground > 2.0:
				note("ship-on-land", "%s owner=%d %s ground=%.1f" % [u.key, u.owner, pos_s(p), ground])
		else:
			if u.get("garrisoned_in") == null and u.get("board") == null and p.y < ground - 1.5:
				note("ground-unit-under-terrain", "%s owner=%d %s ground=%.1f" % [u.key, u.owner, pos_s(p), ground])
			if u.get("garrisoned_in") == null and w.is_water(p) and not u.get("amphibious", false) and u.node.visible:
				note("ground-unit-in-deep-water", "%s owner=%d %s ground=%.1f" % [u.key, u.owner, pos_s(p), ground])
	for b in w.buildings:
		if b.dead: continue
		if is_nan(float(b.hp)) or float(b.hp) <= 0.0:
			note("building-alive-with-no-hp", "%s owner=%d hp=%s" % [b.key, b.owner, str(b.hp)])
		if float(b.hp) > float(b.max_hp) * 1.01:
			note("building-overhealed", "%s owner=%d hp=%d/%d" % [b.key, b.owner, int(b.hp), int(b.max_hp)])
	for k in w.economy.res:
		var v = w.economy.res[k]
		if (v is float or v is int) and (is_nan(float(v)) or float(v) < -0.01):
			note("bad-resource", "%s=%s" % [k, str(v)])
	for n in w.ai.nations:
		if n.defeated:
			var left: int = w.units.filter(func(u): return u.owner == n.id and not u.dead and not u.get("stowed", false)).size()
			var bl: int = w.buildings.filter(func(b): return b.owner == n.id and not b.dead).size()
			n["_left"] = [left, bl]

func describe(e: Dictionary) -> String:
	var p: Vector3 = e.node.position
	var tags := []
	for k in ["fly", "naval", "garrisoned_in", "board", "air_state", "built", "stowed"]:
		if e.has(k) and e[k] != null and str(e[k]) != "false": tags.append("%s=%s" % [k, str(e[k]) if not (e[k] is Dictionary) else "{..}"])
	return "%s owner=%d hp=%d/%d %s ground=%.1f water=%s visible=%s %s" % [e.key, e.owner, int(e.hp), int(e.max_hp), pos_s(p), w.height_at(p.x, p.z), str(w.is_water(p)), str(e.node.is_visible_in_tree()), " ".join(tags)]

func run() -> void:
	var cfg := {"map": args.get("map", "island"), "players": int(args.get("players", "4")), "nation": int(args.get("nation", "0")), "style": "standard", "pace": 1.0, "country": args.get("country", "0") == "1"}
	var lv := str(args.get("level", "normal"))
	cfg["levels"] = [lv, lv, lv, lv, lv, lv, lv]
	set_meta("match_config", cfg)
	seed(int(args.get("seed", "1")))
	change_scene_to_file("res://world.tscn")
	for i in range(6000):
		await process_frame
		if current_scene != null and current_scene.get("menu") != null and current_scene.get("nav_ready") == true:
			w = current_scene
			break
	if w == null:
		print("PT FATAL world never became ready"); quit(2); return
	var old = w.menu
	w.menu = QuietMenu.new(); w.add_child(w.menu); w.menu.setup(w); old.queue_free()
	w.start_match(str(args.get("level", "normal")))
	w.menu.close()
	w.saves.autosave_every = 0
	if args.has("load"):   # goes on from a save of such a match (build/audit/late-<load>.json)
		w.saves.restore(JSON.parse_string(FileAccess.get_file_as_string("res://build/audit/late-%s.json" % args.load)))
		paused = false
	w.economy.grant_test_resources()
	wall_start = Time.get_ticks_msec()
	print("PT START map=%s cfg=%s nations=%d rivals=%s" % [cfg.map, str(w.match_config), w.map.nations.size(), str(w.ai.nations.map(func(n): return "%d:%s:%s" % [n.id, n.name, n.level]))])
	grant_land(9)
	for key in ["samSite", "samSite", "barracks", "barracks", "tankFactory", "tankFactory", "helipad", "airfield", "shipyard", "housing", "housing", "housing"]:
		var b := put(key, 12)
		print("PT BASE %s %s" % [key, "ok" if not b.is_empty() else "NO SITE"])
		if b.is_empty() and key == "shipyard": note("setup", "no shipyard site found near home")
	Engine.time_scale = float(args.get("speed", "8"))
	var cap := float(args.get("cap", "10800"))
	buildup = float(args.get("buildup", "1500"))
	var last_enemy_count := -1
	var last_progress_t := 0.0
	var victory_t := -1.0
	var tick := 0
	var last_wall := Time.get_ticks_msec()
	var profiled: bool = args.get("profile", "0") == "1"
	w.profiling = profiled
	var saved := {}
	while w.game_time < cap:
		await game_wait(5.0)
		tick += 1
		for at in str(args.get("save", "")).split(",", false):   # the match as it stands then, for step-profile.gd
			if w.game_time >= float(at) and not saved.has(at):
				saved[at] = true
				DirAccess.make_dir_recursive_absolute("res://build/audit")
				var file := FileAccess.open("res://build/audit/late-%s-%s.json" % [args.get("name", "game"), at], FileAccess.WRITE)
				file.store_string(JSON.stringify(w.saves.capture()))
				file.close()
		if profiled and tick % 60 == 0:   # every five minutes: what a step of this war costs, and the longest stall of each part
			var worst: Array = w.prof_worst.keys()
			worst.sort_custom(func(a, b): return w.prof_worst[a] > w.prof_worst[b])
			print("PT PROFILE t=%d units=%d buildings=%d %s" % [int(w.game_time), w.units.size(), w.buildings.size(), w.profile_report()])
			print("PT WORST t=%d %s" % [int(w.game_time), ", ".join(worst.slice(0, 16).map(func(k): return "%s %.0f ms" % [k.strip_edges(), w.prof_worst[k] / 1000.0]))])
			w.prof.clear(); w.prof_worst.clear(); w.prof_frames = 0
		if w.game_over != "" and not w.continuing_after_end:
			print("PT GAMEOVER %s at t=%d" % [w.game_over, int(w.game_time)])
			if w.game_over == "victory": victory_t = w.game_time
			else: note("player-defeated", "capital fell")
			w.continue_after_end()
			Engine.time_scale = float(args.get("speed", "8"))
		watch_hq()
		if tick % 2 == 0: produce()
		army_think()
		if tick % 3 == 0: sanity()
		var foes := enemies()
		var fu := foes.filter(func(e): return not e.has("queue")).size()
		var fb := foes.size() - fu
		if tick % 12 == 0:
			var now := Time.get_ticks_msec()
			var mine: int = w.units.filter(func(u): return u.owner == 0 and not u.dead).size()
			var row := {"t": int(w.game_time), "wall_s": (now - wall_start) / 1000, "enemy_units": fu, "enemy_buildings": fb, "my_units": mine, "all_units_array": w.units.size(), "fps": Engine.get_frames_per_second(), "wall_per_min": (now - last_wall) / 1000.0,
				"nations": w.ai.nations.map(func(n): return "%s%s" % [n.name.left(8), " X" if n.defeated else ""])}
			last_wall = now
			timeline.append(row)
			print("PT TL ", JSON.stringify(row))
		if foes.size() != last_enemy_count:
			last_enemy_count = foes.size(); last_progress_t = w.game_time
		if foes.is_empty():
			print("PT DONE all enemies destroyed at t=%d" % int(w.game_time))
			break
		if w.game_time < buildup: last_progress_t = w.game_time
		if w.game_time - last_progress_t > 600.0:
			note("stalemate", "%d enemies left with no change for 10 min" % foes.size())
			for e in foes.slice(0, 15):
				var nearest := INF
				var who := ""
				for u in w.units:
					if u.owner == 0 and not u.dead and u.dmg > 0:
						var d: float = u.node.position.distance_to(e.node.position)
						if d < nearest: nearest = d; who = "%s enemy=%s target=%s moving=%s path=%d forced=%s" % [u.key, str(u.enemy.key) if u.enemy != null else "-", str(u.target), str(u.moving), u.path.size(), str(u.get("forced", false))]
				var line := "%s | hostile=%s at_war=%s defeated=%s engage=%s | nearest mine %.0f m: %s" % [describe(e), str(w.hostile(0, e.owner)), str(w.diplomacy.at_war(0, e.owner)), str(w.diplomacy.defeated(e.owner)), str(w.engagement.active(0, e.owner) if w.engagement != null else "-"), nearest, who]
				print("PT LEFT ", line)
				note("left-over", line)
			# Clear blacklist and try again once more before giving up.
			if findings.stalemate.count >= 3: break
			blacklist.clear(); assigned.clear(); last_progress_t = w.game_time
			var air: Array = w.units.filter(func(u): return u.owner == 0 and not u.dead and u.get("fly", false) and u.dmg > 0)
			for i in range(air.size()):
				var e: Dictionary = foes[i % foes.size()]
				if not w.hostile(0, e.owner): w.diplomacy.declare_war(0, e.owner)
				w.order_attack([air[i]], e)
			print("PT HUNT %d aircraft sent at %d leftovers" % [air.size(), foes.size()])
			# Hidden submarines: send sonar ships to where they lie, on attack-move, as a player searching would.
			var asw: Array = w.units.filter(func(u): return u.owner == 0 and not u.dead and u.key in ["destroyer", "submarine", "nuclearSub"])
			for e in foes:
				if preload("res://scripts/war_tools.gd").is_submarine(e) and not asw.is_empty():
					w.order_move(asw, e.node.position, true)
					print("PT HUNT %d sonar ships sent to submarine at %s" % [asw.size(), pos_s(e.node.position)])
					break
	var left := enemies()
	var result := {"name": args.get("name", "game"), "config": cfg, "level": args.get("level", "normal"), "game_time": int(w.game_time), "wall_s": (Time.get_ticks_msec() - wall_start) / 1000,
		"finished": left.is_empty(), "victory_screen_at": int(victory_t), "game_over": w.game_over, "left": left.slice(0, 40).map(func(e): return describe(e)),
		"nations": w.ai.nations.map(func(n): return {"id": n.id, "name": n.name, "defeated": n.defeated, "left_when_defeated": n.get("_left", [])}),
		"findings": findings, "timeline": timeline}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://../../build/playtest"))
	var f := FileAccess.open(ProjectSettings.globalize_path("res://../../build/playtest/%s.json" % result.name), FileAccess.WRITE)
	f.store_string(JSON.stringify(result, "  ")); f.close()
	print("PT RESULT finished=%s t=%d wall=%ds findings=%s" % [str(result.finished), result.game_time, result.wall_s, str(findings.keys())])
	quit(0)

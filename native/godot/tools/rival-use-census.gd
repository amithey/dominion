extends SceneTree
## What the rivals really use. Plays a match nobody commands on the player's side (their towns cannot fall, so the match
## goes on) and counts, by watching the world, each system a rival put to use: division orders, lifts, towns taken and how
## they are ruled, blockades, bases, sanctions, promises, crises, drills, missiles by kind. Prints one line a minute and
## writes build/census/<name>.json.
##   godot --headless --path . --script res://tools/rival-use-census.gd -- name=c1 map=island players=5 level=hard seed=1 cap=2400
class QuietMenu extends "res://scripts/menu.gd":
	func load_settings() -> void: world.apply_ui_scale()
	func save_settings() -> void: pass

var w: Node
var args := {}
var used := {}        # what -> how many times
var first := {}       # what -> game second
var seen := {}
var letters := {}
var lines: Array = []

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=", true, 1)
		if kv.size() == 2: args[kv[0]] = kv[1]
	call_deferred("run")

func mark(what: String, key: String, detail := "") -> void:
	var k := what + "|" + key
	if seen.has(k): return
	seen[k] = true
	used[what] = int(used.get(what, 0)) + 1
	if not first.has(what): first[what] = int(w.game_time)
	if int(used[what]) <= 4:
		lines.append("t=%d %s %s" % [int(w.game_time), what, detail])
		print("RU ", lines[-1])

func look() -> void:
	var now := int(w.game_time)
	for d in w.divisions.all:
		if int(d.owner) == 0: continue
		var men: int = w.divisions.members(d).size()
		if not d.plan.is_empty(): mark("plan:" + str(d.plan.kind), "%d %d" % [d.id, int(d.plan.since)], "%d with %d" % [d.owner, men])
		if str(d.order) != "": mark("order:" + str(d.order), "%d %s %s" % [d.id, d.order, str(d.goal)], "%d with %d" % [d.owner, men])
		if d.get("reached", false): mark("reached:" + str(d.order), "%d %s %s" % [d.id, d.order, str(d.goal)])
		if d.cut: mark("encircled", "%d" % d.id)
		if d.has("lift"): mark("lift:%s:%s" % [d.lift.kind, d.lift.stage], "%d %s" % [d.id, str(d.lift.to)], "%d aboard %d" % [d.owner, d.lift.aboard.size()])
	for k in w.towns.info:
		var r: Dictionary = w.towns.info[k]
		if int(r.by) > 0: mark("town besieged", "%s %d" % [k, r.by])
		if int(r.owner) > 0 and int(r.owner) != int(r.get("_seen", r.founder)):
			mark("town taken", "%s %d %d" % [k, r.owner, int(r.since)], "%s by %d" % [r.name, r.owner])
		r._seen = int(r.owner)
		if int(r.owner) > 0 and str(r.policy) != "": mark("policy:" + str(r.policy), "%s %d" % [k, r.owner])
		if int(r.owner) > 0 and r.has("asked"): mark("town summoned", "%s %d" % [k, int(r.asked)])
	for owner in w.directorate.st:
		if int(owner) == 0: continue
		var who: String = preload("res://scripts/factions.gd").identity(w, int(owner))
		for l in range(1, w.directorate.level(owner) + 1): mark("AI level %d" % l, who, who)
		for key in w.directorate.industry.fitted.get(owner, {}): mark("AI fitted", "%s %s" % [who, key], "%s %s" % [who, key])
		for key in w.directorate.applications.rows.get(owner, {}):
			if w.directorate.applications.row(owner, key).enabled: mark("AI service", "%s %s" % [who, key], "%s %s" % [who, key])
		if w.directorate.industry.made.get(owner, 0) > 0: used["AI systems " + who] = w.directorate.industry.made[owner]
	for b in w.reach.blockades:
		if int(b.by) > 0:
			mark("blockade", "%d %d %d" % [b.by, b.on, int(b.since)], "%d on %d" % [b.by, b.on])
			if float(b.strength) > 0.0: mark("blockade bites", "%d %d %d" % [b.by, b.on, int(b.since)])
	for b in w.reach.bases:
		if int(b.owner) > 0: mark("base", "%d" % b.id, "%d in %d" % [b.owner, b.host])
	for p in preload("res://scripts/national_policies.gd").list(w):
		if int(p.by) > 0: mark("policy of state:" + str(p.policy), "%d %d %d" % [p.by, p.at, int(p.since)], "%d on %d" % [p.by, p.at])
	for g in w.standoffs.guarantees:
		if int(g.by) > 0: mark("guarantee", "%d %d" % [g.by, g.of], "%d of %d" % [g.by, g.of])
	for r in w.standoffs.red_lines:
		if int(r.by) > 0: mark("red line", "%d %d" % [r.by, r.on], "%d on %d" % [r.by, r.on])
	if not w.standoffs.crisis.is_empty() and int(w.standoffs.crisis.from) > 0:
		mark("crisis", "%d %d" % [w.standoffs.crisis.from, now / 200], "%d against %d" % [w.standoffs.crisis.from, w.standoffs.crisis.to])
	for p in w.drills.running:
		if int(p.owner) > 0: mark("drill:" + str(p.kind), "%d" % p.get("id", hash(str(p.at))))
	for m in w.missiles.flying:
		if int(m.get("owner", 0)) > 0 and not m.has("_ru"):
			m._ru = true
			var to = m.get("to")
			var at: int = w.territory.owner_at(to) if to is Vector3 else -1
			var what := "missile:%s at %s" % [str(m.get("key", m.get("type", "?"))), "you" if at == 0 else ("a rival" if at > 0 else "the open")]
			mark(what, "%d %f" % [m.owner, randf()], "by %d" % m.owner)
	for u in w.units:
		if int(u.owner) <= 0 or u.dead: continue
		var id: int = u.node.get_instance_id()
		if u.get("garrison_building") != null: mark("garrison", str(id))
		if u.has("retreating"): mark("unit retreat", str(id))
		if u.has("payloads"):
			for key in u.payloads: if int(u.payloads[key]) > 0: mark("armed:" + str(key), "%d" % id)
	for b in w.buildings:
		if int(b.owner) <= 0 or b.dead: continue
		if b.has("payloads"):
			for key in b.payloads: if int(b.payloads[key]) > 0: mark("stored:" + str(key), "%d %d" % [b.owner, b.node.get_instance_id()])
	for e in w.disputes.history:
		var what := str(e[3])
		mark(("ended:" if what.begins_with("settled") else "began:") + what.get_slice(":", 0) + (" you" if 0 in [int(e[1]), int(e[2])] else ""), str(e), "%s %s: %s" % [w.diplomacy.name_of(int(e[1])), w.diplomacy.name_of(int(e[2])), what])
	for k in w.disputes.quarrels:
		var level := 0
		for step in [w.disputes.DISPUTE, w.disputes.TENSE, w.disputes.WAR]: level += int(float(w.disputes.quarrels[k].heat) >= step)
		for l in range(1, level + 1): mark("quarrel %d%s" % [l, " you" if str(k).begins_with("0:") else ""], "%s %d" % [k, now / 900])
	for o in w.operations.list: mark("operation:%s%s" % [o.aim, " against you" if int(o.on) == 0 else ""], "%d" % o.id, "%s on %s, %s, over %s" % [w.diplomacy.name_of(int(o.by)), w.diplomacy.name_of(int(o.on)), o.target, str(o.why) + ("" if o.just else " (no cause)")])
	for p in w.operations.past: mark("operation ended:%s" % p[4], str(p))
	for h in w.blocs.history: mark("bloc: " + ("founded" if " found the " in h[1] else ("joined" if " joins the " in h[1] else ("decides" if " decides: " in h[1] else "left or ended"))), str(h), h[1])
	for h in w.accords.history: mark("treaty or mediation", str(h), h[1])
	for h in w.missions.history: mark("peacetime: " + ("disaster" if " strikes " in h[1] else ("exercise" if "train together" in h[1] else "call")), str(h), h[1])
	for m in w.missions.list: mark("call to you: " + m.kind, str(m.id), w.missions.title(m))
	for g in w.cells.groups: mark("armed group", g.name, "in %s" % w.diplomacy.name_of(int(g.host)))
	used["terror attacks"] = w.cells.attacks
	var fighting := false
	for a in range(w.diplomacy.n):
		for b in range(a): fighting = fighting or w.diplomacy.war[a][b]
	if fighting: used["seconds with a war somewhere"] = int(used.get("seconds with a war somewhere", 0)) + 1
	if not w.diplomacy.enemies_of(0).is_empty(): used["seconds you are at war"] = int(used.get("seconds you are at war", 0)) + 1
	for a in range(1, w.diplomacy.n):
		for b in range(0, a):
			if w.diplomacy.war[a][b]: mark("war with you" if b == 0 else "war of rivals", "%d %d %d" % [a, b, now / 600], "%d %d" % [a, b])

func run() -> void:
	var lv := str(args.get("level", "hard"))
	var cfg := {"map": args.get("map", "island"), "players": int(args.get("players", "5")), "nation": int(args.get("nation", "0")), "style": "standard", "pace": 1.0, "levels": [lv, lv, lv, lv, lv, lv, lv]}
	if args.has("rivals"): cfg.rivals = Array(str(args.rivals).split(",")).map(func(x): return preload("res://scripts/factions.gd").IDS.find(x))
	set_meta("match_config", cfg)
	seed(int(args.get("seed", "1")))
	change_scene_to_file("res://world.tscn")
	for i in range(6000):
		await process_frame
		if current_scene != null and current_scene.get("menu") != null and current_scene.get("nav_ready") == true:
			w = current_scene
			break
	if w == null:
		print("RU FATAL world never became ready")
		quit(2)
		return
	var old = w.menu
	w.menu = QuietMenu.new()
	w.add_child(w.menu)
	w.menu.setup(w)
	old.queue_free()
	w.start_match(lv)
	w.menu.close()
	w.saves.autosave_every = 0
	w.economy.grant_test_resources()
	if args.has("plain"): for s in [w.blocs, w.accords, w.missions]: s._t = -1e9   # the same match without blocs, treaties and calls
	print("RU START ", w.ai.nations.map(func(n): return "%d:%s" % [n.id, n.name]))
	Engine.time_scale = float(args.get("speed", "8"))
	var cap := float(args.get("cap", "2400"))
	var next := 0.0
	var minute := 60.0
	var wall := Time.get_ticks_msec()
	while w.game_time < cap:
		await process_frame
		if w.game_over != "" and not w.continuing_after_end:
			print("RU OVER %s t=%d" % [w.game_over, int(w.game_time)])
			w.continue_after_end()
			Engine.time_scale = float(args.get("speed", "8"))
		paused = false
		if w.game_time < next: continue
		next = w.game_time + 1.0
		# Your side stands: it is there to be attacked, not to lose.
		for b in w.buildings:
			if int(b.owner) == 0 and not b.dead:
				b.hp = b.max_hp
				if b.key == "hq" and w.towns.info.has(w.towns.key_of(b)): w.towns.of(b).held = 0.0
		look()
		if w.game_time >= minute:
			minute += 60.0
			if int(minute / 60.0) % 5 == 0:
				print("RU TL t=%d wall=%d units=%d %s" % [int(w.game_time), (Time.get_ticks_msec() - wall) / 1000, w.units.size(), str(w.ai.nations.map(func(n): return "%s%s $%d t%.1f a%d w%s" % [str(n.name).left(8), "X" if n.defeated else "", int(n.money), float(n.get("tech", 0.0)), w.diplomacy.army_strength(n.id), str(w.diplomacy.enemies_of(n.id))]))])
	var keys: Array = used.keys()
	keys.sort()
	print("RU PROGRAMMES ", w.ai.nations.map(func(n): return "%s %d" % [n.name, int(n.get("programmes", 0))]))
	print("RU ======== %s map=%s level=%s seed=%s" % [args.get("name", "census"), cfg.map, lv, args.get("seed", "1")])
	for k in keys: print("RU USED %-34s %4d  first t=%d" % [k, used[k], int(first.get(k, 0))])
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://../../build/census"))
	var f := FileAccess.open(ProjectSettings.globalize_path("res://../../build/census/%s.json" % args.get("name", "census")), FileAccess.WRITE)
	f.store_string(JSON.stringify({"config": cfg, "used": used, "first": first, "lines": lines}, "  "))
	f.close()
	quit(0)

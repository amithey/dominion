extends "res://tools/full-game-playtest.gd"
## Finds the freezes of a real match: plays it like full-game-playtest.gd, one step a frame, and writes down every frame that takes
## long together with what took the time (each part of the step, each node's own _process).
##   godot --headless --fixed-fps 30 --path . --script res://tools/stall-hunt.gd -- name=s1 map=island players=4 country=1 cap=1200 buildup=600 over=30
## over: milliseconds from which a frame is a stall. Prints STALL lines as they come and, at the end, a table by cause.
var taken: Array = []        # nodes whose _process and _physics_process are called and timed here
var stalls := {}             # cause -> [times, total ms, worst ms]
var frames := 0
var spread := {16: 0, 33: 0, 50: 0, 100: 0, 200: 0}
var told := false

func take_over() -> void:
	told = true
	w.saves.autosave_every = 180.0
	w.profiling = true
	var stack: Array = [w]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		if n.get_script() == null or not (n.is_processing() or n.is_physics_processing()): continue
		taken.append([n, n.get_script().resource_path.get_file(), n.is_processing(), n.is_physics_processing()])
		n.set_process(false)
		n.set_physics_process(false)

func game_wait(seconds: float) -> void:
	if not told: take_over()
	var over := float(args.get("over", "30"))
	var until: float = w.game_time + seconds
	await process_frame
	while w.game_time < until:
		if w.game_over != "" and not w.continuing_after_end: return
		if paused: paused = false
		w.prof.clear()
		var cost := {}
		var t0 := Time.get_ticks_usec()
		for e in taken:
			if not is_instance_valid(e[0]): continue
			for k in 2:
				if not e[2 + k]: continue
				var t := Time.get_ticks_usec()
				if k == 0: e[0]._process(1.0 / 30.0)
				else: e[0]._physics_process(1.0 / 30.0)
				var took := (Time.get_ticks_usec() - t) / 1000.0
				if e[0] != w or k == 0: cost[e[1] + (" frame" if k == 0 else " step")] = float(cost.get(e[1] + (" frame" if k == 0 else " step"), 0.0)) + took
		var scripted := (Time.get_ticks_usec() - t0) / 1000.0
		await process_frame
		var all := (Time.get_ticks_usec() - t0) / 1000.0
		cost["engine and deferred"] = all - scripted
		for key in w.prof:
			if key.begins_with("  ") or key not in ["build+train", "combat"]: cost[key.strip_edges()] = w.prof[key] / 1000.0
		frames += 1
		for limit in spread:
			if all >= limit: spread[limit] += 1
		if all < over: continue
		var keys: Array = cost.keys()
		keys.sort_custom(func(a, b): return cost[a] > cost[b])
		var top: String = keys[0]
		for key in keys.slice(0, 3):      # the narrower name, when a part lies inside another
			if cost[key] > cost[top] * 0.7: top = key
		var row: Array = stalls.get_or_add(top, [0, 0.0, 0.0])
		row[0] += 1; row[1] += all; row[2] = maxf(row[2], all)
		if all > over * 2.0 or row[0] <= 3:
			print("STALL t=%.1f %.0f ms units=%d | %s" % [w.game_time, all, w.units.size(), ", ".join(keys.slice(0, 5).map(func(k): return "%s %.0f" % [k, cost[k]]))])
	if int(w.game_time / 5.0) % 24 == 0: table()

func table() -> void:
	print("STALLS t=%d frames=%d units=%d buildings=%d longer than: %s" % [int(w.game_time), frames, w.units.size(), w.buildings.size(), str(spread)])
	var keys: Array = stalls.keys()
	keys.sort_custom(func(a, b): return stalls[a][1] > stalls[b][1])
	for key in keys.slice(0, 16): print("   %-28s %5d times, mean %5.0f ms, worst %5.0f ms" % [key, stalls[key][0], stalls[key][1] / stalls[key][0], stalls[key][2]])

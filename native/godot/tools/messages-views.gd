extends SceneTree
## Screenshots of a busy minute of messages (window needed): the messages of a recorded match, or the sample below, are
## given at their pace, and the picture is taken while they come. Out: res://build/messages-<name>-<second>.png
##   xvfb-run -a -s "-screen 0 1600x900x24" godot --rendering-driver opengl3 --fixed-fps 30 --path . --script res://tools/messages-views.gd -- name=after [file=<json with "raw">] [from=1500] [open=front]
const SAMPLE := [[0, "World news: Iran opens a national science programme."], [2, "Tank ready"], [3, "Barracks complete"], [5, "UN SECURITY COUNCIL: draft resolution 12: Ceasefire. Consultations begin."],
	[7, "PROMOTED: your Tank is now Veteran (+10% damage)."], [8, "World news: China declared war on Iran."], [10, "Tank ready"], [12, "Credibility +2: you kept your word."],
	[14, "UN: draft resolution 12 failed: 5 votes in favour of the 9 needed."], [16, "DISCOVERY: Industrial Forestry is complete. Homes and factories cost less."], [18, "Rifle Squad ready"], [20, "Iran has declared war on you!"]]
var args := {"name": "after", "from": "0", "length": "60", "shots": "20,40,59"}
var w: Node
func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=", true, 1)
		if kv.size() == 2: args[kv[0]] = kv[1]
	call_deferred("run")
func run() -> void:
	set_meta("match_config", {"map": "island", "players": 4, "nation": 0, "style": "sandbox"})
	change_scene_to_file("res://world.tscn")
	for i in range(40000):   # (loading waits for drawn frames)
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true and current_scene.get("menu") != null:
			w = current_scene
			break
	if w.menu.get("_root") == null: w.menu.setup(w)
	w.start_match("normal"); w.menu.close()
	preload("res://tools/test_kit.gd").quiet(w)
	root.size = Vector2i(1600, 900)
	w.set_physics_process(false); w.ai.set_physics_process(false)
	for i in range(5): await process_frame
	var h: Node = w.hud
	if is_instance_valid(h._guide): h._guide.queue_free(); h._guide = null
	for e in h._dock.entries.duplicate(): h._dock._remove(e)
	for c in h._notices.get_children(): c.free()
	h._recent_notices.clear()
	var list: Array = SAMPLE
	if args.has("file"): list = JSON.parse_string(FileAccess.get_file_as_string(args.file)).raw
	var from := float(args.from)
	list = list.filter(func(r): return float(r[0]) >= from and float(r[0]) < from + float(args.length))
	var shots: Array = Array(str(args.shots).split(",")).map(func(s): return float(s))
	# Nothing is drawn between pictures, which saves minutes without a graphics card. This needs --fixed-fps (undrawn frames are
	# too short to count as time), and must go if a picture is ever to show particles.
	RenderingServer.render_loop_enabled = false
	var clock := 0.0
	var next := 0
	while not shots.is_empty():
		while next < list.size() and float(list[next][0]) - from <= clock:
			h.notice(str(list[next][1]), w.start + Vector3(randf_range(-30, 30), 0, randf_range(-30, 30)) if list[next].size() > 2 and list[next][2] else Vector3.INF)
			next += 1
		await process_frame
		clock += root.get_process_delta_time()
		if clock >= shots[0]:
			for e in h._dock.entries:
				if e.key == str(args.get("open", "")): h._dock._open_card(e, 999.0)
			RenderingServer.render_loop_enabled = true
			for i in range(5): await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://build/messages-%s-%d.png" % [args.name, int(shots[0])])
			shots.pop_front()
			RenderingServer.render_loop_enabled = false
	print("MESSAGES-VIEWS %d messages; icons %s" % [next, h._dock.entries.map(func(e): return "%s×%d" % [e.key, int(e.count)])])
	quit()

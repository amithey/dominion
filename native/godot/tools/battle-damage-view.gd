extends SceneTree
## Films a real fight in a real match: tanks and howitzers shell a street of buildings, and an air strike ends one of
## them. The same seed, place and moments on every run, so two versions of the game can be compared picture by picture.
##   Godot --path native/godot --fixed-fps 12 --resolution 1280x720 [--rendering-driver opengl3] -s res://tools/battle-damage-view.gd -- [out folder]
## Writes <out>/battle-<n>.png (default build/battle).

const MOMENTS := [2.0, 5.0, 9.0, 14.0, 20.0]
const STREET := [["apartments", Vector3(-17, 0, 0)], ["bank", Vector3(4, 0, -3)], ["cityHall", Vector3(27, 0, -5)], ["housing", Vector3(-8, 0, -26)]]

var w: Node

func _initialize() -> void: call_deferred("run")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if not args.is_empty() else "res://build/battle"
	seed(11)
	change_scene_to_file("res://world.tscn")
	for i in range(3000):
		await process_frame
		if current_scene != null and current_scene.get("menu") != null and current_scene.get("nav_ready") == true:
			w = current_scene
			if w.menu.get("_root") == null: w.menu.setup(w)
			break
	w.start_match("easy")
	w.menu._root.hide()
	w.hud.hide()
	preload("res://tools/test_kit.gd").quiet(w)
	w.ai.set_physics_process(false)
	seed(11)
	var at := _field()
	var street := []
	for s in STREET:
		var p: Vector3 = at + s[1]
		p.y = w.height_at(p.x, p.z)
		var b: Dictionary = w.place_building(s[0], p, 1, true)
		if not b.is_empty(): street.append(b)
	w.ai.declare_war(1, true)
	var guns := []
	for i in range(5):
		var p := at + Vector3(-24.0 + i * 11.0, 0, 34.0 + (i % 2) * 5.0)
		var u: Dictionary = w.spawn_unit("tank" if i != 2 else "artillery", p, 0)
		u.heading = PI
		guns.append(u)
	print("STREET %d buildings, %d guns" % [street.size(), guns.size()])
	var cam := Camera3D.new()
	cam.fov = 42
	cam.far = 4000.0
	w.add_child(cam)
	cam.look_at_from_position(at + Vector3(20, 40, 58), at + Vector3(4, 2, 3))
	cam.current = true
	DirAccess.make_dir_recursive_absolute(out)
	for i in range(12): await process_frame
	paused = false
	for i in range(guns.size()):
		w.order_attack([guns[i]], street[[0, 1, 1, 2, 2][i] % street.size()])
	var t0: float = w.game_time
	var struck := false
	var quick := func():   # between the pictures a coarse image will do: minutes less without a graphics card
		root.scaling_3d_scale = 0.12
		w.sun.shadow_enabled = false
	for n in range(MOMENTS.size()):
		quick.call()
		while w.game_time - t0 < MOMENTS[n]:
			paused = false
			await process_frame
			if not struck and w.game_time - t0 > 8.6:
				struck = true   # an aircraft's bomb on the corner of the bank
				preload("res://scripts/firepower.gd").detonate(w, guns[0], "bomb", street[1].root.position + Vector3(3, 5, 4), 260.0)
		cam.current = true
		root.scaling_3d_scale = 1.0
		w.sun.shadow_enabled = true
		await process_frame
		await process_frame
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/battle-%d.png" % [out, n])
		print("FILMED %.1f s, strengths %s" % [w.game_time - t0, str(street.map(func(b): return int(b.hp)))])
	print("BATTLE_VIEW DONE")
	quit()

## Level, open ground near home, wide enough for the street.
func _field() -> Vector3:
	var best: Vector3 = w.start
	var best_score := -INF
	for tries in range(1500):
		var p: Vector3 = w.start + Vector3(randf_range(-240, 240), 0, randf_range(-240, 240))
		var low := INF
		var high := -INF
		var open := 0
		for x in range(-30, 41, 14):
			for z in range(-35, 46, 16):
				var h: float = w.height_at(p.x + x, p.z + z)
				low = minf(low, h)
				high = maxf(high, h)
				if w.open_ground(p + Vector3(x, 0, z)): open += 1
		if low < 2.0: continue
		var gap := INF
		for b in w.buildings:
			if not b.dead: gap = minf(gap, b.root.position.distance_to(p))
		if gap < 50.0: continue
		var score := open - (high - low) * 3.0 - gap * 0.02
		if score > best_score:
			best_score = score
			best = p
	best.y = w.height_at(best.x, best.z)
	return best

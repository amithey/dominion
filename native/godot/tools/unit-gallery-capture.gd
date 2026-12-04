extends SceneTree
## Renders units for a visual review (needs a display: xvfb-run ... --rendering-driver opengl3).
##   -- --units=tank,artillery --out=res://build/gallery
## For each unit: at rest (three-quarter view), on the move, the frame it fires at a target off to its side (so a
## turret is laid across the hull), and its wreck. One PNG per shot: <out>/<unit>-<shot>.png
const DT := 1.0 / 30.0
var w: Node
var out := "res://build/gallery"

func _initialize() -> void: call_deferred("run")

func shot(name: String, focus: Vector3, dist: float, pitch: float, yaw: float) -> void:
	w.cam_focus = focus
	w.cam_dist = dist
	w.cam_dist_target = dist
	w.cam_pitch = pitch
	w.cam_yaw = yaw
	for i in range(3):
		await process_frame
	await RenderingServer.frame_post_draw
	w.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("gallery: ", name)

func run() -> void:
	var units: Array = ["tank", "artillery"]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--units="): units = a.split("=")[1].split(",")
		if a.begins_with("--out="): out = a.split("=")[1]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	var K = preload("res://tools/audit_kit.gd").new(self, "gallery")
	w = await K.boot({"map": "island", "players": 2, "nation": 0}, "easy", true)
	w.set_physics_process(false)
	w.effects.set_physics_process(false)
	w.ai.set_physics_process(false)
	w.hud.visible = false if w.hud is CanvasItem else w.hud.visible
	for c in w.get_children():
		if c is CanvasLayer: c.visible = false
	w.economy.grant_test_resources()
	preload("res://scripts/cheats.gd").everything(w)
	w.diplomacy.declare_war(0, 1)
	var land: Vector3 = w.land_point(w.start + Vector3(80, 0, -60), 60.0)
	var sea = w.water_near(w.start, 320)
	for key in units:
		w.economy.grant_test_resources()
		var at: Vector3 = land
		var u: Dictionary = w.spawn_unit(key, at, 0)
		if u.get("naval", false) and sea != null:   # a ship goes to sea
			w.units.erase(u); u.node.queue_free()
			at = sea
			u = w.spawn_unit(key, at, 0)
		u.heading = 0.0
		if u.get("fly", false): u.air_state = "ready"
		for i in range(20):
			w._physics_process(DT); w.effects._physics_process(DT)
		await shot("%s-rest" % key, u.node.position + Vector3.UP * 1.5, 16.0, 0.32, 0.8)
		# on the move: 40 m ahead
		w.order_move([u], at + Vector3(0, 0, 40))
		for i in range(int(2.5 / DT)):
			w._physics_process(DT); w.effects._physics_process(DT)
		await shot("%s-move" % key, u.node.position + Vector3.UP * 1.5, 18.0, 0.35, 2.2)
		# a target off to its right, at 60% of its reach
		u.target = null
		u.moving = false
		var side: Vector3 = Basis(Vector3.UP, u.heading) * Vector3(-1, 0, 0)
		var tgt_at: Vector3 = u.node.position + side * clampf(float(u.range) * 0.6, 8.0, 60.0)
		tgt_at.y = w.height_at(tgt_at.x, tgt_at.z)
		var tgt: Dictionary = w.spawn_unit("gunboat" if u.get("naval", false) else ("apc" if key != "aaVehicle" else "helicopter"), tgt_at, 1)
		tgt.hp = 1e7
		var s0: int = int(w.shots_fired)
		var t := 0.0
		var flash := false
		while t < 15.0:
			w._physics_process(DT)
			w.effects._physics_process(DT)
			t += DT
			if int(w.shots_fired) > s0:
				# the frame it fires, and the shell a moment later
				await shot("%s-fire" % key, u.node.position + Vector3.UP * 2.0 + side * 3.0, 20.0, 0.45, u.heading + PI * 0.75)
				for i in range(4):
					w._physics_process(DT); w.effects._physics_process(DT)
				await shot("%s-fire2" % key, u.node.position + Vector3.UP * 2.0 + side * 6.0, 26.0, 0.5, u.heading + PI * 0.75)
				flash = true
				break
		if not flash: print("gallery: %s did not fire" % key)
		w.units.erase(tgt); tgt.node.queue_free()
		w.kill(u)
		for i in range(int(3.0 / DT)):
			w._physics_process(DT); w.effects._physics_process(DT)
		await shot("%s-wreck" % key, u.node.position + Vector3.UP, 16.0, 0.4, 0.8)
		for x in w.units.duplicate():
			if x.owner == 0 or x.owner == 1:
				if Vector2(x.node.position.x - at.x, x.node.position.z - at.z).length() < 80.0:
					w.units.erase(x); x.node.queue_free()
	print("GALLERY DONE")
	quit(0)

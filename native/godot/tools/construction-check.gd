extends SceneTree
## Building sites (construction.gd): materials handed back, progress shown, turned buildings saved and restored, the
## press-drag-release placement, defence lines drawn in one stroke, and workers mending a damaged building.
var w: Node
var fails := 0
var checks := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, text: String) -> void:
	checks += 1
	if not ok: fails += 1
	print(("ok " if ok else "FAIL ") + text)

func spot(key: String) -> Vector3:
	for i in range(w.territory.owner_of.size()):
		var p: Vector3 = w.territory.center(i)
		if w.territory.owner_of[i] == 0 and w.site_problem(key, p, 0) == "" and w.SiteClearing.conflicts(w, key, p).trees.is_empty() and w.SiteClearing.conflicts(w, key, p).deposits.is_empty(): return p
	return Vector3.INF

func mouse(at: Vector2, down: bool, button := MOUSE_BUTTON_LEFT) -> void:
	var e := InputEventMouseButton.new()
	e.position = at; e.button_index = button; e.pressed = down
	w._unhandled_input(e)

func materials(b: Dictionary) -> Array:
	var out := []
	for mi in b.model.find_children("*", "MeshInstance3D", true, false):
		out.append(mi.material_override)
		for i in range(mi.mesh.get_surface_count()): out.append(mi.get_surface_override_material(i))
	return out

func run() -> void:
	set_meta("match_config", {"map":"island","players":2,"nation":0,"opening":"light","style":"standard","progression":false,"fog":false})
	change_scene_to_file("res://world.tscn")
	for i in range(40000):
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true and current_scene.get("menu") != null: w = current_scene; break
	if w == null: print("CONSTRUCTION_CHECK FAIL no world"); quit(1); return
	if w.menu._root == null: w.menu.setup(w)
	w.start_match("easy"); w.menu.close(); w.saves.autosave_every = 0
	w.economy.grant_test_resources()
	w.set_process(false); w.set_physics_process(false); w.ai.set_physics_process(false)
	var c = w.construction
	var yard := spot("barracks")
	# Materials: the same as those of a building placed finished.
	var ready: Dictionary = w.place_building("barracks", yard, 0, true)
	var expected := materials(ready)
	w.demolish(ready, true)
	var b: Dictionary = w.place_building("barracks", yard, 0, false, 2)
	check(is_equal_approx(b.model.rotation.y, TAU / 3.0), "a building can be placed turned")
	check(is_equal_approx(b.model.scale.y, 1.0), "an unfinished building is not squashed")
	check(not c.site_of(b).is_empty() and c.site_of(b).swapped.size() > 0, "a new site gets its construction materials")
	var last := -INF
	var rises := true
	for p in [0.1, 0.3, 0.5, 0.7]:
		b.progress = p; c._process(0.1)
		rises = rises and c.site_of(b).cut > last
		last = c.site_of(b).cut
	check(rises, "the walls rise with the work")
	b.progress = 0.4
	c._equip(c.site_of(b))
	var kit: Dictionary = c.site_of(b).kit
	check(kit.scaffold != null and kit.digger != null and kit.yard != null and not kit.plan.is_empty(), "a site has scaffolding, a digger, materials and its plan")
	for t in range(30): c._animate(c.site_of(b), 0.4, 0.3)
	# Save and load.
	var data: Dictionary = JSON.parse_string(JSON.stringify(w.saves.capture()))
	var row: Array = data.buildings.filter(func(s): return s.key == "barracks" and not s.built)
	check(row.size() == 1 and int(row[0].turn) == 2 and is_equal_approx(float(row[0].progress), 0.4), "a save keeps the turn and the progress")
	w.finish_building(b)
	check(materials(b) == expected and c.site_of(b).is_empty(), "a finished building has its own materials back")
	await process_frame
	check(not is_instance_valid(kit.node), "the site's equipment is gone when it is finished")
	# Destroyed half way.
	var lost: Dictionary = w.place_building("bank", spot("bank"), 0, false)
	lost.progress = 0.2; c._process(0.1)
	w.damage(lost, lost.max_hp * 5.0, {"owner": 1, "key": "tank", "dead": true})
	c._process(0.1)
	check(lost.dead and c.site_of(lost).is_empty() and not lost.model.visible, "a young site that is destroyed leaves no wreck of a whole building")
	# Every building goes through the whole of it.
	var broken := []
	var at := spot("bank")
	for key in w.building_defs:
		if not w.is_district(key): continue
		var site: Dictionary = w.place_building(key, at, 0, false)
		site.progress = 0.5; c._process(0.1)
		var s: Dictionary = c.site_of(site)
		if s.is_empty(): broken.append(key); continue
		c._equip(s)
		var shape: Dictionary = c._shape(site)
		if shape.top < 1.0 or shape.top > 40.0: broken.append("%s top %.1f" % [key, shape.top])
		site.progress = 0.99; c._process(0.1); c.finish(site)
		site.built = true; site.dead = true
		w.district_hex.erase(site.hex); w.buildings.erase(site); site.root.queue_free()
	check(broken.is_empty(), "every kind of building can be built this way %s" % [broken])
	# Press, drag, release.
	var place := spot("bank")
	w.cam_focus = place; w.cam_dist = 60; w.cam_dist_target = 60; w.update_camera(1.0)
	w.begin_placement("bank")
	var from: Vector2 = w.camera.unproject_position(place)
	var side := place + Vector3(sin(TAU / 6.0 * 4), 0, cos(TAU / 6.0 * 4)) * 11.0
	side.y = w.height_at(side.x, side.z)
	var before: int = w.buildings.size()
	mouse(from, true)
	check(w.buildings.size() == before and w.place_anchor != Vector2.INF, "pressing holds the site")
	mouse(w.camera.unproject_position(side), false)
	check(w.buildings.size() == before + 1 and int(w.buildings[-1].turn) == 4 and w.placing == "", "dragging turns the building and letting go builds it")
	w.begin_placement("bank")
	mouse(from, true); mouse(from, false, MOUSE_BUTTON_RIGHT); mouse(from, true, MOUSE_BUTTON_RIGHT)
	check(w.placing == "" and w.place_anchor == Vector2.INF, "a right click cancels while holding")
	# A defence line in one stroke.
	var men: Array = w.units.filter(func(u): return u.owner == 0 and not u.dead and not u.vehicle and u.key != "worker")
	for u in w.units: u.selected = false
	for u in men: u.selected = true
	w.order_mode = "line:trench"
	var forts: int = w.fortifications.entries.size()
	mouse(from + Vector2(-150, 90), true)
	c.preview_line(w.def_line_start, w.def_line_start + Vector3(12, 0, 0), "Trench", 20.0, 3.7, 3.8)
	mouse(from + Vector2(150, 90), false)
	check(w.fortifications.entries.size() > forts + 1 and w.order_mode == "" and w.def_line_start == null, "a defence line can be dragged in one stroke")
	# Mending.
	b.hp = b.max_hp * 0.5; b.last_hit = -100.0
	var crew: Array = w.units.filter(func(u): return u.key == "worker" and u.owner == 0 and not u.dead).slice(0, 2)
	check(crew.size() == 2 and c.order_repair(crew, b) == 2, "workers can be sent to a damaged building")
	for u in crew:
		w.place_on_ground(u, b.root.position + Vector3(9, 0, 0)); u.target = null
	c.update_repairs(1.0)
	check(int(b.repair_crew) == 2 and is_equal_approx(c.repair_rate(b), 3.0), "two workers mend three times as fast")
	var hp: float = b.hp
	preload("res://scripts/repairs.gd").update(w, 1.0)
	check(b.hp > hp + b.max_hp * 0.05, "the building regains health at that pace")
	w.order_move([crew[0]], b.root.position + Vector3(60, 0, 0))
	c.update_repairs(1.0)
	check(int(b.repair_crew) == 1, "a new order takes a worker off the job")
	b.hp = b.max_hp
	c.update_repairs(1.0); c._process(0.1)
	check(c.works.is_empty() and crew[1].get("repair_site") == null, "the crew and its scaffolding leave when it is mended")
	print("CONSTRUCTION_CHECK: %d checks, %d failures" % [checks, fails])
	quit(0 if fails == 0 else 1)

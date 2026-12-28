extends RefCounted
## What an aircraft in the air looks like beyond its model: the flame of an afterburner, white threads off the wing tips in a hard
## turn, the thin trail of a big aircraft high up, the dust (or spray) a rotor or a hovering jump jet beats off the ground, the
## navigation lights at night, tyre smoke on the runway, steam off a catapult, and the boom or the hose between a tanker and the
## aircraft taking fuel. Smoke and spray are puffs of shot_fields.gd, so none of it costs a draw call of its own but the flames,
## the lamps and the pipe, which are made only where they are seen.

const Levels := preload("res://scripts/graphics_levels.gd")
const FLAME := Color(0.95, 0.5, 0.62)
const VAPOUR := Color(0.96, 0.97, 1.0)
const DUST := Color(0.62, 0.54, 0.42)
const SPRAY := Color(0.88, 0.93, 0.96)
const SEEN := 420.0        # metres from the camera past which none of it is made
## Two engines side by side (the rest have one, or carry them in pods that show no flame).
## Drones on wheels that do not fold.
const FIXED_GEAR := ["mohajer_6", "orion", "tb2", "bayraktar_tb2", "ch_4b"]
const TWIN := ["f_15ex", "f_15i", "f_15sa", "f_15j", "f_22", "f_a_18", "ea_18g", "kf_21", "su_24", "su_30k", "su_30mki", "su_34", "su_35", "su_57", "su_33", "mig_29", "mig_29k", "su_25_mig_29se",
	"rafale", "typhoon", "eurofighter", "tornado", "jaguar", "j_16", "j_16d", "j_15", "j_20", "j_36", "kaan", "amca", "gcap", "fcas", "scaf", "f_47", "tu_160", "f_5"]
## Ships whose catapults run on steam: a white cloud follows the shuttle. (USA's Ford class and China's Fujian use magnets.)
const STEAM := ["france"]

static var _flame_mesh: QuadMesh
static var _lamp_mesh: Mesh

## One frame of `u`, an aircraft (world._physics_process).
static func update(w: Node, u: Dictionary, delta: float) -> void:
	if w.effects == null or w.effects.shots == null or w.camera == null or not u.node.visible:
		return
	var at: Vector3 = u.node.global_position
	var seen: bool = w.camera.global_position.distance_squared_to(at) < SEEN * SEEN
	if u.key in w.FIXED_WING:
		_gear(w, u, delta)
	_flames(u, seen)
	if not seen:
		return
	_lamps(w, u)
	var state := str(u.get("air_state", "ready"))
	if u.key in w.FIXED_WING:
		var v := float(u.get("air_speed", 0.0))
		var hard := absf(float(u.get("yaw_rate", 0.0))) / maxf(float(w.Flight.class_of(u, true)[0]), 0.01)
		if state in ["ready", "returning"] and u.has("load") and hard > 0.75 and v > float(u.speed) * 0.7 and float(w.Flight.class_of(u, true)[0]) > 0.7:
			_wing_tips(w, u, delta, 0.5 * (hard - 0.5))
		elif state == "ready" and float(u.altitude) >= 30.0 and hard < 0.4 and not Levels.sparse(w):
			_contrail(w, u, delta)
		if float(u.get("hover", 0.0)) > 0.2:
			_downwash(w, u, delta, float(u.hover) * 1.2)
	elif state in ["landing", "takeoff", "settling", "ready"] and float(u.get("rotor_spin", 1.0)) > 0.5:
		_downwash(w, u, delta, 1.0)

## The wheels: folded up into the belly soon after take-off, down again on the approach (a model without a part for them keeps
## them down).
static func _gear(w: Node, u: Dictionary, delta: float) -> void:
	var legs = u.get("gear_nodes")
	if legs == null:
		legs = []
		if not (u.get("airframe") != null and str(u.airframe.type) in FIXED_GEAR):
			for part in u.node.find_children("Gear*", "Node3D", true, false):
				if str(part.name) in ["Gear", "Gear_LOD1"]:
					legs.append(part)
		u.gear_nodes = legs
	if legs.is_empty():
		return
	var state := str(u.get("air_state", "ready"))
	var down := not state in ["ready", "returning", "refuel", "no base"]
	if state == "takeoff":
		down = u.node.global_position.y < maxf(w.height_at(u.node.global_position.x, u.node.global_position.z), float(w.map.seaLevel)) + 4.5
	var now: float = move_toward(float(u.get("gear_down", 1.0 if down else 0.0)), 1.0 if down else 0.0, delta / 1.4)
	if u.has("gear_down") and is_equal_approx(now, float(u.gear_down)):
		return
	u.gear_down = now
	for part in legs:
		if is_instance_valid(part):
			part.visible = now > 0.02
			part.scale.y = maxf(now, 0.02)

static func _tail(u: Dictionary) -> float:
	if not u.has("tail_z"):
		var back := -3.0
		var wide := 3.0
		for m in u.get("shadow_meshes", []):
			if is_instance_valid(m) and m.mesh != null and m.is_inside_tree():
				var box: AABB = ((u.node.global_transform as Transform3D).affine_inverse() * m.global_transform) * m.mesh.get_aabb()
				back = minf(back, box.position.z)
				wide = maxf(wide, box.end.x)
		u.tail_z = back
		u.tip_x = wide
	return u.tail_z

static func _flames(u: Dictionary, seen: bool) -> void:
	var lit := float(u.get("burner", 0.0)) if seen else 0.0
	var held = u.get("flames")
	if held == null:
		if lit < 0.05:
			return
		if _flame_mesh == null:
			_flame_mesh = QuadMesh.new()
			_flame_mesh.size = Vector2.ONE
			var mat := ShaderMaterial.new()
			mat.shader = preload("res://shaders/fx_plume.gdshader")
			mat.set_shader_parameter("colour", FLAME)
			_flame_mesh.material = mat
		held = []
		var twin: bool = u.get("airframe") != null and str(u.airframe.type) in TWIN
		var y := 0.55
		var legs = u.get("gear_nodes")
		if legs != null and not legs.is_empty() and is_instance_valid(legs[0]):   # the wheels hang 0.3 m above the belly; the engines sit half a metre higher
			var up: Transform3D = (u.node.global_transform as Transform3D).affine_inverse() * legs[0].get_parent().global_transform
			y = (up * (legs[0].position + Vector3.UP * 0.5)).y
		for x in ([-0.42, 0.42] if twin else [0.0]):
			var node := MeshInstance3D.new()
			node.mesh = _flame_mesh
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.position = Vector3(x, y, _tail(u) + 0.35)
			node.custom_aabb = AABB(Vector3(-2, -2, -6), Vector3(4, 4, 8))
			u.node.add_child(node)
			held.append(node)
		u.flames = held
	for node in held:
		if is_instance_valid(node):
			node.visible = lit > 0.05
			node.basis = Basis(Vector3.UP, PI) * Basis.from_scale(Vector3.ONE * (1.0 + 2.6 * lit))

static func _wing_tips(w: Node, u: Dictionary, delta: float, k: float) -> void:
	_tail(u)
	for side in [-1.0, 1.0]:
		var tip: Vector3 = u.node.global_transform * Vector3(side * float(u.tip_x) * 0.94, 0.5, -0.6)
		var was: Vector3 = u.get("tip_%d" % int(side), tip)
		u["tip_%d" % int(side)] = tip
		if was.distance_to(tip) < 6.0:
			var state: Dictionary = u.get("tip_state_%d" % int(side), {})
			u["tip_state_%d" % int(side)] = state
			w.effects.shots.trail([1.5, 0.05, 0.3, 0.7, clampf(k, 0.1, 0.4), 0.97], was, tip, delta, state)

static func _contrail(w: Node, u: Dictionary, delta: float) -> void:
	var at: Vector3 = u.node.global_transform * Vector3(0, 0.5, _tail(u) - 1.5)
	var was: Vector3 = u.get("trail_at", at)
	u.trail_at = at
	if was.distance_to(at) < 6.0:
		var state: Dictionary = u.get("trail_state", {})
		u.trail_state = state
		w.effects.shots.trail([3.2, 0.3, 1.5, 5.0, 0.16, 0.98], was, at, delta, state)

## Rotor wash: a ring of dust driven outward along the ground, spray over water.
static func _downwash(w: Node, u: Dictionary, delta: float, k: float) -> void:
	var at: Vector3 = u.node.global_position
	var ground: float = w.height_at(at.x, at.z)
	var sea := float(w.map.seaLevel)
	var wet := ground < sea
	var up := at.y - maxf(ground, sea)
	if up > 9.0 or w.effects.shots.air == null:
		return
	var base = u.get("air_base")
	if base != null and not wet and str(base.get("key", "")) in ["airfield", "helipad", "forwardBase"] and w.AirOperations.distance(at, base.node.position) < 9.0:
		return   # swept concrete
	u.wash_owed = float(u.get("wash_owed", 0.0)) + delta * 60.0 * k * (1.0 - up / 9.0)
	while float(u.wash_owed) >= 1.0:
		u.wash_owed = float(u.wash_owed) - 1.0
		var a := randf() * TAU
		var out := Vector3(cos(a), 0, sin(a))
		var spot: Vector3 = at + out * randf_range(2.0, 3.6)
		spot.y = maxf(w.height_at(spot.x, spot.z), sea) + 0.25
		w.effects.shots.air.puff(spot, out * randf_range(5.0, 9.0) + Vector3.UP * randf_range(0.2, 1.3), SPRAY if wet else DUST,
			{"life": 1.3, "s0": 0.9, "s1": 3.4, "density": 0.13 if wet else 0.15, "drag": 1.9, "rise": 0.35})

## Navigation lights after dark: red to port, green to starboard, white at the tail (+x is the port side).
static func _lamps(w: Node, u: Dictionary) -> void:
	var dark: bool = w.weather != null and float(w.weather.get("night")) > 0.35 and not Levels.sparse(w)
	var lamps = u.get("nav_lamps")
	if lamps == null:
		if not dark:
			return
		_tail(u)
		if _lamp_mesh == null:
			var ball := SphereMesh.new()
			ball.radius = 0.13
			ball.height = 0.26
			ball.radial_segments = 6
			ball.rings = 3
			_lamp_mesh = ball
		lamps = Node3D.new()
		for row in [[Vector3(float(u.tip_x) * 0.94, 0.5, -0.4), Color(1.0, 0.12, 0.08)], [Vector3(-float(u.tip_x) * 0.94, 0.5, -0.4), Color(0.1, 1.0, 0.35)], [Vector3(0, 0.9, float(u.tail_z) * 0.95), Color(1, 1, 1)]]:
			var lamp := MeshInstance3D.new()
			lamp.mesh = _lamp_mesh
			var mat := StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.albedo_color = row[1]
			mat.emission_enabled = true
			mat.emission = row[1]
			mat.emission_energy_multiplier = 4.0
			lamp.material_override = mat
			lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			lamp.position = row[0]
			lamps.add_child(lamp)
		u.node.add_child(lamps)
		u.nav_lamps = lamps
	if is_instance_valid(lamps):
		lamps.visible = dark and not str(u.get("air_state", "")) in ["parked", "field", "standby"]

## Wheels meet the runway (tyre smoke) or the hook a wire.
static func touchdown(w: Node, u: Dictionary, deck: bool) -> void:
	if w.effects == null or w.effects.shots == null or w.effects.shots.air == null:
		return
	var back := Basis(Vector3.UP, float(u.heading)) * Vector3.FORWARD
	for i in range(3 if deck else 7):
		for side in [-0.6, 0.6]:
			w.effects.shots.air.puff(u.node.position + back.cross(Vector3.UP) * side + Vector3.DOWN * 0.3, -back * randf_range(1.0, 4.0) + Vector3.UP * 0.6, Color(0.82, 0.83, 0.85),
				{"life": 1.3, "s0": 0.25, "s1": 1.5, "density": 0.4, "delay": i * 0.03})

## A catapult stroke: steam boils out of the slot behind the aircraft (steam catapults only).
static func catapult(w: Node, u: Dictionary, ship: Dictionary) -> void:
	if w.effects == null or w.effects.shots == null or w.effects.shots.air == null or not str(w.map.nations[int(ship.owner)].get("id", "")) in STEAM:
		return
	w.effects.shots.air.puff(u.node.position + Vector3.DOWN * 0.2, Vector3(randf_range(-0.6, 0.6), 0.7, randf_range(-0.6, 0.6)), Color(0.97, 0.98, 1.0), {"life": 2.0, "s0": 0.3, "s1": 1.9, "density": 0.42})

## The boom or hose from tanker `t` to `u`: made once, hidden when it is not in use.
static func pipe(w: Node, t, u: Dictionary, way: String, connected: bool, out: float) -> void:
	var node = u.get("fuel_pipe")
	if way == "" or t == null or t.dead:
		if node != null and is_instance_valid(node):
			node.queue_free()
		u.erase("fuel_pipe")
		return
	if node == null or not is_instance_valid(node):
		node = MeshInstance3D.new()
		var tube := CylinderMesh.new()
		tube.top_radius = 0.06 if way == "boom" else 0.045
		tube.bottom_radius = 0.1 if way == "boom" else 0.045
		tube.height = 1.0
		tube.radial_segments = 6
		tube.rings = 1
		node.mesh = tube
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.52, 0.54, 0.56) if way == "boom" else Color(0.16, 0.16, 0.17)
		mat.roughness = 0.6
		node.material_override = mat
		node.top_level = true
		t.node.add_child(node)   # (it goes with the tanker)
		u.fuel_pipe = node
	node.visible = u.get("on_pipe", false)
	if not node.visible:
		return
	var frame: Transform3D = t.node.global_transform
	var side: float = (frame.affine_inverse() * u.node.global_position).x
	_tail(t)
	var from: Vector3 = frame * (Vector3(0, 0.45, float(t.tail_z) * 0.62) if way == "boom" else Vector3(signf(side) * float(t.tip_x) * 0.7, 0.55, -1.5))
	var nose: Vector3 = u.node.position + Basis(Vector3.UP, float(u.heading)) * (Vector3(0, 1.0, 1.0) if way == "boom" else Vector3(0.5, 0.8, 3.6))
	var to: Vector3 = nose if connected else from.lerp(nose, 0.55 + 0.3 * out)
	var along := to - from
	var y := along.normalized()
	var x := y.cross(Vector3.UP).normalized()
	node.global_transform = Transform3D(Basis(x, along, x.cross(y)), (from + to) * 0.5)

## Nothing of a removed aircraft is left hanging in the air.
static func clear(u: Dictionary) -> void:
	var node = u.get("fuel_pipe")
	if node != null and is_instance_valid(node):
		node.queue_free()
	u.erase("fuel_pipe")
	for f in u.get("flames", []) if u.get("flames") != null else []:
		if is_instance_valid(f):
			f.visible = false

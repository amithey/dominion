extends SceneTree
## Films what weapons do to a building (scripts/building_wounds.gd, building_fires.gd, blasts.gd) on a small stage of its
## own, without starting a match: a row of buildings is shelled, bombed, set alight and brought down, and photographed at
## fixed moments. Runs in seconds, also without a graphics card:
##   Godot --path native/godot --fixed-fps 30 --resolution 1280x720 [--rendering-driver opengl3] -s res://tools/building-damage-view.gd -- [shot ...]
## Writes build/damage/<shot>-<n>.png. Shots: see SHOTS.

const Fires := preload("res://scripts/building_fires.gd")
const Firepower := preload("res://scripts/firepower.gd")

## shot -> [building model, its strength, [[time, munition, damage, the side it comes from in degrees]...], when to photograph, camera distance]
const SHOTS := {
	"shell": ["apartments", 900.0, [[0.2, "shell", 60.0, 40.0]], [0.27, 0.45, 0.8, 1.6, 4.0], 21.0],
	"shelled": ["cityHall", 1500.0, [[0.1, "shell", 90.0, 40.0], [0.6, "shell", 90.0, 60.0], [1.1, "atgm", 90.0, 20.0], [1.6, "shell", 90.0, 45.0], [2.1, "missile", 130.0, 30.0]], [2.3, 3.0, 9.0], 27.0],
	"house": ["cottage", 500.0, [[0.1, "shell", 70.0, 45.0], [0.8, "shell", 70.0, 30.0], [1.5, "shell_arc", 130.0, 60.0]], [0.3, 1.7, 8.0], 22.0],
	"bomb": ["bank", 1500.0, [[0.2, "bomb", 420.0, 45.0]], [0.3, 0.6, 1.2, 3.0, 9.0], 27.0],
	"burning": ["housing", 900.0, [[0.1, "missile", 200.0, 45.0], [0.8, "rocket_salvo", 200.0, 20.0]], [1.2, 6.0, 12.0], 30.0],
	"collapse": ["apartments", 400.0, [[0.1, "missile", 150.0, 40.0], [0.8, "missile", 400.0, 50.0]], [0.9, 1.3, 1.8, 2.5, 4.0, 12.0], 32.0],
	"block": ["residential", 1200.0, [[0.1, "missile", 260.0, 40.0], [0.8, "missile", 260.0, 60.0], [2.4, "shell", 160.0, 45.0], [3.2, "missile", 160.0, 20.0]], [0.05, 0.5, 1.6, 3.6, 7.0], 34.0],
	"gun": ["", 0.0, [[0.2, "gun", 0.0, 40.0]], [0.27, 0.34, 0.5, 1.0], 20.0],
	"craters": ["", 0.0, [[0.1, "shell_arc", 10.0, 0.0], [0.4, "bomb", 10.0, 0.0], [0.7, "shell", 10.0, 0.0]], [0.5, 0.9, 2.0, 9.0], 22.0],
}

class Stage extends Node3D:
	var buildings := []
	var units := []
	var effects: Node
	var wounds: Node
	var houses: Node
	var towns = null
	var battle_scars: Node
	var fortifications = null
	var sitrep = null
	var logistics = null
	var audio = null
	var sun: DirectionalLight3D
	var quality := "high"
	var game_time := 0.0
	var map := {"seaLevel": -5.0}
	func height_at(_x: float, _z: float) -> float: return 0.0
	func normal_at(_x: float, _z: float) -> Vector3: return Vector3.UP
	func clock() -> int: return 0
	func spent(_k: String, _t: int) -> void: pass
	func hostile(a: int, b: int) -> bool: return a != b
	func effectiveness(_a: Dictionary, _b: Dictionary) -> float: return 1.0
	func disabled(_b: Dictionary) -> bool: return false
	func damage_at(_a, _b, _c, _d := false) -> int: return 0
	func damage(b: Dictionary, amount: float, source: Dictionary) -> void:
		if b.dead: return
		b.hp -= amount
		if b.hp > 0.0:
			if wounds != null: wounds.strike(b, amount, source)
			preload("res://scripts/building_fires.gd").on_damaged(self, b, amount, source)
			return
		b.dead = true
		for aux in ["FireVisual", "DamageVisual", "WoundLips"]:
			if b.root.has_node(aux): b.root.get_node(aux).free()
		effects.blast("shell", b.root.position + Vector3.UP * 2.0, 2.0, {"on_ground": true, "crater": false})
		effects.burn(b.root.position, 40.0)
		if wounds != null: wounds.collapse(b)

var w: Stage
var cam: Camera3D

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	seed(7)
	w = Stage.new()
	root.add_child(w)
	w.logistics = w
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = ProceduralSkyMaterial.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.18
	env.tonemap_white = 12.0
	env.glow_enabled = true
	env.glow_intensity = 0.4
	env.glow_hdr_threshold = 1.35
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.08
	var we := WorldEnvironment.new()
	we.environment = env
	w.add_child(we)
	w.sun = DirectionalLight3D.new()
	w.sun.rotation_degrees = Vector3(-34, -48, 0)
	w.sun.light_color = Color("fff0d6")
	w.sun.light_energy = 1.85
	w.sun.shadow_enabled = true
	w.sun.directional_shadow_max_distance = 140.0
	w.add_child(w.sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(2000, 400)
	ground.mesh = plane
	var soil := StandardMaterial3D.new()
	soil.albedo_texture = load("res://assets/art/materials/grass_dry_albedo.png")
	soil.albedo_color = Color(0.62, 0.66, 0.5)
	soil.uv1_scale = Vector3(500, 100, 1)
	ground.material_override = soil
	w.add_child(ground)
	w.effects = preload("res://scripts/effects.gd").new()
	w.effects.world_ref = w
	w.add_child(w.effects)
	w.effects.debris.world = w
	w.battle_scars = preload("res://scripts/battle_scars.gd").new(w)
	w.add_child(w.battle_scars)
	if w.battle_scars.get("_material") != null:   # (in a match the crater's soil comes from the terrain)
		w.battle_scars._material.set_shader_parameter("soil", load("res://assets/art/materials/dirt_dry_albedo.png"))
	if ResourceLoader.exists("res://scripts/building_wounds.gd"):
		w.wounds = load("res://scripts/building_wounds.gd").new(w)
		w.add_child(w.wounds)
	if ResourceLoader.exists("res://scripts/houses.gd"):
		w.houses = load("res://scripts/houses.gd").new(w)
		w.add_child(w.houses)
	cam = Camera3D.new()
	cam.fov = 45
	w.add_child(cam)
	cam.current = true
	DirAccess.make_dir_recursive_absolute("res://build/damage")
	var shots: Array = Array(OS.get_cmdline_user_args())
	if shots.is_empty(): shots = SHOTS.keys()
	for i in range(shots.size()):
		await film(str(shots[i]), Vector3(i * 90.0, 0, 0))
	print("DAMAGE_VIEW DONE")
	quit()

func film(shot: String, at: Vector3) -> void:
	var def: Array = SHOTS[shot]
	var b := {}
	if def[0] != "":
		var node := Node3D.new()
		node.position = at
		var holder := Node3D.new()
		var made: Node3D = preload("res://scripts/building_models.gd").build_blender(def[0], Color("3a6ea5"))
		made.scale = Vector3.ONE * 0.76
		holder.add_child(made)
		node.add_child(holder)
		w.add_child(node)
		b = {"key": def[0], "owner": 1, "def": {"name": def[0]}, "root": node, "node": node, "model": holder, "footprint": 14.0, "built": true, "dead": false,
			"hp": def[1], "max_hp": def[1], "is_building": true, "repairing": false}
		w.buildings = [b]
	else:
		w.buildings = []
	var focus := at + Vector3.UP * 3.0
	cam.look_at_from_position(focus + Vector3(0.62, 0.62, 0.78).normalized() * float(def[4]), focus)
	for i in range(4): await process_frame
	var t := 0.0
	var events: Array = def[2].duplicate()
	var moments: Array = def[3].duplicate()
	var n := 0
	while not moments.is_empty():
		await process_frame
		t += 1.0 / 30.0
		w.game_time += 1.0 / 30.0
		while not events.is_empty() and t >= float(events[0][0]):
			fire(b, at, events.pop_front())
		if t >= float(moments[0]):
			moments.pop_front()
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://build/damage/%s-%d.png" % [shot, n])
			n += 1
	print("FILMED %s" % shot)

func fire(b: Dictionary, at: Vector3, e: Array) -> void:
	var a := deg_to_rad(float(e[3]))
	var from := at + Vector3(sin(a), 0, cos(a)) * 40.0 + Vector3.UP * 1.8
	var gun := Node3D.new()
	w.add_child(gun)
	gun.global_position = from
	var shooter := {"owner": 0, "node": gun, "key": "tank", "vehicle": true, "dead": false}
	if e[1] == "gun":
		w.effects.muzzle_flash(at + Vector3(0, 2.0, 0), true, Vector3(1, 0.05, -0.3))
		return
	var mark := at + Vector3(randf_range(-5, 5), 0.2, randf_range(-4, 4)) if b.is_empty() else at + Vector3.UP * 2.0
	if not b.is_empty() and w.wounds != null and not e[1] in ["bomb", "shell_arc", "rocket_salvo"]:
		mark = w.wounds.aim(b, from)
	if e[1] == "bomb":
		gun.global_position = at + Vector3(0, 60, 8)
	Firepower.detonate(w, shooter, str(e[1]), mark, float(e[2]))

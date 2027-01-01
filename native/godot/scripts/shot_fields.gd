extends Node3D
## What a shot leaves in the air, drawn by the graphics card alone: glowing streaks (bullets, shells, sparks, ricochets,
## flares) and puffs of smoke and dust (trails, gun smoke, backblast, spurts of earth). Two MultiMeshes hold them all, so
## a battle's fire is two draw calls. Each one is written once, when it is fired (or for a moment still to come: a whole
## burst is laid out at the first shot), and the shaders (fx_streak, fx_puff) work out where it is from the clock.
## The pools are fixed: when one is full, its oldest entry is written over.

const STREAKS := 1536
const PUFFS := 3072
const RIBBONS := 1024            # lengths of trail (fx_ribbon): a third MultiMesh
const SHEET := preload("res://assets/art/fx/fx_puffs_4x4.png")

var clock := 0.0                 # game seconds; stands still while the game is paused
var thin := 1.0                  # the share of the puffs that is drawn (Low draws half)
var streaked := 0                # how many of each were ever thrown (tests)
var puffed := 0
var _streaks: MultiMesh
var _puffs: MultiMesh
var _streak_mat: ShaderMaterial
var _puff_mat: ShaderMaterial
var ribboned := 0
var _ribbons: MultiMesh
var _ribbon_mat: ShaderMaterial
var _next_ribbon := 0
var _next_streak := 0
var _next_puff := 0
var _owed := 0.0
var _step := 0.0

func _ready() -> void:
	_streak_mat = ShaderMaterial.new()
	_streak_mat.shader = preload("res://shaders/fx_streak.gdshader")
	_streak_mat.render_priority = 2
	_puff_mat = ShaderMaterial.new()
	_puff_mat.shader = preload("res://shaders/fx_puff.gdshader")
	_puff_mat.set_shader_parameter("sheet", SHEET)
	_puff_mat.render_priority = 1
	_streaks = _field(STREAKS, _streak_mat)
	_puffs = _field(PUFFS, _puff_mat)
	_ribbon_mat = ShaderMaterial.new()
	_ribbon_mat.shader = preload("res://shaders/fx_ribbon.gdshader")
	_ribbon_mat.set_shader_parameter("noise", preload("res://assets/art/fx/fx_trail_noise.png"))
	_ribbon_mat.render_priority = 1   # over the sea
	_ribbons = _field(RIBBONS, _ribbon_mat, 5)
	clear()

func _field(count: int, mat: Material, cuts := 0) -> MultiMesh:
	var quad := PlaneMesh.new() if cuts > 0 else QuadMesh.new()
	quad.size = Vector2.ONE
	if cuts > 0: quad.subdivide_width = cuts   # (a length of trail bends)
	quad.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = quad
	mm.instance_count = count
	mm.custom_aabb = AABB(Vector3(-6000, -600, -6000), Vector3(12000, 3000, 12000))
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF   # (their "transforms" are not transforms)
	add_child(node)
	return mm

## Everything in the air is gone (a match restored or restarted).
func clear() -> void:
	var gone := Transform3D(Basis(Vector3.ZERO, Vector3(-1000.0, 0.0, 0.0), Vector3.ZERO), Vector3.ZERO)
	for i in range(STREAKS):
		_streaks.set_instance_transform(i, gone)
	for i in range(PUFFS):
		_puffs.set_instance_transform(i, gone)
	for i in range(RIBBONS):
		_ribbons.set_instance_transform(i, Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3(-1000.0, -1000.0, 0.0)))

func advance(delta: float) -> void:
	clock += delta
	_step = delta

## The picture runs smoothly between two steps of the game, one step behind like everything else that moves.
func _process(_delta: float) -> void:
	var behind := 1.0 - clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0) if get_tree().physics_interpolation else 0.0
	var now := clock - _step * behind
	_streak_mat.set_shader_parameter("now", now)
	_puff_mat.set_shader_parameter("now", now)
	_ribbon_mat.set_shader_parameter("now", now)

func set_daylight(light: Vector3) -> void:
	_puff_mat.set_shader_parameter("daylight", light)
	_ribbon_mat.set_shader_parameter("daylight", light)

func set_wind(wind: Vector3) -> void:
	_puff_mat.set_shader_parameter("wind", wind)
	_ribbon_mat.set_shader_parameter("wind", wind)

## Where the sun stands (the way to it).
func set_sun(way: Vector3) -> void:
	_ribbon_mat.set_shader_parameter("sun", way)

func new_ribbon() -> int:
	var i := _next_ribbon
	_next_ribbon = (i + 1) % RIBBONS
	ribboned += 1
	return i

static func _heading(way: Vector3) -> Vector2:
	way = way.normalized()
	return Vector2(fposmod(atan2(way.z, way.x) / TAU, 1.0), asin(clampf(way.y, -1.0, 1.0)) / PI + 0.5)

## Writes length `i` of a trail. e: from, to (its ends), way0, way1 (which way the trail runs there), born0, born1 (on this
## clock), along (metres from its beginning), life, s0 (width at birth), wide0, wide1 (full width), whole0, whole1 (1, or less where it
## thins away), dense, grey.
func ribbon(i: int, e: Dictionary) -> void:
	_ribbons.set_instance_transform(i, Transform3D(Basis(e.from, e.to, Vector3(e.life, e.s0, roundf(float(e.grey) * 100.0) + clampf(e.dense, 0.0, 0.98))), Vector3(e.born0, e.born1, e.along)))
	var a := _heading(e.way0)
	var b := _heading(e.way1)
	_ribbons.set_instance_color(i, Color(a.x, a.y, b.x, b.y))
	_ribbons.set_instance_custom_data(i, Color(e.wide0, e.wide1, e.whole0, e.whole1))

## Something bright thrown from `at` at `vel`. o: life, len, width, gravity, drag, glow, ball, delay, flight (seconds
## until it strikes; its tail runs on into the mark).
func streak(at: Vector3, vel: Vector3, colour: Color, o := {}) -> void:
	var life: float = o.get("life", 0.5)
	var i := _next_streak
	_next_streak = (i + 1) % STREAKS
	streaked += 1
	_streaks.set_instance_transform(i, Transform3D(Basis(vel, Vector3(clock + float(o.get("delay", 0.0)), life, float(o.get("gravity", 0.0))),
		Vector3(float(o.get("len", 2.0)), float(o.get("width", 0.05)), float(o.get("drag", 0.0)))), at))
	_streaks.set_instance_color(i, colour)
	_streaks.set_instance_custom_data(i, Color(1.0 if o.get("ball", false) else 0.0, float(o.get("glow", 2.5)), float(o.get("flight", life)), randf()))

## A bullet or shell from `from` to `to` in `seconds`, under `gravity` (aimed high enough to land on its mark).
func round_to(from: Vector3, to: Vector3, seconds: float, colour: Color, o := {}) -> void:
	var g: float = o.get("gravity", 0.0)
	var vel := (to - from) / seconds + Vector3.UP * 0.5 * g * seconds
	var opts := o.duplicate()
	opts.flight = seconds
	opts.life = seconds + float(o.get("len", 3.0)) / maxf(vel.length(), 1.0)
	streak(from, vel, colour, opts)

## A puff of smoke or dust. o: life, rise, s0, s1 (sizes in metres), drag, heat, density, delay.
func puff(at: Vector3, vel: Vector3, colour: Color, o := {}) -> void:
	if thin < 1.0:
		_owed += thin
		if _owed < 1.0:
			return
		_owed -= 1.0
	var i := _next_puff
	_next_puff = (i + 1) % PUFFS
	puffed += 1
	_puffs.set_instance_transform(i, Transform3D(Basis(vel, Vector3(clock + float(o.get("delay", 0.0)), float(o.get("life", 1.5)) * randf_range(0.85, 1.15), float(o.get("rise", 0.3))),
		Vector3(float(o.get("s0", 0.4)), float(o.get("s1", 1.8)) * randf_range(0.85, 1.15), float(o.get("drag", 3.0)))), at))
	_puffs.set_instance_color(i, colour)
	_puffs.set_instance_custom_data(i, Color(float(randi() % 16), float(o.get("heat", 0.0)), float(o.get("density", 0.6)), randf()))

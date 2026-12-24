extends SceneTree

class Slope extends Node3D:
	var map := {"seaLevel": -2.0}
	func height_at(x: float, _z: float) -> float:
		return 0.5 * x
	func normal_at(_x: float, _z: float) -> Vector3:
		return Vector3(-0.5, 1, 0).normalized()

var failed := false

func check(ok: bool, description: String) -> void:
	print(("ok " if ok else "FAIL ") + description)
	failed = failed or not ok

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var world := Slope.new()
	root.add_child(world)
	var scars := preload("res://scripts/battle_scars.gd").new(world)
	world.add_child(scars)
	scars._rng.seed = 123
	scars.add_crater(Vector3(-8,0,0), 4.0)
	scars.add_crater(Vector3.ZERO, 0.5)
	check(scars._pool.is_empty(), "water and small impacts leave no crater")
	scars.add_crater(Vector3.ZERO, 2.0)
	var scar: MeshInstance3D = scars._pool.front().node
	var vertices: PackedVector3Array = scar.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var conforms := true
	var relief := 0.0
	for p in vertices:
		var rise := p.y - world.height_at(p.x, p.z)
		conforms = conforms and rise >= 0 and rise < 0.8
		relief = maxf(relief, rise)
	check(conforms and relief > 0.20, "raised lip follows the slope")
	scars.update(200.0)
	check(not scar.visible, "old crater expires")
	scars.clear()
	for i in range(scars.MAX_SCARS + 1):
		scars.add_crater(Vector3(2,0,i), 2.0)
	check(scars.get_child_count() == scars.MAX_SCARS and scar.visible, "bounded reuse after clear")

	var debris := preload("res://scripts/debris.gd").new()
	debris.world = world
	world.add_child(debris)
	debris.set_physics_process(false)
	debris._rng.seed = 7
	debris.scatter(Vector3.ZERO, 6, 1, 0.6, Color.WHITE, 0.5, &"armour")
	check(debris.alive() == 6, "a scatter throws as many as it is asked for")
	debris.clear()
	var slots := []
	for response in [debris.SOIL, debris.MASONRY, debris.ARMOUR]:
		slots.append(debris.launch(0, Vector3(0, 0.2, 0), Vector3(12, -1, 0), 0.6, Color.WHITE, {"response": response}))
	debris._physics_process(0.05)
	var normal := world.normal_at(0,0)
	var rebounds := []
	for i in slots:
		var p := debris._pos[i]
		check(p.y >= world.height_at(p.x,p.z), "uphill contact %d" % i)
		rebounds.append(debris._vel[i].dot(normal))
	check(rebounds[2] > rebounds[1] and rebounds[1] > rebounds[0] and rebounds[0] > 0, "metal rebounds farther than masonry and earth")
	var sunk := debris.launch(1, Vector3(-10,-2,0), Vector3.ZERO, 0.5, Color.WHITE)
	for i in 60:
		debris._physics_process(1.0/60)
	check(debris._pos[sunk].y < -2.0, "water absorbs fragments")
	for shape in range(debris.SHAPES.size()):
		for i in range(debris.PER_SHAPE + 5):
			debris.launch(shape, Vector3(9,6,0), Vector3(1, 4, 0), 0.3, Color.WHITE)
	check(debris.alive() == debris.POOL, "bounded fragment pool")
	for i in 450:
		debris._physics_process(1.0/30)
	check(debris.alive() == 0 and debris._fields.all(func(f): return f.visible_instance_count == 0), "sleeping pieces fade and release slots")
	world.free()
	print("IMPACT_GROUND ", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)

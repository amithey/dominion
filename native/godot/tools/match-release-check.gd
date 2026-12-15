extends SceneTree
## A weak reference should die when two mutually selected entities leave the match.
const World := preload("res://scripts/world.gd")
class Fixture extends World:
	func _ready() -> void:
		set_process(false)
		set_physics_process(false)

func _initialize() -> void:
	call_deferred("run")

func unload() -> WeakRef:
	var world := Fixture.new()
	root.add_child(world)
	var marker := RefCounted.new()
	var watch: WeakRef = weakref(marker)
	var a := {"marker":marker}
	var b := {"enemy":a}
	a.enemy = b
	world.units.append(a)
	world.units.append(b)
	world.free()
	return watch

func run() -> void:
	var watch := unload()
	var leaked := watch.get_ref()!=null
	print("MATCH_RELEASE ", "FAIL" if leaked else "PASS")
	quit(int(leaked))

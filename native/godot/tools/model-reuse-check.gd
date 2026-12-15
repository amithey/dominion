extends SceneTree
const People := preload("res://scripts/people.gd")
const Buildings := preload("res://scripts/building_models.gd")
const Art := preload("res://scripts/deposit_art.gd")
class Ground extends Node:
	func height_at(_x: float, _z: float) -> float:
		return 0.

var failures := 0
func check_pair(a: Node3D, b: Node3D) -> void:
	var watch: WeakRef = weakref(a.get_meta("_model_source"))
	if watch.get_ref()!=b.get_meta("_model_source") or a==b:
		failures += 1
	var pos := b.position
	a.position += Vector3.RIGHT
	if b.position!=pos:
		failures += 1
	a.free()
	if watch.get_ref()==null:
		failures += 1
	b.free()

func _initialize() -> void:
	var a := People.build("worker",Color.RED,Color.WHITE,Color.RED)
	var b := People.build("worker",Color.BLUE,Color.WHITE,Color.BLUE)
	if a.find_children("*","AnimationPlayer",true,false)[0]==b.find_children("*","AnimationPlayer",true,false)[0]:
		failures += 1
	var different := false
	var meshes := a.find_children("*","MeshInstance3D",true,false)
	var other := b.find_children("*","MeshInstance3D",true,false)
	for i in meshes.size():
		for s in meshes[i].mesh.get_surface_count():
			if meshes[i].get_active_material(s)!=other[i].get_active_material(s):
				different = true
	if not different:
		failures += 1
	check_pair(a,b)
	check_pair(Buildings.build_blender("apartments_asia"),Buildings.build_blender("apartments_asia"))
	var ground := Ground.new()
	var art := Art.new(ground)
	for i in 38:
		var deposit := art._blender_body("iron",Vector3(i*3,0,0))
		deposit.free()
	if art._deposit_scenes.size()!=1:
		failures += 1
	ground.free()
	print("MODEL REUSE ",failures," failures")
	quit(int(failures>0))

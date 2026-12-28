extends SceneTree
## Compiles shaders from nothing, as a player's first start does, and exits. Empty the shader cache first.
##   Godot --path . --script res://tools/shader-cold.gd -- res://shaders/district.gdshader [more...]

func _initialize() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var camera := Camera3D.new()
	camera.position = Vector3(0, 6, 14)
	camera.rotation_degrees.x = -20
	stage.add_child(camera)
	stage.add_child(DirectionalLight3D.new())
	var x := 0.0
	for path in OS.get_cmdline_user_args():
		var body := MeshInstance3D.new()
		body.mesh = BoxMesh.new()
		var material := ShaderMaterial.new()
		material.shader = load(path)
		body.material_override = material
		body.position.x = x
		x += 1.5
		stage.add_child(body)
	for i in range(30):
		await process_frame
	print("SHADERS COLD OK")
	quit()

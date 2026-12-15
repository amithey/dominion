extends RefCounted
## Local metres. The same trunk curve and frond angles are used at every LOD.
static var cache := {}

static func _triangle(st: SurfaceTool, a: Vector3,b: Vector3,c: Vector3, shade: Color) -> void:
	st.set_color(shade)
	for point in [a,b,c]:
		st.add_vertex(point)

static func _stem(t: float, bend: float) -> Vector3:
	return Vector3(bend*t*t,7.1*t,.22*sin(t*PI))

static func _leaf(t: float, along: Vector3, rise: float, reach: float) -> Vector3:
	return along*reach*t+Vector3.UP*(rise*t-3.3*t*t)

static func parts(variant: int, level: int) -> Array:
	var key := variant*10+level
	if cache.has(key):
		return cache[key]
	var result := []
	var bend := .44 if variant==1 else -1.08
	for wood in [true,false]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_smooth_group(-1)
		if wood:
			var steps: int = [14,6,3][level]
			var sides: int = [7,5,4][level]
			for i in steps:
				var t := float(i)/steps
				var next := float(i+1)/steps
				var bark := Color(.25,.146,.067).lightened(.035 if i%2==0 else 0)
				for j in sides:
					var side := Vector3.RIGHT.rotated(Vector3.UP,TAU*j/sides)
					var edge := Vector3.RIGHT.rotated(Vector3.UP,TAU*(j+1)/sides)
					var r := .29-t*.125
					var a := _stem(t,bend)+side*r
					var b := _stem(t,bend)+edge*r
					var c := _stem(next,bend)+side*(r-.125/steps)
					var d := _stem(next,bend)+edge*(r-.125/steps)
					_triangle(st,a,c,b,bark)
					_triangle(st,b,c,d,bark)
		else:
			var steps: int = [10,5,3][level]
			for j in (15 if level<2 else 11):
				var dir := Vector3.RIGHT.rotated(Vector3.UP,j*2.39996+variant)
				var side := dir.cross(Vector3.UP)
				var rise := 1.36+float(j%5)*1.04
				var length := 3.95-float(j%5)*.32
				var shade := Color(.068,.184,.041).lerp(Color(.29,.42,.093),float(j%5)/5)
				for i in steps:
					var t := float(i)/steps
					var next := float(i+1)/steps
					var a := _stem(1,bend)+_leaf(t,dir,rise,length)
					var b := _stem(1,bend)+_leaf(next,dir,rise,length)
					var width := .49*pow(sin(PI*(t+next)*.5),.65)
					for sign_x in [-1,1]:
						var offset := (side*float(sign_x)+dir*.42-Vector3.UP*.49)*width
						var x := a+offset
						var y := b+offset*(.43 if level==0 else .76)
						_triangle(st,a,b,x,shade)
						_triangle(st,x,b,y,shade)
		st.generate_normals()
		var mesh := st.commit()
		var material := ShaderMaterial.new()
		material.shader = preload("res://shaders/tree_blender.gdshader")
		material.set_shader_parameter("bark",wood)
		mesh.surface_set_material(0,material)
		result.append({"mesh":mesh,"local":Transform3D.IDENTITY,"height":9.2})
	cache[key] = result
	return result

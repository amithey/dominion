extends Node3D
## Decorative grazing groups. Two instanced meshes, no agents or collision.
const CELL := 50.0
var w: Node
var animals: MultiMeshInstance3D
var butterflies: MultiMeshInstance3D
var material := ShaderMaterial.new()
var sphere: Array
var first_deer := Vector3.ZERO
var timer := 0.0

func _init(world: Node) -> void:
	w = world

func _ready() -> void:
	var shape := SphereMesh.new()
	shape.radial_segments = 7
	shape.rings = 4
	sphere = shape.get_mesh_arrays()
	material.shader = preload("res://shaders/fauna.gdshader")
	animals = _batch(false,18)
	butterflies = _batch(true,32)

func _part(st: SurfaceTool, p: Vector3, scale_by: Vector3, colour: Color, tag := 0, tilt := 0.0) -> void:
	var basis := Basis(Vector3.RIGHT,tilt)
	var normals: PackedVector3Array = sphere[Mesh.ARRAY_NORMAL]
	var vertices: PackedVector3Array = sphere[Mesh.ARRAY_VERTEX]
	for i in sphere[Mesh.ARRAY_INDEX]:
		st.set_normal((basis*(normals[i]/scale_by)).normalized())
		st.set_color(colour.srgb_to_linear())
		st.set_uv(Vector2(tag,0))
		st.add_vertex(p+basis*(vertices[i]*scale_by))

func _batch(insect: bool, count: int) -> MultiMeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var coat := Color("ad6335")
	var dark := Color("392719")
	var cream := Color("e6c99e")
	if insect:
		for s in [-1.0,1.0]:
			_part(st,Vector3(.125*s,0,.085),Vector3(.26,.032,.25),Color("f5a72a"),4)
			_part(st,Vector3(.098*s,0,-.065),Vector3(.2,.028,.18),Color("622e19"),4)
	else:
		_part(st,Vector3(0,.99,0),Vector3(.52,.64,1.46),coat)
		_part(st,Vector3(0,.88,-.58),Vector3(.35,.45,.32),cream)
		_part(st,Vector3(0,1.34,.58),Vector3(.295,.88,.34),coat,3,.42)
		_part(st,Vector3(0,1.72,.85),Vector3(.31,.34,.5),coat,3,.31)
		_part(st,Vector3(0,1.62,1.09),Vector3(.19,.15,.18),dark,3)
		for s in [-1.0,1.0]:
			_part(st,Vector3(s*.13,1.77,.945),Vector3(.064,.075,.07),dark,3)
			_part(st,Vector3(s*.13,1.95,.71),Vector3(.13,.33,.1),coat,3,-.5)
			for z in [-1.0,1.0]:
				var side := 1 if s*z>0 else 2
				_part(st,Vector3(s*.155,.72,z*.46),Vector3(.2,.64,.29),coat,side)
				_part(st,Vector3(s*.155,.32,z*.46),Vector3(.094,.68,.093),dark,side)
		_part(st,Vector3(0,1.19,-.73),Vector3(.12,.15,.24),cream)
	var node := MultiMeshInstance3D.new()
	# Camera-local batches are populated from _process, including when paused.
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = st.commit()
	mm.instance_count = count
	mm.visible_instance_count = 0
	node.multimesh = mm
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if insect else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(node)
	return node

func _open(p: Vector3) -> bool:
	if p.y < w.map.seaLevel+1.25 or w.normal_at(p.x,p.z).y<.94 or w.track_at(p.x,p.z)>.24:
		return false
	if w.fog!=null and not w.fog.watches(p):
		return false
	if w.district_hex.has(w.logistics.world_hex(p)):
		return false
	for spot in w.building_spots:
		if Vector2(p.x-spot.x,p.z-spot.z).length_squared()<pow(spot.y+2.,2.):
			return false
	return true

func _process(delta: float) -> void:
	visible = w.wildlife_enabled and w.cam_dist<141 and not preload("res://scripts/graphics_levels.gd").sparse(w) and w.weather.state.x<.69 and w.weather.state.z<.4
	if not visible:
		return
	timer -= delta/maxf(.0001,Engine.time_scale)
	if timer>0:
		return
	timer = .066
	var t: float = w.game_time
	material.set_shader_parameter("clock_s",t)
	var centre: Vector3 = w.cam_focus
	var base := Vector2i(floori(centre.x/CELL),floori(centre.z/CELL))
	var deer := 0
	var flies := 0
	for x in range(base.x-2,base.x+3):
		for z in range(base.y-2,base.y+3):
			var n := posmod(hash(Vector2i(x,z)),1000)
			var seed_angle := float(n)*.011
			var home := Vector3((x+.5)*CELL,0,(z+.5)*CELL)+Vector3(cos(seed_angle),0,sin(seed_angle))*14
			if absf(home.x)>w.map.mapSize*.49 or absf(home.z)>w.map.mapSize*.49:
				continue
			var distance := Vector2(home.x-centre.x,home.z-centre.z).length()
			if distance>86:
				continue
			home.y = w.height_at(home.x,home.z)
			if not _open(home):
				continue
			if n%3==0 and w.climate.x<.8:
				for i in 3:
					var a := seed_angle+t*.085+float(i)*1.3
					var pos := home+Vector3(cos(a),0,sin(a))*5.0
					pos.y = w.height_at(pos.x,pos.z)
					if deer>=animals.multimesh.instance_count or not _open(pos):
						continue
					var size := (1.05 if i==0 else .83)*(1.-smoothstep(70,86,distance))
					var xf := Transform3D(Basis(Vector3.UP,-a).scaled(Vector3.ONE*size),pos)
					animals.multimesh.set_instance_transform(deer,xf)
					animals.multimesh.set_instance_custom_data(deer,Color(seed_angle+i*2,1,0,1))
					if deer==0:
						first_deer = pos
					deer += 1
			elif distance<47 and w.weather.night<.3 and w.weather.state.y<.1:
				for i in 5:
					if flies>=butterflies.multimesh.instance_count:
						break
					var a := seed_angle+t*.61+i*1.4
					var p := home+Vector3(cos(a),0,sin(a*.84))*3.0
					p.y = w.height_at(p.x,p.z)+1.03+sin(a*3)*.43
					if not _open(p):
						continue
					butterflies.multimesh.set_instance_transform(flies,Transform3D(Basis(Vector3.UP,-a),p))
					butterflies.multimesh.set_instance_custom_data(flies,Color(a,0,0,1))
					flies+=1
	animals.multimesh.visible_instance_count = deer
	butterflies.multimesh.visible_instance_count = flies

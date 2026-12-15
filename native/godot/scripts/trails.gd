extends Node
## A local, cosmetic wheel mask. No paths or hidden unit IDs enter saves.
const SIZE := 256
const LIFE := 15.0
var w: Node
var mask := Image.create(SIZE,SIZE,false,Image.FORMAT_R8)
var tex := ImageTexture.create_from_image(mask)
var surfaces: Array = []
var stamps: Array[Vector4] = []
var last := {}
var tick := -1.0

func _init(world: Node) -> void:
	w = world

func _ready() -> void:
	surfaces = [w.terrain_node.material_override,preload("res://scripts/foliage_cards.gd").material("grass")]
	for mat in surfaces:
		mat.set_shader_parameter("rut_tex",tex)
	clear()

func clear() -> void:
	stamps.clear()
	last.clear()
	tick = -1.0
	for mat in surfaces:
		mat.set_shader_parameter("rut_origin",Vector2(100000,100000))

func _process(_dt: float) -> void:
	var now: float = w.game_time
	if w.cam_dist>135 or w.quality=="low" or now<tick:
		if tick>=0:
			clear()
		return
	if now-tick<.18:
		return
	tick = now
	var origin := Vector2(w.cam_focus.x,w.cam_focus.z).floor()-Vector2.ONE*64
	var active := {}
	for u in w.units:
		if active.size()>=36:
			break
		if not u.vehicle or not u.moving or u.get("fly",false) or not u.key in w.VEHICLES or not w.audio.scene_mix.audible(u):
			continue
		var p: Vector3 = u.node.position
		var pos := Vector2(p.x,p.z)
		if pos.distance_squared_to(origin+Vector2.ONE*64)>3600 or p.y<w.map.seaLevel+.3:
			continue
		var id: int = u.node.get_instance_id()
		active[id] = pos
		if not last.has(id):
			continue
		var start: Vector2 = last[id]
		var step := pos-start
		if step.length_squared()<.001 or step.length_squared()>100:
			continue
		var n := ceili(step.length()*2)
		for i in n:
			var point := start+step*float(i)/n
			stamps.append(Vector4(point.x,point.y,step.angle(),now))
	last = active
	if stamps.is_empty():
		return
	while stamps.size()>800 or (not stamps.is_empty() and stamps[0].w<=now-LIFE):
		stamps.pop_front()
	if stamps.is_empty():
		clear()
		return
	mask.fill(Color.BLACK)
	for stamp in stamps:
		var pt := Vector2(stamp.x,stamp.y)
		if w.fog!=null and not w.fog.watches(Vector3(pt.x,0,pt.y)):
			continue
		var offset := Vector2.from_angle(stamp.z).orthogonal()*.98
		var colour := Color(1.-(now-stamp.w)/LIFE,0,0)
		for sign_value in [-1,1]:
			var pixel := Vector2i((pt-origin+offset*sign_value)*2.)
			if pixel.x>0 and pixel.y>0 and pixel.x<SIZE and pixel.y<SIZE:
				mask.fill_rect(Rect2i(pixel-Vector2i.ONE,Vector2i(2,2)),colour)
	tex.update(mask)
	for mat in surfaces:
		mat.set_shader_parameter("rut_origin",origin)

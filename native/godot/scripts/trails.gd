extends Node
## What the war leaves on the ground: ruts under tracks and tyres and the footprints of men, kept for minutes and drawn into the
## terrain and the grass by their shaders (rut_tex). Cosmetic: nothing here enters saves, and only movement the player can see
## leaves a mark. The land is kept in 32 m tiles, made when something drives there; the 160 m round the camera are laid out on one
## texture whenever they change.
const PX := 4                       # texels per metre
const TILE := 32                    # metres
const TILE_PX := TILE * PX
const ACROSS := 5                   # tiles along a side of the drawn window
const SPAN := TILE * ACROSS
const MAX_TILES := 220              # about 3.6 MB; the oldest go first
const AGE_STEP := 9.0               # every tile fades a little this often, seconds
const AGE_KEEP := 0.94
const AGE_LIFE := 44                # fadings until a tile no longer driven over is dropped (about six and a half minutes)
const TICK := 0.18
const BUDGET := 70                  # units drawn in one tick; the rest catch up in the next, their line unbroken
var w: Node
var tiles := {}                     # Vector2i -> {"img", "ages", "aged"}
var window := Image.create(TILE_PX * ACROSS, TILE_PX * ACROSS, false, Image.FORMAT_R8)
var tex := ImageTexture.create_from_image(window)
var surfaces: Array = []
var last := {}                      # unit node id -> [last drawn point, metres walked or driven, tick last seen]
var tick := -1.0
var turn := 0
var beat := 0
var corner := Vector2i(1 << 20, 0)  # the tile at the window's corner; far away: nothing drawn yet
var dirty := false
var _blank := Image.create(TILE_PX, TILE_PX, false, Image.FORMAT_R8)

func _init(world: Node) -> void:
	w = world

func _ready() -> void:
	surfaces = [w.terrain_node.material_override, preload("res://scripts/foliage_cards.gd").material("grass")]
	for mat in surfaces:
		mat.set_shader_parameter("rut_tex", tex)
	clear()

func clear() -> void:
	tiles.clear()
	last.clear()
	tick = -1.0
	_hide()

func _hide() -> void:
	corner = Vector2i(1 << 20, 0)
	for mat in surfaces:
		mat.set_shader_parameter("rut_origin", Vector2(100000, 100000))

func _process(_dt: float) -> void:
	var now: float = w.game_time
	if preload("res://scripts/graphics_levels.gd").sparse(w) or now < tick:
		if tick >= 0.0:
			clear()
		return
	if now - tick < TICK:
		return
	tick = now
	beat += 1
	_mark_units()
	_age(now)
	_show()

## Half the distance between the two tracks (or wheels), and how wide each is, from the model itself.
static func gauge(u: Dictionary) -> Vector2:
	if u.has("rut_gauge"):
		return u.rut_gauge
	var half := 0.98
	var axles: Array = u.get("axles", [])
	if not axles.is_empty() and u.node.is_inside_tree():
		half = clampf(absf((u.node.global_transform.affine_inverse() * axles[0].node.global_position).x), 0.6, 2.2)
	u.rut_gauge = Vector2(half, 0.75 if not u.get("tracks", []).is_empty() else 0.45)
	return u.rut_gauge

func _mark_units() -> void:
	var units: Array = w.units
	var total := units.size()
	var drawn := 0
	for k in range(total):
		if drawn >= BUDGET:
			turn = (turn + k) % total
			break
		var u: Dictionary = units[(turn + k) % total]
		if u.dead or not u.moving or u.get("fly", false) or u.get("naval", false):
			continue
		var p: Vector3 = u.node.position
		var id: int = u.node.get_instance_id()
		if p.y < w.map.seaLevel + 0.3 or (w.fog != null and not w.fog.watches(p)):
			last.erase(id)   # out of sight or fording: the trail starts again where it is seen next
			continue
		var at := Vector2(p.x, p.z)
		if not last.has(id):
			last[id] = [at, 0.0, beat]
			continue
		var entry: Array = last[id]
		var step: Vector2 = at - entry[0]
		var length := step.length()
		entry[2] = beat
		if length < 0.3:
			continue
		if length < 14.0:   # a longer jump is a transport or a loaded game, not a drive
			if u.vehicle:
				_rut(entry[0], step, length, entry[1], gauge(u))
			else:
				_steps(entry[0], step, length, entry[1])
			drawn += 1
		entry[0] = at
		entry[1] = float(entry[1]) + length
	if beat % 64 == 0:
		for id in last.keys():
			if beat - int(last[id][2]) > 600:
				last.erase(id)

func _rut(from: Vector2, step: Vector2, length: float, travelled: float, size: Vector2) -> void:
	var dir := step / length
	var side := dir.orthogonal()
	var px := maxi(1, roundi(size.y * PX))
	var n := ceili(length * PX)
	for i in range(n):
		var d := length * float(i) / n
		var cleat := 1.0 if fmod(travelled + d, 0.75) < 0.4 else 0.8   # the pads bite, the gaps between them less
		var c := from + dir * d
		_stamp(c + side * size.x, px, cleat)
		_stamp(c - side * size.x, px, cleat)

func _steps(from: Vector2, step: Vector2, length: float, travelled: float) -> void:
	var dir := step / length
	var side := dir.orthogonal() * 0.17
	var stride := 0.95
	var d := stride - fmod(travelled, stride)
	while d < length:
		var foot := 1.0 if int((travelled + d) / stride + 0.5) % 2 == 0 else -1.0
		_stamp(from + dir * d + side * foot, 1, 0.42)
		d += stride

func _stamp(at: Vector2, px: int, value: float) -> void:
	var cell := Vector2i((at / TILE).floor())
	var local := Vector2i(((at - Vector2(cell * TILE)) * PX).floor()) - Vector2i.ONE * (px / 2)
	_fill(cell, local, px, value)
	# A mark across a tile's edge belongs to its neighbours too.
	var over := Vector2i(-1 if local.x < 0 else (1 if local.x + px > TILE_PX else 0), -1 if local.y < 0 else (1 if local.y + px > TILE_PX else 0))
	if over.x != 0:
		_fill(cell + Vector2i(over.x, 0), local - Vector2i(over.x * TILE_PX, 0), px, value)
	if over.y != 0:
		_fill(cell + Vector2i(0, over.y), local - Vector2i(0, over.y * TILE_PX), px, value)

func _fill(cell: Vector2i, local: Vector2i, px: int, value: float) -> void:
	var t = tiles.get(cell)
	if t == null:
		if tiles.size() >= MAX_TILES:
			var oldest = null
			for key in tiles:
				if oldest == null or tiles[key].ages > tiles[oldest].ages:
					oldest = key
			tiles.erase(oldest)
		t = {"img": Image.create(TILE_PX, TILE_PX, false, Image.FORMAT_R8), "ages": 0, "aged": tick}
		tiles[cell] = t
	if value < 0.5:
		# A footprint does not rub out a tank's rut.
		if Rect2i(0, 0, TILE_PX, TILE_PX).has_point(local) and t.img.get_pixelv(local).r < value:
			t.img.set_pixelv(local, Color(value, 0, 0))
	else:
		t.img.fill_rect(Rect2i(local, Vector2i(px, px)), Color(value, 0, 0))
	t.ages = 0
	dirty = true

## One tile a tick grows a little fainter, so the wear of time costs next to nothing.
func _age(now: float) -> void:
	for cell in tiles:
		var t: Dictionary = tiles[cell]
		if now - float(t.aged) < AGE_STEP:
			continue
		t.aged = now
		t.ages += 1
		if t.ages > AGE_LIFE:
			tiles.erase(cell)
		else:
			t.img.adjust_bcs(AGE_KEEP, 1.0, 1.0)
		dirty = true
		return

func _show() -> void:
	if w.cam_dist > 210.0:
		if corner.x < (1 << 20):
			_hide()   # too high to see a rut
		return
	var middle := Vector2i((Vector2(w.cam_focus.x, w.cam_focus.z) / TILE).floor())
	var want := middle - Vector2i.ONE * (ACROSS / 2)
	if want == corner and not dirty:
		return
	corner = want
	dirty = false
	for y in range(ACROSS):
		for x in range(ACROSS):
			var t = tiles.get(corner + Vector2i(x, y))
			window.blit_rect(t.img if t != null else _blank, Rect2i(0, 0, TILE_PX, TILE_PX), Vector2i(x, y) * TILE_PX)
	tex.update(window)
	for mat in surfaces:
		mat.set_shader_parameter("rut_origin", Vector2(corner * TILE))

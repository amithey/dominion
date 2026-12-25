extends Node
## The houses of a block, one by one. A block of homes is a dozen houses round a yard (tools/models/blender/build_homes.py),
## and a town is lost and rebuilt house by house:
##
##   falling    as a block loses strength its houses come down one after another, the one that was hit most first, each in
##              its own dust, to a stump over its own heap of rubble. The rest stand on, and only their people have homes
##              (`share`: economy.gd counts the block's homes by it). A block that is destroyed comes down whole, as ever.
##   mending    repairs raise the fallen houses again, the last to fall first: the rubble is cleared, scaffolding goes up
##              round that one house, and its walls rise in bare work inside it.
##   residents  in a town at peace the people mend their own block, slowly and for nothing.
##
## Which houses are down is kept in b.fallen (ids, in the order they fell) and saved; how far the last of them has been
## raised follows from the block's strength alone, so whoever repairs or damages a building needs to know nothing of this.
## The cut itself is made by shaders/house.gdshaderinc in the building's wounded skin (building_wounds.gd).

const BModels := preload("res://scripts/building_models.gd")
const Debris := preload("res://scripts/debris.gd")
const COUNT := 32              # as many houses as a block can have, and the shaders take (house 0: the ground they share)
const FIRST := 0.84            # the first house falls when the block is down to this share of its strength,
const LAST := 0.08             # and the last that can fall at this one
const MOST := 0.8              # share of the houses that fall before the block itself is destroyed
const WHOLE := 0.985           # strength at which the first house to fall stands again
const FALL := 1.5              # seconds a house takes to come down
const PEACE := 60.0            # seconds without a hit before the people start mending their homes
const MEND := 0.0011           # share of its strength a block's own people give back in a second

var w: Node
var rng := RandomNumberGenerator.new()    # its own dice: which way the dust blows must not change the war
var _falling: Array[Dictionary] = []      # {b, id, t, wait, from, to}
var _turn := 0
var _slow := 0.0

func _init(world: Node = null) -> void:
	w = world
	name = "Houses"
	rng.seed = 20261225

# ---------------------------------------------------------------- the houses

## The houses of a building as its model names them: {id, at (their foot, in the root's space), h, w, d, yaw, order}.
static func of(b: Dictionary) -> Array:
	if b.has("_houses"):
		return b._houses
	var out := []
	if is_instance_valid(b.get("model")) and is_instance_valid(b.get("root")):
		out = read(b.model, b.root)
	b._houses = out
	return out

## The houses of a model, placed in the space of `root` (the model's own when it is the model).
static func read(model: Node3D, root: Node3D) -> Array:
	var out := []
	for node in model.find_children("House_*", "Node3D", true, false):
		var words := str(node.name).split("_")
		if words.size() < 6 or words[1].to_int() < 1 or words[1].to_int() >= COUNT:
			continue
		var xf: Transform3D = BModels._local_transform(node, root)
		var size := xf.basis.get_scale()
		var ahead: Vector3 = xf.basis * (Basis(Vector3.UP, deg_to_rad(words[5].to_float())) * Vector3.BACK)
		out.append({"id": words[1].to_int(), "at": xf.origin, "h": words[2].to_float() * 0.01 * size.y, "w": words[3].to_float() * 0.01 * size.x,
			"d": words[4].to_float() * 0.01 * size.x, "yaw": atan2(ahead.x, ahead.z)})
	return out

## The house nearest to a point in the root's space, or {}. `within`: only when the point is in or against it.
static func at(b: Dictionary, here: Vector3, within := false) -> Dictionary:
	var best := {}
	var nearest := INF
	for h in of(b):
		var p := (here - Vector3(h.at)).rotated(Vector3.UP, -float(h.yaw))
		var off := maxf(absf(p.x) - float(h.w) * 0.5, absf(p.z) - float(h.d) * 0.5)
		if off < nearest:
			nearest = off
			best = h
	return best if not within or nearest < 0.9 else {}

## Share of the block's houses that can be lived in (1 for a building that is not made of houses).
static func share(b: Dictionary) -> float:
	var down: int = b.get("fallen", []).size()
	return 1.0 if down == 0 else 1.0 - float(down) / maxf(of(b).size(), 1.0)

static func broken(b: Dictionary) -> bool:
	return not b.get("fallen", []).is_empty()

## Is `here` (the root's space) in the part of a fallen house that is no longer there?
static func gone(b: Dictionary, here: Vector3) -> bool:
	if not broken(b):
		return false
	var h := at(b, here, true)
	if h.is_empty() or not b.has("_cuts"):
		return false
	var cut: float = absf(b._cuts[h.id])
	return cut > 0.0 and here.y > cut

## The strength at which the `j`-th house (from 1) of a block of `n` falls; it stands again at that of the one before.
static func threshold(j: int, n: int) -> float:
	var most := most_of(n)
	return WHOLE if j < 1 else lerpf(FIRST, LAST, float(j - 1) / maxf(most - 1, 1.0))

static func most_of(n: int) -> int:
	return maxi(1, floori(n * MOST)) if n > 1 else 0

static func due(b: Dictionary) -> int:
	var n := of(b).size()
	var strength := float(b.hp) / maxf(float(b.max_hp), 1.0)
	var j := 0
	while j < most_of(n) and strength < threshold(j + 1, n):
		j += 1
	return j

# ---------------------------------------------------------------- hits, falls and repairs

## The block was struck at `here` (the root's space): the house there has that much less to stand on.
func struck(b: Dictionary, here: Vector3, amount: float) -> void:
	var h := at(b, here)
	if not h.is_empty():
		h.harm = float(h.get("harm", 0.0)) + amount

## Brings a block's houses in line with its strength. `quiet`: without the show (a loaded game).
func settle(b: Dictionary, quiet := false) -> void:
	if b.get("dead", false) or not b.get("built", false) or of(b).size() < 2:
		return
	b._houses_hp = b.hp
	var want := due(b)
	var down: Array = b.get_or_add("fallen", [])
	var wait := 0.0
	while down.size() < want:
		var h := _weakest(b, down)
		if h.is_empty():
			break
		down.append(h.id)
		_bring_down(b, h, wait, quiet)
		wait += rng.randf_range(0.25, 0.9)
	_raise(b, down, quiet)

func _weakest(b: Dictionary, down: Array) -> Dictionary:
	var best := {}
	var most := -1.0
	for h in of(b):
		if h.id in down:
			continue
		var harm := float(h.get("harm", 0.0)) + fposmod(float(h.id) * 0.618 + b.root.position.x * 0.13 + b.root.position.z * 0.07, 1.0) * 0.01
		# A house beside a gap has lost its party wall.
		for other in of(b):
			if other.id in down and Vector3(other.at).distance_to(h.at) < 5.0:
				harm += float(b.max_hp) * 0.012
		if harm > most:
			most = harm
			best = h
	return best

func _stump(h: Dictionary) -> float:
	return clampf(float(h.h) * 0.17, 0.7, 2.2)

func _bring_down(b: Dictionary, h: Dictionary, wait: float, quiet: bool) -> void:
	var cuts := _cuts(b)
	_strike_kit(b, h)
	h.harm = 0.0
	if quiet:
		cuts[h.id] = _stump(h)
		_heap(b, h, 1.0)
		_show(b, true)
		return
	cuts[h.id] = float(h.h) + 2.5
	_heap(b, h, 0.02)
	_falling.append({"b": b, "h": h, "t": 0.0, "wait": wait, "from": float(h.h) + 0.5, "to": _stump(h), "owed": 0.0, "dust": 0.0})
	_show(b, true)

## The last house to fall is the first to be raised, as the block's strength comes back; whole houses leave the list.
func _raise(b: Dictionary, down: Array, quiet := false) -> void:
	var n := of(b).size()
	var strength := float(b.hp) / maxf(float(b.max_hp), 1.0)
	var changed := false
	while not down.is_empty():
		var j := down.size()
		var h := _house(b, down[-1])
		if h.is_empty():
			down.pop_back()
			continue
		if _falling.any(func(f): return is_same(f.b, b) and f.h.id == h.id):
			break
		var done := clampf(inverse_lerp(threshold(j, n), threshold(j - 1, n), strength), 0.0, 1.0)
		if done >= 1.0:
			down.pop_back()
			_cuts(b)[h.id] = 0.0
			_strike_kit(b, h)
			var heap: Node = b.root.get_node_or_null("HouseHeap%d" % h.id)
			if heap != null:
				b.root.remove_child(heap)
				heap.queue_free()
			b.wounds = b.get("wounds", []).filter(func(x): return at(b, x.at).get("id", -1) != h.id)     # (new walls)
			if not quiet and w.get("effects") != null and b.root.is_visible_in_tree():
				w.effects.collapse_dust(b.root.to_global(h.at), 1.2, Color(0.62, 0.57, 0.50), 1.0)
			changed = true
			continue
		var cut := _stump(h)
		if done > 0.04:                # the rubble is cleared first, and the walls rise from the ground
			cut = -lerpf(0.4, float(h.h) + 0.6, clampf(inverse_lerp(0.12, 0.96, done), 0.0, 1.0))
			_put_kit(b, h, -cut)
			_heap(b, h, 1.0 - smoothstep(0.03, 0.2, done))
		if absf(_cuts(b)[h.id] - cut) > 0.03:
			_cuts(b)[h.id] = cut
			changed = true
		break
	if changed:
		_show(b, true)

func _house(b: Dictionary, id: int) -> Dictionary:
	for h in of(b):
		if h.id == id:
			return h
	return {}

## The heights the block's houses are cut off at, by id, in metres over the building's foot: 0 stands whole, over 0 a ruin,
## under 0 new walls that have come that far.
func _cuts(b: Dictionary) -> PackedFloat32Array:
	if not b.has("_cuts"):
		var cuts := PackedFloat32Array()
		cuts.resize(COUNT)
		b._cuts = cuts
	return b._cuts

func _show(b: Dictionary, dress := false) -> void:
	if w.get("wounds") == null:
		return
	if dress:
		for wound in b.get("wounds", []):
			wound.erase("lip")                 # (is there still a wall round the hole?)
		w.wounds.refresh(b)
		if b.has("holder") and w.get("towns") != null: w.towns.blocks.show(b)      # (its sheets hung from that house too)
	else:
		w.wounds.tell_houses(b)
	for m in b.get_or_add("_smokes", b.root.find_children("SmokeHome*", "Marker3D", true, false)):
		if is_instance_valid(m):               # a fallen house has no hearth
			m.set_meta("cold", gone(b, BModels._local_transform(m, b.root).origin - Vector3.UP * 0.8))

# ---------------------------------------------------------------- rubble and scaffolding

func _heap(b: Dictionary, h: Dictionary, full: float) -> void:
	var node: MeshInstance3D = b.root.get_node_or_null("HouseHeap%d" % h.id)
	if node == null:
		node = MeshInstance3D.new()
		node.name = "HouseHeap%d" % h.id
		node.mesh = Debris.piece("heap_a" if int(h.id) % 2 == 0 else "heap_b")
		node.material_override = w.wounds._lip_material("masonry" if int(h.id) % 3 != 0 else "brick")
		node.position = Vector3(h.at) + Vector3.UP * 0.05
		node.rotation.y = float(h.yaw)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		b.root.add_child(node)
	full = maxf(full, 0.02)
	node.scale = Vector3(float(h.w) * 0.62, clampf(float(h.h) * 0.24, 0.9, 2.6) * full, float(h.d) * 0.66)

func _put_kit(b: Dictionary, h: Dictionary, level: float) -> void:
	if w.get("construction") == null:
		return
	var kits: Dictionary = b.get_or_add("_house_kits", {})
	if not kits.has(h.id) or not is_instance_valid(kits[h.id]):
		kits[h.id] = w.construction.house_scaffold(b, int(h.id))
	if kits[h.id] != null:
		w.construction.raise_scaffold(kits[h.id], b, level)

func _strike_kit(b: Dictionary, h: Dictionary) -> void:
	var kits: Dictionary = b.get("_house_kits", {})
	if kits.has(h.id):
		if is_instance_valid(kits[h.id]): kits[h.id].queue_free()
		kits.erase(h.id)

## The whole block is gone: what stood on the site of single houses goes with it (building_wounds.collapse).
func razed(b: Dictionary) -> void:
	for i in range(_falling.size() - 1, -1, -1):
		if is_same(_falling[i].b, b): _falling.remove_at(i)
	for h in of(b): _strike_kit(b, h)

# ---------------------------------------------------------------- time

func _physics_process(delta: float) -> void:
	step(delta)

func step(delta: float) -> void:
	for i in range(_falling.size() - 1, -1, -1):
		if _come_down(_falling[i], delta):
			var b: Dictionary = _falling[i].b
			_falling.remove_at(i)
			if is_instance_valid(b.root) and not b.dead: _show(b, true)
	# A few buildings at a time: whose strength has changed, by whatever means?
	var all: Array = w.buildings
	for i in range(mini(all.size(), 1 + all.size() / 15)):
		_turn = (_turn + 1) % all.size()
		var b: Dictionary = all[_turn]
		if not b.dead and b.built and b.get("_houses_hp", b.max_hp) != b.hp and is_instance_valid(b.root):
			settle(b)
			b._houses_hp = b.hp
	_slow += delta
	if _slow >= 1.0:
		_residents(_slow)
		_slow = 0.0

func _come_down(f: Dictionary, delta: float) -> bool:
	var b: Dictionary = f.b
	if not is_instance_valid(b.root) or b.dead:
		return true
	if f.wait > 0.0:
		f.wait -= delta
		return false
	f.t += delta
	var k: float = minf(f.t / FALL, 1.0)
	var cut: float = lerpf(f.from, f.to, k * k * (3.0 - 2.0 * k) * k)
	_cuts(b)[f.h.id] = cut
	_show(b)
	_heap(b, f.h, smoothstep(0.35, 1.0, k))
	if w.get("effects") == null or not b.root.is_visible_in_tree():
		return k >= 1.0
	var foot: Vector3 = b.root.to_global(f.h.at)
	var turn: float = b.root.global_rotation.y + float(f.h.yaw)
	f.owed += delta * (12.0 if preload("res://scripts/graphics_levels.gd").sparse(w) else 26.0) / FALL
	while f.owed >= 1.0:
		f.owed -= 1.0
		var side := Vector3(rng.randf_range(-0.5, 0.5) * f.h.w, 0.0, rng.randf_range(-0.2, 0.6) * f.h.d).rotated(Vector3.UP, turn)
		w.effects.debris.launch([0, 1, 3, 3, 4][rng.randi() % 5], foot + side + Vector3.UP * cut, side.normalized() * rng.randf_range(0.5, 3.0) + Vector3.UP * rng.randf_range(-2.0, 2.5),
			lerpf(0.2, 0.9, pow(rng.randf(), 2.5)), Color(0.45, 0.40, 0.35) if rng.randf() < 0.6 else Color(0.42, 0.21, 0.15), {"stay": 55.0, "yard": b.root.global_position + Vector3.UP * 0.1, "yard_reach": 9.5})
	f.dust -= delta
	if f.dust <= 0.0:
		f.dust = 0.4
		w.effects.collapse_dust(foot, clampf(float(f.h.w) * 0.6, 1.4, 4.0), Color(0.55, 0.50, 0.44), k)
	return k >= 1.0

## The people of a quiet, supplied town mend their homes themselves.
func _residents(dt: float) -> void:
	if w.get("towns") == null or not w.towns.enabled() or w.match_stopped():
		return
	for b in w.buildings:
		if b.dead or not b.built or b.hp >= b.max_hp or of(b).size() < 2:
			continue
		if float(b.get("fire", 0.0)) > 0.001 or w.game_time - float(b.get("last_hit", -100.0)) < PEACE or not b.get("supplied", true) or w.towns.holder_of(b) >= 0 or w.disabled(b):
			continue
		b.hp = minf(float(b.max_hp), float(b.hp) + float(b.max_hp) * MEND * dt)
		preload("res://scripts/building_fires.gd").sync_damage_state(w, b)
		if w.get("wounds") != null: w.wounds.mended(b)

func clear() -> void:
	_falling.clear()

# ---------------------------------------------------------------- saves

func state(b: Dictionary) -> Array:
	return b.get("fallen", []).duplicate()

func restore(b: Dictionary, saved: Array) -> void:
	b.fallen = []
	for id in saved:
		var h := _house(b, int(id))
		if not h.is_empty() and not int(id) in b.fallen and b.fallen.size() < most_of(of(b).size()):
			b.fallen.append(int(id))
			_bring_down(b, h, 0.0, true)
	settle(b, true)

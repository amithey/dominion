extends RefCounted
## A town is taken street by street, by troops who were ordered to take it (town_orders.gd). Those of one side alone beside a block of an enemy town for TAKE seconds hold it: their
## flag goes up on it, its people hang white sheets from the windows, its lights stay out, and it works for nobody until it
## is won back the same way. Every block held makes the hall fall sooner (`pace`), and with the hall the whole town changes
## hands (towns.gd). A block nobody defends stays with whoever took it, so the front runs through the streets.
##
## The holder of a block is b.holder (a nation, or none), its struggle b.holding {by, t}. Military ground is not held but
## fought over as ever, and the hall itself is taken by its own rule.

const Houses := preload("res://scripts/houses.gd")
const TAKE := 10.0             # seconds alone beside a block
const NEAR := 17.0             # metres from its middle: in its streets
const SPEED := 1.5             # with every block held the hall falls this much faster on top

var w: Node
var towns: RefCounted
var held := 0                  # blocks held at this moment, all nations
var _told := {}                # town key -> game time of the last word about it

func _init(world: Node, of: RefCounted) -> void:
	w = world
	towns = of

func is_block(b: Dictionary) -> bool:
	return b.built and not b.dead and b.has("hex") and not b.key in towns.HALLS and not str(b.def.get("cat", "")) in ["military", "defence", "defense"] and not b.def.get("water", false)

static func holder(b: Dictionary) -> int:
	return int(b.get("holder", -1))

## The blocks of a town, and how many of them `by` holds.
func count(town: Dictionary, by := -1) -> Dictionary:
	var all: Array = towns.buildings_of(town).filter(is_block)
	return {"all": all.size(), "held": all.filter(func(b): return holder(b) >= 0 and (by < 0 or holder(b) == by)).size()}

## How much faster the hall falls to `by`, for the blocks it holds.
func pace(town: Dictionary, by: int) -> float:
	if held == 0: return 1.0
	var c := count(town, by)
	return 1.0 + SPEED * float(c.held) / maxf(c.all, 1.0)

func update(dt: float) -> void:
	# Who stands in which streets: only where there are troops is there anything to look at.
	var streets := {}
	var hall_of := {}
	var orders: RefCounted = towns.orders
	for u in w.units:
		if not towns._fights(u): continue
		var at: Vector3 = u.node.position
		var cell: Vector2i = w.logistics.world_hex(at)
		for d in [Vector2i.ZERO] + Array(w.logistics.DIRECTIONS):
			var c: Vector2i = cell + d
			var b = w.district_hex.get(c)
			if b == null or b.dead: continue
			if Vector2(at.x - b.root.position.x, at.z - b.root.position.z).length() <= NEAR:
				# (an enemy without the order to take it counts for nothing here, but one's own always defend)
				if int(u.owner) != int(b.owner) and w.hostile(int(u.owner), int(b.owner)):
					if not orders.at_war(int(u.owner), int(b.owner)): continue
					if not hall_of.has(c): hall_of[c] = towns.town_of(b)
					if holder(b) != int(u.owner) and not orders.wants_block(u, b, hall_of[c]): continue
				streets.get_or_add(c, {})[int(u.owner)] = true
	var now := 0
	for b in w.buildings:
		if b.dead or not (holder(b) >= 0 or b.has("holding") or b.has("hex") and streets.has(b.hex)): continue
		if not is_block(b): continue
		_struggle(b, streets.get(b.hex, {}).keys(), dt)
		if holder(b) >= 0: now += 1
	held = now

func _struggle(b: Dictionary, here: Array, dt: float) -> void:
	var by := holder(b)
	if by >= 0 and (by == int(b.owner) or not w.hostile(by, b.owner)):      # peace: the block goes back
		release(b)
		return
	var foes: Array = here.filter(func(o): return o != b.owner and w.hostile(o, b.owner))
	var own: bool = here.any(func(o): return o == b.owner or (not o in foes and w.diplomacy.allied(o, b.owner)))
	if (own and not foes.is_empty()) or foes.size() > 1 or towns.truce_at(b.root.position):
		return                                                                # fought over
	var who: int = int(b.owner) if own else (foes[0] if foes.size() == 1 else -1)
	if who < 0 or who == (by if by >= 0 else int(b.owner)):
		# Nobody disputes it: what was begun is forgotten.
		if b.has("holding"):
			b.holding.t = float(b.holding.t) - dt * 0.5
			if float(b.holding.t) <= 0.0: b.erase("holding")
		return
	if not b.has("holding") or int(b.holding.by) != who: b.holding = {"by": who, "t": 0.0}
	b.holding.t = float(b.holding.t) + dt
	if float(b.holding.t) < TAKE: return
	b.erase("holding")
	if who == int(b.owner): release(b)
	else: take(b, who)
	_tell(b, who)

func take(b: Dictionary, by: int) -> void:
	b.holder = by
	b.erase("holding")
	held += 1
	show(b)

func release(b: Dictionary) -> void:
	b.erase("holder")
	b.erase("holding")
	show(b)

## The town has changed hands: its blocks are the new owner's like the rest.
func settled(all: Array) -> void:
	for b in all:
		if b.has("holder") or b.has("holding"): release(b)

func _tell(b: Dictionary, who: int) -> void:
	var town = towns.town_of(b)
	if town == null or (who != 0 and int(b.owner) != 0): return
	var k: String = towns.key_of(town)
	if float(_told.get(k, -999.0)) + 25.0 > w.game_time: return               # (one word for a street, not one for every house)
	_told[k] = w.game_time
	var c := count(town, who if who != int(b.owner) else -1)
	var place: String = towns.name_of(town)
	if who == int(b.owner):
		w.hud.notice("%s in %s won back. The enemy still holds %d of %d blocks." % [b.def.name, place, c.held, c.all], b.root.position)
	elif who == 0:
		w.hud.notice("You hold %d of %d blocks of %s. Every block makes its hall fall sooner." % [c.held, c.all, place], b.root.position)
	else:
		w.hud.notice("%s holds %d of %d blocks of %s: they work for nobody until you win them back." % [w.diplomacy.name_of(who), c.held, c.all, place], b.root.position)

# ---------------------------------------------------------------- what is seen of it

static var _cloth: Material
## The holder's flag over the block, and white sheets at the windows of its houses.
func show(b: Dictionary) -> void:
	if not is_instance_valid(b.get("root")): return
	var old: Node = b.root.get_node_or_null("BlockHeld")
	if old != null:
		b.root.remove_child(old)
		old.queue_free()
	var by := holder(b)
	for c in b.root.get_children():
		if c.has_meta("owner_flag"): c.visible = by < 0                        # the town's own flag is down meanwhile
	if by < 0: return
	var node := Node3D.new()
	node.name = "BlockHeld"
	b.root.add_child(node)
	w.add_flag(node, float(b.footprint), by)
	for c in node.get_children(): c.remove_meta("owner_flag")
	var homes := Houses.of(b).filter(func(h): return not h.id in b.get("fallen", []))
	if homes.size() < 2: return
	if _cloth == null:
		_cloth = StandardMaterial3D.new()
		_cloth.albedo_color = Color(0.93, 0.92, 0.88)
		_cloth.roughness = 1.0
		_cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
	var rng := RandomNumberGenerator.new()                                    # (its own: the war's dice are not touched)
	rng.seed = int(absf(b.root.position.x * 13.0 + b.root.position.z * 7.0))
	var spots: Array[Transform3D] = []
	for h in homes:
		for floor_ in range(1, clampi(int(float(h.h) / 2.1), 2, 5)):
			if rng.randf() > 0.8: continue
			var out := Vector3(rng.randf_range(-0.32, 0.32) * float(h.w), 0.0, float(h.d) * 0.5 + 0.2).rotated(Vector3.UP, float(h.yaw))
			var y := 2.1 * floor_ + 0.55
			if y > float(h.h) - 1.4: continue
			var basis := Basis(Vector3.UP, float(h.yaw)) * Basis(Vector3.RIGHT, rng.randf_range(-0.10, 0.02)) * Basis(Vector3.FORWARD, rng.randf_range(-0.05, 0.05))
			spots.append(Transform3D(basis.scaled_local(Vector3(rng.randf_range(0.7, 1.1), rng.randf_range(0.8, 1.25), 1.0)), Vector3(h.at) + out + Vector3.UP * y))
	if spots.is_empty(): return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var sheet := QuadMesh.new()
	sheet.size = Vector2(0.85, 1.25)
	sheet.material = _cloth
	mm.mesh = sheet
	mm.instance_count = spots.size()
	for i in range(spots.size()): mm.set_instance_transform(i, spots[i])
	var sheets := MultiMeshInstance3D.new()
	sheets.name = "Sheets"
	sheets.multimesh = mm
	sheets.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sheets.visibility_range_end = 220.0
	node.add_child(sheets)

# ---------------------------------------------------------------- saves

func capture() -> Dictionary:
	var out := {}
	for b in w.buildings:
		if not b.dead and holder(b) >= 0: out[towns.key_of(b)] = holder(b)
	return out

func restore(saved: Dictionary) -> void:
	held = 0
	_told.clear()
	for b in w.buildings:
		var k: String = towns.key_of(b)
		if saved.has(k) and is_block(b): take(b, int(saved[k]))

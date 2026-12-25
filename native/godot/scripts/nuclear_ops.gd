extends RefCounted
## Nuclear and special weapons in use, from the store to the blast (owned by wmd.gd, which calls update and saves it).
##
## THE ORDER   A nuclear missile does not leave the moment the target is clicked. The crew turn their keys: 8 s in a silo
##             or a complex, 6 s on a ship or a submarine, 4 s for a battlefield weapon. Until it leaves, the order can be
##             called off and the warhead goes back to its store; a launcher knocked out in those seconds takes the
##             missile with it. An aircraft needs no count: it flies the mission.
## THE BURST   In the air or on the ground, chosen while aiming (B). In the air: the blast reaches a quarter farther and
##             little fallout comes down, but what is dug in (bunkers, silos, magazines) takes a third. On the ground:
##             a crater, the hardened target crushed, and the full fallout.
## THE BLAST   Close in nothing is left. From there the front travels outward (nuclear_fx.front_at) and strikes what it
##             passes; beyond it the heat still burns men caught in the open.
## THE STORE   A warhead is never detonated by a hit on its store, but its core is scattered: any building, ship or
##             aircraft lost with warheads aboard poisons the ground where it lies, more for each of them; gas and
##             germ weapons leak what they held.
## THE ROAD    A shipment between two buildings is a real convoy on the ground (or a helicopter over water and cliffs).
##             Enemy troops who reach it, and outnumber its guards, stop it, and after 6 s destroy it.

const Fx := preload("res://scripts/nuclear_fx.gd")
const Firepower := preload("res://scripts/firepower.gd")
const Bunker := preload("res://scripts/bunker.gd")
const Clearing := preload("res://scripts/site_clearing.gd")
const COUNT := {"building": 8.0, "ship": 6.0, "field": 4.0, "automatic": 3.0}
const FIELD := ["tacticalNuke", "neutronBomb"]
## Warheads that may be set for either burst (a penetrator always buries itself, a pulse is always high, a torpedo is a wave).
const CHOICE := ["nuke", "tacticalNuke", "hydrogenBomb", "tsarBomba", "neutronBomb", "mirv", "nuclearGlide", "nuclearCruise"]
const AIR := {"radius": 1.25, "damage": 0.9, "hard": 0.35, "fallout": 0.2, "fallout_time": 0.5}
const HARD := ["bunker", "missileSilo", "strategicComplex", "ammoDepot"]
const FIREBALL := 0.22       # share of the radius where nothing is left
const FIREBALL_FORCE := 1.5
const HEAT := 1.3            # and how far beyond the blast the heat burns men in the open
const BURN := 0.4            # share of a man's health
const AMBUSH := 17.0
const GUARD := 24.0
const HOLD_OUT := 6.0
const TUBE := Vector3(-3.5, 0, -2.4) * 0.76   # the open shaft of the silo's model (build_missile_silo.py), as districts.gd scales it
const NOSE := 6.4            # how high above the silo's floor the nose of a standing missile reaches
const MAX_BURNS := 24
const RELOAD := 25.0         # seconds the shaft stands empty after a launch

var w: Node
var burst := "air"           # the player's choice for the next missile
var waves: Array = []        # blasts still travelling: {key, at, owner, burst, t, hits, source}
var burnt: Array = []        # [x, z, radius]: woods the blasts have cleared
var _burns: Array = []       # the black ground on show
var _convoys := {}           # transfer id -> {node, air}
var _road := 0.0
var _stock_tick := 0.0

func _init(world: Node) -> void:
	w = world

# ---------------------------------------------------------------- the order

static func choosable(key: String) -> bool:
	return key in CHOICE

func toggle_burst() -> void:
	burst = "ground" if burst == "air" else "air"
	if w.hud != null:
		w.hud.notice("Set to burst in the air: wider blast, little fallout, hardened targets take a third." if burst == "air"
			else "Set to burst on the ground: a crater, hardened targets crushed, full fallout.")

## How the warhead is set: the player's choice; a rival bursts it in the air over towns and on the ground over what is dug in.
func setting(key: String, owner: int, target: Vector3) -> String:
	if not choosable(key):
		return "ground"
	if owner == 0:
		return burst
	for b in w.buildings:
		if not b.dead and b.key in HARD and b.root.position.distance_to(target) < 14.0:
			return "ground"
	return "air"

## Seconds between the order and the launch.
func count_for(key: String, platform: Dictionary, automatic: bool) -> float:
	if w.missiles.category(key) != "nuclear" or platform.get("fly", false):
		return 0.0
	if automatic:
		return COUNT.automatic
	if key in FIELD:
		return COUNT.field
	return COUNT.building if platform.get("is_building", false) else COUNT.ship

## A missile whose crew is still counting (missiles._physics_process). False: it will never leave.
func holding(m: Dictionary) -> bool:
	var from = m.get("source")
	if from == null:
		return true
	if from.dead or int(from.owner) != int(m.owner):
		if int(m.owner) == 0:
			w.hud.notice("The %s was lost with its launcher before it could leave." % w.missiles.def_of(m.type).name)
		return false
	m.from = _muzzle(from, m.type)
	m.node.position = m.from
	if from.get("key", "") == "missileSilo" and not m.node.visible:   # it stands in its shaft while the crew counts
		m.node.visible = true
		m.node.rotation = Vector3(PI * 0.5, 0, 0)
	return true

func _muzzle(from: Dictionary, key := "") -> Vector3:
	if from.get("key", "") == "missileSilo" and Fx.PAINT.has(key):
		return from.root.to_global(TUBE + Vector3.UP * (NOSE - Fx.nose(key)))
	return from.node.position + Vector3.UP * (3.0 if from.get("is_building", false) else 1.5)

## The count is over. False when the launcher cannot fire: the warhead goes back to its store.
func leave(m: Dictionary) -> bool:
	var from = m.get("source")
	if from != null and w.disabled(from):
		_put_back(m)
		if int(m.owner) == 0:
			w.hud.notice("Launch failed: the launcher is out of action. The %s is back in store." % w.missiles.def_of(m.type).name)
		return false
	m.erase("held")
	m.node.visible = true
	Fx.ignite(m.node)
	var sea: bool = from != null and not from.get("is_building", false) and from.get("naval", false)
	var mouth: Vector3 = from.root.to_global(TUBE + Vector3.UP * 0.6) if from != null and from.get("key", "") == "missileSilo" else m.from
	w.effects.nuclear.launch(mouth, sea, float(m.node.get_meta("big", 0.8)))
	if int(m.owner) != 0 and w.effects.audio != null and _threatens(m):
		w.effects.audio.play("siren_short", w.cam_focus if w.get("cam_focus") is Vector3 else m.to, 0.0, 6.0)
	return true

func _put_back(m: Dictionary) -> void:
	var from = m.get("source")
	if from != null and not from.dead and int(from.owner) == int(m.owner):
		w.missiles._manifest(from)[m.type] = w.missiles.local_count(from, m.type) + 1
	w.missiles._changed_logistics()

## The player calls a launch off while the crew is counting. Returns what happened, in words.
func abort(m: Dictionary) -> String:
	var ms: Node = w.missiles
	var at := -1
	for i in range(ms.flying.size()):
		if is_same(ms.flying[i], m): at = i
	if at < 0 or not m.get("held", false) or int(m.owner) != 0:
		return "Too late: it has left."
	ms.flying.remove_at(at)
	m.node.queue_free()
	_put_back(m)
	return "Launch called off. The %s is back in store." % ms.def_of(m.type).name

## Your own missiles whose crews are counting.
func counting() -> Array:
	return w.missiles.flying.filter(func(m): return m.get("held", false) and int(m.owner) == 0)

func _threatens(m: Dictionary) -> bool:
	var reach := float(w.missiles.def_of(m.type).get("radius", 10.0)) * 1.4
	for e in w.buildings + w.units:
		if not e.dead and int(e.owner) == 0 and Vector2(e.node.position.x - m.to.x, e.node.position.z - m.to.z).length() <= reach:
			return true
	return false

## Nuclear and special missiles in the air that will come down on something of yours (their launch is seen from space).
func inbound() -> Array:
	return w.missiles.flying.filter(func(m): return int(m.owner) != 0 and not m.get("held", false) and w.missiles.is_unconventional(m.type) and _threatens(m))

static func seconds_left(m: Dictionary) -> float:
	return maxf(0.0, float(m.dur) - float(m.t))

# ---------------------------------------------------------------- the blast

func reach_of(key: String, how: String) -> float:
	return float(w.missiles.def_of(key).get("radius", 10.0)) * (AIR.radius if how == "air" else 1.0)

## The burst of a nuclear warhead; returns what it strikes. `rolling`: what lies outside the fireball is struck when the
## front gets there; otherwise at once.
func detonate(key: String, def: Dictionary, at: Vector3, owner: int, how := "ground", rolling := false) -> Array:
	var p: Dictionary = Firepower.warhead(str(def.get("special", "")), true)
	if p.has("on_impact") or not bool(p.blast):
		return Firepower.strategic(w, key, def, at, owner)
	var air := how == "air"
	var radius := reach_of(key, how)
	var dmg := float(def.dmg) * 1.75 * (AIR.damage if air else 1.0)
	if dmg > 0.0:
		var crater: bool = bool(p.crater) and not air
		w.effects.blast(str(p.look), at + Vector3.UP, minf(radius, 60.0) * float(p.fx), {"on_ground": true, "radius": radius, "crater": crater, "air": air})
		w.logistics.damage_at(at, radius * float(p.road_reach), dmg, true)
		_clear_woods(at, radius * 0.72)
	var wave := _wave(key, def, p, at, owner, how, radius, dmg)
	var struck: Array = wave.hits.map(func(h): return h[1])
	struck.append_array(_heat(p, at, owner, radius, dmg))
	if dmg <= 0.0:
		return struck   # (the bus of a MIRV: its warheads do the harm)
	var inside: float = radius * FIREBALL if rolling else INF
	_pass(wave, inside)
	if rolling and not wave.hits.is_empty():
		waves.append(wave)
	return struck

## Everything the front will reach: [distance, entity, damage, shove], nearest first.
func _wave(key: String, def: Dictionary, p: Dictionary, at: Vector3, owner: int, how: String, radius: float, dmg: float) -> Dictionary:
	var hits := []
	for ent in w.units + w.buildings:
		if ent.dead:
			continue
		var pos: Vector3 = ent.node.position
		var building: bool = ent.get("is_building", false)
		var d := Vector2(pos.x - at.x, pos.z - at.z).length()
		if building:
			d = maxf(0.0, d - ent.footprint * 0.4)
		if d > radius:
			continue
		var mult: float = Firepower.versus(p, ent)
		if building and float(p.structure_reach) < 1.0 and d >= radius * float(p.structure_reach):
			mult = 0.0
		if how == "air" and building and ent.key in HARD:
			mult *= AIR.hard
		if d < radius * FIREBALL:
			mult *= FIREBALL_FORCE
		var shove: float = 0.0 if building or ent.get("garrison_building") != null else (1.0 - d / radius) * float(p.shock)
		hits.append([d, ent, dmg * mult * (1.0 - (1.0 - float(p.edge)) * d / radius), shove])
	hits.sort_custom(func(a, b): return a[0] < b[0])
	var source := {"owner": owner, "dead": true, "key": "missile", "missile_key": key, "special": str(def.get("special", "")), "nuclear": true, "pierce": bool(p.pierce),
		"hit_at": at + Vector3.UP * (20.0 if how == "air" else 2.0), "hit_dir": Vector3.DOWN}
	return {"key": key, "at": at, "owner": owner, "burst": how, "radius": radius, "t": 0.0, "hits": hits, "source": source}

## Strikes everything the front has reached.
func _pass(wave: Dictionary, front: float) -> void:
	while not wave.hits.is_empty() and float(wave.hits[0][0]) <= front:
		var h: Array = wave.hits.pop_front()
		var ent: Dictionary = h[1]
		if ent.dead:
			continue
		w.damage(ent, h[2], wave.source)
		if float(h[3]) > 0.0 and not ent.dead:
			w.Motion.shove(ent, wave.at, h[3])

## The heat runs ahead of the blast and past it: men in the open are burnt. Walls and bunkers shade them.
func _heat(p: Dictionary, at: Vector3, owner: int, radius: float, dmg: float) -> Array:
	var out := []
	if dmg <= 0.0 or str(p.look) != "nuclear":
		return out
	var source := {"owner": owner, "dead": true, "key": "soldier", "nuclear": true, "special": ""}   # (a bunker shelters from it: bunker.cover)
	for u in w.units:
		if u.dead or not u.key in w.infantry_keys or u.get("garrison_building") != null or (u.get("fly", false) and w.airborne(u)):
			continue
		var d := Vector2(u.node.position.x - at.x, u.node.position.z - at.z).length()
		if d <= radius or d > radius * HEAT or Bunker.cover(w, u, source) < 1.0:
			continue
		w.damage(u, float(u.max_hp) * BURN * (1.0 - 0.5 * (d - radius) / (radius * (HEAT - 1.0))), source)
		out.append(u)
	return out

func _clear_woods(at: Vector3, r: float, remember := true) -> void:
	_char(at, r * 1.3)
	if remember:
		burnt.append([at.x, at.z, r])
	if w.get("tree_parts") == null or w.tree_parts.is_empty():
		return
	var keys := []
	var grid: Dictionary = Clearing._tree_grid(w)
	for cx in range(floori((at.x - r) / Clearing.TREE_CELL), floori((at.x + r) / Clearing.TREE_CELL) + 1):
		for cz in range(floori((at.z - r) / Clearing.TREE_CELL), floori((at.z + r) / Clearing.TREE_CELL) + 1):
			for k: Vector2 in grid.get(Vector2i(cx, cz), []):
				if Vector2(k.x - at.x, k.y - at.z).length() < r:
					keys.append(k)
	Clearing.fell(w, keys)

## The ground the flash has burnt black: no grass, ash and bare earth. It stays for the rest of the match.
func _char(at: Vector3, r: float) -> void:
	if DisplayServer.get_name() == "headless" or w.effects == null:
		return
	w.clear_site_grass(at, r * 0.8)
	while _burns.size() >= MAX_BURNS:
		var first = _burns.pop_front()
		if is_instance_valid(first): first.queue_free()
	var mat := ShaderMaterial.new()
	mat.shader = w.wmd.GROUND
	mat.set_shader_parameter("tint", Color(0.23, 0.19, 0.15))
	mat.set_shader_parameter("dirt", Color(0.07, 0.06, 0.05))
	mat.set_shader_parameter("noise", Fx.patches())
	mat.set_shader_parameter("border", 0.0)
	mat.set_shader_parameter("solid", 0.72)
	var mi := MeshInstance3D.new()
	mi.mesh = w.wmd.disc(at, r, 24, 72)   # (fine enough to lie close to the ground)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	w.effects.add_child(mi)
	mi.global_position = Vector3(at.x, 0.0, at.z)
	_burns.append(mi)

# ---------------------------------------------------------------- the store

## A building, ship or aircraft lost with weapons in it (missiles.on_entity_destroyed). The two weapon works have their own
## leak (wmd.facility_destroyed).
func store_lost(entity: Dictionary, manifest: Dictionary) -> void:
	if entity.key in ["strategicComplex", "specialLab"] or not is_instance_valid(entity.node):
		return
	_spill(manifest, entity.node.position, int(entity.get("last_by", entity.owner)), "%s %s" % ["Your" if int(entity.owner) == 0 else w.diplomacy.name_of(int(entity.owner)) + "'s", w.missiles.asset_name(entity)])

func _spill(manifest: Dictionary, at: Vector3, by: int, what: String) -> void:
	var cores := 0
	var agents := {}
	for key in manifest:
		var n := int(manifest[key])
		if n <= 0:
			continue
		if w.missiles.category(key) == "nuclear" or key == "dirtyBomb":
			cores += n
		elif w.missiles.category(key) == "special":
			var kind: String = {"riotAgent": "riot", "incapacitant": "incap", "anthrax": "anthrax", "bioweapon": "bio"}.get(key, "chemical")
			agents[kind] = int(agents.get(kind, 0)) + n
	if cores > 0:
		w.wmd._zone("fallout", at, 9.0 + 2.5 * mini(cores, 4), 150.0, 0.3 + 0.1 * mini(cores, 4), by, 0.12)
		w.hud.notice("%s was destroyed with %d nuclear warhead%s: none went off, but their cores are scattered over the ground." % [what, cores, "" if cores == 1 else "s"])
	for kind in agents:
		w.wmd._zone(kind, at, 10.0 + 2.0 * mini(agents[kind], 4), 60.0, 0.5, by, 0.3)
	if cores == 0 and not agents.is_empty():
		w.hud.notice("%s was destroyed with special weapons in it: what they held is leaking out." % what)

## The warheads each building holds, seen from the field: missiles on their transport cradles beside it.
func _show_stock() -> void:
	if DisplayServer.get_name() == "headless":
		return
	for b in w.buildings:
		if b.dead or not is_instance_valid(b.root):
			continue
		var items: Array = []
		if b.key in w.missiles.STORAGE_FACILITIES and b.get("payload_owner") == b.owner:
			for key in b.get("payloads", {}):
				for i in range(int(b.payloads[key])):
					if items.size() < 4: items.append(key)
		var tube := ""   # the missile standing in a silo's open shaft; the rest lie beside it
		if b.key == "missileSilo":
			if w.missiles.flying.any(func(m): return m.get("held", false) and is_same(m.source, b)):
				b.tube_shut = w.game_time + RELOAD
			for key in items:
				if tube == "" and Fx.PAINT.has(key): tube = key
			items.erase(tube)
			if w.game_time < float(b.get("tube_shut", 0.0)): tube = ""
		var sign := tube + "|" + ",".join(PackedStringArray(items))
		if str(b.get("stock_shown", "")) == sign:
			continue
		b.stock_shown = sign
		var old: Node = b.root.get_node_or_null("Warheads")
		if old != null:
			old.name = "Gone"
			old.queue_free()
		if items.is_empty() and tube == "":
			continue
		var yard := Node3D.new()
		yard.name = "Warheads"
		b.root.add_child(yard)
		if tube != "":
			var standing: Node3D = Fx.model(tube)
			standing.position = TUBE + Vector3.UP * (NOSE - Fx.nose(tube))
			standing.rotation.x = PI * 0.5
			yard.add_child(standing)
		for i in range(items.size()):
			var a := deg_to_rad(200.0 + 26.0 * i)
			var place := Vector3(cos(a), 0, sin(a)) * (float(b.footprint) * 0.5 + 3.2)
			var cradle := cradle(items[i])
			yard.add_child(cradle)
			cradle.position = place
			cradle.rotation.y = -a + PI * 0.5
			cradle.global_position.y = w.height_at(cradle.global_position.x, cradle.global_position.z) + 0.05

## One missile lying on a transport cradle, about five metres long.
func cradle(key: String) -> Node3D:
	var root := Node3D.new()
	var steel: Material = w.cached_material("cradle-steel", func(): return w.matte(Color("3e4438"), 0.7, 0.3))
	var rubber: Material = w.cached_material("cradle-rubber", func(): return w.matte(Color("191a1a"), 0.95))
	var box := func(size: Vector3, at: Vector3, m: Material) -> void:
		var mesh := BoxMesh.new()
		mesh.size = size
		mesh.material = m
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.position = at
		root.add_child(mi)
	box.call(Vector3(1.1, 0.16, 5.0), Vector3(0, 0.62, 0), steel)
	for z in [-1.5, 1.5]:
		box.call(Vector3(1.0, 0.34, 0.24), Vector3(0, 0.85, z), steel)
		for x in [-0.6, 0.6]:
			var wheel := CylinderMesh.new()
			wheel.top_radius = 0.34
			wheel.bottom_radius = 0.34
			wheel.height = 0.26
			wheel.radial_segments = 12
			wheel.material = rubber
			var mi := MeshInstance3D.new()
			mi.mesh = wheel
			mi.rotation.z = PI * 0.5
			mi.position = Vector3(x, 0.34, z)
			root.add_child(mi)
	var missile: Node3D = Fx.model(key)
	if missile == null:
		missile = w.missiles.missile_mesh(key)
		for light in missile.find_children("*", "OmniLight3D", true, false): light.free()
	var bounds: AABB = w.model_bounds(missile)
	missile.scale = Vector3.ONE * (5.0 / maxf(bounds.size.z, 0.1))
	missile.position = Vector3(0, 1.32, 0) - Vector3(0, 0, bounds.get_center().z * missile.scale.z)
	root.add_child(missile)
	return root

# ---------------------------------------------------------------- the road

## Over water or up a cliff no lorry goes: the shipment is flown.
func by_air(from: Vector3, to: Vector3) -> bool:
	var steps := maxi(2, int(from.distance_to(to) / 12.0))
	for i in range(1, steps):
		var p := from.lerp(to, float(i) / steps)
		if w.height_at(p.x, p.z) < float(w.map.seaLevel) + 0.2 or w.normal_at(p.x, p.z).y < 0.72:
			return true
	return false

func _update_convoys(dt: float) -> void:
	var live := {}
	for job in w.missiles.transfers.duplicate():
		if str(job.get("stage", "")) != "transit" or not w.missiles.is_unconventional(job.key):
			job.erase("ambushed")
			continue
		live[job.id] = true
		var c: Dictionary = _convoys.get(job.id, {})
		if c.is_empty() or c.leg != job.leg_end:
			if c.has("node") and is_instance_valid(c.node): c.node.queue_free()
			c = {"air": by_air(job.start, job.leg_end), "leg": job.leg_end, "node": null}
			_convoys[job.id] = c
			_dress(job, c)
		if not c.air:
			_ambush(job, dt)
	for id in _convoys.keys():
		if not live.has(id):
			if is_instance_valid(_convoys[id].node): _convoys[id].node.queue_free()
			_convoys.erase(id)

func _dress(job: Dictionary, c: Dictionary) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var root := Node3D.new()
	w.add_child(root)
	c.node = root
	if c.air:
		var craft: Node3D = w.display_model("helicopter")
		if craft != null: root.add_child(craft)
		var load := cradle(job.key)
		load.position = Vector3(0, -5.0, 0)   # slung under it
		root.add_child(load)
	else:
		for part in [["supplyTruck", 0.0], ["", 7.5], ["apc", 16.0]]:
			var piece: Node3D = cradle(job.key) if part[0] == "" else w.display_model(part[0])
			if piece == null: continue
			piece.position.z = part[1]
			root.add_child(piece)
	root.position = job.position

## The convoys keep moving between the logistics steps.
func _drive(delta: float) -> void:
	for job in w.missiles.transfers:
		var c: Dictionary = _convoys.get(job.id, {})
		if c.is_empty() or not is_instance_valid(c.node):
			continue
		var node: Node3D = c.node
		var way: Vector3 = Vector3(job.leg_end) - Vector3(job.start)
		way.y = 0.0
		var p: Vector3 = node.position.lerp(job.position, minf(1.0, delta * 3.0))
		p.y = maxf(w.height_at(p.x, p.z), float(w.map.seaLevel)) + (17.0 if c.air else 0.0)
		node.position = p
		if way.length() > 1.0:
			node.rotation.y = atan2(-way.x, -way.z)
		if not c.air:
			for piece in node.get_children():   # each vehicle on its own bit of ground
				var g: Vector3 = piece.global_position
				piece.global_position.y = w.height_at(g.x, g.z) + 0.05
		node.visible = int(job.owner) == 0 or w.fog == null or not w.fog.enabled or w.fog.watches(p)

func _armed_near(at: Vector3, r: float, pick: Callable) -> Array:
	var out := []
	for u in w.units:
		if u.dead or float(u.get("dmg", 0.0)) <= 0.0 or u.get("fly", false) or u.get("naval", false) or not pick.call(int(u.owner)):
			continue
		if Vector2(u.node.position.x - at.x, u.node.position.z - at.z).length() <= r and not w.disabled(u):
			out.append(u)
	return out

func _ambush(job: Dictionary, dt: float) -> void:
	var owner := int(job.owner)
	var foes := _armed_near(job.position, AMBUSH, func(o): return w.hostile(o, owner))
	var guards := _armed_near(job.position, GUARD, func(o): return o == owner) if not foes.is_empty() else []
	if foes.size() <= guards.size():
		job.erase("ambushed")
		return
	var was := float(job.get("ambushed", 0.0))
	job.ambushed = was + dt
	job.status = "Under attack"
	if was <= 0.0 and owner == 0:
		w.hud.notice("Your convoy carrying %s is under attack." % w.missiles.def_of(job.key).name, job.position)
	for u in foes.slice(0, 3):
		w.effects.tracer(u.node.position + Vector3.UP * 1.2, Vector3(job.position) + Vector3.UP * 1.2)
	if job.ambushed >= HOLD_OUT:
		var at: Vector3 = job.position
		at.y = w.height_at(at.x, at.z)
		w.effects.blast("rocket", at + Vector3.UP, 1.4, {"on_ground": true})
		w.effects.burn(at, 20.0)
		_spill({job.key: job.count}, at, int(foes[0].owner), "A convoy of %s" % ("yours" if owner == 0 else w.diplomacy.name_of(owner)))
		w.missiles.transfers.erase(job)
		w.missiles._changed_logistics()

# ----------------------------------------------------------------

func update(delta: float) -> void:
	for i in range(waves.size() - 1, -1, -1):
		var wave: Dictionary = waves[i]
		wave.t += delta
		_pass(wave, Fx.front_at(wave.radius, wave.t))
		if wave.hits.is_empty() or wave.t > Fx.front_time(wave.radius):
			waves.remove_at(i)
	_road += delta
	if _road >= 0.5:
		_update_convoys(_road)
		_road = 0.0
	if not _convoys.is_empty():
		_drive(delta)
	_stock_tick += delta
	if _stock_tick >= 1.0:
		_stock_tick = 0.0
		_show_stock()

func capture() -> Dictionary:
	return {"burst": burst, "burnt": burnt.duplicate(true), "waves": waves.map(func(v): return {"key": v.key, "at": [v.at.x, v.at.y, v.at.z], "owner": v.owner, "burst": v.burst, "t": v.t})}

func restore(data: Dictionary) -> void:
	burst = str(data.get("burst", "air"))
	for id in _convoys:
		if is_instance_valid(_convoys[id].node): _convoys[id].node.queue_free()
	_convoys.clear()
	burnt.clear()
	for mi in _burns:
		if is_instance_valid(mi): mi.queue_free()
	_burns.clear()
	for b in data.get("burnt", []):
		burnt.append([float(b[0]), float(b[1]), float(b[2])])
		_clear_woods(Vector3(burnt[-1][0], 0, burnt[-1][1]), burnt[-1][2], false)
	waves.clear()
	for v in data.get("waves", []):
		var def: Dictionary = w.missiles.def_of(str(v.key))
		if def.is_empty():
			continue
		var p: Dictionary = Firepower.warhead(str(def.get("special", "")), true)
		var how := str(v.burst)
		var wave := _wave(str(v.key), def, p, Vector3(float(v.at[0]), float(v.at[1]), float(v.at[2])), int(v.owner), how, reach_of(str(v.key), how), float(def.dmg) * 1.75 * (AIR.damage if how == "air" else 1.0))
		wave.t = float(v.t)
		var done: float = maxf(wave.radius * FIREBALL, Fx.front_at(wave.radius, wave.t))
		wave.hits = wave.hits.filter(func(h): return float(h[0]) > done)   # (what the front had passed was struck before the save)
		waves.append(wave)

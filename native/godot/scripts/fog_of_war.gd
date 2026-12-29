extends RefCounted
## Fog of war: the player sees only what its forces, its buildings and its
## allies (and client states) see. Land never seen is dark; land seen before
## but not watched now is grey. An enemy unit shows only where it is seen; an
## enemy building, once seen, stays on the map where it was last seen (as a
## 4X or RTS map remembers it). The player's units do not fire on what no one
## on their side can see, and an enemy that cannot be seen cannot be clicked.
## Reconnaissance matters: artillery and rocket launchers see little of their
## own (they need a spotter), drones see far, air defence radars further, and a
## CIA network of intelligence 10 in a nation puts its buildings on the map.
## Rival governments play under it too, as far as the player is concerned: a
## rival knows only those of the player's buildings its own forces have seen
## (capitals are known to all), so its attacks and missiles go for what it has
## found, and its artillery, too, needs a spotter to fire on the player's units.
## Resource deposits on land never seen are not shown. Sandbox matches have no
## fog (match_config "fog": false turns it off in any match).

const CELL := 10.0
const UNEXPLORED := 0.82     # how dark land never seen is
const EXPLORED := 0.45       # how dark land seen before is
const TICK := 0.25
## How far each kind sees (metres); a unit always sees at least as far as it
## seeks targets, except the long-range weapons, which need spotters.
const SIGHT := {"soldier": 32, "rocketSoldier": 32, "commando": 40, "sniper": 48, "medic": 28, "worker": 26, "fpvTeam": 40,
	"atgmTeam": 36, "manpads": 40, "tank": 38, "apc": 44, "aaVehicle": 60, "samLauncher": 75, "ewVehicle": 55, "laserAD": 60,
	"abmLauncher": 70, "irisT": 75, "helicopter": 50, "gunship": 52, "jet": 60, "bomber": 50, "drone": 85, "loiterer": 55,
	"stealthFighter": 62, "sixthGen": 65, "wingman": 60, "raptor": 62, "akinci": 90, "gunboat": 45, "corvette": 55,
	"destroyer": 65, "submarine": 35, "nuclearSub": 35}
const SPOTTED := ["artillery", "mlrs", "himars", "df17", "tos1a", "brahmos", "k9", "shahedLauncher", "heavyRocket"]
const SPOTTER_SIGHT := 32.0
const AIR_WATCH := 72.0
const BUILDING_SIGHT := {"hq": 85, "samSite": 90, "airfield": 60, "cityCenter": 60, "villageCenter": 50, "bunker": 45, "commandCenter": 70, "port": 50}
const Forces := preload("res://scripts/force_catalog.gd")
const TacticsTerrain := preload("res://scripts/tactics_terrain.gd")

var w: Node
var enabled := true
var n := 0
var origin := Vector2.ZERO
var explored := PackedByteArray()
var seen := PackedByteArray()          # watched now
var image: Image
var texture: ImageTexture
var _tick := 0.0
var _masks := {}
var _scout_tick := 0
var _scout_cursor := 0
var _static_seen := PackedByteArray()     # what the player's side's buildings see: they never move, so it is stamped only when they change
var _static_key := -1
var _painted_seen := PackedByteArray()    # what the texture shows now: it is repainted only when seen or explored differ from it
var _painted_explored := PackedByteArray()
var _deposits_explored := PackedByteArray()   # the explored map the deposits were last shown against
var _deposits_count := -1
var _refreshes := 0   # counts refresh(): a cached shows_now answer is only good until the next one
var _ridge_hidden := {}      # instance id -> true: an enemy ground unit inside watched land but behind a hill crest (tactics_terrain.gd)
var _observers: Array = []   # [position, sight, airborne] of the player's side, rebuilt on every refresh
var rival_seen := {}         # rival -> cells its forces see (refreshed each second)

func _init(world: Node) -> void:
	w = world
	enabled = bool(w.match_config.get("fog", w.match_config.get("style", "standard") != "sandbox"))
	var half: float = float(w.map.mapSize) * 0.5 + 40.0
	n = int(ceil(half * 2.0 / CELL))
	origin = Vector2(-half, -half)
	explored.resize(n * n)
	seen.resize(n * n)
	image = Image.create(n, n, false, Image.FORMAT_LA8)
	image.fill(Color(0, 0, 0, UNEXPLORED))
	texture = ImageTexture.create_from_image(image)
	_bind()
	# Every government knows where the others' capitals are: they are on the map
	# from the start (and can be clicked to open contact), the land round them not.
	for b in w.buildings:
		if b.key == "hq" and not b.dead:
			b.seen = true

## The fog over everything that draws the land (global shader uniforms:
## shaders/fog.gdshaderinc).
func _bind() -> void:
	RenderingServer.global_shader_parameter_set("fog_on", enabled)
	RenderingServer.global_shader_parameter_set("fog_tex", texture)
	RenderingServer.global_shader_parameter_set("fog_rect", Vector4(origin.x, origin.y, n * CELL, n * CELL))

func index(p: Vector3) -> int:
	var c := int(floor((p.x - origin.x) / CELL))
	var r := int(floor((p.z - origin.y) / CELL))
	if c < 0 or r < 0 or c >= n or r >= n:
		return -1
	return r * n + c

## Whether the player's side watches point `p` now.
func watches(p: Vector3) -> bool:
	if not enabled:
		return true
	var i := index(p)
	return i >= 0 and seen[i] == 1

## Whether the player's side has ever seen point `p`.
func charted(p: Vector3) -> bool:
	if not enabled:
		return true
	var i := index(p)
	return i >= 0 and explored[i] == 1

## Whether `owner` shares its sight with the player: the player, its allies and
## its client states.
func friendly(owner: int) -> bool:
	if owner == 0:
		return true
	var d = w.diplomacy
	if d != null and owner < d.n and d.allied(0, owner):
		return true
	var e = w.get("espionage")
	return e != null and e.get("puppets") != null and e.puppets.has(owner) and int(e.puppets[owner].get("patron", 0)) == 0

## `shows`, worked out once per simulation tick for each thing: in a crowded battle
## dozens of the player's units ask about the same enemy in the same tick, and the
## answer cannot change until the fog and the units move again.
func shows_now(thing: Dictionary) -> bool:
	var tick: int = w.sim_tick * 4096 + _refreshes   # a new tick, or a new look at the map, asks again
	if int(thing.get("_shows_tick", -1)) == tick:
		return thing._shows
	var seen_now := shows(thing)
	thing._shows_tick = tick
	thing._shows = seen_now
	return seen_now

## Whether the player may see (and so target or click) `thing`, a unit or building.
func shows(thing: Dictionary) -> bool:
	if not enabled or friendly(int(thing.owner)):
		return true
	if thing.get("is_building", false):
		return thing.get("seen", false)
	if preload("res://scripts/war_tools.gd").is_submarine(thing):
		return preload("res://scripts/war_tools.gd").submarine_detected(w, 0, thing)
	if watches(thing.node.position) and not _ridge_hidden.has(thing.node.get_instance_id()):
		return true
	return preload("res://scripts/war_tools.gd").sensed(w, 0, thing)   # radars, airborne warning, submarine hunters

## Whether some observer of the player's side has a line of sight to `pos` over the hills (tactics_terrain.gd).
func _has_ground_los(pos: Vector3) -> bool:
	var Terrain := preload("res://scripts/tactics_terrain.gd")
	for o in _observers:
		var at: Vector3 = o[0]
		if Vector2(at.x - pos.x, at.z - pos.z).length() > float(o[1]):
			continue
		if bool(o[2]) or Terrain.los_clear(w, at, pos, false):
			return true
	return false

func _gather_observers() -> void:
	_observers.clear()
	for u in w.units:
		if not u.dead and friendly(int(u.owner)):
			_observers.append([u.node.position, sight_of(u), u.get("fly", false) or u.get("garrison_building") != null])
	for b in w.buildings:
		if not b.dead and friendly(int(b.owner)):
			_observers.append([b.root.position, float(BUILDING_SIGHT.get(b.key, b.footprint * 0.5 + 28.0)) * (0.70 if b.get("blackout", false) else 1.0), b.key in BUILDING_SIGHT])
	if w.get("space") != null:
		for rev in w.space.reveals:
			_observers.append([rev.at, float(rev.radius), true])

func sight_of(u: Dictionary) -> float:
	var base_s := float(u.get("_sight_base", -1.0))
	if base_s < 0.0:
		if u.key in Forces.INDIRECT:
			base_s = SPOTTER_SIGHT
		elif Forces.SIGHT.has(u.key):
			base_s = float(Forces.SIGHT[u.key])
		elif u.key in SPOTTED:
			base_s = SPOTTER_SIGHT
		else:
			# (a winged bomb flies much farther than its aircraft sees the ground: beyond AIR_WATCH someone must spot the target)
			base_s = maxf(float(SIGHT.get(u.key, 34)), minf(float(u.get("aggro", 0.0)), AIR_WATCH) if u.get("fly", false) else float(u.get("aggro", 0.0)) * 1.1)
		u._sight_base = base_s
	return base_s * TacticsTerrain.sight_mult(w, u)

func update(delta: float) -> void:
	if not enabled:
		return
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = TICK
	refresh()

## Recomputes what the player's side sees, shows and hides the enemy, and
## repaints the fog.
func refresh() -> void:
	_refreshes = (_refreshes + 1) % 4096
	# Buildings do not move: their sight is stamped again only when the set of friendly buildings changes.
	var key := _building_key()
	if key != _static_key or _static_seen.size() != seen.size():
		_static_key = key
		seen.fill(0)
		for b in w.buildings:
			if not b.dead and friendly(int(b.owner)):
				var bs := float(BUILDING_SIGHT.get(b.key, b.footprint * 0.5 + 28.0)) * (0.70 if b.get("blackout", false) else 1.0)
				_stamp(b.root.position, bs)
		_static_seen = seen.duplicate()
	else:
		seen = _static_seen.duplicate()
	# Units standing in the same cell with the same reach stamp the same disc: a
	# crowded battle stamps each disc once (the result is the same).
	var stamped := {}
	for u in w.units:
		if not u.dead and friendly(int(u.owner)):
			var p: Vector3 = u.node.position
			var reach := sight_of(u)
			var disc := Vector3i(int(floor((p.x - origin.x) / CELL)), int(floor((p.z - origin.y) / CELL)), int(ceil(reach / CELL)))
			if stamped.has(disc):
				continue
			stamped[disc] = true
			_stamp(p, reach)
	# A reconnaissance satellite's pass (space.gd).
	if w.get("space") != null:
		for r in w.space.reveals:
			_stamp(r.at, float(r.radius))
	# A CIA network deep enough puts a nation's buildings on the map.
	var e = w.get("espionage")
	for b in w.buildings:
		if b.dead or friendly(int(b.owner)):
			continue
		if not b.get("seen", false) and (seen[maxi(index(b.root.position), 0)] == 1 or (e != null and float(e.intel.get(int(b.owner), 0.0)) >= 10.0)):
			b.seen = true
			var i := index(b.root.position)
			if i >= 0: explored[i] = 1
		var show: bool = b.get("seen", false)
		if b.root.visible != show:
			b.root.visible = show
	_gather_observers()
	_ridge_hidden.clear()
	for u in w.units:
		if u.dead or friendly(int(u.owner)):
			continue
		var show := preload("res://scripts/war_tools.gd").submarine_detected(w, 0, u) if preload("res://scripts/war_tools.gd").is_submarine(u) else watches(u.node.position)
		if show and not u.get("fly", false) and not u.get("naval", false) and not _has_ground_los(u.node.position):
			_ridge_hidden[u.node.get_instance_id()] = true
			show = false
		if u.get("garrison_building") != null:
			show = false   # inside a building: not drawn
		if u.node.visible != show:
			u.node.visible = show
			if not show:
				u.selected = false
	# Deposits on land never seen are not shown. That changes only with the explored map.
	if explored != _deposits_explored or w.deposits.size() != _deposits_count:
		_deposits_explored = explored.duplicate()
		_deposits_count = w.deposits.size()
		for dep in w.deposits:
			var under_rig: bool = dep.get("water", false) and dep.get("extractor") != null and not dep.extractor.dead
			var known := charted(dep.pos) and not under_rig
			if dep.node.visible != known:
				dep.node.visible = known
	# Stagger rival scouting across ticks to avoid 1s frame spikes.
	_scout()
	_paint()

## Once a second: what each rival's forces see, as a map of cells (rival_seen),
## and the player's buildings inside it become known to that rival.
func _scout() -> void:
	var n_count := int(w.map.nations.size())
	if n_count <= 1:
		return
	var batch: Array = []
	for _step in range(mini(2, n_count - 1)):
		_scout_cursor = (_scout_cursor % (n_count - 1)) + 1
		var owner := _scout_cursor
		if not friendly(owner) and not owner in batch:
			batch.append(owner)
			var cells: PackedByteArray = rival_seen.get(owner, PackedByteArray())
			if cells.size() != n * n:
				cells.resize(n * n)
			cells.fill(0)
			rival_seen[owner] = cells
	if batch.is_empty():
		return
	var stamped := {}   # (owner, cell, reach) already stamped: a crowd stamps each disc once
	for u in w.units:
		if u.dead:
			continue
		var owner := int(u.owner)
		if not (owner in batch):
			continue
		var cells: PackedByteArray = rival_seen[owner]
		var c := int(floor((u.node.position.x - origin.x) / CELL))
		var r := int(floor((u.node.position.z - origin.y) / CELL))
		var reach := int(ceil(sight_of(u) / CELL))
		var disc := Vector4i(owner, c, r, reach)
		if stamped.has(disc):
			continue
		stamped[disc] = true
		for off in _mask(reach):
			var x: int = c + off.x
			var z: int = r + off.y
			if x >= 0 and z >= 0 and x < n and z < n:
				cells[z * n + x] = 1
	for b in w.buildings:
		if b.dead or b.owner != 0:
			continue
		var i := index(b.root.position)
		if i < 0:
			continue
		for owner in batch:
			if rival_seen[owner][i] == 1:
				if not b.has("known_by"):
					b.known_by = {}
				b.known_by[owner] = true

## Whether rival `owner` knows of building `b` (rivals know each other's; the
## player's they must find, its capital excepted).
func rival_knows(owner: int, b: Dictionary) -> bool:
	if not enabled or int(b.owner) != 0 or b.key == "hq":
		return true
	return b.get("known_by", {}).has(owner)

## Whether a rival's long-range weapon may fire at the player's unit `target`:
## one of the rival's own units must see it (a spotter): its sight map, a second old.
func rival_spots(owner: int, target: Dictionary) -> bool:
	if not enabled or int(target.owner) != 0:
		return true
	var cells = rival_seen.get(owner)
	var i := index(target.node.position)
	return cells != null and i >= 0 and cells[i] == 1

func _stamp(p: Vector3, radius: float) -> void:
	var c := int(floor((p.x - origin.x) / CELL))
	var r := int(floor((p.z - origin.y) / CELL))
	for off in _mask(int(ceil(radius / CELL))):
		var x: int = c + off.x
		var z: int = r + off.y
		if x < 0 or z < 0 or x >= n or z >= n:
			continue
		var i := z * n + x
		seen[i] = 1
		explored[i] = 1

func _mask(cells: int) -> Array:
	if not _masks.has(cells):
		var out := []
		for dz in range(-cells, cells + 1):
			for dx in range(-cells, cells + 1):
				if dx * dx + dz * dz <= cells * cells:
					out.append(Vector2i(dx, dz))
		_masks[cells] = out
	return _masks[cells]

## A number that changes when a friendly building is added, lost or passes to another side.
func _building_key() -> int:
	var h := 0
	var count := 0
	for b in w.buildings:
		if not b.dead and friendly(int(b.owner)):
			count += 1
			var bo := 131 if b.get("blackout", false) else 0
			h = (h + int(b.root.get_instance_id()) + bo) & 0xffffffffffff
	return h * 1024 + count

func _paint() -> void:
	# Nothing the player can see has changed since the last repaint: the texture is already right.
	if seen == _painted_seen and explored == _painted_explored:
		return
	# Reuse the CPU image. Packed comparisons skip unchanged blocks in native
	# code, while the first paint and dense changes still cover the full map.
	var data := image.get_data()
	var first := _painted_seen.size()!=seen.size() or _painted_explored.size()!=explored.size()
	var dark := int(UNEXPLORED * 255.0)
	var grey := int(EXPLORED * 255.0)
	const BLOCK := 256
	for start in range(0,n*n,BLOCK):
		var end := mini(start+BLOCK,n*n)
		if not first and seen.slice(start,end)==_painted_seen.slice(start,end) and explored.slice(start,end)==_painted_explored.slice(start,end):
			continue
		for i in range(start,end):
			data[i*2+1] = 0 if seen[i]==1 else (grey if explored[i]==1 else dark)
	_painted_seen = seen.duplicate()
	_painted_explored = explored.duplicate()
	image.set_data(n, n, false, Image.FORMAT_LA8, data)
	texture.update(image)

func capture() -> Dictionary:
	return {"explored": Marshalls.raw_to_base64(explored.compress(FileAccess.COMPRESSION_DEFLATE)), "size": explored.size(),
		"seen_buildings": w.buildings.filter(func(b): return not b.dead and b.get("seen", false)).map(func(b): return [b.root.position.x, b.root.position.z]),
		"known_by_rivals": w.buildings.filter(func(b): return not b.dead and not b.get("known_by", {}).is_empty()).map(func(b): return [b.root.position.x, b.root.position.z, b.known_by.keys()])}

func restore(data: Dictionary) -> void:
	explored.fill(0)
	if data.is_empty():
		refresh()
		return
	var raw: PackedByteArray = Marshalls.base64_to_raw(str(data.get("explored", "")))
	var size := int(data.get("size", 0))
	if size == n * n and not raw.is_empty():
		explored = raw.decompress(size, FileAccess.COMPRESSION_DEFLATE)
	for spot in data.get("known_by_rivals", []):
		for b in w.buildings:
			if not b.dead and absf(b.root.position.x - float(spot[0])) < 0.5 and absf(b.root.position.z - float(spot[1])) < 0.5:
				b.known_by = {}
				for o in spot[2]: b.known_by[int(o)] = true
	for spot in data.get("seen_buildings", []):
		for b in w.buildings:
			if not b.dead and absf(b.root.position.x - float(spot[0])) < 0.5 and absf(b.root.position.z - float(spot[1])) < 0.5:
				b.seen = true
	refresh()

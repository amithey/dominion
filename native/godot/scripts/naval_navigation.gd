extends RefCounted
const STEP := 10.0
const OPEN_SEA := 240.0   ## metres of navigable sea beyond each edge of the map
var world: Node
var grid := AStarGrid2D.new()
var half := 0.0
var open: Array[Vector2i] = []

func setup(w: Node) -> void:
	world = w
	# The sea goes on past the edge of the map: the grid does too, so a ship can
	# always sail round the island even where the land runs up to the map's edge.
	half = float(w.map.mapSize)*0.5 + OPEN_SEA
	var n := floori(half*2/STEP)
	grid.region = Rect2i(0,0,n,n)
	grid.cell_size = Vector2(STEP,STEP)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	for z in range(n):
		for x in range(n):
			var id := Vector2i(x,z)
			var p := point(id)
			var wet := true
			for offset in [Vector3.ZERO,Vector3(8,0,0),Vector3(-8,0,0),Vector3(0,0,8),Vector3(0,0,-8)]:
				if not w.is_water(p+offset):
					wet = false
			grid.set_point_solid(id,not wet)
			if wet:
				open.append(id)
	_find_seas()

var _sea := {}      # sea cell -> which body of water it belongs to

## A lake and the ocean are different waters: a route between them is refused at once. (Searching the whole ocean for one, every
## second for every ship that wanted it, was a jolt a second.)
func _find_seas() -> void:
	var count := 0
	for first in open:
		if _sea.has(first): continue
		count += 1
		_sea[first] = count
		var edge: Array[Vector2i] = [first]
		while not edge.is_empty():
			var at: Vector2i = edge.pop_back()
			for d: Vector2i in [Vector2i(1,0),Vector2i(-1,0),Vector2i(0,1),Vector2i(0,-1)]:
				var next := at+d
				if _sea.has(next) or not grid.is_in_boundsv(next) or grid.is_point_solid(next): continue
				_sea[next] = count
				edge.append(next)

func point(id: Vector2i) -> Vector3:
	return Vector3(-half+(id.x+0.5)*STEP,0,-half+(id.y+0.5)*STEP)

## The sea cell nearest to `p`, looked for outwards from it. (It used to measure every cell of the sea, for both ends of every route.)
func nearest(p: Vector3) -> Vector2i:
	var n := grid.region.size.x
	var at := Vector2i(clampi(floori((p.x+half)/STEP),0,n-1),clampi(floori((p.z+half)/STEP),0,n-1))
	if not grid.is_point_solid(at):
		return at
	var best := Vector2i(-1,-1)
	var d := INF
	if open.is_empty():
		return best
	for ring in range(1,n):
		if (ring-0.5)*STEP>d:
			break
		for k in range(-ring,ring+1):
			for id: Vector2i in [at+Vector2i(k,-ring),at+Vector2i(k,ring),at+Vector2i(-ring,k),at+Vector2i(ring,k)]:
				if id.x<0 or id.y<0 or id.x>=n or id.y>=n or grid.is_point_solid(id):
					continue
				var q := point(id)
				var dist := Vector2(q.x-p.x,q.z-p.z).length()
				if dist<d:
					d = dist
					best = id
	return best

func route(from: Vector3, to: Vector3) -> PackedVector3Array:
	var a := nearest(from)
	var b := nearest(to)
	var result := PackedVector3Array()
	if a.x < 0 or b.x < 0:
		return result
	if _sea[a] != _sea[b]:
		return result
	for id in grid.get_id_path(a,b):
		result.append(point(id))
	return result

func move(u: Dictionary, goal: Vector3, delta: float) -> void:
	u.repath -= delta
	if u.path.is_empty() or u.path_goal.distance_to(goal)>8.0:
		if u.repath <= 0:
			u.path = route(u.node.position,goal)
			u.path_goal = goal
			u.repath = 1.0
			# The route ends at the grid point nearest the goal (up to ~11 m off):
			# the last leg goes to the goal itself when it is open water, so a
			# ship arrives where it was sent and a sea drone reaches its target.
			if not u.path.is_empty() and world.is_water(goal):
				u.path[u.path.size()-1] = goal
			# Sent to a lake or behind a land bridge: she says so and is free again, instead of waiting for ever.
			if u.path.is_empty() and u.target != null and u.get("enemy") == null and not open.is_empty():
				u.target = null
				if int(u.owner) == 0 and world.game_time - float(u.get("no_route_told", -99.0)) > 20.0:   # (a patrol asks again and again)
					u.no_route_told = world.game_time
					world.hud.notice("No sea route to that spot: land lies between.")
	if u.path.is_empty():
		u.moving = false
		u.sailing_speed = 0.0
		u.yaw_rate = 0.0
		world.place_on_ground(u,u.node.position)
		return
	while u.path.size()>1 and Vector2(u.path[0].x-u.node.position.x,u.path[0].z-u.node.position.z).length()<6:
		u.path.remove_at(0)
	var to: Vector3 = u.path[0]-u.node.position
	to.y = 0
	if u.path.size()==1 and to.length()<4:
		u.target = null   # she carries the last of her way past the mark (world.sea_glide)
		world.place_on_ground(u,u.node.position)
		return
	var desired := atan2(to.x,to.z)
	var best := desired
	var score := INF
	# Scan all headings instead of giving up when the bow touches shallow water.
	for i in range(24):
		var angle := desired+i*TAU/24
		var dir := Vector3(sin(angle),0,cos(angle))
		if not world.is_water(u.node.position+dir*maxf(5,u.length*0.6)):
			continue
		var cost := absf(angle_difference(desired,angle))+absf(angle_difference(u.heading,angle))*0.15
		if cost < score:
			score = cost
			best = angle
	# A ship is steered by water flowing past her rudder and she has a great deal of mass: a long hull answers the helm
	# slowly, and hardly at all without way on; she gathers speed slowly and carries it (a patrol boat is at speed in two
	# seconds and turns on the spot, a carrier needs seven and a wide sweep).
	var hull: float = maxf(float(u.get("length",12.0)),4.0)
	var cruise: float = u.speed*0.8
	var way: float = clampf(float(u.get("sailing_speed",0.0))/maxf(cruise,0.1),0.0,1.0)
	var helm: float = clampf(9.0/hull,0.35,0.9)*(0.45+0.55*way)
	var old_heading: float = u.heading
	u.heading = rotate_toward(u.heading,best,delta*helm)
	u.yaw_rate = angle_difference(old_heading,u.heading)/maxf(delta,0.0001)
	var direction := Vector3(sin(u.heading),0,cos(u.heading))
	# Ease into motion, slow during a sharp turn and brake before the final waypoint.
	var alignment := clampf(cos(angle_difference(u.heading,best)),0.25,1.0)
	var gain: float = clampf(4.0/hull,0.14,0.55)
	var stopping: float = cruise/(3.2*gain)
	var braking: float = minf(1.0,to.length()/maxf(16.0,stopping*1.6)) if u.path.size()==1 else 1.0
	var wanted: float = cruise*alignment*braking if score<INF else 0.0
	var now: float = float(u.get("sailing_speed",0.0))
	u.sailing_speed = move_toward(now,wanted,cruise*gain*(1.0 if wanted>now else 1.6)*delta)
	var next: Vector3 = u.node.position+direction*u.sailing_speed*delta
	# Old saves may contain a ship in shallows accepted by the previous mover.
	# Permit only motion toward deeper water until it reaches safe depth again.
	var depth_now: float = world.height_at(u.node.position.x,u.node.position.z)
	var depth_next: float = world.height_at(next.x,next.z)
	var escaping: bool = not world.is_water(u.node.position) and depth_next<depth_now and depth_next<float(world.map.seaLevel)-0.2
	u.moving = score < INF and (world.is_water(next) or escaping) and world.is_water(next+direction*maxf(3,u.length*0.45))
	if not u.moving:
		u.sailing_speed = 0.0
	if u.moving and not preload("res://scripts/war_costs.gd").travel(world, u, u.node.position, next):
		u.moving = false
		u.sailing_speed = 0.0
	world.place_on_ground(u,next if u.moving else u.node.position)

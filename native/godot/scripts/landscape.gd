extends RefCounted
## Visual climate. The simulation's geography, clearance keys and yields stay intact.
const DRY := ["gulf","red_sea","middle_east"]
const WARM := ["atolls","archipelago","ten_isles"]
const COOL := ["highlands","great_lakes","europe"]

static func climate(key: String) -> Vector3:
	# baseline aridity, snowfall potential, tropical water clarity
	if key in DRY:
		return Vector3(.91,.04,.58)
	if key in WARM:
		return Vector3(.24,.03,1)
	if key in COOL:
		return Vector3(.27,1,0)
	if key=="steppe":
		return Vector3(.66,.75,.05)
	return Vector3(.35,.86,.32)

static func field(w: Object) -> PackedColorArray:
	# Vertex colour channels carry dry soil, woodland litter and concavity.
	# Litter stays after a clearing. Only the initial map seeds this field.
	var n: int = w.grid_size
	var colors := PackedColorArray()
	colors.resize(n*n)
	var moisture := FastNoiseLite.new()
	moisture.seed = 3721
	moisture.frequency = .008
	moisture.fractal_octaves = 3
	var base: float = w.climate.x
	var levels: PackedFloat32Array = w.heights
	var sea: float = w.map.seaLevel
	for row in n:
		for col in n:
			var i := row*n+col
			var h := levels[i]-sea
			var bowl := 0.0
			if row>0 and col>0 and row<n-1 and col<n-1:
				bowl = (levels[i-1]+levels[i+1]+levels[i-n]+levels[i+n])*.25-levels[i]
			var dry := base + .43*moisture.get_noise_2d(col*w.grid_step,row*w.grid_step)
			dry -= .18*(1.0-smoothstep(.5,3.0,h)) + clampf(bowl,-.13,.13)
			colors[i] = Color(clampf(dry,0,1),0,clampf(.5+bowl,0,1),1)
	var radius: float = 7.5/w.grid_step
	var extent := ceili(radius)
	for t in w.map.trees:
		var p: Vector2 = (Vector2(t.x,t.z)-w.grid_origin)/w.grid_step
		for row in range(maxi(0,roundi(p.y)-extent),mini(n,roundi(p.y)+extent+1)):
			for col in range(maxi(0,roundi(p.x)-extent),mini(n,roundi(p.x)+extent+1)):
				var i := row*n+col
				var cover := 1.0-smoothstep(0.0,radius,p.distance_to(Vector2(col,row)))
				var c := colors[i]
				c.g = minf(1.0,c.g+cover*.85)
				colors[i] = c
	return colors

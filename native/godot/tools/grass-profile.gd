extends SceneTree
## Deterministic archipelago fixture, mixed slope, soil and shoreline.
const World := preload("res://scripts/world.gd")
func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var w := World.new()
	w.map = {"mapSize":640,"seaLevel":0.0}
	w.grid_size = 321
	w.grid_step = 2.0
	w.grid_origin = Vector2(-320,-320)
	w.noise_texture = NoiseTexture2D.new()
	w.noise_texture.noise = FastNoiseLite.new()
	w.quality = "balanced"
	for i in range(w.grid_size*w.grid_size):
		var x := float(i%321)
		var z := floorf(float(i)/321)
		w.heights.append(1.0+sin(x*.08)*6.+cos(z*.16)*5.)
		w.terrain_field.append(Color(.47+.42*sin(x*.08),.41+.4*cos(z*.24),0))
		w.tracks_mask.append(255 if i%17==0 else 0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 433
	for spacing in [1.,2.,4.,1.25]:
		w.grid_step = spacing
		for j in 20000:
			var x := rng.randf_range(-330,1000)
			var z := rng.randf_range(-330,1000)
			var e: float = spacing
			var expected := Vector3(w.height_at(x-e,z)-w.height_at(x+e,z),2.*e,w.height_at(x,z-e)-w.height_at(x,z+e)).normalized()
			if w.normal_at(x,z)!=expected:
				print("MISMATCH ",x," ",z," ",spacing)
				w.free()
				quit(1)
				return
	w.grid_step = 2.
	var times := []
	for n in 4:
		var t := Time.get_ticks_usec()
		w.build_grass()
		var elapsed := (Time.get_ticks_usec()-t)*.001
		if n>0: times.append(elapsed)
		var total := 0
		var checksum := 0
		for patch in w.grass_nodes:
			var count: int = patch.multimesh.instance_count
			total += count
			checksum = hash([checksum,count,patch.get_meta("cell_center")])
			patch.free()
		w.grass_nodes.clear()
		w.grass_cells.clear()
		if total!=23023 or checksum!=3851001327:
			w.free()
			quit(1)
			return
		print("GRASS ",n," total=",total," layout=",checksum," ms=",elapsed)
	times.sort()
	print("GRASS median ms=",times[1])
	print("GRASS_PROFILE PASS")
	w.free()
	quit()

extends SceneTree
## Compare every pixel with a full repaint, including partial blocks and reset.
const Fog := preload("res://scripts/fog_of_war.gd")
class Fixture extends Node:
	var match_config := {}
	var map := {"mapSize":1920}
	var buildings := []

func _initialize() -> void:
	var w := Fixture.new()
	var f := Fog.new(w)
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var cells: int = f.n*f.n
	var full := 0
	var incremental := 0
	var failures := 0
	var expected := Image.create(f.n,f.n,false,Image.FORMAT_LA8)
	var reference := ImageTexture.create_from_image(expected)
	for step in 80:
		if step==40:
			f.explored.fill(0)
			f.seen.fill(0)
		elif step!=41:
			var start := rng.randi_range(0,cells-1)
			for j in (cells if step%25==0 else 43):
				var idx := (start+j)%cells
				f.seen[idx] = 1-f.seen[idx]
				f.explored[idx] = 1
		var t := Time.get_ticks_usec()
		f._paint()
		incremental += Time.get_ticks_usec()-t
		t = Time.get_ticks_usec()
		var data := PackedByteArray()
		data.resize(cells*2)
		var dark := int(Fog.UNEXPLORED*255)
		var grey := int(Fog.EXPLORED*255)
		for i in cells:
			data[i*2+1] = 0 if f.seen[i]==1 else (grey if f.explored[i]==1 else dark)
		expected.set_data(f.n,f.n,false,Image.FORMAT_LA8,data)
		reference.update(expected)
		full += Time.get_ticks_usec()-t
		if f.image.get_data()!=data:
			failures += 1
	w.free()
	print("FOG PAINT full=",full," us incremental=",incremental," us, ",failures," failures")
	quit(int(failures>0))

extends SceneTree
const MapList := preload("res://scripts/map_catalogue.gd")
const Setup := preload("res://scripts/match_setup.gd")
const Climate := preload("res://scripts/landscape.gd")
const Topography := preload("res://scripts/topography.gd")
var map: Dictionary
var grid_size: int
var grid_origin: Vector2
var grid_step: float
var climate: Vector3
var heights: PackedFloat32Array

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/map-seed1.json"))
	var passed := 0
	for key in MapList.KEYS:
		map = source.duplicate(true)
		Setup.apply(map,Setup.normalize({"map":key,"seed":7,"players":3,"nation":0}))
		var grid: Dictionary = map.grid
		grid_size = grid.size
		grid_step = grid.step
		grid_origin = Vector2(grid.origin[0],grid.origin[1])
		heights = PackedFloat32Array(grid.heightsCm)
		for i in heights.size():
			heights[i] = maxf(-36.0,heights[i]*.01)
		Topography.refine(heights,grid_size,map.seaLevel)
		heights = Topography.heights()
		preload("res://scripts/hills.gd").apply(heights,grid_size,grid_step,grid_origin,map.seaLevel,map)
		var old := heights.duplicate()
		climate = Climate.climate(key)
		var start := Time.get_ticks_usec()
		var field := Climate.field(self)
		var cost := (Time.get_ticks_usec()-start)/1000.0
		var valid := field.size()==grid_size*grid_size and old==heights and field==Climate.field(self)
		for c in field:
			if not (c.r>=0 and c.g>=0 and c.b>=0 and c.r<=1 and c.g<=1 and c.b<=1):
				valid = false
				break
		if valid:
			passed += 1
		print(key," valid=",valid," vertices=",field.size()," ms=",cost)
	print("LANDSCAPE ",passed,"/",MapList.KEYS.size())
	print("LANDSCAPE PASS" if passed==MapList.KEYS.size() else "LANDSCAPE FAIL")
	quit(0 if passed==MapList.KEYS.size() else 1)

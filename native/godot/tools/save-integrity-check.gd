extends SceneTree
## Preflight only. No player files, live world or restore calls.
const Save := preload("res://scripts/save.gd")

func _initialize() -> void:
	var base := {"format":"dominion-save","map":"test","game_time":0,
		"ai":[],"economy":{"res":{"money":3},"civilians":20},"buildings":[],"units":[],"edges":[],
		"camera":{"focus":[0,0,0],"yaw":0,"pitch":.5,"dist":90},
		"diplomacy":{"score":[[0]],"war":[[false]],"alliance":[[false]],"pact":[[false]],"nap":[[false]]}}
	var invalid := [{"game_time":-1},{"game_time":INF},{"game_time":"later"},{"match_config":[]},
		{"economy":{"res":{"money":null},"civilians":20}},{"ai":[{}]},{"buildings":[null]},
		{"units":[{"key":"worker","pos":[0,0],"owner":0,"hp":10,"heading":0,"target":null}]},
		{"edges":[{"a":[1],"b":[2,3],"kind":"road","owner":0,"half":[1,1]}]}]
	var failed := 0
	for patch in invalid:
		var sample := base.duplicate(true)
		sample.merge(patch,true)
		if Save.problem_with(sample)=="":
			print("Accepted damaged record: ",patch)
			failed += 1
	for key in base.diplomacy:
		var sample := base.duplicate(true)
		sample.diplomacy[key] = [null]
		if Save.problem_with(sample)=="":
			failed += 1
	if Save.problem_with(JSON.parse_string(JSON.stringify(base)))!="":
		failed += 1
	print("SAVE INTEGRITY: ",invalid.size()+6," checks, ",failed," failures")
	quit(int(failed>0))

extends SceneTree
## Run from the Godot project with --headless --script res://tools/audit-audio.gd.
const Kit := preload("res://tools/audit_kit.gd")
const Mixer := preload("res://scripts/soundscape.gd")
const Nations := preload("res://scripts/nation_registry.gd")

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var k := Kit.new(self,"audio")
	var w: Node = await k.boot({"map":"island","players":3,"nation":0},"easy",false)
	if w == null:
		quit(k.finish())
		return
	var a: Node = w.audio.scene_mix
	var coverage := PackedStringArray(["object,id,profile,detail"])
	for key in a.bank:
		var stream: AudioStreamWAV = a.bank[key]
		k.expect(stream != null and stream.get_length() > .05,"asset",key)
		if key in Mixer.LOOPS or key in Mixer.LEGACY:
			k.expect(stream.loop_mode != AudioStreamWAV.LOOP_DISABLED,"loop",key)
	for bus in Mixer.BUSES:
		var idx := AudioServer.get_bus_index(bus)
		k.expect(idx > 0 and AudioServer.get_bus_send(idx) == ("Master" if bus=="Notifications" else "SFX"),"bus",bus)
		var old: float = w.menu._bus_volume(bus)
		w.menu._set_bus_volume(bus,0)
		k.expect(AudioServer.is_bus_mute(idx),"mute",bus)
		w.menu._set_bus_volume(bus,old)
	var master: float = w.menu._bus_volume("Master")
	for preset in w.menu.MIX_PRESETS:
		w.menu._apply_mix(preset)
		k.expect(w.menu._bus_volume("Master")==master and w.menu._bus_volume("Music")==w.menu.MIX_PRESETS[preset][0],"preset",preset)
	w.menu.settings_tab = "sound"
	w.menu.open_settings()
	await k.frames()
	k.expect(w.menu._panel.find_children("*","HSlider",true,false).size() >= 9,"menu","volume controls")
	w.menu.close()
	var snapshot: Dictionary = JSON.parse_string(JSON.stringify(w.saves.capture()))
	w.clear_match()
	w.cam_focus = w.start
	w.cam_dist = 80
	w.road_traffic = false
	for key in w.unit_defs:
		var u: Dictionary = w.spawn_unit(key,w.start,0)
		u.moving = true
		if u.get("fly",false):
			u.air_state = "ready"
		u.selected = true
		u.node.show()
		var kind := Mixer.family(key,w)
		a.scan()
		var loop: String = a.surface(w.start) if kind=="foot" else kind
		coverage.append("unit,%s,%s,%s" % [key,kind,loop if kind!="foot" else "surface"])
		var played: bool = a.active.values().any(func(g): return g.key==loop and g.player.playing and g.player.stream==a.bank[loop])
		k.expect(played and kind in Mixer.MOTIFS,"unit",key,kind+" / "+loop)
		u.moving = false
		a.scan()
		if kind=="jet":
			for state in ["taxi_out","takeoff","landing","taxi_in","parked"]:
				u.air_state = state
				a.scan()
				k.expect(a.active.values().any(func(g): return g.key=="jet")== (state!="parked"),"flight",key+" "+state)
		if kind=="foot":
			k.expect(not a.active.values().any(func(g): return g.bus=="Footsteps"),"stop",key)
		u.dead = true
		a.scan()
		k.expect(a.active.size()==1,"removed",key)
		u.node.queue_free()
		w.units.clear()
	for key in w.building_defs:
		var role := Mixer.facility(key)
		coverage.append("building,%s,%s,activity" % [key,role])
		k.expect((role=="city" and w.ambience._city_player.stream!=null) or a.bank.has(role),"building",key,role)
	var test_node := Node3D.new()
	w.add_child(test_node)
	test_node.position = w.start
	var b := {"node":test_node,"root":test_node,"key":"powerPlant","owner":0,"dead":false,"built":false,"builders":1,"queue":[],"is_building":true}
	w.buildings.append(b)
	for phase in ["build","grid","repair","fire"]:
		if phase=="grid":
			b.built = true
		if phase=="repair":
			b.repairing = true
			a.repair_tick(b)
		if phase=="fire":
			b.fire = 1.0
		a.scan()
		k.expect(a.active.values().any(func(g): return g.key==phase),"site",phase)
	w.buildings.clear()
	test_node.queue_free()
	var original_id: String = w.map.nations[0].id
	for country in Nations.ORDER:
		var id: String = country.DATA.id
		w.map.nations[0].id = id
		var lang := Mixer.Radio.language(id,true)
		coverage.append("nation,%s,%s,system voice" % [id,lang])
		k.expect(Mixer.Radio.LANG.has(id) and not Mixer.Radio.line(lang,false,0).is_empty() and not Mixer.Radio.line(lang,true,2).is_empty() and Mixer.Radio.language(id,false)=="en","nation",id,lang)
	w.map.nations[0].id = original_id
	var tank: Dictionary = w.spawn_unit("tank",w.start,1)
	tank.node.hide()
	a.scan()
	k.expect(a.active.size()==1,"fog","hidden unit")
	tank.node.show()
	tank.owner = 0
	tank.moving = true
	for i in 100:
		var other := tank.duplicate(false)
		w.units.append(other)
	a.scan()
	k.expect(a.active.size()==2,"budget","100 co-located vehicles share a loop")
	w.cam_dist = 340
	a.scan()
	k.expect(a.active.is_empty(),"zoom","no strategic loops")
	var groups := {}
	for i in 50:
		a.collect(groups,"jet",w.start+Vector3(i*45,0,0),"Vehicles",-18,1,1)
	a.mix(groups,1)
	k.expect(a.active.size()==Mixer.LIMIT,"budget","bounded sources")
	a.reset()
	k.expect(a.active.is_empty() and not a.pool.any(func(p): return p.playing),"reset","stop all")
	for p in [w.audio._wind,w.audio._surf,w.ambience._city_player,w.ambience._nature_player,w.ambience._strat_player,w.ambience._crisis_player]:
		k.expect(p.stream.loop_mode != AudioStreamWAV.LOOP_DISABLED,"ambient",p.stream.resource_path)
	w.units.resize(1)
	w.saves.restore(snapshot)
	k.expect(a.active.is_empty() and w.audio._battle_hold==0,"reload","no stale loops or combat")
	await k.frames(4)
	var report := FileAccess.open("res://build/audio-coverage.csv",FileAccess.WRITE)
	if report != null:
		report.store_string("\n".join(coverage)+"\n")
		report.close()
	k.clean("runtime","soundscape")
	quit(k.finish())

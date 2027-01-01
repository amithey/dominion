extends RefCounted
static func request(w: Node, entities: Array) -> void:
	var count := 0
	var burning := 0
	for e in entities:
		if e.owner==0 and not e.dead and e.hp<e.max_hp and (e.get("is_building",false) or e.vehicle):
			if float(e.get("fire", 0.0)) > 0.001:
				burning += 1
				continue
			e.repairing = true
			count += 1
	if burning > 0 and count == 0:
		w.hud.notice("Cannot repair burning structures until the fire is extinguished (build Fire Stations).")
		return
	w.hud.notice("Repair ordered for %d assets. $0.25 per HP; pauses while moving or under attack." % count)
static func update(w: Node, delta: float) -> void:
	_mend(w, w.units, delta)
	_mend(w, w.buildings, delta)

static func _mend(w: Node, list: Array, delta: float) -> void:
	for e in list:
		if not e.get("repairing",false) or e.dead:
			continue
		if e.hp>=e.max_hp:
			e.repairing = false
			if e.get("is_building", false):
				preload("res://scripts/building_fires.gd").sync_damage_state(w, e)
				if w.get("wounds") != null: w.wounds.mended(e)
			continue
		if float(e.get("fire", 0.0)) > 0.001 or e.get("moving",false) or e.get("enemy")!=null or w.game_time-e.get("last_hit",-100.0)<6 or not e.get("supplied",true) or w.disabled(e):
			continue
		var amount := minf(e.max_hp-e.hp,e.max_hp*0.025*delta*preload("res://scripts/additional_factions.gd").construction_mult(w, int(e.owner)) * preload("res://scripts/construction.gd").repair_rate(e))
		var cost := amount * 0.25
		if e.owner == 0:
			if not w.economy.pay({"money": cost}): continue
		else:
			var nation = w.market.ai_nation(int(e.owner))
			if nation == null or nation.defeated or nation.money < cost: continue
			nation.money -= cost
		e.hp += amount
		if w.get("audio") != null:
			w.audio.scene_mix.repair_tick(e)
		if e.get("is_building", false):
			preload("res://scripts/building_fires.gd").sync_damage_state(w, e)
			if w.get("wounds") != null: w.wounds.mended(e)

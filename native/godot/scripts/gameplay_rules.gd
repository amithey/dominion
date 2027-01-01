extends RefCounted
## Native balancing and offshore rules, applied to every campaign export.
static func apply(w: Node) -> void:
	# Artillery reaches three hexes (a hex is radius * sqrt 3 across).
	var three_hexes: float = float(w.map.logistics.hexRadius) * sqrt(3.0) * 3.0
	for entry in [["artillery", three_hexes], ["mlrs", three_hexes * 7.0 / 6.0], ["aaVehicle", 65.0], ["samLauncher", 115.0]]:   # (a rocket launcher outreaches a howitzer: three and a half hexes against three; HIMARS four)
		w.unit_defs[entry[0]].range = entry[1]
		w.unit_defs[entry[0]].aggro = entry[1] * 1.15
	w.damage_profile.samSite = {"air": 2.0}
	w.building_defs.bunker.desc = "Strongpoint: machine guns hit enemy ground forces within 2 hexes. It takes a third of ground fire; friendly troops beside it take half."
	w.building_defs.samSite.desc = "Automated anti-air battery: shoots down enemy aircraft in flight (not ground forces, not aircraft parked on a base)."
	# A fishing platform: trawlers work the fish school under it, inside your own waters (no worker needed).
	var platform: Dictionary = w.building_defs.offshoreRig.duplicate(true)
	platform.name = "Fishing Platform"
	platform.hp = 520
	platform.cost = {"money": 260, "iron": 20}
	platform.buildTime = 16
	platform.depositTypes = ["fish"]
	platform.desc = "Built on a fish school in your waters: trawlers work it for +4 food a second. Marine crews build it. (A coastal Fishing Wharf also works shoals within 60 m.)"
	platform["water"] = true
	w.building_defs["fishingPlatform"] = platform
	# A forward air base: planking laid on graded earth, fuel in bladders and ammunition under nets. It may stand beyond the
	# border where your troops hold the ground (world.forward_ground), and it needs no road.
	var forward: Dictionary = w.building_defs.helipad.duplicate(true)
	forward.name = "Forward Air Base"
	forward.hp = 460
	forward.cost = {"money": 480, "iron": 45, "oil": 25}
	forward.buildTime = 16
	forward.trains = []
	forward.desc = "A field strip with three stands near the front, for helicopters and for aircraft built for rough or short strips (A-10, Su-25, Gripen, Harrier, F-35B and the like). They refuel and rearm here instead of flying home, so they reach deeper and return sooner. It may be built outside your border where your ground forces stand, on unclaimed land or in the land of a nation you are at war with. A Field Supply Truck beside it speeds the work."
	w.building_defs["forwardBase"] = forward
	preload("res://scripts/great_works.gd").define(w.building_defs)
	preload("res://scripts/homeland.gd").define(w.building_defs)
	w.building_defs.offshoreRig["water"] = true
	w.building_defs.offshoreRig.depositTypes = ["seaOil", "seaGas"]
	w.building_defs.offshoreRig.desc = "Offshore oil or natural gas. Marine contractors build the platform; no land worker required."
	w.map.depositTypes["seaGas"] = w.map.depositTypes.seaOil.duplicate(true)
	w.map.depositTypes.seaGas.merge({"name": "Offshore Natural Gas", "res": "gas", "rate": 2.0}, true)
	var index := 0
	for dep in w.map.deposits:
		if dep.type == "seaOil":
			index += 1
			if index % 2 == 0: dep.type = "seaGas"
	# Natural gas on land too: every third oil field is a gas field (an extractor works it).
	w.map.depositTypes["gas"] = w.map.depositTypes.oil.duplicate(true)
	w.map.depositTypes.gas.merge({"name": "Natural Gas Field", "res": "gas", "rate": 2.0, "color": "#8e96c8"}, true)
	var land_index := 0
	var capitals: Array = w.map.buildings.filter(func(b): return b.key == "hq").map(func(b): return Vector2(float(b.x), float(b.z)))
	for dep in w.map.deposits:
		if dep.type == "oil":
			if capitals.any(func(c): return c.distance_to(Vector2(float(dep.x), float(dep.z))) < 112.0):
				continue   # (a capital keeps the oil field the map promised it: it never starts with gas only)
			land_index += 1
			if land_index % 3 == 0: dep.type = "gas"
	# Building cards say what each building does in this game (the export's
	# texts promised approval, public order, culture and education, which the
	# native game does not have; the military and industrial ones now work).
	for entry in [
		["powerPlant", "Electricity for the towns its power lines reach: 140 MW from gas, oil or coal, or 120 MW from falling water, whichever your country runs on. Also +15% production and construction speed (stacks up to +30%)."],
		["ammoDepot", "+5% damage (up to +25%) and 6% faster reloading (up to 18%) for all your units; stores 4 more missiles."],
		["commandCenter", "+10% health for every unit trained while it stands. Coordinates the war effort; holds the land around it."],
		["tvStation", "The national broadcaster: needed for the Mass Media research (+4 happiness)."],
		["policeStation", "Needed for the Internal Security Service research (catches enemy agents)."],
		["fireStation", "Dispatches 2 fire crews to extinguish burning buildings and stop fires from spreading through homes (+4 health). Build more Fire Stations to handle larger barrages at once."],
		["school", "+0.2 research a second. Needed for the Public Education research (+10% research)."],
		["library", "+0.5 research a second."],
		["university", "+1 research a second. Gateway to great discoveries."],
		["museum", "+4 happiness. A nation with a story fights for it."],
		["park", "+6 happiness. Everyone loves a picnic."],
		["stadium", "+8 happiness, +3% income. Bread and games."],
		["courthouse", "+5% income. Needed for the Constitutional Framework research."],
		# Cards that promised what the game did not do (audit of 18 November): each now says what it does.
		["oilRefinery", "Refines 0.06 oil a second into +$7 a second while there is oil in store. Needed for the Industrialization research."],
		["mountainMine", "Digs +0.8 iron a second out of the high rock (more with Advanced Mining). Must be built on mountainous ground."],
		["nuclearReactor", "While fuelled (0.04 uranium a second): +280 MW for the grid, +$5 a second and +20% production. MELTDOWN if destroyed. Needed for the Nuclear Program research."],
		["solarFarm", "+65 MW of clean power by day, 25 MW from its batteries by night. What stands near it keeps its light in any power cut."],
		["embassy", "A diplomatic mission: relations with every nation at peace warm by 0.5 every 10 seconds, up to +50 (two embassies count)."],
		["prison", "Somewhere to hold captured agents: enemy spies are 8% likelier to be caught (two prisons count)."],
		["worship", "+5 happiness. It takes the look of your nation's faith."],
		["hospital", "+10 health: productive citizens. Treats your wounded infantry within 40 m (2% of their health a second, out of combat)."],
		["chipFab", "With Microchip Fabrication: turns 0.2 silicon a second into +$2 a second and +0.6 research a second."],
		["bank", "+15% national income; banks add up to +60% together."]]:
		if w.building_defs.has(entry[0]):
			w.building_defs[entry[0]].desc = entry[1]
	w.map.research.eras[3].req.power = 250.0   # an industrial state needs a power station beside the capital's old one (power_grid.gd)
	w.map.economy.startResources["gas"] = 180.0   # (heats the first winter of a young nation; the second is yours to provide for)
	w.map.economy.baseCap["gas"] = 400.0
	w.map.trade.price["gas"] = 3.0

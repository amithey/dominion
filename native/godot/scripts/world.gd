extends Node3D
## DOMINION world, native renderer.
## Loads a map exported by the browser game (js/map-export.js, ?export=...) so
## both engines show the same island: terrain, trees, buildings and units.
## Forward+ provides the sea's refraction/depth colour, SSAO, fog and soft
## shadows. Command-line (after "--"):
##   --bench=N [--no-vsync] [--quit-after-bench]   same phases as the browser
##   --capture-views                               renders build/view-*.png
##   --motion-test                                 acceleration, pivot turns, suspension
##   --battle / --capture-battle                   skirmish demo (key B in game)
##   --nav-test                                    checks routes around buildings and water
##   --economy-test / --capture-economy            build, train and collect in fast time
##   --difficulty=easy|normal|hard  --ai-speed=N    AI opponents (browser difficulty table)
##   --ai-test / --capture-ai                      AI builds, trains, declares war and attacks
##   --logistics-test / --capture-logistics        supply, damage and repair of roads and rails
##   --air-sea-test / --capture-air-sea            ships stay at sea, aircraft fly, both fight
##   --save-test                                   save, change everything, load, compare

const SelectionMark := preload("res://scripts/selection_mark.gd")
const MAP_PATH := "res://data/map-seed1.json"
const SOLDIER_HEIGHT := 2.35       # the browser's readable RTS scale
const SOLDIER_SPEED := 5.2         # metres per second while running
const RUN_CLIP_SPEED := 4.6        # speed the run clip was authored for (no foot sliding)
const People := preload("res://scripts/people.gd")
const FieldFinish := preload("res://scripts/field_finish.gd")
const Stowage := preload("res://scripts/stowage.gd")
const RobotLegs := preload("res://scripts/robot_legs.gd")
const PEOPLE_RUN_CLIP_SPEED := People.RUN_SPEED * (SOLDIER_HEIGHT / 2.03) # and for the Blender-made people (people.gd)
const Flight := preload("res://scripts/flight.gd")
const Firepower := preload("res://scripts/firepower.gd")
const Ordnance := preload("res://scripts/ordnance.gd")   # guns and what flies: how it looks and moves
const TANK_SPEED := 4.2
const BUILDING_MODELS := {
	"hq": "res://assets/downtown/Building_Medium_2_001.gltf",
	"barracks": "res://assets/building-d.glb",
	"tankFactory": "res://assets/building-h.glb",
	"warehouse": "res://assets/building-f.glb",
	"farm": "res://assets/BigBarn.glb",
	"cottage": "res://assets/House_A.glb",
	"housing": "res://assets/building-e.glb",
	"residential": "res://assets/House_D.glb",
	"foodDepot": "res://assets/SiloHouse.glb",
	"workerHouse": "res://assets/House_B.glb",
	"villageCenter": "res://assets/House_C.glb",
	"school": "res://assets/building-b.glb",
	"library": "res://assets/House_D.glb",
	"university": "res://assets/building-c.glb",
	"hospital": "res://assets/building-g.glb",
	"cityHall": "res://assets/downtown/Building_Medium_2_001.gltf",
	"cityCenter": "res://assets/downtown/Building_Medium_2_001.gltf",
	"bank": "res://assets/building-e.glb",
	"courthouse": "res://assets/building-c.glb",
	"policeStation": "res://assets/building-d.glb",
	"tvStation": "res://assets/building-b.glb",
	"techPark": "res://assets/building-g.glb",
	"chipFab": "res://assets/building-h.glb",
	"oilRefinery": "res://assets/building-f.glb",
	"nuclearReactor": "res://assets/building-h.glb",
	"powerPlant": "res://assets/building-f.glb",
}
const BUILDING_SIZE := {"hq": 10.0, "barracks": 9.0, "tankFactory": 9.5, "warehouse": 9.5, "farm": 7.5, "cottage": 5.0, "extractor": 6.0}
# A district fills its hex; only its central building blocks movement.
# The part of a district hex closed to movement (its central building; the
# walk grid adds 0.62 x this + 3 m for a hull). 4.5 closes 5.8 m round the
# centre, which leaves at least two 4 m walk cells between any two neighbouring
# districts (6.0 left a single cell, and armour jammed in city streets).
const DISTRICT_NAV_SIZE := 4.5
const Districts := preload("res://scripts/districts.gd")
const INFANTRY := ["soldier", "sniper", "commando", "rocketSoldier", "worker", "fpvTeam", "atgmTeam", "manpads", "medic", "machineGunTeam", "mortarTeam", "scoutTeam", "recoillessTeam"]
const VEHICLES := ["tank", "apc", "artillery", "aaVehicle", "mlrs", "samLauncher", "himars", "ewVehicle", "laserAD", "abmLauncher", "df17", "shahedLauncher", "irisT", "hpmVehicle", "tos1a", "brahmos", "k9", "saudiThaad", "heavyRocket", "bushmaster", "ifv", "heavyAPC", "reconVehicle", "directFire", "towedHowitzer", "wheeledHowitzer", "shortRangeSAM"] + preload("res://scripts/war_tools.gd").VEHICLES
const NAVAL := ["gunboat", "corvette", "destroyer", "submarine", "nuclearSub", "seaDrone", "railgunShip", "orca", "aegisCruiser", "type45", "kcr60", "missileBoat", "freighter"] + preload("res://scripts/war_tools.gd").NAVAL
const AIR := ["helicopter", "gunship", "jet", "bomber", "drone", "loiterer", "stealthFighter", "raptor", "raider", "shahed", "sixthGen", "wingman", "akinci", "harop", "superTucano", "interceptorDrone", "jf17", "attackJet", "lightFighter", "scoutHelicopter"] + preload("res://scripts/war_tools.gd").AIR
const FIXED_WING := ["jet", "bomber", "drone", "loiterer", "stealthFighter", "raptor", "raider", "shahed", "sixthGen", "wingman", "akinci", "harop", "superTucano", "interceptorDrone", "jf17", "attackJet", "lightFighter"] + preload("res://scripts/war_tools.gd").FIXED_WING
const AirOperations := preload("res://scripts/air_operations.gd")
const SeaSwell := preload("res://scripts/sea_swell.gd")
const AirLooks := preload("res://scripts/air_looks.gd")
# (The low flyers clear the tallest trees, about 19 m: helicopters used to fly through the crowns of the woods.)
const ALTITUDE := {"helicopter": 21.0, "gunship": 20.0, "jet": 26.0, "bomber": 30.0, "drone": 21.0, "loiterer": 20.0, "stealthFighter": 28.0, "raptor": 30.0, "raider": 34.0, "shahed": 19.0, "sixthGen": 31.0, "wingman": 28.0, "akinci": 24.0, "harop": 20.0, "superTucano": 22.0, "interceptorDrone": 21.0, "jf17": 26.0}
const SHIP_LENGTH := {"gunboat": 7.5, "corvette": 10.5, "destroyer": 15.0, "submarine": 11.0, "nuclearSub": 14.0, "seaDrone": 4.5, "railgunShip": 16.5, "orca": 9.0, "aegisCruiser": 17.0, "type45": 15.0, "kcr60": 10.5, "freighter": 17.0}
const DEEP := -1.2   # water at least this deep (below sea level) carries a ship

var map: Dictionary
var weather_enabled := true
var wildlife_enabled := true
var night_enabled := true
var fauna: Node3D
var trails: Node
var photo: CanvasLayer
var weather: Node3D
var climate := Vector3(.35,.86,.32)
var relief_height := 20.0   # metres from the sea to the highest ground
var terrain_field := PackedColorArray()
var heights := PackedFloat32Array()
var grid_size := 0
var grid_origin := Vector2.ZERO
var grid_step := 1.0
var start := Vector3.ZERO

var camera: Camera3D
var cam_focus := Vector3.ZERO
var cam_yaw := PI * 0.25
var cam_pitch := 0.95
var cam_dist := 115.0
var cam_dist_target := 115.0

var units: Array[Dictionary] = []
var status: Label
var selection_box: Panel
var dragging := false
var drag_start := Vector2.ZERO
var tank_scene: PackedScene

# Benchmark state (fields match js/benchmark.js)
const BENCH_WARMUP := 2.0
const BENCH_WARMUP_FRAMES := 60
const BENCH_DURATION := 8.0
const BENCH_PHASES := [
	{"name": "Army close-up", "dist": 85.0, "pitch": 0.8, "dx": 14.0, "dz": 18.0, "pan": 0.0},
	{"name": "Base overview", "dist": 200.0, "pitch": 0.95, "dx": 0.0, "dz": 10.0, "pan": 0.0},
	{"name": "Camera pan", "dist": 110.0, "pitch": 0.85, "dx": 0.0, "dz": 18.0, "pan": 45.0},
]
var bench_units := 0
var bench_phase := -1
var bench_elapsed := 0.0
var bench_warm := 0
var bench_measuring := false
var bench_frames: Array[float] = []
var bench_cpu: Array[float] = []
var bench_gpu: Array[float] = []
var bench_render_cpu: Array[float] = []
var bench_calls := 0
var bench_primitives := 0
var bench_results: Array = []
var drill: Array[Dictionary] = []
var drill_side := 1.0
var drill_timer := 0.0
var env: Environment
var sun: DirectionalLight3D
var sky_cloud: Sky   # shaders/sky.gdshader: gradient, sun and drifting clouds (Balanced and High)
var sky_plain: Sky   # the plain gradient (Low)
var cloud_sky_material: ShaderMaterial
var sky_drift := Vector2.ZERO
var sky_pushed := 0.0
var terrain_node: MeshInstance3D
var terrain_tiles: Array = []
const Tiles := preload("res://scripts/tiles.gd")
var sea_node: MeshInstance3D
var fog: RefCounted = null   # fog_of_war.gd: what the player's side sees
var support: RefCounted = null   # war_support.gd: how far each people backs its wars
var events: RefCounted = null    # world_events.gd: what the wars do to the world
var victory: RefCounted = null   # victory.gd: dominance and technology, besides conquest
var space: RefCounted = null   # space.gd: satellites and anti-satellite weapons
## The interface's size: the panels are laid out for 1280x800 and stretch with
## the screen, so on a large monitor they grow; this scales them back (menu settings).
var ui_scale := 1.0
var text_scale := 1.0          # larger words, panels as they are (text_size.gd)
const Keys := preload("res://scripts/keys.gd")

func apply_ui_scale() -> void:
	get_tree().root.content_scale_factor = ui_scale

func apply_text_scale() -> void:
	preload("res://scripts/text_size.gd").apply(self, text_scale)
var generals: RefCounted = null   # generals.gd: the commanders of divisions, air wings and fleets
var defcon: RefCounted = null   # defcon.gd: the nuclear escalation ladder
var wmd: RefCounted = null   # wmd.gd: fallout, gas, disease; who used what
var un: RefCounted = null   # un.gd: the Security Council and the General Assembly
var tests: RefCounted = null   # nuclear_tests.gd: nuclear tests and the deterrent they prove
var directorate: RefCounted = null   # ai_directorate.gd: artificial intelligence, compute and autonomy
var town: Node3D = null       # town.gd: streets, street trees, parked and moving cars
var ambience: Node3D = null   # ambience.gd: smoke, birds, winter, order markers
var order_marks: Node3D = null   # order_marks.gd: routes and flags of the selected units
var stats: RefCounted = null     # world_stats.gd: every nation's figures over time (Diplomacy, Statistics)
var crisis: RefCounted = null    # crisis.gd: what lost buildings and infrastructure do to a nation (economic, political, humanitarian, diplomatic crises)
var sitrep: RefCounted = null    # sitrep.gd: what happens to you, grouped (alerts, minimap pings, the report window)
var modes: RefCounted = null   # game_modes.gd: waves against your capital, a moving front line
var convoys: RefCounted = null   # convoys.gd: supply lorries, ambushes, escorts
var field_command: RefCounted = null   # field_command.gd: groups, routes, smoke, falling back, tracks
var towns: RefCounted = null      # towns.gd: towns that change hands, provinces, occupation, mayors
var divisions: RefCounted = null  # divisions.gd: groups with a general, plans, organisation, encirclement
var politics: RefCounted = null   # home_politics.gd: blocs, ministers, laws, budget, elections
var standoffs: RefCounted = null  # standoffs.gd: crises, peace terms, influence, credibility
var rings: RefCounted = null      # spy_rings.gd: sources, staged operations, evidence, double agents
## The systems of the theatre and world levels, in the order they are made, saved and restored.
const LEVEL_SYSTEMS := {"conditions": "conditions", "chronicle": "chronicle", "stations": "air_stations", "merchants": "merchants", "refits": "refits", "ministers": "ministers", "companies": "companies", "quarters": "close_quarters", "politics": "home_politics", "towns": "towns", "divisions": "divisions", "standoffs": "standoffs", "rings": "spy_rings", "reach": "projection", "joint": "joint_command", "disputes": "disputes", "cells": "armed_groups", "operations": "military_operations", "works": "great_works", "recovery": "recovery", "aid": "foreign_aid", "townsfolk": "townsfolk", "regions": "regions", "staff": "high_command", "blocs": "blocs", "accords": "accords", "missions": "peace_missions"}
var reach: RefCounted = null     # projection.gd: divisions by sea and air, bases abroad, blockades
var conditions: RefCounted = null   # conditions.gd: night, weather and mud in a fight
var chronicle: RefCounted = null    # chronicle.gd: what the report at the end tells
var stations: RefCounted = null     # air_stations.gd: standing air patrols
var ministers: RefCounted = null    # ministers.gd: research, trade and repairs handed over
var companies: RefCounted = null    # companies.gd: national companies, yours and theirs
var refits: RefCounted = null       # refits.gd: kits for units already in service
var merchants: RefCounted = null    # merchants.gd: freighters that can be sunk, raiders and escorts
var disputes: RefCounted = null  # disputes.gd: why nations fall out, and what comes before a war
var operations: RefCounted = null   # military_operations.gd: force with one aim, short of war
var works: RefCounted = null     # great_works.gd: high-speed rail, fusion, a spaceport and the rest; the Expo and the Games
var recovery: RefCounted = null  # recovery.gd: what was destroyed, and towns rebuilt after a war
var staff: RefCounted = null     # high_command.gd: who runs the war, and what the government is told
var blocs: RefCounted = null     # blocs.gd: defence pacts and trade communities of several nations
var accords: RefCounted = null   # accords.gd: treaties of many nations, and peace made between others
var missions: RefCounted = null  # peace_missions.gd: what an army does in peacetime
var aid: RefCounted = null       # foreign_aid.gd: money, weapons and rebuilding for other nations
var cells: RefCounted = null     # armed_groups.gd: armed groups, more violent than any state
var joint: RefCounted = null     # joint_command.gd: an ally's troops under your orders
var line_draw := {}   # a line being drawn with the right button: {men, from, to, screen, on}
var quarters: RefCounted = null   # close_quarters.gd: walls by side and floor, rounds, a unit led by hand, facing lines
var drills: RefCounted = null     # combat_drills.gd: squad drills, positions, fire orders, broken parts, retreat
var squads: Node3D = null   # squads.gd: a foot unit is a squad; replacements, and the men one sees
var soldiers: RefCounted = null   # soldiers.gd: cover, suppression, the wounded, prisoners
var field_works: Node3D = null          # field_works.gd: troops take their own works down, and what the mouse says of them
var fortifications: RefCounted = null   # fortifications.gd: infantry-dug trenches & field dugouts
var tree_nodes: Array[Node3D] = []
var grass_nodes: Array[Node3D] = []
var grass_cells := {}
var noise_texture: NoiseTexture2D
const GraphicsLevels := preload("res://scripts/graphics_levels.gd")
const GraphicsAuto := preload("res://scripts/graphics_auto.gd")
var quality := "high"
var auto_graphics: Node   # graphics_auto.gd: lets the level follow the computer
var fps_time := 0.0
var effects: Node3D
var audio: Node3D
var coast_focus := Vector3.INF
var coast_point := Vector3.ZERO
var unit_defs := {}
var shake_strength := 0.0
var battle_started := false
var building_spots: Array[Vector3] = []  # x, footprint, z
var buildings: Array[Dictionary] = []
var old_ruins: Array[Dictionary] = []     # what fell more than RUIN_KEPT seconds ago: it lies there, and no system looks at it any more
const RUIN_KEPT := 75.0
var deposits: Array[Dictionary] = []
var building_defs := {}
var economy: Node
var hud: CanvasLayer
var placing := ""
var ghost: Node3D
var ghost_ok := ""
var place_turn := 0            # sixths of a circle the building being placed is turned by
var place_anchor := Vector2.INF  # where the mouse went down on a site: dragging from there turns the building
var construction: Node3D = null  # construction.gd: building sites, plans and repair crews
var replace_target = null   # your own building that the one being placed would replace (placement_problem)
var selected_building = null
var selection_marker: MeshInstance3D
var land_nav: RefCounted   # routes over land (land_navigation.gd)
var nav_open := PackedByteArray()
var nav_n := 0
var site_timer := 0.0
var ai: Node
var diplomacy: Node
var game_over := ""
var continuing_after_end := false
var craft: RefCounted
var armor: RefCounted     # armor.gd: ground vehicles built from code
var saves: Node
var menu: CanvasLayer
var info_layer: CanvasLayer
var match_difficulty := "easy"
var match_speed := 1.0
# A normal launch (no test or benchmark flags) starts at the main menu.
var interactive := false
var damage_profile := {}
var infantry_keys := []
var armor_keys := []
var logistics: Node3D
var power_grid: Node3D       # power_grid.gd: electricity, its lines, and the towns without it
var townsfolk: RefCounted  # townsfolk.gd: who lives where, and moves
var regions: RefCounted    # regions.gd: regions, their budget, the seat of government
var fields: RefCounted     # fields.gd: the farmland round the villages
var homeland: RefCounted   # homeland.gd: the country each nation starts with, and the real names of its towns
var districts: RefCounted
var district_hex := {}    # Vector2i -> building entity that owns the hex
var transport_kind := ""
var transport_start = null
var transport_route := []
var transport_hover := Vector2i(1 << 20, 0)
var nav_ready := false
var market: Node          # market.gd: world market and trade routes
var espionage: Node       # espionage.gd: agents and covert operations
var buildable: Node       # buildable.gd: where building is allowed, shown on the land
var territory: Node3D     # territory.gd: gradual control of 40 m cells
var passage: Node         # passage.gd: who may cross whose land, and border incidents
var occupation: Node3D    # occupation.gd: operational zones for taking ground
var missiles: Node3D      # missiles.gd: silo production, launches, impacts
var research: Node        # research.gd: discoveries in stages, tracks, eras
var portraits: Node       # portraits.gd: pictures of every unit and building for the interface
var health_overlay: Control  # hud.gd's health bars, for the feature probe
var homefront: Node3D = null    # homefront.gd: fire engines, ambulances, the power grid and casualties
var houses: Node = null         # houses.gd: the houses of a block fall, rise and are mended one by one
var wounds: Node3D = null       # building_wounds.gd: holes where a building was hit, the pieces that fall, its collapse
var battle_scars: Node3D = null # battle_scars.gd: craters that fade from the hillsides
var world_view: Control = null  # world_view.gd: the far end of the wheel, where the map is a political world
var map_lenses: Control = null  # map_lenses.gd: the strategic overlays (F2 supply, F3 air defence, F4 emergency)
var traffic_ctrl: Node = null   # route_traffic.gd: ambient road, rail and shipping traffic
# Ground units are bucketed into 8 m cells once per frame; keeping clear of
# each other and looking for targets then reads a handful of buckets instead
# of the whole army, which is what made large battles crawl.
const GRID := 8.0
const ForceCatalog := preload("res://scripts/force_catalog.gd")
const WarCosts := preload("res://scripts/war_costs.gd")
const Squads := preload("res://scripts/squads.gd")
const Refits := preload("res://scripts/refits.gd")
const WarTools := preload("res://scripts/war_tools.gd")
const Bunker := preload("res://scripts/bunker.gd")
const AdditionalPowers := preload("res://scripts/additional_powers.gd")
const AdditionalFactions := preload("res://scripts/additional_factions.gd")
var grid := {}
var b_grid := {}
var air_sea: Array = []   # living ships and aircraft (not in the ground grid)
# The same ground buckets split by side (owner -> cell -> units): a target search
# reads only its enemies' buckets, not the half of a crowded battle that is its own.
var side_grid := {}
var tree_parts := {}       # Vector2(x, z) of a tree -> [[MultiMesh, instance], ...] (site_clearing.gd fells them)
var site_answers: Array = []  # the answers of the latest site-clearing letter (tests)
var lod_turn := 0
# `-- --no-perf` puts the work back the way it was before the performance
# pass: no neighbour buckets, no distance detail, shadows to the horizon. It
# is only there so the two can be measured against each other.
var perf_opts := true
var game_time := 0.0      # match seconds (EMP and other timed effects)
var shots_fired := 0      # every weapon discharge (the battle test watches it)
var jammed_strikes := 0   # drone strikes lost to jamming (modern_warfare.gd)
var aps_intercepts := 0   # shots stopped by active protection
var hpm_kills := 0        # drones fried by microwave pulses (future_weapons.gd)
var power_ready := {}     # nation -> game time its national power is ready again (faction_powers.gd)
var power_effects: Array = []   # sanctions, export controls, a closed strait: {kind, nation, value, until, by}
var power_uses: Array = []      # every use of a national power
var power_think := 5.0
var intercepts: Array = [] # every missile interception attempt: {type, by, hit, owner}
var sim_tick := 0         # simulation steps taken (staggers per-unit work; tests step by hand)
var missile_source = null
var missile_aim := ""     # missile type waiting for a target click
var payload_pick := {}    # {source, key, count} active green-highlight placement/transfer mode
var landing_aim := false   # the next click on the map is where a selected transport puts its load ashore
var pickup_aim := false    # the next click on the map sends a selected transport to pick up friendly troops there
var land_buyer = null     # the settlement whose town hall is buying land (click a highlighted hex)
var land_marks: MeshInstance3D
var cam_lift := 0.0       # raises the camera's look-at point above the ground (captures)
var edge_scroll := true   # pan when the mouse touches the screen edge (Settings)
var pan_speed := 1.0      # camera pan speed multiplier (Settings)
var show_fps := false     # the frame counter in the corner (Settings; off for players)
var testing_tools := false   # Settings, Game: the Cheats button, F8 and F10 (cheats.gd)
var all_screens := false     # Settings, Game: every screen from the first minute (openings.gd)
var all_messages := false    # Settings, Game: every message on the screen, not only what matters (news_desk.gd)
var road_traffic := true     # Settings, Game: cars, lorries and trains on the roads and railways (route_traffic.gd)
var middle_drag := false  # the middle mouse button turns the view (with Shift: drags the map)
var order_mode := ""
var def_line_start = null
const MatchSetup := preload("res://scripts/match_setup.gd")
var match_config: Dictionary = MatchSetup.DEFAULT.duplicate()
var engagement: RefCounted
var naval_navigation: RefCounted
const Repairs := preload("res://scripts/repairs.gd")
const WorldView := preload("res://scripts/world_view.gd")
const BuildingFires := preload("res://scripts/building_fires.gd")
const Motion := preload("res://scripts/motion.gd")
const RunningGear := preload("res://scripts/running_gear.gd")
const Tactics := preload("res://scripts/tactics.gd")
const MissileData := preload("res://scripts/missile_data.gd")
const Modern := preload("res://scripts/modern_warfare.gd")
const Arsenal := preload("res://scripts/national_arsenal.gd")
const Future := preload("res://scripts/future_weapons.gd")
const Vet := preload("res://scripts/veterancy.gd")
const FactionArsenal := preload("res://scripts/faction_arsenal.gd")
const FactionPowers := preload("res://scripts/faction_powers.gd")
const SiteClearing := preload("res://scripts/site_clearing.gd")
const Construction := preload("res://scripts/construction.gd")
const GreatWorks := preload("res://scripts/great_works.gd")
const Picking := preload("res://scripts/picking.gd")
const Topography := preload("res://scripts/topography.gd")
const UrbanGarrison := preload("res://scripts/urban_garrison.gd")
const TacticsTerrain := preload("res://scripts/tactics_terrain.gd")
var tracks_mask := PackedByteArray()   # tracks.gd: 255 where the ground is worn bare by a dirt track
var drawn := PackedFloat32Array()   # the heights as the land is drawn, with flowing shores (shoreline.gd); everything that plays goes by `heights`
var lake_mask := PackedByteArray()   # 1 where a height-grid cell is lake water (not the open sea)
const NAV_STEP := 4.0
var fps_frames := 0

const TERRAIN_LAYERS := ["grass", "dirt", "rock", "sand"]
var _terrain_requests := {}

# These eight textures are needed on every map. Start the reads while the main
# thread builds the height field and noise. Only bind resources on this thread.
func _request_terrain() -> void:
	for layer in TERRAIN_LAYERS:
		for channel in ["color","normal"]:
			var path := "res://assets/terrain/%s_%s.jpg" % [_terrain_photo(layer),channel]
			if ResourceLoader.load_threaded_request(path,"Texture2D")==OK:
				_terrain_requests[path] = true

## The picture of a layer: the grass is a field of tall grass rendered in Blender (build_foliage_textures.py).
static func _terrain_photo(layer: String) -> String:
	return "field" if layer == "grass" else layer

func _terrain_texture(path: String) -> Texture2D:
	if _terrain_requests.erase(path):
		var texture := ResourceLoader.load_threaded_get(path) as Texture2D
		if texture != null:
			return texture
	return load(path) as Texture2D

func _ready() -> void:
	var loading: CanvasLayer
	if DisplayServer.get_name() != "headless":
		set_process(false)
		set_physics_process(false)
		loading = preload("res://scripts/loading_screen.gd").new()
		add_child(loading)
		await RenderingServer.frame_post_draw
	interactive = true
	if DisplayServer.get_name() != "headless":
		get_window().title = preload("res://scripts/build_info.gd").title()
	for a in OS.get_cmdline_user_args():
		if not (a.begins_with("--quality") or a.begins_with("--difficulty") or a == "--no-vsync"):
			interactive = false
	_request_terrain()
	map = JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH))
	match_config = MatchSetup.normalize(get_tree().get_meta("match_config",MatchSetup.DEFAULT))
	if "--campaign-test" in OS.get_cmdline_user_args():
		match_config = MatchSetup.normalize({"map":"mirrored","players":2,"nation":2,"style":"sandbox"})
	MatchSetup.apply(map,match_config)
	engagement = preload("res://scripts/engagement.gd").new()
	engagement.world = self
	var grid: Dictionary = map.grid
	grid_size = int(grid.size)
	grid_step = float(grid.step)
	grid_origin = Vector2(grid.origin[0], grid.origin[1])
	heights.resize(grid_size * grid_size)
	var cm: Array = grid.heightsCm
	for i in range(cm.size()):
		# The browser drops the map edge into an abyss; a seabed is enough here.
		heights[i] = maxf(float(cm[i]) / 100.0, -36.0)
	# Smoother land and real lake basins (topography.gd).
	lake_mask = Topography.refine(heights, grid_size, float(map.seaLevel))
	heights = Topography.heights()
	preload("res://scripts/hills.gd").apply(heights, grid_size, grid_step, grid_origin, float(map.seaLevel), map)   # rolling hills on the dry land
	start = Vector3(map.startPositions[0][0], 0, map.startPositions[0][1])
	start.y = height_at(start.x, start.z)
	unit_defs = map.get("unitDefs", {})
	var combat_cfg: Dictionary = map.get("combat", {})
	damage_profile = combat_cfg.get("damageProfile", {})
	infantry_keys = combat_cfg.get("infantry", INFANTRY)
	armor_keys = combat_cfg.get("armor", ["tank", "artillery"])
	craft = preload("res://scripts/craft.gd").new()
	building_defs = map.get("buildingDefs", {})
	preload("res://scripts/gameplay_rules.gd").apply(self)
	Modern.apply(self)  # drones, jamming, lasers, missile defence (modern_warfare.gd)
	tank_scene = load("res://assets/Tank.fbx")

	noise_texture = NoiseTexture2D.new()
	noise_texture.width = 512
	noise_texture.height = 512
	noise_texture.seamless = true
	noise_texture.generate_mipmaps = true
	var fbm := FastNoiseLite.new()
	fbm.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fbm.frequency = 0.008
	fbm.fractal_octaves = 5
	noise_texture.noise = fbm
	await noise_texture.changed

	auto_graphics = GraphicsAuto.new()
	add_child(auto_graphics)
	auto_graphics.setup(self)
	quality = pick_quality()
	preload("res://scripts/ui_theme.gd").install()  # the look of every panel, button and menu
	effects = preload("res://scripts/effects.gd").new()
	add_child(effects)
	effects.shake.connect(_on_shake)
	effects.world_ref = self
	effects.debris.world = self
	audio = preload("res://scripts/audio.gd").new()
	add_child(audio)
	effects.audio = audio
	hand_out_flags()
	build_environment()
	apply_quality()
	build_terrain()
	buildable = preload("res://scripts/buildable.gd").new()
	add_child(buildable)
	buildable.setup(self)  # steep ground shows as rock; placing shows every hex's verdict
	build_sea()
	build_trees()
	if GraphicsLevels.of(quality).grass > 0.0:
		build_grass()
	logistics = preload("res://scripts/logistics.gd").new()
	add_child(logistics)
	logistics.setup(self, map.logistics)
	power_grid = preload("res://scripts/power_grid.gd").new()
	add_child(power_grid)
	power_grid.setup(self)
	districts = preload("res://scripts/districts.gd").new()
	districts.setup(self)
	construction = Construction.new(self)
	add_child(construction)
	craft.setup(self)
	if not "--stylised-vehicles" in OS.get_cmdline_user_args():
		armor = preload("res://scripts/armor.gd").new()
		armor.setup(self)
	build_deposits()
	for b in map.buildings:
		place_building(b.key, Vector3(b.x, 0, b.z), int(b.owner), true)
	homeland = preload("res://scripts/homeland.gd").new(self)
	if bool(match_config.get("country", false)):
		homeland.raise()   # a country that already stands: its cities, villages and roads
	refresh_streets()
	await build_navigation()
	for u in map.units:
		if u.key in INFANTRY or u.key in VEHICLES or u.key in NAVAL or u.key in AIR:
			spawn_unit(u.key, Vector3(u.x, 0, u.z), int(u.owner))
	camera = Camera3D.new()
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF # camera moves every rendered frame
	camera.fov = 48
	camera.near = 1
	camera.far = 2600
	add_child(camera)
	weather = preload("res://scripts/weather.gd").new(self)
	add_child(weather)
	fauna = preload("res://scripts/fauna.gd").new(self)
	add_child(fauna)
	trails = preload("res://scripts/trails.gd").new(self)
	add_child(trails)
	cam_focus = start + Vector3(0, 0, 1)
	make_hud()
	portraits = preload("res://scripts/portraits.gd").new()
	add_child(portraits)
	portraits.setup(self)
	economy = preload("res://scripts/economy.gd").new()
	add_child(economy)
	economy.setup(self, map.economy)
	for u in units:
		if u.owner == 0 and u.key != "worker":
			economy.garrison += int(unit_defs.get(u.key, {}).get("pop", 1))
	economy.recalculate()
	hud = preload("res://scripts/hud.gd").new()
	add_child(hud)
	hud.setup(self, economy)
	saves = preload("res://scripts/save.gd").new()
	add_child(saves)
	saves.setup(self)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--bench"):
			bench_units = 1  # set properly below; any benchmark runs without AI
	var difficulty := "easy"
	var ai_speed := 1.0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--difficulty="):
			difficulty = arg.get_slice("=", 1)
		if arg.begins_with("--ai-speed="):
			ai_speed = float(arg.get_slice("=", 1))
	if "--ai-test" in OS.get_cmdline_user_args() or "--capture-ai" in OS.get_cmdline_user_args():
		difficulty = "hard"
		ai_speed = 12.0
	if "--soak-test" in OS.get_cmdline_user_args():
		difficulty = "hard"
		ai_speed = 3.0
	ai = preload("res://scripts/ai.gd").new()
	add_child(ai)
	diplomacy = preload("res://scripts/diplomacy.gd").new()
	add_child(diplomacy)
	diplomacy.setup(self, map.nations.size(), float(map.ai.difficulty.get(difficulty, map.ai.difficulty.easy).aggression), ai_speed)
	preload("res://scripts/national_profile.gd").apply_relations(self)   # alliances and old enmities
	match_difficulty = difficulty
	match_speed = ai_speed
	market = preload("res://scripts/market.gd").new()
	add_child(market)
	market.setup(self, map.trade)
	var traffic := preload("res://scripts/route_traffic.gd").new()
	traffic.world = self
	add_child(traffic)
	traffic_ctrl = traffic
	town = preload("res://scripts/town.gd").new(self)   # the streets between the blocks, and what stands and drives on them
	add_child(town)
	refresh_streets()
	espionage = preload("res://scripts/espionage.gd").new()
	add_child(espionage)
	espionage.setup(self, map.espionage)
	missiles = preload("res://scripts/missiles.gd").new()
	add_child(missiles)
	missiles.setup(self, map.missiles)
	territory = preload("res://scripts/territory.gd").new()
	add_child(territory)
	territory.setup(self, map.territory)
	research = preload("res://scripts/research.gd").new()
	add_child(research)
	research.setup(self, map.research)
	passage = preload("res://scripts/passage.gd").new()
	add_child(passage)
	passage.setup(self)
	occupation = preload("res://scripts/occupation.gd").new()
	add_child(occupation)
	occupation.setup(self)
	if not interactive and bench_units == 0 and not ("--capture-views" in OS.get_cmdline_user_args() or "--capture-menu" in OS.get_cmdline_user_args() or "--menu-test" in OS.get_cmdline_user_args() or "--capture-battle" in OS.get_cmdline_user_args() or "--economy-test" in OS.get_cmdline_user_args() or "--capture-economy" in OS.get_cmdline_user_args() or "--nav-test" in OS.get_cmdline_user_args() or "--logistics-test" in OS.get_cmdline_user_args() or "--capture-logistics" in OS.get_cmdline_user_args()):
		ai.setup(self, map.ai, difficulty, ai_speed)
	menu = preload("res://scripts/menu.gd").new()
	add_child(menu)
	photo = preload("res://scripts/photo_mode.gd").new(self)
	add_child(photo)
	selection_marker = MeshInstance3D.new()
	var marker_mesh := TorusMesh.new()
	marker_mesh.rings = 48
	marker_mesh.ring_segments = 4
	selection_marker.mesh = marker_mesh
	var marker_mat := StandardMaterial3D.new()
	marker_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	marker_mat.albedo_color = Color("9ff29b")
	selection_marker.material_override = marker_mat
	selection_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	selection_marker.visible = false
	add_child(selection_marker)

	var args := OS.get_cmdline_user_args()
	if loading != null:
		loading.queue_free()
		set_process(true)
		set_physics_process(true)
	if get_tree().has_meta("pending_load"):
		var data: Dictionary = get_tree().get_meta("pending_load")
		get_tree().remove_meta("pending_load")
		start_match(data.get("difficulty","easy"))
		saves.restore(data)
		menu.setup(self)
		menu.close()
		return
	if get_tree().has_meta("start_difficulty"):
		var chosen: String = get_tree().get_meta("start_difficulty")
		get_tree().remove_meta("start_difficulty")
		start_match(chosen)
		menu.setup(self)
		menu.close()
		return
	for arg in args:
		if arg.begins_with("--bench"):
			bench_units = clampi(int(arg.get_slice("=", 1)) if "=" in arg else 64, 1, 240)
		if arg == "--no-vsync":
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	profiling = "--profile" in args
	perf_opts = not "--no-perf" in args
	if not perf_opts:
		sun.directional_shadow_max_distance = GraphicsLevels.of(quality).shadow_reach * 1.45
	if bench_units > 0:
		start_benchmark()
	elif "--capture-views" in args:
		await capture_views()
	elif "--capture-battle" in args:
		await capture_battle()
	elif "--battle" in args:
		start_battle()
	elif "--nav-test" in args:
		nav_test()
	elif "--economy-test" in args:
		await economy_test(false)
	elif "--ai-test" in args:
		await ai_test(false)
	elif interactive:
		cam_focus = start
		cam_dist = 230.0
		cam_dist_target = 230.0
		cam_pitch = 0.42
		update_camera(0.0)
		menu.setup(self)
		menu.open_main()
	elif "--menu-test" in args:
		menu.setup(self)
		await menu_test()
	elif "--setup-test" in args:
		menu.setup(self)
		await preload("res://scripts/setup_regression.gd").run(self)
	elif "--capture-menu" in args:
		menu.setup(self)
		await capture_menu()
	elif "--save-test" in args:
		await save_test()
	elif "--air-sea-test" in args or "--capture-air-sea" in args:
		await air_sea_test("--capture-air-sea" in args)
	elif "--research-test" in args or "--capture-research" in args:
		await research_test("--capture-research" in args)
	elif "--ui-test" in args:
		await ui_test()
	elif "--soak-test" in args:
		start_match(difficulty)
		await soak_test(12.0)
	elif "--capture-screens" in args:
		await capture_screens()
	elif "--capture-tactics" in args:
		await preload("res://scripts/battle_regression.gd").capture(self)
	elif "--capture-deposits" in args:
		await preload("res://scripts/deposit_art.gd").capture(self)
	elif "--perf-buildings" in args:
		await preload("res://scripts/building_perf.gd").run(self)
	elif "--capture-industry" in args:
		await preload("res://scripts/industry_views.gd").capture(self)
	elif "--airbase-test" in args:
		await preload("res://scripts/airbase_regression.gd").run(self)
	elif "--capture-airfield" in args:
		await preload("res://scripts/airbase_regression.gd").capture(self)
	elif "--state-test" in args:
		await preload("res://scripts/state_regression.gd").run(self)
	elif "--capture-terrain" in args:
		await preload("res://scripts/terrain_views.gd").capture(self)
	elif "--land-test" in args:
		await preload("res://scripts/land_regression.gd").run(self)
	elif "--sea-test" in args:
		await preload("res://scripts/sea_regression.gd").run(self)
	elif "--pick-test" in args:
		await preload("res://scripts/picking.gd").run(self)
	elif "--site-test" in args:
		await preload("res://scripts/site_clearing.gd").run(self)
	elif "--border-test" in args:
		await preload("res://scripts/border_regression.gd").run(self)
	elif "--capture-traffic" in args:
		await preload("res://scripts/route_traffic.gd").capture(self)
	elif "--capture-build" in args:
		await preload("res://scripts/buildable.gd").capture(self)
	elif "--city-test" in args:
		await preload("res://scripts/city_regression.gd").run(self)
	elif "--convoy-test" in args:
		await preload("res://scripts/battle_regression.gd").convoy(self)
	elif "--battle-test" in args:
		await preload("res://scripts/battle_regression.gd").run(self)
	elif "--motion-test" in args:
		await preload("res://scripts/motion_regression.gd").run(self)
	elif "--combat-regression" in args:
		await preload("res://scripts/combat_regression.gd").run(self)
	elif "--polish-test" in args or "--campaign-test" in args or "--capture-polish" in args:
		await preload("res://scripts/polish_regression.gd").run(self,"--campaign-test" in args)
	elif battle_bench_size(args) > 0:
		await battle_bench(battle_bench_size(args))
	elif "--combat-test" in args or "--capture-combat" in args:
		await combat_test("--capture-combat" in args)
	elif "--capture-ui" in args:
		await capture_ui()
	elif "--camera-test" in args:
		await camera_test()
	elif "--capture-craft" in args:
		await capture_craft()
	elif "--capture-vehicles" in args:
		await capture_vehicles()
	elif "--capture-infantry" in args:
		await capture_infantry()
	elif "--systems-test" in args or "--capture-systems" in args:
		await systems_test("--capture-systems" in args)
	elif "--diplomacy-test" in args or "--capture-diplomacy" in args:
		await diplomacy_test("--capture-diplomacy" in args)
	elif "--logistics-test" in args:
		await logistics_test(false)
	elif "--capture-logistics" in args:
		await logistics_test(true)
	elif "--capture-ai" in args:
		await ai_test(true)
	elif "--capture-economy" in args:
		await economy_test(true)
	elif "--feature-probe" in args:
		for arg in args:
			if arg.begins_with("--probe-units="):
				bench_units = int(arg.get_slice("=", 1))
				start_benchmark()
				bench_phase = -1  # the drill army is spawned, but no benchmark runs
		await feature_probe()

# ---------------------------------------------------------------- quality

# What each level draws: graphics_levels.gd. Which one a computer gets: graphics_auto.gd.
# --quality=ultra|high|balanced|low|minimum overrides both.
func pick_quality() -> String:
	var asked := GraphicsAuto.asked()
	if asked != "": return asked
	return auto_graphics.pick() if GraphicsAuto.allowed() else "high"

func apply_quality() -> void:
	if GraphicsLevels.of(quality).grass > 0.0 and terrain_node != null and grass_nodes.is_empty():
		build_grass()
		for b in buildings:
			if not b.dead: clear_site_grass(b.root.position, logistics.radius if is_district(b.key) else b.footprint)
	GraphicsLevels.apply(self)
	if effects != null:
		effects.warm()

# ---------------------------------------------------------------- terrain

func soil_at(x: float, z: float) -> Color:
	var c := clampi(roundi((x-grid_origin.x)/grid_step),0,grid_size-1)
	var r := clampi(roundi((z-grid_origin.y)/grid_step),0,grid_size-1)
	return terrain_field[r*grid_size+c]

## How worn the ground is at (x, z) by the dirt tracks (0 grass .. 1 bare).
func track_at(x: float, z: float) -> float:
	if tracks_mask.is_empty():
		return 0.0
	var c := roundi((x - grid_origin.x) / grid_step)
	var r := roundi((z - grid_origin.y) / grid_step)
	if c < 0 or r < 0 or c >= grid_size or r >= grid_size:
		return 0.0
	return float(tracks_mask[r * grid_size + c]) / 255.0

func height_at(x: float, z: float) -> float:
	var gx := clampf((x - grid_origin.x) / grid_step, 0, grid_size - 1.001)
	var gz := clampf((z - grid_origin.y) / grid_step, 0, grid_size - 1.001)
	var c := int(gx)
	var r := int(gz)
	var fx := gx - c
	var fz := gz - r
	return _grid_height(r * grid_size + c, fx, fz)

## The same on the land as it is drawn: for what is planted by the water and never moves.
func drawn_height_at(x: float, z: float) -> float:
	var h := height_at(x, z)
	if drawn.is_empty(): return h
	var gx := clampf((x - grid_origin.x) / grid_step, 0, grid_size - 1.001)
	var gz := clampf((z - grid_origin.y) / grid_step, 0, grid_size - 1.001)
	var i := int(gz) * grid_size + int(gx)
	var n := grid_size
	var fx := gx - int(gx)
	return h + lerpf(lerpf(drawn[i] - heights[i], drawn[i + 1] - heights[i + 1], fx), lerpf(drawn[i + n] - heights[i + n], drawn[i + n + 1] - heights[i + n + 1], fx), gz - int(gz))

func _grid_height(i: int, fx: float, fz: float) -> float:
	var top := lerpf(heights[i], heights[i + 1], fx)
	var bottom := lerpf(heights[i + grid_size], heights[i + grid_size + 1], fx)
	return lerpf(top, bottom, fz)

func normal_at(x: float, z: float) -> Vector3:
	var e := grid_step
	# At integral grid spacing, all four neighbours share interpolation weights.
	# Keep the original clamped sampling on the rim and for fractional spacings.
	if e == 1.0 or e == 2.0 or e == 4.0:
		var gx := (x-grid_origin.x)/e
		var gz := (z-grid_origin.y)/e
		if gx>=1 and gz>=1 and gx<grid_size-2.001 and gz<grid_size-2.001:
			var i := int(gz)*grid_size+int(gx)
			var fx := gx-int(gx)
			var fz := gz-int(gz)
			return Vector3(_grid_height(i-1,fx,fz)-_grid_height(i+1,fx,fz),2.*e,_grid_height(i-grid_size,fx,fz)-_grid_height(i+grid_size,fx,fz)).normalized()
	return Vector3(height_at(x - e, z) - height_at(x + e, z), 2.0 * e, height_at(x, z - e) - height_at(x, z + e)).normalized()

func build_terrain() -> void:
	var landscape := preload("res://scripts/landscape.gd")
	climate = landscape.climate(match_config.get("map","island"))
	terrain_field = landscape.field(self)
	var highest := float(map.seaLevel)
	for h in heights:
		highest = maxf(highest,h)
	relief_height = maxf(highest-float(map.seaLevel),12.0)
	RenderingServer.global_shader_parameter_set("relief",Vector4(float(map.seaLevel),relief_height,climate.y,climate.x))
	var n := grid_size
	drawn = preload("res://scripts/shoreline.gd").soften(heights, n, float(map.seaLevel))
	drawn = preload("res://scripts/crags.gd").carve(drawn, heights, n, grid_step, float(map.seaLevel))
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	vertices.resize(n * n)
	normals.resize(n * n)
	for r in range(n):
		for c in range(n):
			var i := r * n + c
			vertices[i] = Vector3(grid_origin.x + c * grid_step, drawn[i], grid_origin.y + r * grid_step)
			var hl := drawn[r * n + maxi(c - 1, 0)]
			var hr := drawn[r * n + mini(c + 1, n - 1)]
			var hd := drawn[maxi(r - 1, 0) * n + c]
			var hu := drawn[mini(r + 1, n - 1) * n + c]
			normals[i] = Vector3(hl - hr, 2.0 * grid_step, hd - hu).normalized()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = terrain_field
	var material := ShaderMaterial.new()
	material.shader = load("res://shaders/terrain.gdshader")
	for layer in TERRAIN_LAYERS:
		material.set_shader_parameter(layer + "_albedo", _terrain_texture("res://assets/terrain/%s_color.jpg" % _terrain_photo(layer)))
		material.set_shader_parameter(layer + "_normal", _terrain_texture("res://assets/terrain/%s_normal.jpg" % _terrain_photo(layer)))
	material.set_shader_parameter("sea_level", float(map.seaLevel))
	material.set_shader_parameter("noise_tex", noise_texture)
	tracks_mask = preload("res://scripts/tracks.gd").build(self)
	material.set_shader_parameter("tracks_tex", ImageTexture.create_from_image(preload("res://scripts/tracks.gd").lines(self)))
	material.set_shader_parameter("tracks_rect", Vector4(grid_origin.x, grid_origin.y, grid_size * grid_step, grid_size * grid_step))
	terrain_node = MeshInstance3D.new()
	terrain_node.material_override = material
	terrain_node.name = "Terrain"
	add_child(terrain_node)
	terrain_tiles = Tiles.lay(terrain_node, arrays, n, n)   # the node itself carries only the material they share
	GraphicsLevels.dress_ground(self)

func build_sea() -> void:
	# Large enough to reach the horizon from any RTS camera angle; fine over the map, wide toward the horizon (sea_mesh.gd).
	var plane: Dictionary = preload("res://scripts/sea_mesh.gd").build(float(map.mapSize) * 0.5, maxf(2100.0, float(map.mapSize) * 1.6))
	var material := ShaderMaterial.new()
	material.shader = load("res://shaders/water.gdshader")
	material.set_shader_parameter("tropical",climate.z)
	material.set_shader_parameter("river_half",float(map.mapSize)*.5 if match_config.get("map")=="rivers" else 0.0)
	material.set_shader_parameter("noise_tex", noise_texture)
	sea_node = MeshInstance3D.new()
	sea_node.material_override = material
	sea_node.position.y = float(map.seaLevel)
	# Lakes are still water: the shader draws them calm, without surf.
	var lakes := Image.create_from_data(grid_size, grid_size, false, Image.FORMAT_R8, _lake_bytes())
	material.set_shader_parameter("lake_tex", ImageTexture.create_from_image(lakes))
	material.set_shader_parameter("lake_rect", Vector4(grid_origin.x, grid_origin.y, grid_size * grid_step, grid_size * grid_step))
	material.set_shader_parameter("floor_map", ImageTexture.create_from_image(Image.create_from_data(grid_size, grid_size, false, Image.FORMAT_RF, drawn.to_byte_array())))
	# Where the swell must die down: over land, lakes and water shallower than 1.5 m.
	var calm := PackedByteArray()
	calm.resize(heights.size()*2)
	var shelf: PackedFloat32Array = preload("res://scripts/shoreline.gd").shelf(heights, grid_size, float(map.seaLevel), 24.0)
	for i in range(heights.size()):
		var depth: float = float(map.seaLevel) - heights[i]
		calm[2*i+1] = roundi(clampf(shelf[i],0.0,1.0)*255.0)
		calm[2*i] = int(clampf(1.0 - (depth - 0.3) / 1.2, 0.0, 1.0) * 255.0) if lake_mask[i] == 0 else 255
	material.set_shader_parameter("depth_map", ImageTexture.create_from_image(Image.create_from_data(grid_size, grid_size, false, Image.FORMAT_RG8, calm)))
	sea_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sea_node.name = "Sea"
	add_child(sea_node)
	Tiles.lay(sea_node, plane.arrays, plane.line.size(), plane.line.size(), func(r: Rect2i) -> bool:
		return _any_water(plane.line[r.position.x], plane.line[r.end.x], plane.line[r.position.y], plane.line[r.end.y]))

## Whether any ground between these lines lies low enough for the sea to show, even at the crest of a wave.
func _any_water(x0: float, x1: float, z0: float, z1: float) -> bool:
	var half := float(map.mapSize) * 0.5
	if x0 < -half or x1 > half or z0 < -half or z1 > half: return true
	var top := float(map.seaLevel) + 2.5
	for r in range(maxi(floori((z0 - grid_origin.y) / grid_step), 0), mini(ceili((z1 - grid_origin.y) / grid_step), grid_size - 1) + 1):
		for c in range(maxi(floori((x0 - grid_origin.x) / grid_step), 0), mini(ceili((x1 - grid_origin.x) / grid_step), grid_size - 1) + 1):
			if heights[r * grid_size + c] < top: return true
	return false

## Whether a lake (not the sea) lies within `reach` cells of this place.
func lake_within(x: float, z: float, reach: int) -> bool:
	var c := roundi((x - grid_origin.x) / grid_step)
	var r := roundi((z - grid_origin.y) / grid_step)
	for rr in range(maxi(r - reach, 0), mini(r + reach, grid_size - 1) + 1):
		for cc in range(maxi(c - reach, 0), mini(c + reach, grid_size - 1) + 1):
			if lake_mask[rr * grid_size + cc] == 1: return true
	return false

func _lake_bytes() -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(lake_mask.size())
	for i in range(lake_mask.size()):
		out[i] = 255 if lake_mask[i] == 1 else 0
	return out

## Clear, hard daylight: a strong warm sun over weak blue shade, so everything throws a dark, readable shadow. weather.gd works from
## the same figures.
const SUN_COLOR := Color("ffe9c4")
const SUN_ENERGY := 2.35
const AMBIENT_ENERGY := 0.64

func build_environment() -> void:
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("2f6fb8")
	sky_material.sky_horizon_color = Color("cfdde8")
	sky_material.ground_horizon_color = Color("cfdde8")
	sky_material.sky_energy_multiplier = 1.15
	sky_material.ground_bottom_color = Color("7d97a4")
	sky_material.sun_angle_max = 20
	sky_plain = Sky.new()
	sky_plain.sky_material = sky_material
	var cloud_shader := ShaderMaterial.new()
	cloud_shader.shader = load("res://shaders/sky.gdshader")
	cloud_shader.set_shader_parameter("noise_tex", noise_texture)
	cloud_sky_material = cloud_shader
	sky_cloud = Sky.new()
	sky_cloud.sky_material = cloud_shader
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky_cloud
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = AMBIENT_ENERGY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	# AgX keeps bright greens and skies from clipping to neon, like a film camera.
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.18
	env.tonemap_white = 12.0
	env.ssao_enabled = true
	env.ssao_radius = 2.0
	env.ssao_intensity = 2.2
	env.glow_enabled = true
	env.glow_intensity = 0.4
	env.glow_hdr_threshold = 1.35   # (only the sun's glints bloom, not the whole sea)
	env.fog_enabled = true
	env.fog_light_color = Color("b3c7d3")
	env.fog_density = 0.00036
	env.fog_aerial_perspective = 0.2  # distant land takes on the sky's blue: depth
	env.fog_sky_affect = 0.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.16
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	sun = DirectionalLight3D.new()
	# A lower, warmer sun: longer shadows that show the relief and the height of buildings.
	sun.rotation_degrees = Vector3(-34, -48, 0)
	sun.light_color = SUN_COLOR
	sun.light_energy = SUN_ENERGY
	sun.light_angular_distance = 0.5
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 320
	sun.directional_shadow_blend_splits = true
	sun.shadow_blur = 1.4
	add_child(sun)

# ---------------------------------------------------------------- trees

# The trees (env_trees.gd): Blender-made species chosen by the ground and the grove, with the bushes at the edges of the groves.
func build_trees() -> void:
	preload("res://scripts/env_trees.gd").build(self)
	preload("res://scripts/env_ground.gd").build(self)   # shrubs, ferns, logs, stumps, reeds and shore pebbles
	preload("res://scripts/env_rocks.gd").build(self)   # boulders, scree and outcrops by the lie of the land

func mesh_transform(root: Node3D, node: Node3D) -> Transform3D:
	var result := Transform3D.IDENTITY
	var current: Node = node
	while current and current != root:
		if current is Node3D:
			result = (current as Node3D).transform * result
		current = current.get_parent()
	return result

# ---------------------------------------------------------------- grass

## The meadow from atlas cards (foliage_cards.gd): grass tufts of twelve kinds and wildflowers among them, in 32 m cells drawn only
## near the camera. Shrubs, ferns, logs, reeds and pebbles are Blender models (env_ground.gd).
func build_grass() -> void:
	var Cards := preload("res://scripts/foliage_cards.gd")
	Cards.material("grass").set_shader_parameter("weather",noise_texture)
	var level := GraphicsLevels.of(quality)
	var density: float = 0.5 * level.grass_share
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var half := float(map.mapSize) * 0.5
	var cell := 32.0
	var per_cell := int(cell * cell * density)
	var sea := float(map.seaLevel)
	var cx := -half
	while cx < half:
		var cz := -half
		while cz < half:
			var spots := {"grass": [], "flowers": []}
			for i in range(per_cell):
				var x := cx + rng.randf() * cell
				var z := cz + rng.randf() * cell
				var y := height_at(x, z)
				# Consume yaw even for rejected samples to preserve the seeded landscape.
				var yaw := rng.randf() * TAU
				if y < sea + 1.15 or track_at(x, z) > 0.25 or normal_at(x, z).y < 0.94:
					continue
				var r := rng.randf()
				var soil := soil_at(x,z)
				var dry := soil.r
				var tuft := smoothstep(-.52,.52,noise_texture.noise.get_noise_2d(x*6.0,z*6.0))
				if r < smoothstep(.62,1.0,dry)*.93 or soil.g>.76 and tuft<.5:
					continue
				var size := lerpf(.62,1.42,tuft)*(1.0-.43*dry)
				var tone := clampf(.45*tuft+.55*rng.randf(),0,1)
				if r > .95 and tuft > .42 and dry < .68:
					spots.flowers.append({"pos": Vector3(x, y - 0.05, z), "scale": size*rng.randf_range(.72, 1.16), "yaw": yaw, "cell": rng.randi() % Cards.cell_count("flowers"), "tone": tone, "dry": dry})
				else:
					spots.grass.append({"pos": Vector3(x, y - 0.05, z), "scale": size*rng.randf_range(.85, 1.45), "yaw": yaw, "cell": 0, "tone": tone, "dry": dry})
			for kind in spots:
				var list: Array = spots[kind]
				if list.size() < (6 if kind == "grass" else 1):
					continue
				var node: MultiMeshInstance3D = Cards.patch(kind, list)
				node.set_meta("cell_center", Vector2(cx + cell * 0.5, cz + cell * 0.5))
				node.set_meta("reach", 0.8 if kind == "flowers" else 1.0)
				node.set_meta("sown", level.grass_share)
				node.visibility_range_end_margin = 12.0
				add_child(node)
				grass_nodes.append(node)
				var gk := Vector2i(floori((cx + cell * 0.5) / 32.0), floori((cz + cell * 0.5) / 32.0))
				if not grass_cells.has(gk):
					grass_cells[gk] = []
				grass_cells[gk].append(node)
			cz += cell
		cx += cell
	GraphicsLevels.dress_grass(self)

# ---------------------------------------------------------------- buildings

func model_bounds(root: Node3D) -> AABB:
	var result := AABB()
	var first := true
	for mesh_instance in root.find_children("*", "MeshInstance3D", true, false):
		var bounds: AABB = mesh_transform(root, mesh_instance) * mesh_instance.get_aabb()
		result = bounds if first else result.merge(bounds)
		first = false
	return result

func footprint_of(key: String) -> float:
	return BUILDING_SIZE.get(key, float(building_defs.get(key, {}).get("size", 6)) * 1.9)

# The building's model, centred and scaled to its footprint (also used for the
# placement preview).
func building_model(key: String, x: float, z: float) -> Node3D:
	if key == "fishingPlatform":
		if preload("res://scripts/building_models.gd").has_blender("fishingPlatform"):
			return preload("res://scripts/building_models.gd").build_blender("fishingPlatform")
		# A smaller platform with no flare: trawlers' deck, derrick and a net winch.
		var art_f := preload("res://scripts/deposit_art.gd").new(self)
		var raft := Node3D.new()
		var mesh_f := MeshInstance3D.new()
		mesh_f.mesh = art_f._mesh_for("platform")
		mesh_f.scale = Vector3.ONE * 0.7
		raft.add_child(mesh_f)
		return raft
	if key == "offshoreRig":
		if preload("res://scripts/building_models.gd").has_blender("offshoreRig"):
			return preload("res://scripts/building_models.gd").build_blender("offshoreRig")   # modelled in Blender, with its own flare
		var art := preload("res://scripts/deposit_art.gd").new(self)
		var platform := Node3D.new()
		var mesh := MeshInstance3D.new()
		mesh.mesh = art._mesh_for("platform")
		platform.add_child(mesh)
		platform.add_child(art._flare())
		return platform
	if key == "extractor":
		# The mine, rig or quarry for the resource under it.
		var dep = deposit_near(Vector3(x, 0, z), 8.0)
		var blend: String = districts.extractor_model(dep.type if dep != null else "")
		if blend != "":
			var made: Node3D = preload("res://scripts/building_models.gd").build_blender(blend)
			made.scale = Vector3.ONE * 0.62
			return made
		return Node3D.new()
	if key in ["missileSilo", "ammoDepot", "strategicComplex", "specialLab"]:
		return bunker_model(key)
	if key in ["aiDataCenter", "fusionCell"]:
		return preload("res://scripts/ai_directorate.gd").model(self, key)
	var path: String = BUILDING_MODELS.get(key, "res://assets/building-a.glb")
	if key == "cottage":
		path = ["res://assets/House_A.glb", "res://assets/House_B.glb", "res://assets/House_C.glb"][absi(int(x * 7.0 + z * 3.0)) % 3]
	var model: Node3D = load(path).instantiate()
	var bounds := model_bounds(model)
	var footprint := footprint_of(key)
	var factor := minf(footprint / maxf(maxf(bounds.size.x, bounds.size.z), 0.01), footprint * 1.1 / maxf(bounds.size.y, 0.01))
	model.scale = Vector3.ONE * factor
	model.position = Vector3(-bounds.get_center().x * factor, -bounds.position.y * factor, -bounds.get_center().z * factor)
	return model

## Tells the models which flag belongs to each nation's colour, for the poles on their roofs and in their yards.
func hand_out_flags() -> void:
	var pictures: Dictionary = preload("res://scripts/building_models.gd").pictures
	pictures.clear()
	for id in range(map.nations.size()):
		var colour := Color(map.nations[id].color)
		pictures[colour.to_html()] = preload("res://scripts/flags.gd").cloth(preload("res://scripts/factions.gd").identity(self, id), colour)

# A pole in the corner of the plot flies the owner's colours.
func add_flag(root: Node3D, footprint: float, owner: int) -> void:
	var pole := MeshInstance3D.new()
	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.07
	pole_mesh.bottom_radius = 0.09
	pole_mesh.height = 7.0
	pole.mesh = pole_mesh
	pole.material_override = cached_material("flagpole", func(): return matte(Color("c8c8c0"), 0.4, 0.7))
	var corner := Vector3(footprint * 0.48, 3.5, footprint * 0.48) if footprint < 8.0 else Vector3(cos(deg_to_rad(330.0)) * 8.6, 3.5, sin(deg_to_rad(330.0)) * 8.6)
	pole.position = corner
	root.add_child(pole)
	var flag := MeshInstance3D.new()
	var colour := Color(map.nations[owner].color) if owner < map.nations.size() else Color.WHITE
	flag.mesh = preload("res://scripts/building_models.gd").flag_sheet(Vector2(2.1, 1.7))
	flag.material_override = preload("res://scripts/building_models.gd").flag(colour)
	flag.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flag.position = corner + Vector3(0.07, 2.6, 0)
	pole.set_meta("owner_flag", owner)
	flag.set_meta("owner_flag", owner)   # (taken down when the building changes hands: towns.gd)
	root.add_child(flag)

# Low reinforced-concrete blocks: a launch control bunker with a blast wall
# and a radar mast, or a row of earth-banked magazines.
func bunker_model(key: String) -> Node3D:
	var root := Node3D.new()
	var concrete := cached_material("bunker-concrete", func():
		var m := StandardMaterial3D.new()
		m.albedo_texture = load("res://assets/architecture/concrete_diffuse.jpg")
		m.normal_enabled = true
		m.normal_texture = load("res://assets/architecture/concrete_normal.jpg")
		m.uv1_triplanar = true
		m.uv1_scale = Vector3.ONE * 0.25
		m.albedo_color = Color("9a9890")
		return m)
	var steel := cached_material("bunker-steel", func(): return matte(Color("3b3f40"), 0.5, 0.6))
	var earth := cached_material("bunker-earth", func(): return matte(Color("56613a"), 0.95))
	var parts: Array
	var hazard := cached_material("bunker-hazard", func(): return matte(Color("c9a227"), 0.6))
	if key == "strategicComplex":
		# A long assembly hall, earth-banked storage bays and a vent stack.
		parts = [
			[Vector3(10.0, 3.6, 6.0), Vector3(0, 1.8, -1.0), concrete],
			[Vector3(10.4, 0.4, 6.4), Vector3(0, 3.8, -1.0), concrete],
			[Vector3(3.0, 2.0, 3.6), Vector3(-3.4, 1.0, 4.0), earth],
			[Vector3(3.0, 2.0, 3.6), Vector3(0.0, 1.0, 4.0), earth],
			[Vector3(3.0, 2.0, 3.6), Vector3(3.4, 1.0, 4.0), earth],
			[Vector3(1.6, 1.4, 0.2), Vector3(-3.4, 0.7, 5.85), steel],
			[Vector3(1.6, 1.4, 0.2), Vector3(0.0, 0.7, 5.85), steel],
			[Vector3(1.6, 1.4, 0.2), Vector3(3.4, 0.7, 5.85), steel],
			[Vector3(0.9, 8.0, 0.9), Vector3(4.2, 4.0, -3.0), concrete],
			[Vector3(10.0, 0.25, 0.1), Vector3(0, 0.9, -4.1), hazard],
		]
	elif key == "specialLab":
		# A sealed laboratory block with filtered vents and a hazard stripe.
		parts = [
			[Vector3(7.0, 3.0, 5.0), Vector3(0, 1.5, 0), concrete],
			[Vector3(7.4, 0.3, 5.4), Vector3(0, 3.15, 0), steel],
			[Vector3(0.6, 2.4, 0.6), Vector3(-2.4, 4.4, -1.4), steel],
			[Vector3(0.6, 2.4, 0.6), Vector3(-1.2, 4.4, -1.4), steel],
			[Vector3(1.4, 0.9, 1.4), Vector3(2.2, 3.75, 1.0), steel],
			[Vector3(7.0, 0.3, 0.1), Vector3(0, 2.2, 2.55), hazard],
			[Vector3(1.6, 2.0, 0.2), Vector3(0, 1.0, 2.6), steel],
		]
	elif key == "missileSilo":
		parts = [
			[Vector3(7.0, 2.6, 5.0), Vector3(0, 1.3, 0), concrete],
			[Vector3(7.6, 0.4, 5.6), Vector3(0, 2.8, 0), concrete],
			[Vector3(1.6, 1.8, 0.2), Vector3(-1.6, 0.9, 2.55), steel],
			[Vector3(9.0, 3.2, 0.9), Vector3(0, 1.6, -3.6), concrete],
			[Vector3(0.25, 7.0, 0.25), Vector3(2.8, 6.0, 1.6), steel],
			[Vector3(1.8, 0.1, 0.1), Vector3(2.8, 8.0, 1.6), steel],
			[Vector3(1.2, 0.8, 1.2), Vector3(-2.4, 3.4, -1.0), steel],
		]
	else:
		parts = []
		for i in range(3):
			var x := (i - 1) * 3.2
			parts.append([Vector3(2.6, 2.2, 6.0), Vector3(x, 1.1, 0), earth])
			parts.append([Vector3(2.0, 1.6, 0.2), Vector3(x, 0.8, 3.05), concrete])
			parts.append([Vector3(1.0, 1.2, 0.12), Vector3(x, 0.6, 3.16), steel])
	for p in parts:
		var mesh := BoxMesh.new()
		mesh.size = p[0]
		var part := MeshInstance3D.new()
		part.mesh = mesh
		part.position = p[1]
		part.material_override = p[2]
		root.add_child(part)
	return root

## Creates a building entity. Unbuilt buildings are construction sites.
func snap_to_hex(at: Vector3) -> Vector3:
	var c: Vector3 = logistics.hex_center(logistics.world_hex(at))
	return c

func is_district(key: String) -> bool:
	return key != "extractor" and not building_defs.get(key, {}).get("water", false)

func place_building(key: String, at: Vector3, owner: int, built: bool, turn := 0) -> Dictionary:
	clear_ruins(key, at)
	if is_district(key):
		return place_district(key, at, owner, built, turn)
	var b := {"key": key, "x": at.x, "z": at.z}
	var model := building_model(key, at.x, at.z)
	var footprint := footprint_of(key)
	var root := Node3D.new()
	root.add_child(model)
	# Built on the highest corner of its footprint, with a stone plinth that
	# buries into the slope rather than floating above it.
	var half := footprint * 0.55
	var lowest := INF
	var highest := -INF
	for corner in [Vector2(-half, -half), Vector2(half, -half), Vector2(-half, half), Vector2(half, half), Vector2.ZERO]:
		var h := height_at(b.x + corner.x, b.z + corner.y)
		lowest = minf(lowest, h)
		highest = maxf(highest, h)
	root.position = Vector3(b.x, highest, b.z)
	if building_defs[key].get("water", false):
		root.position.y = float(map.seaLevel) + 0.5
	building_spots.append(Vector3(b.x, footprint, b.z))
	var plinth := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(footprint * 1.04, highest - lowest + 1.2, footprint * 1.04)
	plinth.mesh = box
	var stone := StandardMaterial3D.new()
	stone.albedo_texture = load("res://assets/architecture/concrete_diffuse.jpg")
	stone.normal_enabled = true
	stone.normal_texture = load("res://assets/architecture/concrete_normal.jpg")
	stone.roughness_texture = load("res://assets/architecture/concrete_roughness.jpg")
	stone.uv1_triplanar = true
	stone.uv1_scale = Vector3.ONE * 0.18
	plinth.material_override = stone
	plinth.position.y = -box.size.y * 0.5 + 0.12
	root.add_child(plinth)
	if building_defs[key].get("water", false): plinth.visible = false
	add_child(root)
	SiteClearing.fell(self, SiteClearing.conflicts(self, key, at).trees)  # no tree grows through a building
	return register_building(key, owner, built, root, model, footprint, at)

## Civilization-style: the building owns the whole hex, with a district tile,
## props and streets (districts.gd).
## `turn` (sixths of a circle) faces the building another way; the hex and its streets stay as they are.
func place_district(key: String, at: Vector3, owner: int, built: bool, turn := 0) -> Dictionary:
	var centre := snap_to_hex(at)
	var city := 0
	for hex in district_hex:
		if not district_hex[hex].dead and district_hex[hex].owner == owner:
			city += 1
	var t := clock()
	var parts: Dictionary = districts.build(key, centre, fmod(absf(centre.x * 0.37 + centre.z * 0.61), 7.0), owner, city)
	var root := Node3D.new()
	root.position = Vector3(centre.x, parts.floor_y, centre.z)
	add_child(root)
	parts.pad.position.y = centre.y - parts.floor_y
	if not key in Construction.FIXED: parts.container.rotation.y = TAU / 6.0 * (turn + Districts.block_turn(key, centre))
	root.add_child(parts.pad)
	root.add_child(parts.container)
	building_spots.append(Vector3(centre.x, DISTRICT_NAV_SIZE, centre.z))
	var footprint: float = logistics.radius * 0.85 if districts.style_of(key) == 1 and not key in ["housing", "apartments"] else footprint_of(key)
	t = lap("    place: model", t)
	SiteClearing.fell(self, SiteClearing.conflicts(self, key, centre).trees)  # the whole hex is cleared
	t = lap("    place: trees", t)
	var entity := register_building(key, owner, built, root, parts.container, footprint, centre)
	t = lap("    place: site", t)
	entity.pad = parts.pad
	entity.country = parts.country   # a village's own ground: no paved street round it (town.gd)
	entity.turn = turn
	entity.block = Districts.second_block(key, centre)
	entity.hex = logistics.world_hex(centre)
	district_hex[entity.hex] = entity
	return entity

func register_building(key: String, owner: int, built: bool, root: Node3D, model: Node3D, footprint: float, at: Vector3) -> Dictionary:
	clear_site_grass(at, logistics.radius if is_district(key) else footprint)
	var def: Dictionary = building_defs.get(key, {"name": key, "hp": 500, "buildTime": 10, "trains": [], "provides": {}, "desc": "", "cost": {}})
	if key == "samSite":
		def = preload("res://scripts/air_defence_systems.gd").def_for(self, owner, def)   # the nation's own battery, its name and data
	var entity := {
		"key": key, "owner": owner, "def": def, "root": root, "model": model, "footprint": footprint,
		"built": built, "progress": 1.0 if built else 0.0, "hp": float(def.hp), "max_hp": float(def.hp),
		"queue": [], "queue_costs": [], "queue_prog": 0.0, "dead": false, "builders": 0, "deposit": null,
		# Target fields shared with units, so combat treats both alike.
		"node": root, "vehicle": true, "is_building": true, "dmg": 0.0, "enemy": null, "target": null, "attack_move": false,
	}
	# A flag on town halls and military sites only: the borders already say
	# whose land it is, and a flag on every house cluttered the town.
	if def.get("settlement") != null or def.get("cat", "") == "military" or key == "hq":
		add_flag(root, footprint, owner)
	if def.get("onDeposit", false):
		var dep = deposit_near(at, 6.0)
		if dep != null:
			dep.extractor = entity
			entity.deposit = dep
			if dep.get("water", false): dep.node.hide()
			deposit_marker(dep, false)
	if not built:
		entity.full_scale_y = model.scale.y
		if construction != null: construction.begin(entity)  # it rises course by course (construction.gd)
	var national_hp: float = preload("res://scripts/additional_factions.gd").building_health(self, owner, key)
	entity.hp *= national_hp
	entity.max_hp *= national_hp
	buildings.append(entity)
	var b_rad := ceili((footprint * 0.5 + 4.0) / GRID)
	var bcx := floori(at.x / GRID)
	var bcz := floori(at.z / GRID)
	for dx in range(-b_rad, b_rad + 1):
		for dz in range(-b_rad, b_rad + 1):
			var bk := Vector2i(bcx + dx, bcz + dz)
			if not b_grid.has(bk):
				b_grid[bk] = []
			b_grid[bk].append(entity)
	_notify_traffic()
	return entity

func _notify_traffic() -> void:
	if is_instance_valid(traffic_ctrl) and traffic_ctrl.has_method("invalidate"):
		traffic_ctrl.invalidate()

func clear_site_grass(at: Vector3, radius: float) -> void:
	if grass_cells.is_empty():
		return
	var reach := radius + 24.0
	var gspan := ceili(reach / 32.0)
	var gcx := floori(at.x / 32.0)
	var gcz := floori(at.z / 32.0)
	var at2 := Vector2(at.x, at.z)
	for dx in range(-gspan, gspan + 1):
		for dz in range(-gspan, gspan + 1):
			var bucket = grass_cells.get(Vector2i(gcx + dx, gcz + dz))
			if bucket == null:
				continue
			for patch in bucket:
				if patch.get_meta("cell_center", Vector2.INF).distance_to(at2) > reach: continue
				var mm: MultiMesh = patch.multimesh
				for i in range(mm.instance_count):
					var xf := mm.get_instance_transform(i)
					if Vector2(xf.origin.x - at.x, xf.origin.z - at.z).length() <= radius:
						xf.basis = Basis.from_scale(Vector3.ZERO)
						mm.set_instance_transform(i, xf)

## Streets in each district run toward neighbouring districts of the same
## owner and toward every road or railway that enters its hex. Roads are not
## drawn inside district hexes (logistics.gd), so the two join up.
func refresh_streets() -> void:
	_streets_due = -1
	_join_streets()
	if town != null: town.refresh()
	if fields == null: fields = preload("res://scripts/fields.gd").new(self)
	fields.refresh()
	logistics.rebuild_mesh()

## The same in play, after a building or a road has changed: over the next frames, one part in each, and once however many
## asked. All of it at once, for every nation's every new building, was a jolt of 30 to 200 ms.
func streets_changed() -> void:
	_streets_due = 0

var _streets_due := -1     # the part that comes next; -1: nothing to do

func _streets_step() -> void:
	if _streets_due < 0:
		logistics.draw_waiting()
		return
	var t := clock()
	match _streets_due:
		0:
			_join_streets()
			if fields != null: fields.from = 0
		1:
			if town != null and town.refresh(4000): _streets_due -= 1     # (the rest in the next frames)
		2:
			if fields == null: fields = preload("res://scripts/fields.gd").new(self)
			if fields.refresh(1): _streets_due -= 1     # (more villages to see to: again in the next frame)
		3: logistics.rebuild_mesh(true)
	spent("    streets part %d" % clampi(_streets_due, 0, 3), t)
	_streets_due = _streets_due + 1 if _streets_due < 3 else -1

## Tells a block's ground which streets it has, and whether its lamps have electricity (homefront.gd).
func town_light(b: Dictionary) -> void:
	districts.set_streets(b.pad, int(b.get("streets", 0)) | (16384 if b.get("blackout", false) else 0))
	if town != null: town.light(b)

## Which streets of each district join its neighbours'.
func _join_streets() -> void:
	var links := {}
	for e in logistics.edges.values():
		if e.hp > 0.0:
			links[[e.a, e.b]] = true
			links[[e.b, e.a]] = true
	for hex in district_hex:
		var b: Dictionary = district_hex[hex]
		if b.dead:
			continue
		var centre: Vector3 = logistics.hex_center(hex)
		var mask := 0
		# A building that fills its whole hex (an airfield's runway, a stadium,
		# a refinery...) has no streets running through it.
		var ring: int = town.street_bits(hex, b) if town != null else 0
		b.streets = ring
		if not logistics.has_district_streets(b.key):
			town_light(b)
			continue
		for d in logistics.DIRECTIONS:
			var other: Vector2i = hex + d
			var neighbour = district_hex.get(other)
			var joined: bool = links.has([hex, other]) or (neighbour != null and not neighbour.dead and neighbour.owner == b.owner)
			if not joined:
				continue
			var towards: Vector3 = logistics.hex_center(other) - centre
			var k := posmod(int(roundf(rad_to_deg(atan2(towards.z, towards.x)) / 60.0)), 6)
			mask |= 1 << k
		b.streets = mask | ring
		town_light(b)
		if b.key == "farm":
			var rows: Node = b.model.get_node_or_null("CropRows")
			if rows != null:
				rows.set_instance_shader_parameter("streets",mask)

# ---------------------------------------------------------------- deposits

# Resource deposits from the map: a cluster of rocks tinted by type, oil as a
# dark glossy seep. Sea deposits need ships and are not shown yet.
func build_deposits() -> void:
	# Every resource, on land and at sea, as a readable site (deposit_art.gd).
	var types: Dictionary = map.get("depositTypes", {})
	var art := preload("res://scripts/deposit_art.gd").new(self)
	for d in map.deposits:
		var def: Dictionary = types.get(d.type, {})
		if def.is_empty():
			continue
		var water: bool = def.get("water", false)
		var at := Vector3(d.x, float(map.seaLevel) if water else height_at(d.x, d.z), d.z)
		var node := art.build(d.type, at, fmod(d.x * 3.7 + d.z, TAU))
		add_child(node)
		deposits.append({"type": d.type, "def": def, "pos": node.position, "node": node, "extractor": null, "water": water})

## Shows or hides a deposit's map marker (hidden while a building works it).
func deposit_marker(dep: Dictionary, on: bool) -> void:
	if is_instance_valid(dep.get("node")):
		var icon: Node = dep.node.find_child("Icon", true, false)
		if icon != null:
			icon.visible = on

func deposit_near(at: Vector3, radius: float):
	var best = null
	var best_d := radius
	for d in deposits:
		var gap := Vector2(d.pos.x - at.x, d.pos.z - at.z).length()
		if gap < best_d:
			best_d = gap
			best = d
	return best

# ---------------------------------------------------------------- units

## A soldier's model in the uniform of `owner`'s army; `tone` (-1..1) tells one man's skin from the next.
func dressed_person(key: String, owner: int, tone: float) -> Node3D:
	var colours: Dictionary = UNIFORMS[owner % UNIFORMS.size()]
	return People.build(key, Color(colours.main) * 1.0, Color(colours.pants), Color(map.nations[owner].color) if owner < map.nations.size() else Color.WHITE,
		People.skin_for(districts.home_style(preload("res://scripts/factions.gd").identity(self, owner)), tone), FieldFinish.soldier_dress(self, owner))

func spawn_unit(key: String, at: Vector3, owner: int) -> Dictionary:
	if key in NAVAL or key in AIR:
		return spawn_craft(key, at, owner)
	var vehicle := key in VEHICLES
	var person: Node3D = null
	var person_key: String = key if key in INFANTRY else preload("res://scripts/additional_factions.gd").base(key)   # a national variant looks like the unit it is built on
	if not vehicle:
		person = dressed_person(person_key if People.has(person_key) else "soldier", owner, fposmod(sin(at.x * 12.9898 + at.z * 78.233) * 43758.5453, 1.0) * 2.0 - 1.0)
	var node := Node3D.new()
	var built: Dictionary = preload("res://scripts/vehicle_models.gd").build(self, key, owner) if vehicle else {}
	if built.is_empty() and vehicle and armor != null:
		built = armor.build(key, owner)
	var model: Node3D
	if not built.is_empty():
		model = built.root  # already in metres, facing +Z, standing on the ground
	elif person != null:
		model = person      # Blender-made: faces +Z, dressed, with its own clips
	else:
		model = tank_scene.instantiate()
	node.add_child(model)
	if built.is_empty():
		if vehicle:
			model.rotation.y = PI * 0.5  # the Quaternius tank's gun points along -X; units face +Z
		var bounds := model_bounds(model)
		var factor: float = (6.0 / maxf(maxf(bounds.size.x, bounds.size.z), 0.01)) if vehicle else (SOLDIER_HEIGHT / maxf(bounds.size.y, 0.01))
		model.scale = Vector3.ONE * factor
		model.position.y = -bounds.position.y * factor
	add_child(node)
	var turret: Node3D = null
	var dust: GPUParticles3D = null
	if not built.is_empty():
		turret = built.turret
		dust = make_dust()
		node.add_child(dust)
	elif vehicle:
		turret = dress_vehicle(model, owner)
		dust = make_dust()
		node.add_child(dust)
	var ring := MeshInstance3D.new()
	ring.mesh = SelectionMark.box(2.0, 3.4) if vehicle else SelectionMark.soldier()
	ring.material_override = SelectionMark.material()
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position.y = 0.12
	ring.visible = false
	node.add_child(ring)
	var players := model.find_children("*", "AnimationPlayer", true, false)
	var live_meshes := model.find_children("*", "MeshInstance3D", true, false).filter(func(m): return m.name != "Wreck")
	var unit := {
		"node": node, "ring": ring, "vehicle": vehicle, "selected": false, "target": null,
		"player": players[0] if not players.is_empty() else null, "clip": "", "owner": owner,
		"speed": TANK_SPEED if vehicle else SOLDIER_SPEED, "heading": 0.0, "moving": false,
		"turret": turret, "turret_lod1": built.get("turret_lod1"), "turret_yaw": 0.0, "dust": dust, "phase": at.x * 0.37 + at.z * 0.21,
		"meshes": live_meshes if vehicle else [], "shadow_meshes": live_meshes,
		"model": model, "model_file": built.get("model_file"), "clip_speed": PEOPLE_RUN_CLIP_SPEED if person != null else RUN_CLIP_SPEED,
		"axles": built.get("axles", []), "radar": built.get("radar"), "radar_lod1": built.get("radar_lod1"), "muzzle": built.get("muzzle", 4.2),
		"gun": built.get("gun"), "gun_base": built.gun.position if built.get("gun") != null else Vector3.ZERO,
		"gun_base_rot": built.gun.rotation if built.get("gun") != null else Vector3.ZERO,
		"commander": built.get("commander"), "limbs": built.get("limbs", []), "tracks": built.get("tracks", []), "track_loop": built.get("track_loop", 16.5), "wreck": built.get("wreck"),
	}
	# Combat stats come from the browser's config.js via the map export.
	var def: Dictionary = unit_defs.get(key, {"hp": 100, "dmg": 10, "range": 13, "cooldown": 1.0, "aggro": 24})
	var eng_kind := _engine_kind(key, false, false, false)
	unit.merge({
		"key": key, "hp": float(def.hp), "max_hp": float(def.hp), "dmg": float(def.dmg),
		"speed": float(def.speed) if def.has("speed") else unit.speed,
		"range": float(def.range), "cooldown": float(def.cooldown), "aggro": float(def.get("aggro", def.range)),
		"reload": randf() * minf(float(def.cooldown), 0.25), "search": randf() * 0.35, "enemy": null,
		"attack_move": false, "dead": false, "dead_time": 0.0, "stance": "",
		"path": PackedVector3Array(), "path_goal": Vector3.INF, "repath": 0.0, "build_site": null,
		"engine_kind": eng_kind,
		"engine": null,
	})
	if unit.player:
		# Looked up once: searching the clip list every frame was most of the CPU time.
		unit.run_clip = find_clip(unit.player, ["tank_forward"] if vehicle else ["run_gun", "run"])
		unit.idle_clip = "" if vehicle else find_clip(unit.player, ["idle_gun", "idle"])
		unit.shoot_clip = "" if vehicle else find_clip(unit.player, ["idle_shoot"])
		unit.death_clip = "" if vehicle else find_clip(unit.player, ["death"])
		unit.work_clip = find_clip(unit.player, ["interact"]) if key == "worker" else ""
		if unit.work_clip != "":
			unit.player.get_animation(unit.work_clip).loop_mode = Animation.LOOP_LINEAR
		if unit.shoot_clip != "":
			unit.player.get_animation(unit.shoot_clip).loop_mode = Animation.LOOP_LINEAR
		for clip in [unit.run_clip, unit.idle_clip]:
			if clip != "":
				unit.player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	place_on_ground(unit, at)
	if preload("res://scripts/additional_factions.gd").UNITS.has(key):
		unit.speed *= float(preload("res://scripts/additional_factions.gd").UNITS[key].scale.get("speed", 1.0))
	ForceCatalog.equip(self, unit)
	MissileData.fit(self, unit)
	if research:
		research.equip(unit)  # discoveries and rival tech set health, range and speed
	Squads.enlist(self, unit)   # a foot unit is a whole squad (squads.gd)
	units.append(unit)
	animate(unit, false)
	node.reset_physics_interpolation() # newly spawned units do not streak from the origin
	return unit

## A model of `key` (unit, vehicle, ship, aircraft or building) for the
## interface's picture cards, in the player's colours, wrapped in a holder so
## its bounds are measured in the stage's space.
func display_model(key: String) -> Node3D:
	var holder := Node3D.new()
	var model: Node3D = null
	var look: String = key if (key in NAVAL or key in AIR or key in VEHICLES or key in INFANTRY or key == "worker" or building_defs.has(key)) else preload("res://scripts/additional_factions.gd").base(key)   # (a national variant looks like the unit it is built on)
	if look in NAVAL or look in AIR:
		var built_craft: Dictionary = craft.build(look, 0)
		if built_craft.get("wreck") != null:
			built_craft.wreck.free()   # a portrait shows the living aircraft or warship
		model = built_craft.root
	elif look in VEHICLES:
		var from_file: Dictionary = preload("res://scripts/vehicle_models.gd").build(self, look, 0)
		if not from_file.is_empty() and from_file.get("wreck") != null:
			from_file.wreck.free()   # a portrait shows the living vehicle
		model = from_file.root if not from_file.is_empty() else (armor.build(look, 0).root if armor != null else tank_scene.instantiate())
	elif look == "worker" or look in INFANTRY:
		model = People.build(look if People.has(look) else "soldier", Color(UNIFORMS[0].main), Color(UNIFORMS[0].pants), Color(map.nations[0].color), Color(0.85, 0.66, 0.5), FieldFinish.soldier_dress(self, 0))
		var bounds := model_bounds(model)
		model.scale = Vector3.ONE * SOLDIER_HEIGHT / maxf(bounds.size.y, 0.01)
		for player in model.find_children("*", "AnimationPlayer", true, false):
			var idle := find_clip(player, ["idle_gun", "idle"])
			if idle != "":
				player.play(idle)
				player.seek(0.4, true)
	elif building_defs.has(key):
		if is_district(key):
			# The building as the city shows it: the district's architecture and
			# props, without the hex tile under it.
			var parts: Dictionary = districts.build(key, Vector3(0, height_at(0, 0), 0), 1.3, 0, 3)
			parts.pad.free()
			model = parts.container
			# Only the building: the district's props (lamps, trees, fences) spread
			# over the whole hex and would shrink it to a speck in the frame.
			if not key in ["airfield", "helipad", "forwardBase", "extractor"]:
				for child in model.get_children():
					if child is MeshInstance3D and is_same(child.material_override, districts.props_material):
						child.free()
		else:
			model = building_model(key, 0.0, 0.0)
			districts.tone(model, 0)  # the same weathered tones as in the city
	if model == null:
		return null
	holder.add_child(model)
	return holder

# Uniform colours per nation: olive, desert tan, urban grey, woodland brown.
const UNIFORMS := [
	{"main": Color("5d6446"), "pants": Color("4c5139"), "gear": Color("55594a")},
	{"main": Color("9a8a66"), "pants": Color("857656"), "gear": Color("7d7462")},
	{"main": Color("5f6668"), "pants": Color("4c5254"), "gear": Color("585d5f")},
	{"main": Color("6a5a44"), "pants": Color("514536"), "gear": Color("5a5040")},
]
const VEHICLE_PAINT := [Color("3a4029"), Color("7a6b4b"), Color("4a4f4f"), Color("4d4131")]
var unit_materials := {}
var ring_meshes := {}

func cached_material(key: String, make: Callable) -> Material:
	if not unit_materials.has(key):
		unit_materials[key] = make.call()
	return unit_materials[key]

func cached_ring_mesh(inner_r: float, thick: float, rings_n: int) -> TorusMesh:
	var key := "%.2f:%.2f:%d" % [inner_r, thick, rings_n]
	if not ring_meshes.has(key):
		var torus := TorusMesh.new()
		torus.inner_radius = inner_r
		torus.outer_radius = inner_r + thick
		torus.rings = rings_n
		torus.ring_segments = 4
		ring_meshes[key] = torus
	return ring_meshes[key]

func matte(color: Color, roughness := 0.88, metallic := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	return m

# Painted, weathered hull; the turret and gun move onto one pivot at the turret
# centre so the turret can traverse. Returns that pivot.
func dress_vehicle(model: Node3D, owner: int) -> Node3D:
	var shader: Shader = load("res://shaders/vehicle.gdshader")
	var shades := {"Main": 1.0, "Main_Light": 1.08, "Main_Dark": 0.78, "Main_Details": 0.5, "Wheels": 0.4}
	for mesh_instance in model.find_children("*", "MeshInstance3D", true, false):
		for i in range(mesh_instance.mesh.get_surface_count()):
			var source: Material = mesh_instance.mesh.surface_get_material(i)
			var name: String = source.resource_name if source else "Main"
			var key := "vehicle:%d:%s" % [owner, name]
			var material := cached_material(key, func():
				var m := ShaderMaterial.new()
				m.shader = shader
				m.set_shader_parameter("noise_tex", noise_texture)
				FieldFinish.dress(m, self, owner)
				m.set_shader_parameter("shade", shades.get(name, 1.0))
				m.set_shader_parameter("metal", 1.0 if name in ["Main_Details", "Wheels"] else 0.0)
				return m)
			mesh_instance.set_surface_override_material(i, material)
	var turret := model.get_node_or_null("Tank_Turret") as Node3D
	var gun := model.get_node_or_null("Tank_Gun") as Node3D
	if not turret:
		return null
	var box: AABB = turret.transform * turret.get_aabb()
	var pivot := Node3D.new()
	pivot.name = "TurretPivot"
	model.add_child(pivot)
	pivot.position = box.get_center()
	# FBX models arrive rotated from Z-up, so the model's own Y axis is not
	# vertical: traverse around world-up expressed in the model's space.
	pivot.set_meta("axis", (model.transform.basis.orthonormalized().inverse() * Vector3.UP).normalized())
	for part in [turret, gun]:
		if part:
			var local: Transform3D = pivot.transform.affine_inverse() * part.transform
			part.get_parent().remove_child(part)
			pivot.add_child(part)
			part.transform = local
	return pivot

# Dust kicked up behind the tracks while a vehicle drives.
var dust_process: ParticleProcessMaterial
var dust_mesh: QuadMesh
func make_dust() -> GPUParticles3D:
	if not dust_process:
		dust_process = ParticleProcessMaterial.new()
		dust_process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		dust_process.emission_box_extents = Vector3(1.6, 0.2, 0.4)
		dust_process.direction = Vector3(0, 1, -0.6)
		dust_process.spread = 35
		dust_process.initial_velocity_min = 0.5
		dust_process.initial_velocity_max = 1.4
		dust_process.gravity = Vector3(0, 0.15, 0)
		dust_process.damping_min = 0.6
		dust_process.damping_max = 1.2
		dust_process.scale_min = 0.9
		dust_process.scale_max = 1.6
		dust_process.angle_min = -180
		dust_process.angle_max = 180
		var grow := Curve.new()
		grow.add_point(Vector2(0, 0.5))
		grow.add_point(Vector2(1, 1.0))
		var grow_tex := CurveTexture.new()
		grow_tex.curve = grow
		dust_process.scale_curve = grow_tex
		var fade := Gradient.new()
		fade.set_color(0, Color(0.55, 0.49, 0.38, 0.26))
		fade.set_color(1, Color(0.6, 0.55, 0.45, 0.0))
		var fade_tex := GradientTexture1D.new()
		fade_tex.gradient = fade
		dust_process.color_ramp = fade_tex
		var puff := Gradient.new()
		puff.set_color(0, Color(1, 1, 1, 1))
		puff.set_color(1, Color(1, 1, 1, 0))
		var puff_tex := GradientTexture2D.new()
		puff_tex.gradient = puff
		puff_tex.fill = GradientTexture2D.FILL_RADIAL
		puff_tex.fill_from = Vector2(0.5, 0.5)
		puff_tex.fill_to = Vector2(0.5, 0.0)
		var puff_mat := StandardMaterial3D.new()
		puff_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		puff_mat.albedo_texture = preload("res://scripts/effects.gd").cloud_texture()   # a torn puff, not a disc
		puff_mat.vertex_color_use_as_albedo = true
		puff_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		puff_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		dust_mesh = QuadMesh.new()
		dust_mesh.size = Vector2(2.6, 2.6)
		dust_mesh.material = puff_mat
	var dust := GPUParticles3D.new()
	dust.amount = 28
	dust.lifetime = 1.8
	dust.local_coords = false
	dust.emitting = false
	dust.process_material = dust_process
	dust.draw_pass_1 = dust_mesh
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dust.position = Vector3(0, 0.3, -2.6)
	return dust

# Warships and aircraft share the unit record of ground units; movement and
# placement branch on "naval" and "fly".
func spawn_craft(key: String, at: Vector3, owner: int) -> Dictionary:
	var parts: Dictionary = craft.build(key, owner)
	var node: Node3D = parts.root
	var shadow_meshes := node.find_children("*", "MeshInstance3D", true, false).filter(func(m): return m.name != "Wreck")
	add_child(node)
	var naval := key in NAVAL
	var length: float = 8.0 if key == "missileBoat" else float(SHIP_LENGTH.get(key, WarTools.SHIP_LENGTH.get(key, 8.0)))
	var ring := MeshInstance3D.new()
	ring.mesh = SelectionMark.box(maxf(1.2, length * 0.16), length * 0.54) if naval else SelectionMark.box(2.4, 2.8)
	ring.material_override = SelectionMark.material()
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.visible = false
	node.add_child(ring)
	var wake: GPUParticles3D = null
	if naval and not WarTools.is_submarine({"key": key}):
		wake = craft.wake(length)
		node.add_child(wake)
	if parts.turret:
		parts.turret.set_meta("axis", Vector3.UP)
	var def: Dictionary = unit_defs.get(key, {"hp": 300, "dmg": 30, "range": 22, "cooldown": 2.0, "aggro": 30, "speed": 14})
	var is_heli: bool = key in ["helicopter", "gunship", "scoutHelicopter", "navalHelicopter", "heavyLift", "heavyBomberDrone"] or parts.rotor != null or not parts.get("tail_rotors", []).is_empty() or not parts.get("y_rotors", []).is_empty()
	var eng_kind := _engine_kind(key, naval, key in AIR, is_heli)
	var unit := {
		"node": node, "ring": ring, "vehicle": true, "selected": false, "target": null, "player": null, "clip": "",
		"owner": owner, "speed": float(def.speed) * 0.45, "heading": 0.0, "moving": false,
		"turret": parts.turret, "turret_lod1": parts.get("turret_lod1"), "turret_yaw": 0.0, "dust": wake, "phase": at.x * 0.37 + at.z * 0.21,
		"meshes": [], "shadow_meshes": shadow_meshes, "model": parts.get("raw"), "model_file": parts.get("model_file"), "wreck": parts.get("wreck"),
		"naval": naval, "fly": key in AIR, "rotor": parts.rotor, "rotor2": parts.get("rotor2"), "y_rotors": parts.get("y_rotors", []),
		"radar": parts.radar, "radar_lod1": parts.get("radar_lod1"),
		"props": parts.get("props", []), "tail_rotors": parts.get("tail_rotors", []),
		"altitude": {"attackJet": 22.0, "lightFighter": 26.0, "scoutHelicopter": 21.0}.get(key, ALTITUDE.get(key, WarTools.ALTITUDE.get(key, 0.0))), "bank": 0.0, "length": length,
		"key": key, "hp": float(def.hp), "max_hp": float(def.hp), "dmg": float(def.dmg),
		"range": float(def.range), "cooldown": float(def.cooldown), "aggro": float(def.get("aggro", def.range)),
		"reload": randf() * minf(float(def.cooldown), 0.25), "search": randf() * 0.35, "enemy": null,
		"attack_move": false, "dead": false, "dead_time": 0.0, "stance": "",
		"path": PackedVector3Array(), "path_goal": Vector3.INF, "repath": 0.0, "build_site": null,
		"engine_kind": eng_kind,
		"engine": null, "orbit": at,
	}
	if key in AIR:
		AirOperations.initialize(unit, self)
	place_on_ground(unit, at)
	MissileData.fit(self, unit)   # how far its nation's own weapon reaches
	if research:
		research.equip(unit)
	units.append(unit)
	node.reset_physics_interpolation()
	return unit

func _engine_kind(key: String, naval: bool, fly: bool, is_heli := false) -> String:
	if fly:
		return "heli" if is_heli else "jet"
	if naval:
		return "ship"
	if key in ["tank", "heavyTank", "ifv", "heavyAPC", "artillery", "k9", "tos1a", "mlrs", "heavyRocket", "aaVehicle", "mineLayer", "mineClearer", "recoveryVehicle", "combatUGV"]:
		return "tank"
	return "vehicle"

func is_water(p: Vector3, depth := DEEP) -> bool:
	# Past the edge of the map there is only open sea (the terrain stops there;
	# height_at would repeat the edge's heights for ever and close the sea lanes).
	var half := float(map.mapSize) * 0.5
	if absf(p.x) > half or absf(p.z) > half:
		return true
	return height_at(p.x, p.z) < float(map.seaLevel) + depth

# Nearest point on open water to `from` (for ships leaving a shipyard).
func water_near(from: Vector3, reach := 90, depth_factor := 1.5):
	var half := float(map.mapSize) * 0.5
	for r in range(6, reach, 3):
		for i in range(16):
			var a := i * TAU / 16.0
			var p := from + Vector3(cos(a), 0, sin(a)) * r
			var past := maxf(absf(p.x), absf(p.z)) - half
			if past > 0.0 and past < 12.0: continue   # (beside the map's edge she would lie with half her hull in the land)
			if is_water(p, DEEP * depth_factor):
				return p
	return null

## The ships' own map of the water, made the first time something sails.
func sea_lanes() -> RefCounted:
	if naval_navigation == null:
		naval_navigation = preload("res://scripts/naval_navigation.gd").new()
		naval_navigation.setup(self)
	return naval_navigation

func place_on_ground(unit: Dictionary, at: Vector3) -> void:
	var node: Node3D = unit.node
	if unit.get("fly", false):
		# Aircraft hold their altitude over land or sea and bank into turns.
		var floor_y := maxf(height_at(at.x, at.z), float(map.seaLevel))
		var fixed_wing: bool = unit.key in FIXED_WING
		var bob := sin(game_time * 1.4286 + unit.phase) * 0.35 if not fixed_wing else 0.0
		# Its height is held with a limited climb and descent, and its nose follows (flight.gd).
		node.position = Vector3(at.x, Flight.altitude(self, unit, at, floor_y, fixed_wing) + bob, at.z)
		unit.alt_set = node.position.y
		node.basis = Basis(Vector3.UP, unit.heading) * Basis(Vector3.RIGHT, float(unit.get("pitch", 0.0))) * Basis(Vector3.BACK, unit.bank)
		return
	if unit.get("naval", false):
		# Ships ride the swell: a gentle heave, pitch and roll.
		# A small boat is tossed about and quickly; a long hull barely moves, and slowly. Under way the bow lifts,
		# and in a turn the hull heels outward. A submarine, below the surface, hardly feels the swell.
		var t := game_time
		var hull: float = maxf(float(unit.get("length", 12.0)), 4.0)
		var sub: bool = WarTools.is_submarine(unit)
		var sway := clampf(10.0 / hull, 0.35, 1.5) * (0.3 if sub else 1.0)
		var beat := sqrt(10.0 / hull)
		var way: float = float(unit.get("sailing_speed", 0.0))
		var bow := 0.0 if sub else -0.02 * clampf(way / maxf(float(unit.speed) * 0.8, 0.1), 0.0, 1.0) * clampf(12.0 / hull, 0.4, 1.6)
		var heel_want := 0.0 if sub else clampf(float(unit.get("yaw_rate", 0.0)) * way * 0.035, -0.14, 0.14)
		unit.heel = lerpf(float(unit.get("heel", 0.0)), heel_want, 1.0 - exp(-3.7 * get_physics_process_delta_time()))
		var ride := SeaSwell.ride(self, at, unit.heading, hull) * (0.3 if sub else 1.0)
		node.position = Vector3(at.x, float(map.seaLevel) + ride.x + sin(t * 0.9 * beat + unit.phase) * 0.12 * sway - (0.9 if sub else 0.0), at.z)
		node.basis = Basis(Vector3.UP, unit.heading) * Basis(Vector3.RIGHT, ride.y + sin(t * 0.7 * beat + unit.phase) * 0.02 * sway + bow) * Basis(Vector3.BACK, ride.z + sin(t * 0.55 * beat + unit.phase * 2.0) * 0.03 * sway + float(unit.heel))
		return
	var grounded := Vector3(at.x, height_at(at.x, at.z), at.z)
	if node.position != grounded:
		node.position = grounded
	if unit.vehicle:
		# Vehicles pitch and roll with the ground under their tracks, on springs (motion.gd).
		# The ground's slope changes over metres, not millimetres: sample it again
		# only after the vehicle has moved half a metre.
		var probe: Vector3 = unit.get("ground_probe", Vector3.INF)
		if probe == Vector3.INF or Vector2(at.x - probe.x, at.z - probe.z).length_squared() > 0.25:
			unit.ground_probe = at
			unit.ground_normal = normal_at(at.x, at.z)
		node.basis = Motion.body_basis(unit, unit.ground_normal, unit.heading, get_physics_process_delta_time())
		node.position.y += Motion.ground_clearance(self, unit, node)
		if absf(node.position.y - float(unit.get("ground_told", -999.0))) > 0.04:
			unit.ground_told = node.position.y
			for mesh_instance in unit.get("meshes", []):
				mesh_instance.set_instance_shader_parameter("ground_y", node.position.y)
	else:
		node.basis = Motion.man_basis(unit, get_physics_process_delta_time())

func find_clip(player: AnimationPlayer, names: Array) -> String:
	for wanted in names:
		for clip in player.get_animation_list():
			if clip.to_lower() == wanted or clip.to_lower().ends_with("|" + wanted):
				return clip
	return ""

# Clip playback speed follows ground speed, so feet do not slide.
func animate(unit: Dictionary, moving: bool) -> void:
	var player: AnimationPlayer = unit.player
	if unit.moving == moving and unit.clip != "":
		return
	unit.moving = moving
	if unit.dust:
		unit.dust.emitting = moving
	if not player:
		unit.clip = "static"  # vehicles built from code: wheels turn in _physics_process
		return
	var clip: String = unit.run_clip if moving else (unit.get("shoot_clip", "") if unit.get("enemy") != null and unit.get("shoot_clip", "") != "" else unit.idle_clip)
	if clip == "":
		player.pause()  # a parked tank's tracks stop
		unit.clip = "parked"
		return
	player.play(clip, 0.25)
	unit.clip = clip
	player.speed_scale = (maxf(unit.get("cur_speed", unit.speed), 0.8) / unit.get("clip_speed", RUN_CLIP_SPEED)) if moving else 1.0

func _air_order_allowed(u: Dictionary, point: Vector3, action := 8.0, release_range := 0.0) -> bool:
	var reason := AirOperations.mission_blocked(self, u, point, action, release_range)
	if reason != "" and u.owner == 0:
		hud.notice(reason)
	return reason == ""

func order_attack(selected: Array, enemy: Dictionary) -> void:
	if enemy.get("dead", false) or not is_instance_valid(enemy.get("node")):
		return
	if towns != null and not towns.truces.is_empty() and not selected.is_empty():
		towns.broke_truce(selected, enemy)
	for u in selected:
		if u.dead or u.owner == enemy.owner or effectiveness(u, enemy) <= 0.01 or u.dmg <= 0 or (drills != null and drills.deaf(u)):
			continue
		if not _air_order_allowed(u, enemy.node.position, 8.0, AirOperations.attack_release_range(u)):
			continue
		if soldiers != null:
			soldiers.ordered(u)
		if field_command != null:
			field_command.ordered(u)
		u.erase("escort")
		u.erase("payload_order")
		u.erase("patrol")
		u.erase("station")
		u.erase("trade")
		u.erase("mine_run")
		# Establish hostility before splash filters run, including the first shell.
		if u.owner == 0 and enemy.owner > 0 and not hostile(u.owner, enemy.owner):
			ai.declare_war(enemy.owner, true)
		if u.get("air_state") in ["returning", "no base"]:
			u.air_state = "ready"
		if towns != null: towns.orders.aimed(u, enemy.node.position)
		u.enemy = enemy
		u.erase("garrison_order")
		u.erase("entering_fort")
		u.erase("digging_target")
		u.erase("digging")
		u.erase("clearing")
		_cancel_airlift_order(u)
		u.forced = true  # an ordered target is not swapped for a nearer one
		u.ignore = {}
		u.erase("ground_attack")
		u.target = null
		u.attack_move = true
		u.path = PackedVector3Array()

func _cancel_airlift_order(u: Dictionary) -> void:
	if preload("res://scripts/airlift.gd").is_transport(u):
		for passenger in units:
			if is_same(passenger.get("board"), u):
				passenger.board = null
				passenger.target = null
				passenger.order_goal = null
				passenger.path = PackedVector3Array()
	u.board = null
	u.erase("unload_go")
	u.erase("unload_target")
	u.erase("unload_since")
	u.erase("pickup_go")
	u.erase("pickup_since")
	u.erase("pickup_sweep")
	u.erase("return_base")

func order_move(selected: Array, point: Vector3, attack := false) -> void:
	selected = selected.filter(func(u): return not u.dead and not (drills != null and not drills._issuing and drills.deaf(u)))   # the fallen take no orders, nor squads in full retreat
	if selected.any(func(u): return not u.get("fly", false) and not u.get("naval", false)):   # nobody marches over the edge of the map
		point = _on_map(point)
	# Aircraft sent onto one of their nation's air bases land there and stay.
	var landed := []
	var base_orders := []
	var airmen := selected.filter(func(u): return u.get("fly", false))
	var fields: Array = [] if airmen.is_empty() else AirOperations.bases(self, int(airmen[0].owner))
	for b in fields:
		if b.get("built", true) and AirOperations.distance(b.node.position, point) < (7.0 if AirOperations.is_deck(b) else 11.0):
			for u in selected:
				if not u.get("fly", false) or u.owner != b.owner or u.key in AirOperations.TUBE_LAUNCHED or u.get("carrier") != null:
					continue
				base_orders.append(u)
				if not (u.get("cargo", []) as Array).is_empty():
					if preload("res://scripts/airlift.gd").order_return_home(self, [u], b) > 0:
						landed.append(u)
				elif AirOperations.order_land(self, u, b):
					_cancel_airlift_order(u)
					landed.append(u)
	if not base_orders.is_empty() and base_orders[0].owner == 0:
		hud.notice("%d/%d aircraft cleared to land. Check fuel, runway and available slots." % [landed.size(), base_orders.size()])
	selected = selected.filter(func(u):
		if base_orders.any(func(ordered): return is_same(ordered, u)):
			return false
		if u.get("fly", false) and not (u.get("cargo", []) as Array).is_empty():
			return true
		return _air_order_allowed(u, point))
	for u in selected:
		_cancel_airlift_order(u)
		if soldiers != null:
			soldiers.ordered(u)
		if field_command != null:
			field_command.ordered(u)
		u.erase("escort")
		u.erase("payload_order")
		u.erase("patrol")
		u.erase("station")
		u.erase("trade")
		u.erase("mine_run")
		# A return to base is cancelled by a new order while there is flight time left.
		if u.get("fly", false) and String(u.get("air_state", "")) in ["returning", "no base"] and float(u.get("sortie_left", 0.0)) > 0.0:
			u.air_state = "ready"
		if u.has("ground_attack"):
			u.enemy = null
		u.erase("ground_attack")
		u.egress = null
		u.repath = 0.0
		u.attack_move = attack
		if towns != null: towns.orders.moved(u, point)
		u.order_goal = point   # where the player clicked (order_marks.gd draws its flag there)
		u.path = PackedVector3Array()
		u.erase("garrison_order")   # (urban_garrison.gd sets it again after its own move order)
		u.erase("entering_fort")
		u.erase("digging_target")
		u.erase("digging")
		u.erase("clearing")
		u.build_site = null  # a new order takes a worker off its construction site
		u.erase("repair_site")
		u.build_queue = []   # and off its list of jobs
		u.forced = false
		u.best_rem = INF
		u.best_go = INF
		u.stall = 0.0
		u.stuck = 0
		u.holding = false
		if not attack:
			u.enemy = null  # a plain move order disengages
	# Ranks across the line of march (tactics.gd), marching at the pace of the
	# slowest so the body arrives together.
	var ground: Array = selected.filter(func(u): return not (u.get("fly", false) or u.get("naval", false)))
	if not ground.is_empty() and ground[0].owner == 0 and nav_ready:
		# Say so when the place cannot be reached on land (across the sea, onto
		# a cliff): the troops go as close as they can.
		var probe := path_between(ground[0].node.position, point)
		if not probe.is_empty() and Vector2(probe[-1].x - point.x, probe[-1].z - point.z).length() > 18.0:
			hud.notice("No land route to that spot: your troops go as close as they can. Ships or aircraft can reach it.")
	var slots: Array = Tactics.formation(ground, point) if not ground.is_empty() else []
	var pace := INF
	for u in ground:
		pace = minf(pace, float(u.speed))
	for i in range(ground.size()):
		ground[i].target = _on_map(slots[i])
		ground[i].pace = pace if ground.size() > 1 else INF
		ground[i].erase("start_at")
		ground[i].gear_for = null
		if ground.size() > 1:
			# An order goes round a group: not everyone is off on the same instant, nor do men on foot keep step.
			var own := fposmod(float(ground[i].phase) * 7.13, 1.0)
			ground[i].start_at = game_time + own * 0.45
			if not ground[i].vehicle:
				ground[i].pace = pace * (0.94 + 0.06 * own)
	var width := maxi(1, ceili(sqrt(selected.size())))
	var rows := ceili(float(selected.size()) / width)
	for i in range(selected.size()):
		if not (selected[i].get("fly", false) or selected[i].get("naval", false)):
			continue
		var spacing := 12.0 if selected[i].get("fly", false) else 14.0
		selected[i].target = point + Vector3((i % width - (width - 1) / 2.0) * spacing, 0, (floori(float(i) / width) - (rows - 1) / 2.0) * spacing)

func _on_map(p: Vector3) -> Vector3:
	var edge := float(map.mapSize) * 0.5 - NAV_STEP * 1.5
	return Vector3(clampf(p.x, -edge, edge), p.y, clampf(p.z, -edge, edge))

func order_patrol(selected: Array, point: Vector3) -> void:
	var said: Dictionary = stations.order(selected, point)
	if int(said.all) == 0: hud.notice("No aircraft can patrol there and return with fuel in reserve.")
	elif int(said.now) == 0: hud.notice(said.why if said.why != "" else "Standing patrol set: they take off when they are fuelled and armed.")
	elif int(said.now) == int(said.all): hud.notice("Standing patrol: %d aircraft keep watch there until you order otherwise." % int(said.all))
	else: hud.notice("Standing patrol: %d go now, %d take turns with them, until you order otherwise." % [int(said.now), int(said.all) - int(said.now)])

func request_bombard(selected: Array, point: Vector3) -> void:
	var armed := selected.filter(func(u):return can_bombard(u))
	if armed.is_empty():
		hud.notice("Select artillery, a ground-attack aircraft or a vehicle with a ground weapon.")
		return
	engagement.authorize_area(point,6.0,func():order_bombard(armed,point))

func order_bombard(selected: Array, point: Vector3) -> void:
	for u in selected:
		if not can_bombard(u) or not _air_order_allowed(u, point, 8.0, AirOperations.attack_release_range(u)):
			continue
		u.erase("payload_order")
		u.erase("patrol")
		u.erase("station")
		u.erase("trade")
		u.erase("mine_run")
		_cancel_airlift_order(u)
		u.erase("garrison_order")
		u.erase("entering_fort")
		u.erase("digging_target")
		u.erase("digging")
		u.erase("clearing")
		if not is_instance_valid(u.get("bombard_marker")):
			u.bombard_marker = Node3D.new()
			add_child(u.bombard_marker)
		u.bombard_marker.position = point
		u.ground_attack = point
		u.enemy = {"node":u.bombard_marker,"root":u.bombard_marker,"dead":false,"owner":u.owner,"vehicle":true,"is_building":true,"footprint":1.0,"key":"","def":{}}
		u.target = null
		u.attack_move = true
		u.path = PackedVector3Array()

func can_bombard(u: Dictionary) -> bool:
	if u.dead or u.dmg <= 0:
		return false
	if u.key == "interceptorDrone" or not ForceCatalog.can_target(self, u, {"is_building": true}):
		return false
	if u.key in ["samLauncher", "shortRangeSAM", "aaVehicle", "laserAD", "irisT", "abmLauncher", "saudiThaad", "hpmVehicle", "coastalASM", "submarine", "nuclearSub", "orca", "missileBoat", "carrier", "asFrigate", "landingShip"]:
		return false
	if u.vehicle or u.key in ForceCatalog.INDIRECT:
		return true
	return u.key in ["attackJet", "bomber", "heavyBomberDrone", "helicopter"]

# ---------------------------------------------------------------- profiler
# `-- --profile` during a benchmark measures where each frame goes: every
# system reports the microseconds it spent, and the benchmark prints the
# average per frame. Off by default, so it costs nothing in a real game.
var profiling := false
var prof := {}
var prof_worst := {}     # the longest single stretch of each part, in microseconds
var prof_frames := 0
var _wreck_elapsed := 0.0
const WRECK_LIMIT := 48
const WRECKS_PER_CELL := 3
const WRECK_CELL_SIZE := 24.0

func clock() -> int:
	return Time.get_ticks_usec()

func spent(key: String, from: int) -> void:
	if profiling:
		var took := float(Time.get_ticks_usec() - from)
		prof[key] = float(prof.get(key, 0.0)) + took
		if took > float(prof_worst.get(key, 0.0)): prof_worst[key] = took

## Profiling only: records the time since `from` under `key` and returns the clock for the next lap.
func lap(key: String, from: int) -> int:
	spent(key, from)
	return clock()

func profile_report() -> String:
	if prof_frames == 0:
		return ""
	var rows := prof.keys()
	rows.sort_custom(func(a, b): return prof[a] > prof[b])
	var parts := PackedStringArray()
	for key in rows:
		parts.append("%s %.2f ms" % [key, prof[key] / prof_frames / 1000.0])
	return "per frame: " + ", ".join(parts)

## Buckets every living ground unit by its position.
func rebuild_grid() -> void:
	grid.clear()
	air_sea.clear()
	side_grid.clear()
	for u in units:
		if u.dead:
			continue
		if u.get("fly", false) or u.get("naval", false):
			air_sea.append(u)
			continue
		var p: Vector3 = u.node.position
		var key := Vector2i(floori(p.x / GRID), floori(p.z / GRID))
		var bucket = grid.get(key)
		if bucket == null:
			grid[key] = [u]
		else:
			bucket.append(u)
		var side = side_grid.get(u.owner)
		if side == null:
			side = {}
			side_grid[u.owner] = side
		var sb = side.get(key)
		if sb == null:
			side[key] = [u]
		else:
			sb.append(u)

## Distance work that does not have to happen every frame: a unit far from
## the camera stops animating and stops casting a shadow, and picks both up
## again as the camera comes near. Split over 12 frames so no frame pays for
## the whole army at once.
func update_detail_level() -> void:
	if units.is_empty() or camera == null or not perf_opts:
		return
	lod_turn = (lod_turn + 1) % 12
	var level := GraphicsLevels.of(quality)
	var shadow_reach: float = level.unit_shadow
	var motion_reach: float = level.unit_motion
	var eye := camera.global_position
	var i := lod_turn
	while i < units.size():
		var u: Dictionary = units[i]
		i += 12
		if u.dead:
			continue
		var d: float = eye.distance_to(u.node.position)
		# Figures the camera cannot make out hold their pose: the animation
		# player is the single most expensive thing per unit.
		var animating: bool = d < motion_reach or not perf_opts
		if u.player != null and u.get("animating", true) != animating:
			u.animating = animating
			u.player.active = animating
		var shadow_near: bool = d < shadow_reach or not perf_opts
		if u.get("shadowing", true) != shadow_near:
			u.shadowing = shadow_near
			var mode := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow_near else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			for mesh in u.get("shadow_meshes", []):
				if is_instance_valid(mesh):
					mesh.cast_shadow = mode

var _training_elapsed := 0.0

func _physics_process(delta: float) -> void:
	if match_stopped(): return
	sim_tick += 1
	_wreck_elapsed += delta
	if _wreck_elapsed >= 1.0:
		_wreck_elapsed = 0.0
		trim_wrecks()
		_lay_old_ruins_aside()
	var now := game_time
	var t0 := clock()
	var tb := t0
	rebuild_grid()
	tb = lap("  grid", tb)
	update_detail_level()
	tb = lap("  detail level", tb)
	game_time += delta
	if engagement != null:
		engagement.update()
		tb = lap("  engagement", tb)
	if economy != null:
		if sim_tick % 3 == 1: Repairs.update(self, delta * 3.0)   # (ten times a second is enough)
		tb = lap("  repairs", tb)
	if economy:
		update_construction(delta)
		tb = lap("  construction", tb)
		_training_elapsed += delta
		if sim_tick % 3 == 0:   # (each queue adds up its nation's bonuses: ten times a second is enough)
			update_training(_training_elapsed)
			_training_elapsed = 0.0
		tb = lap("  training", tb)
		if squads != null:
			squads.update(delta)  # replacements join the squads beside a barracks
			tb = lap("  squads", tb)
		preload("res://scripts/air_defence.gd").update(self, delta)
		tb = lap("  air defence", tb)
		Modern.update(self, delta)  # medics
		tb = lap("  medics", tb)
		WarTools.update(self, delta)  # engineers, recovery, sensors (war_tools.gd)
		tb = lap("  war tools", tb)
		Future.update(self, delta)  # microwave pulses, wingmen
		tb = lap("  future", tb)
		preload("res://scripts/national_capabilities.gd").update(self, delta)  # Russia's foreign recruits
		tb = lap("  capabilities", tb)
		if fog != null:
			fog.update(delta)  # what the player's side sees
			tb = lap("  fog", tb)
		if support != null:
			support.update(delta)  # the home front
			tb = lap("  support", tb)
		if events != null:
			events.update(delta)  # world events and their causes
			tb = lap("  events", tb)
		if victory != null and (modes == null or not modes.active()):
			victory.update(delta)  # paths to victory
			tb = lap("  victory", tb)
		if space != null:
			space.update(delta)  # satellites in orbit
			tb = lap("  space", tb)
		if generals != null:
			generals.update(delta)  # commanders (and veterans' field repairs)
			tb = lap("  generals", tb)
		if defcon != null:
			defcon.update(delta)  # the nuclear escalation ladder
			tb = lap("  defcon", tb)
		if wmd != null:
			wmd.update(delta)  # fallout, gas clouds, outbreaks
			tb = lap("  wmd", tb)
		if un != null:
			un.update(delta)  # the United Nations
			tb = lap("  un", tb)
		if tests != null:
			tests.update(delta)  # rivals' nuclear tests
			tb = lap("  tests", tb)
		if directorate != null:
			directorate.update(delta)  # compute, AI levels, autonomy incidents, AI cyber campaigns
			tb = lap("  directorate", tb)
		if crisis != null:
			crisis.update(delta)  # national crises: recession, blackouts, inflation, default, protest, condemnation
			tb = lap("  crisis", tb)
		if stats != null:
			stats.update(delta)  # the statistics office publishes every nation's figures
			tb = lap("  stats", tb)
		if ambience != null:
			ambience.update(delta)  # smoke, birds, winter, order markers
			tb = lap("  ambience", tb)
		FactionPowers.update(self, delta)  # rivals' national powers; effects run out
		tb = lap("  faction powers", tb)
		Bunker.update(self, delta)
		if fortifications != null:
			fortifications.update(delta)
			field_works.update(delta)
		tb = lap("  bunkers", tb)
		BuildingFires.update(self, delta)
		tb = lap("  fires", tb)
		if homefront != null:
			homefront.update(delta)   # fire engines, ambulances, the grid
			tb = lap("  homefront", tb)
		if battle_scars != null:
			battle_scars.update(delta)
		UrbanGarrison.update(self, delta)   # squads entering and leaving buildings
		tb = lap("  garrisons", tb)
		if soldiers != null:
			soldiers.update(delta)   # cover, suppression, the wounded
			field_command.update(delta)   # smoke, routes, withdrawals, broken tracks
			convoys.update(delta)   # supply lorries on the roads
			if drills != null:
				drills.update(delta)   # squad drills, retreats, abandoned hulls
		if towns != null:
			for sys in LEVEL_SYSTEMS:   # towns, divisions, politics, crises, spies
				var t_sys := clock()
				get(sys).update(delta)
				if profiling: spent("    " + sys, t_sys)
			tb = lap("  theatre and state", tb)
		if modes != null:
			modes.update(delta)   # defence and front line matches
			tb = lap("  soldiers", tb)
	spent("build+train", t0)
	var t_units := clock()
	var detail_eye := camera.global_position if camera != null else Vector3.ZERO
	for i in range(units.size() - 1, -1, -1):
		var unit: Dictionary = units[i]
		if unit.dead:
			var t_dead := clock()
			update_dead(unit, delta, i)
			spent("  wrecks and bodies", t_dead)
			continue
		var t_fight := clock()
		update_combat(unit, delta)
		if unit.vehicle:
			FieldFinish.show_wear(unit)
			Stowage.watch(unit, game_time)
			RobotLegs.walk(unit, delta)
		spent("  targeting and firing", t_fight)
		var t_parts := clock()
		if camera != null:
			# Fine animation (wheels, track pads, the gun's lift) only where the detailed model shows (LOD0, up to 60 m).
			unit.detail = detail_eye.distance_squared_to(unit.node.global_position) < 4900.0
		# Engines run down on the apron (parked, being rearmed) and spool up again to taxi out.
		var spin := 1.0
		if unit.get("fly", false):
			var resting: bool = str(unit.get("air_state", "ready")) in ["parked", "rearming", "standby", "field"]
			spin = move_toward(float(unit.get("rotor_spin", 1.0)), 0.0 if resting else 1.0, delta * (0.35 if resting else 0.8))
			unit.rotor_spin = spin
			AirLooks.update(self, unit, delta)
		var y_rotors: Array = unit.get("y_rotors", [])
		if not y_rotors.is_empty():
			for yr in y_rotors:
				if is_instance_valid(yr.node):
					yr.node.rotate_y(delta * 28.0 * spin * float(yr.dir))
		else:
			if unit.get("rotor") != null:
				unit.rotor.rotate_y(delta * 28.0 * spin)
			if unit.get("rotor2") != null:
				unit.rotor2.rotate_y(-delta * 28.0 * spin)   # a tandem helicopter's rear rotor turns the other way
		if unit.get("radar") != null:
			unit.radar.rotate_y(delta * 1.6)
		if unit.get("radar_lod1") != null:
			unit.radar_lod1.rotate_y(delta * 1.6)
		if unit.get("detail", true) or unit.get("fly", false):
			for pr in unit.get("props", []):
				if is_instance_valid(pr):
					pr.rotate_object_local(Vector3.BACK, delta * 42.0 * spin)   # a propeller's disc is turned about the nose axis
			for tr in unit.get("tail_rotors", []):
				if is_instance_valid(tr):
					tr.rotate_object_local(Vector3.RIGHT, delta * 46.0 * spin)
		if unit.vehicle and unit.get("detail", true) and not unit.get("fly", false) and not unit.get("naval", false):
			RunningGear.run(unit, delta)
			RunningGear.dust(unit)
		spent("  wheels and rotors", t_parts)
		if unit.turret:
			var aim: float
			if unit.enemy != null and not is_instance_valid(unit.enemy.get("node")):
				unit.enemy = null   # a patrolling or payload unit skips update_combat, which would have dropped a freed target
			if unit.enemy != null:
				var d: Vector3 = unit.enemy.node.position - unit.node.position
				aim = wrapf(atan2(d.x, d.z) - unit.heading, -PI, PI)
			else:
				aim = 0.0
				if unit.has("led") and quarters.aim_at != Vector3.INF:
					var point: Vector3 = quarters.aim_at - unit.node.position   # led by hand: the gun follows the mouse
					aim = wrapf(atan2(point.x, point.z) - unit.heading, -PI, PI)
			RunningGear.lay_turret(unit, aim, now, delta)
			unit.turret.basis = Basis(unit.turret.get_meta("axis"), unit.turret_yaw)
			if unit.get("turret_lod1") != null:
				unit.turret_lod1.basis = unit.turret.basis
			if unit.get("gun") != null and unit.get("detail", true):
				# The gun lifts to the target (more for the shell's drop at range) and kicks back when it fires.
				var elev := 0.0
				if unit.enemy != null:
					var gap: Vector3 = unit.enemy.node.position - unit.node.position
					var flat := Vector2(gap.x, gap.z).length()
					elev = atan2(gap.y - 1.6, maxf(flat, 1.0)) + clampf(flat * 0.0016, 0.0, 0.12)
				unit.gun_elev = lerpf(float(unit.get("gun_elev", 0.0)), clampf(elev, -0.14, 0.35), minf(1.0, delta * 2.5))
				var base_rot: Vector3 = unit.get("gun_base_rot", Vector3.ZERO)
				unit.gun.rotation = Vector3(base_rot.x - unit.gun_elev, base_rot.y, base_rot.z)
				var kick: float = float(unit.get("gun_kick", 0.0))
				unit.gun_kick = maxf(0.0, kick - delta * 2.2)
				unit.gun.position = unit.gun_base + Vector3(0, 0, -0.45 * kick * kick)
			elif unit.get("gun") != null and float(unit.get("gun_kick", 0.0)) > 0.0:
				# Out of the detailed view in mid-recoil: the gun is run out again (it used to stay back until looked at).
				unit.gun_kick = 0.0
				unit.gun.position = unit.gun_base
	spent("combat", t_units)
	var t_move := clock()
	_routes_left = maxi(ROUTES_A_STEP, ceili(_routes_waiting / 12.0))
	_routes_waiting = 0
	var slot := 0
	for unit in units:
		slot += 1
		if unit.dead or disabled(unit):
			continue
		# The combat pass above may have cleared away this unit's enemy (a body is removed and its node freed
		# while a unit elsewhere in the list still points at it): drop the stale target, never read a freed node.
		if unit.enemy != null and not is_instance_valid(unit.enemy.get("node")):
			unit.enemy = null
		# Inside a building (urban_garrison.gd): it fires from the windows and does not move, until a new order takes it out.
		if unit.get("garrison_building") != null:
			if unit.target == null:
				unit.moving = false
				continue
			var t_out := clock()
			UrbanGarrison.exit_unit(self, unit, unit.garrison_building)
			spent("  leaving a building", t_out)
		# Inside a trench or forward bunker (fortifications.gd): hold position and fire from cover until given a move order.
		if unit.get("garrisoned_in") != null:
			if unit.target == null and unit.has("settling"):
				continue   # on his feet, to his own place in it
			if unit.target == null:
				unit.moving = false
				if unit.enemy != null and is_instance_valid(unit.enemy.get("node")):
					var gap_g: Vector3 = unit.enemy.node.position - unit.node.position
					gap_g.y = 0
					if gap_g.length_squared() > 0.01:
						unit.heading = lerp_angle(unit.heading, atan2(gap_g.x, gap_g.z), minf(1.0, delta * 8.0))
						unit.node.rotation.y = unit.heading
				continue
			if fortifications != null:
				fortifications.exit_unit(unit)
		# Actively digging a field fortification: stay on site and finish digging instead of chasing nearby enemies.
		if (unit.get("digging") != null or unit.get("clearing_on") != null) and unit.target == null:
			unit.moving = false
			continue
		if unit.get("fly", false) or unit.get("naval", false):
			var t_craft := clock()
			move_craft(unit, delta)
			spent("  aircraft and ships", t_craft)
			continue
		var node: Node3D = unit.node
		var t_pre := clock()
		var shoved := Motion.knock_step(unit, delta)
		if shoved != Vector3.ZERO:
			var to_spot: Vector3 = node.position + shoved
			if open_ground(to_spot):
				place_on_ground(unit, to_spot)
		var goal = unit.target
		var chasing := false
		if unit.enemy != null and (unit.target == null or unit.attack_move):
			var gap: Vector3 = unit.enemy.node.position - node.position
			gap.y = 0
			# Close in to a firing position of its own (tactics.gd), not onto the
			# enemy itself; once there, hold until the enemy draws clear of range.
			if gap_to(unit, unit.enemy) > unit.range * TacticsTerrain.range_mult(self, unit) * (1.03 if unit.get("holding", false) else 0.99) and not unit.has("led"):
				if thinks(unit) or not unit.has("spot"):
					unit.spot = Tactics.firing_spot(self, unit, unit.enemy)
				goal = unit.spot
				chasing = true
				unit.holding = false
				Tactics.unjam(self, unit, delta)
			else:
				unit.holding = true
				goal = null  # hold and fire; soldiers turn to face the enemy
				if not unit.vehicle:
					unit.heading = lerp_angle(unit.heading, atan2(gap.x, gap.z), minf(1.0, delta * 8.0))
					place_on_ground(unit, node.position)
				if roll_to_rest(unit, delta):
					pass   # still rolling: the crew fires on the move, a man brings his rifle up in his last steps
				elif unit.moving:
					animate(unit, false)
				else:
					set_stance(unit)
		spent("  engage", t_pre)
		if goal == null:
			var t_idle := clock()
			if roll_to_rest(unit, delta):
				spent("  standing", t_idle)
				continue
			if unit.target == null and unit.moving:
				animate(unit, false)
			settle(unit)
			spread_out(unit, slot, delta)
			spent("  standing", t_idle)
			continue
		# A broken track: it stands where it is, its orders kept, until the crew has mended it (field_command.gd).
		if unit.has("track_left"):
			Motion.halt(unit, delta)
			animate(unit, false)
			settle(unit)
			continue
		# Keep a dry vehicle's order/path intact while waiting for fuel.
		if unit.vehicle:
			var min_oil := WarCosts.fuel_per_metre(unit) * 0.1
			if min_oil > 0.0 and not WarCosts.can_pay(self, int(unit.owner), 0.0, min_oil):
				WarCosts.blocked(self, unit, "fuel")
				Motion.halt(unit, delta)
				animate(unit, false)
				continue
		var t_steer := clock()
		var waypoint := steer_point(unit, goal, chasing, delta)
		spent("  steering", t_steer)
		var end: Vector3 = unit.path[unit.path.size() - 1] if not unit.path.is_empty() else goal
		var to: Vector3 = waypoint - node.position
		to.y = 0
		unit.traffic_cap = INF
		if unit.vehicle:
			# Hulls steer at a point further along the route and give way to
			# each other like traffic (tactics.gd), instead of being shoved.
			var aim: Vector3 = Tactics.look_ahead(unit, 7.0) if not unit.path.is_empty() else waypoint
			var t_line := clock()
			if not clear_line(node.position, aim): aim = waypoint
			t_line = lap("  clear line", t_line)
			to = aim - node.position
			to.y = 0
			if thinks(unit) or not unit.has("traffic"):
				unit.traffic = Tactics.traffic(self, unit, to, Vector2(end.x - node.position.x, end.z - node.position.z).length() if not chasing else INF)
			spent("  traffic", t_line)
			var steer: Vector3 = unit.traffic.dir
			var swing := steer.signed_angle_to(to.normalized(), Vector3.UP) if to.length() > 0.001 else 0.0
			to = to.rotated(Vector3.UP, -swing) if absf(swing) > 0.001 else to
			unit.traffic_cap = unit.traffic.cap
		var remaining := Vector2(end.x - node.position.x, end.z - node.position.z).length()
		# A slot another unit is standing on is never reached exactly: when a
		# unit stops gaining on its mark, it counts as there if close, or tries
		# a fresh route, and after a few tries settles where it is.
		if not chasing:
			# Progress is the straight line to the mark getting shorter, or, on a
			# real detour (a route far longer than that line: round a bay, a lake,
			# a sea), the way still to go along the route. A detour first leads away
			# from the mark: on the real-world maps a tank sent round the Yellow
			# Sea used to give up after 16 s. In streets the old measure stands.
			var to_go := remaining
			var route: PackedVector3Array = unit.path
			if route.size() > 1:
				var last := route[0]
				to_go = Vector2(last.x - node.position.x, last.z - node.position.z).length()
				for i in range(1, route.size()):
					var point := route[i]
					to_go += Vector2(point.x - last.x, point.z - last.z).length()
					last = point
			# A new route sets a new baseline: a shorter plan is not ground covered.
			if int(unit.get("path_serial", 0)) != int(unit.get("go_serial", -1)):
				unit.go_serial = int(unit.get("path_serial", 0))
				unit.best_go = to_go
			# Waiting in line behind a comrade is not being stuck.
			if remaining < float(unit.get("best_rem", INF)) - 0.4 or (to_go > remaining * 1.4 + 10.0 and to_go < float(unit.get("best_go", INF)) - 1.2) or float(unit.get("traffic_cap", INF)) < 0.6 or (float(unit.get("coming_about", 0.0)) > 0.0 and float(unit.coming_about) < 4.0):
				unit.best_rem = minf(remaining, float(unit.get("best_rem", INF)))
				unit.best_go = minf(to_go, float(unit.get("best_go", INF)))
				unit.stall = 0.0
			else:
				unit.stall = float(unit.get("stall", 0.0)) + delta
			if unit.stall > 1.6:
				unit.stall = 0.0
				unit.best_rem = INF
				unit.best_go = INF
				unit.stuck = int(unit.get("stuck", 0)) + 1
				# Close to the mark: that is where it stands. Far from it: a fresh
				# route, and only after many failures does it stop short.
				if remaining < (8.0 if unit.vehicle else 4.5) or (unit.stuck >= 4 and remaining < 20.0) or unit.stuck >= 10:
					remaining = 0.0
				elif not _keep_route(unit, waypoint, goal):
					unit.path = PackedVector3Array()
		var arrive_r := 0.35
		if not chasing and unit.vehicle and remaining < 1.35 and remaining >= 0.35:
			if int(unit.get("stuck", 0)) >= 1 or (unit.get("push", Vector3.ZERO) as Vector3).length_squared() > 0.01:
				arrive_r = 1.35
			elif perf_opts:
				var ebx := floori(end.x / GRID)
				var ebz := floori(end.z / GRID)
				var bkt = grid.get(Vector2i(ebx, ebz))
				if bkt != null:
					for other in bkt:
						if not is_same(other, unit) and not other.dead and not other.get("moving", false) and Vector2(other.node.position.x - end.x, other.node.position.z - end.z).length_squared() < 9.0:
							arrive_r = 1.35
							break
		if remaining < arrive_r:
			if not chasing:
				unit.target = null
				unit.attack_move = false
			if not roll_to_rest(unit, delta):
				animate(unit, false)
				settle(unit)
			continue
		# Speed, turning and slope are physical now: see motion.gd.
		var t_drive := clock()
		var travel := Motion.drive(self, unit, to, remaining, chasing, delta)
		spent("  driving", t_drive)
		var step := travel.length()
		var next: Vector3 = node.position + travel
		# Keep clear of other units instead of driving through them.
		# Crowd pressure is smooth, so each unit works it out every other frame
		# and keeps the last result in between; nothing moves differently.
		var t_sep := clock()
		var push: Vector3 = unit.get("push", Vector3.ZERO)
		if not perf_opts or (sim_tick + slot) % 2 == 0:
			push = Tactics.hard_push(self, unit, next) if unit.vehicle else Tactics.crowd_push(self, unit, next)
			unit.push = push
		spent("  keeping clear", t_sep)
		next += (push if unit.vehicle else Tactics.sidestep(unit, travel, push)).limit_length(maxf(step * 1.5, delta * 1.5))
		var shoreline := float(map.seaLevel) + 0.25
		var below_shore := height_at(next.x, next.z) < shoreline
		if below_shore and height_at(node.position.x + travel.x, node.position.z + travel.z) >= shoreline:
			next = node.position + travel
			# Recheck the rounded Vector3 only if the proposed step changed.
			below_shore = height_at(next.x, next.z) < shoreline
		if below_shore:
			next = shore_step(unit, goal, travel, delta)
			if next == Vector3.INF:
				unit.target = null
				Motion.halt(unit, delta)
				animate(unit, false)
				continue
		var t_place := clock()
		next = ground_step(unit, next, delta)
		if next == Vector3.INF: continue
		if not WarCosts.travel(self, unit, node.position, next):
			Motion.halt(unit, delta)
			animate(unit, false)
			continue
		place_on_ground(unit, next)
		animate(unit, true)
		spent("  placing", t_place)
	spent("move", t_move)
	prof_frames += 1 if profiling else 0

## A unit that has nowhere more to go rolls (or steps) to a halt in its own braking distance instead of stopping dead.
## True while it is still on the move. Anything in the way, or the end of open ground, stops it at once.
func roll_to_rest(unit: Dictionary, delta: float) -> bool:
	var step := Motion.roll_out(unit, delta)
	if not unit.vehicle and unit.moving:
		animate(unit, false)
	if step == Vector3.ZERO:
		return false
	var at: Vector3 = unit.node.position
	var next := at + step
	if not open_ground(next) or height_at(next.x, next.z) < float(map.seaLevel) + 0.25 or (unit.vehicle and Tactics.hard_push(self, unit, next).dot(step) < 0.0) or (fortifications != null and not fortifications.entries.is_empty() and fortifications.blocks_vehicle(unit, next)) or not WarCosts.travel(self, unit, at, next):
		Motion.halt(unit, delta)
		return false
	place_on_ground(unit, next)
	return true

# Standing units that overlap step apart a little at a time (a pile would
# block fire and feed every splash). Checked every fourth frame per unit, or
# on its thinking frame (every sixth) with the battle optimisations on. The
# two gates used to be stacked, and a unit whose think slot and list slot
# differed in parity passed both on no frame at all: half of all standing
# units never stepped aside, and a hull parked in a gap held every comrade
# behind it until they gave up short of their marks.
func spread_out(unit: Dictionary, slot: int, delta: float) -> void:
	var every := THINK_EVERY if perf_opts else 4
	if not (thinks(unit) if perf_opts else (sim_tick + slot) % 4 == 0):
		return
	var push := Tactics.crowd_push(self, unit, unit.node.position, true)   # (a unit passing by does not shove it)
	if push.length_squared() < 0.0025:
		return
	var next: Vector3 = unit.node.position + push.limit_length(delta * every * 1.6)
	if open_ground(next):
		place_on_ground(unit, next)

## Walkable by the walk grid (a lookup, unlike walkable(), which measures slope
## and every building); off the grid falls back to "above the waterline".
## Where a ground unit may put its next step: `next` itself, or a slide along
## the edge of closed ground (a building's plot, water, a cliff), or a step
## back toward the nearest open cell. Vector3.INF when there is no way on.
## Steering and crowd avoidance obey the same obstacles as pathfinding, and a
## unit spawned inside a newly blocked cell may still leave that cell.
func ground_step(unit: Dictionary, next: Vector3, delta: float) -> Vector3:
	var pos: Vector3 = unit.node.position
	var has_forts: bool = fortifications != null and not fortifications.entries.is_empty()
	if has_forts and fortifications.blocks_vehicle(unit, next):
		Motion.halt(unit, delta)
		unit.fort_stall = float(unit.get("fort_stall", 0.0)) + delta
		if float(unit.get("fort_stall", 0.0)) > 1.2:
			unit.fort_stall = 0.0
			unit.target = null
			unit.attack_move = false
			unit.path = PackedVector3Array()
		elif float(unit.get("repath", 0.0)) <= 0.0:
			unit.path = PackedVector3Array()
			unit.repath = 0.85
		place_on_ground(unit, pos)
		return Vector3.INF
	unit.fort_stall = 0.0
	if open_near(next) or not open_near(pos):
		return next
	# Slide along the wall: keep whichever half of the step stays open.
	for slide in [Vector3(next.x, next.y, pos.z), Vector3(pos.x, next.y, next.z)]:
		if Vector2(slide.x - pos.x, slide.z - pos.z).length() > 0.002 and open_near(slide) and not (has_forts and fortifications.blocks_vehicle(unit, slide)):
			return slide
	# Pressed into the wall: ease back toward the middle of the nearest open cell.
	var centre := nearest_open_centre(pos)
	var back := Vector3(centre.x - pos.x, 0, centre.z - pos.z)
	if centre != Vector3.INF and back.length() > 0.05:
		return pos + back.limit_length(maxf(Vector2(next.x - pos.x, next.z - pos.z).length(), delta * 1.5))
	Motion.halt(unit, delta)
	unit.path = PackedVector3Array()
	unit.repath = 0.0
	place_on_ground(unit, pos) # keep the hull turning while stopped
	return Vector3.INF

## The centre of the open walk cell nearest to `p` (within two cells), or INF.
func nearest_open_centre(p: Vector3) -> Vector3:
	if nav_n == 0:
		return Vector3.INF
	var half := float(map.mapSize) * 0.5
	var c := int((p.x + half) / NAV_STEP)
	var r := int((p.z + half) / NAV_STEP)
	var best := Vector3.INF
	var best_d := INF
	for dr in range(-2, 3):
		for dc in range(-2, 3):
			var cc := c + dc
			var rr := r + dr
			if cc < 0 or rr < 0 or cc >= nav_n - 1 or rr >= nav_n - 1 or nav_open[rr * (nav_n - 1) + cc] == 0:
				continue
			var at := Vector3(-half + (cc + 0.5) * NAV_STEP, p.y, -half + (rr + 0.5) * NAV_STEP)
			var d := Vector2(at.x - p.x, at.z - p.z).length()
			if d < best_d:
				best_d = d
				best = at
	return best

## Open ground within half a metre: true on the edge of a closed cell, where
## tightened routes run.
func open_near(p: Vector3) -> bool:
	if open_ground(p):
		return true
	for d in [Vector3(0.5, 0, 0), Vector3(-0.5, 0, 0), Vector3(0, 0, 0.5), Vector3(0, 0, -0.5)]:
		if open_ground(p + d):
			return true
	return false

func open_ground(p: Vector3) -> bool:
	if nav_n == 0:
		return height_at(p.x, p.z) > float(map.seaLevel) + 0.3
	var half := float(map.mapSize) * 0.5
	var c := int((p.x + half) / NAV_STEP)
	var r := int((p.z + half) / NAV_STEP)
	if c < 0 or r < 0 or c >= nav_n - 1 or r >= nav_n - 1:
		return false
	return nav_open[r * (nav_n - 1) + c] == 1

## Whether this is one of `unit`'s decision frames (every THINK_EVERY-th
## physics frame, staggered across units so the work is spread evenly).
const THINK_EVERY := 6
func thinks(unit: Dictionary) -> bool:
	if not unit.has("think_slot"):
		unit.think_slot = randi() % THINK_EVERY
	return (sim_tick + int(unit.think_slot)) % THINK_EVERY == 0

# A parked vehicle keeps rocking on its springs until they come to rest.
func settle(unit: Dictionary) -> void:
	if unit.vehicle and absf(unit.get("sus_pitch", 0.0)) + absf(unit.get("sus_pitch_v", 0.0)) + absf(unit.get("sus_roll", 0.0)) + absf(unit.get("sus_roll_v", 0.0)) > 0.006:
		place_on_ground(unit, unit.node.position)
	elif not unit.vehicle and unit.get("lean", Vector2.ZERO) != Vector2.ZERO:
		place_on_ground(unit, unit.node.position)   # he straightens up

# ---------------------------------------------------------------- navigation

# A 4 m walk grid over the island: water, steep slopes and building
# footprints (with room for a tank to pass) are left out. land_navigation.gd
# finds routes on it.
func walkable(x: float, z: float) -> bool:
	var h := NAV_STEP * 0.5
	for corner in [Vector2(-h, -h), Vector2(h, -h), Vector2(-h, h), Vector2(h, h)]:
		if height_at(x + corner.x, z + corner.y) < float(map.seaLevel) + 0.4:
			return false
	if normal_at(x, z).y < 0.8:
		return false
	for spot in building_spots:
		if Vector2(x - spot.x, z - spot.z).length() < spot.y * 0.62 + 3.0:
			return false
	return true

func _exit_tree() -> void:
	for path in _terrain_requests:
		ResourceLoader.load_threaded_get(path)
	_terrain_requests.clear()
	_release_targets()

var terrain_walkable := PackedByteArray()

func build_navigation() -> void:
	var half := float(map.mapSize) * 0.5
	var n := int(half * 2.0 / NAV_STEP) + 1
	nav_n = n
	var nav_heights := PackedVector3Array()
	nav_heights.resize(n * n)
	for r in range(n):
		for c in range(n):
			var x := -half + c * NAV_STEP
			var z := -half + r * NAV_STEP
			nav_heights[r * n + c] = Vector3(x, height_at(x, z), z)
	var width := n - 1
	terrain_walkable.resize(width * width)
	var shore := float(map.seaLevel) + 0.4
	for row in range(width):
		for col in range(width):
			var i := row * n + col
			if minf(minf(nav_heights[i].y, nav_heights[i + 1].y), minf(nav_heights[i + n].y, nav_heights[i + n + 1].y)) < shore:
				terrain_walkable[row * width + col] = 0
			else:
				terrain_walkable[row * width + col] = int(normal_at(-half + (col + 0.5) * NAV_STEP, -half + (row + 0.5) * NAV_STEP).y >= 0.8)
	_apply_building_footprints()
	land_nav = preload("res://scripts/land_navigation.gd").new()
	land_nav.setup(self, nav_n - 1)
	sea_lanes()   # (made here: made for the first ship, in the middle of play, it stopped the game)
	await get_tree().physics_frame
	if logistics != null: logistics.update_supply()   # (known from the start: the first step of the match no longer comes before the world is ready)
	nav_ready = true
	print("Navigation: %d walkable cells, ready=%s" % [nav_open.count(1), nav_ready])

## Recomputes every walk cell from the current buildings (after loading).
func rebuild_walk_grid() -> void:
	if nav_n == 0:
		return
	_apply_building_footprints()
	land_nav.forget()
	land_nav.take(Rect2i(0, 0, nav_n - 1, nav_n - 1))

func _apply_building_footprints() -> void:
	nav_open = terrain_walkable.duplicate()
	var half := float(map.mapSize) * 0.5
	var width := nav_n - 1
	for spot in building_spots:
		var radius: float = spot.y * 0.62 + 3.0
		var left := maxi(0, floori((spot.x - radius + half) / NAV_STEP))
		var right := mini(width - 1, floori((spot.x + radius + half) / NAV_STEP))
		var top := maxi(0, floori((spot.z - radius + half) / NAV_STEP))
		var bottom := mini(width - 1, floori((spot.z + radius + half) / NAV_STEP))
		for row in range(top, bottom + 1):
			for col in range(left, right + 1):
				var offset := Vector2((col + 0.5) * NAV_STEP - half - spot.x, (row + 0.5) * NAV_STEP - half - spot.z)
				if offset.length_squared() < radius * radius:
					nav_open[row * width + col] = 0

## Begins a match from the main menu: the AI nations wake up.
## The match's pace (match_setup.gd): the whole simulation slows together.
## A tool driving the game from a script keeps full speed.
func apply_pace(force := false) -> void:
	var pace: float = float(match_config.get("pace", 1.0))
	Engine.time_scale = 1.0 if get_tree().get_script() != null and not force else pace * (SOFT_PAUSE if game_speed <= 0.0 else game_speed)

## The speed the player chose (Space pauses; the buttons beside the era and the
## + and - keys set 1x, 2x or 4x). Zero is a pause that leaves the camera and
## every window working, unlike the pause menu.
const SOFT_PAUSE := 0.0001
const SPEEDS := [0.0, 1.0, 2.0, 4.0]
var game_speed := 1.0
var _speed_before_pause := 1.0
var _last_real_ms := 0

func set_speed(speed: float) -> void:
	if audio != null and speed != game_speed:
		audio.scene_mix.cue("pause" if speed <= 0 else "resume","Interface")
	if speed <= 0.0 and game_speed > 0.0:
		_speed_before_pause = game_speed
	game_speed = speed
	apply_pace(true)
	if hud != null:
		hud.refresh_speed()

func toggle_pause() -> void:
	set_speed(_speed_before_pause if game_speed <= 0.0 else 0.0)

func change_speed(step: int) -> void:
	var current: float = _speed_before_pause if game_speed <= 0.0 else game_speed
	var i: int = SPEEDS.find(current)
	set_speed(SPEEDS[clampi(i + step, 1, SPEEDS.size() - 1)])

## Keep the match result, while allowing all simulation systems to run on.
func match_stopped() -> bool:
	return game_over != "" and not continuing_after_end

func continue_after_end() -> void:
	if game_over == "":
		return
	continuing_after_end = true
	get_tree().paused = false
	if game_speed <= 0.0:
		set_speed(1.0)

## Most systems do their work once a second or once in a few, and all their clocks started together: every such second one frame
## carried the work of twenty. Each now starts a step or more after the one before.
func spread_clocks() -> void:
	var steps := 0
	for sys in LEVEL_SYSTEMS.values().size():
		var system = get(LEVEL_SYSTEMS.keys()[sys])
		if system == null or not "_t" in system: continue
		steps += 1
		system._t = (steps % 30) / 30.0
	for pair in [[economy, "_tick"], [market, "_tick"], [territory, "_tick"], [stats, "_clock"], [crisis, "_clock"], [support, "_tick"], [victory, "_tick"], [space, "_tick"]]:
		steps += 1
		if pair[0] != null: pair[0].set(pair[1], float(pair[0].get(pair[1])) + (steps % 30) / 30.0)

func start_match(difficulty: String) -> void:
	game_over = ""
	audio.reset_match()
	if hud != null: hud.openings.reset()
	continuing_after_end = false
	game_speed = 1.0
	apply_pace()
	match_difficulty = difficulty
	var row: Dictionary = map.ai.difficulty.get(difficulty, map.ai.difficulty.easy)
	diplomacy.aggression = float(row.aggression)
	if ai.nations.is_empty():
		ai.setup(self, map.ai, difficulty, match_speed)
	cam_focus = start + Vector3(0, 0, 1)
	cam_dist_target = 115.0
	cam_pitch = 0.95
	fog = preload("res://scripts/fog_of_war.gd").new(self)
	fog.refresh()
	support = preload("res://scripts/war_support.gd").new(self)
	events = preload("res://scripts/world_events.gd").new(self)
	victory = preload("res://scripts/victory.gd").new(self)
	space = preload("res://scripts/space.gd").new(self)
	generals = preload("res://scripts/generals.gd").new(self)
	defcon = preload("res://scripts/defcon.gd").new(self)
	wmd = preload("res://scripts/wmd.gd").new(self)
	un = preload("res://scripts/un.gd").new(self)
	sitrep = preload("res://scripts/sitrep.gd").new(self)
	crisis = preload("res://scripts/crisis.gd").new(self)
	stats = preload("res://scripts/world_stats.gd").new(self)
	tests = preload("res://scripts/nuclear_tests.gd").new(self)
	directorate = preload("res://scripts/ai_directorate.gd").new(self)
	soldiers = preload("res://scripts/soldiers.gd").new(self)
	if squads != null: squads.queue_free()
	squads = Squads.new()
	add_child(squads)
	squads.setup(self)
	if field_command != null:
		field_command.clear()
	field_command = preload("res://scripts/field_command.gd").new(self)
	convoys = preload("res://scripts/convoys.gd").new(self)
	if drills != null:
		drills.clear()
	drills = preload("res://scripts/combat_drills.gd").new(self)
	for sys in LEVEL_SYSTEMS: set(sys, null)
	for sys in LEVEL_SYSTEMS: set(sys, load("res://scripts/%s.gd" % LEVEL_SYSTEMS[sys]).new(self))
	if hud != null and hud.zoom_ui != null: hud.zoom_ui.begin()
	if ambience == null:
		ambience = preload("res://scripts/ambience.gd").new(self)
		add_child(ambience)
	if order_marks == null:
		order_marks = preload("res://scripts/order_marks.gd").new(self)
		add_child(order_marks)
	if homefront == null:
		homefront = preload("res://scripts/homefront.gd").new(self)
		add_child(homefront)
	if battle_scars == null:
		battle_scars = preload("res://scripts/battle_scars.gd").new(self)
		add_child(battle_scars)
	if wounds == null:
		wounds = preload("res://scripts/building_wounds.gd").new(self)
		add_child(wounds)
	if houses == null:
		houses = preload("res://scripts/houses.gd").new(self)
		add_child(houses)
	if fortifications != null:
		fortifications.import_state([])
	else:
		fortifications = preload("res://scripts/fortifications.gd").new()
		fortifications.setup(self)
	preload("res://scripts/field_works.gd").begin_match(self)
	if ai != null:
		ai._hq_cache.clear()
	preload("res://scripts/war_tools.gd").restore(self, {})
	preload("res://scripts/start_terms.gd").begin(self)
	hud.notice("%s difficulty. Build your economy, link your towns, and hold your capital." % difficulty.capitalize())
	spread_clocks()
	if modes == null:
		modes = preload("res://scripts/game_modes.gd").new(self)
	modes.begin()
	if not modes.active():
		hud.start_guide()

## Walks the menu flow: main menu (paused, no AI) -> new game on normal (AI
## wakes, play resumes) -> pause -> save -> load from the menu.
func menu_test() -> void:
	menu.open_main()
	var paused_at_menu: bool = get_tree().paused and ai.nations.is_empty()
	menu.open_new_game()
	menu.setup_options.erase("opening")   # (the light opening and the standing country would reload the scene; this walk stays in one)
	menu.setup_options.erase("country")
	menu.start("normal")
	var started: bool = not get_tree().paused and ai.nations.size() == 3 and match_difficulty == "normal"
	menu.open_pause()
	var paused: bool = get_tree().paused and not hud.visible
	saves.save("menutest")
	var money: float = economy.res.money
	economy.res.money = 1.0
	menu.load_game("menutest")
	var loaded: bool = not get_tree().paused and absf(economy.res.money - money) < 1.0 and hud.visible
	DirAccess.remove_absolute(saves.path_of("menutest"))
	print("paused at menu %s, new game %s, pause %s, load from menu %s" % [paused_at_menu, started, paused, loaded])
	var ok: bool = paused_at_menu and started and paused and loaded
	print("MENU_TEST %s" % ("PASS" if ok else "FAIL"))
	get_tree().quit(0 if ok else 1)

## Screenshots of the main, new game and settings screens.
func capture_menu() -> void:
	cam_focus = start
	cam_dist = 230.0
	cam_dist_target = 230.0
	cam_pitch = 0.42
	menu.open_main()
	for page in ["main", "new", "settings", "settings-sound", "settings-controls", "settings-game", "settings-paused"]:
		if page == "new":
			menu.open_new_game()
		elif page == "settings-paused":
			menu.open_pause()
			menu.settings_tab = "sound"
			menu.open_settings()
		elif page.begins_with("settings"):
			menu.settings_tab = page.substr(9) if page.length() > 8 else "graphics"
			menu.open_settings()
		for i in range(40):
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://build/menu-%s.png" % page)
	get_tree().quit()

# Entity dictionaries use reference counting. Mutual targets otherwise survive
# both in-place reloads and transitions to a different scene.
func _release_targets() -> void:
	for u in units:
		u.enemy = null
		u.erase("chase_of")
		u.erase("garrison_building")
		for key in ["garrisoned_in", "clearing", "clearing_on"]: u.erase(key)
	for b in buildings:
		b.enemy = null
		b.erase("garrison")
	for deposit in deposits:
		deposit.extractor = null

## Removes every building, unit and road, before a saved game is restored.
func clear_match() -> void:
	_release_targets()
	audio.reset_match()
	effects.clear_projectiles()
	if hud != null:
		hud.close_end()
	cancel_placement()
	cancel_transport()
	cancel_landing()
	cancel_pickup()
	select_building(null)
	for b in buildings:
		b.root.queue_free()
	for b in old_ruins: b.root.queue_free()
	old_ruins.clear()
	for u in units:
		if is_instance_valid(u.get("bombard_marker")):
			u.bombard_marker.queue_free()
		u.node.queue_free()
	buildings.clear()
	b_grid.clear()
	units.clear()
	district_hex.clear()
	building_spots.clear()
	for d in deposits:
		if d.get("water", false): d.node.show()
	logistics.edges.clear()
	if power_grid != null: power_grid.clear()
	drill.clear()
	cancel_missile()
	if missiles:
		missiles.restore({})
	if territory:
		territory.reset()
	if occupation:
		occupation.clear()
	if passage:
		passage.restore({})
	if homefront != null:
		homefront.restore({})   # emergency vehicles off the roads, casualties cleared
	if fortifications != null:
		fortifications.import_state([])
	if soldiers != null:
		soldiers.clear()
	if field_command != null:
		field_command.clear()
	if convoys != null:
		convoys.clear()
	if drills != null:
		drills.clear()
	if towns != null:
		towns.clear()
		divisions.clear()
	if modes != null:
		modes.clear()
	if wmd != null:
		wmd.restore({})
	if battle_scars != null and battle_scars.has_method("clear"):
		battle_scars.clear()
	if quarters != null:
		quarters.clear()
	if reach != null:
		reach.clear()
		missions.clear()
	line_draw = {}
	if wounds != null:
		wounds.clear()
	if houses != null:
		houses.clear()
	if effects != null and effects.debris != null:
		effects.debris.clear()
	if ai != null:
		ai._hq_cache.clear()
	naval_navigation = null
	_eff_simple.clear()
	game_time = 0.0
	WarTools.restore(self, {})

# A new building closes the walk cells under it (with room for a tank).
func close_navigation(at: Vector3, footprint: float) -> void:
	if nav_n == 0:
		return
	var half := float(map.mapSize) * 0.5
	var reach := footprint * 0.62 + 3.0
	var c0 := maxi(0, int((at.x - reach + half) / NAV_STEP))
	var c1 := mini(nav_n - 2, int((at.x + reach + half) / NAV_STEP))
	var r0 := maxi(0, int((at.z - reach + half) / NAV_STEP))
	var r1 := mini(nav_n - 2, int((at.z + reach + half) / NAV_STEP))
	for r in range(r0, r1 + 1):
		for c in range(c0, c1 + 1):
			var x := -half + (c + 0.5) * NAV_STEP
			var z := -half + (r + 0.5) * NAV_STEP
			if Vector2(x - at.x, z - at.z).length() < reach:
				nav_open[r * (nav_n - 1) + c] = 0
	land_nav.take(Rect2i(c0, r0, c1 - c0 + 1, r1 - r0 + 1))
	# Anyone standing on the new plot steps off it: left inside closed ground a
	# soldier can no longer move, and stands in everyone's way (a tank behind
	# three such men by a new farm waited there for ever).
	for u in units:
		if u.dead or u.get("fly", false) or u.get("naval", false):
			continue
		var out: Vector3 = u.node.position - at
		out.y = 0.0
		if out.length() >= reach or open_ground(u.node.position):
			continue
		var dir: Vector3 = out.normalized() if out.length() > 0.1 else Vector3.RIGHT
		var moved := false
		for turn: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6, PI]:
			if moved:
				break
			var d2: Vector3 = dir.rotated(Vector3.UP, turn)
			var dist := reach + 1.0
			while dist < reach + 14.0:
				var p: Vector3 = at + d2 * dist
				if open_ground(p):
					place_on_ground(u, p)
					u.path = PackedVector3Array()
					u.path_goal = Vector3.INF
					moved = true
					break
				dist += 1.5

func path_between(from: Vector3, to: Vector3) -> PackedVector3Array:
	if not nav_ready:
		return PackedVector3Array()
	# Open terrain needs one leg. The same walkability test already validates
	# simplified routes; avoid a full-map polygon search for every short chase.
	if open_ground(from) and open_ground(to) and clear_line(from, to):
		var straight := PackedVector3Array([to])
		return town.along_streets(from, straight) if town != null else straight
	var route: PackedVector3Array = land_nav.route(from, to)
	if route.is_empty():
		return PackedVector3Array()
	route = straighten(route)
	route.remove_at(0)  # the unit's own position
	if route.is_empty():
		route.append(to)
	return town.along_streets(from, route) if town != null else route

## The grid's routes turn from cell to cell (36 corners over 140 m of open field). Keep a corner only where the straight
## line past it would leave walkable ground: open country becomes one leg,
## and the route still bends round buildings, water and cliffs.
func straighten(route: PackedVector3Array) -> PackedVector3Array:
	if route.size() <= 2 or nav_n == 0:
		return route
	var out := PackedVector3Array([route[0]])
	var from := route[0]
	var i := 1
	while i < route.size():
		# The last corner in sight, and then how far along the next leg one can still see.
		while i + 1 < route.size() and clear_line(from, route[i + 1]): i += 1
		if i + 1 >= route.size(): break
		var near := 0.0
		var far := 1.0
		while (far - near) * route[i].distance_to(route[i + 1]) > 4.0:
			var middle := (near + far) * 0.5
			if clear_line(from, route[i].lerp(route[i + 1], middle)): near = middle
			else: far = middle
		from = route[i].lerp(route[i + 1], near)
		out.append(from)
		i += 1
	out.append(route[route.size() - 1])
	return out

## A hull declared stuck while it already faces its route keeps that route
## once more if a fresh one would turn it round: the stall clock runs out
## while a tank pivots or edges past a comrade, and the fresh route often
## began behind it, so it turned back and forth in city streets. A second
## stall in a row takes the fresh route.
func _keep_route(unit: Dictionary, waypoint: Vector3, goal: Vector3) -> bool:
	if not unit.vehicle or unit.path.is_empty() or unit.get("kept_route", false):
		unit.kept_route = false
		return false
	var ahead: Vector3 = waypoint - unit.node.position
	if absf(angle_difference(float(unit.heading), atan2(ahead.x, ahead.z))) > deg_to_rad(45.0):
		return false
	var fresh := path_between(unit.node.position, goal)
	if fresh.is_empty():
		return false
	var first: Vector3 = fresh[0] - unit.node.position
	if absf(angle_difference(float(unit.heading), atan2(first.x, first.z))) <= deg_to_rad(90.0):
		return false
	unit.kept_route = true
	return true

## Walkable ground all along the segment (sampled every 2 m on the walk grid).
func clear_line(a: Vector3, b: Vector3) -> bool:
	var length := Vector2(b.x - a.x, b.z - a.z).length()
	var samples := maxi(1, ceili(length / 2.0))
	if nav_n == 0:
		for k in range(1, samples):
			if not open_ground(a.lerp(b, float(k) / samples)): return false
		return true
	# (open_ground written out: a long route asks this thousands of times)
	var width := nav_n - 1
	var half := float(map.mapSize) * 0.5
	var x := (a.x + half) / NAV_STEP
	var z := (a.z + half) / NAV_STEP
	var dx := (b.x - a.x) / NAV_STEP / samples
	var dz := (b.z - a.z) / NAV_STEP / samples
	for k in range(1, samples):
		var c := int(x + dx * k)
		var r := int(z + dz * k)
		if c < 0 or r < 0 or c >= width or r >= width or nav_open[r * width + c] != 1: return false
	return true

## A land unit whose next step is into the water: where it steps instead, or Vector3.INF when it gives the order up.
## The route keeps to walkable cells, but a cell is 4 m wide and the waterline is not: a unit pushed to the edge of its
## route (by the crowd, by a lorry swinging wide) can find a wet corner between it and the next turn. With a dry goal it
## goes along the shore (the nearest dry heading to the one it wanted), or eases back to firm ground, and plans again.
## It gives up when it has made no ground in three seconds at the water, or comes back to the water a twelfth time on
## the way to the same goal (there is no way round).
func shore_step(unit: Dictionary, goal: Vector3, travel: Vector3, delta: float) -> Vector3:
	var dry: float = float(map.seaLevel) + 0.25
	if height_at(goal.x, goal.z) < dry:
		return Vector3.INF
	var pos: Vector3 = unit.node.position
	var now: float = game_time
	if Vector3(unit.get("shore_goal", Vector3.INF)).distance_to(goal) > 1.0:
		unit.shore_goal = goal
		unit.shore_n = 0
		unit.shore_t = -99.0
	if now - float(unit.shore_t) > 0.5:
		unit.shore_n = int(unit.shore_n) + 1   # it has been away from the water and is back
		unit.shore_since = now
		unit.shore_from = pos
		unit.shore_side = 0.0
		unit.shore_plan = -99.0
	unit.shore_t = now
	if now - float(unit.shore_since) > 3.0:
		if Vector3(unit.shore_from).distance_to(pos) < 1.5:
			return Vector3.INF
		unit.shore_since = now
		unit.shore_from = pos
	if int(unit.shore_n) > 12:
		return Vector3.INF
	if now - float(unit.shore_plan) > 0.8:
		unit.shore_plan = now
		unit.path = PackedVector3Array()
		unit.repath = 0.0
	var flat := Vector3(travel.x, 0.0, travel.z)
	var step: float = maxf(flat.length(), delta * 1.2)
	var dir: Vector3 = flat.normalized() if flat.length() > 0.0001 else Basis(Vector3.UP, unit.heading) * Vector3.BACK
	var side: float = unit.get("shore_side", 0.0)
	if side == 0.0:
		# The side the goal lies on, and it keeps to it (changing sides at every step would hold it in the corner).
		side = 1.0 if dir.cross(goal - pos).y >= 0.0 else -1.0
		unit.shore_side = side
	for turn in [0.6, 1.1, 1.6, 2.2]:
		for sgn in [side, -side]:
			var d: Vector3 = dir.rotated(Vector3.UP, turn * sgn)
			# Dry where it steps and dry a pace on: not into a spit that ends in the water.
			var a: Vector3 = pos + d * step
			var b: Vector3 = pos + d * maxf(step, 1.2)
			if height_at(a.x, a.z) >= dry and height_at(b.x, b.z) >= dry:
				unit.shore_side = sgn
				return a
	var centre := nearest_open_centre(pos)
	if centre != Vector3.INF:
		var back := Vector3(centre.x - pos.x, 0, centre.z - pos.z)
		if back.length() > 0.05:
			return pos + back.limit_length(step)
	return pos

## A route that goes out and comes back past the hull: it takes up the route where it comes past. The point it steers
## at runs along the route ahead of it (Tactics.look_ahead), so on such a spur that point came back under the hull and
## went round it, and a heavy hull that turns slowly went on turning after it in the middle of a street.
func _cut_spur(unit: Dictionary, pos: Vector3) -> void:
	var here := Vector2(pos.x, pos.z)
	var from := Vector2(unit.path[0].x, unit.path[0].z)
	var gone := here.distance_to(from)
	for i in range(1, unit.path.size()):
		if gone > 14.0:
			return
		var next := Vector2(unit.path[i].x, unit.path[i].z)
		if Geometry2D.get_closest_point_to_segment(here, from, next).distance_to(here) < 1.5:
			unit.path = unit.path.slice(i)
			return
		gone += from.distance_to(next)
		from = next

# Next point to head for; plans (and re-plans while chasing) the route.
## New routes are planned a few in a step: an army of ninety sent off at once took 220 ms to plan them together. It sets off
## over half a second instead, rank after rank.
const ROUTES_A_STEP := 6
var _routes_left := ROUTES_A_STEP
var _routes_waiting := 0

func steer_point(unit: Dictionary, goal: Vector3, chasing: bool, delta: float) -> Vector3:
	unit.repath -= delta
	var drift: float = unit.path_goal.distance_to(goal) if unit.path_goal != Vector3.INF else INF
	if unit.path.is_empty() or drift > (4.0 if chasing else 0.5):
		if unit.repath <= 0.0 or drift > (4.0 if chasing else 0.5):
			if _routes_left <= 0:
				_routes_waiting += 1   # (its turn comes in one of the next steps; until then it goes by the route it has, or stands)
				return unit.path[0] if not unit.path.is_empty() else unit.node.position
			_routes_left -= 1
			unit.path = path_between(unit.node.position, goal)
			unit.path_goal = goal
			unit.repath = 0.8
			unit.path_serial = int(unit.get("path_serial", 0)) + 1
	var pos: Vector3 = unit.node.position
	while unit.path.size() > 1:
		var off := Vector2(unit.path[0].x - pos.x, unit.path[0].z - pos.z).length()
		if off >= 1.5:
			break
		# A soldier wedged on the edge of closed ground (stalled there three times) first goes right up to the corner: short of it the next
		# leg cuts through that ground, and he would press against it until he gave the march up. Nobody else: hugging corners makes jams.
		if not unit.vehicle and int(unit.get("stuck", 0)) >= 3 and off > 0.4 and not open_ground(pos) and not clear_line(pos, unit.path[0].lerp(unit.path[1], minf(1.0, 4.0 / maxf(unit.path[0].distance_to(unit.path[1]), 0.01)))):
			break
		unit.path.remove_at(0)
	if unit.vehicle and unit.path.size() > 1:
		_cut_spur(unit, pos)
	return unit.path[0] if not unit.path.is_empty() else unit.node.position

# Headless check: a route across the base must go around every building.
func nav_test() -> void:
	var failures := 0
	var tested := 0
	for spot in building_spots:
		var from := Vector3(spot.x - spot.y * 1.6, 0, spot.z)
		var to := Vector3(spot.x + spot.y * 1.6, 0, spot.z)
		if height_at(from.x, from.z) < 1.0 or height_at(to.x, to.z) < 1.0:
			continue
		tested += 1
		var route := path_between(from, to)
		var previous := from
		for point in route:
			for k in range(8):
				var p := previous.lerp(point, k / 8.0)
				if Vector2(p.x - spot.x, p.z - spot.z).length() < spot.y * 0.5:
					failures += 1
				if height_at(p.x, p.z) < float(map.seaLevel):
					failures += 1
			previous = point
		print("  building at (%.0f, %.0f): %d waypoints" % [spot.x, spot.z, route.size()])
	print("NAV_TEST %s: %d routes, %d points inside buildings or water" % ["PASS" if failures == 0 and tested > 0 and nav_ready else "FAIL", tested, failures])
	get_tree().quit(0 if failures == 0 and tested > 0 else 1)

# ---------------------------------------------------------------- construction and training

# Construction sites call the nearest free worker; progress needs a worker on
# site (a second or third worker speeds it up). Barracks and factories train
# their queue and send each new unit a few metres out of the door.
func update_construction(delta: float) -> void:
	site_timer -= delta
	for u in units:   # (saves from before 1.4 can hold workers bound to a great work)
		if u.build_site != null and GreatWorks.is_work(u.build_site.key): u.build_site = null
	for b in buildings:
		if b.built or b.dead or GreatWorks.is_work(b.key):   # (a great work has its own contractors: great_works.gd)
			continue
		var reach: float = site_reach(b)
		var at: Vector3 = b.root.position
		var count := 0
		if b.def.get("water", false) and not b.get("ai_build", false): count = 1 # marine construction contractors
		if b.get("contract", false): count = 2   # a town being rebuilt (recovery.gd)
		for u in units:
			if u.dead or not is_same(u.build_site, b):
				continue
			var gap := Vector2(u.node.position.x - at.x, u.node.position.z - at.z).length()
			# Standing at the closest point it can reach (approach_point) counts
			# as being at the site, up to 30 m out.
			var spot: Vector3 = b.get("site_spot", Vector3.INF)
			if spot != Vector3.INF and u.target == null and Vector2(u.node.position.x - spot.x, u.node.position.z - spot.z).length() < 4.0 and gap < 30.0:
				gap = 0.0
			if u.target == null and gap >= reach + 1.5 and site_timer <= 0.0:
				# Stopped short (a blocked street, a crowd): try again from
				# another side; after a few tries, hand the site back.
				u.site_tries = int(u.get("site_tries", 0)) + 1
				if u.site_tries > 5:
					u.build_site = null
					u.site_tries = 0
					if b.owner == 0 and not b.get("unreachable_told", false):
						b.unreachable_told = true
						hud.notice("Workers cannot reach the %s: clear a way to it, or cancel it and build elsewhere." % b.def.name)
				else:
					var jobs: Array = u.get("build_queue", [])
					order_move([u], approach_point(b, u.node.position, u.site_tries))
					u.build_site = b
					u.build_queue = jobs
				continue
			if gap < reach + 1.5 and u.target == null:
				count += 1
				if u.clip != u.work_clip and u.work_clip != "":
					u.player.play(u.work_clip, 0.2)
					u.player.speed_scale = 1.0
					u.clip = u.work_clip
				var face: Vector3 = at - u.node.position
				u.heading = atan2(face.x, face.z)
				place_on_ground(u, u.node.position)
		b.builders = count
		if count > 0:
			var skill: float = 1.0 + (research.bonus("prodPct") + research.bonus("buildPct") + economy.plant_bonus() if research and b.owner == 0 else 0.0)
			if b.owner > 0 and directorate != null:
				skill += float(directorate.applications.bonuses(b.owner).get("prodPct", 0.0))
			skill *= preload("res://scripts/additional_factions.gd").construction_mult(self, b.owner)
			b.progress = minf(1.0, b.progress + delta / maxf(float(b.def.buildTime), 1.0) * (1.0 + 0.5 * (count - 1)) * skill)
		if b.progress >= 1.0:
			finish_building(b)
		elif site_timer <= 0.0 and count == 0 and b.owner == 0:
			call_worker(b)
	if site_timer <= 0.0:
		site_timer = 0.5
	if construction != null: construction.update_repairs(delta)

## Sends workers to an unfinished site (a right click on it, or the Resume
## button): each walks to its own side of the site and builds.
## With `queue` (shift + right click) the site is added to each worker's list
## of jobs instead: a worker still busy finishes its current site first.
func order_build(selected: Array, site: Dictionary, queue := false) -> void:
	if GreatWorks.is_work(site.key):   # its own contractors build it: workers sent there would stand at its fence for good
		if site.owner == 0: hud.notice("Contractors build the %s. Your workers are free for other sites." % site.def.name)
		return
	var crew: Array = selected.filter(func(u): return not u.dead and u.key == "worker" and u.owner == site.owner)
	for i in range(crew.size()):
		var u: Dictionary = crew[i]
		if queue and u.build_site != null and not is_same(u.build_site, site):
			var jobs: Array = u.get("build_queue", [])
			if not jobs.any(func(j): return is_same(j, site)):
				jobs.append(site)
			u.build_queue = jobs
			continue
		var jobs_kept: Array = u.get("build_queue", []) if queue else []
		order_move([u], approach_point(site, u.node.position, i))
		u.build_site = site  # after the move order, which clears it
		u.build_queue = jobs_kept
		u.site_tries = 0
	if not crew.is_empty() and site.owner == 0:
		hud.notice("%d worker%s %s the %s." % [crew.size(), "" if crew.size() == 1 else "s", "will then build" if queue else "sent to build", site.def.name])

## A worker done with a site takes its next job: the next site on its own list,
## else the nearest unfinished site of its nation (helping whoever is there).
func next_job(u: Dictionary) -> void:
	var jobs: Array = u.get("build_queue", [])
	while not jobs.is_empty():
		var site: Dictionary = jobs.pop_front()
		if not site.dead and not site.built:
			u.build_queue = jobs
			order_build([u], site, false)
			u.build_queue = jobs
			return
	u.build_queue = []
	var best = null
	var best_d := 160.0
	for b in buildings:
		if b.dead or b.built or b.owner != u.owner or b.def.get("water", false) or GreatWorks.is_work(b.key):
			continue
		var d: float = u.node.position.distance_to(b.root.position)
		if d < best_d:
			best_d = d
			best = b
	if best != null:
		order_build([u], best, false)

## The Resume construction button: up to two of the nearest workers not
## already building something go to the site.
func resume_construction(site: Dictionary) -> void:
	if site.built or site.dead:
		return
	var free: Array = units.filter(func(u): return not u.dead and u.owner == site.owner and u.key == "worker" and (u.build_site == null or is_same(u.build_site, site)))
	if free.is_empty():
		if site.owner == 0:
			hud.notice("No free worker. Train one at a town hall, or take one off another site.")
		return
	free.sort_custom(func(a, b): return a.node.position.distance_squared_to(site.root.position) < b.node.position.distance_squared_to(site.root.position))
	order_build(free.slice(0, 2), site)

## Where a worker stands to build: on the edge of the site facing it, turned
## by `turn` sixths of a circle for a second worker or a second attempt, and
## moved onto open walk cells if that spot is closed.
func approach_point(site: Dictionary, from: Vector3, turn: int) -> Vector3:
	var spot := _approach_candidate(site, from, turn)
	# Water, a cliff or other buildings may leave that spot out of the worker's
	# reach: then he goes to the closest point to the site he can walk to, and
	# builds from there (site_spot; see update_construction).
	if nav_ready:
		var route := path_between(from, spot)
		var end: Vector3 = route[-1] if not route.is_empty() else from
		if Vector2(end.x - spot.x, end.z - spot.z).length() > 3.0:
			var to_site := path_between(from, site.root.position)
			if not to_site.is_empty():
				spot = to_site[-1]
	site.site_spot = spot
	return spot

func _approach_candidate(site: Dictionary, from: Vector3, turn: int) -> Vector3:
	var side: Vector3 = from - site.root.position
	side.y = 0
	side = side.normalized() if side.length() > 0.1 else Vector3.BACK
	var reach: float = site_reach(site) - 1.0
	for k in range(6):
		var dir := side.rotated(Vector3.UP, TAU / 6.0 * (turn + (k if k % 2 == 0 else -k)))
		var p: Vector3 = site.root.position + dir * reach
		if open_ground(p):
			return p
	return site.root.position + side.rotated(Vector3.UP, TAU / 6.0 * turn) * reach

## How close a worker must stand to work on a site.
func site_reach(site: Dictionary) -> float:
	var reach: float = site.footprint * 0.62 + 4.0
	if is_district(site.key):
		reach = maxf(reach, DISTRICT_NAV_SIZE * 0.62 + 3.0 + NAV_STEP * 1.5)  # the site closes the walk cells up to here
	return reach

func call_worker(site: Dictionary) -> void:
	if site.def.get("water", false) or GreatWorks.is_work(site.key): return
	for u in units:
		if is_same(u.build_site, site) and not u.dead:
			return  # already on the way, or at work
	var best = null
	var best_d := INF
	for u in units:
		if u.dead or u.owner != site.owner or u.key != "worker" or u.build_site != null or u.get("repair_site") != null or u.target != null or u.get("digging") != null or u.get("digging_target") != null:
			continue
		var d: float = u.node.position.distance_to(site.root.position)
		if d < best_d:
			best_d = d
			best = u
	if best == null:
		if site.owner == 0 and not site.get("no_worker_told", false):
			site.no_worker_told = true  # said once per site; the card keeps saying it
			hud.notice("%s is waiting for a worker. Select one and right-click the site, or train one." % site.def.name)
		return
	order_move([best], approach_point(site, best.node.position, 0))
	best.build_site = site  # after the move order, which clears it
	best.site_tries = 0

func finish_building(b: Dictionary) -> void:
	if construction != null: construction.finish(b)  # its own materials back, before anything reads it as built
	b.built = true
	b.progress = 1.0
	b.model.scale.y = b.full_scale_y
	var crew: Array = []
	for u in units:
		if is_same(u.build_site, b):
			u.build_site = null
			u.clip = ""
			animate(u, false)
			crew.append(u)
	for u in crew:
		next_job(u)  # on to the next site on its list, or help at the nearest
	economy.recalculate()
	if b.owner == 0:
		hud.notice("%s complete" % b.def.name)
		if selected_building == b:
			hud.show_building(b)

func queue_unit(b: Dictionary, key: String) -> void:
	var def: Dictionary = unit_defs.get(key, {})
	if def.is_empty() or not b.built or b.dead or b.owner != 0 or not key in b.def.get("trains", []):
		return  # only your own buildings, and each only its own units (a helipad no jets, a barracks no tanks)
	if b.queue.size() >= 5:
		hud.notice("Queue is full")
		return
	var queued_pop := 0
	for other in buildings:
		if other.owner != b.owner or other.dead:
			continue
		for q in other.queue:
			queued_pop += int(unit_defs.get(q, {}).get("pop", 0))
	if economy.pop_used + queued_pop + int(def.get("pop", 1)) > economy.pop_cap:
		hud.notice("Army capacity reached: build Housing Blocks")
		return
	if key in AIR and not key in AirOperations.TUBE_LAUNCHED and AirOperations.is_base(b) and AirOperations.room(self, b) <= 0:
		hud.notice("All %d aircraft slots at this %s are taken. Build another, or base aircraft elsewhere." % [AirOperations.SLOTS[b.key], b.def.name])
		return
	var locked: String = research.unit_locked(key) if research else ""
	if locked != "":
		hud.notice("%s: %s." % [def.name, locked.to_lower()])
		return
	var cost: Dictionary = research.unit_cost(key, def.cost) if research else def.cost
	if not economy.pay(cost):
		hud.notice("Not enough %s" % economy.missing(cost))
		return
	queue_paid_order(b, key, cost)

## Receipts stay aligned with the queue, including legacy orders without receipts.
func queue_paid_order(b: Dictionary, key: String, cost: Dictionary) -> void:
	var receipts: Array = b.get("queue_costs", [])
	receipts.resize(b.queue.size())
	receipts.append(cost.duplicate())
	b.queue_costs = receipts
	b.queue.append(key)

func take_order_receipt(b: Dictionary, index: int) -> Variant:
	var receipts: Array = b.get("queue_costs", [])
	if index < receipts.size():
		var receipt = receipts[index]
		receipts.remove_at(index)
		return receipt
	return null

## Takes order `index` off building `b`'s queue and refunds what it cost (a
## click on it in the queue).
func cancel_queued(b: Dictionary, index: int) -> void:
	if index < 0 or index >= b.queue.size():
		return
	var key: String = b.queue[index]
	var receipt = take_order_receipt(b, index)
	b.queue.remove_at(index)
	if index == 0:
		b.queue_prog = 0.0
	var cost: Dictionary
	var name: String
	if key.begins_with("missile:"):
		cost = missiles.production_cost(key.substr(8))
		name = missiles.def_of(key.substr(8)).name
		missiles.changed.emit()
	else:
		var def: Dictionary = unit_defs.get(key, {})
		cost = research.unit_cost(key, def.cost) if research else def.get("cost", {})
		name = def.get("name", key)
	if receipt is Dictionary:
		cost = receipt
	if b.owner == 0:
		economy.refund(cost)
		hud.notice("%s cancelled; its cost is refunded." % name)

func update_training(delta: float) -> void:
	for b in buildings:
		if b.dead or not b.built:
			continue
		if b.owner == 0 and is_instance_valid(b.get("supply_label")) and (b.queue.is_empty() or b.get("supplied", true)):
			b.supply_label.visible = false   # (it is supplied again, or has nothing waiting)
		if b.queue.is_empty():
			continue
		if not b.get("supplied", true) or disabled(b):
			if b.owner == 0 and not b.get("supplied", true):
				if not b.get("supply_told", false):
					b.supply_told = true
					hud.notice("%s is out of supply: its orders wait until its town is linked to the capital by road or rail." % b.def.name, b.root.position)
				# A sign over it, for as long as it waits: a factory that does not produce says why.
				if not is_instance_valid(b.get("supply_label")):
					var sign := Label3D.new()
					sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
					sign.no_depth_test = true
					sign.font_size = 34
					sign.pixel_size = 0.022
					sign.outline_size = 10
					sign.modulate = Color("ff8a70")
					sign.position = Vector3(0, 15.0, 0)
					sign.text = "NO SUPPLY: link its town by road"
					b.root.add_child(sign)
					b.supply_label = sign
				b.supply_label.visible = true
			continue  # cut off (or struck by an EMP): the factory waits
		b.supply_told = false
		if b.has("holder"):
			continue  # the enemy holds this block of the town (town_blocks.gd)
		if b.owner > 0 and espionage and espionage.production_down(b.owner):
			continue  # a cyber attack stopped this nation's factories
		if b.key in FactionPowers.MILITARY and FactionPowers.production_blocked(self, b.owner):
			continue  # rare-earth export controls: the military factories wait
		var rail: float = 1.0 + (logistics.rail_bonus if b.get("rail_supplied", false) else 0.0)
		if towns != null:
			rail *= towns.hall.production(b)   # an occupied, striking or hard-driven town
		if un != null and b.key in FactionPowers.MILITARY:
			rail *= un.production_mult(b.owner)   # a UN arms embargo (un.gd)
		if b.key in FactionPowers.MILITARY:
			rail *= FactionPowers.production_mult(self, b.owner)   # export controls after their first shock
		if b.owner == 0 and research:
			rail *= 1.0 + research.bonus("prodPct") + research.bonus("trainPct") + economy.plant_bonus()  # production and commissioned AI logistics
		if b.owner == 0 and economy.cold:
			rail *= economy.COLD_SLOWDOWN   # no winter heating: the workforce is sick and cold
		elif b.owner > 0 and directorate != null:
			var practical: Dictionary = directorate.applications.bonuses(b.owner)
			rail *= 1.0 + float(practical.get("prodPct", 0.0)) + float(practical.get("trainPct", 0.0))
		rail *= float(b.get("power", 1.0))   # no power: a city's factories stop, its barracks run on generators (power_grid.gd)
		if rail <= 0.0: continue
		var first: String = b.queue[0]
		if first.begins_with("missile:"):
			b.queue_prog += delta * rail / maxf(missiles.build_time(first.substr(8)), 0.5)
			if b.queue_prog >= 1.0:
				b.queue_prog = 0.0
				b.queue.pop_front()
				take_order_receipt(b, 0)
				missiles.finished(first.substr(8), b)
			continue
		var def: Dictionary = unit_defs[first]
		rail *= preload("res://scripts/additional_factions.gd").train_mult(self, b.owner, first)
		b.queue_prog += delta * rail / maxf(float(def.get("trainTime", 10)), 0.5)
		if b.queue_prog < 1.0:
			continue
		b.queue_prog = 0.0
		var key: String = b.queue[0]
		var at: Vector3 = b.root.position
		var out: Vector3 = b.get("rally_point", at + Vector3.BACK) - at
		out.y = 0
		out = out.normalized() if out.length() > 1.0 else Vector3.BACK
		var door: Vector3 = at + out * (b.footprint * 0.62 + 3.5)
		if key not in NAVAL and key not in AIR:
			var found := false
			for ring in [1.0, 1.6, 2.3]:
				for i in range(12):
					var direction := out.rotated(Vector3.UP, i * TAU / 12.0)
					var candidate: Vector3 = at + direction * (b.footprint * 0.62 + 3.5) * ring
					if open_ground(candidate):
						door = candidate
						out = direction
						found = true
						break
				if found: break
			if not found:
				b.queue_prog = 1.0
				continue
		if key in NAVAL:
			var launch = water_near(at, 160)
			if launch == null:
				if b.owner == 0 and not b.get("launch_told", false):
					b.launch_told = true
					hud.notice("The %s has no open water deep enough to launch ships." % b.def.name)
				continue
			door = launch
			out = (door - at).normalized()
		b.queue.pop_front()
		take_order_receipt(b, 0)
		var unit := spawn_unit(key, door, b.owner)
		unit.born = game_time
		unit.heading = atan2(out.x, out.z)
		if unit.get("fly", false) and not key in AirOperations.TUBE_LAUNCHED and AirOperations.is_base(b) and AirOperations.park_new(self, unit, b):
			pass  # parked on its slot on the apron, waiting for orders
		elif unit.get("fly", false) and key in AirOperations.TUBE_LAUNCHED and key != "wingman":
			AirOperations.standby_new(self, unit, b, door)
		else:
			order_move([unit], b.get("rally_point", door + out * 8.0))
		if key == "sixthGen":
			Future.escort(self, unit)   # two loyal wingmen: aboard while it is parked, launched as it takes off
		elif directorate != null:
			directorate.escort_fighter(unit)   # one loyal wingman with Collaborative Combat Aircraft
		economy.recalculate()
		if b.owner == 0:
			hud.notice("%s ready" % def.name)

# ---------------------------------------------------------------- roads and railways

func begin_transport(kind: String) -> void:
	cancel_placement()
	transport_kind = kind
	transport_start = null
	transport_route = []
	logistics.show_grid(true)
	hud.show_transport("Click the town with power, then the town that needs it. Right click cancels." if kind == "power" else "Click the starting hex (a settlement or an existing road), then the destination. Right click cancels.")

const LINK_NAMES := {"road": "Road", "rail": "Railway", "power": "Power line"}

## The price of the route being laid, of a road, a railway or a power line (power_grid.gd).
func transport_cost() -> Dictionary:
	return power_grid.quote(transport_route, 0) if transport_kind == "power" else logistics.quote(transport_route, transport_kind, 0)

func cancel_transport() -> void:
	if transport_kind == "":
		return
	transport_kind = ""
	transport_start = null
	transport_route = []
	logistics.show_grid(false)
	logistics.show_preview([])
	hud.show_transport("")

func update_transport() -> void:
	if transport_kind == "" or transport_start == null:
		return
	var point = ground_point(get_viewport().get_mouse_position())
	if point == null:
		return
	var hex: Vector2i = logistics.world_hex(point)
	if hex == transport_hover:
		return
	transport_hover = hex
	transport_route = power_grid.plan(transport_start, hex, 0) if transport_kind == "power" else logistics.plan(transport_start, hex, 0, transport_kind)
	logistics.show_preview(transport_route)
	if transport_route.size() < 2:
		hud.show_transport("No way there for a power line." if transport_kind == "power" else "No route there: roads and rails cannot cross water, steep cliffs, rival land, or existing buildings.")
		return
	var cost: Dictionary = transport_cost()
	var target = logistics.town_hall_at(hex)
	var to_whom: String = "" if target == null else (" to %s's %s%s" % [diplomacy.name_of(target.owner), target.def.name, "" if transport_kind == "power" else ": opens overland trade"] if target.owner != 0 else " to your %s" % target.def.name)
	hud.show_transport("%d links%s · %s. %s" % [transport_route.size() - 1, to_whom, hud.cost_text({"money": cost.money, "iron": cost.iron} if cost.iron > 0 else {"money": cost.money}), "Click to build." if target != null else "Point at a town hall to end the route there."])

func transport_click(screen: Vector2, keep: bool) -> void:
	var point = ground_point(screen)
	if point == null:
		return
	if transport_start == null:
		var hall = logistics.town_hall_at(logistics.world_hex(point))
		if hall == null or hall.owner != 0:
			hud.notice("A power line starts at one of your town halls." if transport_kind == "power" else "Roads and railways start at one of your town halls: your capital, a city or a village centre.")
			return
		transport_start = logistics.world_hex(point)
		transport_hover = Vector2i(1 << 20, 0)
		hud.show_transport("Now click the hall of the town to join it to." if transport_kind == "power" else "Now click the town hall to link it to: one of yours, or another nation's (overland trade).")
		return
	var goal_hall = logistics.town_hall_at(logistics.world_hex(point))
	if goal_hall == null or transport_route.is_empty() or transport_route[-1] != logistics.world_hex(goal_hall.root.position):
		hud.notice("A power line ends at the hall of one of your towns." if transport_kind == "power" else "A road or railway ends at a town hall: a capital, a city or a village centre.")
		return
	if transport_route.size() < 2:
		hud.notice("No route to build")
		return
	if transport_kind == "power" and goal_hall.owner != 0:
		hud.notice("A power line ends at the hall of one of your towns.")
		return
	var cost: Dictionary = transport_cost()
	if not (power_grid.build(transport_route, 0) if transport_kind == "power" else logistics.build(transport_route, transport_kind, 0)):
		hud.notice("Not enough %s" % economy.missing(cost))
		return
	var reached = logistics.town_hall_at(transport_route[-1])
	if transport_kind == "power":
		hud.notice("Power line built: these towns share their power stations now.")
	elif reached != null and reached.owner != 0:
		hud.notice("%s built to %s: overland trade is open (World market, Trade routes; a trade pact is still needed)." % ["Road" if transport_kind == "road" else "Railway", diplomacy.name_of(reached.owner)])
	else:
		hud.notice("%s built: supply network updated" % ("Road" if transport_kind == "road" else "Railway"))
	if keep:
		transport_start = transport_route[transport_route.size() - 1]
		transport_route = []
		logistics.show_preview([])
	else:
		cancel_transport()

## Saves a match, changes everything, loads, and checks that it came back.
func save_test() -> void:
	economy.res.money = 3210.0
	var farm_at: Vector3 = snap_to_hex(buildings[0].root.position + Vector3(-34, 0, 20))
	var site := place_building("farm", farm_at, 0, false)
	site.progress = 0.4
	var home: Vector2i = logistics.world_hex(buildings[0].root.position)
	var route: Array = logistics.plan(home, home + Vector2i(3, 0), 0, "road")
	logistics.build(route, "road", 0)
	diplomacy.declare_war(0, 2)
	diplomacy.set_score(0, 1, 42.0)
	var soldier: Dictionary = units.filter(func(u): return u.key == "soldier" and u.owner == 0)[0]
	soldier.hp = 37.0
	cam_focus = start + Vector3(12, 0, 7)
	edge_scroll = false   # headless, the pointer sits in a corner: with edge scrolling on (a saved setting) the camera drifts
	var before: Dictionary = snapshot()
	if not saves.save("test"):
		get_tree().quit(1)
		return
	# Change everything.
	economy.res.money = 5.0
	for b in buildings:
		if b.key == "farm":
			destroy_building(b)
	logistics.edges.clear()
	diplomacy.make_peace(0, 2)
	diplomacy.set_score(0, 1, -80.0)
	for u in units.duplicate():
		kill(u)
	var loaded: bool = saves.load_slot("test")
	for i in range(3):
		await get_tree().physics_frame
	var after: Dictionary = snapshot()
	var same: bool = before == after
	if not same:
		for key in before:
			if before[key] != after.get(key):
				print("  differs: %s: %s -> %s" % [key, before[key], after.get(key)])
	var farm_back: bool = buildings.any(func(b): return b.key == "farm" and not b.built and absf(b.progress - 0.4) < 0.01)
	var path_ok: bool = path_between(start + Vector3(0, 0, 30), start + Vector3(0, 0, -30)).size() > 1
	print("saved %d buildings, %d units, %d road links; loaded %s, identical %s, construction kept %s, routes work %s" % [before.buildings, before.units, before.edges, loaded, same, farm_back, path_ok])
	var ok: bool = loaded and same and farm_back and path_ok
	print("SAVE_TEST %s" % ("PASS" if ok else "FAIL"))
	get_tree().quit(0 if ok else 1)

func snapshot() -> Dictionary:
	var hp_sum := 0.0
	for u in units:
		if not u.dead:
			hp_sum += u.hp
	return {
		"money": roundi(economy.res.money), "buildings": buildings.filter(func(b): return not b.dead).size(),
		"units": units.filter(func(u): return not u.dead).size(), "unit_hp": roundi(hp_sum),
		"edges": logistics.edges.size(), "war_0_2": diplomacy.at_war(0, 2), "rel_0_1": roundi(diplomacy.rel(0, 1)),
		"camera": Vector2i(roundi(cam_focus.x), roundi(cam_focus.z)),
	}

## Checks diplomacy: gifts warm relations, a trade pact pays both sides, a
## non-aggression pact stops AI wars, an ally joins the player's war, and peace
## can be made. Foreign letters get Accept/Decline.
func diplomacy_test(capture: bool) -> void:
	var d: Node = diplomacy
	economy.res.money = 5000.0
	for id in range(1, d.n):
		d.set_score(0, id, 0.0)
	var before: float = d.rel(0, 1)
	d.gift(1)
	var gift_ok: bool = d.rel(0, 1) > before
	d.set_score(0, 1, 30.0)
	d.propose_pact(1)
	var money: float = economy.res.money
	d.tick()
	var pact_ok: bool = d.pact[0][1] and economy.res.money >= money + 40.0
	d.set_score(0, 2, 60.0)
	d.nap[0][2] = true
	d.nap[2][0] = true
	var nap_ok: bool = not d.ai_wants_war(2, 0)
	d.set_score(0, 3, 90.0)
	while not d.allied(0, 3):
		d.propose_alliance(3)
	d.set_score(0, 1, -50.0)
	d.declare_war(1, 0)
	var joined := false
	for i in range(20):
		d.request_joint_war(3, 1)
		if d.at_war(3, 1):
			joined = true
			break
	var hostile_ok := hostile(0, 1) and hostile(3, 1) and not hostile(0, 2)
	d.set_score(0, 2, 60.0)
	if capture:
		hud.toggle_diplomacy()
		hud.ask("Golden Dominion proposes a trade pact ($40 every 10 s for both).", func(): pass, func(): pass)
		cam_focus = start
		for i in range(60):
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://build/diplomacy-0.png")
	var peace := false
	for i in range(40):
		if d.at_war(0, 1):
			d.offer_peace(1)
		else:
			peace = true
			break
	print("gift %s, pact pays %s, NAP blocks war %s, ally joins %s, hostility %s, peace %s" % [gift_ok, pact_ok, nap_ok, joined, hostile_ok, peace])
	var ok: bool = gift_ok and pact_ok and nap_ok and joined and hostile_ok and peace
	print("DIPLOMACY_TEST %s" % ("PASS" if ok else "FAIL"))
	get_tree().quit(0 if ok else 1)

## A hex near `from` where `key` may stand, or where only the territory rule
## objects (the test places it directly).
func test_site(key: String, from: Vector3) -> Variant:
	var origin: Vector2i = logistics.world_hex(from)
	for ring in range(1, 18):
		for dq in range(-ring, ring + 1):
			for dr in range(-ring, ring + 1):
				if absi(dq + dr) > ring:
					continue
				var at: Vector3 = logistics.hex_center(origin + Vector2i(dq, dr))
				var problem := site_problem(key, at, 0)
				if problem == "" or problem.begins_with("Outside your territory") or problem.begins_with("Inside "):
					return at
	return null

## Market, espionage, missiles, territory and saving them, in fast time.
func systems_test(capture: bool) -> void:
	for i in range(30):
		await get_tree().process_frame
	var d: Node = diplomacy
	var hq: Dictionary = buildings.filter(func(b): return b.owner == 0 and b.key == "hq")[0]
	var home: Vector3 = hq.root.position
	var placed := {}
	for key in ["market", "port", "intelAgency", "ammoDepot", "missileSilo"]:
		var at = test_site(key, home)
		if at == null:
			print("no site for %s" % key)
			continue
		placed[key] = place_building(key, at, 0, true)
		close_navigation(at, DISTRICT_NAV_SIZE)
	refresh_streets()
	economy.recalculate()
	for key in ["money", "iron", "oil", "silicon", "uranium"]:
		economy.res[key] = minf(60000.0, economy.caps.get(key, 60000.0))
	var built_ok := placed.size() == 5

	# Market: instant deals and a trade route that delivers or is lost at sea.
	var money: float = economy.res.money
	market.sell("oil", 50)
	var sold: bool = economy.res.money > money
	money = economy.res.money
	economy.res.iron -= 100.0
	market.buy("iron", 25)
	var bought: bool = economy.res.money < money
	d.set_score(0, 1, 40.0)
	d.set_flag(d.war, 0, 1, false)
	d.set_flag(d.pact, 0, 1, true)
	var opened: String = market.open_route(1, "oil", "export", 25)
	var trips := 0
	for i in range(12):
		market.tick()
		trips = market.delivered + market.lost
	var trade_ok: bool = sold and bought and market.routes.size() == 1 and trips >= 2
	print("market: sold %s, bought %s, route: %s, voyages %d (delivered %d, lost %d)" % [sold, bought, opened, trips, market.delivered, market.lost])

	# Espionage: agents, a network, real effects on the target nation.
	print(espionage.recruit())
	print(espionage.recruit())
	var nation2 = market.ai_nation(2)
	nation2.money = 2000.0
	for i in range(3):
		print(espionage.run("buildNetwork", 2, "", -1, 0.0))
		espionage.advance(75.0)
	money = economy.res.money
	print(espionage.run("stealFunds", 2, "", -1, 0.0))
	espionage.advance(90.0)
	var stolen: bool = economy.res.money > money and nation2.money < 2000.0
	espionage.network[2] = 65.0
	espionage.intel[2] = 65.0
	espionage._collect(2, false)
	print(espionage.run("assassinate", 2, "general", -1, 0.0))
	espionage.advance(210.0)
	print(espionage.run("cyberAttack", 2, "", -1, 0.0))
	espionage.advance(90.0)
	var spy_ok: bool = espionage.network[2] >= 18.0 and espionage.intel[2] > 10.0 and stolen and espionage.production_down(2) and espionage.damage_mult(2) < 1.0
	espionage.network[3] = 30.0
	espionage.intel[3] = 30.0
	espionage.run("sabotage", 3, "", -1, 0.99)
	espionage.advance(100.0)
	var failed: String = espionage.reports[0].text
	print(failed)
	var consequence: bool = "captured" in failed.to_lower() or "escaped" in failed.to_lower()
	espionage.enemy_attempt("caught")
	spy_ok = spy_ok and consequence and not espionage.reports.is_empty()
	print("espionage: network %d, intel %d, funds stolen %s, cyber %s, general %s, failure handled %s" % [espionage.network[2], espionage.intel[2], stolen, spy_ok, espionage.damage_mult(2) < 1.0, consequence])

	# Missiles: build one in the silo, fire it at a rival building, EMP and nuke.
	var silo: Dictionary = placed.get("missileSilo", {})
	var queued: String = missiles.produce(silo, "tactical") if not silo.is_empty() else "no silo"
	for i in range(400):
		update_training(0.1)
		if missiles.total_for("tactical") > 0:
			break
	var produced: bool = missiles.total_for("tactical") == 1
	var target = null
	for b in buildings:
		if b.owner == 1 and not b.dead and b.key != "hq":
			target = b
			break
	if target == null:
		target = buildings.filter(func(b): return b.owner == 1)[0]
	var hp_before: float = target.hp
	d.set_flag(d.war, 0, 1, false)
	map.nations[0].missile_km = {"tactical": 20000.0, "emp": 20000.0}   # (their real range: tools/missiles-real-check.gd)
	print(missiles.launch("tactical", target.root.position))
	if capture:
		await capture_missile_flight(target.root.position)
	for i in range(200):
		missiles._physics_process(0.05)
		if missiles.flying.is_empty():
			break
	var struck: bool = target.hp < hp_before or target.dead
	var war_started: bool = d.at_war(0, 1)
	var victims: Array = units.filter(func(u): return u.owner == 1 and not u.dead and u.vehicle and not u.get("fly", false))
	var emp_target: Vector3 = victims[0].node.position if not victims.is_empty() else target.root.position
	missiles.stock.emp = 1
	missiles.launch("emp", emp_target)
	for i in range(200):
		missiles._physics_process(0.05)
		if missiles.flying.is_empty():
			break
	var emp_ok: bool = victims.is_empty() or disabled(victims[0]) or victims[0].dead
	for i in range(1, d.n):
		d.set_score(0, i, 20.0)
	var hq3: Dictionary = buildings.filter(func(b): return b.owner == 3 and b.key == "hq")[0]
	var ground_zero: Vector3 = hq3.root.position + Vector3(30, 0, 0)
	missiles.finished("nuke", silo)
	research.progress["nuclearProgram"] = {"stage": 3, "work": 0, "paid": false}   # nuclear arms need the Nuclear Program
	print(missiles.launch("nuke", ground_zero))
	for i in range(300):
		missiles._physics_process(0.05)
		if missiles.flying.is_empty():
			break
	var condemned: bool = d.rel(0, 2) <= -9.0
	if capture:
		cam_yaw = PI * 0.25
		await capture_view("res://build/systems-nuke.png", ground_zero, 190.0, 0.45, 50)
	var missile_ok: bool = queued == "" and produced and struck and war_started and emp_ok and condemned
	print("missiles: queued [%s], produced %s, struck %s, war %s, EMP %s, nuke condemned %s (relation %d)" % [queued, produced, struck, war_started, emp_ok, condemned, int(d.rel(0, 2))])

	# Territory: the capital holds land; an occupying army takes enemy land.
	territory.tick()
	var home_cell: int = territory.cell_of(home)
	var holds: bool = territory.owner_of[home_cell] == 0 and territory.yields(0).cells > 3
	var enemy_cell := -1
	var hq2: Dictionary = buildings.filter(func(b): return b.owner == 2 and b.key == "hq")[0]
	for i in range(territory.owner_of.size()):
		if territory.owner_of[i] == 2 and territory.center(i).distance_to(hq2.root.position) > 20.0 and height_at(territory.center(i).x, territory.center(i).z) > float(map.seaLevel) + 1.0:
			enemy_cell = i
			break
	var taken := false
	if enemy_cell >= 0:
		var c: Vector3 = territory.center(enemy_cell)
		# Only a hostile army takes land (passage.gd): at peace it would be trespass.
		diplomacy.declare_war(0, 2)
		for i in range(14):
			spawn_unit("tank", c + Vector3(randf_range(-3, 3), 0, randf_range(-3, 3)), 0)  # inside the hex
		for i in range(120):
			territory.tick()
			if territory.owner_of[enemy_cell] == 0:
				taken = true
				break
	var land_ok: bool = holds and taken
	print("territory: capital holds %s (%d cells), army took cell %d: %s, fronts %d" % [holds, territory.yields(0).cells, enemy_cell, taken, territory.fronts])
	if capture:
		hud.toggle_panel("territory")
		await capture_view("res://build/systems-territory.png", home, 260.0, 1.05, 40)
		hud.toggle_panel("intel")
		await capture_view("res://build/systems-intel.png", home, 120.0, 0.9, 30)
		hud.toggle_panel("market")
		await capture_view("res://build/systems-market.png", home, 120.0, 0.9, 30)
		hud.toggle_panel("market")
		select_building(silo)
		await capture_view("res://build/systems-silo.png", silo.root.position, 42.0, 0.62, 40)

	# Saving keeps all four.
	saves.save("systemstest")
	var routes: int = market.routes.size()
	var agents: int = espionage.agents.size()
	var owners: PackedInt32Array = territory.owner_of.duplicate()
	missiles.stock.cruise = 2
	market.routes.clear()
	espionage.agents.clear()
	territory.reset()
	saves.load_slot("systemstest")
	DirAccess.remove_absolute(saves.path_of("systemstest"))
	var saved_ok: bool = market.routes.size() == routes and espionage.agents.size() == agents and missiles.stock.cruise == 0 and territory.owner_of == owners
	print("save: routes %d/%d, agents %d/%d, territory kept %s" % [market.routes.size(), routes, espionage.agents.size(), agents, territory.owner_of == owners])
	var ok: bool = built_ok and trade_ok and spy_ok and missile_ok and land_ok and saved_ok
	print("built %s, market %s, espionage %s, missiles %s, territory %s, save %s" % [built_ok, trade_ok, spy_ok, missile_ok, land_ok, saved_ok])
	print("SYSTEMS_TEST %s" % ("PASS" if ok else "FAIL"))
	get_tree().quit(0 if ok else 1)

## Close-ups of every infantry type of every nation, standing and running.
func capture_infantry() -> void:
	var spot := land_point(start, 40.0)
	var kinds := ["soldier", "sniper", "rocketSoldier", "commando"]
	var line: Array = []
	for owner in range(4):
		for i in range(kinds.size()):
			var u := spawn_unit(kinds[i], spot + Vector3(i * 2.4 - 3.6, 0, owner * 3.0 - 4.5), owner)
			u.heading = 0.4
			place_on_ground(u, u.node.position)
			line.append(u)
	var runner := spawn_unit("soldier", spot + Vector3(-6, 0, 8), 0)
	order_move([runner], spot + Vector3(60, 0, 8))
	cam_yaw = 0.35
	await capture_view("res://build/infantry-group.png", spot + Vector3(0, 0, 0), 16.0, 0.32, 50)
	cam_yaw = 1.4
	await capture_view("res://build/infantry-side.png", spot + Vector3(-1.2, 0, -4.5), 6.5, 0.18, 20)
	cam_yaw = 0.4 + PI
	await capture_view("res://build/infantry-back.png", spot + Vector3(1.2, 0, 0), 9.0, 0.3, 10)
	cam_yaw = runner.heading + PI * 0.5
	await capture_view("res://build/infantry-run.png", runner.node.position, 7.0, 0.2, 2)
	damage(line[0], 9999.0, line[1])
	damage(line[5], 9999.0, line[1])
	for i in range(60):
		await get_tree().physics_frame
	cam_yaw = 0.35
	await capture_view("res://build/infantry-dead.png", spot + Vector3(0, 0, -2), 12.0, 0.45, 5)
	# The crews and the rest of the people, near and from the strategy camera.
	var crew_kinds := ["machineGunTeam", "mortarTeam", "recoillessTeam", "medic", "worker", "fpvTeam", "scoutTeam", "manpads", "atgmTeam"]
	var crew_spot := spot + Vector3(0, 0, 14)
	for i in range(crew_kinds.size()):
		for row in range(2):
			var cu := spawn_unit(crew_kinds[i], crew_spot + Vector3(i * 2.2 - 8.8, 0, row * 3.0), 1 + row)
			cu.heading = 0.3
			place_on_ground(cu, cu.node.position)
	cam_yaw = 0.35
	await capture_view("res://build/infantry-crews.png", crew_spot + Vector3(0, 0, 1.5), 15.0, 0.3, 20)
	await capture_view("res://build/infantry-crews-far.png", crew_spot + Vector3(0, 0, 1.5), 55.0, 0.8, 5)
	await capture_view("res://build/infantry-crews-rts.png", crew_spot + Vector3(0, 0, 1.5), 110.0, 1.0, 5)
	get_tree().quit()

## Research in fast time: stages, facilities, half and full effects, eras,
## unit locks, tracks, rival research, espionage and saving.
func research_test(capture: bool) -> void:
	for i in range(20):
		await get_tree().process_frame
	var r: Node = research
	var home: Vector3 = buildings.filter(func(b): return b.owner == 0 and b.key == "hq")[0].root.position
	for key in ["money", "iron", "oil", "silicon", "uranium"]:
		economy.res[key] = 5000.0
	var place := func(key: String) -> Dictionary:
		var at = test_site(key, home)
		var b := place_building(key, at, 0, true)
		close_navigation(at, DISTRICT_NAV_SIZE)
		economy.recalculate()
		return b
	# Research buildings raise the rate.
	r.tick(1.0)
	var base_rate: float = r.rate
	place.call("school")
	place.call("university")
	r.tick(1.0)
	var labs_ok: bool = r.rate > base_rate + 1.0
	# Three stages, never faster than 20 s each, half the effect after the prototype.
	r.points = 5000.0
	r.enqueue("fertilizers")
	var stage_times := []
	for t in range(120):
		var before: int = r.stage_of("fertilizers")
		r.tick(1.0)
		if r.stage_of("fertilizers") != before:
			stage_times.append(t + 1)
		if r.done("fertilizers"):
			break
	var paced: bool = stage_times.size() == 3 and stage_times[0] >= 20 and stage_times[1] - stage_times[0] >= 20
	var full_food: float = r.bonus("foodPct")
	var stages_ok: bool = paced and r.done("fertilizers") and absf(full_food - 0.5) < 0.01 and r.queue.is_empty()
	print("labs raise rate %s (%.2f -> %.2f); fertilizer stages at %s s, food bonus %.2f" % [labs_ok, base_rate, r.rate, str(stage_times), full_food])
	# The Regional Era needs a village and 8 buildings.
	var locked_before: String = r.enqueue("compositeArmor")
	var money_before: float = economy.res.money
	var village_at: Vector3 = home + Vector3(95, 0, 0)
	for a in range(16):
		var p: Vector3 = home + Vector3(cos(a * TAU / 16.0), 0, sin(a * TAU / 16.0)) * 95.0
		if site_problem("villageCenter", snap_to_hex(p), 0) == "":
			village_at = snap_to_hex(p)
			break
	place_building("villageCenter", village_at, 0, true)
	for k in ["farm", "housing", "warehouse", "library"]:
		place.call(k)
	r.tick(1.0)
	var era_ok: bool = r.era >= 1 and locked_before != "" and economy.res.money > money_before
	print("before the era: [%s]; era now %s, reward paid %s" % [locked_before, r.eras[r.era].name, economy.res.money > money_before])
	# A prototype needs its facility: Global Logistics waits for a Market.
	r.points = 5000.0
	r.enqueue("globalLogistics")
	for t in range(40):
		r.tick(1.0)
	var waited: bool = r.stage_of("globalLogistics") == 1 and r.blocker("globalLogistics").contains("Market")
	place.call("market")
	for t in range(80):
		r.tick(1.0)
	waited = waited and r.done("globalLogistics") and r.bonus("tradeRoutes") >= 1.0
	var plain := spawn_unit("tank", land_point(home, 30.0), 0)
	var plain_hp: float = plain.max_hp   # this nation's tank before the armour (its doctrine shades the class)
	plain.dead = true
	plain.node.queue_free()
	units.erase(plain)
	r.enqueue("compositeArmor")
	for t in range(80):
		r.tick(1.0)
	var tank := spawn_unit("tank", land_point(home, 30.0), 0)
	var armor_ok: bool = waited and r.done("compositeArmor") and absf(tank.max_hp - plain_hp * 1.2) < 1.0
	print("prototype waited for the market %s, tank hp %d of %d base" % [waited, int(tank.max_hp), int(unit_defs.tank.hp)])
	# Warships and missiles are locked until their discovery.
	var ship_locked: bool = r.unit_locked("destroyer") != "" and missiles.locked("ballistic") != ""
	r.progress.navalEngineering.stage = 3
	r._recompute()
	var ship_open: bool = r.unit_locked("destroyer") == "" and missiles.locked("antiShip") == ""
	# A research track level.
	r.points = 1000.0
	r.enqueue("track:economy")
	for t in range(40):
		r.tick(1.0)
	var track_ok: bool = r.tracks.economy == 1 and r.bonus("incomePct") >= 0.12
	# Rivals research; stolen research moves points.
	for i in range(40):
		r.ai_tick()
	var rival: Dictionary = ai.nations[0]
	var rival_ok: bool = r.ai_tech(rival.id) >= 1.0 and r.damage_mult({"owner": rival.id}) > 1.0
	place.call("intelAgency")
	print("research spy recruitment: ", espionage.recruit())
	r.points = 0.0
	espionage.network[rival.id] = 25.0
	espionage.intel[rival.id] = 25.0
	seed(11)   # an operation's odds are the espionage tests' business: here only that stolen research moves points
	print("research spy assignment: ", espionage.run("stealTech", rival.id, "", -1, 0.0))
	espionage.advance(91.0)   # (90 one-second steps from a fractional clock can fall a hair short of the 90 s preparation)
	var stolen_ok: bool = r.points >= 119.0
	print("ships locked %s then open %s, economics level %d, rival tech %d, stolen %d points" % [ship_locked, ship_open, r.tracks.economy, int(r.ai_tech(rival.id)), int(r.points)])
	if capture:
		r.points = 900.0
		r.enqueue("irrigation")
		r.enqueue("navalEngineering")
		r.enqueue("advancedLogistics")
		for t in range(12):
			r.tick(1.0)
		hud.toggle_research()
		hud._rs_sel = "irrigation"
		hud._tree.selected = "irrigation"
		hud._rs_sig = ""
		hud._refresh_research()
		await capture_view("res://build/research-tree.png", home, 120.0, 0.9, 30)
		hud.toggle_research()
		select_building(buildings.filter(func(b): return b.key == "university")[0])
		await capture_view("res://build/research-university.png", buildings.filter(func(b): return b.key == "university")[0].root.position, 60.0, 0.7, 30)
	# Saving keeps it all.
	r.enqueue("publicEducation")
	saves.save("researchtest")
	var saved := {"era": r.era, "points": int(r.points), "queue": r.queue.duplicate(), "tracks": r.tracks.duplicate(), "fert": r.stage_of("fertilizers")}
	r.era = 0
	r.points = 0.0
	r.queue.clear()
	r.tracks.economy = 0
	saves.load_slot("researchtest")
	DirAccess.remove_absolute(saves.path_of("researchtest"))
	var save_ok: bool = r.era == saved.era and int(r.points) == saved.points and r.queue == saved.queue and r.tracks.economy == saved.tracks.economy and r.stage_of("fertilizers") == 3
	print("labs %s, stages %s, era %s, facility %s, locks %s, track %s, rivals %s, stolen %s, save %s" % [labs_ok, stages_ok, era_ok, armor_ok, ship_locked and ship_open, track_ok, rival_ok, stolen_ok, save_ok])
	var ok: bool = labs_ok and stages_ok and era_ok and armor_ok and ship_locked and ship_open and track_ok and rival_ok and stolen_ok and save_ok
	print("RESEARCH_TEST %s" % ("PASS" if ok else "FAIL"))
	get_tree().quit(0 if ok else 1)

## Drives the interface the way a player would: every screen opens and
## closes, every button in every screen is pressed, the production list
## builds and trains, the research tree queues, the menus open, and nothing
## raises an error on the way.
func ui_test() -> void:
	for i in range(30):
		await get_tree().process_frame
	var checks := {}
	var home: Vector3 = buildings.filter(func(b): return b.owner == 0 and b.key == "hq")[0].root.position
	for key in ["market", "port", "intelAgency", "school", "missileSilo", "ammoDepot"]:
		var at = test_site(key, home)
		if at != null:
			place_building(key, at, 0, true)
	economy.recalculate()
	for key in ["money", "iron", "oil", "silicon", "uranium"]:
		economy.res[key] = minf(50000.0, economy.caps.get(key, 50000.0))
	diplomacy.set_score(0, 1, 60.0)
	diplomacy.set_flag(diplomacy.pact, 0, 1, true)
	espionage.recruit()
	# Every screen opens with content, and every button in it can be pressed.
	for mode in ["diplomacy", "market", "intel", "territory"]:
		hud.toggle_panel(mode, true)
		await get_tree().process_frame
		var opened: bool = hud._win.visible and hud._side_rows.get_child_count() > 0
		# The screen redraws after each press, so buttons are looked up afresh
		# by position every time.
		var pressed := 0
		var index := 0
		while index < 60:
			var buttons: Array = hud._side_rows.find_children("*", "Button", true, false)
			if index >= buttons.size():
				break
			var b: Button = buttons[index]
			index += 1
			if b.disabled or b.text.begins_with("Declare war"):
				continue  # war is pressed once below, so the other buttons stay useful
			b.pressed.emit()
			pressed += 1
			await get_tree().process_frame
		for b in hud._side_rows.find_children("*", "Button", true, false):
			if b.text.begins_with("Declare war"):
				b.pressed.emit()
				pressed += 1
				break
		checks["%s screen opens and its %d buttons work" % [mode, pressed]] = opened and (pressed > 3 or mode == "territory")
		hud.toggle_panel(mode)
		await get_tree().process_frame
		checks["%s screen closes" % mode] = not hud._win.visible
	# Territory view paints the terrain and explains a clicked cell.
	hud.toggle_panel("territory", true)
	var mat: ShaderMaterial = terrain_node.material_override
	checks["territory is painted on the terrain"] = mat.get_shader_parameter("show_territory") == true and mat.get_shader_parameter("territory_tex") != null
	checks["clicked land is described"] = territory.describe(home).contains("held by You")
	hud.toggle_panel("territory")
	checks["territory paint goes away"] = mat.get_shader_parameter("show_territory") == false
	# The build list stays closed until asked for: clicking the ground or a
	# soldier does not throw it up; B / the Build button opens it.
	hud.set_production_open(false)
	select_building(null)
	hud._update_panel()
	checks["the build list does not open by itself"] = not hud._prod.visible
	var soldier = units.filter(func(u): return u.owner == 0 and not u.dead and not u.vehicle)
	if not soldier.is_empty():
		soldier[0].selected = true
		hud._update_panel()
		checks["selecting a soldier leaves the build list closed"] = not hud._prod.visible
		soldier[0].selected = false
	var enemy_b = buildings.filter(func(b): return b.owner > 0 and not b.dead and b.key in ["barracks", "farm", "housing"])
	if not enemy_b.is_empty():
		select_building(enemy_b[0])
		hud._process(1.0)
		checks["an enemy building stays selected and shown"] = hud._selected != null and hud._sel.visible
		select_building(null)
	hud.toggle_build()
	checks["B / the Build button opens the build list"] = hud._prod.visible
	# Production list: every tab lists its buildings; a bar starts placement.
	for tab in hud.BUILD_MENU:
		hud.build_tab = tab
		hud._shown_key = ""
		hud._update_panel()
		var bars: Array = hud._list.find_children("*", "Button", true, false)
		checks["%s tab lists %d buildings" % [tab, bars.size()]] = bars.size() >= hud.BUILD_MENU[tab].filter(func(k): return building_defs.has(k) and preload("res://scripts/national_variants.gd").builds(self, 0, k)).size()
	hud.build_tab = "Economy"
	hud._shown_key = ""
	hud._update_panel()
	var farm_bar = hud._list.find_children("*", "Button", true, false).filter(func(b): return b.tooltip_text.begins_with("Farm"))[0]
	farm_bar.pressed.emit()
	checks["a production bar starts placing the building"] = placing == "farm"
	cancel_placement()
	# A barracks trains from its bars; the queue shows in the selection panel.
	var barracks = buildings.filter(func(b): return b.owner == 0 and b.key == "barracks")
	if not barracks.is_empty():
		select_building(barracks[0])
		await get_tree().process_frame
		hud._update_panel()
		var train: Array = hud._list.get_children().filter(func(b): return b is Button)
		var before: int = barracks[0].queue.size()
		train[0].pressed.emit()
		await get_tree().process_frame
		hud._update_panel()
		# (its own nation's: Iraq's, Syria's and Afghanistan's own infantry train there too)
		var own: Array = barracks[0].def.trains.filter(func(u): return unit_defs.has(u) and unit_allowed(0, u))
		checks["barracks lists its %d units" % train.size()] = train.size() == own.size() and train.size() < barracks[0].def.trains.size()
		checks["a unit bar queues training"] = barracks[0].queue.size() == before + 1
		checks["the queue shows in the selection panel"] = hud._sel.visible and hud._sel_queue.get_child_count() == barracks[0].queue.size()
		select_building(null)
	# The silo lists every missile; building one works from its bar.
	var silo = buildings.filter(func(b): return b.owner == 0 and b.key == "missileSilo")
	if not silo.is_empty():
		select_building(silo[0])
		hud._update_panel()
		var bars: Array = hud._list.get_children().filter(func(b): return b is Button and not b.find_children("*", "Label", true, false).any(func(l): return l.text == "Your missiles"))
		checks["the silo lists its %d missiles" % missiles.listed_at("missileSilo").size()] = bars.size() >= missiles.listed_at("missileSilo").size()
		bars[0].pressed.emit()
		checks["a missile bar queues a missile"] = silo[0].queue.size() == 1
		select_building(null)
	# Selecting units fills the selection panel.
	var army := units.filter(func(u): return u.owner == 0 and u.dmg > 0.0)
	for u in army.slice(0, 3):
		u.selected = true
	hud._update_panel()
	checks["selected units show in the selection panel"] = hud._sel.visible and hud._sel_title.text != ""
	for u in army:
		u.selected = false
	# Top bar reads the economy.
	await get_tree().create_timer(0.3).timeout
	hud._refresh = 1.0
	hud._process(0.0)
	checks["top bar shows money"] = hud._chips.money[0].text == hud.compact_number(economy.res.money)
	# Research screen opens, a discovery can be queued from its pane.
	hud.toggle_research()
	await get_tree().process_frame
	hud._rs_sel = "fertilizers"
	hud._rs_sig = ""
	hud._refresh_research()
	var research_buttons: Array = hud._rs_detail.find_children("*", "Button", true, false)
	if not research_buttons.is_empty():
		research_buttons[0].pressed.emit()
	checks["research screen queues a discovery"] = hud._rs.visible and "fertilizers" in research.queue
	hud.toggle_research()
	checks["research screen closes"] = not hud._rs.visible
	# Help, the minimap and the menus.
	hud.toggle_help()
	checks["help opens"] = hud._help.visible
	hud.toggle_help()
	var map_ctrl = hud.find_children("*", "Control", true, false).filter(func(c): return c.get_script() == preload("res://scripts/minimap.gd"))[0]
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = Vector2(20, 20)
	map_ctrl._gui_input(click)
	checks["a minimap click moves the camera"] = cam_focus.distance_to(home) > 100.0
	menu.setup(self)
	menu.open_pause()
	checks["pause menu opens and pauses"] = get_tree().paused and menu._root.visible
	menu.open_settings()
	checks["settings open"] = menu._panel.get_child_count() >= 5
	menu.close()
	checks["menu closes and play resumes"] = not get_tree().paused
	var failed := checks.keys().filter(func(k): return not checks[k])
	for k in checks:
		print("%s  %s" % ["ok  " if checks[k] else "FAIL", k])
	print("UI_TEST %s" % ("PASS" if failed.is_empty() else "FAIL"))
	get_tree().quit(0 if failed.is_empty() else 1)

## A whole match at speed: every rival on hard, time running four times as
## fast for `minutes` of game time. Every few seconds the world must still be
## sound: no unit or building with broken numbers, resources never negative,
## nothing below the ground or far off the map, and the game still running.
func soak_test(minutes: float) -> void:
	for i in range(20):
		await get_tree().process_frame
	for n in ai.nations:
		n.next_attack = 60.0
	Engine.time_scale = 4.0
	var problems := {}
	for system in ["fog", "events", "support", "victory", "un", "wmd", "generals", "defcon", "crisis", "directorate", "tests"]:
		if get(system) == null:
			problems["Missing live system: " + system] = true
	if fog != null and not fog.enabled:
		problems["Fog was disabled"] = true
	var began := game_time
	var seconds := 0.0
	var checks := 0
	var peak := 0
	var half := float(map.mapSize) * 0.6
	while seconds < minutes * 60.0 and game_over == "":
		await get_tree().create_timer(2.0).timeout
		seconds = game_time - began
		checks += 1
		peak = maxi(peak, units.size())
		for key in economy.res:
			if economy.res[key] < -0.01 or is_nan(economy.res[key]):
				problems["resource %s went to %s" % [key, economy.res[key]]] = true
		for u in units:
			if u.dead:
				continue
			var p: Vector3 = u.node.position
			if is_nan(p.x) or is_nan(p.z) or is_nan(u.hp):
				problems["%s has broken numbers" % u.key] = true
			elif maxf(absf(p.x), absf(p.z)) > half + (2.0 * float(u.speed) / float(Flight.class_of(u, true)[0]) if u.key in FIXED_WING else 0.0):   # (an aeroplane that strikes at the coast comes round over the sea)
				problems["%s left the map (%s, %.0f m from the middle of %.0f)" % [u.key, u.get("air_state", ""), maxf(absf(p.x), absf(p.z)), float(map.mapSize) * 0.5]] = true
			elif not u.get("naval", false) and not u.get("fly", false) and p.y < height_at(p.x, p.z) - 1.0:
				problems["%s sank into the ground" % u.key] = true
			if u.hp > u.max_hp + 0.5:
				problems["%s has more health than its maximum" % u.key] = true
		for b in buildings:
			if not b.dead and (is_nan(b.hp) or b.hp > b.max_hp + 0.5):
				problems["%s has broken health" % b.key] = true
		for n in ai.nations:
			if is_nan(n.money) or n.money < -0.01:
				problems["%s treasury broke" % n.name] = true
	Engine.time_scale = 1.0
	var built: int = buildings.filter(func(b): return b.owner > 0 and not b.dead).size()
	var wars: int = 0
	for a in range(diplomacy.n):
		for b in range(a + 1, diplomacy.n):
			if diplomacy.at_war(a, b):
				wars += 1
	print("played %d s of game time in %d checks: peak %d units, rivals hold %d buildings, %d wars, game over: %s" % [int(seconds), checks, peak, built, wars, game_over if game_over != "" else "no"])
	for p in problems:
		print("FAIL  " + p)
	var ok: bool = problems.is_empty() and built > 6
	print("SOAK_TEST %s" % ("PASS" if ok else "FAIL"))
	get_tree().quit(0 if ok else 1)

## Screenshots of every screen with something in it: diplomacy, the market
## with a trade route, intelligence with agents, territory with a picked
## cell, a foreign letter, the pause menu and the main menu.
func capture_screens() -> void:
	for i in range(30):
		await get_tree().process_frame
	var home: Vector3 = buildings.filter(func(b): return b.owner == 0 and b.key == "hq")[0].root.position
	for key in ["market", "port", "intelAgency"]:
		var at = test_site(key, home)
		if at != null:
			place_building(key, at, 0, true)
	economy.recalculate()
	economy.res.money = 9000.0
	economy.res.oil = 300.0
	diplomacy.set_score(0, 1, 45.0)
	diplomacy.set_flag(diplomacy.pact, 0, 1, true)
	diplomacy.set_score(0, 3, 70.0)
	diplomacy.set_flag(diplomacy.alliance, 0, 3, true)
	diplomacy.declare_war(0, 2)
	market.open_route(1, "oil", "export", 25)
	market.tick()
	espionage.recruit()
	espionage.recruit()
	for i in range(2):
		espionage.run("buildNetwork", 2, "", -1, 0.0)
		espionage.advance(75.0)
	espionage.run("reconDossier", 2, "", -1, 0.0)
	espionage.advance(35.0)
	territory.tick()
	cam_yaw = PI * 0.25
	for mode in ["diplomacy", "market", "intel", "territory"]:
		hud.toggle_panel(mode, true)
		if mode == "territory":
			hud.pick_territory(territory.describe(home + Vector3(20, 0, 10)))
			await capture_view("res://build/screen-%s.png" % mode, home + Vector3(-30, 0, 0), 230.0, 1.0, 30)
			await capture_view("res://build/screen-territory-island.png", Vector3(-60, 0, 0), 520.0, 1.2, 20)
		else:
			await capture_view("res://build/screen-%s.png" % mode, home, 120.0, 0.9, 20)
	hud.toggle_panel("")
	hud._show_side("")
	hud.ask("Crimson Empire proposes a trade pact ($40 every 10 s for both).", func(): pass, func(): pass)
	await capture_view("res://build/screen-letter.png", home, 120.0, 0.9, 15)
	menu.setup(self)
	menu.open_pause()
	for i in range(10):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://build/screen-pause.png")
	menu.open_main()
	for i in range(10):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://build/screen-main.png")
	menu.open_new_game()
	for i in range(10):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://build/screen-new.png")
	get_tree().quit()

## The army size asked for with --battle-bench=N, or 0 when it was not asked for.
func battle_bench_size(args: PackedStringArray) -> int:
	for a in args:
		if a.begins_with("--battle-bench"):
			return int(a.get_slice("=", 1)) if "=" in a else 24
	return 0

## A battle measured: two armies of `size` meet with all the shooting,
## explosions and smoke of a real fight, and the frame times are reported the
## way the benchmark reports them. This is where stalls show up.
func battle_bench(size: int) -> void:
	for i in range(20):
		await get_tree().process_frame
	var centre := land_point(start + Vector3(0, 0, -40), 30.0)
	var ours := spawn_group(centre + Vector3(-22, 0, 0), 0, size, maxi(1, size / 4))
	var theirs := spawn_group(centre + Vector3(22, 0, 0), 1, size, maxi(1, size / 4))
	diplomacy.declare_war(0, 1)
	order_move(ours, centre + Vector3(12, 0, 0), true)
	order_move(theirs, centre + Vector3(-12, 0, 0), true)
	cam_focus = centre
	cam_dist = 70.0
	cam_dist_target = 70.0
	cam_pitch = 0.7
	cam_yaw = PI * 0.25
	for i in range(90):
		await get_tree().process_frame  # let them close and start shooting
	var times: Array[float] = []
	var gpu := 0.0
	var calls := 0
	var rid := get_viewport().get_viewport_rid()
	for i in range(600):
		await get_tree().process_frame
		times.append(get_process_delta_time() * 1000.0)
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid)
		calls += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var sorted := times.duplicate()
	sorted.sort()
	var total := 0.0
	var stalls := 0
	for t in times:
		total += t
		if t > 100.0:
			stalls += 1
	var n := times.size()
	print("DOMINION battle bench %s" % JSON.stringify({
		"units": units.filter(func(u): return not u.dead).size(), "fps": snappedf(n / (total / 1000.0), 0.1),
		"p50": snappedf(sorted[n / 2], 0.1), "p95": snappedf(sorted[int(n * 0.95)], 0.1), "worst": snappedf(sorted[n - 1], 0.1),
		"stalls_over_100ms": stalls, "gpu": snappedf(gpu / n, 0.1), "calls": roundi(float(calls) / n),
	}))
	if profiling:
		print("PROFILE  " + profile_report())
	get_tree().quit()

## Every armed unit type fights the kind of target it is made for; each must
## fire its own weapon (bombs, missiles, rockets, torpedoes, shells, bullets)
## and hurt the target, without hurting its own side.
func combat_test(capture := false) -> void:
	for i in range(10):
		await get_tree().process_frame
	if ai and not ai.nations.is_empty():
		for n in ai.nations:
			n.next_attack = 99999.0  # rivals stay home while the test runs
		diplomacy.declare_war(0, 1)
	var sea = water_near(start, 320)
	var land := land_point(start + Vector3(0, 0, -60), 40.0)
	var out: Vector3 = (sea - start).normalized() if sea != null else Vector3.FORWARD
	var open_sea: Vector3 = sea + out * 40.0 if sea != null else land
	var cases := [
		# attacker, target, attacker at, target at, projectile kind that must fly
		["jet", "tank", land, land + Vector3(30, 0, 0), "missile"],
		["bomber", "tank", land, land + Vector3(20, 0, 0), "bomb"],
		["drone", "apc", land, land + Vector3(20, 0, 0), "missile"],
		["helicopter", "tank", land, land + Vector3(15, 0, 0), "rocket"],
		["gunship", "soldier", land, land + Vector3(15, 0, 0), ""],   # (one man: the chain gun, not a missile)
		["artillery", "tank", land, land + Vector3(28, 0, 0), "shell_arc"],
		["mlrs", "soldier", land, land + Vector3(34, 0, 0), "rocket"],
		["rocketSoldier", "tank", land, land + Vector3(12, 0, 0), "rocket"],
		["samLauncher", "helicopter", land, land + Vector3(20, 0, 0), "missile"],
		["aaVehicle", "helicopter", land, land + Vector3(16, 0, 0), ""],
		["tank", "apc", land, land + Vector3(14, 0, 0), ""],
		["apc", "soldier", land, land + Vector3(10, 0, 0), ""],
		["soldier", "soldier", land, land + Vector3(10, 0, 0), ""],
		["sniper", "soldier", land, land + Vector3(20, 0, 0), ""],
		["commando", "soldier", land, land + Vector3(8, 0, 0), ""],
		["submarine", "gunboat", open_sea, open_sea + out.rotated(Vector3.UP, 1.2) * 16.0, "torpedo"],
		["nuclearSub", "corvette", open_sea, open_sea + out.rotated(Vector3.UP, 1.2) * 18.0, "torpedo"],
		["destroyer", "gunboat", open_sea, open_sea + out.rotated(Vector3.UP, 1.2) * 22.0, ""],
		["corvette", "helicopter", open_sea, open_sea + out.rotated(Vector3.UP, 1.2) * 18.0, ""],
	]
	for u in units:
		if u.owner == 0: u.dmg = 0.0   # (the ship you start with reaches the range from the sea: only the weapon under test may fire)
	var failures := []
	Engine.time_scale = 3.0
	for u in units: u.dmg = 0.0           # (the armies at home reach the range with their missiles: only the attacker shoots)
	for b in buildings: b["disabled_until"] = INF
	for c in cases:
		# Each weapon case owns its damage. A delayed bomb from the previous
		# case must not kill the next target before its attacker can fire.
		effects.clear_projectiles()
		var attacker := spawn_unit(c[0], c[2], 0)
		var target := spawn_unit(c[1], c[3], 1)
		target.target = target.node.position  # the target holds still
		target.dmg = 0.0                      # and does not shoot back
		var hp_start: float = target.hp
		var fired_before: int = int(effects.launched.get(c[4], 0))
		var friends_hp: float = attacker.hp
		order_attack([attacker], target)
		var hurt := false
		var shot: bool = not capture or not c[0] in ["jet", "bomber", "helicopter", "gunship", "mlrs", "submarine", "samLauncher"]
		# Physics delta already includes time_scale; allow a full 30 game seconds for an approach.
		for f in range(int(30.0 / get_physics_process_delta_time())):
			await get_tree().physics_frame
			if not shot and effects._projectiles.size() > 0 and effects._projectiles.any(func(p): return p.t > 0.12):
				shot = true
				Engine.time_scale = 1.0
				var mid: Vector3 = (attacker.node.position + target.node.position) * 0.5
				cam_focus = mid
				cam_lift = 4.0 if attacker.get("fly", false) else 0.0
				cam_dist = 42.0
				cam_dist_target = 42.0
				cam_pitch = 0.3
				cam_yaw = atan2(target.node.position.x - attacker.node.position.x, target.node.position.z - attacker.node.position.z) + PI * 0.55
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png("res://build/combat-%s.png" % c[0])
				cam_lift = 0.0
				Engine.time_scale = 3.0
			if target.hp < hp_start or target.dead:
				hurt = true
				if c[4] == "" or int(effects.launched.get(c[4], 0)) > fired_before:
					break
		var fired: bool = c[4] == "" or int(effects.launched.get(c[4], 0)) > fired_before
		var ok: bool = hurt and fired and attacker.hp >= friends_hp
		print("%-14s vs %-11s fired %-9s %s  target %d/%d  %s" % [c[0], c[1], c[4] if c[4] != "" else "gun", fired, int(maxf(target.hp, 0.0)), int(hp_start), "OK" if ok else "FAIL"])
		if not ok:
			failures.append(c[0])
		for u in [attacker, target]:
			u.dead = true
			u.node.visible = false
		for i in range(4):
			await get_tree().physics_frame
	Engine.time_scale = 1.0
	print("failed: %s" % str(failures))
	print("COMBAT_TEST %s" % ("PASS" if failures.is_empty() else "FAIL"))
	get_tree().quit(0 if failures.is_empty() else 1)

## Screenshots of the interface: the build list, a selected barracks with
## its training bars, a selected army, and the controls help.
func capture_ui() -> void:
	cam_focus = start
	cam_dist_target = 110.0
	cam_pitch = 0.85
	economy.res.money = 2500.0
	for i in range(240):  # let the picture studio render the cards
		await get_tree().process_frame
	hud.set_production_open(true)  # the build list opens on request
	await capture_view("res://build/ui-build.png", start, 110.0, 0.85, 20)
	var barracks = null
	for b in buildings:
		if b.owner == 0 and b.key == "barracks":
			barracks = b
	if barracks != null:
		select_building(barracks)
		queue_unit(barracks, "soldier")
		queue_unit(barracks, "sniper")
		for i in range(200):
			await get_tree().process_frame
		await capture_view("res://build/ui-barracks.png", barracks.root.position, 70.0, 0.8, 10)
	select_building(null)
	var army := units.filter(func(u): return u.owner == 0 and u.dmg > 0.0 and not u.get("fly", false))
	for u in army.slice(0, 8):
		u.selected = true
		u.ring.visible = true
	for i in range(120):
		await get_tree().process_frame
	await capture_view("res://build/ui-army.png", army[0].node.position, 60.0, 0.8, 10)
	hud.toggle_help()
	await capture_view("res://build/ui-help.png", start, 110.0, 0.85, 10)
	get_tree().quit()

## Moves the camera with keys (WASD and arrows) and a middle-button drag,
## the way a player would, and checks that the view actually moves.
func camera_test() -> void:
	edge_scroll = false   # a headless run has its pointer in the corner: edge scrolling would drag the view there
	for i in range(10):
		await get_tree().process_frame
	var results := {}
	for entry in [["D", KEY_D, Vector2(1, 0)], ["A", KEY_A, Vector2(-1, 0)], ["W", KEY_W, Vector2(0, 1)], ["Right arrow", KEY_RIGHT, Vector2(1, 0)], ["Left arrow", KEY_LEFT, Vector2(-1, 0)], ["Up arrow", KEY_UP, Vector2(0, 1)]]:
		cam_focus = start
		var before := cam_focus
		var key := InputEventKey.new()
		key.physical_keycode = entry[1]
		key.keycode = entry[1]
		key.pressed = true
		Input.parse_input_event(key)
		for i in range(20):
			await get_tree().process_frame
		key.pressed = false
		Input.parse_input_event(key)
		await get_tree().process_frame
		var right := Vector3(cos(cam_yaw), 0, -sin(cam_yaw))
		var forward := Vector3(-sin(cam_yaw), 0, -cos(cam_yaw))
		var moved := cam_focus - before
		results[entry[0]] = moved.dot(right) * entry[2].x + moved.dot(forward) * entry[2].y > 1.0
	cam_focus = start
	var before := cam_focus
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_MIDDLE
	press.pressed = true
	press.position = Vector2(400, 300)
	_unhandled_input(press)  # straight to the handler, as the engine delivers them
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(-200, 0)
	motion.position = Vector2(200, 300)
	motion.button_mask = MOUSE_BUTTON_MASK_MIDDLE
	var yaw_before := cam_yaw
	var pitch_before := cam_pitch
	_unhandled_input(motion)
	var tilt := InputEventMouseMotion.new()
	tilt.relative = Vector2(0, 40)
	tilt.position = Vector2(200, 340)
	tilt.button_mask = MOUSE_BUTTON_MASK_MIDDLE
	_unhandled_input(tilt)
	results["Middle-button drag turns the view"] = absf(cam_yaw - yaw_before) > 0.5
	results["Middle-button drag tilts the view"] = absf(cam_pitch - pitch_before) > 0.05
	var shifted := InputEventMouseMotion.new()
	shifted.relative = Vector2(-200, 0)
	shifted.position = Vector2(0, 340)
	shifted.button_mask = MOUSE_BUTTON_MASK_MIDDLE
	shifted.shift_pressed = true
	var yaw_now := cam_yaw
	_unhandled_input(shifted)
	press.pressed = false
	_unhandled_input(press)
	for i in range(3):
		await get_tree().process_frame
	var right := Vector3(cos(cam_yaw), 0, -sin(cam_yaw))
	results["Shift + middle-button drag moves the map"] = (cam_focus - before).dot(right) > 1.0 and is_equal_approx(cam_yaw, yaw_now)
	cam_focus = Vector3(99999, 0, 99999)
	clamp_camera()
	# The minimap wedge must point where the camera actually looks: the far edge
	# of the wedge lies ahead of the near edge, whatever the yaw.
	var mini = hud.find_children("*", "Control", true, false).filter(func(c): return c.get_script() == preload("res://scripts/minimap.gd"))
	if not mini.is_empty():
		cam_focus = start
		for yaw in [0.0, PI * 0.5, PI * 1.25, PI * 1.75]:
			cam_yaw = yaw
			update_camera(0.0)
			await get_tree().process_frame
			var wedge: PackedVector2Array = mini[0].camera_outline()
			var ahead := ((wedge[2] + wedge[3]) * 0.5 - (wedge[0] + wedge[1]) * 0.5).normalized()
			var look: Vector3 = -camera.global_transform.basis.z
			var want := Vector2(look.x, look.z).normalized()
			results["minimap wedge faces the camera at yaw %d" % roundi(rad_to_deg(yaw))] = ahead.dot(want) > 0.95
	results["Stays over the island"] = absf(cam_focus.x) <= float(map.mapSize) * 0.5
	print(results)
	var ok := results.values().all(func(v): return v)
	print("CAMERA_TEST %s" % ("PASS" if ok else "FAIL"))
	get_tree().quit(0 if ok else 1)

## Close-ups of every warship at sea and every aircraft in the air.
func capture_craft() -> void:
	var sea = water_near(start, 320)
	var out: Vector3 = (sea - start).normalized()
	var side := Vector3(-out.z, 0, out.x)
	var ships := ["destroyer", "corvette", "gunboat", "submarine", "nuclearSub"]
	var fleet := []
	for i in range(ships.size()):
		var at: Vector3 = sea + out * 26.0 + side * (i - 2) * 22.0
		var u := spawn_unit(ships[i], at, i % 4)
		u.heading = atan2(side.x, side.z)
		place_on_ground(u, at)
		fleet.append(u)
	cam_yaw = atan2(-out.x, -out.z) + 0.5
	await capture_view("res://build/craft-fleet.png", sea + out * 26.0, 70.0, 0.4, 60)
	for u in fleet:
		cam_yaw = u.heading + 2.1
		await capture_view("res://build/craft-%s.png" % u.key, u.node.position, u.length * 1.25, 0.3, 10)
	for key in ["jet", "bomber", "drone", "helicopter", "gunship"]:
		var u := spawn_unit(key, start + Vector3(0, 0, 30), 0)
		for i in range(3):
			await get_tree().physics_frame
		cam_lift = u.node.position.y - height_at(u.node.position.x, u.node.position.z)
		cam_yaw = u.heading + 2.3
		await capture_view("res://build/craft-%s.png" % key, u.node.position, 12.0 if key in ["drone"] else 17.0, 0.35, 2)
		cam_lift = 0.0
		u.node.visible = false
		u.dead = true
	get_tree().quit()

## Close-ups of every ground vehicle, and a tank of every nation.
func capture_vehicles() -> void:
	var spot := land_point(start, 50.0)
	var kinds := ["tank", "apc", "artillery", "aaVehicle", "mlrs", "samLauncher"]
	for i in range(kinds.size()):
		var u := spawn_unit(kinds[i], spot + Vector3((i % 3) * 20.0 - 20.0, 0, floori(i / 3.0) * 22.0 - 11.0), 0)
		u.heading = 0.5
		place_on_ground(u, u.node.position)
	for owner in range(1, 4):
		var u := spawn_unit("tank", spot + Vector3(owner * 11.0 - 22.0, 0, 34.0), owner)
		u.heading = 0.5
		place_on_ground(u, u.node.position)
	var mover := spawn_unit("apc", spot + Vector3(-20, 0, -20), 0)
	order_move([mover], spot + Vector3(60, 0, -20))
	cam_yaw = 0.9
	await capture_view("res://build/vehicles-all.png", spot + Vector3(0, 0, 6), 62.0, 0.42, 60)
	for i in range(kinds.size()):
		cam_yaw = 0.5 + 0.9
		await capture_view("res://build/vehicle-%s.png" % kinds[i], spot + Vector3((i % 3) * 20.0 - 20.0, 0, floori(i / 3.0) * 22.0 - 11.0), 13.0, 0.3, 12)
	cam_yaw = 0.5 - 2.4
	await capture_view("res://build/vehicle-tank-rear.png", spot + Vector3(-20, 0, -11), 12.0, 0.35, 8)
	cam_yaw = 0.5
	await capture_view("res://build/vehicles-nations.png", spot + Vector3(0, 0, 34), 26.0, 0.35, 8)
	get_tree().quit()

## Frames a point and saves a screenshot.
func capture_view(path: String, focus: Vector3, dist: float, pitch: float, frames: int) -> void:
	cam_focus = focus
	cam_dist = dist
	cam_dist_target = dist
	cam_pitch = pitch
	for i in range(frames):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)

## Follows a missile in flight for a screenshot.
func capture_missile_flight(target: Vector3) -> void:
	var m: Dictionary = missiles.flying[0]
	cam_yaw = atan2(m.from.x - target.x, m.from.z - target.z) + 1.3
	for i in range(int(m.dur * 60.0 * 0.5)):
		await get_tree().physics_frame
		if missiles.flying.is_empty():
			return
		cam_focus = m.node.global_position
		cam_lift = m.node.global_position.y - maxf(height_at(cam_focus.x, cam_focus.z), float(map.seaLevel))
		cam_dist = 30.0
		cam_dist_target = 30.0
		cam_pitch = 0.25
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://build/systems-missile.png")
	cam_lift = 0.0

## Checks the supply rules: a new village is cut off until a road links it,
## breaks when the road is shelled, recovers when repaired, and a railway
## gives it the production bonus.
func logistics_test(capture: bool) -> void:
	economy.res.money = 5000.0
	economy.res.iron = 500.0
	var home: Vector3 = buildings[0].root.position
	var village = null
	for r in [95.0, 110.0, 125.0, 80.0]:
		for i in range(24):
			var a := i * TAU / 24.0
			var at: Vector3 = snap_to_hex(home + Vector3(cos(a), 0, sin(a)) * r)
			if site_problem("villageCenter", at, 0) == "":
				village = place_building("villageCenter", at, 0, true)
				close_navigation(village.root.position, DISTRICT_NAV_SIZE)
				break
		if village != null:
			break
	if village == null:
		print("LOGISTICS_TEST FAIL: no spot for a village")
		get_tree().quit(1)
		return
	var shop = place_building("barracks", village.root.position + Vector3(logistics.radius * 1.732, 0, 0), 0, true)
	refresh_streets()
	logistics.update_supply()
	var cut_off: bool = not village.supplied and not shop.supplied
	var route: Array = logistics.plan(logistics.world_hex(home), logistics.world_hex(village.root.position), 0, "road")
	var price: Dictionary = logistics.quote(route, "road", 0)
	var built: bool = logistics.build(route, "road", 0)
	var connected: bool = village.supplied and shop.supplied
	var mid: Vector3 = logistics.hex_center(route[route.size() / 2])
	for i in range(3):
		logistics.damage_at(mid, 4.0, 60.0)
	logistics.update_supply()
	var broken: bool = not village.supplied
	var repair: Dictionary = logistics.quote(route, "road", 0)
	logistics.build(route, "road", 0)
	var repaired: bool = village.supplied
	var rail_route: Array = logistics.plan(logistics.world_hex(home), logistics.world_hex(village.root.position), 0, "rail")
	var rail_ok: bool = rail_route.size() > 1 and logistics.build(rail_route, "rail", 0) and village.rail_supplied
	print("Route %d links for $%d; cut off before %s, supplied after %s, broken by shelling %s, repair $%d (vs $%d), repaired %s, railway bonus %s" % [route.size() - 1, price.money, cut_off, connected, broken, repair.money, price.money, repaired, rail_ok])
	if capture:
		# Shell one link again so the picture shows intact road, railway and a break.
		logistics.damage_at(logistics.hex_center(route[1]), 3.0, 400.0)
		cam_focus = (home + village.root.position) * 0.5
		cam_dist = 120.0
		cam_dist_target = 120.0
		cam_pitch = 0.95
		for i in range(90):
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://build/logistics-0.png")
	var ok: bool = cut_off and built and connected and broken and repaired and repair.money < price.money and rail_ok
	print("LOGISTICS_TEST %s" % ("PASS" if ok else "FAIL"))
	get_tree().quit(0 if ok else 1)

# ---------------------------------------------------------------- placement

## Arms a missile: the next left click on the map is its target. What still has to be loaded goes to its launcher by itself
## once the target is chosen (strikes.gd).
func begin_missile(key: String, platform = null) -> void:
	order_mode = ""
	cancel_payload_transfer()
	cancel_placement()
	cancel_transport()
	cancel_landing()
	var ahead: Dictionary = missiles.strikes.plan(key, null, platform)
	if int(ahead.now) + int(ahead.later) <= 0:
		hud.notice("%s: %s" % [missiles.def_of(key).get("name", key), ahead.why])
		return
	with_release(key, func():
		missile_source = platform
		missile_aim = key
		Input.set_default_cursor_shape(Input.CURSOR_CROSS)
		hud.notice("%s: click a target. Right click puts it away." % missiles.def_of(key).name))

## A nuclear weapon needs the order to release it: one decision, its price stated. Anything else goes ahead.
func with_release(key: String, action: Callable) -> void:
	if missiles.category(key) != "nuclear" or defcon == null or defcon.release_blocked() == "":
		action.call()
		return
	var steps := PackedStringArray(["your forces go to DEFCON 2: production +20%, damage +5%, income -10%", "every nation's view of you falls by 8"])
	if int(defcon.posture[0]) > 3:
		steps.append("the nuclear powers' by a further 4")
	hud.choose("NUCLEAR RELEASE", "Arming the %s needs the order to release nuclear weapons. Giving it means %s. Firing it will then bring the world to DEFCON 1." % [missiles.def_of(key).name, "; ".join(steps)], [
		["Give the order and arm it", "bad", func():
			hud.notice(defcon.authorise_release())
			action.call()],
		["Not now", "", func(): pass]])

## Fires `count` of `key` at a place, once the cabinet has settled whether that is an operation or a war.
func strike(key: String, at: Vector3, count := 1, source = null, place := "") -> void:
	with_release(key, func():
		engagement.authorize_area(at, float(missiles.def_of(key).radius), func():
			hud.notice(missiles.strikes.order(key, at, count, source, place).say)
			hud._mark_side_dirty()))

## Where a missile aimed from `screen` goes: the middle of the building under the mouse, else the ground there.
func missile_mark(screen: Vector2) -> Dictionary:
	var b = building_under(screen)
	if b != null and (int(b.owner) == 0 or fog != null and not fog.shows(b)): b = null
	var at = b.root.position if b != null else ground_point(screen)
	return {"at": at, "building": b}

## Moves the view so that the launcher and the nearest enemy town in reach are both on the screen, to choose a target there.
func look_for_targets(key: String) -> void:
	var from = missiles.strikes.plan(key).from
	if from == null: return
	var best = null
	for b in buildings:
		if b.dead or not b.key in ["hq", "cityCenter", "villageCenter"] or not hostile(0, int(b.owner)) or (fog != null and b.key != "hq" and not fog.shows(b)): continue
		if best == null or from.node.position.distance_squared_to(b.root.position) < from.node.position.distance_squared_to(best.root.position): best = b
	if best == null: return
	var middle: Vector3 = (from.node.position + best.root.position) * 0.5
	cam_focus = Vector3(middle.x, 0.0, middle.z)
	cam_dist_target = clampf(from.node.position.distance_to(best.root.position) * 1.25, 95.0, max_zoom())
	clamp_camera()

## Buying land at a town hall: the hexes it may buy are outlined in gold;
## a click on one buys it ($1000), right click or Esc stops.
func begin_land_purchase(s: Dictionary) -> void:
	cancel_placement()
	cancel_missile()
	var options: Array = territory.purchase_candidates(s)
	if options.is_empty():
		hud.notice("No land to buy here: %s" % ("this settlement has bought all it may." if territory.purchases_left(s) <= 0 else "no unclaimed land touches yours."))
		return
	land_buyer = s
	_draw_land_marks(options)
	hud.notice("Buy land: click a gold-outlined hex ($%d each, %d left here). Right click or Esc to stop." % [int(territory.LAND_PRICE), territory.purchases_left(s)])

func cancel_land_purchase() -> void:
	land_buyer = null
	if land_marks != null:
		land_marks.visible = false

func _draw_land_marks(options: Array) -> void:
	if land_marks == null:
		land_marks = MeshInstance3D.new()
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color("f2c24a")
		m.no_depth_test = true
		land_marks.material_override = m
		land_marks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(land_marks)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in options:
		var poly: PackedVector2Array = territory.cell_polygon(i)
		var c: Vector3 = territory.center(i)
		for k in range(6):
			var a: Vector2 = poly[k]
			var b: Vector2 = poly[(k + 1) % 6]
			# A band 0.6 m wide just inside the hex edge.
			var a_in := a.lerp(Vector2(c.x, c.z), 0.08)
			var b_in := b.lerp(Vector2(c.x, c.z), 0.08)
			var pts := []
			for p in [a, b, b_in, a_in]:
				pts.append(Vector3(p.x, maxf(height_at(p.x, p.y), float(map.seaLevel)) + 0.4, p.y))
			for idx in [0, 1, 2, 0, 2, 3]:
				st.add_vertex(pts[idx])
	land_marks.mesh = st.commit()
	land_marks.visible = true

func land_click(point: Vector3) -> void:
	if land_buyer == null or land_buyer.dead:
		cancel_land_purchase()
		return
	var said: String = territory.purchase(land_buyer, territory.cell_of(point))
	hud.notice(said)
	var options: Array = territory.purchase_candidates(land_buyer)
	if options.is_empty() or territory.purchases_left(land_buyer) <= 0:
		cancel_land_purchase()
	else:
		_draw_land_marks(options)

## "Land at...": the next left click on the map is the landing place of the selected transports.
func begin_landing() -> void:
	cancel_placement()
	cancel_transport()
	cancel_missile()
	cancel_pickup()
	landing_aim = true
	Input.set_default_cursor_shape(Input.CURSOR_CROSS)
	hud.notice("Click where to put them ashore (right click cancels). Ships stand off the nearest beach.")

func cancel_landing() -> void:
	if landing_aim:
		landing_aim = false
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)

func landing_click(point: Vector3) -> void:
	var Air := preload("res://scripts/airlift.gd")
	var sent := 0
	for t in units:
		if t.selected and Air.is_transport(t) and int(t.owner) == 0 and Air.order_unload_at(self, t, point):
			sent += 1
	cancel_landing()
	if sent > 0:
		hud.notice("%d transport%s heading there; they unload on arrival." % [sent, "s" if sent > 1 else ""])
	else:
		hud.notice("No beach or clear ground within reach of that spot, or nothing aboard.")

## "Pick up at...": the next left click on the map sends the selected transport to extract friendly troops there.
func begin_pickup() -> void:
	cancel_placement()
	cancel_transport()
	cancel_missile()
	cancel_landing()
	pickup_aim = true
	Input.set_default_cursor_shape(Input.CURSOR_CROSS)
	hud.notice("Click on or near your troops to send the transport for extraction (right click cancels).")

func cancel_pickup() -> void:
	if pickup_aim:
		pickup_aim = false
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)

func pickup_click(point: Vector3) -> void:
	var Air := preload("res://scripts/airlift.gd")
	var sent := 0
	for t in units:
		if t.selected and Air.is_transport(t) and int(t.owner) == 0 and Air.order_pickup_at(self, t, point):
			sent += 1
	cancel_pickup()
	if sent > 0:
		hud.notice("%d transport%s heading to pickup zone." % [sent, "s" if sent > 1 else ""])
	else:
		hud.notice("Selected transport is full or cannot reach that pickup point.")

func cancel_missile() -> void:
	missile_source = null
	missile_aim = ""
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)

## Starts map placement mode for a stored/loaded weapon: highlights every valid storage
## facility and docked/parked launch platform in GREEN on the map.
func begin_payload_transfer(source: Dictionary, key: String, count := 1) -> void:
	if missiles == null or source.is_empty() or missiles.local_count(source, key) < count:
		if hud != null:
			hud.notice("Weapon is no longer stored here.")
		return
	order_mode = ""
	cancel_missile()
	cancel_placement()
	cancel_transport()
	cancel_landing()
	cancel_pickup()
	cancel_land_purchase()
	payload_pick = {"source": source, "key": key, "count": count}
	var valid: Array = missiles.valid_destinations(source, key, count)
	var hints: Array = missiles.blocked_candidate_hints(source, key)
	Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND)
	if hud != null:
		if not valid.is_empty():
			hud.notice("Select a GREEN highlighted facility or docked launcher for %s (right click to cancel)." % missiles.def_of(key).get("name", key))
		elif not hints.is_empty():
			hud.notice("No green targets ready yet — bring a compatible ship to a Shipyard or park aircraft at an Airfield.")
		else:
			hud.notice("No compatible facility or docked launcher has free space for %s." % missiles.def_of(key).get("name", key))
		if hud.side_mode == "ordnance":
			hud.refresh_side()

## The same for a missile of the shared reserve: the green places can hold it until you fire it from there.
func begin_reserve_transfer(key: String) -> void:
	var sites: Array = missiles.reserve_sites()
	if sites.is_empty() or missiles.pooled_available(key) <= 0:
		hud.notice("The reserve is empty." if not sites.is_empty() else "Build a Missile Silo or an Ammo Depot first.")
		return
	order_mode = ""
	cancel_missile()
	cancel_placement()
	cancel_transport()
	cancel_landing()
	cancel_pickup()
	cancel_land_purchase()
	payload_pick = {"source": sites[0], "key": key, "count": 1, "reserve": true}
	Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND)
	hud.notice("Click a green place to keep the %s there (Shift: another one too). Right click stops." % missiles.def_of(key).name if not missiles.reserve_destinations(key).is_empty() else "No place has room for it now.")
	hud._mark_side_dirty()

func cancel_payload_transfer() -> void:
	if payload_pick.is_empty():
		return
	payload_pick = {}
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	if hud != null and hud.side_mode == "ordnance":
		hud.refresh_side()

func _pick_payload_target(screen: Vector2, candidates: Array) -> Variant:
	var units_cand := candidates.filter(func(c): return not c.get("is_building", false))
	if not units_cand.is_empty():
		var uhit = Picking.pick(camera, units_cand, screen)
		if uhit != null:
			return uhit
	var blds_cand := candidates.filter(func(c): return c.get("is_building", false))
	var bhit = building_under(screen)
	if bhit != null and blds_cand.any(func(b): return is_same(b, bhit)):
		return bhit
	var pt = ground_point(screen)
	if pt != null:
		var best = null
		var best_d := INF
		for c in candidates:
			var r := float(c.get("footprint", 8.0)) * 0.85 if c.get("is_building", false) else 8.0
			var d := Vector2(pt.x - c.node.position.x, pt.z - c.node.position.z).length()
			if d <= r and d < best_d:
				best_d = d
				best = c
		return best
	return null

func payload_pick_click(screen: Vector2) -> void:
	if payload_pick.is_empty() or missiles == null:
		return
	if payload_pick.get("reserve", false):
		var kind: String = payload_pick.key
		var to = _pick_payload_target(screen, missiles.reserve_destinations(kind))
		if to == null:
			hud.notice("Click a green place (right click to stop).")
			return
		var no: String = missiles.place_from_reserve(kind, to)
		hud.notice("The %s is kept at the %s." % [missiles.def_of(kind).name, missiles.asset_name(to)] if no == "" else no)
		if no == "" and (not Input.is_key_pressed(KEY_SHIFT) or missiles.reserve_destinations(kind).is_empty()): cancel_payload_transfer()
		return
	var src: Dictionary = payload_pick.get("source", {})
	var key := str(payload_pick.get("key", ""))
	var count := maxi(1, int(payload_pick.get("count", 1)))
	if src.is_empty() or src.get("dead", false) or missiles.local_count(src, key) < count:
		cancel_payload_transfer()
		return
	var valid: Array = missiles.valid_destinations(src, key, count)
	var target = _pick_payload_target(screen, valid)
	if target != null:
		var err: String = missiles.start_transfer(src, target, key, count)
		if hud != null:
			if err == "":
				var dur := ceili(missiles.transfer_duration(src, target, count))
				hud.notice("Transferring %s -> %s (~%ds)." % [missiles.def_of(key).get("name", key), missiles.asset_name(target), dur])
			else:
				hud.notice(err)
		if err == "":
			cancel_payload_transfer()
		return
	var hints: Array = missiles.blocked_candidate_hints(src, key)
	var hinted := hints.map(func(h): return h.entity)
	var blocked_u = _pick_payload_target(screen, hinted)
	if blocked_u != null and hud != null:
		var msg := "Aircraft must be parked at a friendly Airfield." if blocked_u.get("fly", false) else "Ship or submarine must be stopped near a friendly Shipyard."
		hud.notice(msg)
	elif hud != null:
		hud.notice("Click a GREEN highlighted facility or docked launcher (right click to cancel).")

func begin_placement(key: String) -> void:
	cancel_missile()
	cancel_payload_transfer()
	cancel_transport()
	cancel_landing()
	cancel_placement()
	var def: Dictionary = building_defs.get(key, {})
	if def.is_empty():
		return
	if not economy.can_afford(def.cost):
		hud.notice("Not enough %s" % economy.missing(def.cost))
		return
	placing = key
	if buildable != null:
		buildable.show_for(key)  # hexes where it can and cannot go
	place_turn = 0
	ghost = construction.make_ghost(key)
	add_child(ghost)
	set_ghost_colour(Construction.GOOD)
	if Construction.can_turn(self, key):
		hud.notice("Click to place the %s. Hold and drag to choose which way it faces." % def.name)

func cancel_placement() -> void:
	placing = ""
	place_anchor = Vector2.INF
	if buildable != null:
		buildable.show_for("")
	if ghost:
		ghost.queue_free()
		ghost = null

func set_ghost_colour(color: Color) -> void:
	construction.colour_ghost(ghost, color)

## "" when the building can go here, otherwise the reason it cannot.
func placement_problem(key: String, at: Vector3) -> String:
	replace_target = null
	var problem := site_problem(key, at, 0)
	# A building of yours in the way may be replaced by the new one (its cost is partly refunded).
	if problem.begins_with("This hex already holds") or problem.begins_with("Too close to"):
		var old = replaceable_near(key, at)
		if old != null:
			old.dead = true
			var again := site_problem(key, at, 0)
			old.dead = false
			if again == "":
				replace_target = old
				return ""
	return problem

## Your own finished building that stands where `key` would go (the same hex for a district, or overlapping a
## single building): the one a new building may replace. The capital and towns are never replaced.
func replaceable_near(key: String, at: Vector3) -> Variant:
	var reach := footprint_of(key)
	var hex: Vector2i = logistics.world_hex(at)
	for b in buildings:
		if b.dead or b.owner != 0 or b.key == key or b.key == "hq" or b.def.get("settlement") != null:
			continue
		var gap := Vector2(b.root.position.x - at.x, b.root.position.z - at.z).length()
		var same_hex: bool = b.has("hex") and b.hex == hex and is_district(key) and is_district(b.key)
		if same_hex or (not is_district(key) and not is_district(b.key) and gap < (reach + b.footprint) * 0.55):
			return b
	return null

## Takes down one of your buildings: 85% of its cost back while it is only a site, half once it stands, and the
## orders waiting in it are refunded in full. The capital and towns cannot be demolished. Returns "" or the reason.
## `by`: a rival clearing a lot of its own gets no money back (great_works.gd).
func demolish(b: Dictionary, quiet := false, by := 0) -> String:
	if b.dead or b.owner != by:
		return "Not yours to demolish."
	if b.key == "hq" or b.def.get("settlement") != null:
		return "A capital or a town cannot be demolished."
	var share := 0.5 if b.built else 0.85
	var cost: Dictionary = b.def.get("cost", {})
	var back := {}
	for r in cost:
		back[r] = floorf(float(cost[r]) * share)
	if by == 0: economy.refund(back)
	if crisis != null:
		crisis.demolished(b)   # a choice, not a loss (crisis.gd)
	var receipts: Array = b.get("queue_costs", [])
	for i in range(b.queue.size()):
		var receipt = receipts[i] if i < receipts.size() else null
		if receipt is Dictionary and by == 0:
			economy.refund(receipt)
	b.queue.clear()
	b.queue_costs = []
	b.dead = true
	b.destroyed = true
	b.fire = 0.0
	b.fire_crews = 0
	UrbanGarrison.evacuate(self, b, true)
	if homefront != null:
		homefront.on_building_destroyed(b)
	if missiles != null:
		missiles.on_entity_destroyed(b, false)
	for u in units:
		if is_same(u.get("build_site"), b):
			u.build_site = null
		if not u.dead and is_same(u.get("air_base"), b):
			var prev_state := str(u.get("air_state", ""))
			var was_grounded: bool = prev_state in ["parked", "rearming", "standby", "taxi_out"]
			AirOperations.release(self, u)
			u.air_base = null
			if was_grounded and u.get("fly", false):
				var alt_base = AirOperations.base_for(self, u, b.root.position)
				if u.key in AirOperations.TUBE_LAUNCHED and prev_state == "standby":
					if alt_base != null:
						AirOperations.standby_new(self, u, alt_base, alt_base.root.position)
					else:
						u.air_state = "standby"
						u.stay = true
						u.node.position.y = maxf(height_at(u.node.position.x, u.node.position.z), float(map.seaLevel)) + 0.35
				else:
					u.air_state = "ready"
					u.stay = false
					u.sortie_left = AirOperations.fuel_capacity(u)
					u.node.position.y = maxf(u.node.position.y, maxf(height_at(u.node.position.x, u.node.position.z), float(map.seaLevel)) + 18.0)
					if alt_base == null or not AirOperations.order_land(self, u, alt_base):
						u.air_state = "no base"
						u.stay = false
	if b.deposit != null:
		b.deposit.extractor = null
		if b.deposit.get("water", false): b.deposit.node.show()
		deposit_marker(b.deposit, true)
	if selected_building == b:
		select_building(null)
	var at: Vector3 = b.root.position
	var footprint: float = DISTRICT_NAV_SIZE if is_district(b.key) else b.footprint
	clear_ruins(b.key, at)
	open_navigation(at, footprint)
	logistics.dirty = true
	_notify_traffic()
	streets_changed()
	economy.recalculate()
	if not quiet:
		hud.notice("%s demolished: %s back." % [b.def.name, hud.cost_text(back)])
	return ""

## The ground under a removed building is walkable again.
func open_navigation(at: Vector3, footprint: float) -> void:
	if nav_n == 0:
		return
	var half := float(map.mapSize) * 0.5
	var reach := footprint * 0.62 + 3.0
	var c0 := maxi(0, int((at.x - reach + half) / NAV_STEP))
	var c1 := mini(nav_n - 2, int((at.x + reach + half) / NAV_STEP))
	var r0 := maxi(0, int((at.z - reach + half) / NAV_STEP))
	var r1 := mini(nav_n - 2, int((at.z + reach + half) / NAV_STEP))
	for r in range(r0, r1 + 1):
		for c in range(c0, c1 + 1):
			var x := -half + (c + 0.5) * NAV_STEP
			var z := -half + (r + 0.5) * NAV_STEP
			if Vector2(x - at.x, z - at.z).length() < reach and walkable(x, z):
				nav_open[r * (nav_n - 1) + c] = 1
	land_nav.take(Rect2i(c0, r0, c1 - c0 + 1, r1 - r0 + 1))

## Ground beyond the border on which `owner` may lay a forward air base: nobody's, or an enemy's in war, with two of its own
## fighting units within 45 m and none of an enemy's.
func forward_ground(at: Vector3, owner: int, land_owner: int) -> bool:
	if land_owner >= 0 and not diplomacy.at_war(owner, land_owner):
		return false
	var held := 0
	for u in units:
		if u.dead or u.get("fly", false) or u.get("naval", false) or float(u.get("dmg", 0.0)) <= 0.0 or Vector2(u.node.position.x - at.x, u.node.position.z - at.z).length() > 45.0:
			continue
		if int(u.owner) == owner:
			held += 1
		elif diplomacy.at_war(owner, int(u.owner)):
			return false
	return held >= 2

## Why the hex at `at` cannot carry a district ("" when it can): its shore and its slope.
func hex_ground_problem(at: Vector3, coastal := false) -> String:
	var low := INF
	var high := -INF
	for k in range(6):
		var a := deg_to_rad(30.0 + 60.0 * k)
		var h := height_at(at.x + cos(a) * logistics.radius * 0.8, at.z + sin(a) * logistics.radius * 0.8)
		low = minf(low, h)
		high = maxf(high, h)
	if coastal:
		# Any sea within about a hex and a half, shallows included: the ships
		# are launched into the nearest deep water (update_training).
		if not coast_near(at, logistics.radius * 1.6):
			return "Must be built on the coast"
		if height_at(at.x, at.z) < float(map.seaLevel) + 0.3:
			return "The centre of the hex must be dry land"
	elif low < float(map.seaLevel) + 0.25 or height_at(at.x, at.z) < float(map.seaLevel) + 1.0:
		# Dry ground across the hex is enough: a beach at its edge no longer
		# rules out a whole coastal hex (it used to need 0.8 m everywhere).
		return "Too close to the water"
	if high - low > 6.0:
		return "Hex too steep"
	return ""

func site_problem(key: String, at: Vector3, owner: int) -> String:
	var def: Dictionary = building_defs[key]
	var ladder: String = preload("res://scripts/progression.gd").building_blocked(self, owner, key)
	if ladder != "":
		return ladder   # the era ladder (progression.gd)
	if not preload("res://scripts/national_variants.gd").builds(self, owner, key):
		var industry: String = preload("res://scripts/national_industry.gd").why(self, owner, key)
		return industry if industry != "" else "Not built by %s" % str(map.nations[owner].get("name", "this nation")).split(" · ")[0]
	# height_at() clamps to the map's edge, so a spot beyond it would read as shore: say what is wrong instead.
	var map_edge := float(map.mapSize) * 0.5
	if not (absf(at.x) <= map_edge and absf(at.z) <= map_edge):
		return "That spot is outside the map"
	var footprint := footprint_of(key)
	var half := footprint * 0.5
	var lowest := INF
	var highest := -INF
	for corner in [Vector2(-half, -half), Vector2(half, -half), Vector2(-half, half), Vector2(half, half), Vector2.ZERO]:
		var h := height_at(at.x + corner.x, at.z + corner.y)
		lowest = minf(lowest, h)
		highest = maxf(highest, h)
	var offshore: bool = def.get("water", false)
	# A platform stands on piles over its field: the water must be open under
	# its centre, but its legs may reach the shallows (half the sea fields lie
	# a few metres off a beach and could never be worked when every corner had
	# to be under water).
	if offshore and (height_at(at.x, at.z) >= float(map.seaLevel) - 0.5 or lowest >= float(map.seaLevel) - 0.5):
		return "An offshore platform needs open water"
	if wmd != null and wmd.contaminated(at, ["fallout", "chemical"]):
		return "Contaminated ground: wait for the fallout to decay"
	if not offshore and not is_district(key) and lowest < float(map.seaLevel) + 1.0:
		var sea_field = deposit_near(at, 6.0) if def.get("onDeposit", false) else null
		if sea_field != null and sea_field.get("water", false):
			return "Fish are caught from a Fishing Wharf on the coast nearby" if sea_field.type == "fish" else "A sea field: build an Offshore Rig on it"
		return "Too close to the water"
	if not offshore and not is_district(key) and highest - lowest > 3.5:
		return "Ground too steep"
	if key == "extractor" and logistics.overlaps_intact_link(at, footprint):
		return "A road or railway crosses this site"
	if is_district(key):
		# One district per hex, on land that is not too steep across the hex.
		var hex: Vector2i = logistics.world_hex(at)
		var taken = district_hex.get(hex)
		if taken != null and not taken.dead:
			return "This hex already holds %s" % taken.def.name
		# A road runs through the middle of a hex: a building there would stand
		# on it, and the traffic would run into it. A town hall is where roads
		# lead, so it may.
		if def.get("settlement") == null and logistics.road_through(hex):
			return "A road or railway runs through this hex: build beside it"
		var ground := hex_ground_problem(at, def.get("coastal", false))
		if ground != "":
			return ground
	var in_district := false
	for b in ([] if is_district(key) else buildings):   # (a district has its hex: that no other stands there is known)
		if b.dead:
			continue
		var gap := Vector2(b.root.position.x - at.x, b.root.position.z - at.z).length()
		if gap < (footprint + b.footprint) * 0.55:
			return "Too close to %s" % b.def.name
		# (A town's buildRadius no longer makes the land round it buildable: that
		# let a player build on unclaimed hexes and so take them for nothing.
		# Land comes from the town's people, purchase, or conquest.)
	# Land you hold is land you may build on, anywhere in it (territory.gd, hex
	# by hex, sea hexes off your coast included); another nation's land is not.
	var land_owner: int = territory.owner_at(at) if territory != null else -1
	# An offshore platform may stand anywhere in the nation's economic zone, not
	# only in its narrow territorial waters (territory.zone_owner).
	if def.get("water", false) and land_owner < 0 and territory != null:
		land_owner = territory.zone_owner(at)
	if land_owner == owner or (key == "forwardBase" and forward_ground(at, owner, land_owner)):
		in_district = true
	elif key == "forwardBase":
		return "Bring ground forces here first" if land_owner < 0 or diplomacy.at_war(owner, land_owner) else "Inside %s's land" % diplomacy.name_of(land_owner)
	elif land_owner < 0 and def.get("coastal", false) and not def.get("water", false) and def.get("settlement") == null:
		# A harbour is built where you are sovereign: unclaimed coast is not yours to build on.
		return "Outside your territory"   # (buy the coast first: Buy land at a town hall)
	elif land_owner >= 0 and land_owner != owner:
		return "Inside %s's %s" % ["your" if land_owner == 0 else diplomacy.name_of(land_owner), "waters" if def.get("water", false) else "land"]
	if def.get("unique", false) and buildings.any(func(b): return b.owner == owner and b.key == key and not b.dead):
		return "Only one %s per nation" % def.name
	if def.get("settlement") != null:
		# A new settlement stands apart from every other one and outside rivals' land.
		for b in buildings:
			if b.dead or b.def.get("settlement") == null:
				continue
			var gap := Vector2(b.root.position.x - at.x, b.root.position.z - at.z).length()
			if gap < 70.0:
				return "Too close to %s" % b.def.name
			if b.owner != owner and gap < float(b.def.get("buildRadius", 0)) + 20.0:
				return "Inside a rival's land"
	elif not in_district:
		return "Outside your territory"
	if def.get("onDeposit", false):
		var dep = deposit_near(at, 6.0)
		if dep == null or dep.extractor != null:
			return "Build on a free resource deposit"
		var kinds = def.get("depositTypes")
		if kinds != null and not dep.type in kinds:
			if dep.type == "fish":
				return "Fish are caught from a Fishing Wharf on the coast nearby"
			var wanted: String = " or ".join(PackedStringArray(kinds.map(func(k): return map.depositTypes[k].name)))
			return "Needs %s %s" % ["an" if wanted.left(1).to_lower() in ["a", "e", "i", "o", "u"] else "a", wanted]
		if kinds == null and dep.get("water", false):
			return "Offshore deposits need an Offshore Rig"
	for u in units:
		if not u.dead and Vector2(u.node.position.x - at.x, u.node.position.z - at.z).length() < footprint * 0.45:
			return "Units in the way"
	return ""

## Harbours (shipyard, port, wharf) may go on unclaimed coast up to three hexes
## from `owner`'s land: a starting capital often lies inland, and the hex a
## building stands on becomes its owner's (territory.gd). Without this the
## player could not build a shipyard, and so no warships, without first buying
## a strip of land down to the sea.
## Sea (at least half a metre deep, not a lake) within `reach` of `at`.
func coast_near(at: Vector3, reach: float) -> bool:
	for r: float in [reach * 0.5, reach * 0.8, reach]:
		for i in range(16):
			var a := i * TAU / 16.0
			var p := at + Vector3(cos(a), 0, sin(a)) * r
			if is_water(p, -0.5) and not lake_at(p):
				return true
	return false

func lake_at(p: Vector3) -> bool:
	var c := clampi(int(roundf((p.x - grid_origin.x) / grid_step)), 0, grid_size - 1)
	var r := clampi(int(roundf((p.z - grid_origin.y) / grid_step)), 0, grid_size - 1)
	return lake_mask.size() > 0 and lake_mask[r * grid_size + c] == 1

func update_placement(mouse := Vector2.INF) -> void:
	if placing == "" or ghost == null:
		return
	if mouse == Vector2.INF: mouse = get_viewport().get_mouse_position()
	if place_anchor != Vector2.INF:
		turn_placement(mouse)  # the site is chosen: the mouse now turns the building
		return
	var point = ground_point(mouse)
	if building_defs[placing].get("water", false):
		point = Plane(Vector3.UP, float(map.seaLevel)).intersects_ray(camera.project_ray_origin(mouse), camera.project_ray_normal(mouse))
	if point == null:
		return
	var at := snap_to_hex(point) if is_district(placing) else Vector3(snappedf(point.x, 2.0), 0, snappedf(point.z, 2.0))
	if building_defs[placing].get("onDeposit", false):
		var dep = preload("res://scripts/resource_picking.gd").marker_at(self, mouse)
		if dep == null: dep = deposit_near(at, 10.0)
		if dep != null:
			at = Vector3(dep.pos.x, 0, dep.pos.z)
	at.y = height_at(at.x, at.z)
	if building_defs[placing].get("water", false): at.y = float(map.seaLevel) + 0.5
	ghost.position = at
	construction.lay_ghost(ghost, place_turn)
	var problem := placement_problem(placing, at)
	var tint_key: String = problem + ("|replace:" + str(replace_target.key) if replace_target != null else "")
	if tint_key != ghost_ok:
		ghost_ok = tint_key
		set_ghost_colour((Construction.SWAP if replace_target != null else Construction.GOOD) if problem == "" else Construction.BAD)
		if replace_target != null:
			hud.notice("This replaces your %s (half of its cost comes back)." % replace_target.def.name)

## While the button is held on a site the building faces the mouse, in sixths of a circle (its hex has six sides).
func turn_placement(mouse: Vector2) -> void:
	if mouse.distance_to(place_anchor) < 14.0:
		return
	var point = ground_point(mouse)
	if point == null or Vector2(point.x - ghost.position.x, point.z - ghost.position.z).length() < 2.0:
		return
	place_turn = posmod(roundi(atan2(point.x - ghost.position.x, point.z - ghost.position.z) / (TAU / 6.0)), 6)
	construction.lay_ghost(ghost, place_turn)

func _missing_with_credits(cost: Dictionary, old, timber_money := 0.0) -> String:
	var credits := {"money": timber_money}
	if old != null and not old.get("dead", true) and int(old.get("owner", -1)) == 0:
		var share := 0.5 if old.get("built", false) else 0.85
		var old_cost: Dictionary = old.get("def", {}).get("cost", {})
		for r in old_cost:
			credits[r] = float(credits.get(r, 0.0)) + floorf(float(old_cost[r]) * share)
		var receipts: Array = old.get("queue_costs", [])
		for i in range(old.get("queue", []).size()):
			var receipt = receipts[i] if i < receipts.size() else null
			if receipt is Dictionary:
				for r in receipt:
					credits[r] = float(credits.get(r, 0.0)) + float(receipt[r])
	var parts := PackedStringArray()
	for r in cost:
		var need := float(cost[r])
		var have := float(economy.res.get(r, 0.0)) + float(credits.get(r, 0.0))
		if have + 0.001 < need:
			parts.append("%s (%d/%d)" % [r, int(floorf(have)), int(ceilf(need))])
	return ", ".join(parts)

func confirm_placement(keep: bool) -> void:
	var at := ghost.position
	var problem := placement_problem(placing, at)
	if problem != "":
		hud.notice(problem)
		return
	var key := placing
	var turn := place_turn
	var old = replace_target
	replace_target = null
	var found := SiteClearing.conflicts(self, key, at)
	var timber_gain := float(found.trees.size()) * SiteClearing.TIMBER
	var lacking := _missing_with_credits(building_defs[key].cost, old, timber_gain) if not GreatWorks.is_work(key) else ("money" if works.has(0) < float(building_defs[key].cost.money) else "")   # (a great work is paid out of its fund first)
	if lacking != "":
		hud.notice("Not enough %s" % lacking)
		return
	# Trees or a natural resource on the site: the player decides first (site_clearing.gd).
	if not (found.trees.is_empty() and found.deposits.is_empty()):
		SiteClearing.ask(self, key, at, found, func():
			var cur_problem := placement_problem(key, at)
			replace_target = null
			if cur_problem != "":
				hud.notice(cur_problem)
				return
			if old != null and not old.dead:
				demolish(old)
			build_site(key, at, turn))
		cancel_placement()
		return
	if old != null and not old.dead:
		demolish(old)
	if build_site(key, at, turn) and (not keep or not economy.can_afford(building_defs[key].cost)):
		cancel_placement()

## Pays for and lays out the player's building `key` at `at`, and sends a worker.
func build_site(key: String, at: Vector3, turn := 0) -> bool:
	var def: Dictionary = building_defs[key]
	if not (works._pay(0, float(def.cost.money)) if GreatWorks.is_work(key) else economy.pay(def.cost)):
		hud.notice("Not enough %s" % economy.missing(def.cost))
		return false
	var site := place_building(key, at, 0, false, turn)
	if GreatWorks.is_work(key): works.begun(site, float(def.cost.money))
	audio.scene_mix.cue("start","Selection")
	close_navigation(site.root.position, DISTRICT_NAV_SIZE if is_district(key) else site.footprint)
	streets_changed()
	if not GreatWorks.is_work(key): call_worker(site)
	return true

func select_building(b) -> void:
	if b != null and not is_same(b,selected_building) and b.owner == 0:
		audio.scene_mix.cue("site","Selection")
	selected_building = b
	hud.show_building(b)
	if b == null:
		selection_marker.visible = false
		return
	var torus: TorusMesh = selection_marker.mesh
	torus.inner_radius = b.footprint * 0.72
	torus.outer_radius = torus.inner_radius + 0.25
	selection_marker.position = b.root.position + Vector3.UP * 0.3
	selection_marker.visible = true

func building_under(screen: Vector2):
	var mesh_hit = Picking.pick_building(camera, buildings, screen)
	if mesh_hit != null:
		return mesh_hit
	var best = null
	var best_d := INF
	for b in buildings:
		if b.dead:
			continue
		var centre: Vector3 = b.root.position + Vector3.UP * 2.0
		if camera.is_position_behind(centre):
			continue
		var edge := camera.unproject_position(centre + camera.global_basis.x * b.footprint * 0.5)
		var mid := camera.unproject_position(centre)
		var d := mid.distance_to(screen)
		if d < mid.distance_to(edge) and d < best_d:
			best_d = d
			best = b
	return best

# Fast-time check: place a farm and a barracks, let workers build them,
# train a soldier, and confirm the treasury and food moved as expected.
func economy_test(capture: bool) -> void:
	var money_before: float = economy.res.money
	var hq_pos: Vector3 = buildings[0].root.position
	var spots := [hq_pos + Vector3(-34, 0, 20), hq_pos + Vector3(-34, 0, -8), hq_pos + Vector3(-14, 0, 34), hq_pos + Vector3(14, 0, 36), hq_pos + Vector3(40, 0, 30)]
	var placed := []
	for key in ["farm", "barracks", "housing"]:
		for spot in spots:
			var at: Vector3 = snap_to_hex(spot)
			if placement_problem(key, at) == "":
				placing = key
				ghost = Node3D.new()
				add_child(ghost)
				ghost.position = at
				confirm_placement(false)
				placed.append(key)
				break
	print("Placed: %s, money %.0f -> %.0f" % [placed, money_before, economy.res.money])
	if not placed.has("barracks"):
		print("ECONOMY_TEST FAIL: could not place a barracks")
		get_tree().quit(1)
		return
	cam_focus = hq_pos + Vector3(-18, 0, 24)
	cam_dist = 70.0
	cam_dist_target = 70.0
	cam_pitch = 0.7
	Engine.time_scale = 1.0 if capture else 6.0
	var trained := false
	var elapsed := 0.0
	var shot := 0
	while elapsed < (60.0 if capture else 120.0):
		await get_tree().process_frame
		elapsed += get_process_delta_time()
		var barracks = null
		for b in buildings:
			if b.key == "barracks" and b.owner == 0 and not b.built:
				barracks = b
			if b.key == "barracks" and b.owner == 0 and b.built and b.queue.is_empty() and not trained and b.get("asked", false) == false:
				b.asked = true
				queue_unit(b, "soldier")
				trained = true
		if capture and (shot == 0 and elapsed > 6.0 or shot == 1 and elapsed > 22.0 or shot == 2 and elapsed > 50.0):
			if shot == 1:
				select_building(buildings.filter(func(b): return b.key == "barracks" and b.owner == 0 and b.built)[0])
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("res://build/economy-%d.png" % shot)
			shot += 1
		if not capture and trained and buildings.all(func(b): return b.built or b.owner != 0) and buildings.all(func(b): return b.queue.is_empty()):
			break
	Engine.time_scale = 1.0
	var all_built := buildings.all(func(b): return b.built or b.owner != 0)
	var soldiers := units.filter(func(u): return u.owner == 0 and u.key == "soldier" and not u.dead).size()
	print("Built all: %s, soldiers now %d, money %.0f, food %.0f (%+.2f/s), iron %.0f, army %d/%d" % [all_built, soldiers, economy.res.money, economy.res.food, economy.rates.food, economy.res.iron, economy.pop_used, economy.pop_cap])
	var ok := all_built and trained
	print("ECONOMY_TEST %s" % ("PASS" if ok else "FAIL"))
	get_tree().quit(0 if ok else 1)

# Fast-time check of the AI on hard: it must build, train, go to war over a cause and
# send an attack at the player's base; then every rival capital falls and the
# game must report victory.
func ai_test(capture: bool) -> void:
	start_match("hard")   # with everything a real match has
	Engine.time_scale = 1.0 if capture else 3.0
	var struck := -INF
	var home: Vector3 = buildings[0].root.position
	var most_buildings := 0
	var most_units := 0
	var reached := false
	var elapsed := 0.0
	var shot := 0
	while elapsed < (70.0 if capture else 600.0):   # (an operation and an ultimatum take their three minutes each, whatever the pace)
		await get_tree().process_frame
		elapsed += get_process_delta_time()
		if elapsed > struck + 60.0:   # no rival goes to war for nothing (disputes.gd): you strike across every border, again and again
			struck = elapsed
			for n in ai.nations: disputes.note(0, n.id, "strike")
		for n in ai.nations:
			most_buildings = maxi(most_buildings, buildings.filter(func(b): return b.owner == n.id and not b.dead).size())
			most_units = maxi(most_units, units.filter(func(u): return u.owner == n.id and not u.dead).size())
		for u in units:
			if u.owner > 0 and not u.dead and u.node.position.distance_to(home) < 90.0:
				reached = true
		if capture:
			var rival = ai.hq(1)
			if rival != null and (shot == 0 and elapsed > 30.0):
				cam_focus = rival.root.position
				cam_dist = 110.0
				cam_dist_target = 110.0
				cam_pitch = 0.8
			if shot == 0 and elapsed > 34.0 or shot == 1 and elapsed > 66.0:
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png("res://build/ai-%d.png" % shot)
				shot += 1
				cam_focus = home + Vector3(0, 0, 20)
		if reached and most_buildings >= 5 and not capture and ai.nations.any(func(n): return diplomacy.at_war(0, n.id)):   # (an operation alone may reach you too: military_operations.gd)
			break
	var wars: int = ai.nations.filter(func(n): return diplomacy.at_war(0, n.id)).size()
	var ai_links: int = logistics.edges.values().filter(func(e): return e.owner > 0).size()
	var ai_villages: int = buildings.filter(func(b): return b.owner > 0 and b.key == "villageCenter").size()
	print("AI: most buildings %d, most units %d, nations at war %d, reached your base %s, villages %d, road links %d" % [most_buildings, most_units, wars, reached, ai_villages, ai_links])
	for round in 40:   # a government goes on from its next city (regions.gd), until it has none
		var seats := buildings.filter(func(b): return b.owner > 0 and b.key == "hq" and not b.dead)
		if seats.is_empty(): break
		for b in seats: destroy_building(b)
	Engine.time_scale = 1.0
	print("After rival capitals fall: game_over=%s" % game_over)
	var ok: bool = most_buildings >= 5 and most_units >= 3 and wars > 0 and reached and game_over == "victory"
	print("AI_TEST %s" % ("PASS" if ok else "FAIL"))
	if not capture:
		get_tree().quit(0 if ok else 1)
	else:
		await get_tree().create_timer(2.0).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://build/ai-2.png")
		get_tree().quit()

# ---------------------------------------------------------------- aircraft and ships

# Ships sail straight for their goal over open water and turn along the coast
# when land is ahead; aircraft fly straight at their altitude. Jets cannot
# hover: when they have nothing to do they circle, and they make strafing
# passes rather than stopping over a target.
func move_craft(unit: Dictionary, delta: float) -> void:
	if unit.get("unload_go") != null or unit.get("pickup_go") != null:
		unit.enemy = null
		unit.attack_move = false
	if unit.get("fly", false) and AirOperations.update(self, unit, delta):
		return
	var node: Node3D = unit.node
	var pos := node.position
	var goal = unit.target
	var fixed: bool = unit.key in FIXED_WING
	var servicing: bool = unit.get("air_state", "ready") != "ready"
	if servicing:
		goal = AirOperations.goal(self, unit)
	elif unit.enemy != null and (unit.target == null or unit.attack_move):
		var gap := flat_distance(unit, unit.enemy)
		# A carrier stands off at its air wing's reach and lets its aircraft strike (war_tools.standoff).
		var reach: float = WarTools.standoff(self, unit) if unit.key == "carrier" else reach_of(unit, unit.enemy) * 0.8
		goal = unit.enemy.node.position if (gap > reach or fixed) else null
		# (the room a pass needs goes with how wide it turns: a jet's circle is several times a drone's)
		var wide: float = clampf(float(unit.get("air_speed", unit.speed)) / float(Flight.class_of(unit, true)[0]) / 14.0, 1.0, 2.0) if fixed else 1.0
		if fixed and unit.get("egress") == null and gap < 45.0 * wide:
			var approach: Vector3 = unit.enemy.node.position - pos
			if absf(angle_difference(unit.heading, atan2(approach.x, approach.z))) > 1.0:
				# A close target behind the wing needs a new approach, not an endless tight orbit.
				# Another aircraft does not wait for that: a long run-out only loses it.
				var run_out: float = 25.0 if unit.enemy.get("fly", false) else maxf(80.0, 60.0 * wide)
				unit.egress = pos + Basis(Vector3.UP, unit.heading) * Vector3.BACK * run_out
	if unit.get("naval",false) and goal != null:
		sea_lanes()
		naval_navigation.move(unit,goal,delta)   # (a ship under way is steered there; nothing below sees one)
		if unit.dust:
			unit.dust.emitting = unit.moving
		return
	if fixed and not servicing and unit.get("egress") != null:
		# The run-out point is done with when reached (on the map: the height
		# of the ground below does not count), when it has slipped behind the
		# wing, or after 8 s: a fast jet can otherwise circle it for ever,
		# its turn wider than the point it is trying to reach.
		if not is_same(unit.get("egress_of"), unit.egress):
			unit.egress_of = unit.egress
			unit.egress_since = game_time
		var out: Vector3 = unit.egress - node.position
		var flat_out := Vector2(out.x, out.z).length()
		var passed: bool = flat_out < maxf(40.0, float(unit.get("air_speed", 0.0)) * 1.5) and absf(angle_difference(unit.heading, atan2(out.x, out.z))) > 1.6
		if flat_out < 12.0 or passed or game_time - float(unit.egress_since) > 8.0:
			unit.egress = null
		else:
			goal = unit.egress
	var in_formation: bool = goal == null and fixed and not servicing and unit.get("slot_goal") != null
	if in_formation:
		goal = unit.slot_goal   # a wingman holding its slot off its fighter's wing (future_weapons.follow)
	var holding: bool = goal == null and fixed
	if holding:
		if unit.has("load"):
			goal = Flight.holding_point(unit, unit.orbit)
		else:
			var t: float = game_time * 0.35 + unit.phase   # game time: the circle pauses and speeds up with the game
			goal = unit.orbit + Vector3(cos(t), 0, sin(t)) * 30.0
	if goal == null and unit.get("fly", false) and unit.enemy != null and not servicing:
		# In reach of its target: it slides round it with its nose on it (flight.gd), it does not hang still.
		pos += Flight.strafe(self, unit, unit.enemy.node.position, unit.range * 0.8, delta)
		Flight.attitude(unit, false, delta)
		unit.moving = true
		place_on_ground(unit, pos)
		return
	if goal == null:
		if unit.get("naval", false) and float(unit.get("sailing_speed", 0.0)) > 0.05:
			sea_glide(unit, delta)
			return
		unit.moving = false
		if unit.dust:
			unit.dust.emitting = false
		if unit.get("fly", false) and not fixed:
			pos += Flight.coast(unit, delta)   # it slows to a hover; it does not stop dead
			Flight.attitude(unit, false, delta)
		place_on_ground(unit, pos)
		return
	var to: Vector3 = goal - pos
	to.y = 0
	if in_formation and to.length() < 6.0:
		to = Basis(Vector3.UP, unit.heading) * Vector3.BACK * 10.0   # on its slot: hold the heading
	if to.length() < (6.0 if fixed else 1.0) and not in_formation and not holding:   # (a slot is held, not flown through)
		if not fixed:
			unit.target = null
			unit.attack_move = false
			unit.moving = false
			if unit.dust:
				unit.dust.emitting = false
		else:
			unit.orbit = goal if unit.target != null else unit.orbit
			unit.target = null
			# Fly through the waypoint and turn back for another pass; never hover.
			to = Basis(Vector3.UP, unit.heading)*Vector3.BACK*80.0
			unit.egress = pos+to
		if not fixed:
			place_on_ground(unit, pos)
			return
	var want := atan2(to.x, to.z)
	if unit.fly:
		# It banks into the turn and holds the turn rate its class can sustain (flight.gd). A helicopter near its
		# mark keeps the heading it has: it slides on to the spot rather than spinning to face it.
		if fixed:
			unit.heading = Flight.turn(unit, Flight.evade(unit, want if in_formation else Flight.steer(unit, to, want), delta), true, delta)
		elif to.length() > 2.5:
			unit.heading = Flight.turn(unit, want, false, delta)
		else:
			unit.yaw_rate = move_toward(float(unit.get("yaw_rate", 0.0)), 0.0, 5.0 * delta)
	else:
		unit.heading = lerp_angle(unit.heading, want, minf(1.0, delta * 0.9))
	var speed: float = Flight.throttle(self, unit, to.length(), holding, delta) if fixed else unit.speed * (1.0 if unit.fly else 0.8)
	var step := Basis(Vector3.UP, unit.heading) * Vector3.BACK * minf(to.length() + (20.0 if fixed else 0.0), speed * delta)
	if unit.fly and not fixed:
		step = Flight.hover_step(unit, to, delta)   # a helicopter carries momentum: it eases away and flares to a stop
	var next := pos + step
	if unit.fly:
		Flight.attitude(unit, fixed, delta)
		if fixed:
			Flight.attack_run(unit, delta)
	else:
		unit.bank = 0.0
	unit.moving = true
	if unit.dust:
		unit.dust.emitting = true
	place_on_ground(unit, next)

## A ship with no more orders loses her way slowly, as long as there is deep water ahead of her.
func sea_glide(unit: Dictionary, delta: float) -> void:
	var way: float = float(unit.sailing_speed)
	var hull: float = maxf(float(unit.get("length", 12.0)), 4.0)
	way = maxf(0.0, way - (0.12 * way + 0.25 + 1.6 / hull) * delta)
	var ahead := Vector3(sin(unit.heading), 0, cos(unit.heading))
	var next: Vector3 = unit.node.position + ahead * way * delta
	unit.moving = way > 0.05 and is_water(next + ahead * maxf(3.0, hull * 0.45))
	unit.sailing_speed = way if unit.moving else 0.0
	unit.yaw_rate = move_toward(float(unit.get("yaw_rate", 0.0)), 0.0, 0.4 * delta)
	if unit.dust:
		unit.dust.emitting = unit.moving
	place_on_ground(unit, next if unit.moving else unit.node.position)

## Aircraft, a ship and a gunboat duel over the coast: checks ships never leave
## the water, aircraft keep their altitude, and the damage table lets
## aircraft be hit only by weapons that can reach them.
func air_sea_test(capture: bool) -> void:
	# Synthetic combat fixture: provide consumables so shortages are not
	# mistaken for a movement or targeting regression.
	economy.grant_test_resources()
	for n in ai.nations: n.money = 1000000.0
	var sea = water_near(start, 320)
	if sea == null:
		print("AIR_SEA_TEST FAIL: no water near the capital")
		get_tree().quit(1)
		return
	var destroyer := spawn_unit("destroyer", sea, 0)
	var heli := spawn_unit("helicopter", start + Vector3(0, 0, 20), 0)
	var jet := spawn_unit("jet", start + Vector3(10, 0, 30), 0)
	var enemy_sea = water_near(sea + (sea - start).normalized() * 70.0, 200)
	var gunboat := spawn_unit("gunboat", enemy_sea if enemy_sea != null else sea + Vector3(40, 0, 0), 1)
	var tank := spawn_unit("tank", start + Vector3(-30, 0, 40), 1)
	if ai and not ai.nations.is_empty():
		diplomacy.declare_war(0, 1)
	var rifle_on_heli := effectiveness(units.filter(func(u): return u.key == "soldier")[0], heli) if units.any(func(u): return u.key == "soldier") else 0.0
	var tank_on_heli := effectiveness(tank, heli)
	order_move([destroyer], gunboat.node.position, true)
	order_move([heli], tank.node.position, true)
	order_move([jet], tank.node.position, true)
	cam_focus = sea
	cam_dist = 80.0
	cam_dist_target = 80.0
	cam_pitch = 0.7
	var worst_ship_ground := -INF
	var lowest_heli := INF
	var elapsed := 0.0
	var shot := 0
	while elapsed < 60.0:
		await get_tree().process_frame
		elapsed += get_process_delta_time()
		if not destroyer.dead:
			worst_ship_ground = maxf(worst_ship_ground, height_at(destroyer.node.position.x, destroyer.node.position.z))
		if not heli.dead:
			lowest_heli = minf(lowest_heli, heli.node.position.y - maxf(height_at(heli.node.position.x, heli.node.position.z), 0.0))
		if capture:
			cam_focus = cam_focus.lerp(destroyer.node.position if shot < 1 else heli.node.position, 0.05)
			if shot == 0 and elapsed > 9.0 or shot == 1 and elapsed > 18.0:
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png("res://build/air-sea-%d.png" % shot)
				shot += 1
		if gunboat.dead and tank.dead and not capture:
			break
	print("ship stayed at sea %s (highest ground under it %.1f m), helicopter never below %.1f m, rifles vs aircraft x%.2f, tanks vs aircraft x%.2f, gunboat sunk %s, tank destroyed %s" % [worst_ship_ground < 0.0, worst_ship_ground, lowest_heli, rifle_on_heli, tank_on_heli, gunboat.dead, tank.dead])
	var ok: bool = worst_ship_ground < 0.0 and lowest_heli > 8.0 and tank_on_heli <= 0.01 and gunboat.dead and tank.dead
	print("AIR_SEA_TEST %s" % ("PASS" if ok else "FAIL"))
	get_tree().quit(0 if ok else 1)

# ---------------------------------------------------------------- combat

## Nations at war fight (diplomacy.gd decides who is at war with whom).
func hostile(a: int, b: int) -> bool:
	if a == b:
		return false
	if engagement != null and engagement.active(a,b):
		return true
	if ai == null or ai.nations.is_empty():
		return true  # sandbox scenes without AI: every other owner is an enemy
	return diplomacy.at_war(a, b)

# Ground distance; altitude does not count against weapon range.
func flat_distance(a: Dictionary, b: Dictionary) -> float:
	return Vector2(b.node.position.x - a.node.position.x, b.node.position.z - a.node.position.z).length()

# Distance to what can be hit: a building's walls, not its centre.
func gap_to(unit: Dictionary, target: Dictionary) -> float:
	var d := Vector2(target.node.position.x - unit.node.position.x, target.node.position.z - unit.node.position.z).length()
	return d - (target.footprint * 0.45 if target.get("is_building", false) else 0.0)

## What kind of target this is, for the damage table (entities.js targetClass).
var _eff_simple := {}
const _SPECIAL_EFF_KEYS := ["interceptorDrone", "raptor", "harop", "laserAD", "seaDrone", "missileBoat"]

func target_class(t: Dictionary) -> String:
	if t.get("fly", false):
		return "air" if airborne(t) else "light"  # an aircraft on the ground is a vehicle
	var cached = t.get("_tclass")
	if cached != null:
		return cached
	var tc := "light"
	if t.get("is_building", false):
		tc = "building"
	elif t.get("naval", false):
		tc = "naval"
	elif t.key in infantry_keys:
		tc = "infantry"
	elif t.key in armor_keys or AdditionalFactions.base(t.key) in armor_keys:
		tc = "armor"
	t["_tclass"] = tc
	return tc

## Air defence (SAM sites, mobile SAMs, anti-aircraft vehicles) engages only
## aircraft in flight: not ground forces, and not aircraft parked on a base.
const AIR_DEFENCE := ["samSite", "samLauncher", "aaVehicle", "shortRangeSAM", "manpads", "laserAD", "irisT", "abmLauncher", "saudiThaad"]

## An aircraft actually in the air (not parked or rearming on its base).
func airborne(u: Dictionary) -> bool:
	if not u.get("fly", false):
		return false
	if String(u.get("air_state", "")) in ["parked", "rearming", "standby", "field", "rollout", "taxi_in", "taxi_out"]:
		return false
	return u.node.position.y - height_at(u.node.position.x, u.node.position.z) > 1.5

## Damage multiplier of `attacker` against `target` (0 = cannot engage).
func effectiveness(attacker: Dictionary, target: Dictionary) -> float:
	var akey: String = str(attacker.get("key", ""))
	var target_kind: String = target_class(target)
	if target_kind == "air" and target.key == "heavyBomberDrone" and akey in ["soldier", "commando", "machineGunTeam", "scoutTeam"]:
		return 1.0
	var cache_kind := "sub" if target_kind == "naval" and WarTools.is_submarine(target) else target_kind
	# Plain weapon-against-class answers are remembered (attacker key -> target class -> multiplier);
	# special keys never enter the table, and units restricted by the force catalogue skip it.
	var by_kind = _eff_simple.get(akey)
	if by_kind != null and not attacker.get("_fc_restricted", false):
		var known = by_kind.get(cache_kind)
		if known != null:
			return known
	if not ForceCatalog.can_target(self, attacker, target):
		if ForceCatalog.ROLES.has(akey):
			attacker["_fc_restricted"] = true
		return 0.0
	if akey == "interceptorDrone" and not (target.get("fly", false) and target.get("key", "") in ["drone", "loiterer", "shahed", "harop", "akinci", "wingman", "interceptorDrone", "heavyBomberDrone", "carrierDrone"]): return 0.0
	if akey in AIR_DEFENCE and target_kind != "air":
		return 0.0
	# Small arms cannot penetrate heavy armour; dedicated anti-tank infantry can.
	if akey in ["soldier","sniper","commando","worker","medic"] and target_kind in ["armor","air","naval"]:
		return 0.0
	# Sea drones ram ships and harbours; nothing else.
	if akey == "seaDrone" and not (target.get("naval", false) or target.get("is_building", false)):
		return 0.0
	# The Raptor's special mission: suppressing air defences.
	if akey == "raptor" and (target.get("key", "") in AIR_DEFENCE or target.get("key", "") == "abmLauncher"):
		return float(damage_profile.raptor.get(target_kind, 1.0)) * Arsenal.SEAD
	# The Harop hunts radars: air defence takes triple damage.
	if akey == "harop":
		return float(damage_profile.harop.get(target_kind, 0.0)) * FactionArsenal.harop_factor(target)
	# A laser burns small drones out of the sky in a second or two.
	if akey == "laserAD" and target.get("key", "") in Modern.DRONES and target_kind == "air":
		return 6.0
	var profile: Dictionary = damage_profile.get(akey, {})
	var res: float = (0.0 if target.get("fly", false) else 1.0) if profile.is_empty() else float(profile.get(target_kind, 0.0))
	if not (akey in _SPECIAL_EFF_KEYS) and akey != "laserAD" and target_kind != "air" and not attacker.get("_fc_restricted", false):
		if not _eff_simple.has(akey):
			_eff_simple[akey] = {}
		_eff_simple[akey][cache_kind] = res
	return res

## Nearest hostile unit in range; buildings only when no unit is near.
func nearest_enemy(unit: Dictionary, radius: float) -> Variant:
	var best = null
	var best_d := radius
	# An autonomous seeker weighs targets by their value (ai_directorate.gd).
	var seek: bool = directorate != null and directorate.seeks(unit)
	# Ground units scan the buckets around them; aircraft and ships, which are
	# few and range far, still scan everyone.
	var candidates: Array = units
	if perf_opts and not (unit.get("fly", false) or unit.get("naval", false)):
		candidates = []
		var span := ceili(radius / GRID)
		var cx := floori(unit.node.position.x / GRID)
		var cz := floori(unit.node.position.z / GRID)
		for dz in range(-span, span + 1):
			for dx in range(-span, span + 1):
				var bucket = grid.get(Vector2i(cx + dx, cz + dz))
				if bucket != null:
					candidates.append_array(bucket)
		candidates.append_array(air_sea)
	for other in candidates:
		if other.dead or other.owner == unit.owner:
			continue
		var d: float = flat_distance(unit, other)
		# Range is cheap; most nearby buckets still contain targets outside it.
		if d >= radius or not hostile(unit.owner, other.owner) or effectiveness(unit, other) <= 0.01 or (operations != null and operations.barred(unit.owner, other)):
			continue
		if Modern.hidden(self, other, d, radius, unit.owner):
			continue
		var score: float = d / directorate.value_of(other) if seek else d
		if d < radius and score < best_d:
			best_d = score
			best = other
	if best != null:
		return best
	for b in buildings:
		if b.dead or b.owner == unit.owner:
			continue
		var d := gap_to(unit, b)
		if d >= best_d or not hostile(unit.owner, b.owner) or effectiveness(unit, b) <= 0.01 or (operations != null and operations.barred(unit.owner, b)):
			continue
		if d < best_d:
			best_d = d
			best = b
	return best

## Knocked out by an EMP.
func disabled(ent: Dictionary) -> bool:
	return ent.get("disabled_until", 0.0) > game_time

## How far `unit` reaches this target, in metres: a fighter's air-to-air missiles go much farther than what it drops on the
## ground, and a radar on the ground sees no low flyer beyond its horizon (missile_data.gd).
func reach_of(unit: Dictionary, target: Dictionary) -> float:
	if not airborne(target):
		return minf(unit.range, MissileData.SMALL_BOAT) if target.key == "seaDrone" else float(unit.range)
	var seen: float = Arsenal.STEALTH.get(target.key, 1.0)
	if unit.has("air_range"):
		return unit.air_range * seen     # (no seeker locks a stealth aircraft from afar, whatever the pilot was ordered)
	if seen < 1.0:
		return unit.range * seen
	return minf(unit.range, MissileData.horizon()) if unit.key == "samLauncher" and target.key in MissileData.LOW_FLYERS and not MissileData.radar_aloft(self, int(unit.owner), unit.node.position) else float(unit.range)

## A few dozen units look for a target in one step, the rest in the next: a whole army that looked at once, the moment its fight
## ended or its order came, cost 56 ms.
const LOOKS_A_STEP := 16
var _looks := [-1, 0, 0]      # the step, how many more may look in it, how many were sent away

func _may_look() -> bool:
	if _looks[0] != sim_tick:
		_looks = [sim_tick, maxi(LOOKS_A_STEP, ceili(_looks[2] / 4.0)), 0]
	if _looks[1] > 0:
		_looks[1] -= 1
		return true
	_looks[2] += 1
	return false

func update_combat(unit: Dictionary, delta: float) -> void:
	if unit.has("payload_order") or unit.has("patrol") or unit.get("unload_go") != null or unit.get("pickup_go") != null:
		return
	var air_st := String(unit.get("air_state", "ready"))
	if unit.get("fly", false) and (not AirOperations.armed(unit) or not air_st in ["ready", "standby", "field"]):
		return
	if unit.dmg <= 0.0 or disabled(unit):
		return  # workers do not fight; EMP-struck machines are dead weight
	if unit.enemy != null and (not is_instance_valid(unit.enemy.get("node")) or unit.enemy.dead
		or (not unit.has("ground_attack") and not hostile(unit.owner, unit.enemy.owner))):
		Tactics.drop(unit)
	if unit.enemy != null and operations != null and not operations.list.is_empty() and not unit.has("ground_attack") and operations.barred(unit.owner, unit.enemy, unit.get("forced", false)):
		Tactics.drop(unit)   # beyond the limits of an operation (military_operations.gd)
	if unit.enemy != null and towns != null and not towns.truces.is_empty() and towns.calm(unit, unit.enemy):
		Tactics.drop(unit)   # a local ceasefire (towns.gd)
	unit.reload -= delta
	unit.search -= delta
	# Decisions run every six physics ticks (five times a second at 30 Hz);
	# aiming and firing below still run every frame.
	var t_look := clock()
	if unit.enemy != null and thinks(unit) and not Tactics.keep_target(self, unit, delta * THINK_EVERY):
		set_stance(unit)
	# Units on a plain move order ignore the enemy; idle or attack-moving units engage.
	# They look as far as their weapon reaches (artillery outranges its own eyes otherwise).
	if unit.enemy == null and unit.search <= 0.0 and not unit.has("led") and _may_look():
		unit.search = 0.35
		if unit.target == null or unit.attack_move or unit.key in ["aaVehicle", "samLauncher", "shortRangeSAM", "manpads", "laserAD", "irisT"]:
			unit.enemy = Tactics.pick_target(self, unit, maxf(unit.aggro, unit.range * TacticsTerrain.range_mult(self, unit)))
			# An idle unit answers a fight beside it: an enemy fighting its side, out to the
			# distance it would chase one anyway (Tactics.keep_target's leash). Six tanks used
			# to watch from 32 m as invaders shot up the capital's army (gameplay-nations-100).
			if unit.enemy == null and unit.target == null:
				unit.enemy = Tactics.pick_target(self, unit, maxf(unit.aggro, unit.range) * 1.6, unit.owner)
			# A unit that keeps finding nothing looks less often (a late army stands idle by the hundred
			# and every search walks the grid): up to once in 0.9 s, and every search that finds a foe resets it.
			if drills != null and unit.has("fire_mode"):
				unit.enemy = drills.vet(unit, unit.enemy)   # return fire only, or an ambush
			if unit.enemy == null:
				unit.idle_scans = mini(int(unit.get("idle_scans", 0)) + 1, 4)
				unit.search = 0.35 + 0.14 * float(unit.idle_scans)
			else:
				unit.idle_scans = 0
	spent("    choosing targets", t_look)
	if unit.enemy == null or unit.reload > 0.0:
		return
	var enemy: Dictionary = unit.enemy
	if field_command != null and field_command.blinded(unit, enemy):
		unit.reload = 0.3   # nothing to aim at in the smoke
		return
	var d := gap_to(unit, enemy)
	if d > reach_of(unit, enemy) * TacticsTerrain.range_mult(self, unit) * 1.03:
		return  # a unit holding at the edge of range still has its shot (high ground reaches further: tactics_terrain.gd)
	if unit.vehicle and unit.turret != null:
		# The gun only fires once the turret has swung onto the target.
		var gap: Vector3 = enemy.node.position - unit.node.position
		if absf(angle_difference(unit.turret_yaw, atan2(gap.x, gap.z) - unit.heading)) > 0.12:
			return
	elif unit.moving and not (unit.get("fly", false) or unit.get("naval", false)):
		return  # infantry and turretless vehicles stop to shoot; aircraft and ships fire on the move
	var t_shot := clock()
	var fired := fire(unit, enemy)
	spent("    shots", t_shot)
	if fired:
		unit.reload = unit.cooldown * (1.0 - AdditionalPowers.bonus(self, unit.owner, "reload") if AdditionalFactions.base(unit.key) in ["artillery", "mlrs", "himars", "towedHowitzer", "wheeledHowitzer", "mortarTeam", "tos1a", "k9", "heavyRocket"] else 1.0) * randf_range(0.85, 1.15) * (1.0 - economy.depot_reload() if unit.owner == 0 and economy != null else 1.0)   # ammo depots
		if soldiers != null:
			unit.reload *= soldiers.reload_mult(unit)
		if drills != null:
			unit.reload *= drills.reload_mult(unit) * (quarters.reload_mult(unit) if quarters != null else 1.0)
		if unit.has("next_pass"):
			unit.reload = maxf(unit.reload, float(unit.next_pass))
			unit.erase("next_pass")
		unit.last_fire = game_time
		shots_fired += 1
	else:
		unit.reload = 0.25 # retry an unfunded shot without per-frame targeting churn

## The weapon a unit fires, when it is more than a rifle or a gun turret.
const WEAPONS := {"bomber": "bomb", "jet": "missile", "drone": "missile", "helicopter": "rockets", "gunship": "rockets",
	"submarine": "torpedo", "nuclearSub": "torpedo", "artillery": "shell_arc", "mlrs": "rocket_salvo",
	"samLauncher": "sam", "rocketSoldier": "rocket", "stealthFighter": "missile", "manpads": "sam",
	"fpvTeam": "fpv", "coastalDrone": "fpv", "atgmTeam": "atgm", "himars": "guided", "laserAD": "laser", "loiterer": "kamikaze", "seaDrone": "kamikaze",
	"raptor": "missile", "raider": "bomb", "df17": "hgv", "shahedLauncher": "swarm", "shahed": "kamikaze", "irisT": "sam",
	"railgunShip": "railgun", "sixthGen": "missile", "wingman": "missile", "orca": "torpedo",
	"tos1a": "thermobaric", "brahmos": "brahmos", "aegisCruiser": "missile", "akinci": "missile", "harop": "kamikaze", "type45": "sam", "k9": "shell_arc", "superTucano": "missile", "kcr60": "missile", "interceptorDrone": "kamikaze", "heavyRocket": "rocket_salvo", "jf17": "missile", "suicideSquad": "detonate"}

## Fires at `enemy`; false when the weapon cannot be used yet (a bomber that
## is not over its target), so the reload is not spent.
func fire(unit: Dictionary, enemy: Dictionary) -> bool:
	if ForceCatalog.ROLES.has(unit.key) and effectiveness(unit, enemy) <= 0.0: return false
	var store := ""
	if unit.get("fly", false):
		if unit.air_state != "ready":
			return false
		store = AirOperations.choose(self, unit, enemy)
		if store == "":
			return false
		if store == "gun":
			if not _gun_pass(unit, enemy):
				return false
			AirOperations.consume(unit, "gun")
			return true
		if unit.key in FIXED_WING:
			var direction: Vector3 = enemy.node.position-unit.node.position
			# A close-in air-to-air missile is aimed with the helmet and turns off the rail (AIM-9X, Python 5, R-73): almost to the wing tip.
			var cone := 1.4 if store == "air" and direction.length() < 60.0 else 0.65
			if absf(angle_difference(unit.heading,atan2(direction.x,direction.z))) > cone:
				return false
	var weapon: String = Firepower.weapon_of(self, unit.key)   # (who carries what: firepower.gd)
	if unit.key == "gunship" and store in ["ground", "air"]:
		# Guided anti-tank missiles, two at a time: each pair is worth several salvos of rockets, and takes longer to lay.
		var guns: float = unit.dmg
		unit.dmg = guns * 3.0
		var sent := fire_weapon(unit, enemy, "missile")
		unit.dmg = guns
		if sent:
			AirOperations.consume(unit, store)
			unit.next_pass = 2.2
		return sent
	if unit.has("air_weapon") and airborne(enemy):
		weapon = unit.air_weapon   # an anti-aircraft vehicle with missiles (missile_data.fit)
	if weapon != "":
		var fired := fire_weapon(unit, enemy, weapon)
		if fired and unit.get("fly", false) and not unit.dead:
			AirOperations.consume(unit, store)
		return fired
	if not WarCosts.shot(self, unit, ""): return false
	_fire_gun(unit, enemy)
	return true

## A pass with the cannon: an attack helicopter's on men and soft vehicles, a fighter's when its missiles are gone. It hurts less
## than a missile and only from close in.
func _gun_pass(unit: Dictionary, enemy: Dictionary) -> bool:
	var reach := minf(float(unit.range), 15.0 if unit.key in FIXED_WING else 21.0)
	if gap_to(unit, enemy) > reach:
		return false
	if unit.key in FIXED_WING:
		var direction: Vector3 = enemy.node.position - unit.node.position
		if absf(angle_difference(unit.heading, atan2(direction.x, direction.z))) > 0.35:
			return false
	if not WarCosts.shot(self, unit, ""):
		return false
	_fire_gun(unit, enemy, 0.9 if unit.key in FIXED_WING else 1.8)   # (a missile pass is 2.5 times its figure: fire_weapon)
	return true

## Bombs, missiles, rocket salvos, torpedoes and artillery shells: each a
## projectile that is seen to fly and explodes where it lands.
func fire_weapon(unit: Dictionary, enemy: Dictionary, weapon: String) -> bool:
	if weapon == "bomb" and flat_distance(unit, enemy) > 11.0: return false
	if weapon == "torpedo" and not enemy.get("naval", false): return false
	if weapon == "swarm" and units.filter(func(u): return not u.dead and u.key == "shahed" and u.owner == unit.owner).size() >= Arsenal.SWARM_MAX: return false
	if not WarCosts.shot(self, unit, weapon): return false
	var target: Vector3 = enemy.node.position + Vector3.UP * (2.0 if enemy.get("is_building", false) else (0.0 if enemy.get("fly", false) else 0.8))
	var dir := Basis(Vector3.UP, unit.heading) * Vector3.BACK
	var from: Vector3 = unit.node.position + dir * 1.5 + Vector3.UP * (1.6 if not unit.get("fly", false) else -0.8)
	# A gun or launcher on a turret fires where the turret points (update_combat waits for it to come round), from the
	# turret: a howitzer's shell used to leave from the front of the hull, with its flash out there too, whichever way
	# the barrel was laid.
	var turreted: bool = unit.get("turret") != null and unit.vehicle and not unit.get("fly", false) and not unit.get("naval", false) and is_instance_valid(unit.turret)
	var laid := Basis(Vector3.UP, unit.heading + float(unit.get("turret_yaw", 0.0))) * Vector3.BACK if turreted else dir
	var dmg: float = unit.dmg * (2.5 if unit.get("fly",false) else 1.0)
	if wounds != null and enemy.get("is_building", false) and weapon in ["missile", "rocket", "atgm", "fpv", "kamikaze", "guided"]:
		target = wounds.aim(enemy, from)   # a round that flies straight at a building meets its wall
		if quarters != null: target = quarters.wall_aim(unit, enemy, target)   # or the piece of it that was pointed out
	# Guided missiles, rockets and kamikaze drones can be blown up short of an
	# armoured vehicle by its active protection (modern_warfare.gd).
	if weapon in ["missile", "rocket", "atgm", "fpv", "kamikaze"] and Modern.aps_stops(self, enemy):
		var short: Vector3 = target.lerp(from, 0.12)
		if weapon == "kamikaze":
			from = unit.node.position
			kill(unit, true)
			unit.node.visible = false
		effects.projectile("fpv" if weapon == "fpv" else ("rocket" if weapon == "rocket" else "missile"), from, short, func(at): effects.blast("flak", at, 0.5, {"on_ground": false, "crater": false}), 0.0, null, Callable(), {"flight": _flight_of(unit, weapon), "ahead": laid})
		aps_intercepts += 1
		return true
	# An older missile's seeker loses its target now and then (unit_quality.gd).
	var wild: bool = weapon in ["missile", "sam", "atgm"] and astray(unit)
	if wild:
		target += Vector3(randf_range(3.5, 5.0) * (1 if randf() < 0.5 else -1), 0, randf_range(3.5, 5.0) * (1 if randf() < 0.5 else -1))
	var spread := scatter(unit) / (guidance(unit) if weapon in ["missile", "sam", "atgm", "bomb"] else 1.0)
	match weapon:
		"bomb":
			# Only over the target: the bomber lines up and releases a stick.
			var flat := Vector2(target.x - unit.node.position.x, target.z - unit.node.position.z).length()
			if flat > 11.0:
				return false
			for i in range(4):
				var spot := target + dir * (i - 1.5) * 3.2 + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1))
				spot.y = maxf(height_at(spot.x, spot.z), float(map.seaLevel))
				effects.projectile("bomb", unit.node.position + Vector3.DOWN * 1.2 + dir * i * 0.8, spot, func(at): Firepower.detonate(self, unit, "bomb", at, dmg * 0.55), i * 0.18)
		"missile":
			# From under one wing, then the other.
			unit["rail"] = -float(unit.get("rail", -1.0))
			Flight.threaten(enemy, from)
			var rail: Vector3 = from + dir.cross(Vector3.UP) * float(unit.rail) * (1.8 if unit.get("fly", false) else 0.5)
			effects.projectile("missile", rail, target, _strike_air(unit, enemy, "missile", dmg), 0.0, enemy.node if (enemy.get("fly", false) or enemy.vehicle) and not wild else null, Callable(), {"flight": _flight_of(unit, weapon, enemy), "ahead": laid, "flares": enemy if airborne(enemy) and not enemy.key in Modern.DRONES else null})
		"sam":
			Flight.threaten(enemy, unit.node.position)
			effects.projectile("missile", unit.node.position + Vector3.UP * (1.7 if unit.key == "manpads" else 3.0), target, _strike_air(unit, enemy, "sam", dmg), 0.0, null if wild else enemy.node, Callable(), {"flight": _flight_of(unit, weapon), "ahead": target - unit.node.position, "flares": enemy if airborne(enemy) and not enemy.key in Modern.DRONES else null})
		"atgm":
			# Top attack: the missile climbs and dives onto the roof.
			effects.projectile("missile", unit.node.position + Vector3.UP * 1.7 + dir * 0.6, target, func(at): Firepower.detonate(self, unit, "atgm", at, dmg), 0.0, enemy.node if enemy.vehicle and not wild else null, Callable(), {"flight": "atgm"})
		"fpv":
			# A small quadcopter drone flies from the operators to the target; jammers bring most down.
			# If its target dies mid-flight, it searches nearby for another hostile ground target.
			var launch: Vector3 = unit.node.position + Vector3.UP * 2.5
			var fried: bool = Future.covered(self, unit.node.position, unit.owner) or Future.covered(self, target, unit.owner)
			# (a fibre-optic drone has no radio link to jam: national_capabilities.gd)
			if fried or (not unit.get("fibre_optic", false) and (Modern.jammed(self, unit.node.position, unit.owner) or Modern.jammed(self, target, unit.owner)) and randf() < Modern.JAM_FAIL * jam_factor(unit)):
				var lost: Vector3 = launch.lerp(target, randf_range(0.3, 0.8))
				lost.y = height_at(lost.x, lost.z)
				effects.projectile("fpv", launch, lost, func(at): effects.explosion(at, 0.4, true))
				jammed_strikes += 1
				return true
			var attacker_owner: int = int(unit.owner)
			var search_next := func(last_pos: Vector3):
				var best_u = null
				var best_d := 28.0
				for cand in units:
					if not cand.dead and not cand.get("fly", false) and not preload("res://scripts/war_tools.gd").is_submarine(cand) and hostile(attacker_owner, cand.owner):
						var d: float = cand.node.position.distance_to(last_pos)
						if d < best_d:
							best_d = d
							best_u = cand
				return best_u
			effects.projectile("fpv", launch, target, func(at): Firepower.detonate(self, unit, "fpv", at, dmg), 0.0, enemy, search_next)
		"detonate":
			# The squad is the charge: it closes in and blows itself up beside its target.
			var close: Vector3 = unit.node.position - enemy.node.position
			close.y = 0.0
			var at: Vector3 = enemy.node.position + close.limit_length(1.5)
			at.y = maxf(height_at(at.x, at.z), float(map.seaLevel)) + 0.8
			kill(unit, true)
			unit.node.visible = false
			Firepower.detonate(self, unit, "detonate", at, dmg)
		"kamikaze":
			# The drone is the warhead: it dives in and is gone.
			var start: Vector3 = unit.node.position
			if unit.key == "seaDrone":
				target.y = float(map.seaLevel) + 0.3   # it is a boat: it rams at the waterline
			var jammed := Modern.jammed(self, start, unit.owner) or Modern.jammed(self, target, unit.owner)
			kill(unit, true)
			unit.node.visible = false
			if jammed and randf() < Modern.JAM_FAIL * jam_factor(unit):
				var lost: Vector3 = start.lerp(target, randf_range(0.2, 0.7))
				lost.y = maxf(height_at(lost.x, lost.z), float(map.seaLevel))
				effects.projectile("missile", start, lost, func(at): effects.explosion(at, 0.8, true), 0.0, null, Callable(), {"flight": _flight_of(unit, weapon)})
				jammed_strikes += 1
				return true
			effects.projectile("missile", start, target, func(at): Firepower.detonate(self, unit, "kamikaze", at, dmg), 0.0, enemy.node, Callable(), {"flight": _flight_of(unit, weapon)})
		"guided":
			# Two GPS-guided rockets: no scatter, a tall climb and a steep dive.
			var pods: Vector3 = unit.turret.global_position + Vector3.UP * 0.8 if turreted else from + Vector3.UP * 1.8
			for i in range(2):
				effects.projectile("rocket", pods + Basis(Vector3.UP, unit.heading) * Vector3((i - 0.5) * 0.6, 0, 0), target, func(at): Firepower.detonate(self, unit, "guided", at, dmg * 0.5), i * 0.35, null, Callable(), {"flight": "gmlrs", "by": int(unit.owner)})
		"railgun":
			# A Mach 6.5 slug: a flash, a streak and a hit almost at once.
			var muzzle: Vector3 = (unit.turret.global_position if unit.turret != null else unit.node.position) + Vector3.UP * 0.6
			effects.shots.muzzle(Ordnance.GUNS.railgun, muzzle, target - muzzle)
			effects.gun_sound(Ordnance.GUNS.railgun, muzzle)
			effects.shell(muzzle, target, func(at): Firepower.detonate(self, unit, "railgun", at, dmg), {"gun": "railgun", "colour": Color(0.55, 0.78, 1.0)})
		"thermobaric":
			# A ripple of rockets, each a fuel-air blast over a wide area (they land close together: a salvo
			# that scattered its rockets six metres either way left most of a squad standing).
			for i in range(8):
				var spot := target + Vector3(randf_range(-4, 4), 0, randf_range(-4, 4))
				spot.y = maxf(height_at(spot.x, spot.z), float(map.seaLevel))
				effects.projectile("rocket", (unit.turret.global_position + Vector3.UP * 0.8) if turreted else from + Vector3.UP * 1.8, spot, func(at): Firepower.detonate(self, unit, "thermobaric", at, dmg * 0.45), i * 0.14, null, Callable(), {"flight": "tos", "by": int(unit.owner)})
		"brahmos":
			missiles.fly("brahmos", unit.node.position + Vector3.UP * 3.0, enemy.node.position, unit.owner)
		"hgv":
			# A hypersonic glide vehicle: a missile of its own, which air
			# defence may try to intercept (modern_warfare.gd).
			missiles.fly("df17", unit.node.position + Vector3.UP * 3.0, enemy.node.position, unit.owner)
		"swarm":
			if Arsenal.launch_swarm(self, unit, enemy) == 0:
				return false
		"laser":
			# The beam arrives at once and burns for a moment.
			effects.beam(unit.node.position + Vector3.UP * 3.2, target)
			unit["munition"] = "laser"
			damage(enemy, dmg * effectiveness(unit, enemy), unit)
		"rockets":
			var n := 4 if unit.key == "gunship" else 2
			for i in range(n):
				var spot := target + Vector3(randf_range(-1.6, 1.6), 0, randf_range(-1.6, 1.6)) * spread
				if not enemy.get("fly", false):
					spot.y = maxf(height_at(spot.x, spot.z), float(map.seaLevel))
				effects.projectile("rocket", from + Basis(Vector3.UP, unit.heading) * Vector3((i % 2 - 0.5) * 2.0, 0, 0), spot, func(at): Firepower.detonate(self, unit, "rockets", at, dmg * 1.1 / n), i * 0.09, null, Callable(), {"flight": "pod"})
		"rocket":
			effects.projectile("rocket", unit.node.position + Vector3.UP * 1.6 + dir * 0.6, target, func(at): Firepower.detonate(self, unit, "rocket", at, dmg), 0.0, null, Callable(), {"flight": "recoilless" if unit.key == "recoillessTeam" else "rocket"})
		"torpedo":
			if not enemy.get("naval", false):
				return false
			var water: Vector3 = Vector3(from.x, float(map.seaLevel) - 0.3, from.z) + dir * unit.length * 0.4
			var aim := Vector3(target.x, float(map.seaLevel) - 0.3, target.z)
			effects.projectile("torpedo", water, aim, func(at): Firepower.detonate(self, unit, "torpedo", at, dmg))
		"mortar":
			var landing := target + Vector3(randf_range(-1.5, 1.5), 0, randf_range(-1.5, 1.5)) * spread
			landing.y = maxf(height_at(landing.x, landing.z), float(map.seaLevel))
			effects.projectile("shell_arc", unit.node.position + Vector3.UP * 1.1, landing, func(at): Firepower.detonate(self, unit, "mortar", at, dmg), 0.0, null, Callable(), {"flight": "mortar"})
			effects.shots.muzzle({"flash": 1.8}, unit.node.position + Vector3.UP * 1.3, (landing - unit.node.position).normalized() + Vector3.UP * 2.0)
			effects.shots.kick_dust(unit.node.position + Vector3.UP * 0.5, 7, 1.6)
		"shell_arc":
			var landing := target + Vector3(randf_range(-2, 2), 0, randf_range(-2, 2)) * spread
			landing.y = maxf(height_at(landing.x, landing.z), float(map.seaLevel))
			var muzzle: Vector3 = unit.turret.global_position + laid * float(unit.get("muzzle", 4.0)) + Vector3.UP * 0.4 if turreted else from + Vector3.UP * 1.5
			effects.shots.muzzle(Ordnance.GUNS.tank, muzzle, laid + Vector3.UP * 0.8)
			effects.cannon_blast(muzzle, laid + Vector3.UP * 0.8, 1.3)
			Motion.recoil(unit, 1.4)
			unit["gun_kick"] = 1.0
			effects.projectile("shell_arc", muzzle, landing, func(at): Firepower.detonate(self, unit, "shell_arc", at, dmg))
		"rocket_salvo":
			for i in range(6):
				var spot := target + Vector3(randf_range(-4, 4), 0, randf_range(-4, 4)) * spread
				spot.y = maxf(height_at(spot.x, spot.z), float(map.seaLevel))
				effects.projectile("rocket", (unit.turret.global_position + Vector3.UP * 0.8) if turreted else from + Vector3.UP * 1.5, spot, func(at): Firepower.detonate(self, unit, "rocket_salvo", at, dmg * 0.3), i * 0.16, null, Callable(), {"flight": "mlrs", "by": int(unit.owner)})
	return true

## What a missile does when it arrives. Against an aircraft in flight it strikes or it does not (missile_data.connects):
## a strike does more, so that in the long run the two come out even.
func _strike_air(unit: Dictionary, enemy: Dictionary, weapon: String, dmg: float) -> Callable:
	if not airborne(enemy):
		return func(at): Firepower.detonate(self, unit, weapon, at, dmg)
	if randf() < MissileData.connects(enemy):
		var whole := dmg * MissileData.weight(str(enemy.key))
		return func(at): Firepower.detonate(self, unit, weapon, at, whole)
	return func(at): effects.blast("flak", at + Vector3(randf_range(-5, 5), randf_range(2, 6), randf_range(-5, 5)), 0.5, {"on_ground": false, "crater": false})

## How the missile, drone or rocket of `unit` flies (a row of Ordnance.FLIGHTS).
func _flight_of(unit: Dictionary, weapon: String, enemy = null) -> String:
	match weapon:
		"fpv", "atgm", "rocket":
			return weapon
		"sam":
			return "manpads" if unit.key == "manpads" else "sam"
		"kamikaze":
			if unit.key == "seaDrone":
				return "boat"
			return "delta" if unit.key in ["shahed", "harop"] else "dive"
	if unit.get("fly", false):
		return "aam" if enemy != null and airborne(enemy) else "agm"
	return "sam" if enemy != null and airborne(enemy) else ("asm" if unit.get("naval", false) or unit.key == "coastalASM" else "missile")

## An explosion that hurts every hostile unit and building within `radius`
## (full damage near the centre, less toward the edge) and wears down roads.
func blast(shooter: Dictionary, at: Vector3, dmg: float, radius: float, size: float) -> void:
	Firepower.detonate(self, shooter, "", at, dmg, Firepower.plain(radius, size))   # a burst with no munition of its own: plain high explosive

## How widely a unit's shots scatter from its nation's fire control (unit_quality.gd):
## 1 for the shared unit, more for old sights, less for the best.
func scatter(unit: Dictionary) -> float:
	return clampf(2.0 - float(unit.get("accuracy", 1.0)) - Vet.aim(unit) - (directorate.aim(int(unit.owner)) + 0.12 * directorate.industry.strength(int(unit.owner), str(unit.key), "aim") if directorate != null else 0.0), 0.7, 1.6)

## The chance an older guided missile goes astray (60% of its accuracy shortfall, at most 35%).
func astray(unit: Dictionary) -> bool:
	return randf() < clampf((1.0 - (float(unit.get("accuracy", 1.0)) + Vet.aim(unit)) * guidance(unit)) * 0.6, 0.0, 0.35)

## Satellite navigation (space.gd): 1.1 with a constellation, 0.9 when GPS is denied.
func guidance(unit: Dictionary) -> float:
	return (space.nav_factor(int(unit.owner)) if space != null else 1.0) * (directorate.guidance(int(unit.owner)) if directorate != null else 1.0)

## Satellite communications (space.gd): halves the chance jamming downs a drone.
func jam_factor(unit: Dictionary) -> float:
	return (space.jam_factor(int(unit.owner)) if space != null else 1.0) * (directorate.jam_factor(int(unit.owner), str(unit.key)) if directorate != null else 1.0)

func _fire_gun(unit: Dictionary, enemy: Dictionary, power := 1.0) -> void:
	var aim: Vector3 = enemy.node.position + Vector3.UP * (3.0 if enemy.get("is_building", false) else (1.3 if enemy.vehicle else 1.2))
	if enemy.get("is_building", false):
		# Aim at the near wall rather than the middle of the roof.
		var toward: Vector3 = (unit.node.position - enemy.node.position)
		toward.y = 0
		aim += toward.normalized() * enemy.footprint * 0.4
		if wounds != null and enemy.get("built", false):
			aim = wounds.aim(enemy, unit.node.position + Vector3.UP * 1.6)   # the very wall it would meet
			if quarters != null: aim = quarters.wall_aim(unit, enemy, aim)
	var gun: Dictionary = Ordnance.gun_of(unit)   # (its burst, its tracers, its flash and sound: ordnance.gd)
	var colour: Color = Ordnance.tracer_colour(self, int(unit.owner))
	if not unit.vehicle and not unit.get("fly", false) and not unit.get("naval", false):
		_fire_small_arms(unit, enemy, aim, gun, colour)
		return
	var muzzle: Vector3
	if unit.get("fly", false) or (unit.get("naval", false) and unit.turret == null):
		# A door gun or a cannon under the nose; a deck gun with no turret of its own.
		muzzle = unit.node.position + Basis(Vector3.UP, unit.heading) * Vector3.BACK * 2.5 + (Vector3.DOWN * 0.6 if unit.get("fly", false) else Vector3.ZERO)
	else:
		var dir := Basis(Vector3.UP, unit.heading + unit.turret_yaw) * Vector3.BACK
		muzzle = (unit.turret.global_position if unit.turret != null else unit.node.global_position + Vector3.UP * 1.6) + dir * (2.4 if unit.get("naval", false) else float(unit.get("muzzle", 4.2))) + Vector3.UP * 0.4
		Motion.recoil(unit, 1.4 if unit.key in ["tank", "artillery"] else (0.7 if float(gun.kick) >= 0.7 else float(gun.kick)))
		unit["gun_kick"] = 1.0 if float(gun.kick) >= 0.5 else 0.35
	# Long shots and moving targets miss more often; point-blank shots rarely do.
	var miss_chance := 0.12 + 0.3 * clampf(gap_to(unit, enemy) / maxf(unit.range, 1.0), 0.0, 1.0) + (0.15 if enemy.get("moving", false) else 0.0)
	if enemy.get("key", "") == "seaDrone":
		miss_chance += 0.35   # a small, low, fast boat in the waves is hard to hit
	miss_chance = minf(miss_chance * scatter(unit), 0.92)   # a T-62's sights against a K2's
	if unit.get("fly", false) or (unit.get("naval", false) and unit.turret == null):
		miss_chance = 0.0
	var way := aim - muzzle
	way.y = 0.0
	way = way.normalized()
	var high: bool = airborne(enemy)
	var spread: float = gun.get("spread", 0.0)
	var rounds: int = gun.rounds
	var hits: int = gun.hits
	var marks := []
	var landing := []     # the shells of the burst that carry its damage
	for i in range(rounds):
		var carries: bool = (i * hits) / rounds != ((i - 1) * hits) / rounds or i == 0
		var mark: Vector3 = aim + Vector3(randf_range(-spread, spread), randf_range(-spread, spread) * 0.4, randf_range(-spread, spread))
		if randf() < miss_chance:
			# A gun is laid well to the side and less well in range: a miss goes over or falls short.
			mark += way * randf_range(-3.0, 3.0) + Vector3(-way.z, 0, way.x) * randf_range(-1.7, 1.7)
			if high:
				mark += way * randf_range(-3.0, 3.0)   # past an aircraft, not into the ground below it
				mark.y += randf_range(2.5, 4.5) * (1.0 if randf() < 0.5 else -1.0)
			else:
				mark.y = height_at(mark.x, mark.z)
		mark.y = maxf(mark.y, maxf(height_at(mark.x, mark.z), float(map.seaLevel)))
		marks.append(mark)
		if carries:
			landing.append(i)
	var lands: Array = effects.shots.volley(gun, muzzle, marks, colour, "")
	effects.gun_sound(gun, muzzle, str(unit.key))
	for i in range(rounds):
		if i in landing:
			effects.arrive(marks[i], lands[i], func(at: Vector3): shell_hit(unit, at, power / hits, enemy))
		elif not high:
			effects.shots.strike(marks[i], marks[i] - muzzle, surface_of(enemy) if marks[i].distance_to(aim) < 1.5 else "earth", lands[i], 1.3, colour)

## Rifles and machine guns: a burst of bullets, and one throw of the dice for the whole of it.
func _fire_small_arms(unit: Dictionary, enemy: Dictionary, aim: Vector3, gun: Dictionary, colour: Color) -> void:
	var dir := Basis(Vector3.UP, unit.heading) * Vector3.BACK
	var muzzle: Vector3 = unit.node.position + Vector3.UP * 1.45 + dir * 0.75
	if squads != null and unit.has("squad"):
		muzzle = squads.muzzle(unit, muzzle, dir)
	# Accurate close in, poor at the edge of range or at a running man.
	var reach := clampf(gap_to(unit, enemy) / maxf(unit.range, 1.0), 0.0, 1.0)
	var hit: bool = randf() < (0.55 if enemy.vehicle else 0.7) * lerpf(1.1, 0.6, reach) * (0.75 if enemy.get("moving", false) else 1.0) * float(unit.get("accuracy", 1.0)) * (soldiers.aim_mult(unit) if soldiers != null else 1.0)
	if soldiers != null:
		soldiers.shot_at(unit, enemy)   # hit or miss, it keeps heads down
	var end: Vector3 = aim + Vector3(randf_range(-0.3, 0.3), randf_range(-0.3, 0.3), randf_range(-0.3, 0.3))
	var way := aim - muzzle
	way.y = 0.0
	way = way.normalized()
	var marks := []
	for i in range(int(gun.rounds)):
		if hit and (i == 0 or randf() < 0.45):
			marks.append(end + Vector3(randf_range(-0.25, 0.25), randf_range(-0.3, 0.3), randf_range(-0.25, 0.25)) * minf(i, 1.0))
		else:
			# The others go past him and into the ground behind, or kick up the earth at his feet.
			var past: Vector3 = enemy.node.position + way * randf_range(-1.5, 7.0) + Vector3(-way.z, 0, way.x) * randf_range(-1.6, 1.6)
			past.y = maxf(height_at(past.x, past.z), float(map.seaLevel))
			if airborne(enemy):
				past.y = enemy.node.position.y + randf_range(-2.0, 2.0)
			marks.append(past)
	var lands: Array = effects.shots.volley(gun, muzzle, marks, colour, "")
	effects.gun_sound(gun, muzzle, str(unit.key))
	for i in range(marks.size()):
		var on: bool = marks[i].distance_to(end) < 0.7 and hit
		if on or not airborne(enemy):
			effects.shots.strike(marks[i], marks[i] - muzzle, surface_of(enemy) if on else "earth", lands[i], clampf(float(gun.width) / 0.045, 0.8, 1.4), colour)
	if effects.audio:
		effects.audio.play("impact_metal" if hit and surface_of(enemy) == "armour" else "impact", marks[0], -12.0, 0.5)
	if hit:
		unit["munition"] = "bullet"
		unit["hit_at"] = end
		unit["hit_dir"] = end - muzzle
		damage(enemy, unit.dmg * effectiveness(unit, enemy), unit)
		unit.erase("hit_at")
		unit.erase("hit_dir")

## What a bullet finds when it strikes `ent`: "wall", "armour" or "flesh" (gunfire.strike).
func surface_of(ent: Dictionary) -> String:
	if ent.get("is_building", false):
		return "wall"
	return "armour" if ent.get("vehicle", false) or ent.get("naval", false) or ent.get("fly", false) else "flesh"

# A shell explodes where it lands and hurts everything close by.
## `share`: how much of the shot's damage this shell of the burst carries; `foe`: what it was fired at.
func shell_hit(shooter: Dictionary, at: Vector3, share := 1.0, foe = null) -> void:
	var burst: String = Ordnance.gun_of(shooter).get("burst", "shell")
	if burst == "shell" and foe != null and not foe.dead and target_class(foe) == "armor" and shooter.get("round", "") != "he" and is_instance_valid(foe.get("node")) and foe.node.global_position.distance_to(at) < 3.0:
		# A tank fires a solid shot at a tank: it goes in with a flash and a spray of burning metal, not a burst of earth.
		burst = "sabot"
		var from = shooter.get("node")
		if is_instance_valid(from):
			var way: Vector3 = (at - (from as Node3D).global_position).normalized()
			effects.shots.spall(at, way, 1.0)
			if field_command != null and randf() < 0.3 and way.dot(Vector3(sin(foe.heading), 0, cos(foe.heading))) < -0.64:
				effects.shots.ricochet(at, way, Ordnance.tracer_colour(self, int(shooter.owner)))   # off the thick front plate
				if effects.audio:
					effects.audio.play("ricochet", at, -6.0, 1.0)
	Firepower.detonate(self, shooter, "shell", at, float(shooter.dmg) * share, {} if burst == "shell" else Firepower.profile(burst))

func damage(unit: Dictionary, amount: float, source: Dictionary) -> void:
	var t_hit := clock()
	_damage(unit, amount, source)
	spent("    hits", t_hit)

func _damage(unit: Dictionary, amount: float, source: Dictionary) -> void:
	if unit.dead or amount <= 0.0:
		return
	# Striking a nation at peace starts a war with it (not a deniable covert act:
	# Mossad, sabotage, insurgents: faction_powers.gd, additional_powers.gd).
	if ai and source.owner == 0 and unit.owner > 0 and not source.get("covert", false) and not (engagement != null and engagement.active(0,unit.owner)):
		ai.declare_war(unit.owner, true)
	if espionage:
		amount *= espionage.damage_mult(source.owner)  # a dead general blunts an army
	if research:
		amount *= research.damage_mult(source) * research.armor_mult(unit)
	amount *= Modern.jam_mult(self, source)  # a jammed drone flies blind
	amount *= Squads.fire(source)   # a rifle squad short of men
	amount *= Bunker.cover(self, unit, source)  # bunkers shield from ground fire
	if fortifications != null:
		amount *= fortifications.cover(unit, source)  # infantry-dug trenches & dugouts
	amount *= AdditionalFactions.explosive_armor(unit.key, str(source.get("key", "")))
	amount *= Refits.damage_mult(source) * Refits.taken_mult(unit, source)   # kits fitted in service (refits.gd)
	amount *= Vet.damage_mult(source) * Vet.taken_mult(unit)  # veterans (veterancy.gd)
	if source.has("owner"):
		unit.last_by = int(source.owner)   # who struck last (a reactor's ruin is laid at their door: wmd.gd)
	if generals != null:
		amount *= generals.damage_mult(source, unit) * generals.taken_mult(unit)  # the commander of its division
	if staff != null and source.get("fly", false):
		amount *= 1.0 + staff.value(int(source.owner), "airDmg")   # who commands the air force (high_command.gd)
	if directorate != null:
		var ai_mult: float = directorate.damage_mult(source, unit)  # AI: autonomy, the fusion cell, targeting and undersea sensing
		if int(source.get("owner", -1)) == 0 and ai_mult > 1.0: directorate.effects.count("damage", amount * (ai_mult - 1.0))
		amount *= ai_mult
	amount *= WarTools.damage_mult(self, source, unit)  # radars, airborne warning, jamming, submarine hunters
	if unit.get("garrison_building") != null and not source.get("pierce", false):
		amount *= quarters.wall_cover(unit, source) if quarters != null else UrbanGarrison.COVER_MULT   # fortified in a building
	amount *= TacticsTerrain.damage_mult(self, source, unit)   # firing down from the high ground
	if soldiers != null:
		amount *= soldiers.taken_mult(unit, source)   # behind cover, flat on the ground
		if drills != null:
			amount *= drills.damage_mult(source) * drills.taken_mult(unit, source)   # an ambush, a road, a speciality
		amount *= field_command.facing_mult(unit, source)   # a tank's front, flank or rear
		if quarters != null:
			amount *= quarters.round_mult(source, unit) * quarters.damage_mult(source)   # the round that was loaded
	if divisions != null and source.has("key"):
		amount *= divisions.damage_mult(source) * divisions.taken_mult(unit)   # a prepared attack, an exhausted division, a dug-in one
	unit["hit_by"] = str(source.get("munition", ""))
	unit.hp -= amount
	if sitrep != null:
		sitrep.damaged(unit, amount, source)   # the situation report (sitrep.gd)
	Vet.credit(self, source, unit, amount)
	if amount > 0:
		unit.last_hit = game_time
	if unit.get("is_building", false):
		if amount > 0 and unit.hp > 0:
			if wounds != null:
				wounds.strike(unit, amount, source)   # the hole, and what falls from it
			BuildingFires.on_damaged(self, unit, amount, source)
			show_building_damage(unit)
			if homefront != null:
				homefront.on_building_damaged(unit, amount, source)   # casualties, a shaken grid
			UrbanGarrison.on_building_hit(self, unit, amount, source)
		if unit.hp <= 0.0:
			destroy_building(unit)
		return
	# Return fire, at an attacker this weapon can hurt and reach (a rifleman
	# shelled by a jet does not stand and stare at it).
	if unit.enemy == null and unit.dmg > 0.0 and not source.dead and (unit.target == null or unit.attack_move) 			and source.has("key") and effectiveness(unit, source) > 0.01 and (Tactics.reachable(unit, source) or gap_to(unit, source) <= unit.range):
		unit.enemy = source
	if unit.hp <= 0.0:
		kill(unit)
	elif field_command != null:
		field_command.struck(unit, amount, source)   # a broken track, smoke

func show_building_damage(b: Dictionary) -> void:
	if not is_instance_valid(b.get("damage_label")):
		# A small, calm tag over the roof (it used to be a large orange caption
		# that covered the battle).
		var label := Label3D.new()
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.no_depth_test = true
		label.font_size = 34
		label.pixel_size = 0.022
		label.outline_size = 8
		label.outline_modulate = Color(0.04, 0.07, 0.1, 0.9)
		label.position = Vector3(0, 12.0, 0)
		b.root.add_child(label)
		b.damage_label = label
	if b.get("damage_fade") != null and b.damage_fade.is_valid():
		b.damage_fade.kill()
	var share: float = maxf(0.0, b.hp) / maxf(1.0, b.max_hp)
	var prefix := "FIRE · " if float(b.get("fire", 0.0)) > 0.001 else ""
	b.damage_label.text = "%s%s  %d%%" % [prefix, b.def.name, ceili(100.0 * share)]
	b.damage_label.modulate = Color("9fd89a") if share > 0.6 else (Color("f1c86a") if share > 0.3 else Color("f08a6e"))
	b.damage_fade = create_tween()
	b.damage_fade.tween_interval(3.0)
	b.damage_fade.tween_property(b.damage_label,"modulate:a",0.0,1.0)

var charred: StandardMaterial3D
func kill(unit: Dictionary, expended := false) -> void:
	if unit.get("killed", false):
		return   # already dead: no second explosion, no second turret thrown
	unit.killed = true
	if unit.get("garrison_building") != null:
		UrbanGarrison.exit_unit(self, unit, unit.garrison_building)
	if fortifications != null and unit.get("garrisoned_in") != null:
		fortifications.exit_unit(unit)
	if sitrep != null and not expended:
		sitrep.unit_lost(unit)
		if chronicle != null: chronicle.unit_lost(unit)
	if merchants != null and unit.has("merchant"):
		merchants.lost(unit)
	elif convoys != null and unit.has("convoy"):
		convoys.lost(unit)   # its load never reaches the town
	if support != null:
		support.lost(unit)   # the home front mourns (war_support.gd)
	if towns != null and not unit.has("convoy"):
		towns.hall.lost(unit)
		standoffs.lost(unit)
		if operations != null: operations.lost(unit)
	if generals != null and (unit.has("general") or not unit.get("cargo", []).is_empty()):
		generals.unit_lost(unit)   # the general aboard is killed or escapes wounded
	if is_instance_valid(unit.get("bombard_marker")):
		unit.bombard_marker.queue_free()
	unit.dead = true
	if missiles != null:
		missiles.on_entity_destroyed(unit, true)
	unit.selected = false
	unit.ring.visible = false
	unit.target = null
	unit.enemy = null
	unit.erase("chase_of")
	unit.dead_time = 0.0
	if unit.get("fly", false):
		AirLooks.clear(unit)
		AirOperations.release(self, unit)
	elif AirOperations.is_deck(unit):
		for u in units:   # aircraft on her deck go down with her; those in the air look for another place to land
			if not u.dead and is_same(u.get("air_base"), unit):
				if AirOperations.on_ground(u) or u.air_state == "taxi_out":
					kill(u)
				else:
					u.air_base = null
					u.slot = -1
	if unit.get("fly", false) or unit.get("naval", false):
		if not expended:
			effects.explosion(unit.node.position + Vector3.UP, 2.4, false)
		if unit.dust:
			unit.dust.emitting = false
		return
	if unit.vehicle:
		var at: Vector3 = unit.node.position
		effects.explosion(at + Vector3.UP, 3.2, true)
		effects.burn(at, 24.0)
		FieldFinish.stop_wear(unit)
		if unit.get("wreck") == null:
			if not charred:
				charred = matte(Color("1b1916"), 1.0)
			for mesh_instance in unit.meshes:
				for i in range(mesh_instance.mesh.get_surface_count()):
					mesh_instance.set_surface_override_material(i, charred)
		if unit.dust:
			unit.dust.emitting = false
		if unit.player:
			unit.player.pause()
		# Shards of armour fly out; half the time the ammunition cooks off and
		# throws the turret clear (it flies and tumbles under gravity in update_dead).
		effects.debris.scatter(at + Vector3.UP * 1.2, 9, 11.0, 0.45, Color(0.11, 0.1, 0.09), 0.55, &"armour")
		if unit.get("wreck") != null:
			# A model with its own burnt-out copy (hull scorched, turret blown off beside it) swaps to it.
			for lod_name in ["LOD0", "LOD1"]:
				var lod: Node3D = unit.model.get_node_or_null(lod_name) as Node3D
				if lod != null:
					lod.visible = false
			unit.wreck.visible = true
		elif unit.turret != null and randf() < 0.5:
			var gt: Transform3D = unit.turret.global_transform
			unit.turret.top_level = true
			unit.turret.global_transform = gt
			unit.toss = {"node": unit.turret, "vel": Vector3(randf_range(-3.5, 3.5), randf_range(10.0, 14.0), randf_range(-3.5, 3.5)),
				"spin": Vector3(randf_range(-5, 5), randf_range(-3, 3), randf_range(-5, 5)), "rest": false}
		elif unit.turret != null:
			# The blast knocks the turret askew (a turretless vehicle has none to knock).
			unit.turret.basis = Basis(unit.turret.get_meta("axis"), unit.turret_yaw + randf_range(-0.6, 0.6)).rotated(Vector3.RIGHT, randf_range(-0.2, 0.2))
			if unit.get("turret_lod1") != null:
				unit.turret_lod1.basis = unit.turret.basis
	elif soldiers != null and unit.get("captive", false):
		return   # he laid down his arms: led away, not shot (soldiers.gd)
	elif unit.player and unit.get("death_clip", "") != "":
		unit.player.get_animation(unit.death_clip).loop_mode = Animation.LOOP_NONE
		unit.player.speed_scale = 1.0
		unit.player.play(unit.death_clip, 0.1)
	else:
		# No death clip: the body goes limp and topples, forwards or back.
		unit.fall = 1.0 if randf() < 0.5 else -1.0
		if unit.player:
			unit.player.speed_scale = 0.15
	if soldiers != null and not unit.vehicle:
		if squads != null and unit.has("squad"):
			squads.wiped_out(unit)
		preload("res://scripts/soldier_stance.gd").hold(unit, 0.0, false)
		soldiers.fallen(unit, expended)   # wounded, not dead, now and then: he lies there for help to come

## True when `owner` may field `key` (each nation's own weapons are its alone).
func unit_allowed(owner: int, key: String) -> bool:
	return Arsenal.allowed(self, owner, key)

## Building on a ruin clears it first: the charred shell of a destroyed
## building (and its district tile) under the new one is taken away.
func clear_ruins(key: String, at: Vector3) -> int:
	var reach := footprint_of(key)
	var hex: Vector2i = logistics.world_hex(at)
	var cleared := 0
	for list: Array in [buildings, old_ruins]:
		cleared += _clear_ruins(list, key, at, reach, hex)
	if cleared > 0 and is_district(key):
		streets_changed()
	return cleared

## Once a second: a ruin that has burnt out leaves the list of buildings, that some forty systems walk through. After a long war
## nine in ten of them were ruins.
func _lay_old_ruins_aside() -> void:
	for i in range(buildings.size() - 1, -1, -1):
		var b: Dictionary = buildings[i]
		if b.dead and b.root.visible and game_time - float(b.get("fell_at", game_time)) > RUIN_KEPT:
			buildings.remove_at(i)
			old_ruins.append(b)

func _clear_ruins(list: Array, key: String, at: Vector3, reach: float, hex: Vector2i) -> int:
	var cleared := 0
	for i in range(list.size() - 1, -1, -1):
		var b: Dictionary = list[i]
		if not b.dead:
			continue
		var gap := Vector2(b.root.position.x - at.x, b.root.position.z - at.z).length()
		var same_hex: bool = b.has("hex") and b.hex == hex and (is_district(key) or b.has("pad"))
		if not same_hex and gap >= (reach + b.footprint) * 0.5:
			continue
		if b.has("hex") and district_hex.get(b.hex) == b:
			district_hex.erase(b.hex)
		for j in range(building_spots.size() - 1, -1, -1):
			var spot: Vector3 = building_spots[j]
			if absf(spot.x - b.root.position.x) < 0.01 and absf(spot.z - b.root.position.z) < 0.01:
				building_spots.remove_at(j)
		if is_instance_valid(b.get("damage_label")):
			b.damage_label.queue_free()
		b.root.queue_free()
		list.remove_at(i)
		cleared += 1
	return cleared

# A destroyed building collapses into charred rubble that burns for a while.
func destroy_building(b: Dictionary) -> void:
	if b.dead and b.has("destroyed"):
		return   # already a ruin: not crushed, burnt and announced again
	b.destroyed = true
	b.dead = true
	b.fell_at = game_time
	_notify_traffic()
	b.fire = 0.0
	b.fire_crews = 0
	UrbanGarrison.evacuate(self, b, true)   # the squads inside get out of the ruin
	if homefront != null:
		homefront.on_building_destroyed(b)
	for aux_name in ["FireVisual", "DamageVisual", "WoundLips"]:
		var aux: Node = b.root.get_node_or_null(aux_name)
		if aux != null:
			b.root.remove_child(aux)
			aux.queue_free()
	if sitrep != null:
		sitrep.building_lost(b)
	if chronicle != null: chronicle.building_lost(b)
	if companies != null: companies.building_lost(b)
	if b.key == "nuclearReactor" and wmd != null:
		wmd.reactor_destroyed(b)   # its core spreads downwind
	if b.key in ["strategicComplex", "specialLab"] and wmd != null:
		wmd.facility_destroyed(b)   # what it held is lost; a rival may be disarmed
	if missiles != null:
		missiles.on_entity_destroyed(b, not (b.key in ["strategicComplex", "specialLab"] and wmd != null))
	if support != null:
		support.building_lost(b)
	if crisis != null:
		crisis.building_lost(b)   # the homeless; a striker of homes and power condemned
	if events != null:
		events.town_lost(b)   # refugees
	if towns != null:
		towns.destroyed(b)
	if operations != null:
		operations.destroyed(b)   # was it part of the aim?
	if works != null:
		works.destroyed(b)
	if recovery != null:
		recovery.destroyed(b)   # remembered, to be put back
	b.queue.clear()
	b.queue_costs = []
	var at: Vector3 = b.root.position
	if b.key in ["oilRefinery", "ammoDepot", "powerPlant", "nuclearReactor", "missileSilo", "extractor", "offshoreRig"]:
		effects.explosion(at + Vector3.UP * 1.0, 4.0, true, false)   # what it held goes up with it
	else:
		effects.blast("shell", at + Vector3.UP * 2.0, 2.0, {"on_ground": true, "crater": false})
	effects.burn(at, 40.0)
	logistics.damage_at(at, b.footprint * 0.7, 260.0)
	if not charred:
		charred = matte(Color("1b1916"), 1.0)
	var standing: Array = wounds.walls(b) if wounds != null and b.built else []
	for mesh_instance in b.model.find_children("*", "MeshInstance3D", true, false):
		if not mesh_instance in standing:
			mesh_instance.material_override = charred
	if standing.is_empty():
		if b.model is MeshInstance3D:
			b.model.material_override = charred
		# The structure comes apart: masonry and beams are thrown and rain down.
		effects.debris.scatter(at + Vector3.UP * 3.0, 22, 13.0, 0.9, Color(0.36, 0.33, 0.3), 0.6, &"masonry")
		b.model.scale.y *= 0.28
		b.model.rotation.z = randf_range(-0.08, 0.08)
	else:
		wounds.collapse(b)   # it comes down from the top, over a couple of seconds, into a heap of rubble
	if b.has("pad"):
		streets_changed()
	if AirOperations.is_base(b):
		# Aircraft caught on the ground go up with their base; those in the
		# air lose it and look for another (air_operations.gd).
		for u in units:
			if u.dead or not is_same(u.get("air_base"), b):
				continue
			if not u.get("ferrying", false) and String(u.get("air_state", "")) in ["parked", "rearming", "taxi_in", "taxi_out", "standby"]:
				kill(u)
			else:
				if not u.get("ferrying", false):
					AirOperations.return_to_base(u)
				u.air_base = null
				u.slot = -1
	if b.deposit != null:
		b.deposit.extractor = null
		if b.deposit.get("water", false): b.deposit.node.show()
		deposit_marker(b.deposit, true)
	if selected_building == b:
		select_building(null)
	for u in units:
		if is_same(u.build_site, b):
			u.build_site = null
	economy.recalculate()
	var name: String = map.nations[b.owner].name if b.owner < map.nations.size() else "Enemy"
	if b.owner == 0 or int(b.get("last_by", -1)) == 0 or fog == null or not fog.enabled or fog.watches(b.root.position):
		hud.notice("%s %s destroyed" % ["Your" if b.owner == 0 else name, b.def.name])
	if b.key == "hq":
		if regions != null: regions.capital_fell(b, int(b.owner))
		check_game_over()

func check_game_over() -> void:
	if game_over != "":
		return
	if not buildings.any(func(b): return b.owner == 0 and b.key == "hq" and not b.dead):
		game_over = "defeat"
		hud.show_end("DEFEAT", "Your capital has fallen.")
		return
	if ai and not ai.nations.is_empty() and preload("res://scripts/start_terms.gd").won(self):
		game_over = "victory"
		hud.show_end("VICTORY", "Every rival capital has fallen." if not match_config.has("blocs") else "Every capital against you has fallen.")

## Decorative wrecks must not accumulate forever or bury a live battlefield.
## Keep recent explosions intact; retain a few of the newest wrecks per area.
func trim_wrecks() -> void:
	var wrecks: Array = units.filter(func(u): return u.dead and u.vehicle and not u.get("fly", false) and not u.get("naval", false) and u.dead_time >= 8.0 and not u.get("wreck_retiring", false))
	wrecks.sort_custom(func(a, b): return a.dead_time < b.dead_time)
	var cells := {}
	var kept := 0
	for u in wrecks:
		var cell := Vector2i(floori(u.node.position.x / WRECK_CELL_SIZE), floori(u.node.position.z / WRECK_CELL_SIZE))
		if u.dead_time >= 90.0 or kept >= WRECK_LIMIT or int(cells.get(cell, 0)) >= WRECKS_PER_CELL:
			u.wreck_retiring = true
			u.wreck_cleanup = 0.0
		else:
			cells[cell] = int(cells.get(cell, 0)) + 1
			kept += 1

# Fallen soldiers and excess old wrecks sink away after their death animation.
func update_dead(unit: Dictionary, delta: float, index: int) -> void:
	if unit.get("stowed", false):
		unit.node.queue_free()
		units.remove_at(index)
		return
	unit.dead_time += delta
	if unit.get("fly", false):
		# Spiral down trailing smoke, then burn where it hits.
		var node: Node3D = unit.node
		var floor_y := maxf(height_at(node.position.x, node.position.z), float(map.seaLevel))
		if Flight.fall(self, unit, floor_y, delta):   # it keeps the speed it had and arcs down under gravity (flight.gd)
			if randf() < delta * 10.0:
				effects.impact(node.position)
		elif not unit.get("crashed", false):
			unit.crashed = true
			var on_land := floor_y > float(map.seaLevel)
			effects.explosion(node.position, 2.6, on_land)
			if on_land:
				effects.burn(node.position, 16.0)
				if unit.get("wreck") != null and unit.get("model") != null:
					for lod_name in ["LOD0", "LOD1"]:
						var lod: Node3D = unit.model.get_node_or_null(lod_name) as Node3D
						if lod != null:
							lod.visible = false
					node.position.y = floor_y
					node.rotation = Vector3(0.0, unit.heading, 0.0)
					unit.wreck.visible = true
		elif floor_y <= float(map.seaLevel):
			node.position.y -= delta * 1.2
		if unit.dead_time > 14.0:
			node.queue_free()
			units.remove_at(index)
		return
	if unit.get("naval", false):
		# She settles by the stern and lists, slowly at first, then goes down fast.
		unit.node.position.y -= delta * (0.25 + 0.09 * float(unit.dead_time))
		unit.node.rotate_object_local(Vector3.RIGHT, -delta * 0.035)
		unit.node.rotate_object_local(Vector3.BACK, delta * 0.05 * (1.0 if fposmod(float(unit.phase), 2.0) < 1.0 else -1.0))
		if unit.dead_time > 12.0:
			unit.node.queue_free()
			units.remove_at(index)
		return
	if unit.vehicle:
		if unit.get("wreck_retiring", false):
			unit.wreck_cleanup += delta
			unit.node.position.y -= delta * 1.5
			if unit.has("toss") and is_instance_valid(unit.toss.node):
				unit.toss.node.global_position.y -= delta * 1.5
			if unit.wreck_cleanup >= 4.0:
				unit.node.queue_free()
				units.remove_at(index)
			return
		if unit.has("toss") and not unit.toss.rest:
			var toss: Dictionary = unit.toss
			var piece: Node3D = toss.node
			toss.vel.y -= 16.0 * delta
			piece.global_position += toss.vel * delta
			if toss.spin.length() > 0.01:
				piece.global_transform.basis = Basis(toss.spin.normalized(), toss.spin.length() * delta) * piece.global_transform.basis
			var floor_y := height_at(piece.global_position.x, piece.global_position.z) + 0.3
			if piece.global_position.y < floor_y and toss.vel.y < 0.0:
				piece.global_position.y = floor_y
				if toss.vel.y > -3.0:
					toss.rest = true  # it lands and stays, a marker of how the tank died
				else:
					toss.vel = Vector3(toss.vel.x * 0.5, -toss.vel.y * 0.3, toss.vel.z * 0.5)
					toss.spin *= 0.4
					effects.impact(piece.global_position)
					effects.debris.scatter(piece.global_position, 3, 4.0, 0.25, Color(0.27, 0.22, 0.16))
		return
	if unit.has("fling"):
		# Thrown by the blast that killed him: a ballistic arc, tumbling, then down.
		var v: Vector3 = unit.fling
		v.y -= 16.0 * delta
		var p: Vector3 = unit.node.position + v * delta
		var floor_y := height_at(p.x, p.z)
		if p.y <= floor_y and v.y < 0.0:
			p.y = floor_y
			unit.erase("fling")
			unit.model.basis = unit.fling_base  # lands and lies as he fell (the death pose takes over)
			effects.impact(p)
		else:
			unit.fling = v
			unit.model.rotate_object_local(Vector3.RIGHT, float(unit.get("fling_spin", 3.0)) * delta)
		unit.node.position = p
		return
	if unit.get("captive", false) and unit.dead_time > 6.0:
		unit.dead_time = 999.0   # led away
	if unit.get("casualty", false):
		unit.dead_time = minf(unit.dead_time, 1.0)   # wounded: he lies where he fell until help comes (soldiers.gd)
	if unit.has("fall"):
		var k := minf(unit.dead_time / 0.6, 1.0)
		unit.model.rotation.x = unit.fall * PI * 0.47 * k * k
		if k >= 1.0 and unit.player and unit.player.is_playing():
			unit.player.pause()
	if unit.dead_time > 7.0:
		unit.node.position.y -= delta * 0.35
	if unit.dead_time > 11.0:
		unit.node.queue_free()
		units.remove_at(index)

func set_stance(unit: Dictionary) -> void:
	if unit.vehicle or unit.player == null or unit.moving:
		return
	var want: String = unit.shoot_clip if unit.enemy != null and unit.shoot_clip != "" else unit.idle_clip
	if want != "" and unit.clip != want:
		unit.player.play(want, 0.2)
		unit.player.speed_scale = 1.0
		unit.clip = want

func _on_shake(strength: float, at: Vector3) -> void:
	var d := at.distance_to(Vector3(cam_focus.x, at.y, cam_focus.z))
	if d < 110.0:
		shake_strength = maxf(shake_strength, strength * (1.0 - d / 110.0))

# ---------------------------------------------------------------- battle demo

# A land point about `reach` metres from `from`, reachable without crossing water.
func land_point(from: Vector3, reach: float) -> Vector3:
	var sea := float(map.seaLevel)
	var best := Vector3(from.x, height_at(from.x, from.z), from.z)
	var best_score := -1
	for i in range(16):
		var a := i * TAU / 16.0
		var end_p := from + Vector3(cos(a), 0, sin(a)) * reach
		var end_y := height_at(end_p.x, end_p.z)
		if end_y <= sea + 0.5:
			continue
		var score := 0
		for k in range(1, 11):
			var p := from + Vector3(cos(a), 0, sin(a)) * reach * k / 10.0
			if height_at(p.x, p.z) > sea + 0.5 and normal_at(p.x, p.z).y > 0.85:
				score += 1
		if score > best_score:
			best_score = score
			best = Vector3(end_p.x, end_y, end_p.z)
	return best

func spawn_group(centre: Vector3, owner: int, soldiers: int, tanks: int) -> Array:
	var group := []
	var facing := atan2(start.x - centre.x, start.z - centre.z)
	for i in range(soldiers):
		group.append(spawn_unit("soldier", centre + Vector3((i % 6 - 2.5) * 2.6, 0, floori(i / 6.0) * 2.6), owner))
	for i in range(tanks):
		group.append(spawn_unit("tank", centre + Vector3((i - (tanks - 1) / 2.0) * 7.0, 0, -7.0), owner))
	for u in group:
		u.heading = facing
		place_on_ground(u, u.node.position)
	return group

func start_battle() -> void:
	if battle_started:
		return
	battle_started = true
	if ai and not ai.nations.is_empty():
		ai.declare_war(1, false)  # the demo enemy fights for nation 1
	var front := land_point(start, 80.0)
	var ours := spawn_group(start + (front - start) * 0.15, 0, 12, 2)
	var theirs := spawn_group(front, 1, 14, 3)
	for u in units:
		if u.owner == 0 and not u.dead:
			ours.append(u)
	order_move(ours, front, true)
	order_move(theirs, start + (front - start) * 0.2, true)

func battle_centre() -> Vector3:
	var sum := Vector3.ZERO
	var count := 0
	for u in units:
		if not u.dead and u.node.position.distance_to(start) < 140.0:
			sum += u.node.position
			count += 1
	return sum / maxi(count, 1)

func capture_battle() -> void:
	# The master mix is recorded too, so the soundtrack can be checked and heard.
	var recorder := AudioEffectRecord.new()
	AudioServer.add_bus_effect(0, recorder)
	recorder.set_recording_active(true)
	start_battle()
	cam_pitch = 0.62
	cam_dist = 62.0
	cam_dist_target = 62.0
	var shots := [4.0, 8.0, 12.0, 17.0, 24.0]
	var elapsed := 0.0
	var index := 0
	DirAccess.make_dir_recursive_absolute("res://build")
	while index < shots.size():
		await get_tree().process_frame
		elapsed += get_process_delta_time()
		cam_focus = cam_focus.lerp(battle_centre(), 0.08)
		if elapsed >= shots[index]:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("res://build/battle-%d.png" % index)
			index += 1
	recorder.set_recording_active(false)
	var clip := recorder.get_recording()
	if clip:
		clip.save_to_wav("res://build/battle-audio.wav")
	get_tree().quit()

# ---------------------------------------------------------------- camera and input

# Same orbit as updateCamera() in js/main.js.
var cam_ground := INF

var view_shift := 0.0
var view_yaw := 0.0   # the way the camera faces now: cam_yaw, easing to north up in the world view

func update_camera(delta: float) -> void:
	cam_dist += (cam_dist_target - cam_dist) * (1.0 - exp(-delta * 12.0))
	# The camera rides the ground smoothly: panning over a hill no longer jolts
	# the view up and down (which read as the angle changing).
	var ground := maxf(height_at(cam_focus.x, cam_focus.z), float(map.seaLevel))
	cam_ground = ground if cam_ground == INF or delta >= 0.99 else lerpf(cam_ground, ground, 1.0 - exp(-delta * 3.0))
	var focus := Vector3(cam_focus.x, cam_ground + cam_lift, cam_focus.z)
	# Climbing to the world view the camera tips over until it looks almost straight down (world_view.gd).
	var pitch := lerpf(cam_pitch, maxf(cam_pitch, WorldView.TOP_PITCH), WorldView.blend_at(cam_dist, float(map.mapSize))) if photo == null or not photo.active else cam_pitch
	# and turns north up; cam_yaw and cam_pitch keep the battle's own angle for the way back.
	view_yaw = cam_yaw if pitch == cam_pitch else lerp_angle(cam_yaw, 0.0, WorldView.blend_at(cam_dist, float(map.mapSize)))
	camera.far = maxf(2600.0, cam_dist * 2.4)
	camera.near = clampf(cam_dist * 0.02, 1.0, 20.0) if cam_dist > 500.0 else 1.0
	camera.global_position = focus + Vector3(sin(view_yaw) * cam_dist * cos(pitch), cam_dist * sin(pitch), cos(view_yaw) * cam_dist * cos(pitch))
	camera.look_at(focus)
	# A window on the left or the build list on the right must not hide what it is
	# about: the view slides so the focus stays in the middle of the free space.
	var shift := 0.0
	if hud != null and bench_phase < 0:
		var vp_w: float = get_viewport().get_visible_rect().size.x
		var left: float = hud._win.get_global_rect().end.x / vp_w if hud._win != null and hud._win.visible else 0.0
		var right: float = (vp_w - hud._prod.get_global_rect().position.x) / vp_w if hud._prod != null and hud._prod.visible else 0.0
		shift = (left - right) * 0.5
	view_shift = lerpf(view_shift, shift, 1.0 - exp(-delta * 6.0))
	var across: float = 2.0 * cam_dist * tan(deg_to_rad(camera.fov * 0.5)) * get_viewport().get_visible_rect().size.aspect()
	camera.h_offset = -view_shift * across
	# Sound: the listener stands at the focus; surf plays from the nearest shore.
	if focus.distance_to(coast_focus) > 20.0:
		coast_focus = focus
		coast_point = nearest_shore(focus)
	audio.follow(focus, camera, coast_point)
	if diplomacy != null and defcon != null and ai != null:
		var at_war := false
		for n in ai.nations:
			if diplomacy.at_war(0, n.id):
				at_war = true
				break
		audio.set_war_state(at_war, defcon.level())
	if shake_strength > 0.01:
		camera.global_position += Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * shake_strength
		shake_strength *= exp(-delta * 7.0)

func _process(delta: float) -> void:
	if camera == null:
		return  # still loading (_ready awaits the noise texture and navigation)
	_streets_step()
	update_placement()
	update_line_preview()
	update_transport()
	# The clouds drift slowly; the sky's light is only refreshed every half second.
	sky_drift += Vector2(0.0030, 0.0011) * delta * (1.0 + weather.state.w)
	if Time.get_ticks_msec() / 1000.0 - sky_pushed > 0.5:
		sky_pushed = Time.get_ticks_msec() / 1000.0
		cloud_sky_material.set_shader_parameter("drift", sky_drift)
	# The camera answers in real time, whatever the pace of the world.
	var now_ms: int = Time.get_ticks_msec()
	var real: float = minf((now_ms - _last_real_ms) / 1000.0, 0.1) if _last_real_ms > 0 else delta
	_last_real_ms = now_ms
	if bench_phase >= 0:
		benchmark_frame(delta)
	else:
		pan_camera(real)
	update_camera(real)
	fps_time += delta
	fps_frames += 1
	if fps_time >= 1.0 and bench_phase < 0:
		var alive := [0, 0]
		for u in units:
			if not u.dead:
				alive[mini(u.owner, 1)] += 1
		status.text = "Army %d  vs  enemy %d  |  %d FPS  |  %s" % [alive[0], alive[1], roundi(fps_frames / fps_time), RenderingServer.get_video_adapter_name()]
		fps_time = 0
		fps_frames = 0

# Moves the camera the ways strategy players expect: WASD or the arrow keys,
# pushing the mouse against the edge of the screen, dragging with the middle
# mouse button with Shift (see _unhandled_input). The middle button alone turns
# and tilts the view; the keyboard does not (Q/E, R/F were removed at the
# player's request, as a stray key beside W swung the view). Keys are read by their position, so
# they work with any keyboard layout (Hebrew included).
func pan_camera(delta: float) -> void:
	if hud != null and hud.modal_input_active():
		return
	if quarters != null and quarters.lead != null:
		return   # the keys drive the unit, and the view goes with it
	if get_viewport().gui_get_focus_owner() is LineEdit:
		return
	if hud != null and hud.get("_diplomatic_contact_screen") != null and hud._diplomatic_contact_screen.visible:
		return
	var pan := cam_dist * 0.9 * delta * pan_speed
	var forward := Vector3(-sin(view_yaw), 0, -cos(view_yaw))
	var right := Vector3(cos(view_yaw), 0, -sin(view_yaw))
	var move := Vector2.ZERO
	if Keys.down(KEY_W) or Input.is_physical_key_pressed(KEY_UP): move.y += 1.0
	if Keys.down(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN): move.y -= 1.0
	if Keys.down(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT): move.x += 1.0
	if Keys.down(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT): move.x -= 1.0
	# Edge scrolling, only while the game window has the focus and nothing is
	# being dragged.
	if edge_scroll and not dragging and not middle_drag and DisplayServer.window_is_focused():
		var mouse := get_viewport().get_mouse_position()
		var view := get_viewport().get_visible_rect().size
		var edge := 8.0
		if mouse.x >= 0.0 and mouse.y >= 0.0 and mouse.x <= view.x and mouse.y <= view.y:
			if mouse.x < edge: move.x -= 1.0
			elif mouse.x > view.x - edge: move.x += 1.0
			if mouse.y < edge: move.y += 1.0
			elif mouse.y > view.y - edge: move.y -= 1.0
	if move != Vector2.ZERO:
		cam_focus += (right * move.x + forward * move.y).normalized() * pan * (1.6 if Input.is_physical_key_pressed(KEY_SHIFT) else 1.0)
	clamp_camera()

## Keeps the view over the island.
func clamp_camera() -> void:
	var half := float(map.mapSize) * 0.5
	# With the whole map in view there is nothing to pan to: the view settles over its middle.
	var span := WorldView.span_for(max_zoom())
	var whole := smoothstep(span.y, max_zoom(), cam_dist)
	var middle := -0.055 * float(map.mapSize) * whole   # (a little north of it: the top of the screen is the command bar's)
	half *= 1.0 - 0.95 * whole
	cam_focus.x = clampf(cam_focus.x, -half, half)
	cam_focus.z = clampf(cam_focus.z, middle - half, middle + half)

## The farthest the wheel goes: the whole map in view (world_view.gd).
func max_zoom() -> float:
	return WorldView.limit_for(float(map.mapSize))

func ground_point(screen: Vector2) -> Variant:
	var origin := camera.project_ray_origin(screen)
	var direction := camera.project_ray_normal(screen)
	var t := 0.0
	if origin.y > 300.0 and direction.y < -0.01:
		t = (origin.y - 120.0) / -direction.y   # from high up, start just above the tallest hills
	for i in range(400):
		var p := origin + direction * t
		if p.y <= height_at(p.x, p.z):
			return p
		t += 2.0
	return null

## Builds the chosen defence line from its start (def_line_start) to `point`.
func order_defence_line(selected: Array, point: Vector3) -> void:
	var line_kind := order_mode.substr(5)
	if line_kind in ["atMine", "apMine"]:
		preload("res://scripts/war_tools.gd").order_mine_line(self, selected, def_line_start, point, "ap" if line_kind == "apMine" else "at")
	elif fortifications != null:
		fortifications.order_line(selected, line_kind, def_line_start, point)
	def_line_start = null

## The line as it would be built, while its end is being chosen.
func update_line_preview() -> void:
	var end = ground_point(get_viewport().get_mouse_position()) if def_line_start != null and order_mode.begins_with("line:") else null
	if end == null:
		construction.hide_line()
		return
	var line_kind := order_mode.substr(5)
	var forts := preload("res://scripts/fortifications.gd")
	var mines: bool = line_kind in ["atMine", "apMine"]
	var tools := preload("res://scripts/war_tools.gd")
	if mines:
		construction.preview_line(def_line_start, end, "minefields", tools.MINE_COST, tools.MINE_RADIUS * 1.45, 3.0, 10)
	else:
		construction.preview_line(def_line_start, end, forts._label(line_kind), forts.cost_of(line_kind), forts.spacing_of(line_kind), 3.8 if forts.is_obstacle(line_kind) else 6.6, 20, line_kind)

## Whether the pointer is on a panel, a list or a button, and not on the map.
func over_interface() -> bool:
	return get_viewport().gui_get_hovered_control() != null

func _unhandled_input(event: InputEvent) -> void:
	if hud != null and hud.modal_input_active():
		return
	if bench_phase >= 0:
		return
	if hud != null and hud.zoom_ui != null and hud.zoom_ui.handle(event):
		return   # the place for a division's order
	if world_view != null and world_view.handle(event):
		return   # an army counter or a nation on the world map
	if event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and over_interface():
		return   # a list that is scrolled to its end hands the wheel on: it must not reach the camera
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			# Zoom in toward the point under the cursor, as in most strategy games.
			# (longer strides high up: from the world to a battle in a dozen notches)
			var was := cam_dist_target
			var point = ground_point(event.position)
			cam_dist_target = maxf(18.0, world_view.step(was, was * (0.88 if was <= 300.0 else 0.8)))
			if point != null and was > 18.0:
				cam_focus = cam_focus.lerp(Vector3(point.x, cam_focus.y, point.z), 1.0 - cam_dist_target / was)
				clamp_camera()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			cam_dist_target = minf(max_zoom(), world_view.step(cam_dist_target, cam_dist_target / (0.88 if cam_dist_target < 300.0 else 0.8)))
		elif event.button_index == MOUSE_BUTTON_MIDDLE:
			middle_drag = event.pressed
		elif event.button_index == MOUSE_BUTTON_LEFT and land_buyer != null:
			if event.pressed:
				var point = ground_point(event.position)
				if point != null:
					land_click(point)
		elif event.button_index == MOUSE_BUTTON_RIGHT and land_buyer != null:
			if event.pressed:
				cancel_land_purchase()
		elif event.button_index == MOUSE_BUTTON_LEFT and not payload_pick.is_empty():
			if event.pressed:
				payload_pick_click(event.position)
		elif event.button_index == MOUSE_BUTTON_RIGHT and not payload_pick.is_empty():
			if event.pressed:
				cancel_payload_transfer()
		elif event.button_index == MOUSE_BUTTON_LEFT and missile_aim != "":
			if event.pressed:
				var mark := missile_mark(event.position)
				if mark.at != null:
					var key := missile_aim
					strike(key, mark.at, hud.strategic.salvo, missile_source, str(mark.building.def.name) if mark.building != null else "")
					if missiles.strikes.stored(key) <= 0 or not event.shift_pressed:
						cancel_missile()
		elif event.button_index == MOUSE_BUTTON_RIGHT and missile_aim != "":
			if event.pressed:
				cancel_missile()
		elif event.button_index == MOUSE_BUTTON_LEFT and landing_aim:
			if event.pressed:
				var point = ground_point(event.position)
				if point != null:
					landing_click(point)
		elif event.button_index == MOUSE_BUTTON_RIGHT and landing_aim:
			if event.pressed:
				cancel_landing()
		elif event.button_index == MOUSE_BUTTON_LEFT and pickup_aim:
			if event.pressed:
				var point = ground_point(event.position)
				if point != null:
					pickup_click(point)
		elif event.button_index == MOUSE_BUTTON_RIGHT and pickup_aim:
			if event.pressed:
				cancel_pickup()
		elif event.button_index == MOUSE_BUTTON_LEFT and transport_kind != "":
			if event.pressed:
				transport_click(event.position, event.shift_pressed)
		elif event.button_index == MOUSE_BUTTON_RIGHT and transport_kind != "":
			if event.pressed:
				cancel_transport()
		elif event.button_index == MOUSE_BUTTON_LEFT and placing != "":
			if event.pressed:
				place_anchor = Vector2.INF
				update_placement(event.position)  # click coordinates can be newer than the last preview frame
				if Construction.can_turn(self, placing) and placement_problem(placing, ghost.position) == "":
					place_anchor = event.position  # held: dragging turns it, letting go builds it
				else:
					confirm_placement(event.shift_pressed)  # Shift keeps placing
			elif place_anchor != Vector2.INF:
				turn_placement(event.position)
				place_anchor = Vector2.INF
				confirm_placement(event.shift_pressed)
		elif event.button_index == MOUSE_BUTTON_RIGHT and placing != "":
			if event.pressed:
				cancel_placement()
		elif event.button_index == MOUSE_BUTTON_LEFT and occupation != null and occupation.placing:
			if event.pressed:
				var point = ground_point(event.position)
				if point != null:
					occupation.place(point, units.filter(func(u): return u.selected and not u.dead and u.owner == 0))
		elif event.button_index == MOUSE_BUTTON_LEFT and order_mode != "":
			if event.pressed:
				var point = ground_point(event.position)
				if point != null:
					var selected := units.filter(func(u): return u.selected and not u.dead and u.owner==0)
					if order_mode == "bombard":
						request_bombard(selected,point)
					elif order_mode.begins_with("drill:") and drills != null:
						var drill_kind := order_mode.substr(6)
						var drill_target = drills.target_at(0, point) if drill_kind == "breach" else null
						if drill_target == null:
							var foe = enemy_under(event.position)   # (a drill aimed at a soldier is aimed at his ground)
							if foe != null and not foe.get("is_building", false): point = foe.node.position
						drills.order(drill_kind, selected, point)
					elif order_mode == "take":
						towns.orders.request(selected, towns.orders.pointed(event.position))
					elif order_mode == "enter":
						var into = building_under(event.position)
						if into == null or int(into.owner) != 0 or UrbanGarrison.capacity_of(into) <= 0: hud.notice("Troops cannot go in there. Click a finished house, hall or public building of yours.")
						elif UrbanGarrison.order_garrison(self, selected, into) == 0: hud.notice("%s is full, or none of the selected troops can go in. Infantry only." % into.def.name)
					elif order_mode == "patrol":
						order_patrol(selected, point)
					elif order_mode == "mine" or order_mode == "apMine":
						preload("res://scripts/war_tools.gd").order_lay_mine(self, selected, point, "ap" if order_mode == "apMine" else "at")
					elif order_mode == "seaMine":
						preload("res://scripts/war_tools.gd").order_sea_mine(self, selected, point)
					elif order_mode == "clear":
						field_works.from = point   # letting go of the button gives the order
					elif order_mode.begins_with("line:"):
						if def_line_start == null:
							def_line_start = point
							if hud != null:
								hud.notice("Defence line start set: click the end point (or right-click to cancel).")
							return
						order_defence_line(selected, point)
					else:
						passage.check_order(selected, point, func(): order_move(selected,point,true))
			elif order_mode == "clear":
				var to = ground_point(event.position)
				if to == null: to = field_works.from
				if to != null: field_works.finish(units.filter(func(u): return u.selected and not u.dead and u.owner == 0), to)
				order_mode = ""
			elif not order_mode.begins_with("line:") or def_line_start == null:
				order_mode = ""
			else:
				# Dragged from the start to the end in one stroke: letting go builds the line.
				var end = ground_point(event.position)
				if end != null and Vector2(end.x - def_line_start.x, end.z - def_line_start.z).length() > 6.0:
					order_defence_line(units.filter(func(u): return u.selected and not u.dead and u.owner == 0), end)
					order_mode = ""
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed and event.double_click:
				# A double click on one of your units takes every unit of its kind on screen.
				var hit = Picking.pick(camera, units.filter(func(u): return u.owner == 0 and not u.dead and u.node.is_visible_in_tree() and not u.get("stowed", false) and not u.has("convoy")), event.position)
				if hit != null:
					select_same_kind(hit, event.shift_pressed)
					dragging = false   # (the release is not a new click)
					return
			if event.pressed:
				dragging = true
				drag_start = event.position
			else:
				if not dragging:
					return # Release after a UI action / missile launch is not a map click.
				dragging = false
				selection_box.hide()
				var rect := Rect2(drag_start, event.position - drag_start).abs()
				var click := rect.size.length() < 8
				# A click hits a unit anywhere on its outline on screen (picking.gd),
				# not only near its centre: a whole submarine or destroyer is clickable.
				var own: Array = units.filter(func(u): return u.owner == 0 and not u.dead and u.node.is_visible_in_tree() and not u.get("stowed", false) and not u.has("convoy"))
				var hit = Picking.pick(camera, own, event.position) if click else null
				var closest: Dictionary = hit if hit != null else {}
				if not event.shift_pressed:
					for unit in units:
						unit.selected = false
				for unit in own:
					if not click and rect.has_point(Picking.screen_centre(camera, unit)):
						unit.selected = true
				if not closest.is_empty():
					closest.selected = not closest.selected if event.shift_pressed else true
					if closest.selected:
						Future.select_group(self, closest)   # a sixth-generation fighter and its wingmen together
				# A click on empty ground or a building selects that building.
				if click and closest.is_empty():
					var resource = preload("res://scripts/resource_picking.gd").marker_at(self, event.position)
					var spot = ground_point(event.position)
					var work = field_works.at_point(spot) if resource == null and spot != null and hud.zoom_ui.level == 0 and field_works != null else null
					select_building(building_under(event.position) if resource == null and work == null else null)
					hud.open_field_work(work)
					if selected_building == null and work == null:
						if resource == null: resource = preload("res://scripts/resource_picking.gd").site_at(self, event.position)
						hud.open_resource_site(resource)
						if resource == null and hud.zoom_ui.level == 1 and ground_point(event.position) != null: hud.zoom_ui.clicked(ground_point(event.position))
					if hud.side_mode == "territory":
						var point = ground_point(event.position)
						if point != null:
							hud.pick_territory(territory.describe(point))  # who holds this land
				elif not closest.is_empty() or not click:
					select_building(null)
					# The squad inside a bunker is chosen by clicking the bunker: its card comes with it.
					var inside = closest.get("garrisoned_in") if not closest.is_empty() else null
					hud.open_field_work(inside if inside != null and closest.selected else null)
				for unit in units:
					unit.ring.visible = unit.selected
		elif event.button_index == MOUSE_BUTTON_RIGHT and not event.pressed:
			if not line_draw.is_empty() and line_draw.on and quarters != null:
				var line := line_draw
				var men: Array = line.men.filter(func(u): return not u.dead and u.owner == 0)
				passage.check_order(men, (line.from + line.to) * 0.5, func(): quarters.order_line(men, line.from, line.to))
			line_draw = {}
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			line_draw = {}
			if order_mode!="":
				order_mode = ""
				def_line_start = null
				return
			var selected := units.filter(func(u): return u.selected and not u.dead)
			if selected.is_empty() and selected_building != null and selected_building.owner == 0 and not selected_building.def.get("trains", []).is_empty():
				var rally = ground_point(event.position)
				if rally != null:
					selected_building.rally_point = rally
					hud.notice("Rally point set.", rally)
				return
			var target = foe_under(event.position)
			# Where they were sent: a ring on the ground and a radio click (ambience.gd).
			if ambience != null and selected.any(func(u): return u.owner == 0):
				var mark = target.node.position if target != null else ground_point(event.position)
				if mark != null:
					ambience.ping(mark, target != null or event.ctrl_pressed)
					audio.scene_mix.respond(true)
			# Workers right-clicked onto one of your unfinished buildings build it.
			var site = building_under(event.position) if target == null and selected.any(func(u): return u.key == "worker" and u.owner == 0) else null
			if site != null and site.owner == 0 and not site.built and not site.dead:
				order_build(selected.filter(func(u): return u.key == "worker" and u.owner == 0), site, event.shift_pressed)
				var others: Array = selected.filter(func(u): return u.key != "worker")
				var near = ground_point(event.position)
				if not others.is_empty() and near != null:
					order_move(others, near)
			elif site != null and site.owner == 0 and Construction.needs_repair(site):
				construction.order_repair(selected.filter(func(u): return u.key == "worker" and u.owner == 0), site)  # and a damaged one is mended
				var others: Array = selected.filter(func(u): return u.key != "worker")
				var near = ground_point(event.position)
				if not others.is_empty() and near != null:
					order_move(others, near)
			elif event.alt_pressed or Input.is_physical_key_pressed(KEY_ALT):
				var point = ground_point(event.position)
				if point != null:
					request_bombard(selected,point)
			elif (event.ctrl_pressed or Input.is_physical_key_pressed(KEY_CTRL)) and not event.shift_pressed:
				var point = ground_point(event.position)
				if point != null:
					passage.check_order(selected, point, func(): order_move(selected,point,true))
			elif target == null and AirOperations.Tankers.under(self, selected, event.position) != null:
				var sent: int = AirOperations.Tankers.order(self, selected, AirOperations.Tankers.under(self, selected, event.position))
				hud.notice("%d aircraft on the way to the tanker." % sent if sent > 0 else "None of them can take fuel from it now: nearly full, or built for the other system (boom or hose).")
			elif target == null and preload("res://scripts/airlift.gd").transport_under(self, selected, event.position) != null:
				preload("res://scripts/airlift.gd").order_board(self, selected, preload("res://scripts/airlift.gd").transport_under(self, selected, event.position))   # board a helicopter or landing ship
			elif target == null and not preload("res://scripts/airlift.gd").troops_under(self, selected, event.position).is_empty():
				var carriers: Array = selected.filter(func(u): return preload("res://scripts/airlift.gd").is_transport(u) and int(u.owner) == 0 and preload("res://scripts/airlift.gd").room(u) > 0)
				if not carriers.is_empty():
					preload("res://scripts/airlift.gd").order_board(self, preload("res://scripts/airlift.gd").troops_under(self, selected, event.position), carriers[0])   # helicopter right-clicked onto friendly troops to extract them
			elif target == null and fortifications != null and ground_point(event.position) != null and fortifications.order_enter(selected, fortifications.shelter_at(ground_point(event.position), 0)) > 0:
				pass   # infantry into a friendly trench or forward bunker
			elif target == null and fortifications != null and ground_point(event.position) != null and fortifications.order_resume_dig(selected, fortifications.unbuilt_at(ground_point(event.position), 0)) > 0:
				pass   # infantry resume digging an unfinished trench or obstacle
			elif target != null:
				var valid_attackers := selected.filter(func(u): return u.dmg > 0 and effectiveness(u, target) > 0.01)
				if valid_attackers.is_empty() and preload("res://scripts/war_tools.gd").is_submarine(target) and not selected.is_empty() and hud != null:
					hud.notice("Only anti-submarine units (ASW Frigate, Destroyer, Maritime Patrol, Naval Helicopter, or Submarines) can attack submerged submarines.")
				selected = valid_attackers
				var clicked_at: Vector2 = event.position
				if not selected.is_empty():
					engagement.authorize(target.owner,func():
						if not target.dead:
							order_attack(selected.filter(func(u):return not u.dead),target)
							if target.get("is_building", false) and hud.zoom_ui.level == 0:
								var piece: Dictionary = quarters.wall_under(target, clicked_at)
								if not piece.is_empty(): quarters.aim_wall(selected, target, piece),
						{"at": target.node.position, "building": target if target.get("is_building", false) else null, "unit": target, "target": str(target.def.name) if target.get("is_building", false) else ("its warships" if target.get("naval", false) else "its troops at the border")})   # that side, that floor
			elif target == null and convoys != null and convoys.under(event.position) != null and convoys.order_escort(selected, convoys.under(event.position)) > 0:
				pass   # troops onto one of your supply lorries: they guard its road
			elif target == null and merchants != null and merchants.under(event.position) != null and merchants.order_escort(selected, merchants.under(event.position)) > 0:
				pass   # warships onto one of your freighters: they escort it
			elif event.shift_pressed and field_command != null and ground_point(event.position) != null:
				var leg: Vector3 = ground_point(event.position)
				passage.check_order(selected, leg, func(): field_command.add_leg(selected, leg, event.ctrl_pressed))   # one more leg on the route
			else:
				var point = ground_point(event.position)
				if point != null:
					var attack: bool = event.ctrl_pressed or Input.is_physical_key_pressed(KEY_CTRL)
					# Borders are checked first (passage.gd): foreign land needs leave.
					line_draw = {"men": selected, "from": point, "screen": event.position, "to": point, "on": false}   # held and dragged: a line to stand on
					var placed: bool = not attack and hud != null and hud.get("zoom_ui") != null and hud.zoom_ui.level == 0 and drills != null
					passage.check_order(selected, point, func():
						order_move(selected, point, attack)
						if placed: drills.take_positions(selected, point))   # (where the marks on the ground showed them)
	elif event is InputEventMouseMotion and middle_drag and not (event.shift_pressed or Input.is_physical_key_pressed(KEY_SHIFT)):
		# Middle button held: left and right turn the view round its centre,
		# up and down tilt it.
		cam_yaw -= event.relative.x * 0.006
		cam_pitch = clampf(cam_pitch + event.relative.y * 0.004, 0.3, 1.25)
	elif event is InputEventMouseMotion and middle_drag:
		# With Shift the ground follows the mouse: drag it the way you would drag a map.
		var forward := Vector3(-sin(view_yaw), 0, -cos(view_yaw))
		var right := Vector3(cos(view_yaw), 0, -sin(view_yaw))
		var scale := cam_dist * 0.0021
		cam_focus -= (right * event.relative.x - forward * event.relative.y) * scale
		clamp_camera()
	elif event is InputEventMouseMotion and not line_draw.is_empty():
		var end = ground_point(event.position)
		if end != null: line_draw.to = end
		line_draw.on = event.position.distance_to(line_draw.screen) > 22.0 and line_draw.from.distance_to(line_draw.to) > 4.0
	elif event is InputEventMouseMotion and dragging:
		var rect := Rect2(drag_start, event.position - drag_start).abs()
		selection_box.position = rect.position
		selection_box.size = rect.size
		selection_box.show()

## Selects every one of your units of `unit`'s kind that is on screen (a double
## click); with `add`, on top of what is already selected.
func select_same_kind(unit: Dictionary, add := false) -> int:
	var view: Rect2 = get_viewport().get_visible_rect()
	var count := 0
	for u in units:
		if u.owner != 0 or u.dead or not u.node.is_visible_in_tree() or u.get("stowed", false) or u.has("convoy"):
			u.selected = false
			u.ring.visible = false
			continue
		var on_screen: bool = not camera.is_position_behind(u.node.global_position) and view.has_point(Picking.screen_centre(camera, u))
		var take: bool = u.key == unit.key and on_screen
		u.selected = take or (add and u.selected)
		if u.selected and take: count += 1
		u.ring.visible = u.selected
	select_building(null)
	return count

## The building whose walls or roof are under the cursor, or null for the streets and the ground beside it: orders go by this,
## so that a click near a town means that spot. (building_under, for selecting, takes the whole plot.)
func struck_building(screen: Vector2) -> Variant:
	var from := camera.project_ray_origin(screen)
	var dir := camera.project_ray_normal(screen)
	var best = null
	var nearest := INF
	for b in buildings:
		if b.dead or not is_instance_valid(b.get("root")) or not b.root.is_visible_in_tree(): continue
		var hit: Dictionary = wounds.meet(b, from, dir, 6000.0)
		if not hit.is_empty() and from.distance_to(hit.at) < nearest:
			nearest = from.distance_to(hit.at)
			best = b
	if best != null: return best
	for b in buildings:   # from high up a building is a few dots: its middle will do
		var middle: Vector3 = b.root.position + Vector3.UP * 2.0 if not b.dead else Vector3.ZERO
		if not b.dead and not camera.is_position_behind(middle) and camera.unproject_position(middle).distance_to(screen) < 9.0: return b
	return null

## The enemy or foreigner an order points at: a unit, or a building hit squarely.
func foe_under(screen: Vector2) -> Variant:
	var best = Picking.pick(camera, units.filter(func(u): return not u.dead and u.owner != 0 and (fog == null or fog.shows(u))), screen)
	if best != null: return best
	var b = struck_building(screen)
	return b if b != null and b.owner != 0 and (fog == null or fog.shows(b)) else null

func enemy_under(screen: Vector2) -> Variant:
	# (an enemy hidden by the fog of war cannot be clicked)
	var best = Picking.pick(camera, units.filter(func(u): return not u.dead and u.owner != 0 and (fog == null or fog.shows(u))), screen)
	if best == null:
		var b = building_under(screen)
		if b != null and b.owner != 0 and (fog == null or fog.shows(b)):
			return b
	return best

func _input(event: InputEvent) -> void:
	event = Keys.read(event)   # the player's own keys (keys.gd)
	# Modal buttons keep keyboard navigation; campaign shortcuts wait until closed.
	if hud != null and hud.modal_input_active():
		return
	if event is InputEventKey and get_viewport().gui_get_focus_owner() is LineEdit:
		if event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
			get_viewport().gui_get_focus_owner().release_focus()
			hud.close_windows()
			get_viewport().set_input_as_handled()
		return # Typing a building name must not trigger B/M/I or army orders.
	if event is InputEventKey and event.pressed and not event.echo and hud != null and hud.visible and hud.zoom_ui != null and not (menu != null and menu.get("_root") != null and menu._root.visible) and hud.zoom_ui.key(event):
		get_viewport().set_input_as_handled()   # drills and division orders (zoom_interface.gd)
		return
	if event is InputEventKey and event.pressed and event.physical_keycode == KEY_ESCAPE and order_mode!="":
		order_mode = ""
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_TAB and hud != null:
		hud.toggle_cabinet()   # the whole state at a glance
		get_viewport().set_input_as_handled()
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_B and missile_aim != "" and wmd != null and wmd.ops.choosable(missile_aim):
		wmd.ops.toggle_burst()  # while aiming a nuclear warhead: in the air or on the ground
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_B:
		hud.toggle_build()  # the build list (the skirmish demo is --battle only)
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_G:
		hud.toggle_diplomacy()
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_L and hud != null:
		hud.toggle_log()   # every message of the match
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_M:
		hud.toggle_panel("market")
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_I:
		hud.toggle_panel("intel")
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_T:
		hud.toggle_panel("territory")
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_N:
		hud.toggle_panel("works")   # great works, rebuilding, aid (with troops chosen up close, N is theirs: zoom_battle.gd)
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_K:
		hud.toggle_panel("defence")   # high command, divisions, veterans, the nuclear alert
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_P:
		hud.toggle_panel("ordnance")   # missiles (with troops chosen up close, P is theirs: zoom_battle.gd)
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_U:
		hud.toggle_panel("un")   # the United Nations
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_O and occupation != null:
		occupation.begin_zone()  # the next click marks an operational zone
	if event is InputEventKey and event.pressed and not event.echo and field_command != null and not (menu != null and menu.get("_root") != null and menu._root.visible):
		var mine: Array = units.filter(func(u): return u.selected and not u.dead and u.owner == 0)
		if event.physical_keycode >= KEY_1 and event.physical_keycode <= KEY_9 and not event.alt_pressed and not event.shift_pressed:
			if field_command.key(event.physical_keycode - KEY_0, event.ctrl_pressed):
				get_viewport().set_input_as_handled()
				return
		elif event.physical_keycode == KEY_H and not mine.is_empty():
			field_command.stop(mine)
		elif event.physical_keycode == KEY_V and not mine.is_empty():
			field_command.smoke(mine)
		elif event.physical_keycode == KEY_X and not mine.is_empty():
			field_command.fall_back(mine)
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_J:
		preload("res://scripts/airlift.gd").unload_selected(self)   # helicopters land their troops
		if selected_building != null and int(selected_building.owner) == 0:
			UrbanGarrison.evacuate(self, selected_building, false)   # a garrison leaves its building
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode in [KEY_F2, KEY_F3, KEY_F4] and map_lenses != null:
		map_lenses.toggle_mode({KEY_F2: 1, KEY_F3: 2, KEY_F4: 3}[event.physical_keycode])   # strategic map lenses (map_lenses.gd)
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_Z and world_view != null:
		world_view.toggle()   # between the battlefield and the whole world
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_Y:
		hud.toggle_research()
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F7 and hud != null and economy != null and not (photo != null and photo.active):
		hud.toggle_clear_view()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F8 and economy != null and preload("res://scripts/cheats.gd").allowed(self):
		economy.grant_test_resources()  # testing: plenty of everything
		hud.notice("Testing: +$100,000, every store filled (limits 99,999), +200 army capacity.")
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F10 and economy != null and preload("res://scripts/cheats.gd").allowed(self):
		hud.notice(preload("res://scripts/cheats.gd").everything(self))  # testing: all research, money and stores
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F1:
		hud.toggle_help()
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F6 and photo != null:
		photo.enter()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F5:
		saves.save("quicksave")
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F9:
		saves.load_slot("quicksave")
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_SPACE and hud != null and not (menu != null and menu._root != null and menu._root.visible):
		toggle_pause()
		get_viewport().set_input_as_handled()
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode in [KEY_EQUAL, KEY_KP_ADD, KEY_PLUS] and hud != null:
		change_speed(1)
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode in [KEY_MINUS, KEY_KP_SUBTRACT] and hud != null:
		change_speed(-1)
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
		if menu != null and menu._root != null and menu._root.visible:
			return   # the menu closes itself on Esc (menu.gd); opening it again here would undo that
		# Esc first cancels what is in progress and closes an open window; with
		# nothing to cancel or close it pauses (it used to pause over an open window).
		var busy: bool = placing != "" or transport_kind != "" or missile_aim != "" or not payload_pick.is_empty() or landing_aim or pickup_aim or selected_building != null
		var closed: bool = false if busy else hud.close_windows()
		if not busy and not closed and menu != null and menu._root != null:
			menu.open_pause()
			get_viewport().set_input_as_handled()   # the same press must not reach menu.gd and close it again
		cancel_missile()
		cancel_payload_transfer()
		cancel_landing()
		cancel_pickup()
		cancel_transport()
		cancel_placement()
		cancel_land_purchase()
		select_building(null)
		if occupation != null:
			occupation.cancel()

func make_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	info_layer = layer
	var panel := PanelContainer.new()
	panel.position = Vector2(76, 58)  # below the resource strip, beside the rail
	panel.visible = "--debug-hud" in OS.get_cmdline_user_args()  # the player's HUD is hud.gd
	var style := StyleBoxFlat.new()
	style.bg_color = Color("111f25e6")
	style.border_color = Color("a29269")
	style.set_border_width_all(1)
	style.set_content_margin_all(12)
	panel.add_theme_stylebox_override("panel", style)
	layer.add_child(panel)
	var column := VBoxContainer.new()
	panel.add_child(column)
	var title := Label.new()
	title.text = "DOMINION  /  NATIVE WORLD (seed %s, %s quality)" % [str(map.seed), quality]
	title.add_theme_font_size_override("font_size", 18)
	column.add_child(title)
	var hint := Label.new()
	hint.text = "Drag/click: select   Right click: move / attack   Ctrl+right: attack-move   B: battle demo\nWASD: pan   Wheel: zoom   Middle drag: turn   Shift+middle drag: move"
	column.add_child(hint)
	status = Label.new()
	column.add_child(status)
	selection_box = Panel.new()
	selection_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.6, 0.8, 0.4, 0.15)
	box.border_color = Color("cce58b")
	box.set_border_width_all(1)
	selection_box.add_theme_stylebox_override("panel", box)
	layer.add_child(selection_box)
	selection_box.hide()

# ---------------------------------------------------------------- benchmark

func start_benchmark() -> void:
	# Same drill as js/review.js: a 17x17 lattice at 4 m, every fourth an APC.
	for row in range(-8, 9):
		for col in range(-8, 9):
			if drill.size() >= bench_units:
				break
			var p := start + Vector3(col * 4, 0, row * 4)
			if height_at(p.x, p.z) < 0.5:
				continue
			var blocked := false
			for u in units:
				if Vector2(u.node.position.x, u.node.position.z).distance_to(Vector2(p.x, p.z)) < 3:
					blocked = true
					break
			if not blocked:
				drill.append(spawn_unit("apc" if drill.size() % 4 == 0 else "soldier", p, 0))
	for u in drill:
		u.selected = true
		u.ring.visible = true
	order_move(drill, start + Vector3(28, 0, 24))
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	bench_phase = 0

func hold_bench_camera() -> void:
	var p: Dictionary = BENCH_PHASES[bench_phase]
	var a: float = bench_elapsed * 0.6 if p.pan > 0 else 0.0
	cam_focus = start + Vector3(p.dx + cos(a) * p.pan, 0, p.dz + sin(a) * p.pan)
	cam_yaw = PI * 0.25
	cam_pitch = p.pitch
	cam_dist = p.dist
	cam_dist_target = p.dist

func benchmark_frame(delta: float) -> void:
	hold_bench_camera()
	drill_timer += delta
	if drill_timer > 8.0:
		drill_timer = 0
		drill_side = -drill_side
		order_move(drill, start + Vector3(28 * drill_side, 0, 24))
	bench_elapsed += delta
	if not bench_measuring:
		bench_warm += 1
		if bench_elapsed >= BENCH_WARMUP and bench_warm >= BENCH_WARMUP_FRAMES:
			bench_measuring = true
			bench_elapsed = 0
		return
	bench_frames.append(delta * 1000)
	bench_cpu.append((Performance.get_monitor(Performance.TIME_PROCESS) + Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000)
	var rid := get_viewport().get_viewport_rid()
	bench_gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
	bench_render_cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid) + RenderingServer.get_frame_setup_time_cpu())
	bench_calls += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	bench_primitives += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	if bench_elapsed < BENCH_DURATION:
		return
	var sorted := bench_frames.duplicate()
	sorted.sort()
	var n := sorted.size()
	var total := 0.0
	var hitches := 0
	for f in bench_frames:
		total += f
		if f > 33.4:
			hitches += 1
	var cpu := 0.0
	for c in bench_cpu:
		cpu += c
	var gpu := 0.0
	for g in bench_gpu:
		gpu += g
	var render_cpu := 0.0
	for r in bench_render_cpu:
		render_cpu += r
	bench_results.append({
		"phase": BENCH_PHASES[bench_phase].name, "fps": snappedf(n / (total / 1000.0), 0.1),
		"p50": snappedf(sorted[int(n * 0.5)], 0.1), "p95": snappedf(sorted[mini(n - 1, int(n * 0.95))], 0.1),
		"p99": snappedf(sorted[mini(n - 1, int(n * 0.99))], 0.1), "worst": snappedf(sorted[n - 1], 0.1),
		"hitches": hitches, "cpu": snappedf(cpu / n, 0.1), "gpu": snappedf(gpu / n, 0.1), "render_cpu": snappedf(render_cpu / n, 0.1),
		"calls": roundi(float(bench_calls) / n), "triangles": roundi(float(bench_primitives) / n), "frames": n,
	})
	bench_phase += 1
	bench_elapsed = 0
	bench_warm = 0
	bench_measuring = false
	bench_frames.clear()
	bench_cpu.clear()
	bench_gpu.clear()
	bench_render_cpu.clear()
	bench_calls = 0
	bench_primitives = 0
	if bench_phase < BENCH_PHASES.size():
		return
	bench_phase = -1
	var valid := true
	for r in bench_results:
		if r.frames < 120:
			valid = false
	var size := DisplayServer.window_get_size()
	var data := {
		"version": 1, "engine": "godot " + Engine.get_version_info().string, "scene": "world " + str(map.seed),
		"renderer": RenderingServer.get_current_rendering_method(), "date": Time.get_datetime_string_from_system(true),
		"quality": quality, "units": units.size(), "resolution": "%d×%d" % [size.x, size.y],
		"vsync": DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED,
		"gpu": RenderingServer.get_video_adapter_name(), "valid": valid, "phases": bench_results,
	}
	print("DOMINION benchmark ", JSON.stringify(data))
	if profiling:
		print("PROFILE  " + profile_report())
	DirAccess.make_dir_recursive_absolute("res://build")
	var out := FileAccess.open("res://build/world-bench-%s-%d.json" % [RenderingServer.get_current_rendering_method(), bench_units], FileAccess.WRITE)
	out.store_string(JSON.stringify(data, "  "))
	out.close()
	if "--quit-after-bench" in OS.get_cmdline_user_args():
		get_tree().quit()

# ---------------------------------------------------------------- screenshots

func capture_views() -> void:
	var coast := find_coast(start)
	var views := {
		"base": [start + Vector3(0, 0, 1), 115.0, 0.95, PI * 0.25],
		"units": [start + Vector3(8, 0, 20), 30.0, 0.55, PI * 0.25],
		"coast": [coast, 70.0, 0.55, PI * 0.25 + 0.6],
		"landscape": [start + Vector3(-60, 0, 40), 230.0, 0.42, PI * 0.25 - 0.4],
	}
	# Keep the home army on the move so the capture shows running and dust.
	order_move(units.filter(func(u): return u.owner == 0), start + Vector3(10, 0, 44))
	for view in views:
		var v: Array = views[view]
		cam_focus = v[0]
		cam_dist = v[1]
		cam_dist_target = v[1]
		cam_pitch = v[2]
		cam_yaw = v[3]
		for i in range(90):
			if view == "units":
				cam_focus = army_centre()
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		DirAccess.make_dir_recursive_absolute("res://build")
		get_viewport().get_texture().get_image().save_png("res://build/view-%s.png" % view)
	get_tree().quit()

func nearest_shore(from: Vector3) -> Vector3:
	for radius in range(0, 260, 10):
		for i in range(16):
			var a := i * TAU / 16.0
			var p := from + Vector3(cos(a), 0, sin(a)) * radius
			if height_at(p.x, p.z) < 0.0:
				return Vector3(p.x, 0.5, p.z)
			if radius == 0:
				break
	return from + Vector3(0, -1000, 0)  # far inland: surf out of earshot

func army_centre() -> Vector3:
	var sum := Vector3.ZERO
	var count := 0
	for u in units:
		if u.owner == 0:
			sum += u.node.position
			count += 1
	return sum / maxi(count, 1)

func find_coast(from: Vector3) -> Vector3:
	for radius in range(20, 400, 6):
		for i in range(24):
			var a := i * TAU / 24.0
			var p := from + Vector3(cos(a), 0, sin(a)) * radius
			if height_at(p.x, p.z) < 0.0:
				return p
	return from

# --feature-probe: average frame time with each expensive feature switched off
# in turn, from the base overview camera. Run with --no-vsync.
func feature_probe() -> void:
	cam_focus = start + Vector3(0, 0, 10)
	cam_dist = 110.0
	cam_dist_target = 110.0
	cam_pitch = 0.85
	var viewport := get_viewport()
	var plain := StandardMaterial3D.new()
	plain.albedo_color = Color("61784a")
	var terrain_material := terrain_node.material_override
	var configs := [
		["all features", func(on): pass],
		["no SSAO", func(on): env.ssao_enabled = on],
		["no shadows", func(on): sun.shadow_enabled = on],
		["no MSAA/FXAA", func(on):
			viewport.msaa_3d = Viewport.MSAA_2X if on else Viewport.MSAA_DISABLED
			viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if on else Viewport.SCREEN_SPACE_AA_DISABLED],
		["no fog/glow", func(on):
			env.fog_enabled = on
			env.glow_enabled = on],
		["plain terrain", func(on): for t in terrain_tiles: t.material_override = terrain_material if on else plain],
		["no sea", func(on): sea_node.visible = on],
		["no trees", func(on):
			for t in tree_nodes: t.visible = on],
		["no grass", func(on):
			for g in grass_nodes: g.visible = on],
		["no units", func(on):
			for u in units: u.node.visible = on],
		["no unit animation", func(on):
			for u in units:
				if u.player != null:
					u.player.active = on],
		["no unit shadows", func(on):
			for u in units:
				for m in u.node.find_children("*", "MeshInstance3D", true, false):
					m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF],
		["no health bars", func(on):
			if health_overlay != null: health_overlay.visible = on],
		["no effects", func(on): effects.visible = on],
		["no buildings", func(on):
			for b in buildings: b.root.visible = on],
	]
	var results := {}
	for config in configs:
		config[1].call(false)
		for i in range(40):
			await get_tree().process_frame
		var t0 := Time.get_ticks_usec()
		for i in range(90):
			await get_tree().process_frame
		results[config[0]] = snappedf((Time.get_ticks_usec() - t0) / 90000.0, 0.01)
		config[1].call(true)
	var all_off := func(on):
		for config in configs: config[1].call(on)
	all_off.call(false)
	for i in range(40):
		await get_tree().process_frame
	var t1 := Time.get_ticks_usec()
	for i in range(90):
		await get_tree().process_frame
	results["everything off"] = snappedf((Time.get_ticks_usec() - t1) / 90000.0, 0.01)
	all_off.call(true)
	print("DOMINION feature probe (ms per frame) ", JSON.stringify(results))
	get_tree().quit()

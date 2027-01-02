# Runs every automated test of the Godot game, one after another, and prints a
# table. A test fails if it reports FAIL, does not report PASS, times out, or
# prints any SCRIPT ERROR along the way (an error in code it happened to pass
# through). This runner tests the native Godot game.
# Usage:  powershell -ExecutionPolicy Bypass -File native\run-tests.ps1 [-Exported] [-Quick]
#   -Exported  runs the same tests against dist\DOMINION.exe (the built game)
#   -WindowedChecks  includes checks that need a graphics window
#   -TrafficSave     replays a specific saved match to verify civilian traffic
#   -Quick     skips the long ones (the 12-minute match and the AI war)
#   -Shard N -Shards M  runs only every M-th test starting at N (0-based), so M
#              machines can split the list (the GitHub Actions workflow does this)
#   -Only     comma-separated script names without .gd, e.g. save-integrity-check,grass-profile
#   -Godot     path to the Godot console executable (default: .local-tools)
param([switch]$Exported, [switch]$Quick, [switch]$WindowedChecks, [string]$TrafficSave, [int]$Shard = 0, [int]$Shards = 1, [string]$Godot = '', [string]$Only = '')
$ErrorActionPreference = 'Continue'
$repo = Split-Path -Parent $PSScriptRoot
$godot = if ($Godot) { $Godot } else { Join-Path $repo '.local-tools\godot\Godot_v4.7.2-stable_win64_console.exe' }
$exe = Join-Path $repo 'dist\DOMINION.exe'

$tests = @(
    @('grass layout and terrain normals', @('--script', 'res://tools/grass-profile.gd'), 'GRASS_PROFILE PASS', 180),
    @('climate fields across all maps', @('--script', 'res://tools/audit-landscape.gd'), 'LANDSCAPE PASS', 900),
    @('weather, lighting, wildlife and photography', @('--script', 'res://tools/audit-nature.gd'), 'AUDIT_NATURE PASS', 300),
    @('audio asset and channel coverage', @('--script', 'res://tools/audit-audio.gd'), 'AUDIT_AUDIO PASS', 300),
    @('secondary orders across the unit roster', @('--script', 'res://tools/audit-unit-secondary.gd'), 'AUDIT_UNIT-SECONDARY PASS', 900),
    @('building cards: refinery, mountain mine, reactor, railway storage, bank ceiling, embassies, hospitals', @('--script', 'res://tools/building-cards-check.gd'), 'BUILDING_CARDS PASS', 180),
    @('queued orders, supply links, trade and national powers', @('--script', 'res://tools/gameplay-regressions-check.gd'), 'GAMEPLAY_REGRESSIONS PASS', 240),
    @('road and rail traffic: the Settings switch, Defaults and the world flag', @('--script', 'res://tools/road-traffic-setting-check.gd'), 'ROAD_TRAFFIC_SETTING PASS', 120),
    @('flag colours: no two nations of one match share a colour (every pair, 200 rosters, the set-up itself)', @('--script', 'res://tools/colour-separation-check.gd'), 'COLOUR_SEPARATION PASS', 120),
    @('a big enclosed sea is a sea: coast for a shipyard on Inland Sea, Crown, Ten Isles, Archipelago', @('--script', 'res://tools/inland-sea-check.gd'), 'INLAND_SEA PASS', 600),
    @('arsenals match reality: who fields precision rocket artillery, jammers and loitering munitions', @('--script', 'res://tools/arsenal-reality-check.gd'), 'ARSENAL_REALITY PASS', 120),
    @('a loaded helicopter obeys its orders after idling; attack warnings need agents or a satellite', @('--script', 'res://tools/heli-order-check.gd'), 'HELI_ORDER PASS', 300),
    @('customer playtest: replacement orders cancel boarding, water and safe unloading retain passengers', @('--script', 'res://tools/customer-airlift-check.gd'), 'CUSTOMER_AIRLIFT PASS', 180),
    @('customer windows: navigation at three sizes, UN notices, shortcuts and live aircraft animation', @('--script', 'res://tools/customer-window-check.gd'), 'CUSTOMER_WINDOW PASS', 240),
    @('action wording: button help across menus, weapon roles, production versus launch, blocking reasons and unchanged actions', @('--script', 'res://tools/action-copy-check.gd'), 'ACTION_COPY PASS', 180),
    @('UN session invitations, full conference screen, live ballots, eligibility, outcomes and save restore', @('--script', 'res://tools/un-session-check.gd'), 'UN_SESSION PASS', 180),
    @('fish and gold: clickable deposits, construction actions, coastal reach, food / treasury output and supply gating', @('--script', 'res://tools/resource-use-check.gd'), 'RESOURCE_USE PASS', 180),
    @('28 arsenal dossiers, evidence-backed operators, new support / artillery / air-defence roles, production, live combat and save round trip', @('--script', 'res://tools/arsenal-diversity-check.gd'), 'ARSENAL_DIVERSITY PASS', 600),
    @('tools of war: engineers and minefields, mine clearing, field recovery, decoys, counter-battery radar, coastal anti-ship, AEW, electronic attack, submarine hunters, carriers, saves', @('--script', 'res://tools/war-tools-check.gd'), 'WAR_TOOLS PASS', 600),
    @('freighters that can be sunk, raiders and escorts, mines at sea', @('--script', 'res://tools/sea-trade-check.gd'), 'SEA TRADE PASS', 300),
    @('kits for units in service, false plans that draw an army away', @('--script', 'res://tools/refits-deception-check.gd'), 'REFITS_DECEPTION PASS', 300),
    @('ministers with more work, national companies, rivals that govern', @('--script', 'res://tools/state-check.gd'), 'STATE PASS', 300),
    @('a late match stays smooth and plays the same: remembered towns, ruins laid aside, routes rank by rank', @('--script', 'res://tools/late-speed-check.gd'), 'LATE_SPEED PASS', 300),
    @('starting era, wealth and blocs, own keys, text size, colours for the colour-blind', @('--script', 'res://tools/terms-keys-check.gd'), 'TERMS_KEYS PASS', 300),
    @('night, weather and mud in a fight, standing air patrols, the report at the end of a match', @('--script', 'res://tools/battle-weather-check.gd'), 'BATTLE_WEATHER PASS', 300),
    @('how units carry themselves: reverse gear, heavy turns, tracks, lorries, turrets, helicopters, aeroplanes, ships', @('--script', 'res://tools/movement-feel-check.gd'), 'MOVEMENT_FEEL_CHECK PASS', 180),
    @('heavy things nobody steers: recoil, grip, wrecks shoved aside, crashes, sinking ships, debris, collapse, wind', @('--script', 'res://tools/dead-weight-check.gd'), 'DEAD_WEIGHT_CHECK PASS', 240),
    @('soldiers and hulls as bodies: files on the march, round hulls and trees, flat under fire, thrown by a blast, a wreck that rolls on, trees pushed over', @('--script', 'res://tools/squad-motion-check.gd'), 'SQUAD_MOTION_CHECK PASS', 180),
    @('field works: troops in their trenches and bunkers, room by men, taking works down by order, stroke and card, saves', @('--script', 'res://tools/field-works-check.gd'), 'FIELD_WORKS PASS', 300),
    @('hundred matches: workers at great works, ships without a route, the edge of the map, panels at the top centre', @('--script', 'res://tools/hundred-fixes-check.gd'), 'HUNDRED_FIXES PASS', 240),
    @('fortifications: building, cover, obstacles against vehicles, breaching, mine lines, saves', @('--script', 'res://tools/fortifications-check.gd'), ' 0 failed', 300),
    @('strategic AI: who uses what, targeting, counter-drone, undersea sensing, surveillance, counter-disinformation, revenue, exports, the dead hand and its accidents, biosecurity, the second generation, saves, rivals and screens', @('--script', 'res://tools/ai-strategic-check.gd'), 'AI_STRATEGIC PASS', 600),
    @('practical AI: national evidence, research, validation, commissioning, compute budgets, live effects, diplomacy, rivals and saves', @('--script', 'res://tools/ai-applications-check.gd'), 'AI_APPLICATIONS PASS', 600),
    @('the six regional entities: national names, unit quality, Houthi missiles and launch sites, South Sudan helicopters, regime, plan, sanctions, treaties, generals', @('--script', 'res://tools/regional-entities-check.gd'), 'REGIONAL_ENTITIES PASS', 900),
    @('nation registry: one file per nation, saved order frozen, unique names, colours and portraits, every field present, columns match the registry', @('--script', 'res://tools/nation-registry-check.gd'), 'NATION_REGISTRY PASS', 120),
    @('regional leaders: PNG portraits, face crops, HUD badges and legacy authority labels', @('--script', 'res://tools/regional-portraits-check.gd'), 'REGIONAL_PORTRAITS PASS', 120),
    @('eras ask nothing abroad (no trade routes, no share of the land); the Testing tools switch, Cheats button, screen and actions', @('--script', 'res://tools/cheat-tools-check.gd'), 'CHEAT_TOOLS PASS', 600),
    @('six new regional identities, escrow contracts, national research, restricted arsenals and old indices', @('--script', 'res://tools/regional-factions-check.gd'), 'REGIONAL_FACTIONS PASS', 600),
    @('troop transports: the landing ship, troops walking to a ship and boarding it, landing from the coast and from open water, Land at, helicopters taking a crowd, losses and saves', @('--script', 'res://tools/transports-check.gd'), 'TRANSPORTS PASS', 900),
    @('real prices and squads: a market of its own for every nation, suppliers, interceptors, training, squads produced, thinned and replaced, the market window', @('--script', 'res://tools/prices-squads-check.gd'), 'PRICES_SQUADS PASS', 300),
    @('balance: value for price of every armed unit, the corrections hold and apply once', @('--script', 'res://tools/balance-check.gd'), 'BALANCE PASS', 300),
    @('rival towns: compact, no gaps or lone arms after fourteen minutes of building', @('--script', 'res://tools/ai-city-check.gd'), 'AI_CITY PASS', 900),
    @('order marks: the flag where units were sent, one per group, green red amber, going when they arrive', @('--script', 'res://tools/order-marks-check.gd'), 'ORDER_MARKS PASS', 300),
    @('a strike in one step: a weapon in store loads and fires by itself, called off, saved, too far in words, the Missiles window, what a silo or a battery reaches', @('--script', 'res://tools/strike-check.gd'), 'STRIKE_CHECK PASS', 300),
    @('which ship of which nation fires a nuclear or a hypersonic missile: now, after Future Arsenal, by rivals, loaded and fired', @('--script', 'res://tools/sea-launch-check.gd'), 'SEA_LAUNCH_CHECK PASS', 300),
    @('messages: urgent ones open a card, the rest join one icon a subject, small news only in the log, cards take turns, the Everything setting', @('--script', 'res://tools/messages-check.gd'), 'MESSAGES PASS', 300),
    @('situation report: merged hits and losses, warnings only from intelligence, banner, window, unread count, battle report', @('--script', 'res://tools/sitrep-check.gd'), 'SITREP PASS', 300),
    @('national statistics: releases, exact own figures, estimates with an error that shrinks with intelligence, ranking, headline, tab, saves', @('--script', 'res://tools/stats-check.gd'), 'STATS PASS', 900),
    @('espionage teams: several agents on one operation and several operations on one nation, odds, cost, exposure, losses, recall and saves', @('--script', 'res://tools/espionage-teams-check.gd'), 'ESPIONAGE_TEAMS PASS', 300),
    @('rivals at sea: a war across water: shipyard on the coast, a fleet, landing ships loaded and escorted, troops put ashore, sorties', @('--script', 'res://tools/ai-navy-check.gd'), 'AI_NAVY PASS', 2700),
    @('sixteen points: sovereignty over harbours and offshore works, fishing platform, land gas and the cold winter, the research tree, demolish and replace, standing units, a spy by name, the UN agencies, the Veterans text, the birds', @('--script', 'res://tools/fixes-1019-check.gd'), 'FIXES_1019 PASS', 900),
    @('the report of 2026-10-20: a carrier stands off and its jets strike, a submarine offers only its own missiles, air-launched missiles from a parked jet, nuclear launches from the strategic complex, sanctions on the card, troops aboard shown, short briefs', @('--script', 'res://tools/fixes-1020-check.gd'), 'FIXES_1020 PASS', 600),
    @('alpha build: version and label, About, problem report, hidden testing tools, saves checked before loading, an earlier save loads', @('--script', 'res://tools/alpha-check.gd'), 'ALPHA PASS', 600),
    @('audit of every control: 80+ surfaces and tabs, every enabled button pressed (no error, no dead button without a reason)', @('--script', 'res://tools/audit-ui.gd'), 'AUDIT_UI PASS', 1500),
    @('audit of every unit: definition, class plausibility, training, nations, model, combat, friendly fire, orders', @('--script', 'res://tools/audit-units.gd'), 'AUDIT_UNITS PASS', 1500),
    @('audit of every building: definition, site, finish, what it provides, what it trains, demolish, save', @('--script', 'res://tools/audit-buildings.gd'), 'AUDIT_BUILDINGS PASS', 900),
    @('audit of every missile: launcher, launch, flight, effect, who may field it, the launcher message', @('--script', 'res://tools/audit-missiles.gd'), 'AUDIT_MISSILES PASS', 900),
    @('audit of every discovery: definition, tree walk, stated effects, effects seen in play, researched for real', @('--script', 'res://tools/audit-research.gd'), 'AUDIT_RESEARCH PASS', 900),
    @('audit of the world: 28 national powers, 16 espionage operations, UN measures, world events, crises, victory paths, diplomacy', @('--script', 'res://tools/audit-world.gd'), 'AUDIT_WORLD PASS', 1500),
    @('audit of every text: no years, British spelling, no leaked placeholders, lengths; 1,100 definitions and reasons and the scripts messages', @('--script', 'res://tools/audit-text.gd'), 'AUDIT_TEXT PASS', 900),
    @('crew kit on the vehicles: every load in its place, off the panels, the commander ducks in a fight', @('--script', 'res://tools/stowage-check.gd'), 'STOWAGE PASS', 300),
    @('vehicle models (glb): found by the nations own name, turret, wheels, muzzle, real size, gun lift and kick, track pads, wreck, the kit tank for nations without one', @('--script', 'res://tools/vehicle-model-check.gd'), 'VEHICLE_MODEL PASS', 300),
    @('every armoured vehicle model of the roster: parts, wheels or tracks, size, muzzle, wreck, which nations have one', @('--script', 'res://tools/vehicle-roster-check.gd'), 'VEHICLE_ROSTER PASS', 900),
    @('filmed effects: every flipbook sheet loads, blasts on ground, air and sea, dust, looping wreck flames, frames run and end', @('--script', 'res://tools/fx-flipbook-check.gd'), 'FX_FLIPBOOK PASS', 300),
    @('aircraft and helicopters by their real types: figures for every nation, combat radius, weapons for the target, breaking away, forward base, field landing, frigate and carrier decks, tankers, saves', @('--script', 'res://tools/aircraft-check.gd'), 'AIRCRAFT PASS', 300),
    @('the aircraft carrier: one reach (the combat radius of her aircraft) everywhere, the wing shown, strike in reach and not beyond, orders-only, recall, replacement for a lost aircraft, stand-off, saved wing', @('--script', 'res://tools/carrier-check.gd'), 'CARRIER PASS', 600),
    @('what can exist: buildings train what belongs, sites refused where they cannot stand, cargo, weapons vs targets, orders of class in the real world, orders the terrain forbids, a ten-minute soak with physical invariants', @('--script', 'res://tools/audit-physics.gd'), 'AUDIT_PHYSICS PASS', 1800),
    @('the attack order for every armed unit: it hurts the enemy in reach, and closes in or stands off by design when it is out of reach', @('--script', 'res://tools/audit-orders.gd'), 'AUDIT_ORDERS PASS', 1800),
    @('national crises: lost power, farms, homes and industry bring recession, blackouts, inflation, debt, default, protest, a fallen government, condemnation; GDP with no floor; the statistics overview', @('--script', 'res://tools/crisis-check.gd'), 'CRISIS PASS', 600),
    @('every nation as in life, player and rival: reactors, coasts, railways, fleets, programmes on order, no discovery that cannot be finished, the selection screen agrees', @('--script', 'res://tools/real-nations-check.gd'), 'REAL_NATIONS PASS', 300),
    @('what each nation really has: no chip fab, data centre or reactor without that industry, no HIMARS or submarine for militias or landlocked states, compute goal asks universities instead', @('--script', 'res://tools/national-industry-check.gd'), 'NATIONAL_INDUSTRY PASS', 600),
    @('who can really use AI and the bomb: national AI ceilings, no nuclear release, tension or escalation threats without nuclear weapons', @('--script', 'res://tools/national-realism-check.gd'), 'NATIONAL_REALISM PASS', 900),
    @('the era ladder: what opens in each era, for you and rivals; research and era goals never blocked; Sandbox and old saves open', @('--script', 'res://tools/progression-check.gd'), 'PROGRESSION PASS', 600),
    @('the sea economic zone: rigs on sea fields, rival waters, fish and extractor hints, contractors, gas output', @('--script', 'res://tools/offshore-check.gd'), 'OFFSHORE PASS', 300),
    @('a living world: smoke, the seasons'' snow, birds, order rings, torn-cloud battle smoke, slim unit bars', @('--script', 'res://tools/life-check.gd'), 'LIFE PASS', 400),
    @('construction progress, travelling crew and waiting-worker feedback', @('--script', 'res://tools/construction-feedback-check.gd'), 'CONSTRUCTION_FEEDBACK: 22 checks, 0 failures', 300),
    @('building sites: materials handed back, turned buildings, press-drag placement, dragged defence lines, workers mending buildings', @('--script', 'res://tools/construction-check.gd'), 'CONSTRUCTION_CHECK: 19 checks, 0 failures', 600),
    @('floating resource markers, camera angles and current-click offshore placement', @('--script', 'res://tools/resource-marker-check.gd'), 'RESOURCE_MARKER: 39 checks, 0 failures', 300),
    @('report follow-up: unit roles, quieter resources, sealed pine crowns, guide actions, diplomacy feedback and adaptive music', @('--script', 'res://tools/report-polish-check.gd'), 'REPORT_POLISH PASS', 600),
    @('fourth settlement and continued play across 28 factions and all 24 maps', @('--script', 'res://tools/campaign-expansion-check.gd'), 'EXPANSION PASS', 2400),
    @('decorative wrecks: dense piles, map limits, age, gradual cleanup and live-unit safety', @('--script', 'res://tools/wreck-cleanup-check.gd'), 'WRECK_CLEANUP PASS', 180),
    @('continue after victory or defeat: simulation, diplomacy, territory and saves', @('--script', 'res://tools/post-victory-check.gd'), 'POST_VICTORY PASS', 240),
    @('playtest fixes: Esc, Space pause, speed keys, the common opening, one notice per message, the beginner guide', @('--script', 'res://tools/ux-fixes-check.gd'), 'UX_FIXES PASS', 240),
    @('22 national rosters, new combat roles, aircraft service and save round trip', @('--script', 'res://tools/force-roster-check.gd'), 'FORCE_ROSTER PASS', 240),
    @('floating window input, queued alerts, resize, UI scaling and munition portraits', @('--script', 'res://tools/windows-portraits-check.gd'), 'WINDOWS_PORTRAITS PASS', 240),
    @('UN Council, Assembly, consent, humanitarian access, future members and saves', @('--script', 'res://tools/un-check.gd'), 'UN_CHECK PASS', 240),
    @('national arsenals, future programmes, payload launch platforms and new country metadata', @('--script', 'res://tools/arsenal-check.gd'), 'ARSENAL_CHECK PASS', 240),
    @('the AI industry: chips by nation, AI systems as the end product, the weapons that carry AI in life and those that never do, services and sales, rivals, saves, screens', @('--script', 'res://tools/ai-industry-check.gd'), 'AI_INDUSTRY PASS', 300),
    @('electricity: grids, lines cut and mended, dark cities, shortage, fuel by nation, rivals, saves, a new town', @('--script', 'res://tools/electricity-check.gd'), 'ELECTRICITY PASS', 300),
    @('What AI does for a country', @('--script', 'res://tools/ai-effects-check.gd'), 'AI_EFFECTS PASS', 300),
    @('artificial intelligence: compute, data centres, AI levels, autonomy doctrine and incidents, seekers, fusion cell, AI cyber, rivals, saves', @('--script', 'res://tools/ai-check.gd'), 'AI_CHECK PASS', 600),
    @('artificial intelligence 2: AI economy and retraining, chip controls, smuggling and the shortage, AI analysis, influence, model theft, loyal wingmen, battle management, treaties', @('--script', 'res://tools/ai2-check.gd'), 'AI2_CHECK PASS', 600),
    @('artificial intelligence 3: automated early warning and false alarms, the AGI project, safety, runaway AI, the race, sabotage, the victory', @('--script', 'res://tools/ai3-check.gd'), 'AI3_CHECK PASS', 600),
    @('nuclear weapons in use: launch count, air and ground bursts, the travelling front, lost stores, convoys, warnings, saves', @('--script', 'res://tools/nuclear-ops-check.gd'), 'NUCLEAR_OPS PASS', 300),
    @('strategic logistics: flight range, rebase, production, local payloads, port loading, save migration', @('--script', 'res://tools/strategic-logistics-check.gd'), 'STRATEGIC_LOGISTICS PASS', 240),
    @('operational war costs: fuel, ammunition, interceptors, air sorties and saves', @('--script', 'res://tools/war-costs-check.gd'), 'WAR_COSTS PASS', 240),
    @('thirteen additional leader portraits: unique PNGs and face crops', @('--script', 'res://tools/additional-portraits-check.gd'), 'Additional portraits: 158 checks, 0 failures', 120),
    @('city, offshore, market and air defence upgrades', @('--script', 'res://tools/city-upgrade-check.gd'), 'CITY_UPGRADE_TEST PASS', 180),
    @('smoke', @('res://main.tscn', '--', '--smoke-test'), 'DESKTOP_SMOKE_PASS', 120),
    @('navigation', @('--', '--nav-test'), 'NAV_TEST PASS', 180),
    @('camera', @('--', '--camera-test'), 'CAMERA_TEST PASS', 180),
    @('movement physics', @('--', '--motion-test'), 'MOTION_TEST PASS', 180),
    @('slope contact, fragments, water and impact marks', @('--script', 'res://tools/impact-ground-check.gd'), 'IMPACT_GROUND PASS', 60),
    @('vehicles, footsteps, warnings and shots are heard over the music', @('--script', 'res://tools/audio-balance-check.gd'), 'AUDIT_AUDIO_BALANCE PASS', 300),
    @('battle sounds: no take twice running, near and far takes, sound after sight, blasts by size, water, debris, towns and hills ring', @('--script', 'res://tools/battle-sound-check.gd'), 'AUDIT_BATTLE_SOUND PASS', 300),
    @('local masking, wildlife, distance and voice limits', @('--script', 'res://tools/sound-priority-check.gd'), 'AUDIT_MASKING PASS', 300),
    @('how things move: turn rates and bank of aircraft, helicopter momentum, bounded climb, the fall of a shot-down craft, a ship''s mass and helm, tracked pivot against wheeled arc, missile speed', @('--script', 'res://tools/physics-check.gd'), 'PHYSICS_CHECK PASS', 900),
    @('firepower template: every weapon and missile has a munition profile, sound profiles, smooth fall-off, fragments, shove by warhead, air bursts and roads, custom bursts', @('--script', 'res://tools/firepower-check.gd'), 'FIREPOWER_CHECK PASS', 600),
    @('gunfire: every armed unit fires a gun or a flight of its own with a sound that exists, every flight starts at its muzzle and ends on its mark, a burst does the damage of one shot, even trails, flares, clean-up', @('--script', 'res://tools/gunfire-check.gd'), 'GUNFIRE PASS', 600),
    @('missiles as in life: real ranges by nation, launches refused beyond them, each kind''s own way of flying, interceptors that fly to meet it, magazines, the radar horizon, Iron Dome against rockets, saves', @('--script', 'res://tools/missiles-real-check.gd'), 'MISSILES_REAL_CHECK PASS', 600),
    @('explosion looks: every look built from known layers and films, every munition and warhead names one and plays it, craters, air and sea, spall direction, delays, clean-up, Low', @('--script', 'res://tools/explosion-check.gd'), 'EXPLOSION_CHECK PASS', 600),
    @('battle dynamics', @('--', '--battle-test'), 'BATTLE_TEST PASS', 300),
    @('armoured column driving', @('--', '--convoy-test'), 'CONVOY_TEST PASS', 240),
    @('armour through city streets, workers finish sites', @('--', '--city-test'), 'CITY_TEST PASS', 400),
    @('shipyards on the coast launch warships; cancelling refunds', @('--script', 'res://tools/naval-check.gd'), 'NAVAL_TEST PASS', 240),
    @('the whole research tree can be completed', @('--script', 'res://tools/research-complete-check.gd'), 'RESEARCH_COMPLETE PASS', 300),
    @('air defence, artillery range, bunkers', @('--script', 'res://tools/combat-rules-check.gd'), 'COMBAT_RULES PASS', 240),
    @('soldiers: cover, pinned by fire, the wounded and their rescue, surrender, prisoners', @('--script', 'res://tools/soldiers-check.gd'), 'SOLDIERS PASS', 400),
    @('field command: number-key groups, routes, smoke, falling back, armour facing, broken tracks', @('--script', 'res://tools/field-command-check.gd'), 'FIELD_COMMAND PASS', 400),
    @('supply lorries: stores, ambushes, escorts, raids, saves', @('--script', 'res://tools/convoys-check.gd'), 'CONVOYS PASS', 400),
    @('defence and front line matches: waves, sectors, winning, saves', @('--script', 'res://tools/game-modes-check.gd'), 'GAME_MODES PASS', 500),
    @('idle troops answer a fight beside them, not one far off or while on the move', @('--script', 'res://tools/assist-check.gd'), 'ASSIST PASS', 400),
    @('the in-game menus: strip, screen buttons and keys, every tab, build list, selections, help, pause menu, Esc, double click', @('--script', 'res://tools/menus-check.gd'), 'MENUS PASS', 600),
    @('long marches round lakes and ridges, across the island', @('--script', 'res://tools/route-check.gd'), 'ROUTE_TEST PASS', 900),
    @('trade ships on every route at a merchant ship pace; shipping sabotage', @('--script', 'res://tools/trade-check.gd'), 'TRADE_TEST PASS', 240),
    @('modern warfare: drones, jamming, active protection, lasers, interception odds, ruins', @('--script', 'res://tools/modern-warfare-check.gd'), 'MODERN_WARFARE PASS', 600),
    @('about 100 checks on the modern units and each nation''s own weapons', @('--script', 'res://tools/units-100.gd'), 'UNITS_100 PASS', 1200),
    @('about 100 checks on the new weapons in live combat', @('--script', 'res://tools/weapons-live-100.gd'), 'WEAPONS_LIVE PASS', 2400),
    @('every nation strengths and weaknesses: economy, science, military, diplomacy', @('--script', 'res://tools/national-profile-check.gd'), 'NATIONAL_PROFILE PASS', 600),
    @('the newer factions weapons and every nation political power', @('--script', 'res://tools/faction-powers-check.gd'), 'FACTION_POWERS PASS', 900),
    @('national policies: sanctions, bans, cuts, guarantees and contracts stay until lifted, for you and rivals', @('--script', 'res://tools/national-policies-check.gd'), 'NATIONAL_POLICIES PASS', 300),
    @('ten additional nations: production, combat, powers, AI and persistence', @('--script', 'res://tools/additional-factions-check.gd'), 'ADDITIONAL_FACTIONS PASS', 900),
    @('additional nations: resource boundaries, interrupted powers, cargo and saved cooldowns', @('--script', 'res://tools/additional-factions-100.gd'), 'ADDITIONAL_FACTIONS_100 PASS', 300),
    @('about 100 checks playing on every map', @('--script', 'res://tools/gameplay-maps-100.gd'), 'GAMEPLAY_MAPS PASS', 7200),
    @('fifty checks on playing the game: placement, selection, commands, panels, workers, groups', @('--script', 'res://tools/gameplay-ui-50.gd'), 'GAMEPLAY_UI PASS', 1800),
    @('49 customer checks: reversible graphics, input, guide, layouts, save recovery and diplomacy', @('--script', 'res://tools/customer-review-49.gd'), 'CUSTOMER_REVIEW PASS', 300),
    @('100 second-round customer checks: modal input, end screens, research feedback, logs and national panels', @('--script', 'res://tools/customer-round2-100.gd'), 'CUSTOMER_ROUND2: 100 checks, 0 failures', 300),
    @('100 third-round customer checks: lapsing letters, war and quit confirmations, music, spelling, hover names, idle workers, damage tags, seasons, saves', @('--script', 'res://tools/customer-round3-100.gd'), 'CUSTOMER_ROUND3 PASS', 600),
    @('100 fourth-round customer checks: contextual orders, selection, hull hover, help, mute, defaults, research and campaign continuation', @('--script', 'res://tools/customer-round4-100.gd'), 'CUSTOMER_ROUND4: 100 checks, 0 failures', 600),
    @('Save Game preserves other campaigns, timestamp collisions and failed storage', @('--script', 'res://tools/campaign-save-check.gd'), 'CAMPAIGN_SAVE: 4 checks, 0 failures', 120),
    @('a third hundred gameplay checks: rivals on their own, match settings, missiles, spies, trade, bunkers, air bases, disk saves', @('--script', 'res://tools/gameplay-deep-100.gd'), 'GAMEPLAY_DEEP PASS', 2400),
    @('about 100 gameplay checks over time: economy, building, training, research, land, supply, war, trade, saves', @('--script', 'res://tools/gameplay-live-100.gd'), 'GAMEPLAY_LIVE PASS', 1800),
    @('about 100 gameplay checks: every building, unit, research, market, diplomacy, spies, missiles, land, roads, saves', @('--script', 'res://tools/gameplay-100.gd'), 'GAMEPLAY_100 PASS', 1500),
    @('nine factions: leaders, roster, doctrines and save identity', @('--script', 'res://tools/factions-check.gd'), 'FACTIONS_TEST PASS', 240),
    @('the wheel from the battlefield to the whole world: zoom, counters and orders, nations and their cards, fog, the way back', @('--script', 'res://tools/world-view-check.gd'), 'WORLD_VIEW PASS', 300),
    @('squad drills: cover, flanking, suppression, ambush, broken parts, full retreat', @('--script', 'res://tools/combat-drills-check.gd'), 'COMBAT_DRILLS PASS', 300),
    @('the theatre and the world: towns taken, provinces, occupation, mayors, divisions, home politics, crises, peace terms, staged espionage, saves', @('--script', 'res://tools/theatre-check.gd'), 'THEATRE PASS', 400),
    @('the country a nation starts with: one city, or capital, cities and villages by their real names, roads, equal shares, eras, purse, saves, from scratch', @('--script', 'res://tools/homeland-check.gd'), 'HOMELAND CHECK OK', 600),
    @('people and government: who lives where, migration, flight, regions and mayors, budget day, a capital that falls', @('--script', 'res://tools/regions-check.gd'), 'REGIONS CHECK OK', 300),
    @('the late game: great works in stages, overruns, the Games, towns rebuilt, aid abroad, the rivals doing the same, saves', @('--script', 'res://tools/late-game-check.gd'), 'LATE-GAME PASS', 300),
    @('the world in peacetime: blocs, treaties, mediation, disasters, peacekeepers, exercises, the rivals doing the same, saves', @('--script', 'res://tools/geopolitics-check.gd'), 'GEOPOLITICS PASS', 300),
    @('the high command: four posts, schools with a price, the chief''s measure, truth and flattery, fame, the rivals'' generals, saves', @('--script', 'res://tools/high-command-check.gd'), 'HIGH-COMMAND PASS', 300),
    @('divisions, air wings and fleets: formed of selected units with a commander in one step, what each gives, the reserve, deputies, transports, rivals, saves', @('--script', 'res://tools/divisions-check.gd'), 'DIVISIONS PASS', 300),
    @('operations and wars: one aim, limits, four answers, no town taken, rivals by their policy, the choice put to you, saves', @('--script', 'res://tools/operations-check.gd'), 'PASS operations-check', 300),
    @('a world like the real one: no war without a cause, quarrels that grow and are settled, truces, policies abroad and at home, forbidden weapons, armed groups, saves', @('--script', 'res://tools/world-order-check.gd'), 'PASS world-order-check', 300),
    @('rivals use what you can: army, towns chosen and held, raids, landings, terms, sanctions, promises, ultimatums, blockades, saves', @('--script', 'res://tools/rivals-check.gd'), 'RIVALS PASS', 300),
    @('no window flickers, jumps or is rebuilt while time runs', @('--script', 'res://tools/steady-check.gd'), 'Steady screen: PASS', 300),
    @('menus leave the land in sight: what share of the screen every window, card and bar covers', @('--script', 'res://tools/room-check.gd'), 'Room: PASS', 300),
    @('a young nation fills its homes, a grown one pays for its services, a cut road makes nobody vanish, rival armies grow', @('--script', 'res://tools/young-nation-check.gd'), 'YOUNG_NATION PASS', 240),
    @('the interface of each zoom level: what shows where, no overlaps, every button', @('--script', 'res://tools/zoom-interface-check.gd'), 'ZOOM_INTERFACE PASS', 300),
    @('clear letters, one budget that adds up, a wheel that stays in its list', @('--script', 'res://tools/reading-check.gd'), 'READING_CHECK PASS', 300),
    @('the game explains itself: a frame that never moves, what needs you, six orders, why each figure is what it is, screens that open, first steps', @('--script', 'res://tools/clarity-check.gd'), 'CLARITY PASS', 300),
    @('a new match on another map after the largest one', @('--script', 'res://tools/map-change-check.gd'), 'MAP_CHANGE PASS', 400),
    @('nothing the graphics card first meets in the middle of play', @('--script', 'res://tools/first-sight-check.gd'), 'FIRST_SIGHT PASS', 400),
    @('map picker: previews, capacities and campaign selection', @('--script', 'res://tools/map-picker-check.gd'), 'MAP_PICKER_TEST PASS', 180),
    @('5-10 map regions: space, resources, passages and reproducible seeds', @('--script', 'res://tools/map-capacity-check.gd'), 'MAP_CAPACITY_TEST PASS', 600),
    @('matches of two to nine nations, each rival at its own difficulty; the New Game picker', @('--script', 'res://tools/nations-setup-check.gd'), 'NATIONS_SETUP PASS', 2400),
    @('real-world maps: each nation at its real capital, the seas and mountains where they are on Earth', @('--script', 'res://tools/real-maps-check.gd'), 'REAL_MAPS PASS', 900),
    @('100 checks on the five newest maps: as generated and played at full count, their geography, rivals, saves', @('--script', 'res://tools/new-maps-100.gd'), 'NEW_MAPS PASS', 2400),
    @('choosing where each nation starts: regions, placement on every kind of map, the New Game pickers, saves', @('--script', 'res://tools/start-choice-check.gd'), 'START_CHOICE PASS', 900),
    @('100 more checks on choosing where each nation starts: every region of every map, rules, real capitals, the screen, matches', @('--script', 'res://tools/start-choice-100.gd'), 'START_CHOICE_100 PASS', 2400),
    @('the testing cheat: every era, all your research, money and stores; another nation''s technology stays theirs', @('--script', 'res://tools/cheat-check.gd'), 'CHEAT PASS', 900),
    @('Iraq, Syria and Afghanistan: what each fields, researches and builds, their powers and units, the rivals', @('--script', 'res://tools/three-nations-check.gd'), 'THREE_NATIONS PASS', 1500),
    @('every map loads: capitals linked by land, resources, ships at sea', @('--script', 'res://tools/maps-check.gd'), 'MAPS_TEST PASS', 1500),
    @('thirty checks on a nine-nation match: wars, a march across Pangaea, treaties, spies, missiles, saves, victory', @('--script', 'res://tools/gameplay-nine-30.gd'), 'GAMEPLAY_NINE PASS', 1200),
    @('every nation fields only its own technology (2025-26), rivals too', @('--script', 'res://tools/nation-tech-check.gd'), 'NATION_TECH PASS', 900),
    @('cars, lorries and trains on roads and railways', @('--script', 'res://tools/road-traffic-check.gd'), 'ROAD_TRAFFIC PASS', 400),
    @('performance budgets: loading, steps, AI, routes, battle, saves, memory', @('--script', 'res://tools/performance-check.gd'), 'PERFORMANCE PASS', 900),
    @('a hundred checks: each of the nine nations played, and a six-nation Pangaea match', @('--script', 'res://tools/gameplay-nations-100.gd'), 'GAMEPLAY_NATIONS PASS', 3000),
    @('a hundred more: every map at full strength, and air, sea, missiles, supply, people, market, spies, alliances, repairs, defeat', @('--script', 'res://tools/gameplay-campaign-100.gd'), 'GAMEPLAY_CAMPAIGN PASS', 5000),
    @('the match pace slows the whole world together; the camera keeps its speed', @('--script', 'res://tools/pace-check.gd'), 'PACE PASS', 240),
    @('the New Game sheet offers every map its full count of rivals', @('--', '--setup-test'), 'SETUP_TEST PASS', 240),
    @('thirty bug hunts: twice, dead, out of bounds, no money, nonsense input, old saves', @('--script', 'res://tools/bugs-30.gd'), 'BUGS_30 PASS', 300),
    @('exact production refunds and saved live missiles, sanctions, EMP and defence cooldowns', @('--script', 'res://tools/gameplay-state-audit.gd'), 'GAMEPLAY_STATE_AUDIT PASS', 300),
    @('graphics levels: complete, reversible, chosen for the computer and lowered when it is slow', @('--script', 'res://tools/graphics-levels-check.gd'), 'GRAPHICS LEVELS PASS', 180),
    @('every unit model is drawn in few pieces (import/weld_unit.gd)', @('--script', 'res://tools/weld-check.gd'), 'WELD PASS', 300),
    @('settings are saved and restored', @('--script', 'res://tools/settings-check.gd'), 'SETTINGS_TEST PASS', 180),
    @('edge, coastal and hemmed-in sites get built; shipyard counts for research', @('--script', 'res://tools/edge-build-check.gd'), 'EDGE_BUILD PASS', 400),
    @('town streets: joined between blocks, furnished, kept by units, nothing rolled on the war''s dice', @('--script', 'res://tools/town-streets-check.gd'), 'TOWN_STREETS PASS', 400),
    @('troops stand where they are sent and a town falls only to an order: clicks beside a city, Enter building, Take town, peace, clashes, divisions, rivals, saves', @('--script', 'res://tools/town-orders-check.gd'), 'TOWN_ORDERS PASS', 400),
    @('town in war: houses fall, rise and are mended one by one, blocks change hands', @('--script', 'res://tools/town-war-check.gd'), 'TOWN_WAR PASS', 400),
    @('towns: land from residents, city accounts, roads between town halls, overland trade', @('--script', 'res://tools/towns-check.gd'), 'TOWNS_TEST PASS', 400),
    @('borders, passage and operational zones', @('--', '--border-test'), 'BORDER_TEST PASS', 400),
    @('clearing trees and resources for a building', @('--', '--site-test'), 'SITE_TEST PASS', 200),
    @('clicking any part of a unit selects it', @('--', '--pick-test'), 'PICK_TEST PASS', 200),
    @('land: build in your territory, buy unclaimed land, territorial waters', @('--', '--land-test'), 'LAND_TEST PASS', 200),
    @('ships sail round the island', @('--', '--sea-test'), 'SEA_TEST PASS', 600),
    @('state: far production, market, AI builds an economy', @('--', '--state-test'), 'STATE_TEST PASS', 400),
    @('airfield slots, landing and takeoff', @('--', '--airbase-test'), 'AIRBASE_TEST PASS', 240),
    @('firm diplomacy: protest, warnings, ultimatums', @('--script', 'res://tools/firm-diplomacy-check.gd'), 'FIRM_DIPLOMACY PASS', 180),
    @('a hundred economy checks: stores, citizens, food, taxes, mines, market, trade routes, rivals, army cost, buildings, towns, saves', @('--script', 'res://tools/economy-100.gd'), 'ECONOMY_100 PASS', 900),
    @('economy', @('--', '--economy-test'), 'ECONOMY_TEST PASS', 240),
    @('combat (every weapon)', @('--', '--combat-test'), 'COMBAT_TEST PASS', 400),
    @('combat fixes and aircraft service', @('--', '--combat-regression'), 'COMBAT_REGRESSION PASS', 180),
    @('naval recovery, repairs and diplomacy', @('--', '--polish-test'), 'POLISH_TEST PASS', 180),
    @('campaign maps, players and leaders', @('--', '--campaign-test'), 'CAMPAIGN_TEST PASS', 180),
    @('new campaign and map reload flow', @('--script', 'res://tools/campaign-flow-check.gd'), 'CAMPAIGN FLOW PASS', 180),
    @('air and sea', @('--', '--air-sea-test'), 'AIR_SEA_TEST PASS', 240),
    @('a hundred diplomacy checks: war and peace, treaties, letters, leader contacts, firm language, operations, passage', @('--script', 'res://tools/diplomacy-100.gd'), 'DIPLOMACY_100 PASS', 900),
    @('diplomacy', @('--', '--diplomacy-test'), 'DIPLOMACY_TEST PASS', 180),
    @('leader contacts, negotiations and exports', @('--script', 'res://tools/diplomatic-contacts-check.gd'), 'DIPLOMATIC_CONTACTS_TEST PASS', 180),
    @('supply network', @('--', '--logistics-test'), 'LOGISTICS_TEST PASS', 240),
    @('market, spies, missiles, territory', @('--', '--systems-test'), 'SYSTEMS_TEST PASS', 300),
    @('a hundred intelligence checks: agents, odds, every operation, capture, exposure, warnings, rival services, effects in play, saves', @('--script', 'res://tools/intel-100.gd'), 'INTEL_100 PASS', 900),
    @('intelligence lifecycle', @('--script', 'res://tools/espionage-check.gd'), 'ESPIONAGE_TEST PASS', 180),
    @('a hundred research checks: queue, stages, rate, eras, tracks, every discovery in play, rival research, saves, the tree', @('--script', 'res://tools/research-100.gd'), 'RESEARCH_100 PASS', 900),
    @('research', @('--', '--research-test'), 'RESEARCH_TEST PASS', 300),
    @('interface (every screen and button)', @('--', '--ui-test'), 'UI_TEST PASS', 300),
    @('save and load', @('--', '--save-test'), 'SAVE_TEST PASS', 240),
    @('menus', @('--', '--menu-test'), 'MENU_TEST PASS', 180)
)
if (-not $Quick) {
    $tests += ,@('audit of nations and maps: every nation and every map played for two minutes, saved and checked', @('--script', 'res://tools/audit-matrix.gd', '--', '--budget=3000'), 'AUDIT_MATRIX PASS', 3600)
    $tests += ,@('AI war (hard, fast)', @('--', '--ai-test'), 'AI_TEST PASS', 900)
    $tests += ,@('12-minute match (hard)', @('--', '--soak-test'), 'SOAK_TEST PASS', 600)
    $tests += ,@('12 minutes played as a player: nothing stuck', @('--script', 'res://tools/playthrough-check.gd'), 'PLAYTHROUGH PASS', 2400)
}

# Discover additional regression scripts. Graphics probes require a display;
# the traffic replay accepts a caller-selected save. Neither reads a random slot.
$registered = @($tests | ForEach-Object { $_[1] } | Where-Object { $_ -like 'res://tools/*' })
$long = @('customer5-play')   # 66 scenarios played for real: about 25 minutes, so not part of -Quick
$graphics = @('fullscreen-check', 'ambience-regression-check', 'audit-layout', 'customer5-layout', 'audit-portraits')
$additional = Get-ChildItem -LiteralPath (Join-Path $PSScriptRoot 'godot/tools') -Filter '*.gd' |
    Where-Object { $_.BaseName -like '*-check' -or $_.BaseName -in @('customer5-monkey','customer5-static','customer5-play','audit-layout','customer5-layout','audit-portraits') }
foreach ($script in $additional) {
    $resource = "res://tools/$($script.Name)"
    if ($registered -contains $resource) { continue }
    if ($script.BaseName -in $graphics -and -not $WindowedChecks) { continue }
    $arguments = @('--script', $resource)
    $limit = 1800
    if ($script.BaseName -in $long) {
        if ($Quick) { continue }
        $arguments += @('--', '--budget=3000'); $limit = 3300
    }
    if ($script.BaseName -eq 'traffic-stuck-check') {
        if (-not $TrafficSave) { continue }
        $arguments += @('--', ('"--path={0}"' -f (Resolve-Path -LiteralPath $TrafficSave).Path))
    }
    $tests += ,@($script.BaseName, $arguments, $null, $limit)
}

if ($Only) {
    if ($Exported) { throw '-Only requires source scripts' }
    $tests = @(foreach ($scriptName in ($Only -split ',')) {
        $resource = "res://tools/$($scriptName.Trim()).gd"
        $matchesForScript = @($tests | Where-Object { $_[1] -contains $resource })
        if (-not $matchesForScript.Count) { throw "No enabled test for $resource" }
        foreach ($entry in $matchesForScript) { ,$entry }
    })
}
if ($Shards -gt 1) { $tests = @(for ($i = $Shard; $i -lt $tests.Count; $i += $Shards) { ,$tests[$i] }) }
$results = @()
$runId = [guid]::NewGuid().ToString('N')
$testProfile = Join-Path $env:TEMP "dominion-profile-$runId"
New-Item -ItemType Directory -Path $testProfile -ErrorAction Stop | Out-Null
foreach ($t in $tests) {
    $name, $testArgs, $pass, $limit = $t
    if ($Exported -and ($testArgs[0] -like 'res://*' -or $testArgs[0] -eq '--script')) { continue }  # alternate scenes and tools are not part of the release
    if ($Exported) { $runner = $exe; $argsList = @('--headless') }
    else { $runner = $godot; $argsList = @('--headless', '--path', ('"{0}"' -f (Join-Path $PSScriptRoot 'godot'))) }
    if ($WindowedChecks -and ($name -in $graphics -or $testArgs -contains 'res://tools/performance-check.gd')) { $argsList = @($argsList | Where-Object { $_ -ne '--headless' }) }
    $argsList += $testArgs
    $out = Join-Path $testProfile "test-$($results.Count).log"
    $start = Get-Date
    $previousAppData = $env:APPDATA
    if (-not $Exported) {
        $argsList = @('--log-file', ('"{0}"' -f "$out.engine")) + $argsList
    }
    try {
        $env:APPDATA = $testProfile
        $p = Start-Process -FilePath $runner -ArgumentList $argsList -RedirectStandardOutput $out -RedirectStandardError "$out.err" -PassThru -NoNewWindow -ErrorAction Stop
    } finally {
        $env:APPDATA = $previousAppData
    }
    $null = $p.Handle  # without this PowerShell leaves ExitCode empty after a timed wait
    if (-not $p.WaitForExit($limit * 1000)) { $p.Kill(); $status = 'TIMEOUT' }
    else {
        $log = (Get-Content $out -Raw) + (Get-Content "$out.err" -Raw)
        $errors = ([regex]::Matches($log, 'SCRIPT ERROR|SHADER ERROR|Too many instances using shader instance variables|global_shader_uniforms\.instance_buffer_pos')).Count
        $completed = ($log -match '(?m)\b0 (failed|failures)\s*$') -or $(if ($pass) { $log -match [regex]::Escape($pass) } else { $log -match '\bPASS\b' })
        if ($p.ExitCode -ne 0 -or $log -cmatch '\bFAIL\b' -or -not $completed) { $status = 'FAIL' }
        elseif ($errors -gt 0) { $status = "FAIL ($errors script or shader errors)" }
        else { $status = 'PASS' }
    }
    $seconds = [int]((Get-Date) - $start).TotalSeconds
    if ($status -ne 'PASS' -and $env:GITHUB_ACTIONS) {  # on CI nobody can open the log afterwards: show its end
        "::group::log of $name"
        if (Test-Path $out) { Get-Content $out | Where-Object { $_ -cmatch '\bFAIL\b' } | Select-Object -First 20 }  # (what failed may stand above the end)
        if (Test-Path $out) { Get-Content $out -Tail 60 }
        if (Test-Path "$out.err") { Get-Content "$out.err" -Tail 60 }
        '::endgroup::'
    }
    if ($status -ne 'PASS') { "Logs: $out and $out.err" }
    $results += [pscustomobject]@{ Test = $name; Result = $status; Seconds = $seconds; Log = $out; Errors = "$out.err" }
    '{0,-40} {1,-22} {2,4}s' -f $name, $status, $seconds
}
$summaryPath = Join-Path $testProfile 'summary.json'
ConvertTo-Json -InputObject $results -Depth 3 | Set-Content -LiteralPath $summaryPath -Encoding utf8
"Test report: $summaryPath"
$failed = @($results | Where-Object { $_.Result -ne 'PASS' })
''
if ($failed.Count -eq 0) { "ALL $($results.Count) TEST SUITES PASSED" } else { "$($failed.Count) OF $($results.Count) FAILED: $(($failed | ForEach-Object Test) -join ', ')" }
exit $failed.Count

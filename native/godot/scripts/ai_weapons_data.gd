extends RefCounted
## Which weapons of which nation carry artificial intelligence, and what it does in them.
## Sources, and what was not checked in a source: native/AI-INDUSTRY-2026-12-28.md.
##
## A row: unit -> [function, status, the real system, supplier]. The statuses follow the rule of real_nations.gd:
##   own      in service, made at home: fitted with the nation's own AI systems (ai_industry.gd)
##   bought   in service, bought with its AI inside from `supplier`: money only, and no AI level of one's own
##   trial    ordered, on trial or only shown by its maker: opens with the Future Arsenal programme
##   no row   never: no evidence that this nation's weapon carries AI
## A nation without rows has none at all.

const FUNCTIONS := {
	"seek": {"name": "Finds its target alone", "level": 2, "money": 500, "systems": 4,
		"desc": "It recognises its target and follows it to the end even when the link is jammed. Damage +15%, jamming brings down half as many. From AI level 3 it may choose targets itself, if your rules allow it."},
	"aim": {"name": "Locks the gun on the target", "level": 2, "money": 450, "systems": 4,
		"desc": "The sight recognises a target and holds the gun on it while both move. Damage +6%, shots land closer."},
	"defend": {"name": "Runs the air defence", "level": 2, "money": 700, "systems": 6,
		"desc": "It sorts dozens of threats a second and gives each the right interceptor. Missile batteries stop up to 5 more in every 100, and aircraft are hit 8% harder."},
	"team": {"name": "Flies beside a pilot", "level": 3, "money": 800, "systems": 6,
		"desc": "An uncrewed aircraft that flies and fights with a crewed one. Its damage +15%."},
	"hunt": {"name": "Listens for submarines", "level": 3, "money": 700, "systems": 6,
		"desc": "It picks a submarine out of the noise of the sea. Damage to submarines +20%, to ships +5%."},
}
const TRIAL_PRICE := 1.5
const BOUGHT_PRICE := 2.2

const WEAPONS := {
	"usa": {
		"loiterer": ["seek", "own", "Switchblade 600 and LUCAS"],
		"soldier": ["aim", "bought", "SMASH rifle sight against drones", "israel"],
		"wingman": ["team", "own", "FQ-42 and FQ-44 uncrewed fighters"],
		"orca": ["hunt", "own", "Orca, a submarine without a crew"],
		"maritimePatrol": ["hunt", "own", "P-8 sonar analysis, shared with Britain and Australia"],
		"tank": ["aim", "trial", "Target recognition tested on the Abrams"]},
	"china": {
		"fpvTeam": ["seek", "own", "Vision modules sold for attack drones"],
		"combatUGV": ["seek", "own", "Sharp Claw robot vehicle, by its maker's account"],
		"wingman": ["team", "own", "FH-97A uncrewed wingman"],
		"loiterer": ["seek", "trial", "Drone swarms under test"],
		"robotDog": ["seek", "trial", "Armed robot packs under test"]},
	"russia": {
		"loiterer": ["seek", "own", "Lancet-3"],
		"shahed": ["seek", "own", "Geran drones with a camera and an AI module"],
		"fpvTeam": ["seek", "own", "V2U and Molniya drones"],
		"tank": ["aim", "own", "T-90M automatic target tracker"],
		"wingman": ["team", "own", "S-70 Okhotnik"]},
	"ukraine": {
		"fpvTeam": ["seek", "own", "Kolibri and Bumblebee drones that finish the attack alone"],
		"interceptorDrone": ["seek", "own", "P1-SUN interceptor"],
		"loiterer": ["seek", "own", "Long-range drones with machine vision"],
		"combatUGV": ["seek", "own", "Droid robot turret"],
		"aaVehicle": ["defend", "own", "Sky Sentinel automatic turrets"]},
	"israel": {
		"harop": ["seek", "own", "Harop, which finds radars by itself"],
		"loiterer": ["seek", "own", "Hero-120 and SkyStriker"],
		"combatUGV": ["seek", "own", "Jaguar border robot"],
		"aaVehicle": ["defend", "own", "Iron Dome battle management"],
		"samLauncher": ["defend", "own", "David's Sling battle management"],
		"tank": ["aim", "own", "Merkava Barak sensors and target priorities"],
		"soldier": ["aim", "own", "SMASH rifle sight"],
		"apc": ["aim", "trial", "Eitan target acquisition"]},
	"turkiye": {
		"loiterer": ["seek", "own", "Kargu-2"],
		"akinci": ["seek", "own", "Akinci's own flight and vision computers"],
		"wingman": ["team", "own", "Bayraktar Kizilelma"]},
	"south_korea": {
		"tank": ["aim", "own", "K2 automatic target tracking"],
		"wingman": ["team", "own", "Low-observable wingman for the KF-21"],
		"loiterer": ["seek", "trial", "K-LUCAS attack drone"]},
	"japan": {
		"tank": ["aim", "own", "Type 10 automatic target tracking"],
		"wingman": ["team", "own", "Combat support drone"],
		"loiterer": ["seek", "trial", "SHIELD coastal attack drones"]},
	"india": {
		"samLauncher": ["defend", "own", "Akashteer air-defence network"],
		"soldier": ["aim", "bought", "SMASH rifle sight against drones", "israel"],
		"wingman": ["team", "own", "CATS Warrior"],
		"tank": ["aim", "trial", "Automatic target tracker, approved for the tank fleet"],
		"loiterer": ["seek", "trial", "Attack drones that sort their targets"]},
	"germany": {
		"loiterer": ["seek", "own", "HX-2"],
		"soldier": ["aim", "bought", "SMASH rifle sight against drones", "israel"],
		"wingman": ["team", "own", "CA-1 Europa and U740 Valkyrie"]},
	"uk": {
		"loiterer": ["seek", "bought", "Switchblade 600", "usa"],
		"soldier": ["aim", "bought", "SMASH rifle sight against drones", "israel"],
		"maritimePatrol": ["hunt", "own", "P-8 sonar analysis, shared with the United States and Australia"],
		"wingman": ["team", "own", "Storm Fighter"]},
	"france": {
		"wingman": ["team", "own", "Uncrewed companion for the Rafale"],
		"asFrigate": ["hunt", "trial", "Acoustic analysis for the navy's sonar listeners"]},
	"italy": {
		"samLauncher": ["defend", "trial", "Michelangelo air-defence dome"],
		"wingman": ["team", "own", "Uncrewed wingman flown with a Turkish partner"]},
	"netherlands": {
		"soldier": ["aim", "bought", "SMASH rifle sight against drones", "israel"],
		"fpvTeam": ["seek", "trial", "Dutch drone autonomy programme"],
		"wingman": ["team", "own", "Uncrewed companion for the F-35"]},
	"australia": {
		"orca": ["hunt", "own", "Ghost Shark, a submarine without a crew"],
		"maritimePatrol": ["hunt", "own", "P-8 sonar analysis, shared with the United States and Britain"],
		"wingman": ["team", "own", "MQ-28 Ghost Bat"]},
	"saudi": {
		"drone": ["seek", "bought", "Bayraktar Akinci", "turkiye"]},
	"brazil": {
		"superTucano": ["aim", "trial", "Super Tucano that finds and shoots down drones"]},
	"indonesia": {
		"jet": ["team", "trial", "Kizilelma uncrewed fighters, ordered from Turkiye"]},
	"iran": {
		"shahed": ["seek", "own", "Shahed drones with smuggled AI computers"],
		"loiterer": ["seek", "trial", "Drones built after the Russian Molniya"]},
	"pakistan": {
		"loiterer": ["seek", "trial", "Ghazi loitering munitions, by their maker's account"]},
	"north_korea": {
		"loiterer": ["seek", "trial", "Saetbyol and Kumsong attack drones under test"]},
	"egypt": {
		"fpvTeam": ["seek", "trial", "Attack drone swarm shown at an arms fair"]},
	"ethiopia": {
		"akinci": ["seek", "bought", "Bayraktar Akinci", "turkiye"]},
}

static func of(id: String) -> Dictionary:
	return WEAPONS.get(id, {})

static func has_trial(id: String) -> bool:
	return of(id).values().any(func(row): return row[1] == "trial")

## The real systems of one status, for the selection screen.
static func names(id: String, statuses: Array) -> Array:
	return of(id).keys().filter(func(key): return ("trial" if key == "wingman" else of(id)[key][1]) in statuses).map(func(key): return str(of(id)[key][2]))   # (an uncrewed wingman is nowhere in service)

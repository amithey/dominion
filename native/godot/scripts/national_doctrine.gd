extends RefCounted
## The policies a government follows (native/WORLD-2026-12-26.md). Every nation has a foreign policy (`POLICIES`): what it wants
## from the world, how long it bears a quarrel, whether it would sooner talk or press. It has a home policy (`HOME`): the laws
## and the budget it starts with and what it spends on in peace. And it has a rule for its nuclear weapons (`NUCLEAR`).
## They are roles for a game, drawn from broad policy as it is publicly known, not a judgement of any country.
##
##   claims    how readily it raises a quarrel of its own
##   patience  how much hotter than usual a quarrel must be before it thinks of war (heat, 0-100)
##   talk      how readily it settles
##   odds      how strong it must be, against the other side, to go to war (their armies, 1.0 is equal)
##   arms      the army it keeps in peace, against the usual
##   summits   the weight of diplomacy among its programmes in peace (disputes.gd)
##   strikes   how readily it strikes across a border without a war
##   limited   whether, with a cause, it would sooner open an operation with one aim than go to war (0-1)
##   aims      what its operations are for (military_operations.gd)
##   replies   where it answers a blow: the weight of each way (military_operations.gd REPLIES)

const POLICIES := {
	"guardian": {"name": "Guardian of the order", "words": "Stands by its allies, answers aggression with sanctions first, and seeks no land.",
		"claims": 0.5, "patience": 4.0, "talk": 0.5, "odds": 1.15, "arms": 1.05, "summits": 1.3, "strikes": 0.05, "limited": 0.55, "aims": ["strike", "disarm", "sea", "groups", "raid"], "replies": {"base": 2.0, "soft": 1.0, "sea": 1.0, "there": 1.0}},
	"trader": {"name": "Trading nation", "words": "Lives by trade and science, settles quarrels, and fights only when attacked or for an ally.",
		"claims": 0.3, "patience": 14.0, "talk": 0.75, "odds": 1.5, "arms": 0.75, "summits": 1.2, "strikes": 0.0, "limited": 0.4, "aims": ["sea", "groups"], "replies": {"there": 3.0, "base": 1.0, "sea": 1.0}},
	"fortress": {"name": "Security first", "words": "Seeks no land, but answers a threat early and hard.",
		"claims": 0.4, "patience": 0.0, "talk": 0.4, "odds": 0.95, "arms": 1.3, "summits": 0.6, "strikes": 0.25, "limited": 0.6, "aims": ["disarm", "strike", "groups", "raid", "zone"], "replies": {"base": 2.5, "soft": 1.5, "there": 1.5}},
	"claimant": {"name": "Old claims", "words": "Holds that some borders are drawn wrong, and presses its claims when it is strong.",
		"claims": 1.6, "patience": -4.0, "talk": 0.3, "odds": 1.15, "arms": 1.2, "summits": 0.8, "strikes": 0.2, "limited": 0.4, "aims": ["zone", "strike", "sea"], "replies": {"there": 1.5, "soft": 2.0, "base": 1.0, "sea": 1.0}},
	"nonaligned": {"name": "Between the blocs", "words": "Trades with everyone, joins no camp, and guards its own borders.",
		"claims": 0.7, "patience": 8.0, "talk": 0.65, "odds": 1.3, "arms": 0.95, "summits": 1.4, "strikes": 0.05, "limited": 0.6, "aims": ["groups", "strike", "zone", "sea"], "replies": {"there": 2.0, "base": 2.0, "soft": 1.0}},
	"rebuilding": {"name": "Rebuilding at home", "words": "Its own towns, food and order come first; it has little to spare for quarrels abroad.",
		"claims": 0.5, "patience": 8.0, "talk": 0.55, "odds": 1.4, "arms": 0.85, "summits": 0.9, "strikes": 0.05, "limited": 0.5, "aims": ["groups", "zone"], "replies": {"there": 3.0, "base": 1.0, "group": 0.5}},
	"movement": {"name": "Armed movement", "words": "Not a state among states: it strikes across borders, sets little store by talks, and does not wait to be the stronger.",
		"claims": 2.4, "patience": -14.0, "talk": 0.15, "odds": 0.5, "arms": 1.3, "summits": 0.2, "strikes": 0.6, "limited": 0.75, "aims": ["strike", "raid", "sea"], "replies": {"group": 3.0, "soft": 2.0, "sea": 2.0, "base": 1.0}},
}
## laws and budget: what home_politics.gd starts a rival with. peace: weights of its programmes. builds: buildings it wants more of.
const HOME := {
	"innovation": {"name": "Science and industry", "words": "Money goes to laboratories, schools and exports.",
		"laws": {"economy": 0}, "budget": "research", "peace": {"science": 2.0, "economy": 1.2, "society": 0.6}, "builds": {"university": 1.6, "techPark": 1.8, "library": 1.3}},
	"market": {"name": "Open market", "words": "Low taxes, free trade, and a strong currency.",
		"laws": {"economy": 0, "welfare": 0}, "budget": "", "peace": {"science": 1.1, "economy": 1.9, "society": 0.5}, "builds": {"market": 1.5, "bank": 1.6, "port": 1.5}},
	"welfare": {"name": "Welfare state", "words": "Health, schools and pensions come first.",
		"laws": {"welfare": 2}, "budget": "welfare", "peace": {"science": 1.0, "economy": 0.9, "society": 1.8}, "builds": {"hospital": 1.6, "school": 1.5, "park": 1.4}},
	"planned": {"name": "State-led growth", "words": "The state builds the roads, the factories and the plan.",
		"laws": {"press": 2, "security": 1}, "budget": "infrastructure", "peace": {"science": 1.4, "economy": 1.7, "society": 0.7}, "builds": {"powerPlant": 1.4, "warehouse": 1.4, "techPark": 1.3, "extractor": 1.3}},
	"energy": {"name": "Energy and patronage", "words": "Oil, gas and ore pay for the state.",
		"laws": {}, "budget": "infrastructure", "peace": {"science": 0.6, "economy": 1.8, "society": 1.0}, "builds": {"extractor": 1.6, "oilRefinery": 1.8, "port": 1.3}},
	"security": {"name": "Security state", "words": "The army and the services come first, and the rest follows.",
		"laws": {"security": 1}, "budget": "army", "peace": {"science": 1.2, "economy": 0.9, "society": 0.7}, "builds": {"bunker": 1.6, "samSite": 1.6, "barracks": 1.2, "policeStation": 1.5}},
	"growth": {"name": "Growth and jobs", "words": "Work, housing and food for a young population.",
		"laws": {}, "budget": "infrastructure", "peace": {"science": 0.8, "economy": 1.5, "society": 1.3}, "builds": {"farm": 1.3, "residential": 1.3, "market": 1.2, "school": 1.3}},
	"recovery": {"name": "Recovery", "words": "Order, bread and rebuilt towns before anything else.",
		"laws": {}, "budget": "welfare", "peace": {"science": 0.4, "economy": 1.2, "society": 1.9}, "builds": {"farm": 1.4, "foodDepot": 1.4, "hospital": 1.4, "policeStation": 1.4}},
}
## [foreign policy, home policy, how much ground armed groups find there (armed_groups.gd)]. The last follows the Global
## Terrorism Index 2026 in broad steps: most of it is where there is war or a weak state.
const OF := {
	"usa": ["guardian", "innovation", 0.10], "uk": ["guardian", "market", 0.10], "france": ["guardian", "welfare", 0.15], "australia": ["guardian", "market", 0.05],
	"germany": ["trader", "welfare", 0.10], "japan": ["trader", "innovation", 0.02], "italy": ["trader", "welfare", 0.05], "netherlands": ["trader", "market", 0.05], "south_korea": ["trader", "innovation", 0.02],
	"israel": ["fortress", "innovation", 0.35], "ukraine": ["fortress", "security", 0.10], "pakistan": ["fortress", "security", 1.0], "north_korea": ["fortress", "security", 0.0],
	"china": ["claimant", "planned", 0.03], "russia": ["claimant", "energy", 0.25], "iran": ["claimant", "security", 0.35], "ethiopia": ["claimant", "growth", 0.5],
	"india": ["nonaligned", "growth", 0.4], "turkiye": ["nonaligned", "growth", 0.3], "brazil": ["nonaligned", "energy", 0.05], "indonesia": ["nonaligned", "growth", 0.15],
	"saudi": ["nonaligned", "energy", 0.1], "egypt": ["nonaligned", "planned", 0.35],
	"iraq": ["rebuilding", "energy", 0.7], "syria": ["rebuilding", "recovery", 0.9], "afghanistan": ["rebuilding", "recovery", 0.8], "nigeria": ["rebuilding", "energy", 1.0],
	"yemen": ["rebuilding", "recovery", 0.6], "sudan": ["rebuilding", "recovery", 0.6], "south_sudan": ["rebuilding", "recovery", 0.5],
	"houthis": ["movement", "security", 0.2],
}
## Declared or widely reported rules for the bomb, as the law of home_politics.gd: 0 never first, 1 as an answer or when the
## state itself is lost, 2 the same and sooner. China (1964) and India (1998) are pledged not to use it first; Russia,
## Pakistan and North Korea say they may.
const NUCLEAR := {"china": 0, "india": 0, "russia": 2, "pakistan": 2, "north_korea": 2}
const NUCLEAR_WORDS := ["never first", "only as an answer, or if the state itself is lost", "even first, if the state is in danger"]
const Factions := preload("res://scripts/factions.gd")

static func _row(w: Node, id: int) -> Array:
	return OF.get(Factions.identity(w, id), ["nonaligned", "growth", 0.2])

static func of(w: Node, id: int) -> Dictionary:
	return POLICIES[_row(w, id)[0]]

static func home(w: Node, id: int) -> Dictionary:
	return HOME[_row(w, id)[1]]

static func movement(w: Node, id: int) -> bool:
	return _row(w, id)[0] == "movement"

static func ground(w: Node, id: int) -> float:
	return float(_row(w, id)[2])

static func nuclear_rule(w: Node, id: int) -> int:
	return int(NUCLEAR.get(Factions.identity(w, id), 1))

## How many of a building it wants, against the usual plan (ai.pick_building).
static func leaning(w: Node, id: int, building: String) -> float:
	return float(home(w, id).builds.get(building, 1.0))

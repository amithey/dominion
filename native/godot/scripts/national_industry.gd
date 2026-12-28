extends RefCounted
## Which nations have the industrial base for the buildings that need one.
## Research and sources: native/NATIONAL-INDUSTRY-RESEARCH-2026-10-13.md.
##
## A militia government does not build a semiconductor fab or a hyperscale data
## centre, and a country without a power reactor does not field a Nuclear Reactor
## because the build menu lists it. national_variants.builds() asks here:
##   Chip Fab         front-end wafer fabrication: the United States, China,
##                    the EU, the UK, Japan, South Korea, Israel, India, Russia
##   AI Data Centre,  a domestic compute and technology industry: AI ceiling 2 or
##   Technology Park  more (ai_data.gd), so not the war-torn or the newly rebuilt
##   Targeting        a military AI programme: AI ceiling 3 or more
##   Fusion Cell
##   Nuclear Reactor  a power reactor that runs or is being built (REACTOR, 2026-12-28):
##                    not Germany (the last closed in 2023) or Italy (a law of 2026, a
##                    first reactor in the 2030s), and not Saudi Arabia (no contract)
##                    unless it follows Iran to a bomb (cbrn_data.THRESHOLD). North
##                    Korea's and Israel's are military reactors, and count.
## A nation that cannot build a Chip Fab reaches the era's "compute" goal with
## universities instead (research.era_requirements).

const Factions := preload("res://scripts/factions.gd")
const CHIP_FAB := ["usa", "china", "germany", "france", "italy", "netherlands", "uk", "japan", "south_korea", "israel", "india", "russia"]
const REACTOR := ["usa", "china", "russia", "france", "uk", "netherlands", "india", "pakistan", "japan", "south_korea", "north_korea", "brazil", "iran", "israel", "ukraine", "egypt", "turkiye"]
const DATA_CENTRE_CEILING := 2

const WHY := {
	"chipFab": "No semiconductor fabrication industry: chips are imported.",
	"techPark": "No domestic technology sector to build a park around.",
	"aiDataCenter": "No domestic compute industry for a data centre: AI services are imported.",
	"fusionCell": "No military AI programme to fuse targets with.",
	"nuclearReactor": "No nuclear power reactor, working or under construction.",
	"samSite": "No ground-based air-defence battery in service: this nation relies on fighters and shoulder-launched missiles.",
}

## Whether nation `owner` has the industrial base for building `key`.
static func allowed(w: Node, owner: int, key: String) -> bool:
	var id: String = Factions.identity(w, owner)
	match key:
		"chipFab": return id in CHIP_FAB
		"techPark", "aiDataCenter": return preload("res://scripts/ai_data.gd").ceiling(w, owner) >= DATA_CENTRE_CEILING
		"fusionCell": return preload("res://scripts/ai_data.gd").ceiling(w, owner) >= 3   # military AI
		"nuclearReactor": return id in REACTOR or follows_to_bomb(w, id)
		"samSite": return preload("res://scripts/air_defence_systems.gd").has(id)   # a nation with no such battery has none to build
	return true

## A threshold state whose rival has broken out builds the reactor it lacks.
static func follows_to_bomb(w: Node, id: String) -> bool:
	var cbrn := preload("res://scripts/cbrn_data.gd")
	if w.get("wmd") == null or not cbrn.THRESHOLD.has(id) or str(cbrn.THRESHOLD[id].after) == "": return false
	return w.wmd.broken_out.any(func(o): return cbrn.ident(w, int(o)) == str(cbrn.THRESHOLD[id].after))

## Why not, in words for the build card ("" when it may).
static func why(w: Node, owner: int, key: String) -> String:
	var real: String = preload("res://scripts/real_nations.gd").no_building(Factions.identity(w, owner), key)
	if real != "": return real
	return "" if allowed(w, owner, key) else str(WHY.get(key, ""))

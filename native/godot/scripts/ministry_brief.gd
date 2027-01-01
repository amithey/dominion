extends RefCounted
## The ministry behind each window: the line under its title.

const OFFICES := {
	"diplomacy": "Ministry of Foreign Affairs",
	"market": "Treasury · World Market",
	"intel": "Intelligence Directorate",
	"territory": "Ministry of the Interior",
	"works": "The treasury, your regions and public works",
	"defence": "Ministry of Defence · General Staff",
	"ordnance": "Strategic Rocket & Ordnance Command",
	"un": "Permanent Mission to the United Nations",
}

static func subtitle(mode: String) -> String:
	return OFFICES.get(mode, "")

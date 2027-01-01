extends RefCounted
## The news desk: how much of your attention a message may take (native/MESSAGES-2026-12-27.md). Every message of the
## match is written to the Log (L); only what matters also reaches the screen:
##   URGENT  a card opens by itself, with a sound: war on you, a town falling, a coup, a launch, a crisis with a deadline;
##   NOTE    joins the icon of its subject on the right edge, quietly: all news of the United Nations is one icon;
##   LOG     only written down: what is small, routine, or about others and changes nothing for you;
##   REPLY   the answer to what you just did ("Not enough Money"): a line along the bottom for a few seconds.
## The first rule that fits a message's wording decides. A new system needs a row here only if the last rows, which go
## by the message's kind, judge it wrongly. The player can ask for everything on screen (Settings, Game, Messages).
enum {REPLY, LOG, NOTE, URGENT}

## A subject: its title on the card. All its messages share one icon.
const SUBJECTS := {
	"war": "War and peace", "front": "At the front", "loss": "Losses", "threat": "Intelligence", "home": "Home affairs",
	"un": "United Nations", "abroad": "Foreign affairs", "science": "Science", "ready": "Building and training", "works": "National works",
	"economy": "Economy", "world": "World news", "alarm": "Alarm"}
const ICONS := {"war": "crisis", "front": "battle", "loss": "army", "threat": "intel", "home": "capital", "un": "un", "abroad": "diplomacy",
	"science": "research", "ready": "build", "works": "sovereign", "economy": "market", "world": "world", "alarm": "siren"}
const DEFAULT := {"warning": "threat", "enemy": "front", "attack": "alarm", "loss": "loss", "kill": "front", "war": "abroad", "econ": "economy", "done": "ready", "world": "world"}

## What "World news" is worth an icon: wars, weapons of mass destruction and governments, not every summit.
const WORLD := ["declared war", "goes to war", "ceasefire", "make peace", "brink of war", "nuclear", "chemical", "biological", "opens an operation", " took ", "votes its government out", "a coup in", "government falls", "has fallen", " strikes ", " found a", "settle their quarrel", " is no more"]

## Answers to your own orders whose wording begins like this.
const ANSWERS := ["not enough", "cannot", "can't", "no ", "queue", "army capacity", "select", "too ", "place", "needs", "need ", "choose", "pick ", "click", "right-click", "press", "build ", "already", "nothing", "game saved", "game loaded", "autosave", "buy land"]

## [subject, level, [the wording begins with one of], [it contains one of]]; an empty list asks for nothing, "\n" is the end
## of the message.
const RULES := [
	["ready", NOTE, ["new screen:"], []],
	# ---- what cannot wait
	["war", URGENT, [], ["declared war on you", "declares war on you", "attacked you", "joins the war", "opens a military operation against you", "you are now at war", "has struck across the border and calls it", "answers in kind", " answers you, at a place"]],
	["war", NOTE, ["crisis: you demand"], []],
	["war", URGENT, ["crisis: "], [" demands "]],
	["war", URGENT, [], ["is close to war with you"]],
	["war", URGENT, ["nuclear alert now nuclear war", "nuclear alert now critical"], []],
	["war", URGENT, ["red line crossed", "you crossed the line"], []],
	["war", URGENT, ["blockade:"], ["to you"]],
	["alarm", URGENT, ["nuclear launch detected", "early warning (", "intelligence (", "terror attack", "automated retaliation: your"], []],
	["alarm", URGENT, ["intelligence:"], ["will launch an attack", "raid on your capital", "missile launch"]],
	["alarm", URGENT, [], ["incoming nuclear", "at your town", "reactor destroyed: your", "outbreak in your", "has reached your own"]],
	["home", URGENT, ["coup:", "revolt in", "parliament forces", "officers are meeting"], []],
	["home", URGENT, ["crisis:"], []],
	["front", NOTE, [], ["is falling: you alone"]],
	["front", NOTE, ["you "], ["buildings change hands"]],
	["front", URGENT, [], ["is falling: ", "is encircled", "buildings change hands"]],
	["war", NOTE, ["you started the "], ["victory countdown"]],
	["war", URGENT, [], ["victory countdown (", "is coming for your capital"]],
	["war", NOTE, [], ["the countdown stops"]],
	# ---- a mode's own story
	# ---- peacetime (peace_missions.gd, blocs.gd, accords.gd)
	["home", URGENT, ["disaster:"], []],
	["abroad", LOG, ["a call for help", "you call the world"], []],   # (What needs you has a row for these)
	["abroad", LOG, [], ["the world to a conference", "meets. your vote is wanted"]],
	["abroad", NOTE, ["help arrives", "peacekeeping", "disaster relief", "joint exercise", "evacuation", "pirate patrol", "teams from", "you broke the", "your army is over the limit", "the rescue at", "your citizens are out", "the sea lane is safe", "the conference on"], []],
	["abroad", NOTE, [], [" treaty is signed by", " convention is signed by", "pull back from the border", "the exercise with", "did not come in time", " warns you: ", " decides: ", "the fund of the", "stays out of the war"]],
	["front", URGENT, ["wave "], [" units from "]],
	["front", NOTE, ["wave ", "sector ", "front line:"], []],
	["front", NOTE, [], [" took sector "]],
	# ---- small change: only written down
	["ready", LOG, [], [" sent to build the ", " will then build the "]],
	["works", LOG, [], [" begins: planning"]],
	["economy", LOG, [], ["supply restored", "the lights are on again", "power line built"]],
	["economy", NOTE, ["power cut:"], []],
	["war", LOG, ["nuclear alert eases"], []],
	["war", LOG, ["positions are locked", "incident with"], []],
	["front", LOG, ["promoted:", "incoming ", "mines: enemy", "aircraft returning", "engineers: laid", "engineers: a", "carrier: a replacement", "a wounded ", "ambush:"], []],
	["front", LOG, [], [" slipped past ", "is back to full strength", "the crew is mending", "bailed out", "leaves the reserve", "run out of breath", "soldiers reached your front line", "rises to level", "has noticed ", "loyal wingman", "won back. the enemy", " is open on floor", "a way in"]],
	["abroad", LOG, ["credibility ", "statistics:"], []],
	["abroad", LOG, [], ["diplomatic contact ready", "backs down. the world", "the offer from", "its offer lapsed", ", and looks away", "relations -3", "pulls its forces back", "arms export delivered", "no answer was sent"]],
	["home", LOG, [], ["the bill on ", "the people's mood improves", "the promise is kept", "residents: its land spreads"]],
	["un", LOG, ["un: no consensus", "un: draft resolution", "un: to escape", "un general assembly: no", "un security council: a presidential", "un: your term", "un: the secretary-general", "un: the general assembly opens", "un: the general assembly elects", "un: the proposal between"], []],
	["science", LOG, [], [" done. next:", "half the effect is already"]],
	["threat", LOG, ["intelligence: "], ["ai reaches level", "agi project reaches"]],
	["threat", LOG, ["nobody in the", "a source in the", "agent \""], []],
	["economy", LOG, ["territory "], ["taken from"]],
	# ---- what is worth an icon
	["war", NOTE, ["ceasefire", "you declared war", "un: make peace", "nuclear alert"], []],
	["war", NOTE, [], ["says it will answer", "fires a few rockets at", "the crisis ends without", "close the matter"]],
	["loss", NOTE, ["your ", "mines: your", "defence: enemy"], ["shot down", "destroyed", "went down", "was lost", "ran into", "breached your"]],
	["home", NOTE, ["election", "war support", "strike in", "a new law", "resistance in", "an armed cell", "security:", "a mole", "the rigged count"], []],
	["home", NOTE, [], ["resigns and tells", "a promise was broken"]],
	["un", NOTE, ["un ", "un:", "iaea:", "wfp:", "unhcr:", "who:"], []],
	["science", NOTE, ["discovery:", "new era", "now open", "ai:", "ai trials", "agi project"], []],
	["works", NOTE, ["audit office", "the treasury is full", "the great works run", "the loan for"], []],
	["works", NOTE, [], ["stands still: ", "opens. the country", "is rebuilt:", "has grown. ", "closes. the world went home", "is called off: no guests"]],
	["ready", NOTE, [], [" complete\n", " complete.", " ready\n", " ready at ", "programme completed", "waiting for a worker", "workers cannot reach"]],
	["economy", NOTE, ["recovery:", "winter and no gas", "gas is flowing", "operations paused", "sabotage:", "the treasury"], []],
	["economy", NOTE, [], ["shipment on the", "trade route with", "route closed", "supply cut", "out of supply", "supply lorry", "repays its loan", "cannot repay"]],
	["threat", NOTE, ["intelligence", "sabotage!", "influence:", "ai cyber", "model theft", "your source in", "counter-intelligence:"], []],
	["threat", NOTE, [], ["from your treasury", "stole your research", "searched your laboratories", "saboteurs are working"]],
	["front", NOTE, ["battle over", "you hold ", "operational zone secured", "you have encircled"], []],
	["front", NOTE, [], [" blocks of ", "has surrendered", "has arrived.", "are deserting", "headquarters is gone", "taken prisoner", "went down with", " destroyed\n", "took over ", "find a camp of", "has been killed", "has been captured"]],
	["abroad", NOTE, [], ["is unhappy with you", "is angry with you", " ends, ", " ends: ", "closed the strait", "stopped rare-earth", "off from the dollar", "sanctions", "export controls", "sends you", "guarantees", "protests", "ends its operation", "operation is over", "the operation against", "wants your troops"]],
]

## Where a message belongs: {"subject", "level", "sev"}. `cat` and `sev`: its kind and weight in the situation report; `me`: your
## nation's name, for news that calls you by it.
static func place(text: String, cat: String, sev: String, me := "") -> Dictionary:
	var low := text.to_lower() + "\n"
	if low.begins_with("world news:"):
		var ours: bool = _names_you(low) or (me != "" and me.to_lower() in low)
		return _put("world", NOTE if ours or _any(low, WORLD) else LOG, "warn" if ours else "info")
	if low.begins_with("un") and " on you" in low: return _put("un", URGENT, "crit")
	for a in ANSWERS:
		if low.begins_with(a): return _put("reply", REPLY, sev)
	for r in RULES:
		if (r[2].is_empty() or _begins(low, r[2])) and (r[3].is_empty() or _any(low, r[3])): return _put(r[0], r[1], sev)
	# Nothing knows this wording: by its kind.
	if sev == "crit": return _put(DEFAULT.get(cat, "world"), URGENT, sev)
	if sev == "warn" or cat == "war": return _put(DEFAULT.get(cat, "world"), NOTE, sev)
	return _put("reply", REPLY, sev)

static func _put(subject: String, level: int, sev: String) -> Dictionary:
	return {"subject": subject, "level": level, "sev": "crit" if level == URGENT else ("info" if level == LOG else ("warn" if sev == "crit" else sev))}

static func _begins(low: String, words: Array) -> bool:
	for x in words:
		if low.begins_with(x): return true
	return false

static func _any(low: String, words: Array) -> bool:
	for x in words:
		if x in low: return true
	return false

static func _names_you(low: String) -> bool:
	for x in [" you ", " your ", " you.", " you,", " you:"]:
		if x in low: return true
	return false

## The same news with other figures is the same line: "Haifa is falling: 40 seconds" replaces "Haifa is falling: 60 seconds".
static func kind(text: String) -> String:
	var out := ""
	var digit := false
	for c in text:
		var is_digit: bool = c >= "0" and c <= "9"
		if is_digit and digit: continue
		out += "#" if is_digit else c
		digit = is_digit
	return out.replace("-#", "#").replace("+#", "#")

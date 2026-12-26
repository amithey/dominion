extends RefCounted
## Each nation's political power: the lever that nation pulls in the world of
## 2025-2026, used from the Diplomacy screen and recharged over minutes. The AI
## uses its nation's power too (mostly on nations it is at war with).
##
##   United States  Dollar Sanctions: secondary sanctions through the dollar
##                  system (maximum pressure on Iran, Russia's oil majors in 2025)
##   China          Rare-Earth Export Controls (April and October 2025): the
##                  target's factories, shipyards and airfields stop
##   European Union Sanctions Package (the 18th and 19th in 2025): the target
##                  earns less, and your partners turn against it too
##   Iran           Close the Strait of Hormuz: every other nation's sea trade
##                  stops (only at war: Iran closed it under attack)
## Research: native/NATIONAL-POWERS-RESEARCH-2026-10-10.md.
##   Russia         Hybrid Sabotage: cut cables, arson, rail sabotage, drones over
##                  airports; deniable (its gas lever is mostly gone: Europe
##                  cut Russian pipeline gas from about 40% of imports to 6%)
##   India          Strategic Autonomy (Quad and BRICS, Russian oil and US
##                  markets): warmer relations with every nation at once
##   Japan          Development Aid: paid goodwill and a non-aggression pact
##   Turkiye        Istanbul Talks (the grain deal, prisoner exchanges, the 2025
##                  peace talks): ends a war, yours or two other nations'
##   Israel         Mossad Operation (Rising Lion, June 2025): sabotage,
##                  a stolen dossier and stolen research in one strike
## State lives on the world: power_ready {nation: game time} and power_effects.
## Sanctions, export controls and the like are policies: in force until lifted (national_policies.gd).

const Policies := preload("res://scripts/national_policies.gd")

const POWERS := {
	"blue": {"name": "Dollar Sanctions", "target": true, "cooldown": 300.0, "duration": 180.0,
		"desc": "Cut a nation off from the dollar system: its income falls 30% until you lift it. Relations with it fall 15."},
	"red": {"name": "Rare-Earth Export Controls", "target": true, "cooldown": 360.0, "duration": 90.0,
		"desc": "Stop rare-earth exports to a nation: its factories, shipyards and airfields stand still for 90 seconds, then work 40% slower until you lift the controls. A nation stopped in the last 15 minutes is ready for it and only slows down. Relations with it fall 15."},
	"green": {"name": "Sanctions Package", "target": true, "cooldown": 300.0, "duration": 240.0,
		"desc": "A joint package: the nation's income falls 20% until you lift it, and every nation you have a pact or alliance with thinks less of it too. Relations with it fall 10."},
	"gold": {"name": "Close the Strait of Hormuz", "target": false, "cooldown": 480.0, "duration": 120.0,
		"desc": "Only while at war: every other nation's sea trade stops and its income falls 15%. After 2 minutes the nations you are not fighting go round it (income -5%); your enemies stay shut out until you open the strait or the war ends. Everyone's relations with you fall 10."},
	"russia": {"name": "Hybrid Sabotage", "target": true, "cooldown": 300.0, "duration": 150.0,
		"desc": "Deniable sabotage in a rival: an undersea cable cut, a depot set on fire, a rail line wrecked. One of its buildings loses 30% of its health and its income falls 12% for 150 s. Suspected, never proven: relations with it fall 8. Not on an ally."},
	"india": {"name": "Strategic Autonomy", "target": false, "cooldown": 300.0, "duration": 0.0,
		"desc": "Deal with every camp at once: relations with every nation rise 12."},
	"japan": {"name": "Development Aid", "target": true, "cooldown": 240.0, "duration": 0.0, "cost": 800.0,
		"desc": "$800 of aid: relations with the nation rise 25 and it signs a non-aggression pact with you. Not for a nation you are at war with."},
	"turkiye": {"name": "Istanbul Talks", "target": true, "cooldown": 420.0, "duration": 0.0,
		"desc": "Host peace talks: a war between you and this nation ends (unless it hates you beyond -80), or, if you are at peace with it, its war with another nation does. Relations with both sides rise 10."},
	"israel": {"name": "Mossad Operation", "target": true, "cooldown": 360.0, "duration": 0.0,
		"desc": "A deep operation, never traced: sabotage in the nation's industry, a stolen dossier and stolen research. It needs no agents or agency."},
}

static func identity(w: Node, owner: int) -> String:
	return preload("res://scripts/national_arsenal.gd").identity(w, owner)

static func power_of(w: Node, owner: int) -> Dictionary:
	return POWERS.get(identity(w, owner), preload("res://scripts/additional_powers.gd").def(identity(w, owner)))

## Seconds until `owner` may use its power again (0 when ready).
static func ready_in(w: Node, owner: int) -> float:
	return maxf(0.0, float(w.power_ready.get(owner, 0.0)) - w.game_time)

static func capture(w: Node) -> Dictionary:
	return {"ready": w.power_ready.duplicate(), "effects": w.power_effects.duplicate(true),
		"uses": w.power_uses.duplicate(true), "think": w.power_think}

static func restore(w: Node, data: Dictionary) -> void:
	w.power_ready.clear()
	# JSON converts integer dictionary keys into strings.
	for owner in data.get("ready", {}):
		w.power_ready[int(owner)] = float(data.ready[owner])
	w.power_effects = data.get("effects", []).duplicate(true)
	w.power_uses = data.get("uses", []).duplicate(true)
	w.power_think = float(data.get("think", 0.0))

## Why `owner` cannot use its power on `target` now, or "".
static func blocked(w: Node, owner: int, target := -1) -> String:
	var p := power_of(w, owner)
	if owner < 0 or owner >= w.map.nations.size() or w.diplomacy.defeated(owner):
		return "Nation is unavailable"
	if p.is_empty():
		return "No national power"
	if Policies.on(w, identity(w, owner), owner, target if p.target else -1):
		return "Already in force"
	if ready_in(w, owner) > 0.0:
		return "Ready in %d s" % int(ceilf(ready_in(w, owner)))
	var d: Node = w.diplomacy
	if p.target:
		if target < 0 or target == owner or target >= d.n or d.defeated(target):
			return "Choose a nation"
	if preload("res://scripts/additional_powers.gd").has_power(identity(w, owner)):
		return preload("res://scripts/additional_powers.gd").blocked(w, owner, target)
	match identity(w, owner):
		"japan":
			if d.at_war(owner, target):
				return "Not while at war with it"
			if preload("res://scripts/additional_powers.gd").funds(w, owner, "money") < float(p.cost):
				return "Needs $%d" % int(p.cost)
		"gold":
			if d.enemies_of(owner).is_empty():
				return "Only at war"
		"russia":
			if d.allied(owner, target):
				return "Not on an ally"
		"turkiye":
			if d.at_war(owner, target):
				if d.rel(owner, target) <= -80.0:
					return "It will not talk"
			elif _war_of(w, target, owner) < 0:
				return "No war to end"
	return ""

## Uses `owner`'s power (on `target` when it takes one). Returns what happened.
static func use(w: Node, owner: int, target := -1) -> String:
	var why := blocked(w, owner, target)
	if why != "":
		return why
	var p := power_of(w, owner)
	var d: Node = w.diplomacy
	var until: float = w.game_time + float(p.duration)
	var who: String = d.name_of(target) if target >= 0 else ""
	var me: String = "You" if owner == 0 else d.name_of(owner)
	var text := ""
	var before: int = w.power_effects.size()
	if preload("res://scripts/additional_powers.gd").has_power(identity(w, owner)):
		text = preload("res://scripts/additional_powers.gd").use(w, owner, target)
	match identity(w, owner):
		"blue":
			_effect(w, "income", target, 0.7, until, owner)
			d.change(owner, target, -15.0)
			text = "%s cut %s off from the dollar: its income falls 30%% until the sanctions are lifted, its currency and prices with it (Diplomacy: its card and Statistics)." % [me, who]
		"red":
			_effect(w, "production", target, 0.0, until, owner)
			d.change(owner, target, -15.0)
			text = "%s stopped rare-earth exports to %s: its factories %s until the controls are lifted." % [me, who, "were ready for it, and only work slower" if Policies.prepared(w, target) else "stand still for 90 seconds, then work slower"]
		"green":
			_effect(w, "income", target, 0.8, until, owner)
			d.change(owner, target, -10.0)
			for other in range(d.n):
				if other != owner and other != target and not d.defeated(other) and (d.allied(owner, other) or d.pact[owner][other]):
					d.change(other, target, -10.0)
			text = "%s adopted a sanctions package against %s: its income falls 20%% until it is lifted." % [me, who]
		"gold":
			_effect(w, "hormuz", owner, 0.85, until, owner)
			for other in range(d.n):
				if other != owner and not d.defeated(other):
					d.change(owner, other, -10.0)
			text = "%s closed the Strait of Hormuz: all other sea trade stops. Its enemies stay shut out until it opens." % me
		"russia":
			text = _hybrid(w, owner, target, until)
		"india":
			for other in range(d.n):
				if other != owner and not d.defeated(other):
					d.change(owner, other, 12.0)
			text = "%s dealt with every camp at once: relations with every nation rise." % me
		"japan":
			if not preload("res://scripts/additional_powers.gd").pay(w, owner, {"money": p.cost}):
				return "Insufficient resources"
			d.change(owner, target, 25.0)
			d.set_flag(d.nap, owner, target, true)
			text = "%s sent development aid to %s: relations rise and a non-aggression pact is signed." % [me, who]
		"turkiye":
			if d.at_war(owner, target):
				d.make_peace(owner, target)
				d.change(owner, target, 10.0)
				text = "Talks in Istanbul: %s and %s make peace." % [me, who]
			else:
				var other := _war_of(w, target, owner)
				d.make_peace(target, other)
				d.change(owner, target, 10.0)
				d.change(owner, other, 10.0)
				text = "Talks in Istanbul: %s and %s make peace." % [who, d.name_of(other)]
		"israel":
			text = _mossad(w, owner, target)
	if Policies.standing(identity(w, owner)):
		Policies.adopt(w, identity(w, owner), str(p.name), owner, target if p.target else -1, before)
	w.power_ready[owner] = w.game_time + float(p.cooldown)
	w.power_uses.append({"owner": owner, "power": identity(w, owner), "target": target, "time": w.game_time})
	if w.hud != null and (owner == 0 or target == 0 or identity(w, owner) in ["gold", "india"]):
		w.hud.notice(text)
	if d.has_signal("changed"):
		d.changed.emit()
	return text

static func _effect(w: Node, kind: String, nation: int, value: float, until: float, by: int) -> void:
	w.power_effects.append({"kind": kind, "nation": nation, "value": value, "until": until, "by": by})

## A nation `target` is at war with, other than `besides`, or -1.
static func _war_of(w: Node, target: int, besides: int) -> int:
	var d: Node = w.diplomacy
	for other in range(d.n):
		if other != target and other != besides and not d.defeated(other) and d.at_war(target, other):
			return other
	return -1

## Russia's deniable campaign: one building burned, the income dented, and a
## trade shipment to the player lost.
static func _hybrid(w: Node, owner: int, target: int, until: float) -> String:
	var d: Node = w.diplomacy
	var theirs: Array = w.buildings.filter(func(b): return b.owner == target and not b.dead and b.built and b.key != "hq")
	if not theirs.is_empty():
		var b: Dictionary = theirs[randi() % theirs.size()]
		w.damage(b, b.max_hp * 0.3, {"owner": owner, "dead": true, "key": "saboteurs", "covert": true})
	_effect(w, "income", target, 0.88, until, owner)
	if target == 0 and w.market != null:
		w.market.sabotaged += 1
	d.change(owner, target, -8.0)
	return "Sabotage in %s: a cable cut, a depot burned, a rail line wrecked. %s suspects %s." % [d.name_of(target), d.name_of(target), "you" if owner == 0 else d.name_of(owner)]

static func _mossad(w: Node, owner: int, target: int) -> String:
	var d: Node = w.diplomacy
	var hit := false
	var theirs: Array = w.buildings.filter(func(b): return b.owner == target and not b.dead and b.built and b.key != "hq")
	if not theirs.is_empty():
		var b: Dictionary = theirs[randi() % theirs.size()]
		w.damage(b, minf(b.max_hp * 0.5, 450.0), {"owner": owner, "dead": true, "key": "covert", "covert": true})
		hit = true
	if owner == 0:
		w.research.points += 250.0
		if w.espionage != null:
			w.espionage.add_report(target, "reconDossier", "Mossad dossier on %s" % d.name_of(target), 30.0)
	else:
		for n in w.ai.nations:
			if n.id == owner:
				n.tech = minf(10.0, float(n.get("tech", 0.0)) + 0.5)
	return "A Mossad operation in %s: %sa dossier and research stolen, and nothing traced." % [d.name_of(target), "sabotage in its industry, " if hit else ""]

# ---------------------------------------------------------------- effects

static func _active(w: Node) -> Array:
	return w.power_effects.filter(func(e): return float(e.until) > w.game_time)

## What is being done to `nation` now, in words, for its card: [[text, by], ...] ("Dollar Sanctions: income
## -30%, 2:31 left"). The effects themselves are public (a sanction is announced).
static func effects_on(w: Node, nation: int) -> Array:
	var out := []
	for p in Policies.list(w):
		if (p.at == nation and Policies.against(p)) or (p.policy == "gold" and p.by != nation):
			out.append(["%s: %s, until lifted" % [p.name, Policies.words(w, p, nation)], p.by])
	for e in _active(w):
		if e.has("policy"): continue
		var left := int(ceilf(float(e.until) - w.game_time))
		var clock := "%d:%02d left" % [left / 60, left % 60]
		var by: int = int(e.get("by", -1))
		var source: String = str(power_of(w, by).get("name", "Sanctions")) if by >= 0 else "Sanctions"
		if e.kind == "income" and int(e.nation) == nation:
			out.append(["%s: income %+d%%, %s" % [source, roundi((float(e.value) - 1.0) * 100.0), clock], by])
		elif e.kind == "production" and int(e.nation) == nation:
			out.append(["%s: military production stopped, %s" % [source, clock], by])
		elif e.kind == "hormuz" and int(e.by) != nation:
			out.append(["Strait closed: income -%d%%, %s" % [int(roundf((1.0 - float(e.value)) * 100.0)), clock], by])
		elif e.kind == "sea_ban" and int(e.nation) == nation:
			out.append(["Sea trade banned, %s" % clock, by])
	return out

## Income multiplier for `nation` from sanctions, sabotage, bans and a closed strait.
static func income_mult(w: Node, nation: int) -> float:
	var m := 1.0
	if w.get("towns") != null:
		m *= w.towns.income_mult(nation) * w.politics.income_mult(nation)   # a rival's towns won and lost, its laws and blocs
	var policies := 1.0
	for e in _active(w):
		if (e.kind == "income" and int(e.nation) == nation) or (e.kind == "hormuz" and int(e.by) != nation):
			if e.has("policy"): policies *= Policies.value(w, e, nation)
			else: m *= float(e.value)
	return m * maxf(policies, Policies.FLOOR)

## How fast the military factories of `nation` work under export controls: the harshest one counts, 0 a full stop.
static func production_mult(w: Node, nation: int) -> float:
	var m := 1.0
	for e in _active(w):
		if e.kind == "production" and int(e.nation) == nation: m = minf(m, Policies.value(w, e))
	return m

## Military production of `nation` stopped by export controls.
static func production_blocked(w: Node, nation: int) -> bool:
	return production_mult(w, nation) <= 0.0

## Sea trade of `nation` stopped by a closed strait.
static func sea_closed(w: Node, nation: int) -> bool:
	return w.power_effects.any(func(e): return Policies.closes_sea(w, e, nation))   # (and an insurance ban or a closed canal: additional_powers.gd)

const MILITARY := ["barracks", "tankFactory", "airfield", "helipad", "forwardBase", "shipyard", "missileSilo"]

## Rival nations use their powers: mostly on the player when at war with it.
static func update(w: Node, delta: float) -> void:
	Policies.review(w)
	preload("res://scripts/additional_powers.gd").step(w, delta)
	w.power_effects = _active(w)
	if w.ai == null:
		return
	w.power_think -= delta
	if w.power_think > 0.0:
		return
	w.power_think = 5.0
	Policies.reconsider(w)
	var d: Node = w.diplomacy
	for n in w.ai.nations:
		if n.defeated or ready_in(w, n.id) > 0.0 or power_of(w, n.id).is_empty():
			continue
		if w.game_time < 240.0:
			continue   # nobody reaches for the big levers in the opening minutes
		var p := power_of(w, n.id)
		if preload("res://scripts/additional_powers.gd").has_power(identity(w, n.id)):
			var candidate: int = preload("res://scripts/additional_powers.gd").ai_target(w, n.id)
			if blocked(w, n.id, candidate) == "": use(w, n.id, candidate)
			continue
		var foe := -1
		for other in range(d.n):
			if other != n.id and not d.defeated(other) and d.at_war(n.id, other) and not Policies.on(w, identity(w, n.id), n.id, other):
				foe = other
				if other == 0: break
		match identity(w, n.id):
			"india":
				if randf() < 0.3: use(w, n.id)
			"gold":
				if foe >= 0 and randf() < 0.25: use(w, n.id)
			"japan":
				var friend := -1
				for other in range(d.n):
					if other != n.id and not d.defeated(other) and not d.at_war(n.id, other) and d.rel(n.id, other) < 0.0:
						friend = other
				if friend >= 0 and randf() < 0.3: use(w, n.id, friend)
			"turkiye":
				if foe >= 0 and randf() < 0.2: use(w, n.id, foe)
			_:
				if foe >= 0 and p.target and randf() < 0.35: use(w, n.id, foe)

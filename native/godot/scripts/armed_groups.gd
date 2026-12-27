extends RefCounted
## Armed groups: a few men who answer to no government, and are more violent than any (native/WORLD-2026-12-26.md). Their names
## are invented.
##
## A group forms where a state is weak: a people tired of war, towns held by a stranger, a war at home, and the ground such
## groups find in that country (national_doctrine.OF). It needs no cause and no declaration. It bombs its host and its host's
## neighbours, grows on disorder, and fades when the state is steady or hunts it. An attack abroad is a quarrel between two
## states: the victim holds the shelter against the host (disputes.gd), and wars have begun over that.
##
## Everything kept on a group is a plain number or word (save.gd).

const Doctrine := preload("res://scripts/national_doctrine.gd")
const NAMES := ["the Ash Front", "the Night Brigade", "the Iron Oath", "the Broken Chain", "the Black Wadi", "the Grey Column", "the Third Dawn", "the Salt Road Army", "the Severed Hand", "the Winter Cell"]
const STEP := 5.0
const FIRST := 420.0           # nobody is bombed in the opening minutes
const FORM := 200.0            # seconds between two chances for a new group
const EVERY := 190.0           # between two attacks of a group of middling strength
const HUNT_COST := 350.0

var w: Node
var groups: Array = []         # {name, host, strength, next, attacks, hunted}
var attacks := 0
var _t := 0.0
var _form := FORM

func _init(world: Node) -> void:
	w = world

func enabled() -> bool:
	return w.disputes != null and w.disputes.enabled()

func update(delta: float) -> void:
	if not enabled() or w.match_stopped(): return
	_t += delta
	if _t < STEP: return
	var dt := _t
	_t = 0.0
	step(dt)

func _pace() -> float:
	return maxf(float(w.diplomacy.speed), 0.1)

func _alive(id: int) -> bool:
	return id == 0 or not w.diplomacy.defeated(id)

## 0 (a steady state) to about 2 (one that is coming apart).
func disorder(id: int) -> float:
	var v := Doctrine.ground(w, id) * (0.45 if id > 0 else 0.25)
	if w.support != null: v += clampf((52.0 - w.support.value(id)) / 40.0, 0.0, 1.0)
	if not w.diplomacy.enemies_of(id).is_empty(): v += 0.2
	if w.towns != null and w.towns.enabled(): v += minf(0.6, 0.2 * w.towns.halls(id).filter(func(b): return w.towns.occupied(b)).size())
	return v

func step(dt: float) -> void:
	var d: Node = w.diplomacy
	_form -= dt * _pace()
	if _form <= 0.0 and w.game_time * _pace() > FIRST * 0.6:
		_form = FORM * randf_range(0.7, 1.3)
		if groups.size() < 1 + d.n / 3:
			var weak: Array = range(d.n).filter(func(i): return _alive(i) and not groups.any(func(g): return int(g.host) == i))
			weak.sort_custom(func(a, b): return disorder(a) > disorder(b))
			if not weak.is_empty() and randf() < disorder(weak[0]): form(weak[0])
	for g in groups.duplicate():
		if not _alive(int(g.host)):   # the state is gone: so is whoever hid behind it, or they move next door
			_move(g)
			if not g in groups: continue
		var hold := 0.35 if w.politics != null and w.politics.enabled and int(w.politics.state[int(g.host)].laws.security) > 0 else 0.0
		g.strength = clampf(float(g.strength) + (disorder(int(g.host)) - 0.45 - hold) * dt * _pace() * 0.05, 0.0, 100.0)
		if float(g.strength) <= 5.0:
			_end(g, "is broken up")
			continue
		g.next = float(g.next) - dt * _pace()
		if float(g.next) <= 0.0:
			g.next = EVERY * randf_range(0.7, 1.4) * lerpf(1.4, 0.7, float(g.strength) / 100.0)
			attack(g)

func form(host: int) -> Dictionary:
	var free: Array = NAMES.filter(func(x): return not groups.any(func(g): return g.name == x))
	if free.is_empty(): return {}
	var g := {"name": free.pick_random(), "host": host, "strength": 35.0, "next": maxf(FIRST - w.game_time * _pace(), 0.0) + EVERY * randf_range(0.5, 1.0), "attacks": 0, "hunted": -999.0}
	groups.append(g)
	w.hud.notice("%s: an armed group calling itself %s has formed in %s." % ["Security" if host == 0 else "World news", g.name, "your country" if host == 0 else w.diplomacy.name_of(host)])
	return g

func _move(g: Dictionary) -> void:
	var weak: Array = range(w.diplomacy.n).filter(_alive)
	weak.sort_custom(func(a, b): return disorder(a) > disorder(b))
	if weak.is_empty() or disorder(weak[0]) < 0.3: _end(g, "scatters")
	else: g.host = weak[0]

func _end(g: Dictionary, how: String) -> void:
	groups.erase(g)
	w.hud.notice("%s: %s %s." % ["Security" if int(g.host) == 0 else "World news", str(g.name).capitalize() if not str(g.name).begins_with("the ") else "The " + str(g.name).trim_prefix("the "), how])

## Where the next bomb goes: at home, or across the border to whoever its host likes least.
func _victim(g: Dictionary) -> int:
	var host := int(g.host)
	if randf() < 0.45: return host
	var others: Array = range(w.diplomacy.n).filter(func(i): return i != host and _alive(i))
	if others.is_empty(): return host
	others.sort_custom(func(a, b): return w.diplomacy.rel(host, a) < w.diplomacy.rel(host, b))
	return others[0] if randf() < 0.6 else others.pick_random()

func attack(g: Dictionary, on := -1) -> Dictionary:
	var victim := on if on >= 0 else _victim(g)
	var host := int(g.host)
	var b = w.espionage._random_building(victim)
	if b == null: return {}
	g.attacks = int(g.attacks) + 1
	attacks += 1
	g.strength = minf(100.0, float(g.strength) + 3.0)
	var at: Vector3 = b.root.position
	var what: String = str(b.def.name).to_lower()
	w.espionage.covert_damage(b, float(b.max_hp) * lerpf(0.25, 0.6, float(g.strength) / 100.0))
	for u in w.units:   # the soldiers who stood there
		if int(u.owner) == victim and not u.dead and not u.get("fly", false) and u.node.position.distance_to(at) < 9.0: u.hp = maxf(1.0, float(u.hp) - float(u.max_hp) * 0.35)
	if w.politics != null and w.politics.enabled: w.politics.please("citizens", -5.0, victim)
	if victim != host:
		w.diplomacy.change(host, victim, -7.0)
		w.disputes.note(host, victim, "shelter")
		# A government that does such things goes after the camp itself, across the border.
		if victim > 0 and w.operations != null and "groups" in Doctrine.of(w, victim).aims and not w.diplomacy.allied(victim, host) and w.diplomacy.enemies_of(victim).is_empty() and randf() < 0.15 + 0.3 * w.diplomacy.aggression_of(victim):
			w.operations.rival_open(victim, host, "groups")
	var from: String = "" if victim == host else (", from %s" % ("your soil" if host == 0 else w.diplomacy.name_of(host)))
	if victim == 0: w.hud.notice("TERROR ATTACK: %s bombs your %s%s." % [g.name, what, from], at)
	else: w.hud.notice("World news: %s bombs a %s in %s%s." % [g.name, what, w.diplomacy.name_of(victim), from])
	if victim == 0 and host > 0 and not w.diplomacy.at_war(0, host) and float(g.get("asked", -999.0)) + 300.0 < w.game_time:
		g.asked = w.game_time
		_ask(g)
	elif host == 0 and victim > 0 and float(g.get("asked", -999.0)) + 300.0 < w.game_time:
		g.asked = w.game_time
		w.hud.choose("ARMED GROUP ON YOUR SOIL", "%s holds you to blame for %s, which hides in your country." % [w.diplomacy.name_of(victim), g.name], [
			["Hunt them ($%d)" % int(HUNT_COST), "good", func(): w.hud.notice(hunt(g)), "Weakens the group"],
			["It is not our affair", "bad", func(): w.diplomacy.change(0, victim, -8.0), "Relations -8"]])
	return b

func _ask(g: Dictionary) -> void:
	var host := int(g.host)
	var name: String = w.diplomacy.name_of(host)
	w.hud.choose("AFTER THE ATTACK", "%s struck you from %s. What do you ask of its government?" % [g.name, name], [
		["Act against them", "", func(): w.hud.notice(press(g)), "It may, if it is willing and able"],
		["Hunt them yourself ($%d)" % int(HUNT_COST), "", func(): w.hud.notice(hunt(g)), "On its soil: it may take offence"],
		["Strike the camp", "bad", func(): w.hud._operation(host, "groups"), "A military operation on its soil, short of war"],
		["Let it pass", "", func(): pass, "The shelter it gives stands as a cause against it"]])

## You ask the host to act.
func press(g: Dictionary) -> String:
	if not g in groups: return "The group is gone."
	var host := int(g.host)
	var name: String = w.diplomacy.name_of(host)
	if randf() < clampf(0.45 + w.diplomacy.rel(0, host) / 160.0 - disorder(host) * 0.15, 0.08, 0.9):
		g.strength = float(g.strength) - 35.0
		w.diplomacy.change(0, host, 5.0)
		var q: Dictionary = w.disputes.of(0, host)
		if q.get("causes", {}).has("shelter"): q.causes.erase("shelter")
		if float(g.strength) <= 5.0: _end(g, "is broken up")
		return "%s sends its police against %s." % [name, g.name]
	w.disputes.note(host, 0, "shelter")
	return "%s says there is no such group on its soil." % name

func hunt_blocked(g: Dictionary) -> String:
	if float(g.hunted) + 60.0 > w.game_time: return "Your men are still out: %d seconds" % ceili(float(g.hunted) + 60.0 - w.game_time)
	return "" if float(w.economy.res.money) >= HUNT_COST else "Costs $%d" % int(HUNT_COST)

func hunt(g: Dictionary) -> String:
	if not g in groups: return "The group is gone."
	var why := hunt_blocked(g)
	if why != "": return why + "."
	w.economy.pay({"money": HUNT_COST})
	g.hunted = w.game_time
	var host := int(g.host)
	var chance := 0.5 + 0.08 * mini(w.espionage.ready_agents().size(), 4) + (0.2 if host == 0 else 0.0)
	var words := ""
	if randf() < chance:
		g.strength = float(g.strength) - 45.0
		words = "Your men find a camp of %s." % g.name
		if float(g.strength) <= 5.0: _end(g, "is broken up")
	else: words = "%s was warned: the camp is empty." % ("The " + str(g.name).trim_prefix("the "))
	if host > 0 and not w.diplomacy.allied(0, host) and randf() < 0.4:
		w.disputes.note(0, host, "incident")
		w.diplomacy.change(0, host, -8.0)
		words += " %s protests: this was its soil." % w.diplomacy.name_of(host)
	return words

func capture() -> Dictionary:
	return {"groups": groups, "form": _form, "attacks": attacks}.duplicate(true)

func restore(data: Dictionary) -> void:
	groups = data.get("groups", []).duplicate(true)
	for g in groups: g.host = int(g.host)
	_form = float(data.get("form", FORM))
	attacks = int(data.get("attacks", 0))

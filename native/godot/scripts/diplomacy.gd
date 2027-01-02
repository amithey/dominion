extends Node
## Diplomacy between all nations, ported from js/diplomacy.js (core relations).
## Every pair has a relation score (-100..100) and treaty flags: war, alliance,
## trade pact and non-aggression pact. The player can declare war, offer
## peace, send a gift, and propose a trade pact, a non-aggression pact or an
## alliance, with the browser's thresholds and odds. Every 10 seconds: AI
## pairs drift and sign ceasefires (their wars come from quarrels: disputes.gd); peacetime
## relations with the player go back to where they rest; trade pacts pay both sides $40. Declaring war
## ends every treaty between the two, and allies of the victim may join in.
## Foreign governments also write to the player with proposals to accept or
## decline.

signal changed

const TICK := 10.0
const GIFT := 250.0
const EMBASSY_WARMTH := 0.5     ## relations a tick (10 s) per embassy with each nation at peace
const EMBASSY_CEILING := 50.0   ## embassies do not warm relations past this

var world: Node
var n := 0
var score := []
var war := []
var alliance := []
var pact := []
var nap := []
var aggression := 0.35
var _tick := 0.0
var _next_letter := 240.0      # no foreign mail in the first four minutes
var speed := 1.0
var contacts: Node

func setup(world_node: Node, nations: int, difficulty_aggression: float, time_speed := 1.0) -> void:
	world = world_node
	n = nations
	aggression = difficulty_aggression
	speed = time_speed
	_next_letter /= speed
	var grids := [score, war, alliance, pact, nap]
	for g in range(grids.size()):
		for a in range(n):
			var row := []
			row.resize(n)
			row.fill(0.0 if g == 0 else false)
			grids[g].append(row)
	for a in range(0, n):
		for b in range(a + 1, n):
			set_score(a, b, floorf((randf() - 0.4) * 50.0) if a > 0 else floorf((randf() - 0.5) * 30.0))
	contacts = preload("res://scripts/diplomatic_contacts.gd").new()
	contacts.world = world
	add_child(contacts)

func name_of(id: int) -> String:
	return world.map.nations[id].name

func rel(a: int, b: int) -> float:
	return score[a][b]

func set_score(a: int, b: int, value: float) -> void:
	if world != null and world.get("match_config") != null and world.match_config.has("blocs"):   # (start_terms.gd)
		if Terms.together(world.match_config, a, b): value = maxf(value, Terms.WITHIN)
		elif Terms.across(world.match_config, a, b): value = minf(value, Terms.ACROSS)
	score[a][b] = clampf(value, -100.0, 100.0)
	score[b][a] = score[a][b]

func change(a: int, b: int, delta: float) -> void:
	var ai: RefCounted = world.directorate.effects if delta >= 3.0 and world.get("directorate") != null else null
	if ai != null:   # AI prepares the talks: a step that warms relations counts for more (ai_effects.gd)
		var extra: float = minf(delta * ai.warmth(a, b), 100.0 - rel(a, b) - delta)
		if extra > 0.0:
			delta += extra
			ai.warmed(a, b, extra)
	set_score(a, b, rel(a, b) + delta)

func set_flag(grid: Array, a: int, b: int, value: bool) -> void:
	if value and is_same(grid, alliance) and Terms.across(world.match_config, a, b): return
	if value and is_same(grid, war) and Terms.together(world.match_config, a, b): return
	grid[a][b] = value
	grid[b][a] = value

func at_war(a: int, b: int) -> bool:
	return a != b and war[a][b]

func allied(a: int, b: int) -> bool:
	return a != b and alliance[a][b]

func defeated(id: int) -> bool:
	if id == 0 or world.ai == null:
		return false
	for nation in world.ai.nations:
		if nation.id == id:
			return nation.defeated
	return false

# ---------------------------------------------------------------- war and peace

func declare_war(a: int, b: int, reason := "") -> void:
	if a == b or war[a][b]:
		return
	if Terms.together(world.match_config, a, b):
		if a == 0: world.hud.notice("%s is your ally to the end of this match." % name_of(b))
		return
	var broke_nap: bool = nap[a][b]
	set_flag(war, a, b, true)
	if world != null and world.get("chronicle") != null: world.chronicle.war_declared(a, b)
	if world != null and world.get("support") != null:
		world.support.war_declared(a, b)   # the attacked rally; an unprovoked democracy pays
	if world != null and world.get("un") != null and world.un != null and not (world.get("modes") != null and world.modes.active() and world.modes.enemy in [a, b]):   # (the war a defence or front line match is about is not up for a vote)
		world.un.war_declared(a, b, reason)   # an aggression goes before the Security Council
	if world != null and world.get("standoffs") != null:
		world.standoffs.war_declared(a, b, reason)   # was it announced? who had promised to help? (standoffs.gd)
	if world != null and world.get("disputes") != null:
		world.disputes.war_declared(a, b, reason.contains("ally") or reason.contains("coalition") or reason.contains("client state"))   # over what? (disputes.gd)
		if broke_nap: world.disputes.note(a, b, "betrayal")
	if world != null and world.get("operations") != null: world.operations.war_declared(a, b)
	if world != null and world.get("blocs") != null: world.blocs.war_declared(a, b, reason.contains("ally") or reason.contains("coalition") or reason.contains("client state"))   # an attack on one member (blocs.gd)
	for grid in [alliance, pact, nap]:
		set_flag(grid, a, b, false)
	set_score(a, b, -100.0)
	if a == 0 or b == 0:
		var other := b if a == 0 else a
		world.hud.notice(reason if reason != "" else ("You declared war on %s!" % name_of(other) if a == 0 else "%s has declared war on you!" % name_of(a)), Vector3.INF, "war" if a != 0 or reason != "" else "")
		if broke_nap and a == 0:
			world.hud.notice("You broke a non-aggression pact: every nation trusts you less.")
			for i in range(1, n):
				if i != other:
					change(0, i, -8.0)
		# Allies of whoever was attacked may join the war against the aggressor.
		for i in range(1, n):
			if i != a and i != b and allied(b, i) and not war[i][a] and not defeated(i) and not (world.get("blocs") != null and world.blocs.together(b, i, "defence")) and randf() < 0.5:   # (a bloc has its own answer)
				declare_war(i, a, "%s joins the war as an ally of %s!" % [name_of(i), "you" if b == 0 else name_of(b)])
	else:
		world.hud.notice("World news: %s declared war on %s." % [name_of(a), name_of(b)])
	# A fixed bloc stands as one. You are asked, never dragged in.
	for i in range(0, n):
		for side in [[a, b], [b, a]]:
			if i in side or not Terms.together(world.match_config, i, side[0]) or defeated(i) or defeated(side[1]) or war[i][side[1]]: continue
			if i == 0: world.hud.notice("%s, your ally, is at war with %s. You may join from Diplomacy." % [name_of(side[0]), name_of(side[1])], Vector3.INF, "war")
			else: declare_war(i, side[1], "%s stands with %s in the war against %s." % [name_of(i), "you" if side[0] == 0 else name_of(side[0]), "you" if side[1] == 0 else name_of(side[1])])
	changed.emit()

func make_peace(a: int, b: int) -> void:
	if world != null and world.get("chronicle") != null and war[a][b]: world.chronicle.peace_made(a, b)
	set_flag(war, a, b, false)
	if world != null and world.get("engagement") != null:
		world.engagement.end_between(a, b)
	if world != null and world.get("operations") != null: world.operations.end_between(a, b)
	if world != null and world.get("power_effects") != null: Statecraft.war_over(world, a, b)
	set_score(a, b, -30.0 if a == 0 or b == 0 else -40.0)
	if world != null and world.get("disputes") != null: world.disputes.peace_made(a, b)   # a truce
	changed.emit()

func army_strength(id: int) -> int:
	return world.units.filter(func(u): return u.owner == id and not u.dead and u.dmg > 0.0).size()

## Player actions. Each returns the message shown to the player.
func offer_peace(other: int) -> String:
	if defeated(other):
		return "%s has fallen: there is no government to make peace with." % name_of(other)
	if not at_war(0, other):
		return "You are not at war with %s." % name_of(other)
	var weary: float = (50.0 - world.support.value(other)) / 150.0 if world.get("support") != null else 0.0   # a weary rival takes peace sooner
	var chance := clampf(0.35 + (army_strength(0) - army_strength(other)) * 0.04 + (1.0 - aggression_of(other)) * 0.3 + preload("res://scripts/regime_change.gd").fear_bonus(world) + weary, 0.05, 0.9)
	if randf() < chance:
		make_peace(0, other)
		return "%s accepted your peace offer. The guns fall silent." % name_of(other)
	return "%s rejected your peace offer. The war continues." % name_of(other)

func gift(other: int) -> String:
	if defeated(other):
		return "%s has fallen: there is no one to receive a gift." % name_of(other)
	if not world.economy.pay({"money": GIFT}):
		return "A meaningful gift costs $%d." % int(GIFT)
	var corps: bool = world.research != null and world.research.bonus("warmRelations") >= 1.0
	change(0, other, 18.0 if corps else 9.0)  # the Diplomatic Corps doubles a gift's effect
	changed.emit()
	return "Gift sent to %s. Relations improved." % name_of(other)

func propose_pact(other: int) -> String:
	if defeated(other):
		return "%s has fallen: there is no government to sign with." % name_of(other)
	if at_war(0, other):
		return "No trade during war."
	if pact[0][other]: return "A trade pact is already active."
	if rel(0, other) < 20.0:
		return "Relations too cold for a trade pact (+20 needed)."
	set_flag(pact, 0, other, true)
	change(0, other, 10.0)
	changed.emit()
	return "Trade pact signed with %s: $40 every 10 seconds for both sides." % name_of(other)

func propose_nap(other: int) -> String:
	if defeated(other):
		return "%s has fallen: there is no government to sign with." % name_of(other)
	if at_war(0, other):
		return "You cannot sign a non-aggression pact during war."
	if nap[0][other]:
		return "A non-aggression pact is already active."
	if rel(0, other) < 10.0:
		return "Relations need to be at least +10 for a non-aggression pact."
	if randf() < clampf(0.45 + rel(0, other) / 120.0 + preload("res://scripts/regime_change.gd").fear_bonus(world), 0.25, 0.9):
		set_flag(nap, 0, other, true)
		change(0, other, 8.0)
		changed.emit()
		return "Non-aggression pact signed with %s. Neither side will start a war." % name_of(other)
	change(0, other, -3.0)
	return "%s refuses the non-aggression pact." % name_of(other)

func propose_alliance(other: int) -> String:
	if defeated(other):
		return "%s has fallen: there is no government to ally with." % name_of(other)
	if at_war(0, other):
		return "Make peace first."
	if allied(0, other): return "Already allied."
	if Terms.across(world.match_config, 0, other): return "%s stands in the other bloc for this whole match." % name_of(other)
	if rel(0, other) < 55.0:
		return "They need a relation of at least +55 to consider an alliance."
	if randf() < 0.75:
		set_flag(alliance, 0, other, true)
		change(0, other, 15.0)
		changed.emit()
		return "Alliance formed with %s! They may join your wars." % name_of(other)
	return "%s politely declined the alliance — for now." % name_of(other)

## Asks an ally to join the player's war against `target`.
func request_joint_war(ally: int, target: int) -> String:
	if ally == target or defeated(ally) or defeated(target) or not allied(0, ally) or not at_war(0, target) or at_war(ally, target):
		return ""
	if randf() < clampf(0.4 + rel(0, ally) / 200.0, 0.3, 0.85):
		declare_war(ally, target, "%s joins your war against %s!" % [name_of(ally), name_of(target)])
		return ""
	change(0, ally, -4.0)
	return "%s will not join this war." % name_of(ally)

# ---------------------------------------------------------------- AI decisions

## Whether AI nation `id` is willing to start a war with `other` now.
const RegimeChange := preload("res://scripts/regime_change.gd")
const Terms := preload("res://scripts/start_terms.gd")
const Statecraft := preload("res://scripts/ai_statecraft.gd")

func ai_wants_war(id: int, other: int) -> bool:
	if at_war(id, other) or allied(id, other) or nap[id][other]:
		return false
	if preload("res://scripts/regime_change.gd").restrains(world, id, other):
		return false   # a client state of `other`, or a world that fears that United States
	if world != null and world.get("support") != null and world.support.value(id) < 35.0:
		return false   # a weary people will not back another war (war_support.gd)
	if world != null and world.get("tests") != null and world.tests != null and world.tests.believed(other) and rel(id, other) > -70.0:
		return false   # a deterrent just proven by a nuclear test (nuclear_tests.gd)
	if world != null and preload("res://scripts/additional_powers.gd").bonus(world, other, "deterred") > 0.0 and rel(id, other) > -70.0:
		return false   # a French nuclear guarantee over `other` (additional_powers.use_forward_deterrence)
	if world != null and world.get("standoffs") != null and rel(id, other) > -85.0 and world.standoffs.deters(id, other):
		return false   # a guarantee or a red line that is believed (standoffs.gd)
	if world != null and world.get("blocs") != null and rel(id, other) > -85.0 and (world.blocs.deters(id, other) or world.missions.deters(id, other)):
		return false   # a bloc that stands together, or an army that has just trained with a friend (blocs.gd, peace_missions.gd)
	if world != null and world.get("disputes") != null and world.disputes.enabled() and world.disputes.cause(id, other) == "":
		return false   # nobody goes to war for nothing (disputes.gd)
	return rel(id, other) < -35.0

## A rival government's aggression: its own difficulty (ai.gd), else the match's.
func aggression_of(id: int) -> float:
	return world.ai.aggression_of(id) if world != null and world.ai != null and not world.ai.nations.is_empty() else aggression

## Enemies of AI nation `id`, player first.
func enemies_of(id: int) -> Array:
	var out := []
	for i in range(n):
		if at_war(id, i) and not defeated(i):
			out.append(i)
	return out

func _process(delta: float) -> void:
	if world == null or world.hud == null:
		return
	_tick += delta * speed
	if _tick >= TICK:
		_tick -= TICK
		tick()
	_next_letter -= delta
	if _next_letter <= 0.0:
		_next_letter = randf_range(150.0, 260.0) / speed
		write_letter()

func tick() -> void:
	for a in range(1, n):
		if defeated(a):
			continue
		for b in range(a + 1, n):
			if defeated(b):
				continue
			change(a, b, (randf() - 0.5) * 3.0 + (clampf((world.disputes.natural(a, b) - rel(a, b)) * 0.05, -1.5, 1.5) if world.get("disputes") != null and not war[a][b] else 0.0))
			if not war[a][b] and rel(a, b) >= 55.0:
				if not pact[a][b]: set_flag(pact, a, b, true)
				elif not nap[a][b]: set_flag(nap, a, b, true)
			if pact[a][b] and not war[a][b]:
				for owner in [a, b]:
					var partner = world.market.ai_nation(owner)
					if partner != null: partner.money += 40.0
			if war[a][b] and randf() < 0.04 + (maxf(0.0, 40.0 - minf(world.support.value(a), world.support.value(b))) / 200.0 if world.get("support") != null else 0.0):   # weary peoples make peace sooner
				Statecraft.peace(world, a, b)
		# In peace relations with the player go back to where they rest: old ties and
		# enmities, treaties, and any quarrel between the two (disputes.natural).
		if not war[0][a]:
			var rest: float = world.disputes.natural(0, a) if world.get("disputes") != null else 0.0
			var drift := clampf((rest - rel(0, a)) * 0.05, -1.2, 0.6)
			if rel(0, a) < 0.0 and world.research and world.research.bonus("warmRelations") >= 1.0: drift += 0.7
			# Embassies keep up relations with every nation at peace (two count), up to +50.
			if world.economy != null and rel(0, a) < EMBASSY_CEILING:
				drift += EMBASSY_WARMTH * mini(world.economy.owned("embassy"), 2)
			change(0, a, drift)
		if pact[0][a] and not war[0][a]:
			world.economy.res.money += 40.0
			for nation in world.ai.nations:
				if nation.id == a:
					nation.money += 40.0
	changed.emit()

# A foreign government writes with a proposal that fits the relationship.
func write_letter() -> void:
	var candidates := range(1, n).filter(func(i): return not defeated(i))
	if candidates.is_empty():
		return
	var id: int = candidates[randi() % candidates.size()]
	var r := rel(0, id)
	if at_war(0, id):
		if army_strength(id) < army_strength(0) or randf() < 0.3:
			world.hud.ask("%s proposes a ceasefire." % name_of(id), _accept.bind("peace", id), _decline.bind(id, 5.0))
	elif r >= 55.0 and not allied(0, id):
		world.hud.ask("%s proposes an alliance." % name_of(id), _accept.bind("alliance", id), _decline.bind(id, 8.0))
	elif r >= 15.0 and not pact[0][id]:
		world.hud.ask("%s proposes a trade pact ($40 every 10 s for both)." % name_of(id), _accept.bind("pact", id), _decline.bind(id, 4.0))
	elif r < -20.0:
		world.hud.ask("%s demands $200 in tribute, or relations will suffer." % name_of(id), _accept.bind("tribute", id), _decline.bind(id, 15.0))
	elif not nap[0][id]:
		world.hud.ask("%s asks for a non-aggression pact." % name_of(id), _accept.bind("nap", id), _decline.bind(id, 3.0))

func _accept(kind: String, id: int) -> void:
	# A letter waits for its answer; the world does not. An offer made in peace
	# lapses if war has come since, and no government is left to sign with a
	# fallen nation (it used to leave you allied with, or trading with, a nation
	# at war with you).
	if defeated(id):
		world.hud.notice("%s has fallen: its offer lapsed." % name_of(id))
		return
	if kind in ["alliance", "pact", "nap", "tribute"] and at_war(0, id):
		world.hud.notice("The offer from %s lapsed: you are now at war." % name_of(id))
		return
	if kind == "peace" and not at_war(0, id):
		return
	match kind:
		"peace":
			make_peace(0, id)
			world.hud.notice("Ceasefire with %s." % name_of(id))
		"alliance":
			set_flag(alliance, 0, id, true)
			change(0, id, 15.0)
		"pact":
			set_flag(pact, 0, id, true)
			change(0, id, 10.0)
		"nap":
			set_flag(nap, 0, id, true)
			change(0, id, 8.0)
		"tribute":
			if world.economy.pay({"money": 200.0}):
				var recipient = world.market.ai_nation(id) if world.get("market") != null else null
				if recipient != null:
					recipient.money += 200.0
				change(0, id, 12.0)
			else:
				change(0, id, -15.0)
				world.hud.notice("You cannot pay: %s is offended." % name_of(id))
	changed.emit()

func _decline(id: int, cost: float) -> void:
	if defeated(id):
		return
	change(0, id, -cost)
	changed.emit()

# ---------------------------------------------------------------- panel text

func status_text(other: int) -> String:
	if defeated(other):
		return "defeated"
	var parts := []
	if at_war(0, other):
		parts.append("AT WAR")
	if allied(0, other):
		parts.append("ally")
	if pact[0][other]:
		parts.append("trade pact")
	if nap[0][other]:
		parts.append("non-aggression")
	if parts.is_empty():
		parts.append("peace")
	return ", ".join(PackedStringArray(parts))

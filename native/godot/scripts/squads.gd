extends Node3D
## A foot unit is a squad: ordered, paid for, trained and sent out as one, as in life and in Defilade. Its health is its men:
## every ninth of a nine-man squad's health is one of them. As men fall a rifle squad's fire thins; a gun, a mortar or a
## launcher keeps firing while one man is left to serve it. Beside a barracks, a headquarters or a forward base, out of
## contact, replacements join one at a time, each for his share of the squad's price.
##
## Prices, training and how many men: prices.gd. The men one sees: squad_figures.gd. In the unit: squad (men at full strength).
## Nothing here is saved: the men follow from the health.
const Prices := preload("res://scripts/prices.gd")
const POSTS := ["barracks", "hq", "forwardBase"]
const REACH := 55.0            # metres from a post at which replacements join (Defilade's own figure)
const EVERY := 6.0             # seconds a man
const QUIET := 8.0             # seconds since the last hit
const RIFLES_ALONE := 0.4      # of a rifle squad's fire: what its machine gun is worth, whoever carries it

var w: Node
var figures: Node3D
var _tick := 0.0

func setup(world: Node) -> void:
	w = world
	figures = preload("res://scripts/squad_figures.gd").new()
	add_child(figures)
	figures.setup(world)

## Makes a newly spawned unit the squad its nation fields.
static func enlist(world: Node, u: Dictionary) -> void:
	var id: String = Prices.id_of(world, int(u.owner))
	var count: int = Prices.men(id, u.key)
	if count <= 1: return
	u.squad = count
	if u.key == "soldier":
		var share := count / float(Prices.ANY_SOLDIER[0])
		u.hp *= share
		u.max_hp *= share
	u.dmg *= Prices.skill(id, u.key)

static func full(u: Dictionary) -> int:
	return int(u.get("squad", 1))

## Men still on their feet.
static func men(u: Dictionary) -> int:
	if u.dead: return 0
	return clampi(ceili(float(u.hp) / maxf(float(u.max_hp), 1.0) * full(u) - 0.001), 1, full(u))

## Share of its full fire a unit still has.
static func fire(u: Dictionary) -> float:
	if not u.has("squad") or not u.get("key", "") in Prices.RIFLES: return 1.0
	return RIFLES_ALONE + (1.0 - RIFLES_ALONE) * men(u) / float(full(u))

## The post `u` could take replacements from, or null.
func post_near(u: Dictionary) -> Variant:
	var at: Vector3 = u.node.position
	for b in w.buildings:
		if b.owner == u.owner and b.key in POSTS and b.built and not b.dead and b.get("supplied", true) and not w.disabled(b):
			if Vector2(b.root.position.x - at.x, b.root.position.z - at.z).length() <= REACH: return b
	return null

func can_join(u: Dictionary) -> bool:
	return u.has("squad") and not u.dead and u.hp < u.max_hp and u.get("enemy") == null and u.get("garrison_building") == null \
		and w.game_time - float(u.get("last_hit", -100.0)) >= QUIET

func update(delta: float) -> void:
	_tick += delta
	if _tick < 1.0: return
	var passed := _tick
	_tick = 0.0
	for u in w.units:
		if not can_join(u):
			if u.has("joining"): u.erase("joining")
			continue
		var post = post_near(u)
		if post == null:
			u.erase("joining")
			continue
		u.joining = float(u.get("joining", 0.0)) + passed
		if u.joining < EVERY: continue
		u.joining = 0.0
		var gain := minf(float(u.max_hp) / full(u), float(u.max_hp) - float(u.hp))
		if _pay(u, gain / float(u.max_hp)):
			u.hp = minf(float(u.max_hp), float(u.hp) + gain)
			u.joined_at = post.root.position

func _pay(u: Dictionary, share: float) -> bool:
	var cost: Dictionary = w.unit_defs[u.key].cost
	if int(u.owner) == 0:
		var bill := {}
		var whole: Dictionary = w.research.unit_cost(u.key, cost) if w.research != null else cost
		for res in whole: bill[res] = float(whole[res]) * share
		return w.economy.pay(bill)
	var nation = w.market.ai_nation(int(u.owner)) if w.market != null else null
	if nation == null or nation.defeated: return false
	var price: float = w.ai.weighted_cost(cost) * preload("res://scripts/national_profile.gd").cost_mult(w, int(u.owner), u.key) * share
	if float(nation.money) < price: return false
	nation.money -= price
	return true

## A line for the selection card: men on their feet, and what is said of their replacements.
func describe(units: Array) -> String:
	var on_feet := 0
	var strength := 0
	for u in units:
		on_feet += men(u)
		strength += full(u)
	var said := "Men: %d of %d" % [on_feet, strength]
	if on_feet == strength or units.any(func(u): return int(u.owner) != 0): return said
	var joining: Array = units.filter(func(u): return u.has("joining"))
	if not joining.is_empty():
		var u: Dictionary = joining[0]
		var cost: Dictionary = w.research.unit_cost(u.key, w.unit_defs[u.key].cost) if w.research != null else w.unit_defs[u.key].cost
		return said + ". Replacements are joining: one man every %d seconds, $%d each" % [int(EVERY), ceili(float(cost.get("money", 0.0)) / full(u))]
	return said + ". Bring them within %d m of a barracks, headquarters or forward base, out of contact, for replacements" % int(REACH)

## Where the next burst leaves from: any of the men, not always the leader.
func muzzle(u: Dictionary, leader: Vector3, dir: Vector3) -> Vector3:
	return figures.muzzle(u, leader, dir)

func wiped_out(u: Dictionary) -> void:
	figures.wiped_out(u)

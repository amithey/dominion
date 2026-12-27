extends RefCounted
## Operating costs in game units, not real-world dollars or litres.
const SORTIE_SECONDS := 240.0
const _AddFactions := preload("res://scripts/additional_factions.gd")
const _WarTools := preload("res://scripts/war_tools.gd")
const GUN := {"tank": 1.2, "heavyTank": 1.6, "apc": 0.25, "aaVehicle": 0.25,
	"gunboat": 0.6, "corvette": 1.0, "destroyer": 1.6}
## What a shot costs, on the curve of prices.gd and then a quarter of it: a unit of the game fires far more often than one in
## life. Interceptors, nation by nation: prices.gd intercept() and anti_air().
const SALVO := {"bomb": 4.0, "missile": 9.0, "sam": 20.0, "atgm": 6.0,
	"fpv": 0.7, "laser": 0.05, "railgun": 2.0, "hgv": 45.0,
	"guided": 15.0, "thermobaric": 6.0, "brahmos": 35.0, "swarm": 20.0,
	"rockets": 3.0, "rocket": 1.0, "torpedo": 40.0, "shell_arc": 2.0,
	"rocket_salvo": 8.0, "kamikaze": 0.0, "detonate": 0.0, "mortar": 0.65}
static func fuel_per_metre(u: Dictionary) -> float:
	if not u.get("vehicle", false): return 0.0
	if u.has("_fuel_m"): return float(u._fuel_m)
	var fm := 0.0
	if u.get("fly", false) or u.get("key", "") in ["nuclearSub", "orca", "seaDrone"]:
		fm = 0.0 # prepaid bounded sorties or fuel-free propulsion
	elif u.get("naval", false):
		fm = 0.045
	else:
		var base: String = _AddFactions.base(str(u.key))
		fm = 0.035 if base in ["tank", "heavyTank"] else (0.018 if base in ["apc", "aaVehicle"] else 0.025)
	u["_fuel_m"] = fm
	return fm
static func shot_cost(u: Dictionary, weapon: String) -> float:
	if weapon != "": return float(SALVO.get(weapon, 1.0))
	if u.has("_gun_cost"): return float(u._gun_cost)
	var base: String = _AddFactions.base(str(u.key))
	var gc := float(GUN.get(base, 1.2 if u.get("vehicle", false) or u.get("naval", false) else 0.08))
	u["_gun_cost"] = gc
	return gc
static func sortie_fuel(u: Dictionary) -> float:
	return 12.0 if u.key in ["bomber", "raider"] else (4.0 if u.key in ["drone", "akinci"] else 7.0)
static func can_pay(w: Node, owner: int, money: float, oil := 0.0) -> bool:
	if owner == 0:
		return w.economy != null and float(w.economy.res.get("money", 0.0)) >= money and float(w.economy.res.get("oil", 0.0)) >= oil
	if w.ai != null:
		for n in w.ai.nations:
			if int(n.id) == owner: return float(n.money) >= money + oil * 3.0
	return false
static func pay(w: Node, owner: int, money: float, oil := 0.0, kind := "") -> bool:
	if not is_finite(money) or not is_finite(oil) or money < 0.0 or oil < 0.0: return false
	if kind in ["shots", "intercepts"] and w.get("staff") != null: money *= 1.0 + w.staff.value(owner, "shotCost")
	if owner == 0:
		if w.economy == null: return false
		var res: Dictionary = w.economy.res
		if float(res.get("money", 0.0)) < money or float(res.get("oil", 0.0)) < oil: return false
		res.money = maxf(0.0, float(res.get("money", 0.0)) - money)
		res.oil = maxf(0.0, float(res.get("oil", 0.0)) - oil)
		if w.economy.get("military_spending") != null:
			for k in ["money", "oil"]:
				var amount: float = money if k == "money" else oil
				w.economy.military_spending[k] += amount
				w.economy.military_flow[k] += amount
			if kind != "": w.economy.military_spending[kind] = float(w.economy.military_spending.get(kind, 0.0)) + 1.0
		return true
	if w.ai == null: return false
	for n in w.ai.nations:
		if int(n.id) != owner: continue
		var bill := money + oil * 3.0 # same materials conversion as AI.price()
		if float(n.money) < bill: return false
		n.money = maxf(0.0, float(n.money) - bill)
		n.operating_spent = float(n.get("operating_spent", 0.0)) + bill
		return true
	return false
static func blocked(w: Node, u: Dictionary, reason: String) -> void:
	u.operating_shortage = reason
	if int(u.owner) == 0 and w.hud != null and w.economy != null and float(w.economy.operating_notices.get(reason, -30.0)) + 15.0 <= w.game_time:
		w.economy.operating_notices[reason] = w.game_time
		w.hud.notice("Operations paused: %s. Buy supplies in World market or restore income." % reason)
static func travel(w: Node, u: Dictionary, from: Vector3, to: Vector3) -> bool:
	var fm := fuel_per_metre(u)
	if fm <= 0.0: return true
	var oil := Vector2(to.x - from.x, to.z - from.z).length() * fm
	if w.get("staff") != null: oil *= 1.0 + w.staff.value(int(u.owner), "fuelPct")   # the chief of logistics (high_command.gd)
	if oil <= 0.0: return true
	var upos: Vector3 = u.node.position if (u.has("node") and u.node != null and is_instance_valid(u.node)) else from
	var supplied_field := _WarTools.near_supply_truck(w, int(u.owner), upos)
	if supplied_field:
		oil *= 0.40
	if not pay(w, int(u.owner), 0.0, oil):
		if supplied_field and _WarTools.consume_truck_reserve(w, int(u.owner), upos, oil * 2.0):
			u.operating_shortage = ""
			return true
		blocked(w, u, "fuel")
		return false
	u.operating_shortage = ""
	return true
static func shot(w: Node, u: Dictionary, weapon: String) -> bool:
	var cost := shot_cost(u, weapon)
	if weapon == "sam":   # the round its own nation fires, not one price for all
		var own: float = preload("res://scripts/prices.gd").anti_air(w, int(u.owner), str(u.key))
		if own >= 0.0: cost = own
	var upos: Vector3 = u.node.position if (u.has("node") and u.node != null and is_instance_valid(u.node)) else Vector3.ZERO
	var supplied_field := _WarTools.near_supply_truck(w, int(u.owner), upos)
	if supplied_field:
		cost *= 0.40
	if not pay(w, int(u.owner), cost, 0.0, "shots"):
		if supplied_field and _WarTools.consume_truck_reserve(w, int(u.owner), upos, cost):
			u.operating_shortage = ""
			return true
		blocked(w, u, "ammunition budget")
		return false
	u.operating_shortage = ""
	return true
static func summary(w: Node) -> String:
	var s: Dictionary = w.economy.military_spending
	return "Military operations: $%.1f spent · %.1f oil used · %d salvos · %d defensive attempts" % [s.money, s.oil, int(s.get("shots", 0)), int(s.get("intercepts", 0))]

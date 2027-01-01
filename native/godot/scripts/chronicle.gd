extends RefCounted
## What the match will be remembered by, for the report at its end (end_report.gd; native/FOURTEEN-2027-01.md, 4): the moments that
## turned it, and what each nation lost and took. Written while it happens, saved with the match.

const MOST := 120

var w: Node
var moments: Array = []      # {t, kind, text, mine}
var tally := {}              # nation -> {units, buildings, killed, razed, taken, towns_lost}
var _fallen := {}
var _t := 0.0

func _init(world: Node) -> void:
	w = world

func of(id: int) -> Dictionary:
	if not tally.has(id): tally[id] = {"units": 0, "buildings": 0, "killed": 0, "razed": 0, "taken": 0, "towns_lost": 0}
	return tally[id]

func note(kind: String, text: String, mine := true) -> void:
	moments.append({"t": w.game_time, "kind": kind, "text": text, "mine": mine})
	if moments.size() > MOST:
		# The world's own news goes first, then the oldest.
		for i in range(1, moments.size()):
			if not moments[i].mine:
				moments.remove_at(i)
				return
		moments.remove_at(1)

func _who(id: int) -> String: return "You" if id == 0 else str(w.diplomacy.name_of(id))

func update(delta: float) -> void:
	_t += delta
	if _t < 2.0: return
	_t = 0.0
	for id in range(1, w.map.nations.size()):
		if not _fallen.has(id) and w.diplomacy.defeated(id):
			_fallen[id] = true
			note("fallen", "%s fell." % _who(id))

func unit_lost(u: Dictionary) -> void:
	if u.key == "worker" or u.has("convoy"): return
	of(int(u.owner)).units += 1
	var by := int(u.get("last_by", -1))
	if by >= 0 and by != int(u.owner): of(by).killed += 1

func building_lost(b: Dictionary) -> void:
	if not b.built: return
	of(int(b.owner)).buildings += 1
	var by := int(b.get("last_by", -1))
	if by >= 0 and by != int(b.owner): of(by).razed += 1

func town_taken(town: Dictionary, from: int, by: int, freed: bool) -> void:
	of(by).taken += 1
	if from >= 0: of(from).towns_lost += 1
	var name: String = str(w.towns.of(town).name)
	note("capital" if town.key == "hq" else "town", "%s %s %s%s." % [_who(by), "liberated" if freed else "took", name, "" if from < 0 else (" from you" if from == 0 else " from %s" % _who(from))], by == 0 or from == 0)

func war_declared(a: int, b: int) -> void:
	note("war", "%s declared war on %s." % [_who(a), "you" if b == 0 else _who(b)], a == 0 or b == 0)

func peace_made(a: int, b: int) -> void:
	note("peace", "%s and %s made peace." % ["You" if 0 in [a, b] else _who(a), _who(maxi(a, b)) if 0 in [a, b] else _who(b)], a == 0 or b == 0)

func new_era(name: String) -> void: note("era", "You entered the %s." % name)

## A fight big enough to remember (sitrep.gd ends each with its figures).
func battle(lost: int, killed: int) -> void:
	if lost + killed >= 12: note("battle", "A great battle: you lost %d, the enemy %d." % [lost, killed])

## At most `n` moments to tell, in order: yours before the world's, and the weightiest kinds first.
func best(n: int) -> Array:
	var weight := {"capital": 0, "fallen": 1, "war": 2, "peace": 3, "town": 4, "battle": 4, "era": 5, "start": 9}
	var list := moments.duplicate()
	list.sort_custom(func(a, b):
		var wa: int = int(weight.get(a.kind, 6)) + (0 if a.mine else 10)
		var wb: int = int(weight.get(b.kind, 6)) + (0 if b.mine else 10)
		return wa < wb if wa != wb else float(a.t) < float(b.t))
	list = list.slice(0, n)
	list.sort_custom(func(a, b): return float(a.t) < float(b.t))
	return list

func capture() -> Dictionary:
	var t := {}
	for id in tally: t[str(id)] = tally[id].duplicate()
	return {"moments": moments.duplicate(true), "tally": t, "fallen": _fallen.keys()}

func restore(data: Dictionary) -> void:
	moments = (data.get("moments", []) as Array).duplicate(true)
	tally = {}
	for id in data.get("tally", {}): tally[int(id)] = (data.tally[id] as Dictionary).duplicate()
	_fallen = {}
	for id in data.get("fallen", []): _fallen[int(id)] = true

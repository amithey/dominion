extends RefCounted
## Who lives where. The citizens of a nation (economy.civilians) live in its towns, and move between them.
##
## A town is worth living in for its room, its schools, shops and clinics, its mood, its road to the rest and its size; it
## is not while shells fall on it, while it is cut off, or under occupation (`appeal`). People leave the places below their
## nation's average for those above it, a few in a hundred a year; from a town under fire they flee, several in a hundred
## a minute, and it is news. Children and newcomers settle where life is better.
##
## What it does. Taxes come from where the people are (economy.supply_coverage). A village that has lost most of its people
## leaves its fields fallow (`fallow`) and its windows dark (`empty`). A town that changes hands takes its people along.
##
## A town's people stand in its record (towns.of): `people`, `room`, and `people_was`, at the last budget day (regions.gd).

const STEP := 4.0
const MOVE := 0.0011         # of a town's people a second, at 100 points below the average
const FLEE := 0.007          # and while the town is under fire
const FIRE := 25.0           # seconds a town counts as under fire after a hit
const EMPTY := 0.22          # of its homes: a village that has died
const TENDED := 0.45         # with fewer people than this share of its homes, part of its fields lies fallow
const RIVAL_FULL := 0.8      # rivals' citizens are not counted elsewhere: so much of their homes fills up
const SERVICES := ["school", "library", "university", "hospital", "market", "bank", "park", "worship", "stadium", "museum", "policeStation", "fireStation", "railwayStation", "cityHall"]

var w: Node
var streams: Array = []      # people on the road since the last look: {from, to, n, owner, fled} (world_view.gd draws them)
var fled := {}               # town key -> [when it was told, how many since]
var _t := 0.0

func _init(world: Node) -> void:
	w = world

func enabled() -> bool:
	return w.get("towns") != null and w.towns.enabled()

func update(delta: float) -> void:
	if not enabled() or w.match_stopped(): return
	_t += delta
	if _t < STEP: return
	var dt := _t
	_t = 0.0
	settle(dt)

## Every town with its buildings: {key: {hall, r, owner, room, farms, services, hit}}
func survey() -> Dictionary:
	var by_owner: Dictionary = w.logistics.towns_by_owner()
	var out := {}
	for b in w.buildings:
		if b.dead or not b.built: continue
		var hall = b if b.key in w.towns.HALLS else w.logistics.settlement_of(b, by_owner)
		if hall == null or not hall.built: continue
		var k: String = w.towns.key_of(hall)
		if not out.has(k): out[k] = {"hall": hall, "r": w.towns.of(hall), "owner": int(hall.owner), "room": float(w.economy.cfg.baseCivCap) if hall.key == "hq" else 0.0, "farms": 0, "services": {}, "hit": -999.0}
		var t: Dictionary = out[k]
		t.room += float(b.def.provides.get("civCap", 0.0)) * preload("res://scripts/houses.gd").share(b)
		if b.key in ["farm", "fishingWharf"]: t.farms += 1
		if b.key in SERVICES: t.services[b.key] = true
		t.hit = maxf(t.hit, float(b.get("last_hit", -999.0)))
	return out

## 0-100: how much a family would give to live here.
func appeal(t: Dictionary) -> float:
	var r: Dictionary = t.r
	var full: float = float(r.get("people", 0.0)) / maxf(float(t.room), 1.0)
	var v: float = 40.0 + minf(20.0, 4.0 * t.services.size()) + {"hq": 8.0, "cityCenter": 5.0}.get(t.hall.key, 0.0)
	v += (0.8 - full) * 25.0
	v += (w.towns.hall.mood(r) - 55.0) * 0.4
	if not t.hall.get("supplied", true): v -= 15.0
	match str(t.hall.get("power_state", "on")):   # (power_grid.gd)
		"dark": v -= 22.0
		"short": v -= 6.0
	if str(r.policy) != "": v -= 18.0
	if under_fire(t): v -= 45.0
	return clampf(v, 0.0, 100.0)

func under_fire(t: Dictionary) -> bool:
	return float(t.hit) + FIRE > w.game_time

func settle(dt: float) -> void:
	var all := survey()
	var nations := {}
	for k in all: nations.get_or_add(all[k].owner, []).append(all[k])
	streams.clear()
	for owner in nations: _nation(owner, nations[owner], dt)

func _nation(owner: int, towns: Array, dt: float) -> void:
	var room := 0.0
	var here := 0.0
	for t in towns:
		room += t.room
		if t.r.has("people"): here += float(t.r.people)
	var total: float = float(w.economy.civilians) if owner == 0 else here
	var fresh: Array = towns.filter(func(t): return not t.r.has("people"))
	for t in fresh:
		# The first day: each home as full as the next. A town founded later starts empty and draws its people.
		t.r.people = (total if owner == 0 else room * 0.7) * float(t.room) / maxf(room, 1.0) if fresh.size() == towns.size() else 0.0
		t.r.people_was = t.r.people
		here += float(t.r.people)
	var middle := 0.0
	for t in towns:
		t.r.room = t.room
		t.appeal = appeal(t)
		middle += float(t.appeal) / towns.size()
	# Those who leave, and where they go.
	var gone := 0.0
	var draw := 0.0
	for t in towns:
		t.pull = maxf(0.0, float(t.appeal) - middle + 2.0) * maxf(0.0, float(t.room) * 1.1 - float(t.r.people)) if not under_fire(t) else 0.0
		draw += float(t.pull)
	if draw > 0.0:
		for t in towns:
			var below := middle - float(t.appeal)
			if below <= 0.0 and not under_fire(t): continue
			var leave: float = float(t.r.people) * minf(0.2, dt * (FLEE if under_fire(t) else MOVE * below / 100.0))
			t.leave = leave
			gone += leave
			t.r.people = float(t.r.people) - leave
			if under_fire(t): _told(t, leave)
		for t in towns: t.r.people = float(t.r.people) + gone * float(t.pull) / draw
		_streams(owner, towns, draw)
	# Births, deaths and newcomers: the nation's own count (economy.tick); a rival's homes fill up slowly.
	if owner == 0:
		var change := total - here
		var likes := 0.0
		for t in towns: likes += float(t.appeal) * float(t.room)
		for t in towns:
			var part: float = float(t.appeal) * float(t.room) / maxf(likes, 1.0) if change > 0.0 else float(t.r.people) / maxf(here, 1.0)
			t.r.people = maxf(0.0, float(t.r.people) + change * part)
	else:
		for t in towns: t.r.people = move_toward(float(t.r.people), float(t.room) * RIVAL_FULL, float(t.room) * 0.0006 * dt)

func _streams(owner: int, towns: Array, draw: float) -> void:
	for t in towns:
		if float(t.get("leave", 0.0)) < 0.05: continue
		var to = null
		for o in towns:
			if float(o.pull) > 0.0 and (to == null or float(o.pull) > float(to.pull)): to = o
		if to != null: streams.append({"from": t.hall.root.position, "to": to.hall.root.position, "n": float(t.leave), "owner": owner, "fled": under_fire(t)})

## People on the run are news once, and again when many more have gone.
func _told(t: Dictionary, n: float) -> void:
	if int(t.owner) != 0: return
	var k: String = w.towns.key_of(t.hall)
	var row: Array = fled.get_or_add(k, [-999.0, 0.0])
	row[1] = float(row[1]) + n
	if float(row[1]) >= 15.0 and float(row[0]) + 120.0 < w.game_time:
		w.hud.notice("%d people have fled %s for your other towns." % [roundi(row[1]), t.r.name], t.hall.root.position)
		row[0] = w.game_time
		row[1] = 0.0

# ---------------------------------------------------------------- what it does

func people_in(hall: Dictionary) -> float:
	return float(w.towns.of(hall).get("people", 0.0))

## A place nearly nobody lives in any more: no light in its windows.
func empty(hall) -> bool:
	if hall == null or not w.towns.info.has(w.towns.key_of(hall)): return false
	var r: Dictionary = w.towns.of(hall)
	return hall.key == "villageCenter" and r.has("room") and w.game_time > 120.0 and float(r.room) > 0.0 and float(r.people) < float(r.room) * EMPTY and float(r.get("people_was", 0.0)) > float(r.people)

## How many of the player's farms nobody is left to work.
func fallow() -> float:
	if not enabled(): return 0.0
	var out := 0.0
	var by_owner: Dictionary = w.logistics.towns_by_owner()
	for b in w.buildings:
		if b.owner != 0 or b.key != "farm" or b.dead or not b.built: continue
		var hall = w.logistics.settlement_of(b, by_owner)
		if hall == null or hall.key != "villageCenter": continue
		var r: Dictionary = w.towns.of(hall)
		if not r.has("room") or float(r.get("people_was", 0.0)) <= float(r.people): continue   # (a new village is filling up, not dying)
		out += clampf(1.0 - float(r.people) / maxf(float(r.room) * TENDED, 1.0), 0.0, 0.8)
	return out

## Its people go with a town (towns.capture_town): they are taxed, fed and counted by whoever holds it.
func changed_hands(town: Dictionary, from: int, by: int) -> void:
	var n := people_in(town)
	if from == 0: w.economy.civilians = maxf(20.0, w.economy.civilians - n)
	elif by == 0: w.economy.civilians += n

func capture() -> Dictionary:
	return {}   # (each town's people stand in its record: towns.capture)

func restore(_data: Dictionary) -> void:
	pass

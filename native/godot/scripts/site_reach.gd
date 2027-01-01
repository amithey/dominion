extends RefCounted
## What a site reaches from where it stands or is about to stand: a missile silo, an air-defence battery, an airfield, a
## helipad. Drawn on the ground and said in words while the building is being placed, and drawn for the one of yours that is
## selected (strategic_strip.gd).

const Data := preload("res://scripts/missile_data.gd")
const Frames := preload("res://scripts/airframes.gd")
const FAR := Color(1.0, 0.68, 0.24, 0.85)       # what it strikes
const SKY := Color(0.4, 0.85, 1.0, 0.85)        # aircraft
const SHIELD := Color(0.45, 0.95, 0.6, 0.9)     # ballistic missiles
const JETS := ["jet", "lightFighter", "stealthFighter", "bomber"]
const HELICOPTERS := ["helicopter", "gunship"]

static func has(key: String) -> bool:
	return key in ["missileSilo", "samSite", "airfield", "forwardBase", "helipad"]

## Its circles: [{r: metres (INF: anywhere), km, what, colour}], the widest first.
static func rings(w: Node, key: String) -> Array:
	var out := []
	match key:
		"missileSilo":
			var best := missile(w)
			if not best.is_empty(): out.append({"r": Data.reach(w, 0, best.key), "km": Data.missile_km(w, 0, best.key), "what": best.name, "colour": FAR, "later": best.later})
		"samSite":
			var id: String = Data._id(w, 0)
			var row: Array = Data.SITES.get(id, Data.DEFENCE.samSite)
			out.append({"r": Data.defence_reach(w, 0, "samSite", "aircraft"), "km": float(row[0]), "what": "aircraft", "colour": SKY, "later": ""})
			out.append({"r": Data.defence_reach(w, 0, "samSite", "ballistic"), "km": float(row[1]), "what": "ballistic missiles", "colour": SHIELD, "later": ""})
		"airfield", "forwardBase", "helipad":
			var best := {}
			for u in (HELICOPTERS if key == "helipad" else JETS):
				if not w.unit_defs.has(u) or str(w.research.unit_locked(u)).begins_with("Not fielded"): continue
				var spec: Dictionary = Frames.of_owner(w, 0, u)
				var later: String = w.research.unit_locked(u)
				# What you can fly today counts first, then the longest legs.
				var worth: float = float(spec.radius_km) + (0.0 if later != "" else 100000.0)
				if best.is_empty() or worth > best.worth: best = {"r": Frames.radius(spec), "km": float(spec.radius_km), "what": str(w.unit_defs[u].name), "colour": SKY, "later": later, "worth": worth}
			if not best.is_empty(): out.append(best)
	return out

## The farthest conventional missile a silo of yours fires: one you can make now, else one you can come to make.
static func missile(w: Node) -> Dictionary:
	var ms: Node = w.missiles
	var best := {}
	for key in ms.listed_at("missileSilo"):
		if not load("res://scripts/arsenal_catalog.gd").platform_kind(w, 0, key) in ["ground", "strategic", "ground_or_sea", "anywhere", "field", "guarded"]: continue
		var later: String = ms.locked(key)
		var worth: float = Data.missile_km(w, 0, key) + (0.0 if later != "" else 100000.0)
		if best.is_empty() or worth > best.worth: best = {"key": key, "name": str(ms.def_of(key).name), "later": later, "worth": worth}
	return best

## The same in words, for a site at `at`.
static func words(w: Node, key: String, at: Vector3) -> String:
	var out := PackedStringArray()
	for ring in rings(w, key):
		var far: String = "anywhere" if not is_finite(ring.r) else Data.Scale.text(ring.km)
		if key == "samSite":
			var towns := _within(w, at, ring.r, func(b): return b.owner == 0 and b.key in ["hq", "cityCenter", "villageCenter"])
			var all := _within(w, at, ring.r, func(b): return b.owner == 0)
			out.append("%s ring, %s: %s. It covers %d of your towns and %d of your buildings from here." % ["Blue" if ring.colour == SKY else "Green", ring.what, far, towns.size(), all.size()])
			continue
		var rivals := PackedStringArray()
		var count := 0
		for b in w.buildings:
			if b.dead or b.key != "hq" or int(b.owner) == 0: continue
			count += 1
			if Vector2(b.root.position.x - at.x, b.root.position.z - at.z).length() <= float(ring.r): rivals.append(w.diplomacy.name_of(int(b.owner)).get_slice(" · ", 0))
		var said: String = "%s reaches %s" % [ring.what, far]
		if key != "missileSilo": said = "%s flies out %s and back" % [ring.what, far]
		out.append("%s. From here: %s." % [said, "no rival capital" if rivals.is_empty() else ("every rival capital" if rivals.size() == count else "the capital%s of %s" % ["s" if rivals.size() > 1 else "", ", ".join(rivals)])])
		if ring.later != "": out.append("%s." % ring.later)
	return "\n".join(out)

static func _within(w: Node, at: Vector3, r: float, which: Callable) -> Array:
	return w.buildings.filter(func(b): return not b.dead and which.call(b) and Vector2(b.root.position.x - at.x, b.root.position.z - at.z).length() <= r)

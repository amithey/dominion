extends RefCounted
## What artificial intelligence does for a country, in the five fields a player thinks in: the army, foreign policy, politics
## and economy, science, advanced weapons (native/AI-CLEAR-2026-12-29.md). w.directorate.effects.
## Every field grows with the AI level and with the compute its pool gets. One field is the nation's main effort and gets half
## as much again. What AI has really done for the player is counted (`did`), so the screen can say it in things that happened.
## Rivals live by the same rules; only their speed of research has its own clock (research.ai_tick).

const AREAS := ["army", "foreign", "home", "science", "arms"]
const NAMES := {"army": "The army", "foreign": "Foreign policy", "home": "Politics and economy", "science": "Science", "arms": "Advanced weapons"}
const ABOUT := {
	"army": "Finds targets sooner and shoots down more missiles.",
	"foreign": "Prepares your talks, so every kind step counts for more. AI is also a gift other countries want.",
	"home": "Collects taxes, runs factories and answers citizens.",
	"science": "Reads, computes and tests ideas for your scientists.",
	"arms": "Designs new weapons sooner, and goes inside the ones you have.",
}
const POOL := {"army": "military", "foreign": "intel", "home": "economy", "science": "economy", "arms": "military"}
const MAIN := 1.5              # the main effort
const CHANGE_EVERY := 90.0     # seconds before the main effort may move again
# What one AI level gives at full compute.
const DAMAGE := 0.025
const INTERCEPT := 0.03        # from level 2
const WARMTH := 0.08           # on steps that warm relations
const STEP := 3.0              # a smaller change is drift, not somebody's step
const INCOME := 0.02
const PRODUCTION := 0.03
const POWER := 0.10            # political power comes sooner
const SUPPORT := 1.0           # points of political support
const RESEARCH := 0.04
const DESIGN := 0.08           # weapons are developed sooner
const WEAPON_BRANCHES := ["army", "navy", "air", "strategic"]
const SHARE_SYSTEMS := 3
const SHARE_WARMTH := 12.0
const SHARE_EVERY := 120.0
const SHARE_TRAINING := 60.0

var _directorate: WeakRef
var a: RefCounted:
	get: return _directorate.get_ref()
var w: Node
var focus := {}                # owner -> its main effort
var focus_ready := 0.0
var share_ready := {}          # owner -> when it may give AI away again
var did := {}                  # the player's: money, research, relations, power, stopped, damage, design
var _told := {}                # fields whose first help has been announced
var _stop_told := -999.0

func _init(directorate: RefCounted, world: Node) -> void:
	_directorate = weakref(directorate)
	w = world

# ---------------------------------------------------------------- strength

func mult(owner: int, area: String) -> float:
	return MAIN if focus.get(owner, "") == area else 1.0

## AI level x compute x main effort: the measure every effect below is multiplied by.
func value(owner: int, area: String) -> float:
	return a.level(owner) * a.power(owner, POOL[area]) * mult(owner, area)

func damage(owner: int) -> float:
	return DAMAGE * a.level(owner) * a.military(owner) * mult(owner, "army")

func intercept(owner: int) -> float:
	return INTERCEPT * a.level(owner) * a.military(owner) * mult(owner, "army") if a.level(owner) >= 2 else 0.0

## How much more a step between `x` and `y` that warms relations counts: the better AI of the two prepares it.
func warmth(x: int, y: int) -> float:
	return WARMTH * maxf(value(x, "foreign"), value(y, "foreign"))

func support(owner: int) -> float:
	return SUPPORT * value(owner, "home")

func political_power(owner: int) -> float:
	return POWER * value(owner, "home")

func design(owner: int, branch: String) -> float:
	return DESIGN * value(owner, "arms") if branch in WEAPON_BRANCHES else 0.0

# ---------------------------------------------------------------- the main effort

func set_focus(area: String) -> String:
	if not area in AREAS or focus.get(0, "") == area: return ""
	var why := focus_blocked()
	if why != "": return why
	focus[0] = area
	focus_ready = w.game_time + CHANGE_EVERY
	a._refresh(0)
	if w.research != null: w.research._recompute()
	return "AI's main effort: %s. It works half as hard again there." % NAMES[area].to_lower()

func focus_blocked() -> String:
	if a.level(0) < 1: return "Needs AI level 1."
	if focus.has(0) and w.game_time < focus_ready: return "You can move it in %d seconds." % ceili(focus_ready - w.game_time)
	return ""

## Rivals at war put it into the army, in peace into the economy.
func rivals() -> void:
	for n in w.ai.nations if w.ai != null else []:
		if not n.defeated: focus[int(n.id)] = "army" if not w.diplomacy.enemies_of(int(n.id)).is_empty() else "home"

# ---------------------------------------------------------------- AI as a gift

func share_blocked(target: int) -> String:
	var d: Node = w.diplomacy
	if target <= 0 or target >= d.n or d.defeated(target): return "Choose a living foreign country."
	if a.level(0) < 1: return "Needs AI level 1."
	if d.at_war(0, target): return "You are at war with them."
	if a.controlled(target) and a.can_control(0): return "You have barred it from buying chips."
	if w.game_time < float(share_ready.get(0, 0.0)): return "Next gift in %d seconds." % ceili(float(share_ready[0]) - w.game_time)
	if a.industry.systems(0) < SHARE_SYSTEMS: return "Needs %d AI systems (you have %d)." % [SHARE_SYSTEMS, a.industry.systems(0)]
	return ""

func share(target: int) -> String:
	var why := share_blocked(target)
	if why != "": return why
	a.industry.take(0, SHARE_SYSTEMS)
	share_ready[0] = w.game_time + SHARE_EVERY
	var before: float = w.diplomacy.rel(0, target)
	w.diplomacy.change(0, target, SHARE_WARMTH)
	if a.level(target) < a.cap(target): a._row(target).train += SHARE_TRAINING
	var text := "%s received %d AI systems from you. Relations +%d." % [w.diplomacy.name_of(target), SHARE_SYSTEMS, roundi(w.diplomacy.rel(0, target) - before)]
	a._note(text)
	return text

# ---------------------------------------------------------------- what it has done

func count(what: String, amount: float) -> void:
	did[what] = float(did.get(what, 0.0)) + amount

func _first(area: String, text: String) -> void:
	if _told.has(area): return
	_told[area] = true
	a._note(text)
	w.hud.notice(text)

## A battery of `defender` had `chance` to stop a missile and rolled `roll`: whether it was AI that made the difference.
func rolled(defender: int, kind: String, chance: float, roll: float) -> void:
	if defender != 0 or roll >= chance: return
	var ours: float = float(a.bonuses().get("interceptPct", 0.0)) + a.industry.intercept_bonus(0, kind)
	if ours <= 0.0 or roll < chance - ours: return
	count("stopped", 1.0)
	if w.game_time - _stop_told < 45.0: return
	_stop_told = w.game_time
	_told.army = true
	var text := "AI stopped a missile that your air defence would have missed."
	a._note(text)
	w.hud.notice(text)

func warmed(x: int, y: int, extra: float) -> void:
	if (x != 0 and y != 0) or value(0, "foreign") < value(maxi(x, y), "foreign"): return
	count("relations", extra)
	_first("foreign", "AI prepared your talks with %s: relations warmed %d%% more than they would have." % [w.diplomacy.name_of(maxi(x, y)), roundi(warmth(0, 0) * 100.0)])

## Once a second (ai_directorate.update), while the level stands above 0.
func second() -> void:
	rivals()
	if a.level(0) < 1 or w.economy == null or w.research == null: return
	var b: Dictionary = a.bonuses()
	var income := float(b.get("incomePct", 0.0))
	if income > 0.0: count("money", w.economy.civilians * float(w.economy.cfg.taxPerCivilian) * income)
	var study := float(b.get("researchPct", 0.0))
	if study > 0.0: count("research", w.research.rate * study / maxf(0.1, 1.0 + w.research.bonus("researchPct")))

# ---------------------------------------------------------------- in words

static func _pct(v: float) -> String:
	return "%d%%" % maxi(1, roundi(v * 100.0))

## What a strength of `v` at AI level `lvl` means in a field.
static func words(area: String, v: float, lvl: int) -> String:
	if v <= 0.0: return ""
	match area:
		"army": return "Damage of all your forces +%s%s" % [_pct(DAMAGE * v), ", your air defence stops %d more missiles in 100" % maxi(1, roundi(INTERCEPT * v * 100.0)) if lvl >= 2 else ""]
		"foreign": return "Gifts, treaties and talks warm relations %s more" % _pct(WARMTH * v)
		"home": return "Income +%s, factories +%s, political support +%d, political power %s faster" % [_pct(INCOME * v), _pct(PRODUCTION * v), maxi(1, roundi(SUPPORT * v)), _pct(POWER * v)]
		"science": return "Research +%s" % _pct(RESEARCH * v)
		"arms": return "New weapons are developed %s faster" % _pct(DESIGN * v)
	return ""

func now(area: String) -> String:
	return words(area, value(0, area), a.level(0))

## The same at the next level, with the compute the field has now (all it needs, before there is any AI).
func then(area: String) -> String:
	var lvl: int = a.level(0)
	if lvl >= a.AIData.ceiling(w, 0): return ""
	var p: float = a.power(0, POOL[area]) if lvl > 0 else 1.0
	return words(area, (lvl + 1) * p * mult(0, area), lvl + 1)

## What it has done so far, in things that happened; "" while there is nothing to tell.
func so_far(area: String) -> String:
	var n := func(k): return roundi(float(did.get(k, 0.0)))
	var out := PackedStringArray()
	match area:
		"army":
			if n.call("stopped") > 0: out.append("%d missile%s stopped" % [n.call("stopped"), "" if n.call("stopped") == 1 else "s"])
			if n.call("damage") > 0: out.append("%d damage added to your shots" % n.call("damage"))
		"foreign":
			if n.call("relations") > 0: out.append("relations warmed by %d points" % n.call("relations"))
		"home":
			if n.call("money") > 0: out.append("$%d earned" % n.call("money"))
			if n.call("power") > 0: out.append("%d political power" % n.call("power"))
		"science":
			if n.call("research") > 0: out.append("%d research points" % n.call("research"))
		"arms":
			if n.call("design") > 0: out.append("%d points of weapon research saved" % n.call("design"))
	return ", ".join(out)

## The one thing to do next: {text, button, do}. No button when there is only waiting to do.
func next_step() -> Dictionary:
	var limit: int = a.AIData.ceiling(w, 0)
	var lvl: int = a.level(0)
	if limit <= 0: return {"text": "Your country has no base for artificial intelligence."}
	var wait := {1: "machineLearning", 2: "machineLearning", 3: "militaryAI", 4: "frontierModels"}
	if not a.researched(0, "machineLearning"): return _study("machineLearning")
	if lvl < 1 or lvl < mini(a.cap(0), limit):
		if a.data_centres(0) == 0: return {"text": "Build an AI Data Centre. It gives the computing power AI learns with.", "button": "Build an AI Data Centre", "do": func(): return _place("aiDataCenter")}
		return {"text": "Your AI is learning: level %d in about %s." % [lvl + 1, _time((a.next_cost(0) - float(a.st[0].train)) / maxf(0.01, a.applications.training_flow(0)))]}
	if not focus.has(0): return {"text": "Choose one field as the main effort. Open it with More. AI works half as hard again there."}
	for key in a.industry.rows(0):
		if a.industry.blocked(0, key) == "":
			var k: String = key
			return {"text": "Put AI into every %s, for $%d." % [a.industry.unit_name(0, k), a.industry.price(0, k)[0]], "button": "Fit it", "do": func(): return a.industry.fit(0, k), "key": k}
	if lvl < limit and wait.has(lvl + 1) and not a.researched(0, wait[lvl + 1]): return _study(wait[lvl + 1])
	if lvl >= limit and lvl < 4: return {"text": "Your AI is as good as your country can make it. Use its systems in weapons, services and gifts."}
	return {"text": "Use your AI systems in weapons, services and gifts."}

func _study(key: String) -> Dictionary:
	var name: String = w.research.def_of(key).get("name", key)
	if key in w.research.queue: return {"text": "Your scientists are working on %s." % name}
	var why: String = w.research.blocker(key)
	return {"text": "Research %s%s" % [name, "." if why == "" else ". %s." % why.trim_suffix(".")], "button": "Research it" if why == "" or why.contains(" needs a ") else "Open research", "do": func(): return w.research.enqueue(key) if why == "" or why.contains(" needs a ") else preload("res://scripts/ai_applications_panel.gd").open_research(w.hud, key), "research": key}

func _place(key: String) -> String:
	w.hud.close_windows()
	w.begin_placement(key)
	return ""

static func _time(seconds: float) -> String:
	return "%d seconds" % maxi(1, ceili(seconds)) if seconds < 90.0 else "%d minutes" % ceili(seconds / 60.0)

# ---------------------------------------------------------------- saves

func capture() -> Dictionary:
	return {"focus": a._keyed(focus), "focus_ready": focus_ready, "share": a._keyed(share_ready), "did": did.duplicate(), "told": _told.keys()}

func restore(data: Dictionary) -> void:
	focus.clear()
	for k in data.get("focus", {}):
		if data.focus[k] in AREAS: focus[int(k)] = str(data.focus[k])
	focus_ready = float(data.get("focus_ready", 0.0))
	share_ready.clear()
	for k in data.get("share", {}): share_ready[int(k)] = float(data.share[k])
	did = data.get("did", {}).duplicate()
	_told.clear()
	for k in data.get("told", []): _told[str(k)] = true
	_stop_told = -999.0

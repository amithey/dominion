extends RefCounted
const Data := preload("res://scripts/ai_applications_data.gd")
const UseData := preload("res://scripts/ai_use_data.gd")
const Factions := preload("res://scripts/factions.gd")
## The services by the field they help (ai_effects.gd), and the nuclear chain.
const GROUPS := {"army": ["logistics", "sensors", "targeting", "counterDrone", "undersea", "cyber"],
	"foreign": ["diplomacy", "export", "infoShield"],
	"home": ["administration", "revenue", "industry", "agriculture", "health", "surveillance"],
	"science": ["science", "assurance", "biosecurity"],
	"arms": ["autonomy"],
	"doomsday": ["strategic", "deadHand"]}
const TABS := [["Army", "army"], ["Foreign policy", "foreign"], ["Politics, economy", "home"], ["Science", "science"], ["Drones", "arms"], ["Nuclear", "doomsday"], ["Who uses what", "world"]]

static func draw(sp, a) -> void:
	var hud = sp.hud
	var apps = a.applications
	var info: Array = apps.country(0)
	if not GROUPS.has(apps.category) and apps.category != "world": apps.category = "home"
	var intro: VBoxContainer = hud._card(hud.UI.GOLD)
	intro.add_child(hud._text("AI services", 17, hud.UI.CREAM, true))
	sp._wrap(intro, "Research a service, then press Start. It is tested first and opens by itself. While it runs it costs money and computing power.", 13)
	sp._tabs(TABS, apps.category, func(v): apps.category = v)
	if apps.category == "world":
		_world(sp, a)
		return
	var me: String = Factions.identity(hud.world, 0)
	for key in GROUPS[apps.category]:
		var k: String = key
		var p: Dictionary = Data.PROGRAMS[k]
		var r: Dictionary = apps.row(0, k)
		var card: VBoxContainer = hud._card()
		card.add_child(hud._text(str(p.name) + ("  · suits your country" if k in info[2] else ""), 15, hud.UI.CREAM, true))
		sp._wrap(card, p.desc, 12)
		var record: Array = UseData.of(me, k)
		var testing: bool = apps.projects.get(0, "") == k
		var state := "Not researched yet"
		if a.researched(0, p.research): state = "Ready to start"
		if float(r.work) > 0.0: state = "Tests paused"
		if testing: state = "Being tested: %d%%" % int(100.0 * float(r.work) / float(p.work))
		if bool(r.validated): state = "Tested, not open yet"
		if bool(r.get("commissioned", false)): state = "Stopped"
		if bool(r.enabled): state = "At work: %d%%" % roundi(float(apps.coverage.get(0, {}).get(k, 0.0)) * 100.0)
		if bool(r.enabled) and int(r.get("gen", 1)) >= 2: state += ", second generation"
		sp._wrap(card, "%s · costs $%.1f a second while it runs" % [state, float(p.upkeep)], 13, hud.UI.GOLD)
		if testing:
			var progress := ProgressBar.new()
			progress.show_percentage = false
			progress.max_value = float(p.work)
			progress.value = float(r.work)
			progress.custom_minimum_size.y = 8
			card.add_child(progress)
		var buttons: HBoxContainer = hud._row(card)
		var why: String = ""
		if bool(r.enabled):
			why = apps.eligible(0, k)
			hud._button(buttons, "Stop it", func(): return apps.suspend(0, k), true)
		elif testing:
			why = apps.eligible(0, k)
			hud._button(buttons, "Pause the tests", func(): return apps.pause(0), true)
		elif not a.researched(0, p.research):
			why = apps.eligible(0, k)
			if why.begins_with("Complete research"): why = ""
			if a.AIData.ceiling(hud.world, 0) >= int(p.level) and str(record[0]) != "barred": hud._button(buttons, "Open research", func(): return open_research(hud, str(p.research)), true)
		else:
			why = apps.launch_blocked(k)
			var left: float = 0.0 if bool(r.get("commissioned", false)) else apps.price(k, true) + (0.0 if bool(r.get("paid", false)) else apps.price(k, false))
			var b: Button = hud._button(buttons, "Start it" if left <= 0.0 else "Start: $%d and %d AI systems" % [roundi(left), apps.systems_needed(k)], func(): return apps.launch(k), why == "", "good")
			b.tooltip_text = why if why != "" else "Part is paid now, the rest and the AI systems when it opens."
		# The next stage: field experience, then the second generation.
		if bool(r.enabled) and int(r.get("gen", 1)) < 2:
			var need: float = apps.experience_needed(k)
			sp._wrap(card, "Field experience: %d%% toward the second generation" % int(100.0 * float(r.get("exp", 0.0)) / need), 11, hud.UI.CREAM)
			var bar := ProgressBar.new()
			bar.show_percentage = false
			bar.max_value = need
			bar.value = float(r.get("exp", 0.0))
			bar.custom_minimum_size.y = 6
			card.add_child(bar)
			var up: String = apps.upgrade_blocked(0, k)
			hud._button(buttons, "Second generation $%d" % roundi(apps.upgrade_price(k)), func(): return apps.upgrade(0, k), up == "", "good").tooltip_text = up
		if why != "": sp._wrap(card, why, 11, hud.UI.MUTED)
		elif bool(r.enabled) and apps.factor(0, k) < 0.99:
			sp._wrap(card, "It runs below full strength: it lacks computing power or money.", 11, hud.UI.MUTED)
	if apps.category == "foreign":
		var sales: VBoxContainer = hud._card()
		sales.add_child(hud._text("AI exports", 15, hud.UI.CREAM, true))
		sp._wrap(sales, "Sell a package of 5 AI systems to a nation at peace: $900 (more for second generation), relations +10, their models train faster, you see part of their networks. Once per 240 s.", 12)
		for target in sp._targets(hud.world.diplomacy):
			var t: int = target
			var why: String = apps.export_blocked(0, t)
			hud._button(sales, "Sell to " + hud.world.diplomacy.name_of(t), func(): return apps.export_to(0, t), why == "").tooltip_text = why
		var talks: VBoxContainer = hud._card()
		talks.add_child(hud._text("Talks prepared by AI", 15, hud.UI.CREAM, true))
		sp._wrap(talks, "$250 and 40 intelligence: relations +8 at peace, +4 at war. Once per 180 s. Governments still decide treaties and ceasefires.", 12)
		for target in sp._targets(hud.world.diplomacy):
			var t: int = target
			var why: String = apps.consultation_blocked(0, t)
			hud._button(talks, "Consult " + hud.world.diplomacy.name_of(t), func(): return apps.consult(0, t), why == "").tooltip_text = why

static func open_research(hud, key: String) -> String:
	if hud._rs == null or not hud._rs.visible: hud.toggle_research()
	hud._rs_sel = key
	hud._rs_sig = ""
	hud._refresh_research()
	return ""

## Who uses what: the public record for every nation in the match, and what each
## runs now (an intelligence picture: rivals' live programmes as the AI tab knows them).
static func _world(sp, a) -> void:
	var hud = sp.hud
	var w: Node = hud.world
	var apps = a.applications
	var d: Node = w.diplomacy
	var card: VBoxContainer = hud._card(hud.UI.GOLD)
	card.add_child(hud._text("Who uses AI for what", 17, hud.UI.CREAM, true))
	sp._wrap(card, "What each nation publicly does with AI: fielded, in development, barred or pledged against. Already fielded: half the trials; in development: 80%. No evidence is not proof.", 12, hud.UI.MUTED)
	for i in range(d.n):
		if i > 0 and d.defeated(i): continue
		var id: String = Factions.identity(w, i)
		var row: VBoxContainer = hud._card()
		row.add_child(hud._text(("You: " if i == 0 else "") + d.name_of(i), 15, hud.UI.CREAM, true))
		var lines := []
		for status in ["fielded", "developing", "barred", "pledged"]:
			var names: Array = UseData.DOMAINS.filter(func(k): return UseData.status(id, k) == status).map(func(k): return UseData.DOMAIN_NAMES[k])
			if not names.is_empty(): lines.append("%s: %s" % [UseData.label(status), ", ".join(PackedStringArray(names))])
		sp._wrap(row, "
".join(PackedStringArray(lines)) if not lines.is_empty() else "No public evidence of military, political or strategic AI use.", 12)
		var live: Array = []
		for key in apps.rows.get(i, {}):
			if apps.factor(i, key) > 0.0: live.append(str(apps.Data.PROGRAMS[key].name) + (" (2nd gen)" if int(apps.rows[i][key].get("gen", 1)) >= 2 else ""))
		if not live.is_empty():
			sp._wrap(row, "In service now: " + ", ".join(PackedStringArray(live)), 11, hud.UI.GOLD)
		# The weightiest uses first: the doomsday chain, targeting, control of the people.
		var notable: Array = ["deadHand", "targeting", "surveillance", "influence", "undersea", "export", "counterDrone", "infoShield", "revenue", "biosecurity"].filter(func(k): return UseData.status(id, k) in ["fielded", "barred"])
		for k in notable.slice(0, 3):
			sp._wrap(row, "%s: %s" % [UseData.DOMAIN_NAMES[k], str(UseData.of(id, k)[1])], 11, hud.UI.MUTED)

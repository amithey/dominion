extends SceneTree
## Which messages reach the screen (news_desk.gd, notification_dock.gd): urgent ones open a card, the rest join the icon of
## their subject, small ones are only in the Log, answers to your orders flash below; cards take turns; the setting that
## puts everything on screen.
const Desk := preload("res://scripts/news_desk.gd")
var errors := 0
var w: Node
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	print(("ok   " if ok else "FAIL ") + label)
	if not ok: errors += 1

## Every wording here is one the game writes.
const CASES := [
	[Desk.URGENT, "China has declared war on you!"], [Desk.URGENT, "CRISIS: Iran demands the province of Basra. Two minutes to find friends, move troops, or give way."],
	[Desk.URGENT, "Haifa is falling: Iran alone holds its centre. 40 seconds."], [Desk.URGENT, "TERROR ATTACK: the Red Dawn bombs your Barracks."],
	[Desk.URGENT, "COUP: a junta takes the ministries and $400 of the treasury. You govern on its terms."], [Desk.URGENT, "RED LINE CROSSED by Iran. Answer within 75 seconds, by a crisis or by force, or your word means nothing."],
	[Desk.URGENT, "Early warning (your agents in Iran): Iran launched a Cruise Missile at your Barracks, impact in about 20 seconds."], [Desk.URGENT, "Iran started the economic victory countdown (5 minutes)."],
	[Desk.URGENT, "CRISIS: Energy crisis. Fuel is short."], [Desk.URGENT, "INTELLIGENCE: Iran will launch an attack within 30 seconds."],
	[Desk.URGENT, "UN SANCTIONS on you: comprehensive sanctions (income -30%; food relief exempt)."],
	[Desk.NOTE, "Haifa is falling: you alone hold its centre. 40 seconds."], [Desk.NOTE, "World news: Iran declared war on China."], [Desk.NOTE, "DISCOVERY: Industrial Forestry is complete. More wood."],
	[Desk.NOTE, "Barracks complete"], [Desk.NOTE, "Battle over (1.2 min): you lost 4, the enemy lost 9."], [Desk.NOTE, "ELECTION WON with 61%: political capital +25."], [Desk.NOTE, "You started the economic victory countdown (5 minutes)."],
	[Desk.NOTE, "UN SECURITY COUNCIL: draft resolution 12: Ceasefire. Consultations begin."], [Desk.NOTE, "SABOTAGE: the iron cargo on the Iran route was sunk. It never arrived."],
	[Desk.LOG, "World news: Iran opens a national science programme."], [Desk.LOG, "Credibility +2: you kept your word."], [Desk.LOG, "PROMOTED: your Tank is now Veteran (+10% damage)."], [Desk.LOG, "Industrial Forestry: Theory done. Next: Trials."],
	[Desk.LOG, "UN: draft resolution 12 failed: 5 votes in favour of the 9 needed."], [Desk.LOG, "Your Fighter slipped past SAM Site."],
	[Desk.REPLY, "Not enough Money"], [Desk.REPLY, "Cannot repair burning structures until the fire is extinguished (build Fire Stations)."], [Desk.REPLY, "Rally point set."], [Desk.REPLY, "Queue is full"], [Desk.REPLY, "Select fighting troops first."]]

func frames(n := 3) -> void:
	for i in range(n): await process_frame

func run() -> void:
	set_meta("match_config", {"map": "island", "players": 3, "nation": 0, "style": "sandbox"})
	change_scene_to_file("res://world.tscn")
	for i in range(40000):
		await process_frame
		if current_scene != null and current_scene.get("nav_ready") == true and current_scene.get("menu") != null:
			w = current_scene
			break
	w.start_match("normal"); w.menu.close()
	preload("res://tools/test_kit.gd").quiet(w)
	w.set_physics_process(false); w.ai.set_physics_process(false)
	w.all_messages = false
	var h: Node = w.hud
	var dock: Control = h._dock
	var clear := func():
		for e in dock.entries.duplicate(): dock._remove(e)
		for c in h._notices.get_children(): c.free()
		h._recent_notices.clear(); h.notice_log.clear()
		w.sitrep.reset()
		if dock._card != null: dock._card.visible = false
		dock._card_for = {}; dock._card_until = 0.0
	var words := {}
	check(Desk.SUBJECTS.keys().all(func(s): return ResourceLoader.exists("res://ui/icons/%s.svg" % Desk.ICONS.get(s, "?"))), "every subject has an icon of its own")
	for r in Desk.RULES:
		for x in r[2] + r[3]:
			if str(x) != str(x).to_lower(): words[x] = true
		check(Desk.SUBJECTS.has(r[0]), "the subject '%s' has a title" % r[0]) if not Desk.SUBJECTS.has(r[0]) else null
	check(words.is_empty(), "rules are written in small letters %s" % [words.keys()])
	for c in CASES:
		clear.call()
		h.notice(c[1])
		var got: int = Desk.REPLY if h._notices.get_child_count() > 0 else (Desk.LOG if dock.entries.is_empty() else (Desk.URGENT if dock._card != null and dock._card.visible or not w.sitrep.alerts().is_empty() else Desk.NOTE))
		check(got == c[0] and h.notice_log.size() == 1, "%s: %s" % [["bottom line", "log only", "icon", "card"][c[0]], str(c[1]).left(70)] + ("" if got == c[0] else "  (got %d)" % got))

	clear.call()
	for i in range(6): h.notice("UN: observers report from district %s." % ["A", "B", "C", "D", "E", "F"][i])
	check(dock.entries.size() == 1 and int(dock.entries[0].count) == 6, "six messages of one subject are one icon that counts them")
	dock._open_card(dock.entries[0], 0.0)
	await frames()
	var lines: Array = dock._card.get_child(dock._card.get_child_count() - 1).get_children().map(func(l): return l.text)
	check(lines[1].contains("district F") and lines.any(func(l): return l.contains("1 more in the Log")), "its card lists the newest five and says where the rest is")
	h.notice("WAR SUPPORT 40%: Weary. People are tired."); h.notice("WAR SUPPORT 35%: Weary. People are tired.")
	check(dock.entries.size() == 2 and dock.entries[1].items.size() == 1 and dock.entries[1].text.contains("35%"), "the same news with new figures replaces its line")

	clear.call()
	h.notice("China has declared war on you!")
	h.notice("TERROR ATTACK: the Red Dawn bombs your Barracks.", Vector3(20, 0, 20))
	check(dock._card_for.key == "war" and dock._waiting.size() == 1, "a second urgent message waits until the first has been read")
	dock._card_until = 0.001; dock._over_card = false
	await frames(4)
	check(dock._card_for.get("key", "") == "alarm" and dock._card.visible and dock._waiting.is_empty(), "then its own card opens")

	clear.call()
	h.notice("World news: Iran opens a national science programme."); h.notice("Credibility -4: a broken promise.")
	check(w.sitrep.unread == 0 and h.notice_log.size() == 2 and not w.sitrep.summary().is_empty(), "small news raises no warning and is kept in the Log")
	h.notice("China has declared war on you!")
	var war: Dictionary = dock.entries[0]
	for i in war.items: i.born = dock._clock - 1000.0
	dock._card.visible = false; dock._card_for = {}
	await frames()
	check(dock.entries.is_empty(), "an old message leaves the screen")

	clear.call()
	for x in [10, -31, -301]: h.notice("Territory lost to Iran near (%d, -234)." % x)
	check(dock.entries.size() == 1 and w.sitrep.alerts().is_empty() and w.sitrep.events.size() == 1 and int(w.sitrep.events[0].n) == 3, "land lost at three places is one line, shown once")

	clear.call()
	w.all_messages = true
	h.notice("World news: Iran opens a national science programme.")
	check(dock.entries.size() == 1 and dock.entries[0].key == "world", "with Messages set to Everything it is on the screen too")
	w.all_messages = false
	print("MESSAGES %s" % ("PASS" if errors == 0 else "FAIL %d" % errors))
	quit(0 if errors == 0 else 1)

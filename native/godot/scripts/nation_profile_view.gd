extends RefCounted
## One compact disclosure for the gameplay team's national profile data.
const UI := preload("res://scripts/ui_theme.gd")

static func append_to(parent: Control, faction_id: String, resized := Callable()) -> void:
	# Older builds can still open these menus before the profile module lands.
	var path := "res://scripts/national_profile.gd"
	if not ResourceLoader.exists(path):
		return
	var profile: Dictionary = load(path).summary(faction_id)
	if profile.is_empty():
		return
	var stack := VBoxContainer.new()
	stack.name = "NationalProfile"
	stack.add_theme_constant_override("separation", 8)
	stack.set_meta("keep", "profile " + faction_id)   # (an open one stays open when the figures around it change)
	parent.add_child(stack)
	var toggle := Button.new()
	toggle.text = "What it has and lacks  +"
	toggle.toggle_mode = true
	toggle.alignment = HORIZONTAL_ALIGNMENT_LEFT
	toggle.custom_minimum_size.y = 36
	toggle.tooltip_text = "This nation's strengths, weaknesses, and what it has and lacks in reality."
	stack.add_child(toggle)
	var details := VBoxContainer.new()
	details.add_theme_constant_override("separation", 8)
	details.hide()
	stack.add_child(details)
	for group in [["strengths", "STRENGTHS", UI.GOOD], ["weaknesses", "WEAKNESSES", UI.BAD]]:
		var title := Label.new()
		title.text = group[1]
		title.add_theme_font_size_override("font_size", 14)
		title.add_theme_color_override("font_color", group[2])
		details.add_child(title)
		for line in profile.get(group[0], []):
			var text := Label.new()
			text.text = "• " + str(line)
			text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			text.add_theme_font_size_override("font_size", 15)
			text.add_theme_color_override("font_color", UI.TEXT)
			details.add_child(text)
	var air := Label.new()
	air.text = "Air defence: " + preload("res://scripts/air_defence_systems.gd").line(faction_id)
	air.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	air.add_theme_font_size_override("font_size", 15)
	air.add_theme_color_override("font_color", UI.MUTED)
	details.add_child(air)
	var facts: Dictionary = preload("res://scripts/real_nations.gd").facts(faction_id)
	for group in [["has", "Has in reality", UI.GOOD], ["develops", "In development or on order", UI.GOLD], ["lacks", "Does not have", UI.BAD]]:
		if facts[group[0]].is_empty(): continue
		var title := Label.new()
		title.text = group[1]
		title.add_theme_font_size_override("font_size", 14)
		title.add_theme_color_override("font_color", group[2])
		details.add_child(title)
		var text := Label.new()
		text.name = "Facts" + str(group[0]).capitalize()
		text.text = ("  ·  " if group[0] == "lacks" else "\n").join(PackedStringArray(facts[group[0]]))
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.add_theme_font_size_override("font_size", 15)
		text.add_theme_color_override("font_color", UI.TEXT)
		details.add_child(text)
	toggle.toggled.connect(func(on):
		details.visible = on
		toggle.text = "What it has and lacks  −" if on else "What it has and lacks  +"
		if resized.is_valid():
			resized.call_deferred())

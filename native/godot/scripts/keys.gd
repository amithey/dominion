extends RefCounted
## Keys of your own (native/FOURTEEN-2027-01.md, 12). The game keeps speaking of its standard keys; what the player pressed is turned
## into the standard key at the door (read, down), and words that name a key are turned the other way (Words). So no other file
## knows about it, and a new key needs only a line in ACTIONS.
## A key with two meanings (N: the budget, or the rules of fire with troops chosen) moves with both.

const SETTINGS := "user://settings.cfg"
## standard key -> what it does
const ACTIONS := {
	KEY_W: "Camera forward; run, in a soldier's boots", KEY_S: "Camera back", KEY_A: "Camera left", KEY_D: "Camera right",
	KEY_Z: "Battle / the whole world",
	KEY_H: "Stop", KEY_V: "Smoke screen", KEY_X: "Retreat in order", KEY_J: "Unload a helicopter, leave a building",
	KEY_Q: "Suppress; division: attack", KEY_E: "Bounding advance; division: defend", KEY_F: "Flank; division: encircle",
	KEY_R: "Assault; division: hold a line", KEY_C: "Breach; division: raid", KEY_BRACKETLEFT: "Ammunition; division: by sea", KEY_BRACKETRIGHT: "Remote control; division: by air",
	KEY_B: "Build list", KEY_G: "Diplomacy", KEY_M: "Market", KEY_I: "Intelligence", KEY_T: "Territory", KEY_Y: "Research",
	KEY_N: "Budget and works; troops: rules of fire", KEY_K: "Defence", KEY_P: "Missiles; troops: run", KEY_U: "United Nations",
	KEY_L: "Situation report", KEY_O: "Mark an operational zone", KEY_TAB: "Overview",
	KEY_SPACE: "Pause or resume", KEY_F5: "Quick save", KEY_F9: "Quick load",
}
## Keys that keep their meaning: closing, groups, modifiers, the mouse's helpers.
const FIXED := [KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER, KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_1, KEY_2, KEY_3, KEY_4, KEY_5,
	KEY_6, KEY_7, KEY_8, KEY_9, KEY_F1, KEY_F2, KEY_F3, KEY_F4, KEY_F6, KEY_F7, KEY_F8, KEY_F10, KEY_F11, KEY_EQUAL, KEY_MINUS, KEY_KP_ADD, KEY_KP_SUBTRACT, KEY_PLUS, KEY_PRINT]

static var chosen := {}      # standard key -> the player's key, only where they differ
static var _back := {}       # the player's key -> standard key
static var _words: Translation

## The player's key for the standard `key`.
static func of(key: int) -> int: return int(chosen.get(key, key))

static func label(key: int) -> String:
	var code := of(key)
	var here: int = DisplayServer.keyboard_get_keycode_from_physical(code) if DisplayServer.get_name() != "headless" else code
	return OS.get_keycode_string(here if here != 0 else code)

## Whether the player holds their key for the standard `key`.
static func down(key: int) -> bool: return Input.is_physical_key_pressed(of(key))

## The event as if standard keys had been pressed. A standard key whose action moved away does nothing.
static func read(event: InputEvent) -> InputEvent:
	if chosen.is_empty() or not event is InputEventKey: return event
	var code: int = event.physical_keycode
	var means: int = int(_back.get(code, KEY_NONE if chosen.has(code) else code))
	if means == code: return event
	var out: InputEventKey = event.duplicate()
	out.physical_keycode = means as Key
	return out

## Gives the action of the standard `key` the player's key `code`. An action that had it takes the other's old key. "" or why not.
static func bind(key: int, code: int) -> String:
	if code in FIXED or code == KEY_NONE: return "%s keeps its meaning. Choose another key." % OS.get_keycode_string(code)
	var was := of(key)
	for other in ACTIONS:
		if other != key and of(other) == code: _put(other, was)
	_put(key, code)
	_changed()
	return ""

static func reset() -> void:
	chosen.clear()
	_changed()

static func _put(key: int, code: int) -> void:
	if key == code: chosen.erase(key)
	else: chosen[key] = code

static func take(saved) -> void:
	chosen.clear()
	if saved is Dictionary:
		var used := {}
		for key in ACTIONS:
			var code := int(saved.get(key, key))
			if code in FIXED or code <= 0 or used.has(code):   # (a damaged file)
				chosen.clear()
				break
			used[code] = true
			_put(key, code)
	_changed()

static func _changed() -> void:
	_back.clear()
	for key in chosen: _back[int(chosen[key])] = key
	if _words != null: TranslationServer.remove_translation(_words)
	_words = null
	if not chosen.is_empty():
		_words = Words.new()
		_words.locale = "en"
		TranslationServer.add_translation(_words)
	var loop = Engine.get_main_loop()
	if loop is SceneTree and loop.root != null: loop.root.propagate_notification(Node.NOTIFICATION_TRANSLATION_CHANGED)

## Words on the screen that name a key: "Market (M)" and the single letter in a button's corner.
class Words extends Translation:
	static var _find := RegEx.create_from_string("\\(([A-Z]|Tab|F5|F9)\\)")
	func _get_message(src: StringName, _context: StringName) -> StringName:
		var text := String(src)
		if text.length() == 1:
			var one := OS.find_keycode_from_string(text) if text != "[" and text != "]" else (KEY_BRACKETLEFT if text == "[" else KEY_BRACKETRIGHT)
			return StringName(preload("res://scripts/keys.gd").label(one)) if preload("res://scripts/keys.gd").chosen.has(one) else &""
		if not text.contains("("): return &""
		var out := text
		var hits := _find.search_all(text)
		for i in range(hits.size() - 1, -1, -1):
			var key := OS.find_keycode_from_string(hits[i].get_string(1))
			if preload("res://scripts/keys.gd").chosen.has(key):
				out = out.substr(0, hits[i].get_start()) + "(%s)" % preload("res://scripts/keys.gd").label(key) + out.substr(hits[i].get_end())
		return StringName(out) if out != text else &""

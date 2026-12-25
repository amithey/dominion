extends Node
## Automatic graphics: the level follows the computer. It starts from the chip's name (graphics_levels.gd) and then watches real
## play. When frames come too slowly and the graphics card is what holds them up, the level drops at once and the player is
## told. When the card has plenty to spare for a while, the next match starts one level higher: raising it in the middle of
## a battle would only cost a stutter. A level that proved too slow is not tried again on the same computer and screen.
const Levels := preload("res://scripts/graphics_levels.gd")

const SLOW := 25.0        # ms a frame (40 a second): slower than this feels heavy
const VERY_SLOW := 50.0   # two levels at once
const SPARE := 6.0        # ms of the card's time: with this little work a level more still runs smoothly
const WINDOW := 2.5       # seconds of play in one reading
const SETTLE := 4.0       # seconds after a change, a load or a return to the window that do not count
const SPARE_WINDOWS := 12

var on := true
var level := ""           # what the next match starts on
var barred := ""          # the lowest level found too slow here
var w: Node
var _frames := PackedFloat32Array()
var _card := PackedFloat32Array()
var _took := 0.0
var _settle := SETTLE
var _slow := 0
var _spare := 0
var _last := 0

func setup(world: Node) -> void:
	w = world
	process_mode = Node.PROCESS_MODE_ALWAYS   # to see the menu and pauses come and go
	w.get_viewport().size_changed.connect(func(): if w.env != null: Levels.fit_window(w))   # a bigger window: the same work
	if DisplayServer.get_name() != "headless":
		RenderingServer.viewport_set_measure_render_time(w.get_viewport().get_viewport_rid(), true)

## Tools and checks started with --script photograph and compare fixed levels, and --quality= is a level asked for.
static func allowed() -> bool:
	return DisplayServer.get_name() != "headless" and not "--script" in OS.get_cmdline_args() and not "-s" in OS.get_cmdline_args() \
		and asked() == "" and not Array(OS.get_cmdline_user_args()).any(func(a): return a.begins_with("--bench") or a.begins_with("--capture"))

static func asked() -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--quality=") and Levels.LEVELS.has(arg.get_slice("=", 1)): return arg.get_slice("=", 1)
	return ""

## The level to use now: what was learned about this computer, or the guess.
func pick() -> String:
	if level == "" or not Levels.LEVELS.has(level): level = Levels.here()
	return level

func turn(enabled: bool) -> void:
	on = enabled
	if on:
		level = ""
		barred = ""
		w.quality = pick()
		w.apply_quality()
	restart()

func restart() -> void:
	_settle = SETTLE
	_slow = 0
	_spare = 0
	_clear()

func _clear() -> void:
	_frames.clear()
	_card.clear()
	_took = 0.0

func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var ms := (now - _last) / 1000.0
	_last = now
	if not on or not allowed(): return
	if not w.nav_ready or w.match_stopped() or w.menu == null or w.get_tree().paused or not DisplayServer.window_is_focused():
		restart()
		return
	if ms > 1000.0: return   # a save, a load or a dragged window, not the pace of the game
	if _settle > 0.0:
		_settle -= ms / 1000.0
		return
	_frames.append(ms)
	_card.append(RenderingServer.viewport_get_measured_render_time_gpu(w.get_viewport().get_viewport_rid()))
	_took += ms / 1000.0
	if _took < WINDOW: return
	var frame := middle(_frames)
	var card := middle(_card)
	_clear()
	reading(frame, card)

static func middle(list: PackedFloat32Array) -> float:
	if list.is_empty(): return 0.0
	var sorted := list.duplicate()
	sorted.sort()
	return sorted[sorted.size() / 2]

## One reading: the middle frame's time and the graphics card's share of it (0: the driver does not tell), in ms.
func reading(frame: float, card: float) -> void:
	var limit := SLOW if Engine.max_fps <= 0 else maxf(SLOW, 1150.0 / Engine.max_fps)   # the player's own frame limit is not slowness
	var held_by_card := card <= 0.0 or card > frame * 0.6   # otherwise the battle's own sums are, and a lower level would not help
	_slow = _slow + 1 if frame > limit and held_by_card else 0
	_spare = _spare + 1 if frame <= limit and card > 0.0 and card < SPARE else 0
	if _slow >= 2 and w.quality != "minimum":
		barred = w.quality
		w.quality = Levels.step(w.quality, -2 if frame > VERY_SLOW else -1)
		level = w.quality
		w.apply_quality()
		restart()
		w.menu.save_settings()
		if w.hud != null:
			w.hud.notice("Graphics set to %s to keep the game smooth (Settings, Graphics)" % Levels.NAMES[w.quality])
	elif _spare >= SPARE_WINDOWS:
		_spare = 0
		var up := Levels.step(w.quality, 1)
		if level == w.quality and up != w.quality and (barred == "" or Levels.rank(up) < Levels.rank(barred)):
			level = up
			w.menu.save_settings()

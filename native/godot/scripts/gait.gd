extends RefCounted
## How the leader of a squad, or a man alone, carries himself: which of his clips fits what he does. He walks when he goes slowly, runs,
## runs bent double under fire; pinned in the open or thrown down by a blast he lies flat, and gets up again; standing with nothing to
## do he looks about him. His men are drawn by squad_figures.gd, by the same rules. world.gd starts and stops him as before
## (animate, set_stance); this only changes the clip, and a model without the clip keeps its run.
const WALKS := 1.6             # the speed each clip was made for, m/s in the model's own metres (the run: people.gd RUN_SPEED)
const LOW := 2.5
const RUN := 3.2

static func _clips(w: Node, u: Dictionary) -> Dictionary:
	var c = u.get("_gaits")
	if c == null:
		c = {}
		for name in ["walk_gun", "run_low", "idle_scan", "get_down", "prone_shoot"]:
			c[name] = w.find_clip(u.player, [name])
			if c[name] != "" and name != "get_down": u.player.get_animation(c[name]).loop_mode = Animation.LOOP_LINEAR
		u._gaits = c
	return c

## One tick. True while he lies, goes down or gets up.
static func step(w: Node, u: Dictionary, pinned: bool, delta: float) -> bool:
	if u.get("player") == null or u.get("garrison_building") != null or u.has("settling") or u.get("digging") != null or u.get("clip", "") == u.get("work_clip", "#"):
		return _up(u)
	var c := _clips(w, u)
	if c.walk_gun == "":
		return false
	if u.moving:
		_up(u)
		var v: float = u.get("cur_speed", 0.0)
		u.slow_for = float(u.get("slow_for", 0.0)) + delta if v < (2.3 if u.clip != c.walk_gun else 2.8) else 0.0
		var want: String = u.run_clip
		var made := RUN
		if pinned and c.run_low != "":
			want = c.run_low
			made = LOW
		elif u.slow_for > 0.35:
			want = c.walk_gun
			made = WALKS
		if not u.clip in [u.run_clip, c.walk_gun, c.run_low]: return false
		if u.clip != want:
			u.player.play(want, 0.2)
			u.clip = want
		if want != u.run_clip: u.player.speed_scale = clampf(v / (made * float(u.clip_speed) / RUN), 0.35, 2.2)
		return false
	u.slow_for = 0.0
	var hidden: bool = u.get("garrisoned_in") != null or u.has("helping") or w.soldiers.in_cover(u)
	var lies: bool = c.get_down != "" and not hidden and (pinned or float(u.get("dazed", 0.0)) > 0.0)
	var at: float = u.get("prone", 0.0)
	if lies or at > 0.0:
		var length: float = u.player.get_animation(c.get_down).length
		var was := at
		at = move_toward(at, 1.0 if lies else 0.0, delta / (0.6 if lies else 0.9))
		if at <= 0.0: return _up(u)
		u.prone = at
		if at < 1.0:
			if u.clip != c.get_down or (was >= 1.0) or (was == 0.0) or signf(u.player.speed_scale) != (1.0 if lies else -1.0):
				u.player.play(c.get_down, 0.12)
				u.player.speed_scale = length / 0.6 if lies else -length / 0.9
				u.player.seek(at * length, false)
				u.clip = c.get_down
		elif u.clip != c.prone_shoot:
			u.player.play(c.prone_shoot, 0.12)
			u.clip = c.prone_shoot
		if at >= 1.0: u.player.speed_scale = 1.0 if u.enemy != null else 0.0
		return true
	# At ease: after a few quiet seconds he looks about him.
	u.at_ease = float(u.get("at_ease", 0.0)) + delta if u.enemy == null else 0.0
	if u.clip == u.idle_clip and u.at_ease > 2.5 and c.idle_scan != "":
		u.player.play(c.idle_scan, 0.5)
		u.player.speed_scale = 0.9 + 0.2 * fposmod(float(u.phase), 1.0)
		u.clip = c.idle_scan
	return false

## On his feet again at once (an order, a trench): the next clip takes over from the ground.
static func _up(u: Dictionary) -> bool:
	if u.has("prone"):
		u.erase("prone")
		if not u.moving:
			u.player.play(u.idle_clip, 0.25)
			u.player.speed_scale = 1.0
			u.clip = u.idle_clip   # (set_stance brings his weapon up)
	return false

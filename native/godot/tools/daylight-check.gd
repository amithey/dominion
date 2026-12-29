extends SceneTree
## The turning day and year (scripts/daylight.gd): every season has its own morning, noon and night, the light never jumps, snow comes
## from the heights down, and the player's night switch stops the clock of the sun.
const Daylight := preload("res://scripts/daylight.gd")
const Maps := preload("res://scripts/map_catalogue.gd")
const Landscape := preload("res://scripts/landscape.gd")
var failures := 0

func check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ")+what)
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	for key in Maps.KEYS:
		var climate: Vector3 = Landscape.climate(key)
		var jump := 0.0
		var dark := [0,0,0,0]
		var bright := [0,0,0,0]
		var low := 90.0
		var before := {}
		var turn := 0.0
		for i in range(7200):
			var t := i*.1
			var l := Daylight.light(t,climate)
			dark[int(t/180.0)] += 1 if l.night > .9 else 0
			bright[int(t/180.0)] += 1 if l.sun.x > 25.0 else 0
			low = minf(low,l.from.x)
			if not before.is_empty():
				jump = maxf(jump,maxf(absf(l.power-before.power),absf(l.night-before.night)))
				if l.moon != before.moon:   # the light changes places only while it is out
					turn = maxf(turn,maxf(l.power,before.power))
				elif l.power > .02 and before.power > .02:
					jump = maxf(jump,Daylight.direction(l.from).distance_to(Daylight.direction(before.from)))
			before = l
		check(dark.min() > 120 and bright.min() > 600,"%s: every season has a night (%s) and a full day (%s tenths of a second)" % [key,dark,bright])
		check(jump < .13 and turn < .02 and low >= Daylight.LOWEST,"%s: the light moves smoothly (%.3f), and swaps sun for moon in the dark (%.3f)" % [key,jump,turn])
	var home := Vector3(.35,.86,.32)
	check(Daylight.sun(250,home).x > Daylight.sun(610,home).x+10.0,"the summer noon stands higher than the winter noon")
	check(Daylight.day_length(270,home) > Daylight.day_length(630,home)+12.0,"and its day is longer")
	var first := Daylight.light(0,home)
	check(first.night < .05 and first.power > .9,"a match opens in daylight")
	var gap := 0.0
	for i in range(14400):
		var a := Daylight.season(720+i*.1)
		var b := Daylight.season(720.1+i*.1)
		for k in 4:
			gap = maxf(gap,absf(a[k]-b[k]))
	check(gap < .01,"the seasons run into one another, also across the new year (%.4f)" % gap)
	check(Daylight.season(630).x > .99 and Daylight.season(270).x == 0.0,"deep winter and no trace of it in summer")
	check(Daylight.light(328,home,false).night == 0.0 and Daylight.light(328,home,false).from == Daylight.light(20,home,false).from,"night switched off: one steady daylight")
	# --- the calendar: how long the days and seasons last, and what they cost
	check(Daylight.SEASON_LENGTH >= 600.0 and Daylight.YEAR_LENGTH == Daylight.SEASON_LENGTH*4.0,"a season lasts %d minutes and a year %d" % [int(Daylight.SEASON_LENGTH/60.0),int(Daylight.YEAR_LENGTH/60.0)])
	var names := range(5).map(func(i): return Daylight.season_name(Daylight.SEASON_LENGTH*(i+.5)))
	check(names == ["Spring","Summer","Autumn","Winter","Spring"] and Daylight.year(Daylight.YEAR_LENGTH-1.0) == 1 and Daylight.year(Daylight.YEAR_LENGTH) == 2,"the seasons follow in order and the fifth opens year 2")
	check(is_equal_approx(Daylight.dial(Daylight.seconds(328.0)),328.0) and is_equal_approx(Daylight.season_left(Daylight.SEASON_LENGTH*1.25),Daylight.SEASON_LENGTH*.75),"the dial and the clock agree")
	var Economy := preload("res://scripts/economy.gd")
	check(absf(Economy.HEATING*Daylight.SEASON_LENGTH-1.08) < .001,"a winter burns the same gas however long it lasts (%.2f a citizen)" % (Economy.HEATING*Daylight.SEASON_LENGTH))
	var Weather := preload("res://scripts/weather.gd")
	var showers := 0
	var longest := 0
	var run_length := 0
	for i in range(int(Daylight.YEAR_LENGTH)):
		if Weather.sample(i,home,7).state.x > .4:
			run_length += 1
			if run_length == 1: showers += 1
			longest = maxi(longest,run_length)
		else: run_length = 0
	check(showers >= 5 and longest < 200,"%d showers a year, none longer than %d seconds" % [showers,longest])
	print("DAYLIGHT "+("PASS" if failures == 0 else "FAIL"))
	quit(1 if failures else 0)

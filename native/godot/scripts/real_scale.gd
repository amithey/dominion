extends RefCounted
## Real kilometres and real speeds, in the game's metres. One rule for every weapon and aircraft, so that what reaches
## farther in life reaches farther here, and by a share one can feel (native/MISSILES-2026-12-26.md).
##
## A map is 440 to 1,760 m across and holds rifles that reach 500 m beside missiles that reach 2,500 km, so the scale is a
## power curve, not a straight line: ten times the range is 2.6 times the distance.
##
##      km   real                          m         km   real                          m
##       5   shoulder-launched missile    29        300   ATACMS, helicopter's radius  165
##      20   Pantsir, FPV drone           53        500   Iskander-M, Taurus           204
##      40   howitzer, radar horizon      71      1,100   F-35's combat radius         284
##      70   Iron Dome, GMLRS             89      1,600   Tomahawk                     333
##     160   Patriot PAC-2, AIM-120      126      2,000   Shahed-136, DF-17            365
##     250   S-400                       153      7,000   B-52's combat radius         618
##
## Below about 4 km (rifles, tank guns, machine guns) the hand-set ranges stand: they are on the same curve within a few metres.

const AT_ONE_KM := 15.0
const POWER := 0.42

## Game metres for `km` real kilometres.
static func metres(km: float) -> float:
	return AT_ONE_KM * pow(maxf(km, 0.0), POWER)

## Real kilometres for `m` game metres.
static func km(m: float) -> float:
	return pow(maxf(m, 0.0) / AT_ONE_KM, 1.0 / POWER)

## Game metres a second for a real speed in metres a second: the same curve, so that flight times keep their order too:
## whatever would arrive first in life arrives first here. A Shahed (50 m/s) is 15, a helicopter (75) 17, a jet or a
## cruise missile (240) 28, Mach 3 51, Patriot's and Iskander's 2,000 m/s 68, a warhead from space (7,000) 115.
static func speed(real: float) -> float:
	return 28.0 * pow(maxf(real, 0.0) / 240.0, POWER)

## A range in words, as people know it: "1,600 km", "4.5 km".
static func text(kilometres: float) -> String:
	if kilometres < 10.0:
		return "%s km" % String.num(kilometres, 1).trim_suffix(".0")
	var s := str(roundi(kilometres))
	return "%s km" % (s if s.length() < 4 else s.substr(0, s.length() - 3) + "," + s.right(3))

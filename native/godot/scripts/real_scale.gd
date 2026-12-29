extends RefCounted
## Real kilometres and real speeds, in the game's metres. One rule for every weapon and aircraft, so that what reaches
## farther in life reaches farther here, and by a share one can feel (native/MISSILES-2026-12-26.md, RANGES-2026-12-29.md).
##
## A map is 440 to 2,400 m across and holds rifles that reach 500 m beside missiles that reach 2,500 km, so the scale is a
## curve, not a straight line. It has two parts that meet at 40 km. Near the ground ten times the range is 2.6 times the
## distance: the battle stays a battle. From 40 km on, where missiles, rockets and aircraft live, it is 4.2 times: a missile
## for the next country crosses the way to the next country.
##
##      km   real                          m         km   real                          m
##       5   shoulder-launched missile    29        300   ATACMS, helicopter's radius  247
##      20   Pantsir, FPV drone           53        500   Iskander-M, Taurus           338
##      40   howitzer, radar horizon      71      1,100   F-35's combat radius         552
##      70   Iron Dome, GMLRS            100      1,600   Tomahawk                     696
##     160   Patriot PAC-2, AIM-120      167      2,000   Shahed-136, DF-17            799
##     250   S-400                       220      7,000   B-52's combat radius       1,737
##
## Below about 4 km (rifles, tank guns, machine guns) the hand-set ranges stand: they are on the same curve within a few metres.

const AT_ONE_KM := 15.0
const POWER := 0.42
const FAR := 40.0           # km: where the steeper part begins
const FAR_POWER := 0.62

## Game metres for `km` real kilometres.
static func metres(km: float) -> float:
	var near := AT_ONE_KM * pow(clampf(km, 0.0, FAR), POWER)
	return near if km <= FAR else near * pow(km / FAR, FAR_POWER)

## Real kilometres for `m` game metres.
static func km(m: float) -> float:
	var bend := AT_ONE_KM * pow(FAR, POWER)
	return pow(maxf(m, 0.0) / AT_ONE_KM, 1.0 / POWER) if m <= bend else FAR * pow(m / bend, 1.0 / FAR_POWER)

## Game metres a second for a real speed in metres a second: the first part of the curve, so that flight times keep their order too:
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

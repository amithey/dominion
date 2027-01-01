# Fourteen improvements (January 2027)

One for each area of the game, chosen by Amit from a list on 2027-01-01. All numbers and rules are Claude's choices. Built in stages;
each section says what is done.

## 1. Night, weather and mud in a fight (`scripts/conditions.gd`)

| | Effect |
|---|---|
| Night | sight down by up to 48% for an army without night sights, about 10% for a rich one (`prices.gd` LEVEL); vehicles and aircraft see better than men |
| Fog, rain, snowfall, blown sand | sight down by up to 25, 18, 25 and 45%; nobody below 40% of a clear day; ships lose half as much |
| Mud, off the road | wheels 30%, tracks 14%, men 12% slower at the worst |
| Snow, off the road | wheels 25%, men 20%, tracks 10% |
| The two heaviest storms of the year | helicopters and small drones do not take off (about 100 seconds each) |

The rules follow the picture: Weather or Night lighting off in Settings means none of it in battle either. Rivals obey the same rules.
They do not yet choose the hour of an attack by it. The card of the chosen units says what touches them; the tooltip of the calendar says
what the weather is. Tests: `test_kit.quiet` gives a clear day unless "weather" is kept.

## 4. The report at the end (`scripts/chronicle.gd`, `scripts/end_report.gd`)

The lines of economy, army, land and technology for every nation (the true figures, not the published estimates), up to nine turning points,
what each nation took and lost, and your best commander and unit. A save from before this has no moments and no losses from its past.

## 5. Standing air patrols (`scripts/air_stations.gd`)

Patrol now holds until another order or End patrol. Half of the aircraft fly, the rest stand by and take over before the others run low.
On station they attack the enemy they meet within 75 m, which a patrol did not do before. Not for carrier aircraft. Rivals do not use it.

Check: `tools/battle-weather-check.gd` (30 s). Pictures: `tools/battle-weather-views.gd`.

## 2. Trade at sea (`scripts/merchants.gd`, `scripts/war_tools.gd`)

Every trade route by sea, and every rival with a port, a shipyard or a wharf, has a freighter: a real unit (620 health) that warships,
submarines, aircraft and mines sink. The cargo is lost and another ship sails after 60 s. A rival without its ship also loses $260 and cannot
use the world market. The old 8% dice roll is 3% now (storms and pirates; 1% with four warships), since an enemy has to sink the ship.

| Order | What it does |
|---|---|
| Raid trade | warships go for enemy freighters within 240 m, or lie in wait on the sea lane |
| Right-click your freighter | warships escort it until another order |
| Lay sea mines, $90 | a warship lays a field where you click: three mines of 420 damage, at most 8 fields |

Gunboats, corvettes, anti-submarine frigates and naval helicopters find mines at 42 m and sweep them in 9 s. Rival task forces sail against
freighters when no warship is nearer, and leave mines where they fought (at most 3 fields). Rivals do not escort their freighters.

## 6. Refits (`scripts/refits.gd`)

A unit that stands within 70 m of the works that make its kind, in supply and 12 s out of the fight, takes a kit in 30 s. Two at most.

| Kit | Who | Share of the unit's price | Gives |
|---|---|---|---|
| Thermal sights | men, vehicles | 12% | sees at night as by day |
| Add-on armour | vehicles | 25% | health +18%, speed -5% |
| Anti-drone cage | vehicles | 10% | drones do 40% less |
| Guided rounds | guns and rocket artillery | 30% | damage +15%, range +8% |
| Targeting pod | aircraft | 15% | damage +12% |
| Missile decoys | aircraft | 10% | air defence does 25% less |
| Close-in guns | warships | 12% | missiles and drones do 30% less |

A rival with more than $1,800 refits one unit about every 50 s, its most experienced first.

## 9. Deception plan (`scripts/spy_rings.gd`)

An operation in three stages, like the others ($380, 60% at first, needs network 15 and intelligence 15). When it succeeds you name one of the
rival's towns. For three minutes its guard stands there, and half of its idle troops march there. Without an answer the staff takes the town
farthest from your troops. Rivals do not use it on you.

Checks: `tools/sea-trade-check.gd`, `tools/refits-deception-check.gd`.

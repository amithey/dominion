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

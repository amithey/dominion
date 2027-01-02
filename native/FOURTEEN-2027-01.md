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

## 7. More work for the ministers (`scripts/ministers.gd`)

Each minister has one switch in the cabinet: on, they work; off, they stop at once, and what they ordered stays. They leave $400 in the
treasury, and a better minister looks in more often. None of them commands troops, builds, or makes peace and war.

| Minister | Work |
|---|---|
| Treasury (before) | taxes |
| Interior (before) | the towns' requests |
| Industry | keeps the research list full |
| Foreign | opens a trade route for what is short or in plenty, and ends its own routes when there is enough |
| Defence | orders repairs out of the fight |

## 8. National companies (`scripts/companies.gd`)

Orders > Companies. Six branches, five levels each: $2,000 for the first and 1.8 times more for each next one; an expansion takes a minute.
A company needs one plant of its branch for every level, and a plant that is destroyed, cut off or badly damaged does not work. At full work
it earns back what was put in over about 67 minutes, faster with trade pacts (+8% each, to 40%), slower with enemies (-10% each, to 40%).

| Branch | Plants | For each level |
|---|---|---|
| Energy | power plants, refineries, rigs, reactors, solar farms | production +2% |
| Arsenals | tank factories, shipyards, ammunition depots | vehicles and ships 2% cheaper |
| Shipping | ports, wharves, warehouses | half a trade route |
| Construction | extractors, mines, railway stations | building 3% faster |
| Electronics | universities, tech parks, chip plants | research +3% |
| Farms | farms, food depots | happiness +0.8 |

Rivals found companies from what they have above $2,500, and theirs are hit the same way.

## 10. Rivals govern by your rules (`scripts/regions.gd`, `scripts/home_politics.gd`)

- A rival gives its regions a fifth of its income (a tenth at war, three tenths when rich). Its mayors build what the region lacks, at your
  prices and with the same limits, and its budget days move its towns as yours do.
- It pays for the lines of its state budget and the interest on its debt. About every 90 seconds it looks them over: one step less when it
  is poor, one more when it is rich (the army first at war, welfare when its people are unhappy).
- What its budget and laws give now counts for its army's damage, its building and its training.

Check: `tools/state-check.gd`.

## 11. Where a match begins (`scripts/start_terms.gd`)

Three more choices on the New Game screen, the same for every nation: the starting era (Founding to Global; every nation then knows the
discoveries of the eras before), the wealth (half, usual, +$5,000, +$20,000), and alliances:

- Open diplomacy: as before.
- One ally for you: you and the first rival, to the end.
- Two blocs: every second nation stands with you. Relations across the blocs stay at +35 at most, so a victory by diplomacy is rarely open.
- All against you: the rivals are one bloc, at peace with you at first.

A war with one nation of a bloc is a war with all of it. Your own allies join you; you are only asked to join them. A bloc wins together.

## 12. Keys, text and colours (`scripts/keys.gd`, `scripts/text_size.gd`, `scripts/colour_sight.gd`)

- Settings > Controls: 32 keys can be changed. A key in use changes places. The game's code keeps speaking of the standard keys:
  `Keys.read(event)` and `Keys.down(key)` turn the player's into them, and a Translation rewrites "(M)" in every tooltip and button.
- Settings > Graphics: interface size to 120%, text size to 120%. At 130% the notices covered the level buttons, so it stops at 120%.
- Colours for red, green or blue weakness: a shader over the whole picture, and the Okabe and Ito palette for the nations of the next match.

Checks: `tools/terms-keys-check.gd`. Pictures: `tools/comfort-views.gd`.

## 13. Real recordings (`tools/compose_places.py`, `audio/places/`)

The five engines, the light aircraft and the drone, wind in three climates, birds, a field, crickets, a river, surf, a harbour, city traffic,
a building site, a factory, fire, rain, thunder, a crow and a gull were synthesised. Now all 24 are recordings, CC0, from freesound.org; the
tool names each by its number and fetches it. A loop is the steadiest stretch of its recording, blended into itself. Each was made as loud to
the ear as the sound it replaced (the tank 2.5 dB louder), so the mix stays as measured. They were judged by level and spectrum, not by ear.
Still synthetic: submarine, ground robot, electric grid, the steps on grass, stone, snow and sand, rocket motors, ricochets.

Checks: `battle-sound-check`, `sound-priority-check`, `audio-balance-check`.

## 14. A late match that stays smooth

Measured by `tools/stall-hunt.gd` (a whole match, continent, four nations, seed 1, one step a frame, on the same machine with two to four runs
side by side), old code against new, by the 30th minute of the match (54,003 frames):

| A frame longer than | Before | After |
|---|---|---|
| 50 ms | 11,459 | 4,883 |
| 100 ms | 1,329 | 328 |
| 200 ms | 78 | 0 |

Most of the 328 fall in two minutes of heavy fighting (the 27th and 28th); by the 26th minute there were 12 against 721. The limit on target
searches came after this run.

The war that ends a match, from one save at the 27th minute to the victory at the 36th or 37th (`load=`), old and new side by side, 16,308 frames
each: over 50 ms 11,191 against 8,525; over 100 ms 484 against 202; over 200 ms 15 against 5. So a great war is still heavy: what is left is two
hundred units that move and fire, not the sums about towns. Bursts were made cheaper after that run. Both matches were won before the 40th minute;
on a save of the 40th minute of an earlier match the new code's longest step was 29 ms.

The same save, before and after: a step at the 24th minute took 326 ms at worst and takes 44; an army of 88 sent off at once took 254 ms and takes 33.

What it was, and the rule for new code:

- **Whose town is this building?** (`logistics.settlement_of`) was worked out anew for every building, by seven systems, several times a second.
  It is remembered until a town, its land, its owner or a road changes. Pass what `towns_by_owner()` gave, or nothing.
- **Ruins stayed in `world.buildings` for ever**, and some forty systems walk through that list: late in a war nine in ten of them were ruins. After
  75 seconds a ruin moves to `world.old_ruins`. It still lies on the land, and building there clears it.
- **The rebuilding of towns** (`recovery.gd`) asked every lost house about every town for every town: half a second, every 20 seconds.
- **Routes**: six new ones a step, more when many wait (`ROUTES_A_STEP`). An army sets off rank after rank within a second. **Targets**: sixteen looks a step.
- **Fields and street furniture** are laid out a strip or a few plots a frame. The rivals' regions take turns. The borders settle in two halves.
- **A rival looking for a plot** asks the quick questions first (is it its land, is a town too near), then the long one.

Check: `tools/late-speed-check.gd` (the short ways give the same answers as the long ones). Left as it was: the save every three minutes takes about
30 ms to gather; a building that falls costs up to 15 ms. Not measured on a player's computer with a real graphics card.

## 3. Balance and difficulty

From series of automatic matches, after the other works of the day were joined: `BALANCE-2027-01-01.md`.
Easy 4 of 4, normal 4 of 4 and hard 2 of 4 won by the bot, from the start with one city. Check: `young-nation-check`.
